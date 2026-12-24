// OpenCL on the program's own memory, for the driver's cache of imported host memory (clImportCacheTake, vmRegionObjectId; #102, #138):
// buffers made with CL_MEM_USE_HOST_PTR, and clEnqueueWriteBuffer/ReadBuffer, on the same address again and again. The memory there stays,
// or is unmapped and mapped again, mapped over, or replaced by another mapping's (mach_vm_remap) after the buffers are released: an import
// kept for the old memory must not be used then. Each in a mapping of its own and in the middle of a touched one of 1 GiB, where the cache's
// question about the memory was slow before #138. Then too many buffers at once, and the first case
// again. Every word is checked; the times are for comparing drivers. Exit 1 when a word is wrong.
//
//   clang -arch x86_64 -O2 test/opencl-host-memory-probe.c -framework OpenCL -o opencl-host-memory-probe
//   opencl-host-memory-probe [seconds for each case, 2 without it]
// Whether the cache was used: with RDNA4_DRAWSTATS=1 and 6 seconds or more, the driver's "stats: ... imported" lines count the imports
// really made; RDNA4_CL_IMPORT_CACHE=0 turns the cache off to compare with.
#define CL_SILENCE_DEPRECATION
#include <OpenCL/opencl.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>

enum { kMost = 4 << 20, kRounds = 20000 };   // bytes of the input, the output behind it
static const size_t kSizes[] = { 64 << 10, 1 << 20, kMost };
static const char *const kSource = "kernel void k(global const uint *in, global uint *out, uint add) {"
                                   "	size_t i = get_global_id(0); out[i] = in[i] * 3 + add; }";
enum Change { kStays, kMappedAgain, kMappedOver, kReplaced, kChanges };
static const char *const kNames[] = { "the same memory", "unmapped, mapped again", "mapped over", "another's memory" };

static cl_context context;
static cl_command_queue queue;
static cl_kernel kernel;

static void need(int ok, const char *what, int code)
{
	if (!ok)
		printf("%s failed: %d\n", what, code), exit(2);
}
#define CL(call) do { const cl_int e = (call); need(!e, #call, e); } while (0)

static double now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e3; }   // us
static int byTime(const void *a, const void *b) { return (*(const double *)a > *(const double *)b) - (*(const double *)a < *(const double *)b); }

static void *map(void *at, size_t bytes)
{
	void *p = mmap(at, bytes, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE | (at ? MAP_FIXED : 0), -1, 0);
	need(p != MAP_FAILED, "mmap", 0);
	return p;
}

static void change(enum Change how, void *at, size_t bytes)
{
	if (how == kMappedAgain)
		munmap(at, bytes);
	if (how == kMappedAgain || how == kMappedOver)
		map(at, bytes);
	if (how == kReplaced) {
		void *other = map(NULL, bytes);
		memset(other, 0x5a, bytes);
		mach_vm_address_t to = (uintptr_t)at;
		vm_prot_t cur, max;
		const kern_return_t kr = mach_vm_remap(mach_task_self(), &to, bytes, 0, VM_FLAGS_FIXED | VM_FLAGS_OVERWRITE, mach_task_self(),
		                                       (uintptr_t)other, FALSE, &cur, &max, VM_INHERIT_DEFAULT);
		need(!kr, "mach_vm_remap", kr);
		munmap(other, bytes);
	}
}

static cl_mem buffer(cl_mem_flags flags, size_t bytes, void *host)
{
	cl_int e;
	const cl_mem b = clCreateBuffer(context, flags, bytes, host, &e);
	need(!e, "clCreateBuffer", e);
	return b;
}

static cl_int run(cl_mem in, cl_mem out, cl_uint add, size_t words, cl_event *done)
{
	CL(clSetKernelArg(kernel, 0, sizeof in, &in));
	CL(clSetKernelArg(kernel, 1, sizeof out, &out));
	CL(clSetKernelArg(kernel, 2, sizeof add, &add));
	return clEnqueueNDRangeKernel(queue, kernel, 1, NULL, &words, NULL, 0, NULL, done);
}

static size_t wrongWords(const cl_uint *in, const cl_uint *out, cl_uint add, size_t words)
{
	size_t wrong = 0;
	for (size_t i = 0; i < words; i++)
		wrong += out[i] != in[i] * 3 + add;
	return wrong;
}

