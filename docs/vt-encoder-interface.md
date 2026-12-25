# VideoToolbox's video encoder plug-in interface (macOS Tahoe 26, x86_64)

The SDK has no headers for this interface. I read it from Apple's `AV1EncoderSW.bundle` (x86_64 slice, macOS 26.5.2) and from
VideoToolbox in the x86_64 dyld shared cache (extracted with `ipsw dyld extract`, disassembled with `otool -tvV`). The
paravirtual encoder built into VideoToolbox (`VTVPParavirtualized*VideoEncoder_CreateInstance`) logs each of its slot functions
by name ("ParavirtualizedVideoEncoder_StartSession", ...). The paravirtualization host (`VTParavirtualizationHostEncoder`)
calls every slot with the argument layout spelled out in its own error strings. Those two sources gave the names; the call
sites gave the arguments. `test/vt-encoder-stub.m` then registered a stub encoder and ran it on the rig (Tahoe 26.6.2, 25G83).

## Object and classes

An encoder is a CMBaseObject made by `CMDerivedObjectCreate(allocator, &vtable, VTVideoEncoderGetClassID(), &obj)`, exactly
as decoders are (`src/gpubundle/vcn/videotoolbox/RDNA4VTDecoder.mm`). `vtable = { NULL, &baseClass, &encoderClass }`, and both classes
are packed to 4 bytes. `CMBaseClass` is the same struct the decoder uses: AV1EncoderSW has version 1 and
`derivedStorageSize` 8. VideoToolbox sets properties one key at a time through `setProperty` (+0x34) and reads them through
`copyProperty` (+0x2c). AV1EncoderSW leaves `setProperties` empty. `kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder`
is answered by the encoder's `copyProperty` (seen on the rig).

The offsets below are measured from the start of the encoder class (the version field), x86_64:

```c
typedef struct OpaqueVTVideoEncoder *VTVideoEncoderRef;
typedef struct OpaqueVTEncoderSession *VTEncoderSessionRef;
typedef struct OpaqueVTEncoderFrame *VTEncoderFrameRef;
#pragma pack(push, 4)
typedef struct {
	uint32_t version;   // +0x00: AV1EncoderSW 3, VideoToolbox's paravirtual encoder 4
	OSStatus (*startSession)(VTVideoEncoderRef, VTEncoderSessionRef, CMVideoDimensions dims,           // +0x04
	                         CFAllocatorRef compressedDataAllocator);
	OSStatus (*encodeFrame)(VTVideoEncoderRef, VTEncoderFrameRef frame, CVImageBufferRef, CMTime pts,  // +0x0c
	                        CMTime duration, CFDictionaryRef frameProperties, VTEncodeInfoFlags *infoFlagsOut);
	OSStatus (*completeFrames)(VTVideoEncoderRef, CMTime completeUntilPTS);                             // +0x14
	OSStatus (*copySupportedPropertyDictionary)(VTVideoEncoderRef, CFDictionaryRef *);                 // +0x1c
	OSStatus (*setProperties)(VTVideoEncoderRef, CFDictionaryRef);                                     // +0x24
	OSStatus (*copySerializableProperties)(VTVideoEncoderRef, CFAllocatorRef, CFDictionaryRef *);     // +0x2c
	OSStatus (*prepareToEncodeFrames)(VTVideoEncoderRef);                                              // +0x34  v>=2
	OSStatus (*beginPass)(VTVideoEncoderRef, VTCompressionSessionOptionFlags, void *);                 // +0x3c  v>=2
	OSStatus (*endPass)(VTVideoEncoderRef, Boolean *furtherPassesRequested, void *);                   // +0x44  v>=2
	const void *unknown[5];                    // +0x4c..+0x6c: empty in both encoders read; not called by the paths read
	const void *getSegmentRanges;              // +0x74  v>=2 (VTDistributedCompressionGetSegmentRanges)
	const void *getSegmentsToReencode;         // +0x7c  v>=2 (VTDistributedCompressionGetSegmentsToReencode)
	const void *startTileSession;              // +0x84  v>=3 (same arguments as startSession, AV1EncoderSW)
	const void *prepareToEncodeTiles;          // +0x8c  v>=3
	const void *encodeTile;                    // +0x94  v>=3
	const void *completeTiles;                 // +0x9c  v>=3
	const void *encodeMultiImageFrame;         // +0xa4  v>=4
} VTVideoEncoderClass;
#pragma pack(pop)
```

- `startSession`: `CMVideoDimensions` is passed by value in one register (width in the low half). VideoToolbox passes the codec type to the factory, not here.
  The fourth argument is the allocator AV1EncoderSW stores and uses as the `blockAllocator` of its
  `CMBlockBufferCreateWithMemoryBlock`. Both VideoToolbox paths pass `kCFAllocatorDefault` (NULL).
