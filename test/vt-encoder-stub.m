// vt-encoder-stub: proves VideoToolbox's private encoder plug-in interface (docs/vt-encoder-interface.md) on the rig.
// Registers a stub 'av01' encoder in the process with VTRegisterVideoEncoderWithInfo as a hardware encoder, makes a
// VTCompressionSession for it (hardware required, then not), encodes 3 NV12 frames; the stub logs every call VideoToolbox makes
// and emits a few fake bytes per frame through VTEncoderSessionEmitEncodedFrame. `vtstub apple` instead runs Apple's software
// AV1 encoder (AV1EncoderSW, gated by EnableAppleOnlySWAV1) and dumps what it produces, for reference.
//
// clang -arch x86_64 -mmacosx-version-min=11.0 -fobjc-arc -framework VideoToolbox -framework CoreMedia -framework CoreVideo \
//   -framework CoreFoundation -framework Foundation test/vt-encoder-stub.m -o vtstub
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <VideoToolbox/VideoToolbox.h>
#include <stddef.h>

#define LOG(...) do { fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } while (0)
static const CMVideoCodecType kAV1 = 'av01';

// ---- the private interface (read from AV1EncoderSW and VideoToolbox, Tahoe x86_64) -------------------------------------------
typedef struct OpaqueVTVideoEncoder *VTVideoEncoderRef;
typedef struct OpaqueVTEncoderSession *VTEncoderSessionRef;
typedef struct OpaqueVTEncoderFrame *VTEncoderFrameRef;
typedef struct OpaqueCMBaseObject *CMBaseObjectRef;
typedef const struct OpaqueCMBaseClassID *CMBaseClassID;

#pragma pack(push, 4)
typedef struct {
	uint32_t version;
	size_t derivedStorageSize;
	Boolean (*equal)(CMBaseObjectRef, CMBaseObjectRef);
	OSStatus (*invalidate)(CMBaseObjectRef);
	void (*finalize)(CMBaseObjectRef);
	CFStringRef (*copyDebugDesc)(CMBaseObjectRef);
	OSStatus (*copyProperty)(CMBaseObjectRef, CFStringRef, CFAllocatorRef, void *);   // +0x2c
	OSStatus (*setProperty)(CMBaseObjectRef, CFStringRef, CFTypeRef);                 // +0x34
	OSStatus (*notificationBarrier)(CMBaseObjectRef);
	const void *reserved[2];
} CMBaseClass;
_Static_assert(offsetof(CMBaseClass, copyProperty) == 0x2c && offsetof(CMBaseClass, setProperty) == 0x34, "VideoToolbox's offsets");

typedef struct {
	uint32_t version;   // AV1EncoderSW 3, VideoToolbox's paravirtual encoder 4
	OSStatus (*startSession)(VTVideoEncoderRef, VTEncoderSessionRef, CMVideoDimensions, CFAllocatorRef compressedDataAllocator);
	OSStatus (*encodeFrame)(VTVideoEncoderRef, VTEncoderFrameRef, CVImageBufferRef, CMTime pts, CMTime duration,
	                        CFDictionaryRef frameProperties, VTEncodeInfoFlags *infoFlagsOut);
	OSStatus (*completeFrames)(VTVideoEncoderRef, CMTime completeUntilPTS);
	OSStatus (*copySupportedPropertyDictionary)(VTVideoEncoderRef, CFDictionaryRef *);
	OSStatus (*setProperties)(VTVideoEncoderRef, CFDictionaryRef);
	OSStatus (*copySerializableProperties)(VTVideoEncoderRef, CFAllocatorRef, CFDictionaryRef *);
	OSStatus (*prepareToEncodeFrames)(VTVideoEncoderRef);                          // version >= 2
	OSStatus (*beginPass)(VTVideoEncoderRef, VTCompressionSessionOptionFlags, void *);   // version >= 2
	OSStatus (*endPass)(VTVideoEncoderRef, Boolean *furtherPassesRequested, void *);     // version >= 2
	const void *unknown9to13[5];                                                   // (null in every encoder read)
	const void *getSegmentRanges, *getSegmentsToReencode;                          // version >= 2 (distributed compression)
	const void *startTileSession, *prepareToEncodeTiles, *encodeTile, *completeTiles;   // version >= 3
	const void *encodeMultiImageFrame;                                             // version >= 4
} VTVideoEncoderClass;
#pragma pack(pop)
_Static_assert(offsetof(VTVideoEncoderClass, encodeFrame) == 0x0c && offsetof(VTVideoEncoderClass, endPass) == 0x44 &&
               offsetof(VTVideoEncoderClass, getSegmentRanges) == 0x74 && offsetof(VTVideoEncoderClass, startTileSession) == 0x84 &&
               offsetof(VTVideoEncoderClass, encodeMultiImageFrame) == 0xa4, "VideoToolbox's offsets");

