/* rdna4_host_touched on the card's machine: which uses of a watched host buffer it sees, and that the memory keeps its contents.
 * clang -Isrc/kext/include -Isrc/gpubundle/include test/host-touched-probe.c src/gpubundle/lib/librdna4.c -framework IOKit */
#include "librdna4.h"
#include <fcntl.h>
#include <libproc.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define BYTES (64u << 20)
static rdna4_t dev;
static rdna4_buffer_t buf;
static int bad;

static uint64_t diskRead(void)
{
	struct rusage_info_v2 r = { 0 };
	proc_pid_rusage(getpid(), RUSAGE_INFO_V2, (rusage_info_t *)&r);
	return r.ri_diskio_bytesread;
}
static double us(uint64_t from)
{
	mach_timebase_info_data_t t;
	mach_timebase_info(&t);
	return (double)(mach_absolute_time() - from) * t.numer / t.denom / 1e3;
}
static void expect(const char *what, int want)
{
	int touched = -1;
	const kern_return_t kr = rdna4_host_touched(&dev, &buf, 0, &touched);
	if (want >= 0 && (kr || touched != want))
		bad++;
	printf("%-44s touched %d (0x%x)%s\n", what, touched, kr, want >= 0 && touched != want ? " WRONG" : "");
	const uint64_t t = mach_absolute_time();
	rdna4_host_touched(&dev, &buf, 1, &touched);
	if (want == 1)
		printf("%-44s %.1f us\n", "  watched again", us(t));
}

int main(void)
{
	uint8_t *cpu;
	int t;
	if (rdna4_open(&dev) || rdna4_alloc_host(&dev, BYTES, &buf, (void **)&cpu))
		return printf("no runtime client\n"), 2;
	for (size_t i = 0; i < BYTES; i++)
		cpu[i] = (uint8_t)(i * 31 >> 5);
	rdna4_host_touched(&dev, &buf, 1, &t);
	expect("nothing", 0);
	uint64_t at = mach_absolute_time();
	for (int i = 0; i < 1000; i++)
		rdna4_host_touched(&dev, &buf, 0, &t);
	printf("a check of 64 MiB: %.2f us\n", us(at) / 1000);
	(void)*(volatile uint8_t *)(cpu + BYTES - 1);
	expect("a read of the last byte", 1);
	at = mach_absolute_time();
	size_t wrong = 0;
	for (size_t i = 0; i < BYTES; i++)
		wrong += cpu[i] != (uint8_t)(i * 31 >> 5);
	printf("%zu bytes changed; read back in %.1f ms\n", wrong, us(at) / 1e3), bad += wrong != 0;
	expect("all read", 1);
	cpu[BYTES / 2] = 7;
	expect("a write", 1);
	char path[] = "/tmp/touched.XXXXXX";
	const int fd = mkstemp(path);
	uint8_t *file = malloc(8 << 20);
	arc4random_buf(file, 8 << 20);
	write(fd, file, 8 << 20), fsync(fd);
	expect("nothing", 0);
	pread(fd, cpu + (1 << 20), 4 << 20, 0);
	expect("pread into it", 1);
	bad += memcmp(cpu + (1 << 20), file, 4 << 20) != 0;
	fcntl(fd, F_NOCACHE, 1), fcntl(fd, F_GLOBAL_NOCACHE, 1);
	expect("compared", 1);
	const uint64_t d = diskRead();
	const ssize_t got = pread(fd, cpu + (16 << 20), 8 << 20, 0);
	printf("uncached pread: %zd bytes, disk reads counted %llu\n", got, diskRead() - d);
	expect("uncached pread into it", -1);
	bad += memcmp(cpu + (16 << 20), file, 8 << 20) != 0;
	unlink(path);
	printf(bad ? "%d WRONG\n" : "PASS\n", bad);
	return bad != 0;
}
