// RDNA4VTEncoder: the driver's AV1 encoder for VideoToolbox, on the card's VCN through RADV (RDNA4Encoder). The Metal driver
// registers it in each process that makes our Metal device, with the decoders (RDNA4VA.mm registerDecoders), as a hardware encoder:
// VideoToolbox lists no other 'av01' encoder (Apple's software AV1 encoder only with EnableAppleOnlySWAV1), so a session for AV1
// gets this one. The interface is private, read from AV1EncoderSW and VideoToolbox (docs/vt-encoder-interface.md; proven by
// test/vt-encoder-stub.m). Encoding is synchronous inside encodeFrame: I and P frames, 8-bit 4:2:0 (NV12) sources, VCN's rate
// control at the session's AverageBitRate, else a constant q index from Quality. Samples are low-overhead OBUs (key frames lead with
// the sequence header), described by an av1C atom.
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <VideoToolbox/VideoToolbox.h>

#include "RDNA4Encoder.h"
#include "RDNA4VkVideo.h"

#include <memory>
#include <mutex>
#include <stddef.h>
#include <vector>

#define LOG(...) VKV_LOG("vt encode: " __VA_ARGS__)

extern "C" {
typedef struct OpaqueVTVideoEncoder *VTVideoEncoderRef;
typedef struct OpaqueVTEncoderSession *VTEncoderSessionRef;
typedef struct OpaqueVTEncoderFrame *VTEncoderFrameRef;
typedef struct OpaqueCMBaseObject *CMBaseObjectRef;
typedef const struct OpaqueCMBaseClassID *CMBaseClassID;

#pragma pack(push, 4)
struct CMBaseClass {
	uint32_t version;
	size_t derivedStorageSize;
	Boolean (*equal)(CMBaseObjectRef, CMBaseObjectRef);
	OSStatus (*invalidate)(CMBaseObjectRef);
	void (*finalize)(CMBaseObjectRef);
	CFStringRef (*copyDebugDesc)(CMBaseObjectRef);
	OSStatus (*copyProperty)(CMBaseObjectRef, CFStringRef, CFAllocatorRef, void *);
	OSStatus (*setProperty)(CMBaseObjectRef, CFStringRef, CFTypeRef);
	OSStatus (*notificationBarrier)(CMBaseObjectRef);
	const void *reserved[2];
};
struct VTVideoEncoderClass {
	uint32_t version;
	OSStatus (*startSession)(VTVideoEncoderRef, VTEncoderSessionRef, CMVideoDimensions, CFAllocatorRef);
	OSStatus (*encodeFrame)(VTVideoEncoderRef, VTEncoderFrameRef, CVImageBufferRef, CMTime, CMTime, CFDictionaryRef, VTEncodeInfoFlags *);
	OSStatus (*completeFrames)(VTVideoEncoderRef, CMTime);
	OSStatus (*copySupportedPropertyDictionary)(VTVideoEncoderRef, CFDictionaryRef *);
	OSStatus (*setProperties)(VTVideoEncoderRef, CFDictionaryRef);
	OSStatus (*copySerializableProperties)(VTVideoEncoderRef, CFAllocatorRef, CFDictionaryRef *);
	OSStatus (*prepareToEncodeFrames)(VTVideoEncoderRef);
	const void *rest[14];   // (passes, segments, tiles, multi-image: not offered)
};
#pragma pack(pop)
static_assert(offsetof(CMBaseClass, copyProperty) == 0x2c && offsetof(CMBaseClass, setProperty) == 0x34, "VideoToolbox's offsets");
static_assert(offsetof(VTVideoEncoderClass, encodeFrame) == 0x0c && offsetof(VTVideoEncoderClass, prepareToEncodeFrames) == 0x34,
              "VideoToolbox's offsets");
struct CMBaseVTable {
	const void *reserved;
	const CMBaseClass *baseClass;
	const VTVideoEncoderClass *derivedClass;
};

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
extern const CFStringRef kVTVideoEncoder_IsHardwareAccelerated, kVTVideoEncoder_Rating;
}