typedef struct {
	const void *reserved;
	const CMBaseClass *baseClass;
	const VTVideoEncoderClass *derivedClass;
} CMBaseVTable;

CMBaseClassID VTVideoEncoderGetClassID(void);
CMBaseObjectRef VTVideoEncoderGetCMBaseObject(VTVideoEncoderRef);
OSStatus CMDerivedObjectCreate(CFAllocatorRef, const CMBaseVTable *, CMBaseClassID, CMBaseObjectRef *);
void *CMBaseObjectGetDerivedStorage(CMBaseObjectRef);
OSStatus VTEncoderSessionSetPixelBufferAttributes(VTEncoderSessionRef, CFDictionaryRef);
OSStatus VTEncoderSessionCreateVideoFormatDescription(VTEncoderSessionRef, CMVideoCodecType, int32_t, int32_t, CFDictionaryRef,
                                                      CMVideoFormatDescriptionRef *);
OSStatus VTEncoderSessionCreateCMBlockBuffer(VTEncoderSessionRef, size_t, CMBlockBufferRef *);
OSStatus VTEncoderSessionEmitEncodedFrame(VTEncoderSessionRef, VTEncoderFrameRef, OSStatus, VTEncodeInfoFlags, CMSampleBufferRef);
OSStatus VTRegisterVideoEncoderWithInfo(CMVideoCodecType, CFDictionaryRef, OSStatus (*)(FourCharCode, CFAllocatorRef, VTVideoEncoderRef *));
extern const CFStringRef kVTVideoEncoder_IsHardwareAccelerated, kVTVideoEncoder_Rating, kVTVideoEncoder_QualityRating,
	kVTVideoEncoder_EncoderNameKey, kVTVideoEncoder_CodecNameKey, kVTVideoEncoderSpecification_EnableAppleOnlySWAV1;

// ---- the stub encoder ---------------------------------------------------------------------------------------------------------
typedef struct {
	VTEncoderSessionRef session;
	CMVideoDimensions dims;
	CMVideoFormatDescriptionRef format;
	int frames;
} Stub;

static Stub *stub(VTVideoEncoderRef e) { return *(Stub **)CMBaseObjectGetDerivedStorage(VTVideoEncoderGetCMBaseObject(e)); }
static const char *desc(CFTypeRef v) {
	static char buf[4096];
	if (!v)
		return "(null)";
	CFStringRef s = CFCopyDescription(v);
	CFStringGetCString(s, buf, sizeof buf, kCFStringEncodingUTF8);
	CFRelease(s);
	for (char *p = buf; *p; p++)
		if (*p == '\n')
			*p = ' ';
	return buf;
}