- `encodeFrame`: the two `CMTime`s go on the stack (SysV rules for structs larger than 16 bytes), so `frameProperties` lands in
  rcx and `infoFlagsOut` in r8.
- The version gates come from VideoToolbox's call sites (`cmpl $N, (class)`): v2 for prepare/beginPass/endPass and the
  segment calls, v3 for the tile calls, v4 for multi-image frames. The third argument of `beginPass` and `endPass` is 0 at
  every call site read. Version 3 with the tile slots left empty works (the stub).
- AV1EncoderSW fills these slots: startSession, encodeFrame, completeFrames, copySupportedPropertyDictionary,
  startTileSession, encodeTile, completeTiles. The paravirtual encoder fills slots 0-8 and 16-20.

## Factory and registration

```c
OSStatus factory(FourCharCode codecType, CFAllocatorRef allocator, VTVideoEncoderRef *encoderOut);
OSStatus VTRegisterVideoEncoderWithInfo(CMVideoCodecType, CFDictionaryRef info, typeof(factory) *);
```

`VTRegisterVideoEncoderWithInfo` copies `info` and uses the copy as the registry item's `CMMatchingInfo`, the dictionary a
plug-in's Info.plist carries:
- It sets `VTCodecType` to the four-character string.
- It adds `VTRating` = 0 if the key is missing. The list shows `VTRating` as PerformanceRating, and the hardware encoders use 400.
- It sets `VTAllowSandboxedEncode`.
- It takes the encoder ID from the info's `CMClassImplementationID` key.
- It names the implementation "Dynamically Registered %@ Video Encoder". `VTEncoderName` and `VTCodecName` in `info` do not
  reach the list.

What we register:

| key (constant) | value |
|---|---|
| `CMClassImplementationID` (no constant) | our ID, e.g. `com.amd.rdna4.videoencoder.av1`; becomes `EncoderID` / `kVTCompressionPropertyKey_EncoderID` |
| `VTIsHardwareAccelerated` (`kVTVideoEncoder_IsHardwareAccelerated`) | true |
| `VTRating` (`kVTVideoEncoder_Rating`) | 400 |
| `VTQualityRating` (`kVTVideoEncoder_QualityRating`) | optional (Apple: 90-100) |
| `VTSupportedProfileArray` (`kVTVideoEncoderInfo_SupportedProfileArray`) | optional; checked only when the spec asks for a ProfileLevel |

How VideoToolbox's selection filter treats an `av01` encoder (the function that reads `kVTVideoEncoderSpecification_EnableAppleOnlySWAV1`):
- It turns away any encoder without `VTIsHardwareAccelerated` unless the specification sets `EnableAppleOnlySWAV1`. So
  AV1EncoderSW never competes with ours, and with no such specification it is the only route to an AV1 encoder at all.
  Before our registration `VTCopyVideoEncoderList` lists no `av01` encoder.
- `RequireHardwareAcceleratedVideoEncoder` requires `VTIsHardwareAccelerated`.
- Sandboxed callers need `VTAllowSandboxedEncode`, which the registration sets.

Other keys exist that we don't need: `VTIsParavirtualized`, `VTIsWrapperEncoder`, `VTEncoderMetalRegistryID`, `VTInstanceLimit`,
`VTFactoryFunctionHasSpecificationArgument`, `Hide`, and `VTIORegistryCapabilitiesKey`.

## Session calls the encoder makes

```c
OSStatus VTEncoderSessionSetPixelBufferAttributes(VTEncoderSessionRef, CFDictionaryRef);
OSStatus VTEncoderSessionCreateVideoFormatDescription(VTEncoderSessionRef, CMVideoCodecType, int32_t width, int32_t height,
                                                      CFDictionaryRef extensions, CMVideoFormatDescriptionRef *out);
OSStatus VTEncoderSessionCreateCMBlockBuffer(VTEncoderSessionRef, size_t size, CMBlockBufferRef *out);   // from VT's memory pool
OSStatus VTEncoderSessionEmitEncodedFrame(VTEncoderSessionRef, VTEncoderFrameRef frame, OSStatus status,
                                          VTEncodeInfoFlags infoFlags, CMSampleBufferRef sample);
```

How AV1EncoderSW (libaom inside) uses them:
- `startSession` calls SetPixelBufferAttributes with 16-byte row and plane alignment and 21 formats: `420v 420f x420 xf20 L008
  L010 444v 444f xf44 x444 422v 422f x422 xf22 tv20 tf20 tv44 tf44 L012 tv22 tf22`. 8-bit NV12 and 10-bit P010 are the
  first four.
- `encodeFrame` encodes synchronously. It copies the libaom packet verbatim into a block buffer and makes one sample with
  `CMSampleBufferCreate`: dataReady, the stored format description, 1 sample, PTS and duration from the packet. It then calls
  `Emit(session, frame, status, 0, sample)` before returning.