namespace {

struct Encoder {
	std::mutex lock;
	VTEncoderSessionRef session = nullptr;
	CMVideoDimensions dims {};
	enc::Config config;
	double quality = -1;   // (0..1 from Quality; -1: not set)
	bool forceKey = false;
	std::unique_ptr<enc::Encoder> coder;
	CMVideoFormatDescriptionRef format = nullptr;
	uint32_t frames = 0;
};

Encoder *encoderOf(VTVideoEncoderRef e) {
	return *static_cast<Encoder **>(CMBaseObjectGetDerivedStorage(VTVideoEncoderGetCMBaseObject(e)));
}

uint32_t number(CFTypeRef v, uint32_t otherwise) {
	int64_t n;
	return v && CFGetTypeID(v) == CFNumberGetTypeID() && CFNumberGetValue(CFNumberRef(v), kCFNumberSInt64Type, &n) && n > 0 ? uint32_t(n) : otherwise;
}

OSStatus invalidate(CMBaseObjectRef) { return noErr; }

void finalize(CMBaseObjectRef o) {
	Encoder *e = *static_cast<Encoder **>(CMBaseObjectGetDerivedStorage(o));
	if (e->format)
		CFRelease(e->format);
	delete e;
}

CFStringRef copyDebugDesc(CMBaseObjectRef o) { return CFStringCreateWithFormat(nullptr, nullptr, CFSTR("<RDNA4 AV1 encoder %p>"), o); }

OSStatus copyProperty(CMBaseObjectRef, CFStringRef key, CFAllocatorRef, void *out) {
	if (CFEqual(key, kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder)) {
		*static_cast<CFTypeRef *>(out) = kCFBooleanTrue;
		return noErr;
	}
	return kVTPropertyNotSupportedErr;
}

OSStatus setProperty(CMBaseObjectRef o, CFStringRef key, CFTypeRef value) {
	Encoder *e = *static_cast<Encoder **>(CMBaseObjectGetDerivedStorage(o));
	std::lock_guard<std::mutex> g(e->lock);
	enc::Config &c = e->config;
	if (CFEqual(key, kVTCompressionPropertyKey_AverageBitRate))
		c.bitrate = number(value, 0);
	else if (CFEqual(key, kVTCompressionPropertyKey_MaxKeyFrameInterval))
		c.keyInterval = number(value, c.keyInterval);
	else if (CFEqual(key, kVTCompressionPropertyKey_ExpectedFrameRate))
		c.fpsNum = number(value, c.fpsNum), c.fpsDen = 1;
	else if (CFEqual(key, kVTCompressionPropertyKey_Quality) && value && CFGetTypeID(value) == CFNumberGetTypeID())
		CFNumberGetValue(CFNumberRef(value), kCFNumberDoubleType, &e->quality);
	else if (CFEqual(key, kVTCompressionPropertyKey_ColorPrimaries) && value)
		c.primaries = uint8_t(CVColorPrimariesGetIntegerCodePointForString(CFStringRef(value)));
	else if (CFEqual(key, kVTCompressionPropertyKey_TransferFunction) && value)
		c.transfer = uint8_t(CVTransferFunctionGetIntegerCodePointForString(CFStringRef(value)));
	else if (CFEqual(key, kVTCompressionPropertyKey_YCbCrMatrix) && value)
		c.matrix = uint8_t(CVYCbCrMatrixGetIntegerCodePointForString(CFStringRef(value)));
	else if (!CFEqual(key, kVTCompressionPropertyKey_RealTime))   // (always real time)
		return kVTPropertyNotSupportedErr;
	return noErr;
}

OSStatus startSession(VTVideoEncoderRef ref, VTEncoderSessionRef session, CMVideoDimensions dims, CFAllocatorRef) {
	Encoder *e = encoderOf(ref);
	e->session = session;
	e->dims = dims;
	NSDictionary *attrs = @{ (id)kCVPixelBufferPixelFormatTypeKey : @[ @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange),
		                                                                @(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) ],
		                     (id)kCVPixelBufferIOSurfacePropertiesKey : @{} };
	return VTEncoderSessionSetPixelBufferAttributes(session, (__bridge CFDictionaryRef)attrs);
}