static OSStatus invalidate(CMBaseObjectRef o) { LOG("stub: invalidate(%p)", o); return noErr; }
static void finalize(CMBaseObjectRef o) {
	LOG("stub: finalize(%p)", o);
	Stub *s = *(Stub **)CMBaseObjectGetDerivedStorage(o);
	if (s->format)
		CFRelease(s->format);
	free(s);
}
static CFStringRef copyDebugDesc(CMBaseObjectRef o) { return CFStringCreateWithFormat(NULL, NULL, CFSTR("<RDNA4 AV1 stub %p>"), o); }
static OSStatus copyProperty(CMBaseObjectRef o, CFStringRef key, CFAllocatorRef a, void *out) {
	LOG("stub: copyProperty(%p, %s)", o, desc(key));
	if (CFEqual(key, kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder)) {
		*(CFTypeRef *)out = kCFBooleanTrue;
		return noErr;
	}
	return kVTPropertyNotSupportedErr;
}
static OSStatus setProperty(CMBaseObjectRef o, CFStringRef key, CFTypeRef value) {
	LOG("stub: setProperty(%p, %s = %s)", o, [(__bridge NSString *)key UTF8String], desc(value));
	return noErr;
}

static OSStatus startSession(VTVideoEncoderRef e, VTEncoderSessionRef session, CMVideoDimensions dims, CFAllocatorRef alloc) {
	LOG("stub: startSession(%p, session %p, %dx%d, allocator %p)", e, session, dims.width, dims.height, alloc);
	Stub *s = stub(e);
	s->session = session;
	s->dims = dims;
	NSDictionary *attrs = @{ (id)kCVPixelBufferPixelFormatTypeKey : @[ @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
		                                                                @(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) ],
		                     (id)kCVPixelBufferIOSurfacePropertiesKey : @{} };
	OSStatus r = VTEncoderSessionSetPixelBufferAttributes(session, (__bridge CFDictionaryRef)attrs);
	LOG("stub:   VTEncoderSessionSetPixelBufferAttributes -> %d", (int)r);
	// av1C: marker+version 0x81, profile 0 / level 8 (4.0), tier 0, 8-bit 4:2:0, then a sequence header OBU would follow
	const uint8_t av1C[4] = { 0x81, 0x08, 0x0c, 0x00 };
	NSDictionary *ext = @{ (id)kCMFormatDescriptionExtension_FormatName : @"AV1",
		                   (id)kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms : @{ @"av1C" : [NSData dataWithBytes:av1C length:4] } };
	r = VTEncoderSessionCreateVideoFormatDescription(session, kAV1, dims.width, dims.height, (__bridge CFDictionaryRef)ext, &s->format);
	LOG("stub:   VTEncoderSessionCreateVideoFormatDescription -> %d (%p)", (int)r, s->format);
	return r;
}

static OSStatus encodeFrame(VTVideoEncoderRef e, VTEncoderFrameRef frame, CVImageBufferRef image, CMTime pts, CMTime duration,
                            CFDictionaryRef props, VTEncodeInfoFlags *flags) {
	Stub *s = stub(e);
	LOG("stub: encodeFrame(%p, frame %p, image %p %zux%zu '%.4s', pts %lld/%d, duration %lld/%d, props %s, flags %p)", e, frame, image,
	    CVPixelBufferGetWidth(image), CVPixelBufferGetHeight(image),
	    (char *)&(OSType){ CFSwapInt32HostToBig(CVPixelBufferGetPixelFormatType(image)) }, pts.value, pts.timescale, duration.value,
	    duration.timescale, desc(props), flags);
	// A temporal delimiter OBU then fake bytes ("RDNA4" and the frame number).
	uint8_t data[8] = { 0x12, 0x00, 'R', 'D', 'N', 'A', '4', (uint8_t)s->frames };
	CMBlockBufferRef block = NULL;
	OSStatus r = VTEncoderSessionCreateCMBlockBuffer(s->session, sizeof data, &block);
	if (!r)
		r = CMBlockBufferReplaceDataBytes(data, block, 0, sizeof data);
	CMSampleBufferRef sample = NULL;
	CMSampleTimingInfo timing = { duration, pts, kCMTimeInvalid };
	size_t size = sizeof data;
	if (!r)
		r = CMSampleBufferCreate(NULL, block, true, NULL, NULL, s->format, 1, 1, &timing, 1, &size, &sample);
	if (!r && s->frames) {
		CFMutableDictionaryRef a = (CFMutableDictionaryRef)CFArrayGetValueAtIndex(CMSampleBufferGetSampleAttachmentsArray(sample, true), 0);
		CFDictionarySetValue(a, kCMSampleAttachmentKey_NotSync, kCFBooleanTrue);
		CFDictionarySetValue(a, kCMSampleAttachmentKey_DependsOnOthers, kCFBooleanTrue);
	}
	s->frames++;
	OSStatus er = VTEncoderSessionEmitEncodedFrame(s->session, frame, r, 0, sample);
	LOG("stub:   built sample %d, VTEncoderSessionEmitEncodedFrame -> %d", (int)r, (int)er);
	if (block)
		CFRelease(block);
	if (sample)
		CFRelease(sample);
	return er;
}

