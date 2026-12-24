// sampler-probe: a sampler state's border colour, and the LOD clamps set together with a sampler (setSamplerState:lodMinClamp:lodMaxClamp:
// and the forms for several), in kernels, vertex and fragment functions. Exit 1 when a case is wrong.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework Metal -framework Foundation test/sampler-probe.m -o sampler-probe
#import <Metal/Metal.h>
#include <stdio.h>
#include <string.h>

static NSString *const kSource = @"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct A { float2 at; float lod; float pad; };\n"
"kernel void k(texture2d<float> t [[texture(0)]], sampler s [[sampler(1)]], constant A &a [[buffer(0)]], device float4 &o [[buffer(1)]]) {\n"
"  o = t.sample(s, a.at, level(a.lod)); }\n"
"struct V { float4 position [[position]]; float4 value [[flat]]; };\n"
"vertex V whole(uint v [[vertex_id]]) { return { float4(float2((v << 1) & 2, v & 2) * 2 - 1, 0, 1), 0 }; }\n"
"vertex V sampled(uint v [[vertex_id]], texture2d<float> t [[texture(0)]], sampler s [[sampler(1)]], constant A &a [[buffer(0)]]) {\n"
"  return { float4(float2((v << 1) & 2, v & 2) * 2 - 1, 0, 1), t.sample(s, a.at, level(a.lod)) }; }\n"
"fragment float4 passed(V in [[stage_in]]) { return in.value; }\n"
"fragment float4 f(V in [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(1)]], constant A &a [[buffer(0)]]) {\n"
"  return t.sample(s, a.at, level(a.lod)); }\n";

typedef struct { float at[2], lod, pad; } A;
enum { Kernel, Vertex, Fragment };
enum { Plain, Clamped, Several };   // how the sampler is set
static const char *const kStages[] = { "kernel", "vertex", "fragment" }, *const kForms[] = { "set alone", "with clamps", "several with clamps" };
static id<MTLDevice> gDevice;
static id<MTLCommandQueue> gQueue;
static id<MTLComputePipelineState> gKernel;
static id<MTLRenderPipelineState> gDraw[2];
static id<MTLTexture> gTexture;
static int gWrong, gCases;

// The texture's level l holds 0.25 (l + 1) in red and alpha; what the stage samples must be `want`
static void check(const char *name, int stage, int form, MTLSamplerDescriptor *d, A a, float lo, float hi, const float want[4])
{
	id<MTLSamplerState> s = [gDevice newSamplerStateWithDescriptor:d];
	id<MTLBuffer> out = [gDevice newBufferWithLength:16 options:MTLResourceStorageModeShared];
	const id<MTLSamplerState> two[2] = { s, s };
	const float los[2] = { 0, lo }, his[2] = { 100, hi };
	id<MTLCommandBuffer> b = [gQueue commandBuffer];
	float got[4] = { -1, -1, -1, -1 };
	id<MTLTexture> target = nil;
	if (stage == Kernel) {
		id<MTLComputeCommandEncoder> e = [b computeCommandEncoder];
		[e setComputePipelineState:gKernel];
		[e setTexture:gTexture atIndex:0];
		if (form == Plain) [e setSamplerState:s atIndex:1];
		if (form == Clamped) [e setSamplerState:s lodMinClamp:lo lodMaxClamp:hi atIndex:1];
		if (form == Several) [e setSamplerStates:two lodMinClamps:los lodMaxClamps:his withRange:NSMakeRange(0, 2)];
		[e setBytes:&a length:sizeof a atIndex:0];
		[e setBuffer:out offset:0 atIndex:1];
		[e dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
		[e endEncoding];
	} else {
		MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:4 height:4 mipmapped:NO];
		td.usage = MTLTextureUsageRenderTarget, td.storageMode = MTLStorageModeShared;
		target = [gDevice newTextureWithDescriptor:td];
		MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
		pass.colorAttachments[0].texture = target, pass.colorAttachments[0].loadAction = MTLLoadActionDontCare, pass.colorAttachments[0].storeAction = MTLStoreActionStore;
		id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:pass];
		[e setRenderPipelineState:gDraw[stage == Fragment]];
		if (stage == Vertex) {
			[e setVertexTexture:gTexture atIndex:0];
			if (form == Plain) [e setVertexSamplerState:s atIndex:1];
			if (form == Clamped) [e setVertexSamplerState:s lodMinClamp:lo lodMaxClamp:hi atIndex:1];
			if (form == Several) [e setVertexSamplerStates:two lodMinClamps:los lodMaxClamps:his withRange:NSMakeRange(0, 2)];
			[e setVertexBytes:&a length:sizeof a atIndex:0];
		} else {
			[e setFragmentTexture:gTexture atIndex:0];
			if (form == Plain) [e setFragmentSamplerState:s atIndex:1];
			if (form == Clamped) [e setFragmentSamplerState:s lodMinClamp:lo lodMaxClamp:hi atIndex:1];
			if (form == Several) [e setFragmentSamplerStates:two lodMinClamps:los lodMaxClamps:his withRange:NSMakeRange(0, 2)];
			[e setFragmentBytes:&a length:sizeof a atIndex:0];
		}
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
		[e endEncoding];
	}
	dispatch_semaphore_t done = dispatch_semaphore_create(0);
	[b addCompletedHandler:^(id<MTLCommandBuffer> x) { dispatch_semaphore_signal(done); }];
	[b commit];
	BOOL ok = !dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC)) && b.status == MTLCommandBufferStatusCompleted;
	if (ok) {
		if (stage == Kernel)
			memcpy(got, out.contents, sizeof got);
		else
			[target getBytes:got bytesPerRow:64 fromRegion:MTLRegionMake2D(2, 2, 1, 1) mipmapLevel:0];
		ok = !memcmp(got, want, sizeof got);
	}
	gCases++, gWrong += !ok;
	printf("%s %s, %s, %s: %g %g %g %g", ok ? "ok  " : "FAIL", name, kStages[stage], kForms[form], got[0], got[1], got[2], got[3]);
	if (!ok) printf(", not %g %g %g %g", want[0], want[1], want[2], want[3]);
	printf("\n");
}

