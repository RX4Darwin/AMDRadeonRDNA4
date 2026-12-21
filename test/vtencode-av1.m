// vtencode-av1: the driver's AV1 encoder through VideoToolbox, as an app reaches it: a Metal device first (which registers the
// driver's encoder in the process, RDNA4VA.mm), then a VTCompressionSession for 'av01' with hardware required. Raw NV12 frames in,
// an .obu file out (a temporal delimiter before each sample), or with an .mp4 name an MP4 written by AVAssetWriter from the samples
// as they are (the encoder's av1C in the sample description), to decode back and compare.
//
//   clang -arch x86_64 -mmacosx-version-min=13.0 -fobjc-arc -framework VideoToolbox -framework CoreMedia -framework CoreVideo \
//       -framework Metal -framework AVFoundation -framework Foundation test/vtencode-av1.m -o vtencode-av1
//   vtencode-av1 in.nv12 1280x720 out.obu|out.mp4 [kbps=N] [frames=N] [gop=N]
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <VideoToolbox/VideoToolbox.h>

static FILE *gOut;
static AVAssetWriter *gWriter;
static AVAssetWriterInput *gInput;
static int gSamples, gKeys;
static size_t gBytes;

static void output(void *refcon, void *frameRefcon, OSStatus status, VTEncodeInfoFlags flags, CMSampleBufferRef sample) {
	if (status || !sample) {
		fprintf(stderr, "vtencode-av1: frame %ld: status %d\n", (long)frameRefcon, (int)status);
		return;
	}
	CFArrayRef att = CMSampleBufferGetSampleAttachmentsArray(sample, false);
	const bool notSync = att && CFDictionaryGetValue(CFArrayGetValueAtIndex(att, 0), kCMSampleAttachmentKey_NotSync) == kCFBooleanTrue;
	CMBlockBufferRef b = CMSampleBufferGetDataBuffer(sample);
	const size_t n = CMBlockBufferGetDataLength(b);
	gSamples++, gKeys += !notSync, gBytes += n;
	if (gWriter) {
		if (!gInput) {
			gInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:nil
			                                          sourceFormatHint:CMSampleBufferGetFormatDescription(sample)];
			gInput.expectsMediaDataInRealTime = YES;
			[gWriter addInput:gInput];
			[gWriter startWriting];
			[gWriter startSessionAtSourceTime:CMSampleBufferGetPresentationTimeStamp(sample)];
		}
		while (!gInput.readyForMoreMediaData)
			usleep(1000);
		if (![gInput appendSampleBuffer:sample])
			fprintf(stderr, "vtencode-av1: append: %s\n", gWriter.error.description.UTF8String);
		return;
	}
	NSMutableData *d = [NSMutableData dataWithLength:n];
	CMBlockBufferCopyDataBytes(b, 0, n, d.mutableBytes);
	static const uint8_t td[2] = { 0x12, 0x00 };
	fwrite(td, 1, 2, gOut);
	fwrite(d.bytes, 1, n, gOut);
}