static OSStatus completeFrames(VTVideoEncoderRef e, CMTime until) {
	LOG("stub: completeFrames(%p, until %lld/%d flags %u)", e, until.value, until.timescale, until.flags);
	return noErr;
}
static OSStatus copySupportedPropertyDictionary(VTVideoEncoderRef e, CFDictionaryRef *out) {
	LOG("stub: copySupportedPropertyDictionary(%p)", e);
	NSDictionary *rw = @{ (id)kVTPropertyReadWriteStatusKey : (id)kVTPropertyReadWriteStatus_ReadWrite };
	NSDictionary *d = @{
		(id)kVTCompressionPropertyKey_AverageBitRate : rw, (id)kVTCompressionPropertyKey_RealTime : rw,
		(id)kVTCompressionPropertyKey_MaxKeyFrameInterval : rw, (id)kVTCompressionPropertyKey_ExpectedFrameRate : rw,
		(id)kVTCompressionPropertyKey_ProfileLevel : rw, (id)kVTCompressionPropertyKey_Quality : rw,
		(id)kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder :
			@{ (id)kVTPropertyTypeKey : (id)kVTPropertyType_Boolean, (id)kVTPropertyReadWriteStatusKey : (id)kVTPropertyReadWriteStatus_ReadOnly },
	};
	*out = (CFDictionaryRef)CFBridgingRetain(d);
	return noErr;
}
static OSStatus setProperties(VTVideoEncoderRef e, CFDictionaryRef d) { LOG("stub: setProperties(%p, %s)", e, desc(d)); return noErr; }
static OSStatus copySerializableProperties(VTVideoEncoderRef e, CFAllocatorRef a, CFDictionaryRef *out) {
	LOG("stub: copySerializableProperties(%p)", e);
	*out = NULL;
	return kVTPropertyNotSupportedErr;
}
static OSStatus prepareToEncodeFrames(VTVideoEncoderRef e) { LOG("stub: prepareToEncodeFrames(%p)", e); return noErr; }

// Each class 4 bytes past an 8-byte boundary (as Apple's are), so its function pointers are 8-aligned.
#pragma pack(push, 4)
static const struct __attribute__((aligned(8))) {
	uint32_t pad0;
	CMBaseClass base;
	uint32_t pad1;
	VTVideoEncoderClass encoder;
} kClasses = {
	0,
	{ 1, sizeof(Stub *), NULL, invalidate, finalize, copyDebugDesc, copyProperty, setProperty, NULL, { 0 } },
	0,
	{ 3, startSession, encodeFrame, completeFrames, copySupportedPropertyDictionary, setProperties, copySerializableProperties,
	  prepareToEncodeFrames, NULL, NULL, { 0 } },
};
#pragma pack(pop)
static const CMBaseVTable kVTable = { NULL, &kClasses.base, &kClasses.encoder };