int main(void)
{
	NSError *error = nil;
	gDevice = MTLCreateSystemDefaultDevice(), gQueue = [gDevice newCommandQueue];
	id<MTLLibrary> library = [gDevice newLibraryWithSource:kSource options:nil error:&error];
	gKernel = library ? [gDevice newComputePipelineStateWithFunction:[library newFunctionWithName:@"k"] error:&error] : nil;
	for (int i = 0; i < 2 && gKernel; i++) {
		MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
		pd.vertexFunction = [library newFunctionWithName:i ? @"whole" : @"sampled"], pd.fragmentFunction = [library newFunctionWithName:i ? @"f" : @"passed"];
		pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA32Float;
		gDraw[i] = [gDevice newRenderPipelineStateWithDescriptor:pd error:&error];
	}
	if (!gKernel || !gDraw[0] || !gDraw[1]) { printf("FAIL no pipeline: %s\n", error.localizedDescription.UTF8String); return 1; }
	MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA32Float width:8 height:8 mipmapped:YES];
	td.mipmapLevelCount = 3, td.usage = MTLTextureUsageShaderRead, td.storageMode = MTLStorageModeShared;
	gTexture = [gDevice newTextureWithDescriptor:td];
	for (int l = 0; l < 3; l++) {
		float px[64][4] = { { 0 } };
		for (int i = 0; i < 64; i++)
			px[i][0] = px[i][3] = 0.25f * (l + 1);
		[gTexture replaceRegion:MTLRegionMake2D(0, 0, 8 >> l, 8 >> l) mipmapLevel:l withBytes:px bytesPerRow:16 * (8 >> l)];
	}
	const float level[3][4] = { { 0.25f, 0, 0, 0.25f }, { 0.5f, 0, 0, 0.5f }, { 0.75f, 0, 0, 0.75f } };
	static const float border[3][4] = { { 0, 0, 0, 0 }, { 0, 0, 0, 1 }, { 1, 1, 1, 1 } };
	static const char *const colours[] = { "border transparent black", "border opaque black", "border opaque white" };
	const A outside = { { -0.5f, 0.5f } }, inside = { { 0.5f, 0.5f } };
	for (int stage = Kernel; stage <= Fragment; stage++) {
		MTLSamplerDescriptor *d = [MTLSamplerDescriptor new];
		d.sAddressMode = d.tAddressMode = MTLSamplerAddressModeClampToBorderColor;
		for (int c = 0; c < 3; c++) {
			d.borderColor = (MTLSamplerBorderColor)c;
			check(colours[c], stage, Plain, d, outside, 0, 0, border[c]);
		}
		check("the same inside", stage, Plain, d, inside, 0, 0, level[0]);
		d.sAddressMode = d.tAddressMode = MTLSamplerAddressModeClampToZero;   // (always zeros)
		check("clamp to zero", stage, Plain, d, outside, 0, 0, border[0]);
		d = [MTLSamplerDescriptor new];
		d.mipFilter = MTLSamplerMipFilterNearest;
		A a = inside;
		for (int form = Clamped; form <= Several; form++) {
			a.lod = 0;
			check("level 0 clamped to 1..1", stage, form, d, a, 1, 1, level[1]);
			a.lod = 2;
			check("level 2 clamped to 0..1", stage, form, d, a, 0, 1, level[1]);
			check("level 2 clamped to 0..2", stage, form, d, a, 0, 2, level[2]);
		}
		check("level 2 with the sampler's own", stage, Plain, d, a, 0, 0, level[2]);
		d.lodMaxClamp = 1;
		check("level 2 with the sampler's own of 0..1", stage, Plain, d, a, 0, 0, level[1]);
	}
	printf("%d of %d cases wrong\n", gWrong, gCases);
	return gWrong != 0;
}
