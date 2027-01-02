// What a layer shows when its IOSurface is handed over right after the OpenGL draws into it were flushed: Chromium's OpenGL mode (Steam's
// windows) does that with surfaces it uses again and again. The drawing has to be on the card's ring by then, or the window server composes
// what the surface held before: old parts of a page on the screen for a frame (issue 217). Frames are numbered by colour; many small draws
// make each take long to get onto the ring, a slow last one long to draw. The window is read back as the window server composes it.
// A window of its own shows for about half a minute.
//
//   clang -arch x86_64 -fobjc-arc -O2 -Wno-deprecated-declarations test/gl-surface-order-probe.m -framework AppKit -framework OpenGL \
//       -framework IOSurface -framework QuartzCore -o gl-surface-order-probe
// RDNA4_HANDOVERWAIT=0: the driver without the wait (fails).
#import <AppKit/AppKit.h>
#import <IOSurface/IOSurface.h>
#import <OpenGL/CGLIOSurface.h>
#import <OpenGL/OpenGL.h>
#import <OpenGL/gl3.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>

enum { kW = 1200, kH = 800, kSurfaces = 3, kLevels = 6, kNumbers = kLevels * kLevels * kLevels };   // a frame's number: six levels each of red, green, blue

static const char *const kVertex = "#version 410\nvoid main() { gl_Position = vec4(gl_VertexID == 1 ? 3 : -1, gl_VertexID == 2 ? 3 : -1, 0, 1); }";
static const char *const kFragment = "#version 410\nuniform vec4 c; uniform int n; out vec4 o;\n"
	"void main() { float x = gl_FragCoord.x; for (int i = 0; i < n; i++) x = fract(x * 1.37 + 0.11); o = vec4(c.rgb + x * 1e-6, 1); }";

static GLuint shader(GLenum kind, const char *text)
{
	const GLuint s = glCreateShader(kind);
	glShaderSource(s, 1, &text, NULL);
	glCompileShader(s);
	return s;
}

static void draw(GLint colour, GLint loops, int n, int small, int slow)
{
	glUniform1i(loops, 1);
	glEnable(GL_SCISSOR_TEST);
	for (int i = 0; i < small; i++) {
		glScissor(i % 200, i / 200, 1, 1);
		glUniform4f(colour, i % 7 / 7.f, 0, 0, 1);
		glDrawArrays(GL_TRIANGLES, 0, 3);
	}
	glDisable(GL_SCISSOR_TEST);
	glUniform1i(loops, slow);
	glUniform4f(colour, n % kLevels / 5.f, n / kLevels % kLevels / 5.f, n / kLevels / kLevels % kLevels / 5.f, 1);
	glDrawArrays(GL_TRIANGLES, 0, 3);
}