static OSStatus createInstance(FourCharCode codec, CFAllocatorRef alloc, VTVideoEncoderRef *out) {
	CMBaseObjectRef o = NULL;
	OSStatus r = CMDerivedObjectCreate(alloc, &kVTable, VTVideoEncoderGetClassID(), &o);
	LOG("stub: createInstance('%.4s', allocator %p) -> %d, encoder %p", (char *)&(FourCharCode){ CFSwapInt32HostToBig(codec) }, alloc, (int)r, o);
	if (r)
		return r;
	*(Stub **)CMBaseObjectGetDerivedStorage(o) = calloc(1, sizeof(Stub));
	*out = (VTVideoEncoderRef)o;
	return noErr;
}

// ---- the test -------------------------------------------------------------------------------------------------------------------
static int gSamples;

static void listEncoders(const char *when) {
	CFArrayRef list = NULL;
	VTCopyVideoEncoderList(NULL, &list);
	LOG("encoders for 'av01' %s:", when);
	for (NSDictionary *d in (__bridge NSArray *)list)
		if ([d[(id)kVTVideoEncoderList_CodecType] unsignedIntValue] == kAV1)
			LOG("  %s", desc((__bridge CFTypeRef)d));
	if (list)
		CFRelease(list);
}

static void output(void *refcon, void *frameRefcon, OSStatus status, VTEncodeInfoFlags flags, CMSampleBufferRef sample) {
	gSamples++;
	if (!sample) {
		LOG("output: frame %ld status %d flags 0x%x, no sample", (long)frameRefcon, (int)status, flags);
		return;
	}
	CMBlockBufferRef b = CMSampleBufferGetDataBuffer(sample);
	size_t n = CMBlockBufferGetDataLength(b);
	uint8_t bytes[40] = { 0 };
	CMBlockBufferCopyDataBytes(b, 0, n < sizeof bytes ? n : sizeof bytes, bytes);
	char hex[128] = "";
	for (size_t i = 0; i < n && i < sizeof bytes; i++)
		snprintf(hex + 3 * i, 4, "%02x ", bytes[i]);
	CFArrayRef att = CMSampleBufferGetSampleAttachmentsArray(sample, false);
	CMTime pts = CMSampleBufferGetPresentationTimeStamp(sample);
	LOG("output: frame %ld status %d flags 0x%x, %zu bytes [%s], pts %lld/%d, attachments %s", (long)frameRefcon, (int)status, flags, n,
	    hex, pts.value, pts.timescale, att && CFArrayGetCount(att) ? desc(CFArrayGetValueAtIndex(att, 0)) : "none");
	if (frameRefcon == 0)
		LOG("output: format %s", desc(CMSampleBufferGetFormatDescription(sample)));
}