// one case for `seconds`: the rounds with a wrong word
static int test(enum Change how, uint8_t *at, const char *where, double seconds)
{
	static double usedUs[kRounds], copiedUs[kRounds];
	int rounds = 0, badUsed = 0, badCopied = 0;
	for (const double end = now() + seconds * 1e6; now() < end && rounds < kRounds; rounds++) {
		const size_t bytes = kSizes[rounds % 3], words = bytes / 4;
		change(how, at, 2 * kMost);
		cl_uint *const in = (cl_uint *)at, *const out = (cl_uint *)(at + kMost);
		for (size_t i = 0; i < words; i++)
			in[i] = (cl_uint)i * 2654435761u + rounds * 7919u;
		memset(out, 0xee, bytes);

		// the buffers are the memory itself
		cl_uint add = 2 * rounds + 1;
		double t = now();
		cl_mem a = buffer(CL_MEM_READ_ONLY | CL_MEM_USE_HOST_PTR, bytes, in), b = buffer(CL_MEM_READ_WRITE | CL_MEM_USE_HOST_PTR, bytes, out);
		CL(run(a, b, add, words, NULL));
		cl_int e;
		void *seen = clEnqueueMapBuffer(queue, b, CL_TRUE, CL_MAP_READ, 0, bytes, 0, NULL, NULL, &e);
		need(!e, "clEnqueueMapBuffer", e);
		usedUs[rounds] = now() - t;
		badUsed += seen != out || wrongWords(in, out, add, words);
		CL(clEnqueueUnmapMemObject(queue, b, seen, 0, NULL, NULL));
		CL(clFinish(queue));
		CL(clReleaseMemObject(a));
		CL(clReleaseMemObject(b));

		// copied to buffers of the card's and back
		change(how, at + kMost, kMost);
		memset(out, 0xee, bytes);
		add++;
		a = buffer(CL_MEM_READ_ONLY, bytes, NULL), b = buffer(CL_MEM_READ_WRITE, bytes, NULL);
		t = now();
		CL(clEnqueueWriteBuffer(queue, a, CL_TRUE, 0, bytes, in, 0, NULL, NULL));
		CL(run(a, b, add, words, NULL));
		CL(clEnqueueReadBuffer(queue, b, CL_TRUE, 0, bytes, out, 0, NULL, NULL));
		copiedUs[rounds] = now() - t;
		badCopied += wrongWords(in, out, add, words) != 0;
		CL(clReleaseMemObject(a));
		CL(clReleaseMemObject(b));
	}
	qsort(usedUs, rounds, sizeof *usedUs, byTime);
	qsort(copiedUs, rounds, sizeof *copiedUs, byTime);
	printf("%-22s  %-15s  %5d rounds  used in place: %4d wrong, median %7.1f us  copied: %4d wrong, median %7.1f us\n", kNames[how], where,
	       rounds, badUsed, usedUs[rounds / 2], badCopied, copiedUs[rounds / 2]);
	fflush(stdout);
	return badUsed + badCopied + !rounds;
}

// More buffers at once than the card has addresses for (16 GiB a program), all over the same 4 MiB, each used by a kernel: one that does not
// fit fails the kernel's event, never gives a wrong result without that or a stuck card; and with them released all is as before.
static int testTooMany(uint8_t *at)
{
	enum { kPairs = 3000 };
	static cl_mem held[kPairs][2];
	cl_uint *const in = (cl_uint *)at, *const out = (cl_uint *)(at + kMost);
	const size_t words = kMost / 4;
	int refused = 0, wrong = 0;
	for (size_t i = 0; i < words; i++)
		in[i] = (cl_uint)i;
	for (int n = 0; n < kPairs; n++) {
		cl_int e, status = 0;
		cl_event done;
		held[n][0] = clCreateBuffer(context, CL_MEM_READ_ONLY | CL_MEM_USE_HOST_PTR, kMost, in, &e);
		held[n][1] = e ? NULL : clCreateBuffer(context, CL_MEM_READ_WRITE | CL_MEM_USE_HOST_PTR, kMost, out, &e);
		if (e || run(held[n][0], held[n][1], n, words, &done)) {
			refused++;
			continue;
		}
		const void *seen = clEnqueueMapBuffer(queue, held[n][1], CL_TRUE, CL_MAP_READ, 0, kMost, 0, NULL, NULL, &e);
		clWaitForEvents(1, &done);
		CL(clGetEventInfo(done, CL_EVENT_COMMAND_EXECUTION_STATUS, sizeof status, &status, NULL));
		clReleaseEvent(done);
		if (e || status < 0)
			refused++;
		else
			wrong += seen != out || wrongWords(in, out, n, words);
		if (!e)
			clEnqueueUnmapMemObject(queue, held[n][1], (void *)seen, 0, NULL, NULL);
	}
	printf("%d pairs of 4 MiB buffers at once: %d refused, %d wrong\n", kPairs, refused, wrong);
	clFinish(queue);
	for (int n = 0; n < kPairs; n++)
		for (int i = 0; i < 2; i++)
			if (held[n][i])
				clReleaseMemObject(held[n][i]);
	return wrong;
}

int main(int argc, char **argv)
{
	const double seconds = argc > 1 ? atof(argv[1]) : 2;
	if (!(seconds > 0))
		return printf("usage: opencl-host-memory-probe [seconds for each case]\n"), 2;
	cl_platform_id platform;
	cl_device_id device;
	char name[256] = "", version[256] = "";
	CL(clGetPlatformIDs(1, &platform, NULL));
	CL(clGetDeviceIDs(platform, CL_DEVICE_TYPE_GPU, 1, &device, NULL));
	CL(clGetDeviceInfo(device, CL_DEVICE_NAME, sizeof name, name, NULL));
	CL(clGetDeviceInfo(device, CL_DRIVER_VERSION, sizeof version, version, NULL));
	printf("%s, driver %s\n", name, version);
	cl_int e;
	context = clCreateContext(NULL, 1, &device, NULL, NULL, &e);
	need(!e, "clCreateContext", e);
	queue = clCreateCommandQueue(context, device, 0, &e);
	need(!e, "clCreateCommandQueue", e);
	const char *source = kSource;
	const cl_program program = clCreateProgramWithSource(context, 1, &source, NULL, &e);
	need(!e, "clCreateProgramWithSource", e);
	CL(clBuildProgram(program, 1, &device, "", NULL, NULL));
	kernel = clCreateKernel(program, "k", &e);
	need(!e, "clCreateKernel", e);

	const size_t large = 1ull << 30;
	uint8_t *const own = map(NULL, 2 * kMost), *const big = map(NULL, large);
	memset(big, 1, large);
	int bad = 0;
	for (int how = 0; how < kChanges; how++) {
		bad += test(how, own, "of its own", seconds);
		bad += test(how, big + large / 2, "in 1 GiB", seconds);
	}
	bad += testTooMany(own);
	bad += test(kStays, own, "of its own", seconds);
	printf(bad ? "%d WRONG\n" : "PASS\n", bad);
	return bad != 0;
}