- It sets **no sample attachments**: it doesn't import `CMSampleBufferGetSampleAttachmentsArray`, and the rig showed none.
- It makes the format description once, from the first packet's sequence header OBU:
  - `av1C` = `0x81`, `seq_profile<<5 | seq_level_idx_0`, `tier<<7 | high_bitdepth<<6 | twelve_bit<<5 | monochrome<<4 |
    subsampling_x<<3 | subsampling_y<<2 | chroma_sample_position`, `0x00`, followed by the sequence header OBU.
  - extensions: `FormatName` "AV1", `SampleDescriptionExtensionAtoms` {`av1C`}, and ColorPrimaries/TransferFunction/YCbCrMatrix when they are set.
  - VideoToolbox adds BitsPerComponent, Depth, FieldCount, chroma location, FullRangeVideo, quality fields and
    VerbatimSampleDescription itself.
- On the rig (`vtstub apple`, 1280x720, a moving gradient) each sample was a whole temporal unit in low-overhead OBU format:
  a temporal delimiter `12 00`, the sequence header `0a 0b 00 00 00 2d 4c ff b3 df ff 80 04`, then `OBU_FRAME`. All three
  frame headers start `0x10`, which reads as a shown KEY_FRAME. The av1C was `81 05 0c 00` followed by the same sequence header.

So our encoder decides key frames itself and has to mark inter frames with `kCMSampleAttachmentKey_NotSync` (and
`DependsOnOthers`). The stub did this, and the attachments reached the client on the rig.

## Properties

AV1EncoderSW's supported-property dictionary covers RealTime, MaxKeyFrameInterval, NumberOfParallelCores, Quality,
SourceFrameCount, ExpectedFrameRate, ColorPrimaries, TransferFunction and YCbCrMatrix. That is its call-once table, and the
session's supported keys on the rig agree. It also imports AverageBitRate, ProfileLevel, AllowFrameReordering,
AllowTemporalCompression, Usage and the HDR metadata keys, but those are not in its supported dictionary. The session merges
the encoder's dictionary with its own keys: EncoderID, PixelBufferPool*, color/field keys and others.

VideoToolbox calls `copySupportedPropertyDictionary` around every property operation: 33 times per session in the stub run.
It should return a cached dictionary.

## The stub run (rig, 2026-12-21)

`~/rdna4/vtstub`: register, list, then a session with hardware required and a session with no requirement. Each session
encodes 3 frames.

```
VTRegisterVideoEncoderWithInfo -> 0
  { CodecName = av01; CodecType = 1635135537; DisplayName = av01; EncoderID = "com.amd.rdna4.videoencoder.av1.stub";
    EncoderName = "Dynamically Registered av01 Video Encoder"; IsHardwareAccelerated = 1; PerformanceRating = 400; QualityRating = 90; }
---- session: hardware required
stub: createInstance('av01', allocator 0x7ff84ebee840) -> 0, encoder 0x600003b1a220
stub: startSession(0x600003b1a220, session 0x7fdd270081f0, 1280x720, allocator 0x0)
stub:   VTEncoderSessionSetPixelBufferAttributes -> 0
stub:   VTEncoderSessionCreateVideoFormatDescription -> 0 (0x600003b199b0)
EncoderID = "com.amd.rdna4.videoencoder.av1.stub"
UsingHardwareAcceleratedVideoEncoder = true
stub: setProperty(RealTime = true) / (AverageBitRate = 4000000) / (MaxKeyFrameInterval = 60) / (ExpectedFrameRate = 30)
stub: prepareToEncodeFrames(0x600003b1a220)
stub: encodeFrame(0x600003b1a220, frame 0x1, image 1280x720 '420v', pts 0/30, duration 1/30, props (null), flags 0x7ff7b629002c)
output: frame 0 status 0 flags 0x0, 8 bytes [12 00 52 44 4e 41 34 00 ], pts 0/30, attachments none
output: frame 1 ... attachments { DependsOnOthers = 1; NotSync = 1; }
stub: completeFrames(0x600003b1a220, until 0/0 flags 0)
VTCompressionSessionCompleteFrames -> 0; 3 samples received
stub: invalidate / finalize
RESULT: PASS (3 samples with hardware required, 3 without)
```

`VTCompressionSessionEncodeFrame` reports `kVTEncodeInfo_Asynchronous` (0x1) to the client even though the stub emits
before returning. The frame token is a small counter (1, 2, 3). `completeFrames` receives `kCMTimeInvalid` for
`VTCompressionSessionCompleteFrames(cs, kCMTimeInvalid)`.

## Open

- Slots +0x4c..+0x6c: empty in both encoders read; nothing named them.
- The third argument of `beginPass` and `endPass` (0 everywhere).
- In the driver, registration happens when the Metal device is made. The decoder side lost VideoToolbox's first lookup that
  way (`docs/vcn-plan.md` Route 4, `joinLookupInProgress`). Whether the encoder lookup has the same race is untested: the
  stub registers before any VideoToolbox call.