static void run(const char *name, NSDictionary *spec) {
	LOG("---- session: %s, spec %s", name, desc((__bridge CFTypeRef)spec));
	VTCompressionSessionRef cs = NULL;
	OSStatus r = VTCompressionSessionCreate(NULL, 1280, 720, kAV1, (__bridge CFDictionaryRef)spec, NULL, NULL, output, NULL, &cs);
	LOG("VTCompressionSessionCreate -> %d", (int)r);
	if (r)
		return;
	CFTypeRef v = NULL;
	VTSessionCopyProperty(cs, kVTCompressionPropertyKey_EncoderID, NULL, &v);
	LOG("EncoderID = %s", desc(v));
	if (v)
		CFRelease(v);
	v = NULL;
	VTSessionCopyProperty(cs, kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder, NULL, &v);
	LOG("UsingHardwareAcceleratedVideoEncoder = %s", desc(v));
	if (v)
		CFRelease(v);
	CFDictionaryRef supported = NULL;
	VTSessionCopySupportedPropertyDictionary(cs, &supported);
	LOG("supported keys: %s", supported ? [[[(__bridge NSDictionary *)supported allKeys] componentsJoinedByString:@" "] UTF8String] : "none");
	if (supported)
		CFRelease(supported);
	VTSessionSetProperty(cs, kVTCompressionPropertyKey_RealTime, kCFBooleanTrue);
	VTSessionSetProperty(cs, kVTCompressionPropertyKey_AverageBitRate, (__bridge CFTypeRef) @4000000);
	VTSessionSetProperty(cs, kVTCompressionPropertyKey_MaxKeyFrameInterval, (__bridge CFTypeRef) @60);
	VTSessionSetProperty(cs, kVTCompressionPropertyKey_ExpectedFrameRate, (__bridge CFTypeRef) @30);
	r = VTCompressionSessionPrepareToEncodeFrames(cs);
	LOG("VTCompressionSessionPrepareToEncodeFrames -> %d", (int)r);
	gSamples = 0;
	for (long i = 0; i < 3; i++) {
		CVPixelBufferRef pb = NULL;
		CVPixelBufferCreate(NULL, 1280, 720, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
		                    (__bridge CFDictionaryRef) @{ (id)kCVPixelBufferIOSurfacePropertiesKey : @{} }, &pb);
		CVPixelBufferLockBaseAddress(pb, 0);
		uint8_t *y = CVPixelBufferGetBaseAddressOfPlane(pb, 0);   // a gradient moving 8 pixels a frame
		for (size_t row = 0, stride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0); row < 720; row++)
			for (size_t x = 0; x < 1280; x++)
				y[row * stride + x] = (uint8_t)(16 + ((x + row + 8 * i) & 0x7f));
		memset(CVPixelBufferGetBaseAddressOfPlane(pb, 1), 128, CVPixelBufferGetBytesPerRowOfPlane(pb, 1) * 360);
		CVPixelBufferUnlockBaseAddress(pb, 0);
		VTEncodeInfoFlags flags = 0;
		r = VTCompressionSessionEncodeFrame(cs, pb, CMTimeMake(i, 30), CMTimeMake(1, 30), NULL, (void *)i, &flags);
		LOG("VTCompressionSessionEncodeFrame(%ld) -> %d flags 0x%x", i, (int)r, flags);
		CVPixelBufferRelease(pb);
	}
	r = VTCompressionSessionCompleteFrames(cs, kCMTimeInvalid);
	LOG("VTCompressionSessionCompleteFrames -> %d; %d samples received", (int)r, gSamples);
	VTCompressionSessionInvalidate(cs);
	CFRelease(cs);
}

int main(int argc, char **argv) {
	@autoreleasepool {
		BOOL apple = argc > 1 && !strcmp(argv[1], "apple");
		listEncoders("before registering");
		if (apple) {
			run("Apple's SW AV1", @{ (id)kVTVideoEncoderSpecification_EnableAppleOnlySWAV1 : @YES });
			return 0;
		}
		NSDictionary *info = @{
			@"CMClassImplementationID" : @"com.amd.rdna4.videoencoder.av1.stub",
			(id)kVTVideoEncoder_EncoderNameKey : @"RDNA4 AV1 (HW stub)",
			(id)kVTVideoEncoder_CodecNameKey : @"AV1",
			(id)kVTVideoEncoder_IsHardwareAccelerated : @YES,
			(id)kVTVideoEncoder_Rating : @400,
			(id)kVTVideoEncoder_QualityRating : @90,
		};
		OSStatus r = VTRegisterVideoEncoderWithInfo(kAV1, (__bridge CFDictionaryRef)info, createInstance);
		LOG("VTRegisterVideoEncoderWithInfo -> %d", (int)r);
		listEncoders("after registering");
		run("hardware required", @{ (id)kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder : @YES });
		int required = gSamples;
		run("no requirement", @{});
		LOG("RESULT: %s (%d samples with hardware required, %d without)", required == 3 && gSamples == 3 ? "PASS" : "FAIL", required, gSamples);
		return required == 3 && gSamples == 3 ? 0 : 1;
	}
}
