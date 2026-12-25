/*
 * metalc.m - a .metal file as a .metallib without Xcode: with the compiler every macOS has for the apps that bring their shaders as
 * source (newLibraryWithSource:), and without a GPU. Apple's own command line one (xcrun metal) comes with the full Xcode alone.
 *
 *   metalc <in.metal> <out.metallib> [language version, as 3.0]
 *
 * Metal asks the device two things on the way, its feature profile and its compiler's LLVM: OffDevice answers as RDNA4MTLDevice does, and is
 * no device otherwise. The result needs the macOS it was made on, or a later one (metal's -target has no counterpart here).
 *
 * Built and used by src/gpubundle/build.sh:
 *   clang -fobjc-arc -undefined dynamic_lookup metalc.m -framework Foundation -framework Metal -o metalc
 */
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

@interface _MTLDevice : NSObject   // Metal's own base class (exported by Metal.framework), as in RDNA4MTLDevice.mm
@end
@interface OffDevice : _MTLDevice <MTLDevice>
@end
@interface NSObject (RDNA4MetalLibrary)
- (id)libraryDataContents;   // _MTLLibrary's: the metallib, as dispatch data (an NSData)
@end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
#pragma clang diagnostic ignored "-Wprotocol"
#pragma clang diagnostic ignored "-Wobjc-protocol-property-synthesis"
@implementation OffDevice
- (uint64_t)featureProfile { return 10000ull; }
- (uint64_t)llvmVersion { return 32023ull; }
- (NSString *)name { return @"metalc"; }
- (BOOL)supportsFamily:(MTLGPUFamily)family { return YES; }
@end
#pragma clang diagnostic pop

static int fail(NSString *why)
{
	fprintf(stderr, "metalc: %s\n", why.UTF8String);
	return 1;
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		if (argc != 3 && argc != 4)
			return fail(@"usage: metalc <in.metal> <out.metallib> [language version, as 3.0]");

		NSError *error = nil;
		NSString *source = [NSString stringWithContentsOfFile:@(argv[1]) encoding:NSUTF8StringEncoding error:&error];

		if (!source)
			return fail(error.localizedDescription);

		MTLCompileOptions *options = [MTLCompileOptions new];

		if (argc == 4) {
			unsigned major = 0, minor = 0;

			if (sscanf(argv[3], "%u.%u", &major, &minor) != 2)
				return fail(@"the language version is not as 3.0");

			options.languageVersion = (MTLLanguageVersion)(major << 16 | minor);
		}

		id<MTLLibrary> library = [[OffDevice new] newLibraryWithSource:source options:options error:&error];

		if (!library)
			return fail(error.localizedDescription);

		NSData *data = [(NSObject *)library respondsToSelector:@selector(libraryDataContents)] ? [(NSObject *)library libraryDataContents] : nil;

		if (![data isKindOfClass:[NSData class]] || data.length < 4 || memcmp(data.bytes, "MTLB", 4))
			return fail(@"this macOS does not give the library's data");

		if (![data writeToFile:@(argv[2]) options:NSDataWritingAtomic error:&error])
			return fail(error.localizedDescription);

		printf("metalc: %s: %lu functions, %lu bytes\n", argv[2], (unsigned long)library.functionNames.count, (unsigned long)data.length);
		return 0;
	}
}