// The VCN session, at the first frame (the session's properties are all set by then), and the format description with its av1C:
// marker/version, seq_profile (Main) and level, 8-bit 4:2:0 with chroma position unknown, then the sequence header OBU.
OSStatus makeCoder(Encoder *e, bool fullRange) {
	enc::Config &c = e->config;
	c.av1 = true;
	c.width = uint32_t(e->dims.width);
	c.height = uint32_t(e->dims.height);
	c.fullRange = fullRange;
	if (!c.bitrate && e->quality >= 0)
		c.qp = uint32_t(40 - 24 * std::min(1.0, e->quality));   // (Quality 0..1 to QP 40..16, five times that as AV1's q index)
	e->coder = std::make_unique<enc::Encoder>(c);
	if (!e->coder->ready()) {
		LOG("no AV1 session for %dx%d", e->dims.width, e->dims.height);
		e->coder.reset();
		return kVTVideoEncoderMalfunctionErr;
	}
	const std::vector<uint8_t> &seq = e->coder->parameterSets();
	NSMutableData *av1C = [NSMutableData dataWithBytes:(const uint8_t[]){ 0x81, e->coder->level(), 0x0c, 0x00 } length:4];
	[av1C appendBytes:seq.data() length:seq.size()];
	NSMutableDictionary *ext = [@{ (id)kCMFormatDescriptionExtension_FormatName : @"AV1",
		                           (id)kCMFormatDescriptionExtension_FullRangeVideo : @(fullRange),
		                           (id)kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms : @{ @"av1C" : av1C } } mutableCopy];
	ext[(id)kCMFormatDescriptionExtension_ColorPrimaries] = (__bridge id)CVColorPrimariesGetStringForIntegerCodePoint(c.primaries);
	ext[(id)kCMFormatDescriptionExtension_TransferFunction] = (__bridge id)CVTransferFunctionGetStringForIntegerCodePoint(c.transfer);
	ext[(id)kCMFormatDescriptionExtension_YCbCrMatrix] = (__bridge id)CVYCbCrMatrixGetStringForIntegerCodePoint(c.matrix);
	OSStatus r = VTEncoderSessionCreateVideoFormatDescription(e->session, kCMVideoCodecType_AV1, e->dims.width, e->dims.height,
	                                                          (__bridge CFDictionaryRef)ext, &e->format);
	LOG("AV1 %dx%d, %llu bit/s (QP %u), key interval %u: format %d", e->dims.width, e->dims.height, c.bitrate, c.qp, c.keyInterval, int(r));
	return r;
}

OSStatus encodeFrame(VTVideoEncoderRef ref, VTEncoderFrameRef frame, CVImageBufferRef image, CMTime pts, CMTime duration,
                     CFDictionaryRef props, VTEncodeInfoFlags *) {
	Encoder *e = encoderOf(ref);
	std::lock_guard<std::mutex> g(e->lock);
	IOSurfaceRef surface = CVPixelBufferGetIOSurface(image);
	OSStatus r = surface ? noErr : kVTPixelTransferNotSupportedErr;
	if (!r && !e->coder)
		r = makeCoder(e, CVPixelBufferGetPixelFormatType(image) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange);
	std::vector<uint8_t> bits;
	bool key = false;
	const bool force = props && CFDictionaryGetValue(props, kVTEncodeFrameOptionKey_ForceKeyFrame) == kCFBooleanTrue;
	if (!r && !e->coder->encode(surface, force, bits, key))
		r = kVTVideoEncoderMalfunctionErr;
	CMBlockBufferRef block = nullptr;
	CMSampleBufferRef sample = nullptr;
	if (!r)
		r = VTEncoderSessionCreateCMBlockBuffer(e->session, bits.size(), &block);
	if (!r)
		r = CMBlockBufferReplaceDataBytes(bits.data(), block, 0, bits.size());
	const CMSampleTimingInfo timing { duration, pts, kCMTimeInvalid };
	const size_t size = bits.size();
	if (!r)
		r = CMSampleBufferCreate(nullptr, block, true, nullptr, nullptr, e->format, 1, 1, &timing, 1, &size, &sample);
	if (!r && !key) {
		auto a = CFMutableDictionaryRef(CFArrayGetValueAtIndex(CMSampleBufferGetSampleAttachmentsArray(sample, true), 0));
		CFDictionarySetValue(a, kCMSampleAttachmentKey_NotSync, kCFBooleanTrue);
		CFDictionarySetValue(a, kCMSampleAttachmentKey_DependsOnOthers, kCFBooleanTrue);
	}
	if (r && !e->frames)
		LOG("first frame not encoded: %d", int(r));
	e->frames++;
	const OSStatus emitted = VTEncoderSessionEmitEncodedFrame(e->session, frame, r, 0, sample);
	if (block)
		CFRelease(block);
	if (sample)
		CFRelease(sample);
	return r ? r : emitted;
}