int main(int argc, char **argv) {
	@autoreleasepool {
		int w = 0, h = 0, kbps = 0, frames = 1 << 30, gop = 60;
		if (argc < 4 || sscanf(argv[2], "%dx%d", &w, &h) != 2) {
			fprintf(stderr, "usage: vtencode-av1 in.nv12 WxH out.obu [kbps=N] [frames=N] [gop=N]\n");
			return 2;
		}
		for (int i = 4; i < argc; i++)
			sscanf(argv[i], "kbps=%d", &kbps), sscanf(argv[i], "frames=%d", &frames), sscanf(argv[i], "gop=%d", &gop);
		id<MTLDevice> device = MTLCreateSystemDefaultDevice();
		fprintf(stderr, "vtencode-av1: Metal device %s\n", device.name.UTF8String);
		FILE *in = fopen(argv[1], "rb");
		if (strstr(argv[3], ".mp4")) {
			unlink(argv[3]);
			gWriter = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:@(argv[3])] fileType:AVFileTypeMPEG4 error:nil];
		} else {
			gOut = fopen(argv[3], "wb");
		}
		if (!in || (!gOut && !gWriter))
			return perror("vtencode-av1"), 1;
		NSDictionary *spec = @{ (id)kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder : @YES };
		VTCompressionSessionRef s = NULL;
		OSStatus r = VTCompressionSessionCreate(NULL, w, h, kCMVideoCodecType_AV1, (__bridge CFDictionaryRef)spec, NULL, NULL, output, NULL, &s);
		if (r) {
			fprintf(stderr, "vtencode-av1: no AV1 session: %d\n", (int)r);
			return 1;
		}
		CFTypeRef id_ = NULL, hw = NULL;
		VTSessionCopyProperty(s, kVTCompressionPropertyKey_EncoderID, NULL, &id_);
		VTSessionCopyProperty(s, kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder, NULL, &hw);
		NSLog(@"encoder %@, hardware %@", id_, hw);
		if (kbps)
			VTSessionSetProperty(s, kVTCompressionPropertyKey_AverageBitRate, (__bridge CFNumberRef)@(kbps * 1000));
		VTSessionSetProperty(s, kVTCompressionPropertyKey_MaxKeyFrameInterval, (__bridge CFNumberRef)@(gop));
		VTSessionSetProperty(s, kVTCompressionPropertyKey_ExpectedFrameRate, (__bridge CFNumberRef)@30);
		VTSessionSetProperty(s, kVTCompressionPropertyKey_RealTime, kCFBooleanTrue);
		const size_t frameBytes = (size_t)w * h * 3 / 2;
		NSMutableData *buf = [NSMutableData dataWithLength:frameBytes];
		NSDictionary *attrs = @{ (id)kCVPixelBufferIOSurfacePropertiesKey : @{} };
		const NSTimeInterval began = [NSDate timeIntervalSinceReferenceDate];
		int n = 0;
		for (; n < frames && fread(buf.mutableBytes, 1, frameBytes, in) == frameBytes; n++) {
			CVPixelBufferRef pb = NULL;
			CVPixelBufferCreate(NULL, w, h, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, (__bridge CFDictionaryRef)attrs, &pb);
			CVPixelBufferLockBaseAddress(pb, 0);
			const uint8_t *src = buf.bytes;
			for (size_t p = 0; p < 2; p++) {
				uint8_t *dst = CVPixelBufferGetBaseAddressOfPlane(pb, p);
				for (int y = 0; y < (p ? h / 2 : h); y++, src += w)
					memcpy(dst + y * CVPixelBufferGetBytesPerRowOfPlane(pb, p), src, w);
			}
			CVPixelBufferUnlockBaseAddress(pb, 0);
			r = VTCompressionSessionEncodeFrame(s, pb, CMTimeMake(n, 30), CMTimeMake(1, 30), NULL, (void *)(long)n, NULL);
			CVPixelBufferRelease(pb);
			if (r) {
				fprintf(stderr, "vtencode-av1: frame %d: %d\n", n, (int)r);
				break;
			}
		}
		VTCompressionSessionCompleteFrames(s, kCMTimeInvalid);
		const double seconds = [NSDate timeIntervalSinceReferenceDate] - began;
		VTCompressionSessionInvalidate(s);
		if (gWriter) {
			[gInput markAsFinished];
			dispatch_semaphore_t done = dispatch_semaphore_create(0);
			[gWriter finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
			dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
			if (gWriter.status != AVAssetWriterStatusCompleted)
				fprintf(stderr, "vtencode-av1: writer: %s\n", gWriter.error.description.UTF8String);
		} else {
			fclose(gOut);
		}
		fprintf(stderr, "vtencode-av1: %d frames in, %d samples (%d key), %zu bytes, %.1f fps\n", n, gSamples, gKeys, gBytes,
		        seconds > 0 ? n / seconds : 0);
		return gSamples == n && n ? 0 : 1;
	}
}