// The number of the frame in the window's middle, as composed
static int shown(NSWindow *window)
{
	typedef CGImageRef (*Grab)(CGRect, uint32_t, uint32_t, uint32_t);   // (CGWindowListCreateImage: no longer in the SDK)
	static Grab grab;
	grab = grab ?: (Grab)dlsym(RTLD_DEFAULT, "CGWindowListCreateImage");
	const NSRect f = window.frame;
	CGImageRef image = grab(CGRectMake(NSMidX(f), NSScreen.screens[0].frame.size.height - NSMidY(f), 4, 4), 8, (uint32_t)window.windowNumber, 1);
	if (!image)
		return -1;
	uint8_t px[4] = {};
	CGContextRef c = CGBitmapContextCreate(px, 1, 1, 8, 4, CGImageGetColorSpace(image), (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
	CGContextDrawImage(c, CGRectMake(0, 0, CGImageGetWidth(image), CGImageGetHeight(image)), image);
	CGContextRelease(c);
	CGImageRelease(image);
	int n = 0;
	for (int i = 2; i >= 0; i--)
		n = n * kLevels + (px[i] + 25) / 51;
	return n;
}

int main(int argc, char **argv)
{
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		[NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyAccessory];
		NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(300, 200, kW / 2, kH / 2) styleMask:NSWindowStyleMaskBorderless
		                                                 backing:NSBackingStoreBuffered defer:NO];
		window.colorSpace = NSScreen.mainScreen.colorSpace;
		window.contentView.wantsLayer = YES;
		CALayer *layer = [CALayer layer];
		layer.frame = window.contentView.bounds;
		layer.opaque = YES;
		[window.contentView.layer addSublayer:layer];
		[window orderFrontRegardless];

		const CGLPixelFormatAttribute want[] = { kCGLPFAAccelerated, kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_GL4_Core, 0 };
		CGLPixelFormatObj format = NULL;
		CGLContextObj gl = NULL;
		GLint count = 0;
		if (CGLChoosePixelFormat(want, &format, &count) || CGLCreateContext(format, NULL, &gl) || CGLSetCurrentContext(gl)) {
			printf("no OpenGL context\nFAIL\n");
			return 2;
		}
		const GLuint program = glCreateProgram();
		glAttachShader(program, shader(GL_VERTEX_SHADER, kVertex));
		glAttachShader(program, shader(GL_FRAGMENT_SHADER, kFragment));
		glLinkProgram(program);
		glUseProgram(program);
		const GLint colour = glGetUniformLocation(program, "c"), loops = glGetUniformLocation(program, "n");
		GLuint vao, targets[kSurfaces], textures[kSurfaces];
		glGenVertexArrays(1, &vao);
		glBindVertexArray(vao);
		glGenFramebuffers(kSurfaces, targets);
		glGenTextures(kSurfaces, textures);
		glViewport(0, 0, kW, kH);
		IOSurfaceRef surfaces[kSurfaces];
		for (int i = 0; i < kSurfaces; i++) {
			surfaces[i] = IOSurfaceCreate((__bridge CFDictionaryRef)@{ (id)kIOSurfaceWidth: @(kW), (id)kIOSurfaceHeight: @(kH), (id)kIOSurfaceBytesPerElement: @4,
			                                                          (id)kIOSurfacePixelFormat: @((uint32_t)'BGRA') });
			CFPropertyListRef space = CGColorSpaceCopyPropertyList(window.colorSpace.CGColorSpace);   // (the display's: composed as drawn)
			IOSurfaceSetValue(surfaces[i], kIOSurfaceColorSpace, space);
			CFRelease(space);
			glBindTexture(GL_TEXTURE_RECTANGLE, textures[i]);
			CGLTexImageIOSurface2D(gl, GL_TEXTURE_RECTANGLE, GL_RGBA8, kW, kH, GL_BGRA, GL_UNSIGNED_INT_8_8_8_8_REV, surfaces[i], 0);
			glBindFramebuffer(GL_FRAMEBUFFER, targets[i]);
			glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_RECTANGLE, textures[i], 0);
			if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
				printf("no framebuffer of a surface\nFAIL\n");
				return 2;
			}
		}
		NSLog(@"%s", glGetString(GL_RENDERER));

		static const struct { const char *name; int frames, small, slow; } rounds[] = { { "few draws", 150, 300, 100 }, { "many draws", 60, 30000, 100 }, { "slow ones", 60, 0, 60000 } };
		int wrong = 0;
		for (size_t r = 0; r < sizeof rounds / sizeof *rounds; r++) {
			int current = 0, before = 0, other = 0;
			GLsync last = NULL;
			for (int n = 0; n < rounds[r].frames; n++) @autoreleasepool {
				glBindFramebuffer(GL_FRAMEBUFFER, targets[n % kSurfaces]);
				draw(colour, loops, n, rounds[r].small, rounds[r].slow);
				GLsync fence = glFenceSync(GL_SYNC_GPU_COMMANDS_COMPLETE, 0);
				glFlush();
				[CATransaction begin];
				[CATransaction setDisableActions:YES];
				layer.contents = (__bridge id)surfaces[n % kSurfaces];
				[CATransaction commit];
				[CATransaction flush];
				const int back = (n - shown(window) + kNumbers) % kNumbers;   // how many frames ago the one on the screen was drawn
				[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.001]];
				if (n >= kSurfaces)
					current += back == 0, before += back == kSurfaces, other += back != 0 && back != kSurfaces;
				if (last) {   // (the surface drawn next is not on the screen any more)
					glClientWaitSync(last, 0, 2000000000);
					glDeleteSync(last);
				}
				last = fence;
			}
			glFinish();
			glDeleteSync(last);
			printf("%-10s %d frames: %d right, %d what the surface held before, %d others\n", rounds[r].name, rounds[r].frames - kSurfaces, current, before, other);
			wrong += before + other;
		}
		printf("%s\n", wrong ? "FAIL" : "PASS");
		return wrong != 0;
	}
}