OSStatus completeFrames(VTVideoEncoderRef, CMTime) { return noErr; }   // (every frame is emitted inside encodeFrame)

OSStatus copySupportedPropertyDictionary(VTVideoEncoderRef, CFDictionaryRef *out) {
	static CFDictionaryRef supported = [] {   // (VideoToolbox asks for it dozens of times a session)
		NSDictionary *rw = @{ (id)kVTPropertyReadWriteStatusKey : (id)kVTPropertyReadWriteStatus_ReadWrite };
		NSDictionary *d = @{
			(id)kVTCompressionPropertyKey_AverageBitRate : rw, (id)kVTCompressionPropertyKey_RealTime : rw,
			(id)kVTCompressionPropertyKey_MaxKeyFrameInterval : rw, (id)kVTCompressionPropertyKey_ExpectedFrameRate : rw,
			(id)kVTCompressionPropertyKey_Quality : rw, (id)kVTCompressionPropertyKey_ColorPrimaries : rw,
			(id)kVTCompressionPropertyKey_TransferFunction : rw, (id)kVTCompressionPropertyKey_YCbCrMatrix : rw,
			(id)kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder :
				@{ (id)kVTPropertyTypeKey : (id)kVTPropertyType_Boolean, (id)kVTPropertyReadWriteStatusKey : (id)kVTPropertyReadWriteStatus_ReadOnly },
		};
		return CFDictionaryRef(CFBridgingRetain(d));
	}();
	*out = CFDictionaryRef(CFRetain(supported));
	return noErr;
}

OSStatus setProperties(VTVideoEncoderRef ref, CFDictionaryRef d) {
	CFDictionaryApplyFunction(d, [](const void *k, const void *v, void *o) {
		setProperty(CMBaseObjectRef(o), CFStringRef(k), CFTypeRef(v));
	}, VTVideoEncoderGetCMBaseObject(ref));
	return noErr;
}

OSStatus copySerializableProperties(VTVideoEncoderRef, CFAllocatorRef, CFDictionaryRef *out) {
	*out = nullptr;
	return kVTPropertyNotSupportedErr;
}

OSStatus prepareToEncodeFrames(VTVideoEncoderRef) { return noErr; }

// Each class 4 bytes past an 8-byte boundary (as Apple's are), so its function pointers are 8-aligned.
#pragma pack(push, 4)
const struct __attribute__((aligned(8))) {
	uint32_t pad0;
	CMBaseClass base;
	uint32_t pad1;
	VTVideoEncoderClass encoder;
} kClasses = {
	0,
	{ 1, sizeof(Encoder *), nullptr, invalidate, finalize, copyDebugDesc, copyProperty, setProperty, nullptr, {} },
	0,
	{ 3, startSession, encodeFrame, completeFrames, copySupportedPropertyDictionary, setProperties, copySerializableProperties,
	  prepareToEncodeFrames, {} },
};
#pragma pack(pop)
const CMBaseVTable kVTable { nullptr, &kClasses.base, &kClasses.encoder };

OSStatus createInstance(FourCharCode, CFAllocatorRef alloc, VTVideoEncoderRef *out) {
	CMBaseObjectRef o = nullptr;
	if (OSStatus r = CMDerivedObjectCreate(alloc, &kVTable, VTVideoEncoderGetClassID(), &o))
		return r;
	*static_cast<Encoder **>(CMBaseObjectGetDerivedStorage(o)) = new Encoder;
	*out = reinterpret_cast<VTVideoEncoderRef>(o);
	return noErr;
}

} // namespace

// The AV1 encoder registered in this process as a hardware encoder (the Metal driver's registerDecoders, RDNA4VA.mm).
extern "C" __attribute__((visibility("default"))) OSStatus RDNA4RegisterVideoEncoder(FourCharCode codec) {
	if (codec != kCMVideoCodecType_AV1)   // (RADV is opened by the first session, not here: this runs in every Metal process)
		return kVTCouldNotFindVideoEncoderErr;
	NSDictionary *info = @{ @"CMClassImplementationID" : @"com.rx4darwin.rdna4.av1encoder",
		                    (__bridge id)kVTVideoEncoder_IsHardwareAccelerated : @YES, (__bridge id)kVTVideoEncoder_Rating : @400 };
	return VTRegisterVideoEncoderWithInfo(codec, (__bridge CFDictionaryRef)info, createInstance);
}
