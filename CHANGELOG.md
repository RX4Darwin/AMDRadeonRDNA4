# Changelog

What each version adds, and what of it has run on the card (RX 9070 XT, macOS Big Sur 11.6.6 unless a line says
otherwise). The newest version is on top. How versions and branches work is in `CONTRIBUTING.md`.

## After 0.6.0 (on `next`, no number yet)

- **Steam's windows no longer show parts of an earlier page for a frame.** Steam draws through OpenGL, into surfaces it uses again and again, and
  gives each to macOS as soon as it is drawn. An OpenGL app's drawing commands can take a few milliseconds to reach the card, and macOS did not wait
  for that: with the card busy, it now and then showed what the surface held before, for example the game's page in place of the news post over it
  (issue 217). The driver already waits at this point for apps that draw with Metal. For OpenGL apps it now waits too, but only until the commands
  are in the card's queue, and 2 seconds at most. Any OpenGL app that shows its surfaces this way is covered. `test/gl-surface-order-probe.m`. On an
  RX 9070 XT, macOS 26.6.2: the new test showed old frames without the wait and none with it. Steam, signed out with a test page in its window,
  handed over a few surfaces too early in 20 seconds, by up to 12 ms. With some of its commands held back 25 ms on purpose, 358 of 819 frames had
  old parts in them without the wait, and none of 850 with it. The reporter's own case, a news post in the library, needs an account and was not
  tried.
- **Work that is given up can no longer write into memory that belongs to somebody else.** When work did not end and the graphics queue had to be given
  up, the app's memory went back to macOS as soon as it was closed, while its shader still ran. The shader then wrote into whatever macOS had put there:
  on the test machine the kernel's network buffers, and it panicked at the next restart. That memory, and Vulkan apps' too, is now kept until the card has
  been off. Checked by giving up 16 s of compute on purpose.
- **A command buffer that is too long no longer costs everybody the graphics queue.** The kext ended its running kernel with a reset, after which the card
  stood still in front of the next one, and nothing drew until a restart. Now each of its kernels is ended by the shader trap handler, as a draw's
  shaders already were, and the card goes on with other apps' work. `test/long-work-probe.m` with `200`.
- **Long work that is going well is no longer ended as if it hung** (issue 228: llama.cpp's prompts of 512 tokens stopped with an I/O timeout). The kext
  counted its 2 s from the start of the wait, whatever the card did in them, and a prompt took 2.1 s. They now count from the card's last step or the
  app's last finished command buffer. An app's own finished work keeps the wait up for as long as it comes, and steps within one command buffer for 10 s.
  A shader that never ends is still ended after 2 s. `test/long-work-probe.m`, `test/test-gfxwait.cpp`.
- **An idle app gives its spare graphics memory back.** The Metal driver keeps what an app frees for a few seconds, for its next allocation of the same
  size. What was still there after that waited for the app's next allocation or free, so an app that had gone idle held up to 1 GiB of the card's memory
  and 128 MiB of the Mac's for good. A timer now empties both. `test/heap-probe.m`: 134 MB left before on the RX 9070 XT, macOS Tahoe 26.6.2, 0 now.
- **The kext's log shows the mouse pointer after every change of the screen's size** (issue 201: a garbled pointer in scaled sizes, not reproduced here).
  Only the first 20 pointer images of a boot were logged, all from before the change. Now the next three are, with the sizes they are scaled from and to.
- **Three test programs match the driver again.** `large-buffer-probe`, `blit-failed-copy-probe` and `blit-view-probe` still expected limits the driver
  no longer has, or tested a path their pictures no longer take. All pass on the RX 9070 XT.
- **A page with many small pictures no longer stops the card** (issue 225: the desktop froze when a Safari tab with a file list was closed). Where one
  command buffer made the smaller sizes of more than about a dozen textures, the driver gave the first 16 KiB of its notes for the card back as soon as
  the work was submitted. Whatever the app allocated next was written over them, and the card read pictures as texture descriptions. On 0.6.0 that could
  stop the card's graphics queue and with it the desktop; on `next` it left wrong smaller sizes. The memory now stays until the card is done.
  `test/staged-chunk-probe.m`: 75075 wrong pixels before on the RX 9070 XT, macOS Tahoe 26.6.2, none now.
- **4K at 100 and 120 Hz, and the modes of newer monitors that give only a size and a rate** (issue 247: a 4K 160 Hz monitor offered 60 Hz at most).
  The driver's table of TV modes ended at 4K 60 Hz, and it didn't read DisplayID 2.0's Type X timings, whose details come from VESA's CVT formula.
  Faster than the link carries plainly, they still need a monitor with DSC on DisplayPort. Checked with that monitor's EDID and against libdisplay-info's
  CVT over 13824 sizes and rates; not seen on such a monitor yet.
- **Large canvases in Safari are drawn by the card.** The kext never told macOS how large a surface the card takes, so macOS went by its default of
  4096x4096, and WebKit drew any larger canvas on the CPU: a page with a canvas as large as a 4K window ran at 7 frames a second in Safari, and runs at 72
  now, which is WebKit's own limit there. macOS also learns that the card needs rows of a multiple of 128 bytes: about every second window width had to be copied
  before each use (a 3600x2000 canvas: 54 frames a second before, 72 now). `test/surface-limits-probe.m`. RX 9070 XT, macOS Tahoe 26.6.2.
- **Protected video no longer takes the login session down** (issue 218: Brave on tv.apple.com, Apple's TV app). While something protected is on a display,
  macOS draws that display into a surface the CPU has no address of. The driver made no texture of it, and WindowServer aborted. The kext now maps such a
  surface for the card, for WindowServer only; no program gets an address of it, or a texture, and screenshots leave the protected part out. Whether
  a service's video then plays is up to its own keys, in which the driver has no part. Needs the kext and the driver bundle of the same build. `test/protected-layer-probe.m` shows an empty protected surface: the session was gone at once before on the RX 9070 XT, macOS Tahoe
  26.6.2, and stays now.
- **An app that reads its own IOSurface gets what was just drawn.** The driver keeps an app's large surfaces in the card's memory, where the desktop
  reads them, and wrote them back into the surface's own memory only once the app was idle. An app that drew a frame, waited and read it with the
  CPU (a video export, for one), or with `glReadPixels`, got the frame of before, or black. The frame is now there once the app has waited, and at once
  in a surface the desktop doesn't show. What an app only shows on the screen stays in the card's memory, as fast as before. Needs the kext and the driver bundle of
  the same build. `test/surface-readback-probe.m`: every frame wrong before on the RX 9070 XT, none now.
- **A draw that never ends is always reported to its app.** The kext ends it after 2 s, whoever waits for it longest. When that was the desktop
  and not the app itself, the app was told that the draw had finished; its next wait now fails, once. And the desktop's frames that
  wait in the kext (its queue takes one at a time) now go on while the draw is being ended: the kext waited for the newest of them, which could not
  come, and gave up the desktop's queue with what was in it. `test/late-wait.c` makes the case happen each time.
- **Less used parts of Metal 3 compared with an M5**, with random scenes, files, videos and pictures drawn on both: vertex amplification, layered
  drawing, several viewports, own sample positions, multisample resolves, tessellation, mesh and object shaders, Metal's fast file loading, video
  pixel conversion, SceneKit's particles. Two faults found, both fixed:
  - A fragment function that reads `[[viewport_array_index]]` or `[[render_target_array_index]]` made the driver draw the triangles viewport by viewport, so
    where viewports overlap a wrong one could end up on top. The vertex function's choice now reaches it with the other values, in one draw.
  - `[[primitive_id]]` of a tessellated patch followed the patch index buffer. It is the patch's place in the draw; only `[[patch_id]]` follows the buffer.
  `test/primitive-place-probe.m`: 4 of 6 cases wrong before on the RX 9070 XT, macOS Tahoe 26.6.2, none now.
- **MetalFX compared with an M5.** Both upscale the same moving scene; the picture is as near to the true one on the card (AMD FSR) as on the M5, a
  little nearer in motion, less near in a still scene (35.3 dB against 38.0). What was different and is not now: a new temporal scaler's settings (motion
  scale, reversed depth, reset), which a game may rely on without setting them; `preExposure`, which did nothing; the spatial scaler refused two different formats,
  and all but 8-bit, 10-bit and half-float ones; the largest scale was given as 2, FSR does 3. Frame interpolation and the denoising scaler
  are still not there, and the driver says so. `test/metalfx-probe.m`: 0 of 6 wrong on the RX 9070 XT, macOS Tahoe 26.6.2, and on the M5.
- **Core ML compared with an M5.** The 204 models that come with macOS Tahoe 26.6.2, each with three random inputs, on the card and on the processor: 2 of
  189 runs on the card differ, both of an object detection model; on the M5 36 of 180, most of them of the same one. No change was needed.
- **OpenGL: four faults found by drawing random scenes here and on an M5.**
  - A derivative next to a discarded pixel was wrong (GLSL's `discard` ends the pixel; the rest of its 2x2 block had no value to compare with).
  - Primitive restart took only the highest index, and only in strips. Any index and any kind of primitive work now.
  - `textureLod` blended mipmaps when the texture's filter uses none, and always used the magnification filter. The card now samples the
    level itself, in Metal too, and such draws no longer need a table of every level.
  - Textures loaded as `GL_BGRA` with `GL_UNSIGNED_INT_8_8_8_8` were black.
  Of 500 random scenes without textures 85 had wrong pictures, now none. `test/gl-rules-probe.c`: 4 of 8 wrong before on the RX 9070 XT,
  macOS Tahoe 26.6.2, none now.
- **OpenGL: geometry shaders, conditional rendering, wide lines and coloured borders.** Found the same way, with the old OpenGL 2.1 and with
  4.1's other stages. Geometry shaders drew nothing: Apple's GL renderer runs them as compute kernels whose layout of inputs did not reach
  the compiler service, which crashed, and crashed again when the shader wrote `gl_PrimitiveID` (the driver now writes that function itself).
  `glBeginConditionalRender` hung the program. `glLineWidth` was ignored, `glPolygonMode(GL_POINT)` filled the polygons, `GL_CLAMP` and
  `GL_CLAMP_TO_BORDER` with a colour of the program's own had a transparent or black border, and an opaque black border was blue on
  textures of some channel orders (Metal's too). `textureQueryLod`, `calculate_unclamped_lod` in Metal, said 0 where the coordinates do not
  change, where Apple's GPUs say -128. `test/gl-rules-probe.c` has them all: 0 wrong on the card and on the M5.
- **Rasterization rate maps.** An app can make one and draw with it. The card draws everything at the full rate, which Metal allows: the picture
  is at least as fine as asked, and nothing is saved. `test/rate-map-probe.m`: 0 wrong on the RX 9070 XT, macOS Tahoe 26.6.2, and an M5.
- **Binary archives take all pipelines.** Pipelines with linked functions, mesh pipelines, visible and intersection functions and stitched
  libraries go into an `MTLBinaryArchive` and are found in it, where the driver refused them; mesh pipelines, visible functions and
  stitched libraries now honour the option that fails on a miss. With no archive given at all that option is no error, as on the M5.
  Pipelines with linked functions are kept in the shader cache too, so an app's next start does not translate them again.
  `test/binary-archive-probe.m`: 0 of 45 cases wrong on the RX 9070 XT, macOS Tahoe 26.6.2. Still refused: functions that import from
  dynamic libraries.
- **A bad shader no longer stops the graphics until a restart.** A shader that read or wrote memory nothing is mapped at halted for good, and
  the graphics ring behind it; for a draw there was no way back. The kext now gives the card a shader trap handler: such a read gives 0 and
  such a write goes nowhere, as on an M5, and the shader carries on. An illegal instruction ends its shader. A draw that never ends is ended
  after 2 s: its app gets Metal's timeout error, and everybody else goes on. Vulkan has the same (`mesa-patches/0019`).
  `rdna4-trap=0` turns it off. `test/bad-shader-probe.m` and `test/bad-instruction-probe.c` on the RX 9070 XT, macOS Tahoe 26.6.2: bad
  kernels, vertex and fragment shaders as the M5 has them, endless draws ended, and the next work right each time. Large kernels on the
  card's compute queues are covered too: a bad read there stopped the queue until a restart, and a second one stopped all of Metal.
- **HEIC pictures in layers.** A large HEIC is made of 512x512 tiles that are decoded into one surface; the driver took each tile's place from
  the wrong field and wrote them all at the top left, so the covers in the Games app were black and green (issue 208). Pictures of an odd
  width or height also lost their last column or row. `test/video/heic-layer.m`: 0 of 10 wrong on the RX 9070 XT, macOS Tahoe 26.6.2, 8 and
  10 bits; HEVC videos decode to the same bytes as before.
- **The vertex stage's own end in GPU timestamps.** `endOfVertexSampleIndex` gave the end of the whole pass, so an app's vertex time was the
  pass's. It is now taken when the last vertices are through. `test/counter-probe.m`: 0 of 12 cases wrong on the RX 9070 XT, macOS Tahoe
  26.6.2. Otherwise the counters are as the M5 has them, which takes timestamps at the ends of passes only.
- **Faster ray tracing in kernels.** The way through an acceleration structure is kept on the card's own traversal stack, in threadgroup memory,
  where it took registers and many instructions. `test/ray-bench.m` on the RX 9070 XT, macOS Tahoe 26.6.2: 7 to 21 % more rays a second in
  23 of 24 cases, with the same hits (random rays at 2000 instances: 656 -> 769 million/s); the other one, camera rays at 10 instances by a
  query that takes any hit, has 5 % fewer. Kernels with two queries under way at once, groups of
  more than 512 threads and vertex shaders walk as before. Fragment shaders have the card's stack too: 17 % more camera rays and 24 % more
  random ones at 2000 instances (486 -> 607 million/s), the same hits. Against the CPU in 2,400 random scenes, 2 of 614,400 rays differ, the same two as
  before; `test/ray-stack-probe.m`: 0 wrong beside a kernel's own threadgroup memory.
- **Vision and Core ML networks run on the card.** Apple's Espresso, which runs the networks of Vision and of some Core ML models, asks for its
  shader library by a URL without `file:`; the driver refused that, so every network fell back to the CPU, or failed where an app asked for
  the GPU (Core Image's person segmentation gave black). The path alone counts now, as on an M5, and a library that is not there gives
  Metal's own error code. Person segmentation, saliency, classification, feature prints, poses, faces, barcodes, documents and instance masks
  all ran on the RX 9070 XT. `test/capabilities-libraries-probe.m` checks the URLs.
- **Metal Performance Shaders' convolutions on AMD cards.** 3,000 random MPSGraph convolutions (plain, transposed, gradients to data and
  weights; NCHW and NHWC; float and half) compared with the CPU found three faults, all fixed, and none is wrong now
  (`test/mps-conv-random-probe.m`):
  - Apple's Winograd kernel for AMD cards steps back from its buffer with a 32-bit index below zero. It was read as unsigned, 8 GB past the
    buffer, which could stop the graphics ring until a restart (Vision's barcode detection did).
  - Gradients of depthwise convolutions came out as zeros. LLVM warns as it compiles that kernel, and the driver took the warning for the
    translator's answer and ran the kernel without its buffers. Any shader with such a warning was affected.
  - 3x3 depthwise convolutions of pictures 33 to 64 wide had two wrong columns: Apple's framework counts on SIMD groups of 64 there.
- **MPSGraph's sorts no longer hang the card.** A sort's prefix sum is built from linked functions of which a later one calls an earlier
  one; that call stayed unresolved, the pipeline was refused, and the sort ran without it until the graphics ring stopped.
- **Attention and vector-matrix products in Metal Performance Shaders give the right numbers.** On an AMD card these kernels count on SIMD
  groups of 64 lanes and ran in groups of 32: attention came out different every time, and a vector longer than 128 lost part of its row.
  They run in waves of 64 now (`test/mpsgraph-probe.m`; 4,780 random operations of 55 kinds agree with an M5).
- **RealityKit draws.** Every scene came out as one flat grey: RealityKit takes its picture to the tone mapping as a view of a 2D texture as an
  array of one, and refused ours, which was right but called itself 2D. A view has the type it was asked for now, as on an M5. 300 random
  scenes (materials, lights, shadows, environments, text; with and without multisampling) compared with an M5: the same but for single pixels
  at edges. `test/texture-view-type-probe.m` checks views, and texture buffers made without a buffer.
- **SwiftUI's gradients in text and shapes.** Text or a shape filled with a mesh gradient, or blended with one, came out as a solid block. SwiftUI's
  renderer reads its coverage target in the draw that clears it, and zeroes the stencil that draw tests; we drew once for each target, and
  the second draw found the stencil already zero. A draw reads a copy of every target it writes now and goes into all of them at once. 600
  random views compared with an M5: the same but for texels at edges. `test/own-targets-probe.m`: 1 of 2 wrong before, 0 now.
- **What textures say of themselves.** A view of a buffer's texture names the buffer, its offset and row length; a view's `rootResource` is the
  texture it was made from; a texture with swizzled channels no longer claims it can be written or drawn into; and whatever comes from a heap
  is tracked as the heap is. 4,000 random textures, views, buffers and heaps compared with an M5: the same but for lossy compression and the
  CPU's view of private buffers, which are an Apple GPU's.
- **BGR10_XR's two spare bits** are ones in what is drawn or written, and stay what they were in a copy, as on an M5. They were zeros: read as
  BGR10A2 the picture was transparent.
- **The first of two surfaces at one depth stays.** Where draws at the same depth went into several colour targets at once, as in a game's
  deferred lighting, a few pixels of a later draw could replace the first one's, in about 5 passes of 10,000. The card's order of exports is
  now the one Mesa's Vulkan driver uses, at the same speed. `test/depth-tie-probe.m`: 3 to 7 of 10,000 passes wrong before, 0 of 70,000 now.
- **SpriteKit's effect nodes.** An `SKEffectNode` with a Core Image filter showed a white rectangle over what lies below it. SpriteKit makes
  its textures with no usage given, and Core Image takes no picture from a texture that says it cannot be read. Such a texture says now that
  it can be used in every way, as an M5's does. 300 random scenes compared with an M5: the same but for single texels at edges.
- **Colours are no longer drawn a little dark.** A fragment shader's colour goes to a target of 8 or 10 bits by way of 16-bit floats, which
  cut it short: 0.04 of a step too dark on average in 8 bits and 0.17 in 10 bits, up to a whole step there. It is rounded to the nearest
  now. A target of 16-bit floats still gets it cut short, as on an M5. `test/colour-rounding-probe.m` measures it.
- **Purgeable memory remembers its state.** `setPurgeableState:` of a buffer, a texture or a heap answers with the state it had, as on an M5,
  where it said "not volatile" always. The memory itself is never taken back. `test/purgeable-probe.m` checks it.
- Compared with an M5 without a fault found: Core Animation (600 random layer trees, 480 with its 15 blend modes), SceneKit (240 scenes),
  3,100 image filters and matrix operations of Metal Performance Shaders, 2,400 of its neural network layers, histograms and ray
  intersectors, 1,200 textures loaded by MetalKit and Model I/O, 1,200 video pictures through
  CoreVideo's texture cache, and Core Image's 247 filters.
- **Views of swizzled textures.** A texture view made from a texture or view with a channel swizzle, and given none of its own, showed the
  channels unswizzled; it has its parent's now, as on an M5. Textures that share an IOSurface keep the swizzle they were asked for.
  Found with 1,600 random views (format, type, levels, slices, swizzle; read, sampled, written, copied) compared with an M5: the rest agree,
  but for the card's own rounding of sRGB (under a tenth of an 8-bit step). `test/swizzle-probe.m` checks it.
- **Generated mipmaps of 3D textures, views and RGB9E5.** `generateMipmapsForTexture:` made the levels of 3D textures, of texture views and
  of `RGB9E5Float` on the CPU, from the nearest two texels each way: off where a side is odd, sRGB averaged as stored, and of RGB9E5 only
  the first texel taken. Each is a linear sample of the level above it now, sRGB in linear light, as on an M5 and as the card makes the other
  textures' levels; a view's levels are made by the card too (1024x1024: 4.5 ms before, 0.04 ms now). 800 random textures compared with an
  M5: all within the formats' rounding, where 411 were not equal before. `test/generate-mipmaps-probe.m` checks them.
- **`bfloat` to `long` and `ulong`.** A `bfloat` above 2^31 turned into a 64-bit integer stopped at the 32-bit limit. Every value of
  `bfloat` through 74 expressions, precise and fast, compared with an M5: this was the one difference that is not an allowed one.
- **Shader validation.** With `MTL_SHADER_VALIDATION=1` in an app's environment, a shader's read, write or atomic outside its buffer is
  left out (a read gives 0) and reported in the command buffer's `logs`: the kind of access and its offset, the buffer, the encoder, the
  function, and the file, line and column when the library was compiled from source or with `-gline-tables-only`. A buffer that is not bound
  and threadgroup memory are checked too, in kernels, vertex and fragment functions. The translator puts the checks in; Metal's own come
  from Apple's compiler, and until now a program did no work at all with the setting on. Off by default, with no change to a
  shader then. `MTL_SHADER_VALIDATION_REPORT_TO_STDERR=1` prints the reports.
  - A null texture, one not bound, past the end of an array of textures or an empty place in an argument buffer, sampled, read, written or
    asked for its size is reported too. As on the M5, coordinates outside a texture are no fault: the read gives 0.
  - Not checked: a function's own local arrays, and an address in no buffer the app still has. A shader that writes outside its
    buffer no longer does with the setting on, so a crash of the graphics from one can be looked into without another.
  - `test/shader-validation-probe.m`: 22 cases, each fault reported with the M5's offset, line and column, 0 wrong on both.
  - On the RX 9070 XT, macOS Tahoe 26.6.2: every other probe gives the same answer with the setting on as without it, save one that runs into
    its own time limit: a very large kernel of Metal Performance Shaders takes 23 s to translate with checks. Restart, sleep and muted suite
    clean with it off; 519 shaders translate to the same code as before.
- **Metal's objects say what they are.** Every property of every Metal object, read on an M5 and on the card: buffers, textures, heaps and
  indirect command buffers gave their storage mode alone as their options, and nothing of the hazard tracking or cache mode asked for;
  `maxTotalThreadsPerThreadgroup` was 1024 whatever the descriptor or the function's attribute said; the reflection of a kernel had no
  `[[stage_in]]` buffers, and that of a mesh pipeline only its fragment function. All as on the M5 now, kernels and meshes with Metal's own
  reflection classes. A compute pipeline made asynchronously from a descriptor takes all of the descriptor, as the others do.
  `test/reported-properties-probe.m` checks them.
- **Tessellation cuts at the M5's points for every factor.** With `fractional_odd` partitioning a factor stops at one less than the
  pipeline's maximum, which is even; it went up to the maximum, which gave extra vertices. And the factor scale is taken as a half: 0.1 or
  1.37 moved the points a little. 2400 random tessellated draws: no vertex and no pixel differs from the M5's (155 of 800 had other
  vertices before, none another pixel). Two such cases are in `test/tessellation-probe.mm`.
- **SIMD-group functions in fragment shaders.** `simd_any` and `simd_all` left out the helper threads (the pixels a triangle does not cover, run
  for the sake of derivatives), and after a `discard_fragment()` the helpers of a quad whose pixels were all gone still counted. Both as on
  the M5 now: 900 random draws, every group put together again by the CPU, 0 wrong. `test/fragment-simd-probe.m` checks it.
- **Writes before a discard stay.** A fragment shader that wrote to a buffer, discarded some pixels and then wrote to the same place lost
  the first write for the pixels it discarded: LLVM took it for one that nobody reads.
- **A count of threads beside a texture read.** With `simd_sum(1)` or the like in a shader, a texture read could give 0: LLVM put the
  instruction that counts between a compare and the selects that use its answer, though it changes the answer. The LLVM we build knows
  now (`llvm-wave-reduce-scc.patch`). Found by 1920 random fragment shaders with SIMD-group functions; `test/translator-test.sh` checks it.
- **Rays that missed a triangle.** A ray that starts inside several boxes of an acceleration structure's tree at once could pass by the
  nearest triangle: the walk keeps few nodes in registers and finds the others again by asking the card once more, and with a nearer hit
  known by then the answer came in another order. It asks the same question both times now. 284 of 4.1 million rays through clouds of large
  triangles before, none now; 12,000 random scenes with boxes, instances and intersection functions agree with a CPU's answer but for
  rounding. Costs 1 to 8% of the rays a second, up to 15% for random rays against thousands of instances. `test/ray-missed-probe.m`.
- **Infinities and NaNs in fast maths.** `best < INFINITY` after a search that found nothing was true, `1 / x == INFINITY` false for a 0,
  `!(x < 1)` false for a NaN: the compiler took fast maths' word that there are neither. Apple's GPUs keep infinities there too, and so does
  the card now, at no cost (29 of FSR 3's shaders came out 0.2% shorter). `test/infinities-probe.m` has 93 such lines with an M5's answers.
- **SIMD-group sums and products where some threads do not run.** `simd_prefix_inclusive_sum`, `simd_prefix_exclusive_sum`, their products,
  `simd_product` and the quad group's prefix products were wrong inside an `if` that leaves threads out: the lanes were added up at fixed
  distances, and one that does not run adds nothing of those before it. They go from each running lane to the next one below now. 1600
  random programs with 877,000 results: more than half of the programs had wrong ones, none now. `test/simd-ops-probe.m` checks it.
- **Precise maths.** Without fast maths (MLX is built so) and in `metal::precise`, some functions were further off than Metal allows: `pow` and
  `powr` up to 171 units in the last place, `exp10` 74, `acosh` 245 near 1, `sinpi` and `cospi` without a right digit near their zeros, `sin`,
  `cos` and `tan` of more than a million (an infinity at 1e30), `fmod` with a large quotient; `sinh` and `cosh` were infinite just below the
  largest float. All are within Metal's limits now, `rsqrt` correctly rounded as asked, and a `half`'s of `pow`, `sin`, `cos`, `tan`, `asin`,
  `acos`, `atan` and `atan2` right to the last bit. `test/precise-math-probe.mm` checks 28 functions against the CPU.
- **Values read from the wrong place beside bytes.** A shader that reads bytes at `p + 3 * i` (a `packed_uchar3`, say) and a 32-bit value
  at `p + 4 * i` with the same `i` got another value for most `i`, and 16-bit reads could go wrong the same way. LLVM loads it from
  `(p + 3 * i) + i`, a base and an offset that are not aligned while their sum is, and the card drops the low bits of each part:
  measured on the RX 9070 XT. The LLVM we build splits an address only where each part is aligned now (`llvm-smem-alignment.patch`).
  2000 random programs with 16935 loads are right on an M5 and on the card; `test/translator-test.sh` checks the pattern.
- **Arrays of argument buffers with packed members.** `encodedLength` came out too long where a `packed_float3` or the like could be taken
  for a `float3` (32 bytes for `{ packed_float3 a; device uint *b; }`, not 24), as Metal's reflection does not tell them apart. All
  elements but the first were then written to the wrong place, and a shader that followed such a pointer stopped on a memory violation.
  The length is the function's own now. Random argument buffers found both: 1600 layouts, 19250 members, on an M5 and on the card, the
  length wrong in 19 layouts and 2 members read wrong before, none now.
- **`rdna4-qhd2=<1-3>`: a second 2560x1440 DisplayPort monitor above 60 Hz** (PR 240, off by default). Such a monitor was lit from the 1080p
  table, which stops its modes at 5/4 of that table's pixel clock, and its EDID was read in two blocks, while 165 Hz and more are often in
  a DisplayID block after those. With the option it is lit from a 2560x1440 table and its EDID read in four blocks: `1` up to 144 Hz, `2`
  up to 165 Hz, `3` up to what its link carries. 2560x1440 at 240 Hz on two AOC Q27G4ZR by its author; I have no such second monitor.
  Without the option: variable refresh's ignore-MSA bit is set again after a second display's link was trained for a larger mode, a
  DET share of 0 is never written, a deferred E-DDC segment is sent again, and sound follows the paravirtual port's mode switches. That
  ran on a Samsung 4K and a Lenovo 1080p at 144 Hz: sleep, display sleep, mode switches on both, a dropped pin and the game suite as before.
- **A second display whose link training fails at start-up comes back by itself.** With `rdna4-qhd2` a monitor that answers late at start-up
  is trained a second time; if that failed it stayed black until display sleep, and of two late monitors only one was remembered. It is
  tried again after about 1, 3 and 7 s now, each monitor for itself (PR 243). And with or without the option: a second display lit once the
  display clocks are up, whose link failed then, was connected at the next try without its modes, and macOS never showed it. Both seen on
  the card with a training made to fail on a Lenovo; two late monitors at once were not tried.
- **`rdna4-linkup=1`: the boot display's DisplayPort link trained up when a mode needs it** (PR 239, off by default). The firmware trains an
  AOC Q27G4ZR at HBR2, which carries 2560x1440 up to 165 Hz; with the option the modes of the monitor's largest link are offered, and a
  switch to one trains it (HBR3), with the old link and mode back if that fails. `2`: also a link the firmware left degraded, at start-up.
  DISPCLK is held at 1400 MHz then, and DCFCLK at 1000 MHz with two fast displays. 2560x1440 at 240 Hz on two AOC Q27G4ZR by its author.
  On a Samsung 4K, which has no mode that asks for it, with HBR2 counted as degraded in a test build: HBR3 at the first attempt, kept over
  display sleep, system sleep and DSC, and the old link back when the larger one was counted as failed. Without the option the boot
  display's poll and power requests take the extra pipes' lock now; sleep, mode switches and the game suite ran as before.
- **Less of WindowServer's time on each draw while a window is dragged.** A draw marks what it wrote in the copies kept of its
  target for shaders that read it (read copies). It found them by walking every one, under the global lock, and in WindowServer there
  are always some: in a Finder window's drag that walk was 14 % of the driver's time on WindowServer's main thread (47 of 339 samples).
  The copies are now also kept in a table by target, filled and emptied by the copies themselves under the same lock, so a draw looks
  up its own. On 0.6.0 with this change, not on `next`: in Tahoe 26.7 at 144 Hz, "looks like" 2560x1440, a Finder window dragged in
  circles by a script, 5 samples left there, the driver's time per composited frame 3.1 -> 2.2 ms, and about 100 frames a second
  against 81-94 before. A plain window and System Settings drag as before (143 and about 100 frames a second).
  On `next`, RX 9070 XT, a 4K 144 Hz and a 1080p 144 Hz display: 80 -> 10 samples in three drags, the frame rate unchanged.
- **WindowServer runs its compute kernels on the graphics ring** (issue 242), as every other process does already. Off the ring each one
  waited for the draws in flight and had the surfaces held in VRAM written back first, about 120 MB for each of some 8 kernels a second
  while a window is dragged. On the RX 9070 XT, a 4K and a 1080p display at 144 Hz, a Finder window dragged for 14 s: 1858-1892 -> 1981-2012
  frames, the wait for draws 267 -> 10 ms in 5 s, and nothing written back. Also run over system sleep, display sleep, mode switches, a
  second monitor lost and found, the probes and the game suite. `RDNA4_RINGDISPATCH=0`, in the environment or in
  `/var/tmp/RDNA4_RINGDISPATCH`, turns it off.
- **An app that quits while it draws no longer crashes on its way out.** Its work queue threads were still in the driver when `exit()` ran
  the C++ static destructors, and took a lock that was gone. The driver and its video plug-in are built without such destructors now
  (`-fno-c++-static-destructors`). `test/exit-probe.m` forces the case: 6 of 6 runs crashed before, 0 of 8 now.
- **`RDNA4_DRAWSTATS` works in WindowServer**, whose environment cannot be set: read from `/var/tmp/RDNA4_DRAWSTATS` too, as the other
  diagnostic switches are.
- **DisplayPort monitors that wake slowly or arrive late** (PR 237). A monitor that takes SET_POWER D0 and then refuses the first read
  (AOC Q27G4ZR after display sleep) stayed black while macOS had it online: its training is tried again now. One in standby at start-up,
  its pin high and its AUX silent, is told to power up before its EDID is read, and holds the login screen up for 7 s at most, not 20. A
  link lost because the pin dropped during a mode switch is remembered and trained when the pin is back. A head plugged in later scans its
  own surface, also after a mode switch of the boot display. On two AOC Q27G4ZR by its author; on a Samsung 4K and a Lenovo 1080p: system
  sleep, three display sleeps, the second monitor's pin low for 9 s and back. Neither of those two refuses the read.
- **The display's clock requests to the SMU one at a time** (PR 236). The memory clock, DISPCLK and DCFCLK requests share one mailbox but
  had no common lock, so an answer could go to the wrong thread. No minimum of memory level 0 is sent at start-up any more, only to let
  go of one the kext holds; with `rdna4-uclk` at the top level the memory clock counts as held; a low `rdna4-dcfclk` no longer prevents
  the raise that ODM 2:1 needs; and an extra display's fast mode raises DISPCLK first and is refused without it. On the card every minimum
  was met at start-up, over sleep and with each mode. `rdna4-uclk` and ODM 2:1 were not run on this version.
- **Uncompressed DisplayPort modes above 720 MHz on the boot display** (PR 238), such as 2560x1440 at 240 Hz: the DIG and the stream encoder
  run at two pixels a clock there, as Linux has them; the mode set left them at one. `make test` compares the mode with a Linux reference
  and the request timing of eight 2560x1440 modes. At 240 Hz on two AOC Q27G4ZR by its author, with the link trained up by a change that
  is not in yet; here only the modes below 720 MHz and over DSC ran, as before.
- **Shaders LLVM compiled wrongly, or not at all.** Random programs with floating-point maths, run on an M5 and on the card and judged by
  the CPU where the two differed, found three faults of the shader translator, all fixed. A value that is free to compute (a widened
  thread number) was moved out of an `else` and lost on some paths: wrong results, and in one program a store to a wild address that hung
  the GPU. `isnan` of a half vector with a negative constant in it was true for that constant, so its conversion to an integer gave 0.
  And kernels with a small array read at an index known at run time were refused ("it asks for dispatch/queue pointers") when they were
  not the first the translator had been given. Two of the three are changes to the LLVM we build (`llvm-structurizecfg.patch`,
  `llvm-fabs-known-bits.patch`), the first taken from LLVM's own later versions. `test/translator-test.sh` checks the last two.
- **Fragment shaders that never ended and took the graphics ring with them.** Random fragment programs found two kinds of endless loop. A
  write to a texture chosen by a branch, in a shader that also samples, sat in LLVM's loop over the textures of a wave's pixels, and the
  mask of pixels still to do was put back in each round (`llvm-waterfall-exact.patch` has fragment shaders use LLVM's older form of the
  loop). And a branch whose pixels were all discarded runs on without any pixel, where a loop whose end depends on a value all pixels
  share never saw it: the loop over the levels of a sample with an explicit level, or a shader's own. Such loops now end when no pixel is
  left. `test/translator-test.sh` checks both.
- **`barrierAfterQueueStages:beforeStages:` makes a render pass wait** (macOS 26's barrier between passes without a fence). It did nothing,
  so a pass could read what an earlier one had not finished writing where the driver cannot see it, such as a texture reached through an
  argument buffer. And `requiredThreadsPerThreadgroup` of a compute or mesh pipeline is what its descriptor asked for, not 0. A count of
  Metal's methods against the driver's classes found both. `BARRIER=1 test/fence-parallel-probe` checks the barrier.
- **Modes larger than the console on a monitor the GOP drives at 12 bits a component** (Gigabyte M28U, issue 227). The larger
  DisplayPort modes took 8 and 10 bits only, so a 2560x1440 console on a 4K monitor stayed the largest mode. A 12-bit RGB stream now
  goes to 8 (the framebuffer has 8 bits a component, so nothing is lost; HDR still sets its own depth), with the sequence `setBootHdr`
  used (moved to `setBootStreamDepth`), and 3840x2160 at 60 Hz fits the link the GOP trained (HBR2 x4). `rdna4-keepbpc=1`: as before.
  On an RX 9070 XT passed through to macOS Tahoe 26.7 (Proxmox), M28U on DisplayPort, OpenCore `Resolution` = `Max`: 3840x2160
  offered and lit at 60.003 Hz measured, Metal and the compute runtime up. `test/atomdump.cpp`: the stream depths.
- **Scaled modes on such a monitor too.** They were offered only when the largest mode fitted the console; now also when it fits
  the larger DP surface it is lit on. On the same M28U: "looks like" 1920x1080, 2560x1440 (5120x2880), 3008x1692 and 3360x1890 at
  60 Hz. `mtlprobe spin` in each, the presents of 10 s: 4K 546 (2 more than 7/4 of a frame late), 5120x2880 549 (4), 6016x3384
  472 (9); dragging windows at 5120x2880 44-59 a second, about 2 ms building each scaled frame.
- **No tearing on a boot display with the larger DP surface.** Once the surface was set up, the boot display's frames were no
  longer flipped at vblank, in any mode, but copied into the buffer it scans: a window dragged slowly showed a tear line. The
  mode switch, which moves the plane between the console and the surface (and reads where it scans), now holds the flips
  instead (`pvHoldFlips`): the plane goes back to the head's own surface, frames are copied there until the switch is done, and
  the next frame is flipped again. Same M28U, on a build that also lit 4K at 120 and 144 Hz over DSC from the surface: flipped
  on the console and on the surface, no tearing seen; 4K at 60, 120 and 144 Hz, 1440p at 60 and 144 Hz and "looks like"
  2560x1440 at 60 and 144 Hz switched to in turn, none failed; 4K60 presents 298 -> 478 in 10 s.
- **3840x2160 at 120 and 144 Hz (DSC) from a console smaller than 4K.** DSC modes needed the OpenCore console at the mode's own
  size, and the M28U's GOP lists no 4K mode (it trains HBR2 from DPCD 0x000 and runs 12 bits, which leave 4K60 out), so its
  console stops at 2560x1440. A DSC or UHBR mode may now run on the larger DP surface when that is the mode's size: the modes are
  offered again once the surface is set up (`offerFastModes`), pipe 0 is lit again scanning the surface, and macOS draws there as
  in the other larger modes. If the DSC stream does not light, the mode macOS runs is set again from the 3840x2160 table. Same
  M28U: 3840x2160 at 143.999 and 119.999 Hz offered (4 slices, 16 bpp), 4K144 lit at 144.010 Hz measured on four HBR3 lanes,
  DISPCLK 1400 MHz, a clean picture; `mtlprobe spin` 143 fps, 1434 presents in 10 s; 4K144 -> 4K60 (60.002 Hz) -> 4K144
  (143.989 Hz); "looks like" 2560x1440 at 144 Hz offered.
- **A picture after sleep on more boards and monitors** (issue #216, LuisFellp's patch). Which plug-detect pin belongs to which DisplayPort
  channel came from the table of one board: on a card wired otherwise the monitor stayed without signal after a system sleep. It comes from
  the card's own VBIOS now. The display memory settings are kept at every boot, not only with a 3840x2160 boot display (thin flickering
  lines after a wake), and the pointer's image is put back (a square of noise beside it). LuisFellp: two sleeps in a row at 2560x1440,
  144 Hz, macOS 26.7.5. Here, macOS Tahoe 26.6.2 with a 4K DisplayPort monitor beside a 1080p one: a sleep, and one more with
  the table made wrong on purpose, which the VBIOS's wiring put right.
- **A DisplayPort display's link is looked at after display sleep** (found by LuisFellp in issue #216). Turning the boot display on again
  only woke the monitor and started the stream: a link that had dropped meanwhile left it without a signal. The checks that follow an
  unplugged cable, 3, 7, 15 and 30 s after, now follow display sleep too, and light the display again where the link is gone. Tested with a
  kext that turns the transmitter off with the display, on an RX 9070 XT, macOS Tahoe 26.6.2: the link was back at 3840x2160, 60 Hz
  uncompressed and 144 Hz over DSC. Whether this was the reported case is not known.
- **System sleep: a boot display that wakes slowly, and a dark wake that goes back to sleep** (#244, burakkavak). The boot display was lit
  while its plug-detect pin was still low after a wake: it stayed black, and the display beside it had flickering lines. The driver now waits
  for it, 8 s at most, and keeps the display memory settings without it too. And macOS announces the sleep that ends a dark wake differently:
  the card was not prepared for it, and nothing came back at the next wake. The author's RX 9070 XT, macOS Tahoe 26.7.5, two 2560x1440 monitors at
  144 Hz: two dark wakes that went back to sleep, then a wake with both pictures. An ordinary sleep and wake also ran on macOS Tahoe 26.6.2.
- **Old frames in Chrome and Electron windows** (#245, AizawaHikaru233): WindowServer mapped an app's picture anew for nearly every frame and ran
  out of GPU addresses. It keeps the mapping now. One animated Chrome window on an RX 9070 XT: about 145 new mappings a second and 14.2 of
  16 GiB of addresses before, about 2 a second and 2 GiB now.
- **GPU addresses that no page table could back** (#246, AizawaHikaru233): the last 36 MiB of an app's 16 GiB were handed out, then failed to map.
- **Fragment functions that write memory run for hidden pixels too** (#232, shaderforge), as Metal asks, also where hierarchical depth rejects
  them, unless they say `[[early_fragment_tests]]`. `test/early-fragment-probe.m`: 12 of 144 cases wrong before, 0 now.
- **Hierarchical depth in passes with a stencil** (#233, shaderforge), for draws that do not test it: hidden pixels at about 2590 Gpixel/s
  instead of 625. `test/hiz-probe.m`: 0 of 1470 cases wrong, with and without it.
- **Integer textures at an explicit LOD in vertex and fragment functions** (#234, shaderforge): negative texels came from the next level.
  `test/argument-lod-probe.m`: 16 of 40 cases wrong before, 0 of 160 now.
- **Dynamic libraries in render and mesh pipelines** (#235, shaderforge); `supportsRenderDynamicLibraries` says YES. Such a pipeline's draws
  were left out before. Two libraries may have helpers of one name now, for kernels too. `test/render-dynamic-library-probe.m`: 39 cases, 0
  wrong.
- **Model files in the card's memory** (#219, shaderforge). A file mapped only for reading, from 64 MiB (llama.cpp's models), is copied into
  VRAM when an app wraps it in a buffer, as long as 1 GiB stays free: read at 13.5 GB/s instead of 1.2 GB/s in
  `test/weights-overflow-probe.m`. `RDNA4_FILE_VRAM=0`: over PCIe as before.
- **ggml's matrix products on the matrix units without shuffles** (#220, shaderforge), flash attention's too. The author's numbers for
  llama.cpp with Qwen3-8B Q4_K_M: prompts at 1878 instead of 1679 tokens/s. MLX is as fast as before. `test/matrix-units-probe.m`: 142
  kernels, 0 wrong.
- **Compute work beside the draws, off by default** (#221, shaderforge). `RDNA4_ASYNC=1` gives command buffers of dispatches alone to the
  card's compute queue, with 75 % of the compute units while the app draws. `test/async-queue-probe.m`: 0 of 16 cases wrong, on and off.
- **Pipelines compiled in parallel translate a shared function once** (#222, shaderforge), and `useResources:` takes time in
  proportion to the textures named, not to their square.
- **As many `gpuResourceID`s as an app asks for** (#223, shaderforge). The 32769th texture or sampler got the handle 0, and a shader that used it
  faulted. `maxArgumentBufferSamplerCount` is 4096.
- **Shaders with argument buffers, as MoltenVK makes them** (#224, shaderforge): explicit LODs of a texture from an argument buffer (80 of
  144 draws wrong before, 0 now), a fragment function's writes through one, and an unused `[[sample_id]]` runs once a sample (6 of 62
  cases wrong before, 0 now).
  These six on an RX 9070 XT, macOS Tahoe 26.6.2: their probes, all the others, MLX's 72 operations, a system sleep and the muted suite.
- **Crash in OBS and Steam** (`-[RDNA4Held sync]`, issue #207, found by LuisFellp). Two `IOSurfaceRef`s can name one surface, and the
  driver's cache of surfaces, kept by their ID, held only the first. A texture made of the second used it without keeping it: once the app
  let go of it, the next draw read freed memory. Each texture, and each surface's copy in VRAM, now keeps the one it was given.
  `test/surface-owner-probe.m` on an RX 9070 XT, macOS Tahoe 26.6.2: 2 of 4 cases crashed before, 0 wrong now; also the other probes and
  the muted suite. Not run with OBS or Steam themselves.
- **Hidden pixels rejected 8 by 8 (hierarchical depth).** A single-sampled depth texture keeps the nearest and farthest depth of every
  8x8 tile, and the card drops whole tiles before it shades them. 32 full-screen layers at 3840x2160, all but the first hidden: 4.29 ms
  before, 0.42 ms now; with none hidden, the same as before. Games with little hidden pay for it: vkQuake 190 -> 185 fps, vkQuake2
  247 -> 246. Draws that test the stencil go without it, as Mesa has them for a fault of these cards. `RDNA4_HIZ=0`: off.
  `test/depth-reuse-probe.m`: 0 of 72 wrong.
- **An upload goes to where the texture is.** A managed texture written by a blit, then drawn into, then written again in one command
  buffer: the last upload went to its old place in the Mac's memory. `test/blit-vram-probe.mm`: 1 of 16 wrong before, 0 now.
- **Copies of rows aligned to 4 bytes only** (one- and two-byte pixels) by a kernel too, where only 16 went. `RDNA4_KERNELCOPY4=0`: as before.
- **The wait between draws is the card's own** (pixel wait sync) instead of a word in memory that the card polls. As fast in the
  benchmarks. `RDNA4_PWS_BARRIER=0`: as before.
  These four on an RX 9070 XT, macOS Tahoe 26.6.2, the probes with each on and off, a system sleep, and the muted suite.
- **Apps are told the card's video memory.** `recommendedMaxWorkingSetSize` answers what the kext gives programs for buffers
  (15104 MiB on a 16 GB card) instead of 3 GiB; WindowServer still gets 3 GiB.
- **Large buffers are counted over all programs.** A buffer over 256 MiB that did not fit the card is the program's own memory
  imported into the GPU, which the kext did not count: only each program's own cap held, so two could wire half the Mac between
  them. The driver now marks them (`RDNA4_HOST_OWNED`) and the kext holds all of them together to a quarter of the Mac's
  memory (4 to 12 GiB), the cap one program already had. Memory a program lends (`newBufferWithBytesNoCopy:`) is not counted.
- **The installer keeps the full BAR on macOS 26.7.3**, where the kext's patch applies too.
  The three above ran on an RX 9070 XT, Ryzen 5 9600X with 32 GB, macOS Tahoe 26.7.3, as 0.6.0 with 4d22733c and these
  changes: `test/working-set-probe.m` alone, in pairs (five times at the full size) and three at once, nothing wrong and no
  hang. Not run: other cards, a system sleep with the card full. On the 16 GB Ryzen 7 9700X, macOS Tahoe 26.6.2: alone and in pairs
  at the full size nothing wrong, and with the pieces the driver holds aside counted once, 0 of 48 large buffers refused (16 to 20
  before); probes and muted suite clean.
- **Metal's shader library, checked function by function against an M5.** 5,060 small shaders cover it; 4,442 of them ran as kernels on
  both GPUs with the same inputs. What was wrong or missing:
  - `atan`, `atan2` and `asin` were up to 3,400 units in the last place off, now under 3. `precise::` sine, cosine and tangent, and a
    half's, lost accuracy with large angles (a half's `sin(100.5)` was 0). `pow` of a negative number to a whole power known at run
    time was 0. `precise::fmod`, `atan2` and `fract` take infinities and NaN as they should.
  - `frexp`, `ilogb`, `simd_any`, `simd_all`, `quad_any`, `quad_all` and a patch's number of control points.
  - Bicubic samplers (Catmull-Rom, as Apple's GPUs), samplers that return the least or greatest texel, a sampler's LOD bias, and the
    nearest texel right before the next one's edge.
  - Run-time offsets of samples from smaller levels, and with gradients; the y, z and w that texture atomics return; texture buffers
    made by the device instead of over a buffer.
  - On the RX 9070 XT, macOS Tahoe 26.6.2, and an M5: `shader-library-probe` 0 of 30 wrong, `tessellation-probe` 0 of 132. What still
    differs between the two GPUs are races, ties and results Metal leaves undefined.
- **Ray tracing: motion blur and instances of instances.** `supportsPrimitiveMotionBlur` is YES now: triangles, boxes and curves that move
  over any number of keyframes, instances that move by matrices or by components (scale, shear, turn, place), borders that clamp or vanish,
  `extended_limits`, and `max_levels` for intersectors and queries, with the instances' IDs as arrays in results and intersection
  functions. A ray that does none of this costs what it did.
  `test/ray-motion-probe.mm` works out 20,000 rays a scene on the CPU: 19 scenes and 4 function tables, 0 wrong on the RX 9070 XT, macOS
  Tahoe 26.6.2, and on an M5; the older ray probes 0 wrong.
- **Draws whose shaders need more scratch memory.** A vertex or fragment shader may use 4 KB of it a lane instead of 520 bytes (a large
  local array, a ray through several levels); before, such a draw was left out. The larger ring, 134 MB of VRAM, is made by the first
  program that needs it, for itself. `test/draw-scratch-probe.m`: 0 of 6 wrong.
- **Every vertex attribute format.** The 10-10-10-2, 11-11-10 float and 9-9-9-5 formats were read as 0 by vertex functions and refused for
  kernels. Ray tracing takes a triangle's corners in the whole-number, BGRA and 10-10-10-2 formats too, as an M5 does.
  `test/vertex-format-probe.m`: 0 of 217 wrong on the RX 9070 XT, macOS Tahoe 26.6.2, and on an M5.
- **Textures that stayed black after streaming.** A new managed texture or buffer filled by one queue while a command buffer committed
  before waited for that (an event) was overwritten with the zeros a new resource starts with. So was every managed texture that Metal's
  own file loading (`MTLIOCommandQueue`) filled. Those zeros are now written before anything can overtake them. `test/new-managed-probe.m`:
  12 of 24 wrong before, now 0. `test/file-loading-probe.m`, files plain and in five compressions into buffers, textures and memory: 25 of
  44 wrong before, now 0. Both on the RX 9070 XT, macOS Tahoe 26.6.2.
- **Shader functions that call themselves** or each other, however deep the data takes them, in kernels and in shaders of draws; before, such
  a pipeline was refused. Each thread has a stack for them (7680 bytes in a kernel, 1920 in a draw); a call that no longer fits returns 0.
  `test/recursion-probe.m`: 0 of 12 cases wrong on an M5 and on the RX 9070 XT, macOS Tahoe 26.6.2.

- **HDCP on DisplayPort, on by default.** A lit monitor's link is encrypted by itself within a few seconds, with HDCP 2.2 if the
  monitor has it, otherwise 1.4, and checked every 2 seconds. Encryption ends before a mode switch, display sleep, an unplug or any
  other training of the link, and starts again after it. `rdna4-hdcp=0` turns it off, `rdna4-hdcp=2` leaves it to
  `debug.rdna4_hdcp`. The keys stay in the card's security processor. Not done: HDMI, docks and receivers that pass HDCP on
  (repeaters), DisplayPort 2.1 links. Protected video still does not play: FairPlay stops before the link matters.
  On the RX 9070 XT, macOS Tahoe 26.6.2: both DisplayPort monitors encrypted by themselves after the start, a system sleep, display
  sleep, two mode switches and a simulated unplug, by the security processor's own report, with a normal picture on both after a
  start; muted suite clean.
- **Metal comes up when the card's memory window was moved after the firmware lit the display** (issue #201: Resizable BAR on, resized by
  OpenCore or Clover, the console reported at an address outside BAR0). The driver found no place for its own memory then. It now takes
  the console's place from the display pipe that shows it. The state itself was not reproduced here: tried on the RX 9070 XT, macOS
  Tahoe 26.6.2, with a wrong console address put in on purpose (Metal, sleep and wake, two mode switches, HDCP on both monitors).
- **A long dispatch of one app is no longer taken for another app's hang** (#202, @shaderforge). When nothing moves for 30 ms, the
  driver looks at whose work is running on the card, and an app that waits behind it keeps waiting. The limit of 2 seconds stays. On
  the RX 9070 XT: dispatches of up to 1.3 s beside the desktop, every result right, no queue taken off.
- **Small gaps in the shader translator** (#203, @shaderforge): packed `rg11b10f` and `rgb9e5` values, gather offsets known only at run
  time, constant tables with several indices, a choice between two constant samplers or between a constant and a buffer.
  `small-functions-probe`: 0 of 13 wrong, before 13 of 13.
- **Triangles, boxes and instances with NaN or infinite numbers no longer crash the app** while an acceleration structure is built
  (#204, @shaderforge). `ray-not-finite-probe`: 0 of 10 wrong.
- **Function tables of render pipelines, the cases left** (#205, @shaderforge): functions added to a pipeline later, tables of mesh and
  object functions, `size()` and `empty()` of visible function tables, and an error where a linked function cannot be translated.
  `render-function-table-probe`: 0 of 59 wrong.
- **An indirect dispatch of far too many threadgroups fails with an error** instead of completing without having run (#206,
  @shaderforge). `huge-grid-probe`: 0 of 11 grids wrong.
- #202 to #206 together on the RX 9070 XT, macOS Tahoe 26.6.2: sleep and wake, every probe, the MLX checks and the muted suite, without
  a GPU hang or a crash.
- **Cut-out leaves and fences cast their own shadow, not their card's** (issue #135). In a pass that writes only depth (shadow maps, Unity's
  depth texture) the card did not see which pixels a shader had discarded, and wrote the depth of the whole quad. `[[early_fragment_tests]]`
  now writes the depth of a discarded pixel too, as Metal says. `depth-discard-probe`: 0 of 1,008 wrong on the RX 9070 XT, before the fix 360
  of its first 504. Not changed: the paravirtual device (`PVGPU=1`), which has the same fault.
- **Multisampled drawing is up to five times faster** (issue #135). The card can keep the samples of a pixel compressed, but only in memory
  whose page table entries say so, and the kext never set that bit. Multisampled textures of 2 MiB and more now have it (not those in a heap);
  it needs this version's kext and bundle together, and `RDNA4_MSAADCC=0` in a program's environment turns it off. Eight layers of 16-pixel
  quads into RGBA16Float at 2560x1440 (`msaa-bench`), RX 9070 XT, macOS Tahoe 26.6.2: 1.6 to 0.4 ms with 2 samples, 5.2 to 1.1 with 4, 8.6 to
  5.0 with 8; vkQuake's demo1 at 1920x1080 from 134 to 187 fps. Each new multisampled texture is first cleared, which takes 0.1 to 0.8 ms. `msaa-compressed-probe`: every sample as without
  compression, 0 of 810 cases wrong. A multisampled texture's contents do not survive a system sleep; games draw them anew every frame.
- **Curves in ray tracing** (`MTLAccelerationStructureCurveGeometryDescriptor`): round and flat, every basis (B-spline, Catmull-Rom, linear,
  Bezier) and end cap, for intersectors, intersection queries and intersection function tables, through instances, with primitive data. A
  ray is tested against the curve itself (`rtcurve.h`), not against triangles made of it. A shader has to ask for `curve_data` or say
  that it expects curves (`assume_geometry_type`), otherwise it passes them over; Apple's GPUs find them either way. Where two flat
  straight segments overlap on the inside of a bend, the nearer hit is taken, which can be the other segment than on Apple's. Curves in
  motion are not supported, as nothing in motion is.
  - On the RX 9070 XT, macOS Tahoe 26.6.2: `curve-probe` 0 wrong, 36 kinds of curves with 4,096 rays each, every hit where the CPU's
    reference has it. The reference itself was compared with an M5. Every other probe as before, muted suite clean. Ray shaders
    without curves compile to the same instructions as before.
- **Metal 3 methods that were missing**: shader logging (`MTLLogState`, `os_log` in shaders), shared texture handles, memory owners
  (`setOwnerWithIdentity:`), errors that name the encoder that failed, the limits a render pipeline reports, sampler settings with
  their own level-of-detail range for mesh and object functions, and what Metal's API validation asks a driver.
  - On the RX 9070 XT, macOS Tahoe 26.6.2: `metal3-gaps-probe` and `shader-log-probe` 0 wrong, both of Metal's validation layers run, every
    other probe as before, muted suite clean.
- **5120x1440 monitors get their native size at 60 Hz** (issue 193; not yet run on such a monitor). The rule for request timings goes to
  5120 pixels across, and the surface for modes larger than the console is made for a 3840x2160 console too, as wide as the monitor's
  widest mode. DisplayPort, the only display at boot. `checkrule.py`: 0 of 66,000 values differ from Linux's in 3,000 random timings,
  5120-wide ones among them; the host tests have the monitor's EDID.
  - macOS hid the plain mode and offered only its HiDPI half, "2560x720": it lists nothing plain that is wider or taller than the display's
    default, and took 3840x2160, which the EDID's base block prefers, for that. The driver now names the monitor's own size as the default.
    Plain 3840x2160 is then offered only as its HiDPI half on such a monitor.
  - On the RX 9070 XT, macOS Tahoe 26.6.2, with the monitor's EDID in place of the real one's and the two checks that refuse this off: listed,
    the default, five switches measured at 60 Hz by the card, two of them at login. Screenshots of the plain mode fail there (the
    HiDPI one works); the cause is not known.
- **A mode wider than the console no longer writes past the end of a kernel buffer.** In a verbose boot (`-v`) macOS's text console keeps one
  byte for each text column and does not make room when a wider mode is set first at login, for example 5120x1440 after a 3840x2160 console.
  That can go unnoticed; once it was a panic in `initialize_screen`. The text console now never gets wider than it was. On the RX 9070 XT, macOS Tahoe
  26.6.2: the login that had panicked.
- **Fixed-function state drawn as an M5 draws it.** 1,500 random states (blending, multisampling, viewports, scissors, depth, stencil,
  bias, layers, clip distances, points, lines) drawn on both GPUs and compared pixel by pixel. Fixed:
  - Dual-source blending: an alpha equation of its own went to the green (BGR10A2) or was replaced by the colour's (RGB10A2, RGBA8);
    a shader with a second source drew its neighbour's colours where the blending took none; pixels at the edges of lines, points and
    triangles got half of their values from an uncovered neighbour.
  - A viewport that starts or ends inside a pixel lost that pixel, and a point or a wide line centred past the viewport was dropped
    whole. Primitives are now cut by the scissor, as far as the rasterizer's fixed point reaches, and not by the clipper.
  - Alpha to one changed every attachment's alpha and the second source's: attachment 0's only. Alpha to coverage of one sample kept a
    pixel at exactly 0.5: more than half.
  - A shader's own depth and a depth bias were kept within the viewport's depth range without depth clamping: within 0..1 only.
  `test/fixed-state-probe.m` checks each on both.
- **Copies write their own bytes and none beside them.** 4,000 random sequences of copies, fills, uploads, clears and read-backs among
  textures of every type, 30 formats and every storage mode, compared byte for byte with an M5; 86 of the first 1,000 differed. Fixed:
  - A texture copied to a buffer with its rows or images apart zeroed the bytes between them.
  - A managed texture or buffer that the GPU had written and the CPU then wrote in part lost the GPU's bytes between the CPU's rows or
    ranges: they were sent as one piece from the CPU's older copy.
  - Rows of one- and two-byte formats that do not start and end on four bytes were copied by the CPU, after a wait for the card; the
    card copies them now, as all others.
  - A private 1D texture said it was shared.
  What is left differs in how a depth clear of 0.5 rounds to 16 bits. `test/copy-gaps-probe.m`: 45 of its 242 checks failed before,
  none now, none on the M5.
- **Blending beside a target the shader does not write.** With a target of 16-bit integers or a 32-bit format in the pass that the
  fragment shader leaves alone, blending into the others gave wrong values: a neighbouring pixel's channels in R8 and RG8, the alpha of
  the wrong equation in RGBA8 and RGB10A2, a wrong green in BGR10A2. 2,000 random draws into several targets, compared with an M5, found it.
  `test/blend-formats-probe.m` has the case for each format: 50 of its 288 failed before, none now.
- **The size of an array of one.** A shared or managed 2D texture seen as a 2D array said it had 16, 64 or more slices (its rows' length),
  so a kernel that asked for the last one read past the texture. 3,000 random texture reads, compared with an M5, found it;
  `test/texture-calls-probe.m` checks it.
- **A kernel's or shader's writes into sRGB textures are stored as sRGB**, as Apple's GPUs store them: the card's image stores leave the encoding
  out, so such a picture came out much too dark (a linear 0.12 was stored as 31, not 98).
- **RGB9E5 and the one- and two-channel sRGB formats as render targets.** Pipelines that drew into them were refused. They clear, draw,
  blend and resolve now, the sRGB ones in linear light. (Apple lists them as targets for its own GPUs only, so apps made there use them.)
- **Dark clears of sRGB targets.** A clear colour took its place on the sRGB curve after it was rounded to 8 linear bits: 0.003 was stored
  as 13, not 10. `test/target-formats-probe.m` checks it, `test/resolve-format-probe.m` the new formats' resolves.
- **Stencil resolved by the depth's nearest sample** takes the last of samples equally near, as an M5 does (the first before). 4,000 random
  render passes (clears, loads, resolves into levels and slices, depth and stencil), compared with an M5, now differ in the last bits only.
- **`[[point_size]]` from a mesh shader.** Points a mesh put out were one pixel whatever size it gave. 1,500 random mesh draws (object
  stages, payloads, culled primitives, layers, indirect grids) and 1,500 random atomic operations on buffers, threadgroup memory and
  textures, compared with an M5, found nothing else. `test/mesh-shader-probe.m` checks the sizes.
- **`[[barycentric_coord]]` gives each weight to its own corner.** The rasteriser turns a triangle's corners round as it draws, and the
  weights came out in its order: two triangles in three had them on the wrong corners (wireframes and shaders that fetch their own
  vertices). `test/barycentric-probe.m`; 1,500 random triangles in every way to interpolate, 1 to 4 samples, now agree with an M5.
- **Two 16-bit halves put together kept their bits.** `(y << 16) | 1` of a 16-bit `y`, and a small `uchar` array read with a computed index,
  could come out with a bit too many: LLVM 23's own fault, in a register mode it turned on for this card, which is off again. No speed lost.
  4,600 random programs (loops, switches, arrays, calls, every integer width) now give an M5's results or, where an M5 is wrong, a CPU's.
- **A compute program that crashes on the GPU no longer takes the desktop's graphics with it.** One that wrote far outside its memory left
  the card's graphics standing for every program until a restart, when its work ran on a queue of its own (the default since 0.5.0).
  Now only its own work is ended, after two seconds, and it gets an error; WindowServer and the next programs go on. RX 9070 XT, three
  such crashes in two boots. A draw that hangs still needs a restart.

## 0.6.0 (2026-12-27)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, unless a line says otherwise)

- **Most of Metal 3 is there**, much of it by @shaderforge: mesh and object shaders, tessellation, indirect command buffers encoded by
  the CPU or by a shader, ray queries, bounding boxes and intersection functions, function pointers, dynamic libraries, binary
  archives, argument encoders, heaps, 8x MSAA, programmable sample positions, raster order groups, occlusion queries that count, GPU
  timestamps, and every texture call of the shading language.
- **Faster**: pixels at the card's full rate (up to four times), HDR games up to 60 %, OpenGL games up to 28 %, ray tracing 1.7 to 3
  times, new shaders ready up to five times sooner, clears and uploads up to twenty times.
- **Machine learning**: MLX's matrix multiplies at about 28 TFLOPS in FP32 and 124 in FP16, its results kept on the card, quantized
  models on the matrix units. Still experimental: single operations were tested, not a whole model.
- **Displays**: any refresh rate a monitor announces on the DisplayPort boot display, up to 3840x2160 and a pixel clock of 1080 MHz; the
  login screen up to 11 seconds sooner; about 30 W less while the displays sleep with a fast mode set; HDCP on the link as an opt-in test.
- **Installing**: a disk image whose installer does the EFI partition too, RDNA4 Gadget in 18 languages, and a build without Xcode.

- **A shader the driver has not seen before is ready up to five times sooner.** A game waits for it when something new comes on screen. The
  translator was started anew for each function, one after the other; now it stays for the next one (and leaves after ten seconds without
  any), and a pipeline's vertex and fragment functions are translated at the same time. RX 9070 XT, a small pipeline: 50 to 9 ms, one with
  16 lights in a loop: 59 to 17, a kernel: 38 to 20, 64 pipelines asked for at once: 450 to 120-200. A translator that crashes still costs
  only its own function. `RDNA4_TRANSLATOR_PIPE=0` in a program's environment: one for each function, as before. `test/translator-pipe.py`: the same bytes both
  ways for 151 functions; `test/pipeline-bench.m` measures.
- **New buffers and textures are made up to five times sooner, without a stall after many of them.** The kext gives out memory that the card has
  cleared; the driver cleared it a second time from the CPU, over PCIe, or left that to the next command buffer. 200 new 4K textures made
  one wait 0.9 s. Now only small memory used again is cleared so. RX 9070 XT: a private buffer of 16 MB 3.9 to 0.8 ms, a managed
  4096x4096 texture 14 to 6 ms, writing all of it 16 to 5 ms. `test/new-memory-probe.m`: 0 of 696 cases wrong.
- **An app's own memory need not start on a page** (#194, by @shaderforge). `newBufferWithBytesNoCopy:` over other memory gave a copy, so what the
  card wrote never reached the app; llama.cpp reads its results that way. `test/nocopy-unaligned-probe.m`: 0 of 7 cases wrong, 5 before.
- **`RDNA4_APPLE_FAMILY=N`** (#195, by @shaderforge) in a program's environment: the device also answers Apple GPU families 1 to N, which
  llama.cpp and whisper.cpp ask for before they use their fastest kernels. Off by default; only for programs that compute and do not draw.
- **Many small texture copies are up to eight times faster on the card** (#196, by @shaderforge). A blit encoder's copies run side by side where they
  touch nothing in common. RX 9070 XT, 510 copies of 64x64 pixels: 1.09 to 0.13 ms. `test/blit-regions-probe.m`: 0 of 35 cases wrong.
- **Kernels that call Apple's own backend are refused instead of hanging the card** (#197, by @shaderforge), some of MetalFX and MPSNeuralNetwork
  among them; MPSNDArray's running sums now work. `test/buffer-array-probe.m`: 0 of 20 cases wrong.
- **Kernels whose helper functions have large arrays need less scratch memory** (#198, by @shaderforge), as a ray tracer's traversal stack does:
  arrays never in use at the same time share a place. `test/array-lifetime-probe.m`: 0 of 7 cases wrong, one refused before.
- **Shared buffers over 256 MiB are usually made faster** (#199, by @shaderforge). RX 9070 XT, 320 MiB: 116 to 78 ms, with gaps in the
  process's addresses 179 to 44. `test/large-alloc-bench.m` measures.
- **Drawing fills pixels at the card's full rate, up to four times what it was.** Private render targets lay in the card's memory row by row,
  which the hardware writes at a quarter of its speed; those of 64 KiB and more are now kept in tiles, with the card's binning on.
  RX 9070 XT, 4096x4096, in billions of pixels a second: RGBA8 99 to 399, blended with an alpha equation of its own 49 to 209, RGBA16Float
  55 to 209, a draw that writes no colour 209 to 3350, one hidden by the depth test 209 to 404. Copies between such targets are faster (4K:
  0.44 to 0.04 ms), and so are small uploads (5.7 to 2.7 us); copying a 4K one to a buffer takes 0.2 to 0.3 ms longer. vkQuake went from
  86 to 93-98 fps (with the fix below), vkQuake2 from 195 to 200. `RDNA4_TILED=0` in a program's environment turns the tiles
  off. `test/tiled-target-probe.m`: 0 of 747 cases wrong; `test/fillrate.m` measures.
- **vkQuake no longer loses walls and floors for a frame.** The game's culling kernel writes how much each draw draws, and the driver could
  read that before the kernel had finished, where the buffer was in the Mac's memory. While they may still be written, the card now reads
  the arguments itself, in order and without the CPU waiting (`RDNA4_CARDARGS=0`: the CPU waits and reads them, 2 % slower in vkQuake).
  `test/indirect-args-probe.m`: 0 of 10 cases wrong.
- **Large clears and uploads are up to twenty times faster.** Depth clears, buffer fills and what an app wrote into a managed buffer went through
  the command processor's own copy engine; from 64 KiB on a small kernel does them now, as it did copies of 256 KiB and more. RX 9070 XT:
  4 MiB cleared in 3.8 us (46 before), 64 MiB in 31 (720), 1 MiB uploaded in 7.4 (45). vkQuake2, which clears two 5120x2880 depth
  buffers and uploads 3 MB a frame, went from 202 to 257 fps, vkQuake from 97 to 114. `RDNA4_KERNELCOPY=0`: the copy engine, as before.
- **HDR games run up to 60 % faster.** An app's finished frames stay in the card's memory, where the desktop reads them; those of 8 bytes a
  pixel (RGBA16Float) did not, and crossed PCIe twice, 66 MB each time at 4K. MetalQuake at 3840x2160 with HDR on: 100 to 154-165 fps.
  `RDNA4_APPHELD=0` in a program's environment: as before, for all its frames.
- **OpenGL games run up to 28 % faster.** Since 0.5.5 an OpenGL app's draw thread put its own command buffers together, a job that belongs to
  the driver's thread; a game held up by its draw thread paid for it. OpenMW at Seyda Neen: 89 to 115 fps. Programs that do not use
  OpenGL are as they were. `RDNA4_INPLACE=0`: no program does it.
- **Multisampled depth and stencil are resolved.** The driver told programs it could and then left the texture they asked for empty, with no
  error. Every filter works (the first sample, the nearest, the farthest; a stencil by its depth's sample), into any level and slice.
  `test/depth-resolve-probe.m`: 0 of 108 cases wrong (108 before).
- **Multisampled textures are copied.** A blit encoder's copy between two multisampled colour, depth or stencil textures was refused, or for
  depth left out without an error. `test/samples-copy-probe.m`: 108 of 108 cases wrong before, 0 now.
- **Shaders can encode indirect command buffers.** A renderer that picks its draws on the card (`render_command` and `compute_command` in a
  kernel) got no pipeline for that kernel. Draws, indexed draws and dispatches now work, with pipelines, buffers, threadgroup memory and, on
  macOS 26, state of their own, over what the CPU encoded or on their own, and reset, copied and executed in the same command buffer. The CPU
  waits for the card once an execute and then submits the draws, 16384 of them in 31 ms (15 encoded by the CPU as plain draws). Visibility
  results count these draws too. `test/shader-icb-probe.m`: 0 of 1687 cases wrong.
- **Shaders can run once a sample, and masks of samples are kept.** On multisampled targets a fragment function that asks for its sample
  (`[[sample_id]]`, a value interpolated at the sample) ran once a pixel and always saw sample 0; it now runs for each. A `[[sample_mask]]`
  it writes covers exactly those samples (it used to be all or none), one it reads is what the primitive covers, `get_num_samples` and
  `get_sample_position` answer for the pass, centroid values stay inside the primitive, and alpha to coverage gives as many samples as the
  alpha says rather than all from one half on. `test/per-sample-probe.m`: 0 of 35 cases wrong, before 22; the same on Apple's GPU.
- **Tessellation.** Pipelines with a post-tessellation vertex function were refused and `supportsTessellation` said no. Triangle and quad
  patches now draw, with all four partition modes, patch and control point index buffers, factors a patch, an instance or both, scaled and
  capped, and indirect patch draws. The CPU cuts the patches when the draw runs, with Microsoft's reference tessellator from Mesa, and
  waits for the card first if it is still writing the factors. Indirect command buffers take patches as well, encoded by the CPU or by a
  shader; a shader's makes the CPU wait for the card again, for the factors. `test/tessellation-probe.mm`: 0 of 132 cases wrong, the same as
  on an Apple M5.
- **8x multisampling.** Colour, depth and stencil targets of 8 samples draw, copy and resolve; the driver took 2 and 4 only. The samples lie
  where Metal, Direct3D and Vulkan have them. `test/per-sample-probe.m` 0 of 50 cases wrong, `test/samples-copy-probe.m` and
  `test/depth-resolve-probe.m` 0 of 162 each, all now with 8 samples, the same as on an Apple M5.
- **Multisample resolves in the texture's own format.** A pass that resolved an RG11B10Float, R32Float, RG32Float, RG16Float, RG16 or RGBA16
  unorm or snorm, or RGBA8 snorm target averaged its bytes as another format's channels and wrote wrong pixels. RGBA32Float targets can be
  multisampled now too. `test/resolve-format-probe.m`: 0 of 72 cases wrong, 30 before, 0 on an Apple M5. The paravirtual mode still has the
  fault for the 4-byte formats among them.
- **Textures can be placed in heaps.** A program that lays out its own memory in a placement heap got no texture there, only buffers. Every
  kind works now (render targets, mip levels, arrays, cubes, volumes, BC, depth, multisampled), in private and shared heaps, and textures that
  overlap share their memory. `heapTextureSizeAndAlignWithDescriptor:` gives the exact size; it was a guess, too small for some.
  `test/placement-texture-probe.m`: 0 of 168 cases wrong.
- **Vulkan programs no longer crash when they change their resolution.** The picture was handed back to the program while it was still being
  copied to the window; one that destroyed its swapchain then took the memory away under the copy (vkQuake, with our Vulkan driver). The copy is
  now waited for, by the driver's present thread. `winprobe <driver> 5 remake` crashed in 3 of 3 runs before, in none of 3 now; vkQuake
  at 3840x2160 is no slower (69 fps before, 74 now).
- **The Vulkan driver loads in every program again.** The one in 0.5.10 and 0.5.11 lacked the symbols of a library, libelf, that the build
  had wrongly found on the build machine. Khronos's loader does not mind, but a program that opens the driver itself and asks for all of
  its symbols (`RTLD_NOW`, as our own probes do) was refused. The build now checks that the driver loads.
- **Multisampled drawing no longer stops the card in the middle of a frame.** The resolve of a multisampled target ran apart from the draws,
  the CPU waiting for the card before and after it, and an app's finished frame was copied to the Mac's memory each time. It now runs behind
  the draws, in order. vkQuake with 4x antialiasing went from 115 to 125 fps, and 18 GB of copies in five seconds are gone.
  `RDNA4_RINGRESOLVE=0`: as before. `test/resolve-order-probe.m`: 0 of 192 cases wrong.
- **Many large buffer copies in a row no longer mix up.** More than 1024 copies of 256 KiB and up given to the card before it had done the
  first could run with each other's sizes. `test/fill-copy-probe.m`: 3600 of 6000 copies in one command buffer wrong before (from 64 KiB on), 0 now.
- **Apps' private textures with mip levels are in the card's memory.** Only those that shaders write, arrays, 3D and BC ones were; the
  others, a game's ordinary textures, were read over PCIe. Making the mip levels of a 2048x2048 one is 15 times faster.
- **Indirect command buffers** (#154, by @shaderforge): draws and dispatches encoded by the CPU, with the range read from a buffer the card
  may write (by a shader: above).
- **3D textures with mip levels** (#155, by @shaderforge), planes of a 3D texture as render targets, and BC textures viewed as RG32Uint or
  RGBA16Uint, a texel a block.
- **Occlusion queries count** (#156, by @shaderforge): visibility results are the samples the draws passed. They always said "visible" before.
- **Occlusion queries without the CPU** (#176, by @shaderforge): the card adds up a pass's visibility results itself, and counting draws overlap
  like others. RX 9070 XT, 200 small counted draws: 895 to 345 us a command buffer. `RDNA4_CARDCOUNTS=0`: the CPU, as before.
  `test/visibility-sum-probe.m`: 0 of 33 cases wrong.
- **Higher shader limits** (#177, by @shaderforge): 31 vertex attributes (16 before), 32 values between the stages (16) and 128 textures in a kernel
  (16). `test/stage-limits-probe.m`: 0 of 51 cases wrong, 45 before.
- **Multisampled 2D arrays** (#178, by @shaderforge), colour, depth and stencil, with layered passes that resolve every layer. Multisampled textures
  take less memory, and a view of a narrow one-byte multisampled texture is drawn at the right pitch. `test/msaa-array-probe.m`: 0 of 659
  cases wrong, 516 before.
- **Kernels with a function that calls itself once more, and with tables of constants inside a function** (#179, by @shaderforge): PyTorch's
  `bessel_j1` and `bessel_y1` were refused, and such tables filled every thread's scratch memory. `test/slow-inline-probe.m`: 0 of 30
  cases wrong, 7 before.
- **Large buffers have their copy on the card too** (#186, by @shaderforge): Shared buffers over 256 MiB that kernels read again and again, such as a
  language model's output matrix, went over PCIe each time. RX 9070 XT: a read of 320 MiB 10.1 to 0.74 ms; Qwen3-8B (4 bit) in MLX 58 to 83
  tokens a second, as its author measured. Making such a buffer takes up to 70 ms longer.
- **Dynamic libraries** (#181, by @shaderforge) for kernels: made from source or loaded, written to files, preloaded, and together with visible
  function tables. Data that is no metallib gives an error, not a library that has every function. `test/capabilities-libraries-probe.m`:
  0 of 40 cases wrong, 23 before.
- **Fragment functions that write several colour targets but not the first** (#182, by @shaderforge), as MoltenVK's `vkCmdClearAttachments` and
  Apple's OpenGL clears do; their draws were left out. `test/fragment-outputs-probe.m`: 0 of 89 cases wrong, 24 before.
- **Alpha to one, and alpha to coverage with several targets or none** (#183, by @shaderforge). A draw whose pipeline, target and depth buffer do
  not agree on the sample count gives an error; it could write past the depth buffer's end. `test/msaa-alpha-probe.m`: 0 of 37 cases wrong.
- **Read-write textures of tier 2** (#184, by @shaderforge), a command buffer's `kernelStartTime` and `kernelEndTime`, and nil from a heap that has
  no room for an acceleration structure. `test/api-gaps-probe.m`: 0 of 86 cases wrong, 10 before.
- **Indirect commands that a shader encoded are gone once the CPU resets them** (#185, by @shaderforge); they ran again.
  `test/icb-cpu-reset-probe.m`: 0 of 16 cases wrong, 6 before.
- **Raster order groups** (#157, by @shaderforge) for buffers and textures: overlapping fragments take turns. Writes to memory by a fragment
  shader are no longer made twice along the edge between two triangles.
- **Depth and stencil textures are copied, with every level and slice** (#159, by @shaderforge), between textures and to and from buffers;
  only whole depth images without stencil were. Shaders sample a depth texture's mip levels, a stencil can be viewed and read, and
  Depth24Unorm_Stencil8 is kept as Depth32Float_Stencil8. Not done: copies of multisampled depth.
- **Mesh draws no longer make the CPU wait for the card.** With an object shader, or a grid read from a buffer, the driver waited at each draw to
  read how many mesh threadgroups there were; the card counts them itself now. RX 9070 XT, small draws back to back: 16 objects of four
  meshes 36 to 22 us a draw, 1024 objects 90 to 47, 16384 objects 650 to 370, a grid from a buffer 320 to 200. An indirect grid of more
  than 16384 objects, and an object that asks for more than its pipeline has, still fail the command buffer. `test/mesh-shader-probe.m`: 0 of
  34 cases wrong; `t` measures.
- **Draws behind compute work cost the CPU less.** A draw after a dispatch was a submission to the card of its own, 5 us; it now goes in the
  same one. `RDNA4_DRAWBEHIND=0` in a program's environment: as before.
- **Mesh and object shaders** (#161, by @shaderforge), as compute kernels and an ordinary draw. Indirect command buffers take mesh
  draws too, encoded by the CPU or by a shader; mesh functions may give viewport indices, primitive ids and clip distances.
- **`[[primitive_id]]` and `[[barycentric_coord]]` in fragment functions.** A pipeline whose fragment function read its primitive's id or
  its barycentric coordinates was not made. In a tessellated draw the id is the patch's, as on Apple's GPUs.
  `test/primitive-id-probe.m`: 26 cases, the same on an M5.
- **More of what fragment functions take and give**: a stencil reference (`[[stencil]]`), `interpolant<T, P>`, the lane's index and its
  quad's, and `simd_is_helper_thread`. Pipelines with one of them were not made. `test/fragment-io-probe.m`: 18 cases, the same on an M5.
- **Kernel functions that were refused**: atomic store and compare-exchange on textures of every kind, `quad_shuffle_and_fill_up` and
  `_down`, `simd_active_threads_mask`, `quad_active_threads_mask`, and the arguments `dispatch_simdgroups_per_threadgroup` and
  `dispatch_quadgroups_per_threadgroup`.
- **`texture<ulong>`**: reads and writes gave the lower 32 bits only; now all 64, with `atomic_min` and `atomic_max`, which were refused.
  `fence()` of every texture (2D ones had it) and `get_width()` of a texture buffer, also past 16384 texels.
- **Quad functions in fragment functions** (`quad_sum`, `quad_shuffle`, ...) count the quad's helper lanes too, as on Apple's GPUs.
- **A shader that calls something the translator has no code for is refused.** One got through as a jump to address 0 and hung the graphics
  ring.
- **Vertex amplification**: one draw for up to eight views, ordinary and mesh draws, each view with a viewport and a layer of its own. The
  driver said it had none, ignored what an app asked for anyway and refused such mesh pipelines. A fragment function may read its layer and
  viewport too; its pipeline drew nothing before. The vertex work is done once a view. `test/amplification-probe.m`: 0 wrong, 52 of
  149 before.
- **Ray tracing beyond the nearest triangle.** `intersection_query` works, with every question it answers, and so do bounding boxes,
  primitive data, and the settings that were ignored without a word: cull modes, winding, opacity, geometry kinds, an instance's options and
  user ID. Structures take vertices in half, normalized and two-part formats, transforms and indirect instance descriptors, can be copied and
  compacted, and live on heaps. No motion or curves yet. `test/ray-query-probe.mm` compares 4096 rays a case
  with every primitive tested on the CPU: 0 of 229 cases wrong on an RX 9070 XT.
  Rays with NaN, infinity, no direction or no length meet nothing, a ray does not meet a triangle at its very start or end, and very small
  triangles are met, all as on Apple's GPUs (`test/ray-edges-probe.m`, 0 of 92 cases wrong). A query stepped before its first `reset` hung
  the compute queue, and a compacted structure had no room for a refit.
  Shaders can also ask an instance structure for its count and its instances' structures, use null structures, and read a query's settings
  back (`test/ray-structures-probe.m`, 0 of 69 cases wrong); such shaders were refused.
- **Ray tracing is 1.7 to 3 times as fast.** Rays are tested against boxes by the card's ray accelerators, eight boxes at a time, and no longer
  by the shader one by one. `test/ray-bench.m` on an RX 9070 XT, 131072 triangles, million rays a second: camera rays 3800 -> 6900 and random
  ones 830 -> 2200 on a hilly surface, 550 -> 1020 and 184 -> 550 in a cloud. The triangle test, and so every hit, is the same as before.
- **Rays find their instances by a tree.** They went through all of an instance structure's instances in turn. 2000 instances of a mesh, camera and
  random rays: 52 -> 1130 and 41 -> 720 million a second with an intersector, 29 -> 1690 and 26 -> 870 with a query; 10 instances about twice
  as fast. Structures are also built on several processor cores: 131072 triangles in 23 to 27 ms, 69 to 80 before.
- **Intersection function tables, and function pointers in draws.** A ray's hits on boxes and on triangles that are not opaque are up to the
  functions a table has for them, with payloads, buffers and visible function tables of their own; from kernels, vertex and fragment
  functions, and with the tables in argument buffers. Visible function tables work in vertex and fragment functions too. The driver now says
  that draws can trace rays and call through pointers, and no longer throws when asked about placement sparse textures.
  `test/intersection-function-probe.mm`: 0 of 49 cases wrong on an RX 9070 XT.
- **The depth bounds test** (`setDepthTestMinBound:maxBound:`), with and without a depth test beside it: `test/depth-bounds-probe.m`, 0 of 84
  cases wrong on an RX 9070 XT. A render pipeline takes binary functions later (`newRenderPipelineStateWithAdditionalBinaryFunctions:`).
- **GPU timestamps** (#160, by @shaderforge): counter sample buffers with the timestamp set, and `sampleTimestamps:gpuTimestamp:`.
- **`all` and `any` of three-part vectors in kernels** (#158, by @shaderforge); a kernel with one was refused.
- **Draws read what the shaders of earlier draws wrote** (#167, by @shaderforge). A buffer written by a fragment function and read by a draw
  behind a barrier or in the next pass had its old values. `test/fragment-write-probe.m`: 22 of 40 cases wrong before, 0 now.
- **Vertex functions that only write buffers** (#164, by @shaderforge): pipelines with rasterization off or no fragment function, and passes
  without attachments. A vertex function that takes a writable buffer but only reads it no longer costs its draws their overlap: 2000 of
  them on an RX 9070 XT take 1.5 ms instead of 6.5.
- **Fences and parallel render encoders** (#165, by @shaderforge). A pass that waits for a fence waits for all work before it.
- **Function pointers in compute kernels** (#163, by @shaderforge): visible function tables and function handles.
- **Programmable sample positions** (#168, by @shaderforge), for 2, 4 and 8 samples, on the card's 1/16 pixel grid. In passes without
  attachments too.
- **Automatic heaps hold their textures** (#173, by @shaderforge), so memory made aliasable is used again. They had memory of their own.
- **The reflection of render pipelines is Metal's own** (#166, by @shaderforge), with struct types and argument buffers, and residency sets
  keep what is in them for as long as the card may use it.
- **Indirect dispatches no longer wait for the CPU** (#171, by @shaderforge). The card reads the counts itself, where work before may still
  write them: 64 such dispatches in a row on an RX 9070 XT take 0.40 ms instead of 1.25. `RDNA4_CARDARGS=0`: as before.
- **Remainders of `bfloat` and `half` values are right** (#169, by @shaderforge), and `tanpi`, `nextafter`, `rotate`, `mul24`, the packing
  functions and others work. MLX and PyTorch use them; 57 of PyTorch's 63 `igamma` and `poisson` kernels translate now, which never ended before.
- **Kernels write array and 3D textures with `ushort` coordinates** (#170, by @shaderforge), and negative `short` values keep their sign.
- **Four wrong values in draws** (#172, by @shaderforge): `[[position]].w` is 1 / w, `[[position]].z` is right without a depth texture, instance
  step rates above 1 count from the base instance, and a pass's end timestamp is taken after its draws.
- **Mipmaps are made on the card for every format, as Apple's drivers make them.** Only the formats of four bytes a pixel were, and those
  as if each held four 8-bit channels. Now each level is a linear sample of the one before: sRGB colours average in linear light, textures
  of odd sizes no longer drop their last row and column, and arrays and cubes have their levels made on the card too. 2048x2048 on an
  RX 9070 XT: 0.06 ms for RGBA8, RG11B10Float, RGB10A2 and RG16Float (0.9 without the
  change to private textures above). 3D textures' levels are still the CPU's. `test/generate-mipmaps-probe.m` gives 0 of 95 cases wrong.
- **The first draw after a pause is no longer lost.** After two seconds without graphics work the card's graphics part powers down, and what
  was drawn first when it came back never appeared: a window update left out, a frame without its first object. The first write of the
  viewport registers after a power-up has no effect; the driver now makes one itself each time. `test/wake-draw-probe.m` lost its first draw in
  about half its rounds on an RX 9070 XT (WindowServer's was lost in the others), and now in none of 16.
- **Shadow maps kept in depth arrays and cubes.** Shaders could not use a `depth2d_array` or `depthcube_array` at all, a `depthcube`
  lookup always answered "lit", and a pass drawn into all layers at once put them all into the first one's depth. Every slice now has a
  depth and stencil buffer of its own, one after another in memory, and shaders read, sample, compare and gather any of them.
  Flat depth textures gained `gather` and `gather_compare`. On an
  RX 9070 XT `test/depth-array-probe.m` gives 0 of 466 answers wrong.
- **Every texture call of the Metal shading language is translated.** Of 432 forms (`sample`, `gather`, `read`, `write`, atomics and queries on
  each kind of texture and texel) 262 were refused, so a shader with one of them did not load: everything on `texture1d`, integer textures
  other than `texture2d`, reading and writing cubes, gradients on anything but a float `texture2d`, run-time offsets, minimum LODs, the LOD
  queries, writes to a mip level, and atomics on arrays and 3D textures. `test/texture-calls-probe.m` checks the answers: 0 of 241 cases
  wrong on an RX 9070 XT.
- **The login screen comes up to 11 seconds sooner (#137, reported by @LuisFellp).** Two waits at boot are gone. The driver asked the
  card's power controller to keep the graphics block on before that controller had its firmware, and waited 6 s for answers that
  could not come. It also slept 5 s before starting the card, which was meant for a desktop that did not need the driver yet;
  WindowServer waits for it now. It starts as soon as NVRAM can be read, after 5 s at the latest.
  On an RX 9070 XT the card was ready 20.8 s after boot, 30.5 s before; restarts only, not a cold start.
- **A texture let go of right after a blit no longer hangs the card.** Mip levels made on the card, and rows copied from a buffer into
  a texture in the Mac's memory, were recorded by address only: when the app freed the texture (or the buffer) before they ran, the
  card read memory that was gone and never came back. One Mixxx launch hung so. Both are now kept until the work is done. Found by
  @jclsn (#45); the gap is in releases since 0.5.6 too. `test/blit-lifetime-probe.m` checks it: on an RX 9070 XT 0 of 4 were gone, 3 before.
- **Blending into one- and two-channel, 10-bit and 16-bit textures clamps colours as Metal asks.** The card's blend clamp was left off
  for R8, RG8, RGB10A2, BGR10A2 and RGBA16 unorm targets, so a shader's colour above 1 was blended unclamped. @seabasslegend's
  RX 9070 XT blends them right with this.
- **Blending into R8 and RG8 textures no longer goes wrong in every odd column (#136, found by @seabasslegend).** The card blends these
  formats right only when the shader hands it 16-bit colours; the driver handed it 32-bit ones, and each odd column got its neighbour's
  blue and alpha. Shaders now give 16-bit colours to every target that takes them. It may be behind the stripes in GarageBand and Disk
  Utility. `test/blend-formats-probe.m` checks 16 formats: 0 of 80 cases wrong on an RX 9070 XT, 18 before.
- **Blending is about twice as fast.** The same change: blended full-screen quads into RGBA8, BGRA8, RGB10A2, RG11B10 and RGBA16Float
  targets fill 98 Gpixel/s on an RX 9070 XT, 51 before. Opaque ones are as fast as they were.
- **A fix for H.264 video that starts black or flashes in some apps (Discord, #133).** The VideoToolbox decoder looked for a picture's slice
  sizes where Apple's library mostly, but not always, puts them, and read every picture from the start of the bitstream buffer, also
  one that lay further on. A decoder hit by the first lost its first picture and then every eighth. Both are now read from where the
  library says. A picture that still cannot be decoded repeats the one before it, and the log says which check failed. Read from
  Apple's code. On an RX 9070 XT ten clips decode bit for bit as in software, also two at a time, and the reporter's video plays from its
  first second; the fault itself never showed on that card. Reported by @LuisFellp.
- **Block-compressed textures stay compressed, in the card's memory (#135).** BC1 to BC5 and BC7 textures were decoded on the CPU and
  kept as RGBA8 in the Mac's memory, 4 to 8 times their size. A Unity 6 game (Banquet for Fools) ran into the 6 GiB one app may use
  there and never finished loading. The card now samples the blocks itself, uploads copy them as they are, and `getBytes` and blits to
  buffers give them back. Signed BC4 and BC5 and BC6H work too, as do arrays, cubes and 3D textures of BC, and
  `supportsBCTextureCompression` answers YES. `test/bc-texture-probe.mm` checks every format against a decoder: 527 of 527
  on an RX 9070 XT and on an Apple GPU. The game itself was not run. Reported and traced by @LuisFellp.
- **More of Metal's integer functions, and coherent memory (#140, by @shaderforge).** Kernels with `addsat`, `subsat`, `hadd`, `rhadd`,
  `madhi` or `madsat`, bit fields of any integer width, or `coherent(device)` buffers and textures were refused; MoltenVK makes such
  kernels. `test/int-ops-probe.m` checks them against exact arithmetic: 0 of 148 wrong on an RX 9070 XT, 128 before.
- **MoltenVK 1.4 no longer crashes when it makes a device (#141, by @shaderforge).** It reads the error of calls that worked, and the driver
  left there what had been in memory; it is now nil, as Apple's drivers leave it. The driver's part is checked on an RX 9070 XT, MoltenVK
  1.4 itself was run by the reporter.
- **Metal buffers up to 4 GiB, also over an app's own memory (#143, by @shaderforge).** 256 MiB was the most for an app's own memory, less
  than llama.cpp needs for one tensor of some models: it had no buffer then, and the card hung. `test/large-buffer-probe.m` checks 27 cases.
  On an RX 9070 XT all are right but one that is the test's own preparation, which fails without the change too.
- **More of Metal's shader functions (#144, by @shaderforge).** The rest of the quad-group functions, sums and the like over vectors,
  `atomic_compare_exchange`, and the smaller or larger of an `atomic<float>`. Atomics on textures added 0 instead of the value; they add it now.
  `test/simd-ops-probe.m`: 306 of 306 kernels right on an RX 9070 XT.
- **About 30 W less while the displays sleep, with a fast mode set.** A display above 600 MHz of pixel clock (4K at 120 or 144 Hz), or
  one whose mode has a short vertical blank (1080p at 144 Hz), holds the memory clock at its top level, as a change under its picture
  would show. It went on holding it asleep. The clock is let go once the picture is off, and held again before it comes back. On an RX
  9070 XT with a 4K 144 Hz and a 1080p 144 Hz display: 15 to 17 W asleep, 46 before; 17 times to sleep and back without an underflow.
- **A broken video no longer ends hardware video until the next restart.** One job the video engine could not finish kept every program's
  decoding and encoding waiting for good. After ten seconds without progress the driver now restarts the engine, as Linux does, drops the
  job with its program, and lets the others' work go on. On an RX 9070 XT, `test/vcn-hang-probe.c` stopping the engine under three 4K
  videos (H.264, VP9, AV1) in three programs: 24 of 24 played on without a wrong picture, after a pause of ten seconds.
- **Six programs can use Vulkan or hardware video at once, three before.** With three playing videos the fourth got neither.
- **Metal's raster state takes effect (#150, by @shaderforge).** Face culling, wireframe, depth bias and depth clamping were ignored for
  Metal apps, `[[point_size]]` drew one pixel, and of several viewports only the first was used. Samplers now take border colours and
  LOD clamps, and render targets may be 8-, 16- and 32-bit integer, 16-bit unorm and alpha-only formats. Four probes: 0 of 123 cases wrong on
  an RX 9070 XT. A draw takes about 0.03 us more of the CPU's time.
- **A fixed refresh rate stays fixed after a restart (#52, reported by @rndllb).** On an HDR display macOS came back with Variable. It
  saves the mode but restores the first that looks like it, and the driver lists a variable copy of the top rate ahead of the fixed one. The
  driver now keeps in NVRAM which of the two was picked last, and lists that one first. Checked with a restart after each choice, at 5120x2880
  144 Hz with HDR on.
- **Clip distances cut.** What a Metal vertex shader's `[[clip_distance]]` puts on the far side of a plane was drawn all the same (reflections
  in water, cross-sections). `test/clip-distance-probe.m`: 0 of 36 cases wrong on an RX 9070 XT, 16 before.
- **Draws whose shaders keep a local array in memory are drawn (#149, by @shaderforge).** They were left out without a word. In apps
  whose sandbox lets them start no translator (web pages in Safari and Chrome) too.
- **Kernels with local arrays of different sizes can run at the same time (#152, by @shaderforge).** One could write over the other's.
- **Binary archives (#147, by @shaderforge).** An app can save its translated shaders to a file and load them again; saving one ended the
  app before.
- **Argument encoders and compute reflection (#148, by @shaderforge).** `newArgumentEncoderWithBufferIndex:` and the encoders of nested
  argument buffers work, and a compute pipeline's reflection lists its bindings.
- **Placement heaps (#153, by @shaderforge).** Apps can place buffers at offsets of a heap (textures: above).
- **Extended-range and packed 4:2:2 textures (#151, by @shaderforge).** `BGR10_XR`, `BGRA10_XR` and their sRGB forms, `yuvs` and `2vuy`. The
  extended-range ones are converted on the CPU when an app uploads or reads them.
- **Several videos in one app decode at the same time (#145, by @shaderforge).** They took turns before. Four 4K videos together on an
  RX 9070 XT: VP9 331 frames a second, 221 before; AV1 240, 183 before; every picture the same. One H.264 clip gained nothing there; the
  author measured 351 against 236 with others.
- **llama.cpp's matrix multiplies with quantised models use the card's matrix units (#146, by @shaderforge).** The author measured 762
  tokens a second reading a prompt with Qwen3-8B Q4_K_M, 176 before. Here the results of such kernels were checked on an RX 9070 XT, all
  exact; llama.cpp itself was not run.
- **Looking up an OpenCL program's memory for reuse is much cheaper (#138, by @shaderforge):** 1.4 us instead of 305 us a call with 1 GiB in
  use. `test/opencl-host-memory-probe.c`, a real OpenCL program: a copy to the card, a kernel and a copy back take 0.61 to 0.65 ms with the
  program's memory inside a mapping of 1 GiB, 1.03 to 1.11 before, and the memory's changes are seen (0 wrong).
- **OpenCL programs no longer run out of the card's addresses and hang it.** In a program without Objective-C's autorelease pool, as a C
  program is, every buffer the driver looked into stayed for good. After 16 GiB of them, 7 seconds of the test above, the next could
  not be mapped, and a kernel given such a buffer wrote over the program's own code on the card: the display stood still until a restart.
  Buffers go when the program releases them now, and one that cannot be mapped fails its command buffer with an error.
- **Many small compute jobs in a row run about a quarter faster.** Two costs of every dispatch are gone. Its arguments were read from the
  Mac's memory, a trip over PCIe before its first wave could start; the card's command processor now puts them into the card's memory
  while the dispatch before is still running (`RDNA4_ARGSONCARD=0` for the old way). And every wave of every kernel began with about 150
  instructions that undo a rearrangement only grids of more than 65535 groups in Y or Z need; the others now jump over them. 100 copies
  of 4 MiB one after the other: 3200 GB/s on an RX 9070 XT, 2500 before. `test/huge-grid-probe.m` checks grids on both sides of the limit.
  The first compute job after a pause also switches the card to its compute power profile at once, not up to 100 ms later: jobs of a few
  milliseconds were over before the clock had risen (2250 GB/s in the same test).
- **Events in the middle of a command buffer are kept to.** A command buffer that hands a value to the CPU (or another queue) and waits for
  the answer before going on, as MLX's do, had all its waits put before its work and all its signals after it: each side waited for
  the other for a second, and the card then went on with what the CPU had not written yet. The work before such a wait now runs, its
  signals are given, and only then is it waited for. An app's wait gives up after 60 seconds instead of one. `test/event-split-probe.m`
  checks it: 0 of 50 rounds wrong on an RX 9070 XT, 50 before. With it all 72 of `test/mlx-ops.cpp`'s operations are right.
- **An app with very many compute pipelines no longer fails when the card's room for code is used up.** The kext called that out of memory
  instead of out of room, and the driver, which unloads its oldest pipelines for the second, gave up. Read from the code, not seen in
  an app.
- **MLX's 32-bit matrix multiplies run up to 2.8 times faster, its 16-bit ones up to 1.6 times.** A kernel of our own now takes the 32-bit ones
  as well (`src/gpubundle/mlx/gemmlib.c`): the first matrix in scalar registers, the second shared once a group, no shuffle for every four
  multiply-adds. Both kernels now start the groups that share a part of the larger matrix together, and the ones with work on every part of the card.
  RX 9070 XT, TFLOP/s before and after, plain and transposed: float32 1024^3 7-8 -> 9, 2048^3 13-18 -> 22-25, 4096^3 11-15 -> 21-25, a
  512-token batch through a layer of 14336 9 -> 25; float16 4096^3 62-70 -> 76-98. All of `test/mlx-ops.cpp`'s 72 operations are right,
  `test/gemmlib-probe.c`: 0 of 640 products wrong, `test/mlx-chain.cpp` (each product's input just written by the kernel before): 0 of 32.
- **What MLX computes on the card stays on the card.** Its buffers are Shared ones, so every result between two operations went to the
  computer's memory and back. A large Shared buffer without hazard tracking now stays in the card's memory until the app asks for its
  contents or its GPU address, which MLX does only when the CPU needs them. RX 9070 XT, ms before and after (Apple M5): 16M random numbers
  24.6 -> 0.45 (5.9), sorting 16M floats 118 -> 9.1 (38), 4096 FFTs of 1024 3.5 -> 0.16 (1.1), softmax 1.9 -> 0.26 (1.2), a + b 2.3 -> 0.38
  (1.7), 3x3 convolutions 5.1 -> 1.8 (6.9), 32 quantized layers on 512 tokens 11 -> 5.8 (198). Results that the CPU reads one and all, with
  no buffer reused, are copied first: 64 MB 32 -> 46 ms, 4 MB 2.1 -> 2.6, 256 KB 0.15 -> 0.38; with reuse the times are as before. Needs a
  resizable BAR that covers the card's memory; at most 4 GB at once. `RDNA4_UNSEEN=0` turns it off. `test/unseen-buffers-probe.m`: 0 of 114 cases wrong.
- **MLX reads a prompt with a quantized model four times faster.** Products with weights of 4 or 8 bits, which such models are made of, ran on
  plain multiply-adds; they now use the card's matrix units (`src/gpubundle/mlx/gemmlib.c`). RX 9070 XT, 32 layers of 4096x4096 in 4 bits on
  512 tokens: 47 -> 11 ms (Apple M5: 198), on 32 tokens 4.9 -> 3.5; in 8 bits 47 -> 12 and 10 -> 4.1. One token at a time is as before (0.6).
  `test/mlx-quantized.cpp`: 0 of 132 cases wrong.
- **Kernels that say how large their groups get are compiled for that.** `max_total_threads_per_threadgroup` gives each thread of a small group
  up to twice the registers. MLX, which says it everywhere: 3x3 convolutions 19 -> 4.8 ms and 5x5 ones 52 -> 6.8 (M5: 6.9 and 18), attention of
  512 tokens over 2048 5.3 -> 2.5 (M5: 6.5).
- **MLX's half-precision matrix multiplies run up to five times faster on the card.** The translator recognises MLX's own kernels for
  float16 and bfloat16 by name and arguments and puts ours in their place (`src/gpubundle/mlx/gemmlib.c`): bigger blocks on the matrix
  units, half the barriers, and the next step fetched while this one is multiplied. A 4096^3 product takes 1.05 ms on an RX 9070 XT,
  130 TFLOP/s, with all of it in the card's memory. Every layout and odd size is checked exactly (`test/gemmlib-probe.c`, 200 products;
  MLX's own, 96 of 96). `RDNA4_AIR2AMDGPU_GEMMLIB=0` (with `RDNA4_SHADER_CACHE=0`) turns it off.
- **Compute kernels that ran out of registers get twice as many.** Every kernel was compiled for groups of up to 1024 threads, which leaves
  a thread 96 registers, and one that needed more kept the rest in memory. Such a kernel is now compiled for groups of up to 512, and
  once more, when it is first dispatched so, for larger ones (`test/large-groups-probe.m`). MLX's 32-bit products of two plain matrices
  were up to four times slower than those with a transposed one, and are now as fast: 3.6 -> 6.6 TFLOP/s at 1024, 4.5 -> 13 at 2048 and
  5.7 -> 15 at 4096 on an RX 9070 XT (`test/mlx-matmul.cpp`).
- **Many more of MLX's kernels run.** Random numbers, products, quantized models' small and matrix-unit kernels, Winograd convolutions,
  scans and scatters were refused by the translator, which stopped the program. It now takes constant tables of any size, products and 8 and
  16-bit reductions over a SIMD group, quad-group functions, filled and rotated shuffles, matrix loads and stores, and float atomics. All
  18075 kernels of MLX's library translate, but for those that need constants the app gives. (`test/simd-ops-probe.m`, `test/mlx-ops.cpp`)
- **Shared buffers that kernels read again and again are kept on the card.** Memory that the CPU and the card share is read over PCIe,
  which held MLX to a fraction of the card's speed. The driver now copies such an input into VRAM once and lets the kernels read the
  copy until something writes the buffer: the CPU, a system call or the card, each noticed, the CPU's use by the kext
  (`kRDNA4MethodHostTouched`). `RDNA4_CARDCOPY=0` turns it off. MLX on an RX 9070 XT, TFLOP/s before and after: float32 2048^3 8.1 -> 14.9,
  4096^3 8.0 -> 14.3; float16 2048^3 9.2 -> 35, 4096^3 15.5 -> 66.
- **Mipmaps work everywhere.** The driver described a texture to the card with its first level only. A distant surface was sampled from
  the full-size level and shimmered, `read` of a smaller level gave zeros, and a kernel's or a texture array's `sample` at a level gave
  level 0; only a draw's `sample` of a plain 2D texture at a level it named was right. Levels are now laid out as the card's own mip
  chain and all of them described at once. `test/mip-level-probe.m` reads every texel of every level: 3570 of 5080 checks failed
  before on an RX 9070 XT, none now. On a scaled 5120x2880 desktop at 144 Hz vkQuake goes from 85 to 92 fps and vkQuake2 from 198 to 207.
- **Anisotropic filtering and a sampler's LOD limits.** `maxAnisotropy`, `lodMinClamp` and `lodMaxClamp` were ignored; they now reach the
  card, also from samplers written in the shader.
- **HDR no longer slows games to a quarter.** With HDR on, WindowServer draws each frame into an 8-byte-a-pixel surface first, which
  the driver kept in the Mac's memory and waited for after every command buffer. It is in the card's memory now. MetalQuake at 4K60
  with HDR on goes from about 75 to 112 frames a second; with HDR off it makes about 290, as drawing the desktop in HDR costs more.
- **Any monitor's refresh rates on the DisplayPort boot display, not only those in a list (#107, #127, #132, #142).** Switching to a fast
  mode needs values that Linux's display code works out for each timing. The driver carried them for the timings of monitors people had
  reported and refused every other one: the display stayed at 60 Hz. It now works them out itself, up to 3840x2160 and a pixel clock of
  1080 MHz (the link and the display clock still set the limit). `tools/gen/pipegen/checkrule.py` runs Linux's code beside it: the same
  in all 440,000 values of 20,000 random timings. On an RX 9070 XT three timings that neither the table nor the monitor has (2560x1440
  at 90 and 132 Hz, 3840x2160 at 50) switch and hold with a second display lit, the last two also under a memory benchmark: no underflow.
- **100 to 180 Hz for an AOC Q24G4 at 2560x1440 (#142).** Request timings for the monitor's six modes above 60 Hz in the boot display's
  table; 0.5.10 refused them all. Made from the EDID in the report. Host-tested only.
- **100 and 120 Hz for an LG UltraGear+ at 3440x1440 (#132).** Request timings for its two fast DisplayPort modes in the boot
  display's table; 0.5.10 refused both. The reporter ran 120 Hz with the same timings on a build of their own. Host-tested only.
- **Metal kernels that reread large Shared buffers run about ten times faster.** Shared memory is the Mac's, so a kernel that goes
  over its inputs many times waited on PCIe for each pass. The driver now times such a kernel once as it is and once with its
  read-only inputs copied into VRAM right before it, and keeps the faster way for that kernel (at least 4 MiB of inputs and 16K
  threads; not in WindowServer). The 2048^3 tiled GEMM from Shared buffers: f32 0.5 -> 4.5 TFLOP/s, f16 2.4 -> 4.5.
  MLX's matrix multiply gains the same way: 4096^3 float32 0.6 -> 8.3 TFLOP/s and float16 13.4, 2048^3 float32 1.2 -> 7.9.
  The 4096x4096 multiplies that used to hang the card did not in 114 runs.
  `RDNA4_REREAD=0` turns it off.
- **Faster matrix multiply in Metal kernels.** The translator turns a kernel's reads of values that a row of 16 threads shared
  through threadgroup memory into lane reads folded into the multiply-add, in waves of 64, when one thread wrote each value and
  a barrier sits between. The LLVM the translator is built with gets a small patch for the folding
  (`src/gpubundle/helpers/air2amdgpu/llvm-dpp-combine.patch`). A 16x16-tiled 2048^3 GEMM on the RX 9070 XT, Private buffers: f32 4.2 -> 6.8
  TFLOP/s, f16 4.6 -> 6.8 (7.6 for the first second, while the card boosts). `RDNA4_AIR2AMDGPU_ROWSHARE=0` turns it off (with
  `RDNA4_SHADER_CACHE=0`, as the shader cache does not see translator switches).
- **Half-precision matrix multiplies on the card's matrix units.** Metal's `simdgroup_matrix` multiplies, as MLX's GEMM kernels write
  them, now run as V_WMMA (16x16x16) when A and B are half or bfloat; float inputs stay in shuffles, which the units do not take.
  MLX on the RX 9070 XT: 3072^3 float16 10.9 -> 21 TFLOP/s and bfloat16 11 -> 22, 4000^3 12 -> 19.5 for both, 4096^3 13.5 -> 15
  (memory-bound at that stride). `RDNA4_AIR2AMDGPU_WMMA=0` (with `RDNA4_SHADER_CACHE=0`) turns it off.
- **Cheaper draws.** The driver keeps the memory of recorded draws for the next ones instead of giving it back to the system each time,
  calls its own accessors directly instead of through Objective-C's dispatch, fetches the next draw's memory ahead, and releases
  finished draws after the command buffer has completed, not before. On a scaled 5120x2880 desktop vkQuake2's demo went from 155 to
  206 fps, 10,000 draws in a pass from 1.57 to 0.87 µs each, and 1000 from 1.03 to 0.87.
- **Plain float16 matrix kernels run 45 % faster.** A kernel that tiles two half matrices through threadgroup memory and multiplies them
  element by element now keeps two rows of the second one side by side, reads both with one load and adds both products with one
  instruction. A 2048x2048 product went from 6.8 to 9.8 TFLOP/s, with the same results bit for bit. Float32 stays at 6.8 to 7.1, where
  the card is at its power limit.
- **Small compute jobs finish sooner.** The kext looks for a finished job every microsecond for the first 20, instead of every 10, and
  a command buffer of many small dispatches gives an idle card its first 16 while the rest are still being built. One 4 MiB copy in a
  kernel takes 19 µs instead of 28, a hundred of them run at 2480 GB/s instead of 2390.
- **A kernel no longer reads old data after a fill.** `fillBuffer` on a Private buffer that a kernel had just read left the old bytes in
  the GPU's L2 cache, and the next kernel read those: all of them up to 1 MiB, most at 4 MiB. The card's copy engine writes past that
  cache on RDNA4, and the driver assumed it did not. Found and measured by @LuisFellp (#114). `mtlprobe stalel2` checks fills,
  uploads, copies and Managed buffers.
- **HDCP encrypts the DisplayPort link (opt-in test, `rdna4-hdcp=1`).** HDCP 1.4 failed and HDCP 2.2 authenticated without
  encrypting while another display was lit, because the PSP's topology application was told only about the display being
  authenticated; it is now told about every lit one. On the rig's two DisplayPort monitors: 1.4 on each alone, 2.2 on the one
  that has it, both at once, and again after a display sleep. Not run: HDMI, system sleep, a mode switch. Protected video
  still does not play: FairPlay stops before the link matters.
- **A DisplayPort boot display that loses its power comes back by itself.** The firmware's own link training left it with one
  slow lane, too little for any 4K mode, and the screen stayed black until the mode was changed. The kext now looks at the
  link when the monitor returns; if it does not fit the picture being sent, it trains the link and sets the mode, refresh
  rate, HDR and sound again. On the rig's Samsung: 3840x2160 at 60 Hz back in under 4 seconds, 144 Hz (DSC) in about 4.
  Pulling only the cable was fine already. With HDR on in a DSC mode, the monitor's input also goes off for half a second about
  6 seconds after it is back: just powered up, that Samsung showed HDR washed out until then.
- **RDNA4 Gadget in 18 languages.** The app follows the macOS language: English, French, Spanish, Portuguese (Brazil), German,
  Danish, Swedish, Icelandic, Russian, Chinese (Simplified), Japanese, Korean, Korean (DPRK), Polish, Turkish, Arabic,
  Persian and Hindi (Arabic and Persian right to left), from a string catalog (`src/gadget/Localizable.xcstrings`) that
  `make gadget` compiles. The translations are machine-made and not yet read by native speakers; corrections are welcome.
- **Draws into several colour attachments are up to fifteen times faster** (#187, by @shaderforge). A Metal draw into n attachments ran n
  times with a wait between; it now writes all of them at once, as OpenGL's did. RX 9070 XT, 1000 small draws: into two 11.5 to 0.97 ms,
  four 21.9 to 1.5, eight 43.7 to 2.8. A fragment at exactly the depth already there no longer gets into the second attachment and up,
  what the shader writes to memory is written once, and attachments 4 to 7 of more than 32 bits a pixel are cleared. Still one at a time:
  attachments of different sizes, a draw that samples one of its attachments, dual-source blending, and programs whose shaders are
  translated through the kext. `RDNA4_MRT=0`: as before. `test/multi-target-probe.m`: 0 of 78 cases wrong (14 before).
- **Cube maps and shadow cascades drawn in one pass are up to four times faster** (#192, by @shaderforge). A draw whose vertex function picks
  the layer or the viewport ran once for each; it is now one draw. RX 9070 XT: a cube map 0.90 to 0.23 ms, four shadow cascades 1.09 to
  0.41. Primitives in overlapping viewports blend in their order. Multisampled layers and fragment functions that read their target or
  write memory are still a draw a layer. `RDNA4_LAYERDRAWS=0`: as before. `test/layered-draw-probe.m`: 0 of 53
  cases wrong (2 before).
- **Layered passes with several colour attachments take one draw as well**: each of them now gets its slices, where such a draw still ran once a
  layer. RX 9070 XT, 20 draws of 21600 vertices to the six faces of a cube map into four attachments with depth: 1590 to 930 us on the card.
  `test/multi-target-probe.m` has nine more cases (layers of eight attachments that differ, a mip level, attachments missing, masked or of
  different sizes): 0 of 87 wrong. Mesh pipelines into several attachments are translated once instead of twice.
- **Kernels can take a `[[stage_in]]`** (#188, by @shaderforge), with `[[grid_size]]`, `[[grid_origin]]`, step functions, index buffers and
  strides, in indirect command buffers too; they got no pipeline. MoltenVK runs the vertex stage before tessellation this way.
  `test/compute-stage-in-probe.m`: 0 of 20 cases wrong.
- **A texture chosen for each pixel no longer loses pixels or hangs the card** (#189, by @shaderforge). A fragment function with such a sample
  between two uses of a condition from a constant buffer, and vertex outputs read after it, could run for no pixel. No app is known to
  show it. `test/waterfall-exec-probe.m`: 0 of 14 cases wrong; do not run it on an older version, where it can hang the card.
- **Barriers for textures inside a render pass work** (#190, by @shaderforge). A draw that read an attachment through an argument buffer, as
  MoltenVK's do, saw it without the draws before the barrier. `test/pass-barrier-probe.m`: 0 of 25 cases wrong (17 before).
- **A texture swizzle of four zeros reads as zeros** (#191, by @shaderforge), not as if there were none. `test/swizzle-probe.m`: 0 of 31 cases
  wrong (31 before).
- **The driver bundle builds without Xcode** (#175, by @eugenesflanagin-spec): with the Command Line Tools alone, the compiler macOS has for
  apps makes the bundle's Metal libraries (`tools/metal/metalc.m`), for the macOS they were made on and later ones. The menu bar app still
  needs Xcode: `make package GADGET=0` makes the installer without it. With Xcode the build is as it was. The shaders of `rdna4.metallib` and
  `fsr3.metallib` translate to the same machine code either way, and a bundle built without Xcode passed six Metal probes on the card.
- **The sources are laid out by what ships.** `src/kext/` is the kext, by subject (display, compute, graphics, video, ...), `src/gpubundle/`
  the driver bundle (Metal, Vulkan, video, the shader translator, the helpers) and `src/gadget/` the menu bar app; `userspace/`, `include/`,
  `tools/metal/native/` and `tools/metal/m3/` are gone, and test programs that lived there are in `test/`. `docs/index.md` says where
  everything is. Nothing in the code changed: every object of the kext is the same as before the move but for version strings, and so are
  the bundle's programs but for their build time. Branches from before it: git follows the renames in a rebase or a merge; a new file of the
  kext goes into its directory and into `src/kext/kext.mk`.
- **The installer does the EFI partition too, and comes on a disk image.** `AMDRadeonRDNA4-<version>.dmg` holds the package; it finds the
  EFI partition OpenCore started from (the one its NVRAM variable names, else the only one with an OpenCore `config.plist`), mounts it,
  puts the kext there after Lilu with its settings, and keeps the old `config.plist` and kext. It checks first, and where it cannot do
  that safely (no Lilu, a vault, OpenCore on two partitions, a full EFI) it says why and changes nothing. **Kernel extension** can be
  unticked under Customize. `efi.sh` finds the partition by itself now, has `find` and `off`, and removes only the boot-args 0.3
  needed; `uninstall.sh` turns the kext off; RDNA4Gadget's updates and removal use the same scripts. `test/test-efi.sh` runs it on FAT disk
  images. On the test system the check ran on the real EFI and the installation on a copy of it; Apple's Installer has not run the whole
  package there yet.

## 0.5.11 (2026-12-24)

**In short:** 0.5.10 with one fix. After a system sleep the desktop is back again.

- **The desktop is back after a system sleep; in 0.5.10 it was not.** Waking with 0.5.10, the desktop drew for a few seconds, then went
  blank or flashed until a restart, with the card at full speed. The kext numbers each app's work and began again at 1 at a wake. The Metal
  driver, kept across the sleep, went by the old, higher number: it took new work for finished and wrote over commands the card was still
  reading, which the chained draws new in 0.5.10 do not survive. The numbers go on now. On an RX 9070 XT, macOS Tahoe 26.6.2, 0.5.10 did
  not come back from any of 3 sleeps.

## 0.5.10 (2026-12-21)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, unless a line says otherwise). Dock icons no longer vanish while their menu
is open (#131). The full 16 GiB VRAM BAR works with `ResizeAppleGpuBars` at `-1`, and write-only upload buffers live in VRAM through
it. Draws cost much less on the CPU (1000 draws in a pass: 2.3 µs a draw before, 1.05-1.1 µs now; vkQuake2 127-130 -> 157-161 fps),
command buffers finish in 1.3 µs instead of 12.6, and Metal kernels with threadgroup memory run up to 1.6 times faster. Hardware AV1
encoding, screen recordings encoded on the card, faster large buffer copies, and MLX starting on the card (experimental). Safari
plays 4K60 video without dropping frames again. The release build ran on the card before publishing.


- **Hardware AV1 encoding.** Apps that ask VideoToolbox for AV1 (`av01`) now get the card's VCN 5 encoder: 8-bit 4:2:0, at
  the bitrate or quality asked, MP4/MOV-ready with an `av1C` description. 1080p encodes at about 500 fps on the RX 9070 XT.
  Card-run on Tahoe 26.6.2.
- **Screen recordings are encoded on the card.** The Screenshot toolbar, QuickTime's New Screen Recording and
  `screencapture -v` used Apple's software H.264 encoder, because the recording daemon's sandbox kept our driver out. The
  kext's sandbox exception that already let Safari's GPU process load our driver now covers it too. Card-run on Tahoe 26.6.2.
- **Buffer copies on the card are up to 8 times faster.** Copies of 256 KiB and more between buffers (Metal blits, GL buffer
  uploads) run as a compute shader instead of through the command processor's DMA engine, which moved only about 200 GB/s:
  4 MiB copies 175 -> 1344 GB/s, 256 MiB 199 -> 588 GB/s on the RX 9070 XT (`test/metal-bench.m`). Card-run on Tahoe 26.6.2,
  every byte checked.
- **MLX starts on the card.** The driver now makes Metal residency sets, without which Apple's MLX machine-learning framework
  would not start. Built for x86_64, 14 of the 17 operations in `test/mlx-ops.cpp` give the CPU's results on the RX 9070 XT
  (element-wise maths, reductions, softmax, sorting, RMS norm, RoPE, matrix-vector), and with SIMD-group matrix multiplies in
  the translator, matrix multiply and attention too: all 17. Matrix multiplies are slow for now (SIMD-group shuffles,
  about 0.6 TFLOPS in FP32), and repeated 4096x4096 multiplies can hang the card (open). Card-run on Tahoe 26.6.2.
- **README translations** in French, German, Russian, Chinese and Japanese (`docs/translations/`).
- **The full 16 GiB VRAM BAR works.** With Resizable BAR on and OpenCore's `ResizeAppleGpuBars` at `-1`, macOS used to lose
  the card's BAR (no desktop), because Apple's PCI driver caps a BAR at 1 GiB. The kext now lifts that cap before PCI is set
  up: BAR0 comes up at 16384 MiB. It patches only when it finds the cap where it expects it in the loaded IOPCIFamily
  (macOS 26.5 and 26.6); `rdna4-rebar=0` turns it off. Card-run on Tahoe 26.6.2. `efi.sh` keeps `-1` on macOS 26.5 and 26.6 and still
  sets 10 (1 GiB) on other versions.

- **Dock icons stay visible while their menu is open (#131).** A fragment shader that samples at a LOD it computes for each
  pixel (Core Animation's Lanczos downscale of a Dock icon) lost every pixel after the sample: the compiler's loop over the
  per-pixel level descriptors left the shader running for no pixel. The translator now samples such a LOD one level at a time
  with a uniform descriptor. Card-run on Tahoe 26.6.2: the dimmed Finder icon shows with its menu open.

- **Large compute kernels that use threadgroup memory go to a compute queue.** The graphics ring ran them up to a third slower; small
  kernels stay on the ring, which starts them ten times sooner. The f32 matrix multiply now runs at 4.1-4.7 TFLOP/s instead of 3.25.
  `RDNA4_BIGQUEUE=0` keeps everything on the ring.

- **Metal kernels that use threadgroup memory run faster.** Their workgroups now run on one compute unit, as RADV runs them, and
  threadgroup arrays are 16-byte aligned so the card reads four words at a time. A simple tiled matrix multiply went from 2.7-2.9 to
  4.2 TFLOP/s (f32) and from 3.3 to 4.2 (f16).

- **Recording a draw costs less.** Samplers are copied into a draw as one block kept up to date when they are set, a draw's record no
  longer zeroes its 2 KB of texture slots, and its state page is built where the card reads it instead of copied there. 1000 draws in
  a pass take 1.05-1.1 µs a draw instead of 1.2; vkQuake2 runs at 157-160 fps.

- **Draws reach the card faster.** A batch's draws are now chained IBs of their exact length instead of 4 KB pages padded with NOPs
  that the command processor still fetched, and a run of same-state draws is one stream in one page, with one fence at its end. Only
  the used part of a draw's table page is written, and a draw no longer reads the clock for statistics (`RDNA4_DRAWSTATS=1` brings
  those times back). 1000 draws in a pass take 1.2 µs a draw instead of 1.9; vkQuake2 runs at 150-153 fps instead of 136-141.
  `RDNA4_IBCHAIN=0` submits whole pages as before.

- **Draws cost less on the CPU.** A draw whose state is the same as the draw before it (same pipeline, target, viewport, scissor,
  blending, depth and stencil) now sends only its own packets to the card: about 20 dwords instead of a 305-dword stream rebuilt and
  scanned each time. 1000 draws in a pass take 1.9 µs a draw instead of 2.3; vkQuake2 runs at 136-141 fps instead of 127-130.
  `RDNA4_DRAWCONT=0` builds every draw in full. Card-run: mtlprobe and the suite pass, the desktop, Safari and the games draw correctly.

- **Command buffers finish faster.** An empty command buffer took 12.6 µs from commit to the end of `waitUntilCompleted`; it now
  takes 1.3 µs. Each command buffer set up a 100 ms timer and a thread switch for held-surface write-backs, even in apps that never
  had a held surface, and command buffers with nothing left on the card still went through the finishing thread. Card-run: metal-bench
  and the suite pass.

- **Upload buffers live in VRAM with the full BAR.** A Metal Shared buffer the app marks write-only
  (`MTLResourceCPUCacheModeWriteCombined`, 64 KiB or larger) now sits in VRAM, and the CPU writes it through the BAR, instead of in
  host memory the card reads over PCIe. A matrix multiply reading such buffers runs at 2.7 TFLOP/s instead of 0.9. It needs the BAR
  to cover VRAM; with a 1 GiB BAR these buffers stay in host memory as before. `RDNA4_SHARED_VRAM=<bytes>` puts every Shared buffer
  from that size in VRAM, for testing. Card-run: all mtlprobe checks and the suite pass with every Shared buffer in VRAM.

- **Safari plays 4K60 video without dropping frames again.** Since 0.5.6 every app with a window waited up to a refresh
  whenever AppKit asked about an image queue, because the GL swap wait from #45 was installed in every process; Safari
  dropped about 64 % of a 4K60 HEVC video's frames. The wait now applies only inside a GL window's swap. Card-run on
  Tahoe 26.6.2 (0 of 1681 frames dropped); Mixxx keeps the hook, its swap timing not re-measured.

## 0.5.9 (2026-12-20)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144, unless a line says otherwise).
Apple Music's covers draw instead of green squares (#124). Compute grids past 65535 threadgroups in Y or Z run, and a client
gets more buffers and programs, for MLX and ggml (#128, #129). A large game built with an older Metal toolchain loads and draws
(#47), and Mixxx starts with an empty config (#125). The boot display gets a vertical-blank interrupt behind `rdna4-headvbl=1`
(#46), and two monitors get their fast modes (#127, #46). Each change ran on the card as its entry says; the release build
itself did not run on the card before publishing.

- **Apple Music covers draw (#124).** A copy from an IOSurface plane that WindowServer keeps only in VRAM reads the
  pixels from the surface itself; Apple Music's HEIF covers stayed green. Probe `test/planar-surface-copy-probe.m`;
  card-run on Tahoe 26.6.2.
- **75 and 100 Hz for an MSI MP243X (#127).** Request timings for this 1920x1080 DisplayPort monitor in the boot
  display's table. Host-tested only.
- **Compute grids past 65535 threadgroups in Y or Z (#128, shaderforge).** The excess is folded into X and unfolded in
  the kernel; before, the groups past the limit never ran (ggml's copies). Also: constant-table lookups through the
  table's own pointer count all its entries, and `install.sh` restarts the translator daemon. Card-run on Tahoe
  26.6.2 (grid probe, daemon restart, suite).
- **More buffers and programs a client (#129, shaderforge).** 24576 buffers and 4096 programs a client (were 8192 and 256),
  for MLX and ggml; a buffer the kext refuses for want of slots waits for the command buffers committed before it (3 s at
  most, not in WindowServer) instead of failing at once. Card-run on Tahoe 26.6.2 (cap and wait probes, suite).
- **A large game built with an older Metal toolchain loads and draws (#47, b4rightnow).** Reported on a Radeon AI PRO R9700
  in a Proxmox VM (Sequoia 15.8.1). Changes:
  - Render pipeline reflection, from an argument record the translator now writes.
  - macOS 10.11 AIR: texel-only texture calls, cube arrays, 3D integer reads, `[[base_vertex]]`.
  - BC4, BC5 and BC7 textures, and BC blits from buffers.
  - A disk cache of translated shaders (`RDNA4_SHADER_CACHE=0` turns it off).
  - Uniform depth uploads from buffers.
  - Copies the driver can't do are left out, so the command buffer survives.
  - Pipelines' code in shared slabs; buffers up to 1 MiB in slabs.
  - Host memory scaled to the Mac's (6 GiB a client, all clients half the memory, at most 10 GiB).
  - The translator spawned without the app's exception ports.

  The merge with `next` is mine:
  - Explicit LODs of textures 16-30 sample level 0 (`next` records level tables for textures 0-15 only).
  - `next`'s 16 GiB of VA a client is kept.
  - The cache key includes the translator's MRT and scratch switches.
  - The slabs keep `next`'s L2-generation reuse.

  Card-run on Tahoe 26.6.2 on an RX 9070 XT (suite); the game itself not run here.
- **Mixxx with an empty config (#125, jclsn).** An import page rebound for the display link gets its own protection
  back instead of read-only; Mixxx's writable `__DATA` faulted. Fixed on Sequoia 15.8.2 by the author; on Tahoe the
  crash did not happen and Mixxx still runs.
- **The boot display's vertical blank paces its display links (#46, b4rightnow).** The boot display had no VBL interrupt,
  so apps' display links ran at 60 Hz whatever its mode (an LG at 100 Hz on an R9700; 10.7 % of video frames dropped at
  59.95 Hz on an RX 9070 XT, #112). It now gets the extra displays' blank timer, on the GOP's pipe. Same switch as theirs,
  `rdna4-headvbl` (off on Tahoe by default). Ported onto `next`'s VBL timer; host-tested only.
- **3440x1440 at 60 and 100 Hz for an LG ULTRAGEAR as the boot display (#46, b4rightnow).** Its two timings in the boot
  display's table. Run by the author on an R9700; host-tested here.

## 0.5.8 (2026-12-17)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144, unless a line says otherwise).
Window and screen-area recordings are no longer green (#123), Weather's wind map draws (#108), MoltenVK games that bind dynamic
vertex strides draw (#111, DYSMANTLE), and more of Metal's calls are answered (#122). Hardware video follows a size change and
adds AV1 film grain, and HEVC long-term references decode correctly. The display clock comes down again after a fast mode,
two more 2560x1440 monitors get their fast modes (#107), and an opt-in HDCP test path is in (no encryption yet).
The release build passed the suite (Metal probes, vkQuake, vkQuake2, MetalQuake, Quake 2 (Metal), OpenMW, OpenMW RTX, Daggerfall
Unity, Safari) with no hangs or crashes.

- **The display clock comes down again.** A mode faster than 650 MHz raises DISPCLK and DPPCLK (1400 MHz for
  3840x2160@144 over DSC); a switch to a slower mode now lowers them to what the lit displays need, instead of
  leaving them up until reboot.
- **Faster modes for two more 2560x1440 DisplayPort monitors (#107).** Request timings up to 180 Hz for a VLK monitor
  and 144/165 Hz for an ASUS VG32VQ1B in the boot display's table.
- **Videos that change size keep playing.** H.264, VP9 and AV1 streams whose size changes at a key frame (an IDR
  picture with a new SPS) are decoded on at the new size: the decoder makes its session again and VideoToolbox's
  surfaces follow. Before, every frame after the change was dropped, and VP9's inter frames came out garbled at the old
  size.
- **AV1 film grain.** AV1 videos that carry film grain get it again: VCN adds the grain to each shown picture,
  byte-identical to dav1d's at 8 and 10 bits. Before, the grain was left out.
- **HEVC long-term references.** HEVC streams that keep pictures as long-term references (from the slice header or
  the SPS's list) decode correctly; before, pictures predicted from them came out wrong. Checked with the HEVC
  conformance streams LTRPSPS_A, RPS_E and RPS_F: every frame as the reference decoder's. Long-term pictures named
  with POC MSB cycles follow AMD's driver but no test stream has them.

- **Dynamic vertex strides (#111).** Vertex buffers whose layout stride is `MTLBufferLayoutStrideDynamic` (macOS 14) take
  the stride given when they are bound (`setVertexBuffer:offset:attributeStride:atIndex:` and the three other calls of
  that family); each draw keeps the stride bound when it was recorded. MoltenVK binds Vulkan's dynamic vertex strides
  this way, and DYSMANTLE drew nothing without it. The patch is LuisFellp's; the rest of the family is added beside it.
- **More of Metal's calls (#122).** Indirect compute dispatches (the group counts read when the dispatch runs, after
  what wrote them), `newTextureViewWithDescriptor:`, the compute encoder's `attributeStride` calls (bound as without a
  stride: kernels here take no `[[stage_in]]`), and calls that need nothing here (fences on compute and blit encoders,
  the render encoder's barriers, `useResource:usage:`, `useHeap:`, debug groups) answered instead of logged as missing.
  Visibility results answer "visible" (boolean 1, counting the viewport's pixels) instead of leaving the buffer
  unwritten: occlusion culling draws everything rather than nothing.

- **Weather's wind map draws (#108).** It was a black square: two of its wind shaders test whether a texture is bound
  (`is_null_texture`), and MPS's Lanczos scale samples with a texel offset computed at run time. The translator took neither, so
  their draws and dispatches were left out. An unbound texture slot's T# now has a pitch no real texture has (65536 pixels),
  which `is_null_texture` tests, and a run-time offset moves the coordinates instead (by whole texels for a sampler of pixel
  coordinates, by texels over the texture's size otherwise). New `test/texture-null-offset-probe.m`.
- **Recordings of a window or part of the screen are no longer green (#123).** WindowServer crops the frame into a
  two-plane video surface; when that surface's rows were of a pitch the card cannot draw in place, what it drew stayed
  in a copy in VRAM and never reached the surface, and the encoder read untouched memory (green, or luma only). Planes
  WindowServer draws into now get a copy in host memory, written back after the draw. Full-screen recordings were
  not affected.
- **HDCP test path (opt-in, does not encrypt yet).** With `rdna4-hdcp=1` the kext loads the PSP's ASD, HDCP and DTM
  trusted applications from AMD's `psp_14_0_*_ta.bin`, reads each sink's HDCP capability, and runs the HDCP 1.4 and 2.2
  handshakes on a DisplayPort link through `sysctl debug.rdna4_hdcp`. The handshakes complete on the link, but the HDCP
  application never reports encryption; what was ruled out is in `docs/hdcp-plan.md`. Without the boot-arg nothing changes.

## 0.5.7 (2026-12-16)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144, unless a line says otherwise).
Idle hardware video gives its Vulkan connection back (AizawaHikaru233, #121), a 2560x1440 DisplayPort monitor gets its modes up
to 180 Hz (#107), and the README now says protected content does not play (#109). The release build passed the suite (Metal
probes, vkQuake, vkQuake2, MetalQuake, Quake 2 (Metal), OpenMW, OpenMW RTX, Daggerfall Unity, Safari) with no hangs or crashes.

- **2560x1440 DisplayPort modes up to 180 Hz** (#107, timings from LuisFellp). The boot display's mode table asks for six more
  timings (75, 100, 120, 144, 165 and 180 Hz at 2560x1440), generated by Linux's display code, so such a monitor is no longer
  held at 60 Hz. Run on the reporter's monitor with their build; here only checked that the Samsung's modes still switch.
- **Idle hardware video frees its Vulkan connection** (#121, AizawaHikaru233). The video decoder and encoder share the
  process's Vulkan device through a counted lease; when the last session closes, the device and instance are destroyed and
  the kext's N48N connection with them, so an idle VideoToolbox service no longer holds one of the three (decoding after idle
  failed with `0xe00002c5` / "no device"). QuickTime keeps its first document's decoder until it quits, so it still holds
  one while open. Card-tested: 4K HEVC decode, device closed after the session, full suite.
- **Build: `rtlib.h` regenerated only when `rtlib.c` changed.** The ray-query bitcode differs between clang builds, so a
  normal translator build no longer rewrites the committed header (#120 replaced).

## 0.5.6 (2026-12-16)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144, unless a line says otherwise).
Much faster Metal games and desktop drawing from AizawaHikaru233 (#118: vkQuake2 65 -> about 132 fps), Sequoia frame pacing for
GL apps, the video wallpaper and hardware video (jclsn, #45), screen recording and remote desktop without old frames (#105), the
SMU's compute profile and GFXOFF held while a client works (#110), less lock contention in the runtime (#117), Steam's SDL3 shaders
(jclsn, #119), Metal array reads and 3D sizes (#115), and a second HDMI display with a nonstandard 1080p60 lights (#113). The
release build passed the suite (Metal probes, vkQuake, vkQuake2, MetalQuake, Quake 2 (Metal), OpenMW, OpenMW RTX, Daggerfall
Unity, Safari) with no hangs or crashes.

- **Metal array reads and 3D dimensions** (AizawaHikaru233). Handle the AIR array read forms with and without a sampler.
  On RX 9070 XT with Tahoe 26.6.2, array-volume-probe loaded the `next` userspace driver by path. Its original translator
  rejected the 3D width query. With the new translator the same driver returned 17 × 11 × 5 and slice values 42, 43 and 44
  at level 0 (sampler form, zero offset). The five-argument form, signed offset and level 1 array reads and 3D queries
  were checked by translation only.
- **OpenGL front-buffer probe on HiDPI** (AizawaHikaru233). Scale the viewport and scissor rectangles to the GL surface's pixel dimensions.
  On RX 9070 XT with Tahoe 26.6.2 and a 2× display all 8 cases (7 distinct widths) passed the composited pixel check with the installed driver.
- **SMU compute profile and GFXOFF hold** (#110). Accepted compute submissions request DEFAULT|COMPUTE (0x21) for two
  seconds. Graphics submissions only keep GFXOFF from cycling, for 250 ms (`debug.rdna4_gfxoff_gfx_ms`), without
  extending COMPUTE. WindowServer is excluded. Metal dispatches on the graphics ring need the matching Metal bundle for
  the compute hint. Native Vulkan, VCN and JPEG submissions are outside this policy. On an RX 9070 XT with Tahoe 26.6.2,
  with Safari left open, GFXOFF turned on about 1040 times in 11 idle minutes and the profile did not change; the
  card drew 46 W, the same as with the hold off. The full suite passed.
- **Screen capture of video surfaces** (#105, AizawaHikaru233). When WindowServer writes an IOSurface it does not hold,
  the driver waits for the GPU before reporting the frame done; two-plane video surfaces get their seed bumped and are
  refreshed outside WindowServer. Screen recording and remote desktop no longer show old frames. On an RX 9070 XT with
  Tahoe 26.6.2 the author's ScreenCaptureKit probe went from 68-72 stale frames of 90 to none (one or two torn frames
  remain, as without it); the full suite passed.
- **Runtime locking and page-table updates** (#117, AizawaHikaru233). Sparse page-table updates are batched, VRAM keeps
  first-fit allocation, `rtLock` is released while waiting on fences, the paravirtual host indexes its present sources
  and bounds its translated shader cache, and imported host buffer map and unmap messages stop after 8 per client. On an
  RX 9070 XT with Tahoe 26.6.2 the full suite passed with the same frame rates as before.
- **Steam's SDL3 shaders** (#119, jclsn). The translator accepts older AIR's seven-operand 2D gradient sample, and a
  fragment input the vertex function never writes reads zeros (as in RADV and radeonsi) instead of failing the
  pipeline, in the Metal driver and the paravirtual host. The author saw Steam draw its window on Sequoia 15.8.2. On an
  RX 9070 XT with Tahoe 26.6.2 the full suite passed; Steam itself was not run there.
- **Metal compute translation** (AizawaHikaru233). Use constant memory for AIR constants, narrow eligible LDS
  barriers and select wave64 for low-register kernels without SIMD-group or ray-query requirements. The installed
  translator passed 17 MPSGraph convolutions, 42 other operations and 15 scratch cases on RX 9070 XT, Tahoe 26.6.2.
- **Metal texture storage and compute batches** (AizawaHikaru233). Keep eligible arrays, cubes and volumes in VRAM
  and coalesce buffer synchronizations. On RX 9070 XT, Tahoe 26.6.2, the installed driver passed 253 blit checks,
  59 MPSGraph cases and read back 8 GiB across 32 private targets without a wrong texel.
- **Metal ray queries** (AizawaHikaru233). Build triangle edges once, load nodes and edges in vectors and keep
  structures smaller than 64 KiB in shared memory. On the RX 9070 XT with Tahoe 26.6.2 the installed driver agreed
  with the CPU for 1,024 direct and 1,024 instanced rays, including a 1,024-triangle instance.
- **Metal desktop render pipeline** (AizawaHikaru233). Enable draw overlap for native Metal apps, strip redundant batch preambles, reuse batch GE ring setup, raise `kBatchSlots` to 128, and copy 2D self-read dirty rects via shader draw. On RX 9070 XT, Tahoe 26.6.2, passed 10/10 byte-exact `verify`/`verify_extra`/`verify_reg` comparisons against all-off, 3/3 `shadow`, and `check` IOSurface roundtrips (2.2x median frame-time speedup on `bench` and `compositor`).

- **Sequoia frame pacing for GL apps, the video wallpaper and hardware video** (#45, jclsn). Decoded video goes
  straight into the output surfaces and stays on the card, rows are copied by a kernel, and client page tables are
  walked once per 2 MiB: three 4K wallpaper players start at 59 fps instead of 34-38. Display links keep running
  between frames, the heads' VBL times stay current, and a GL window's swap waits until WindowServer has consumed its
  image (Mixxx no longer drops to 30 Hz). Adds `debug.rdna4_headvbl`, `debug.rdna4_gfxmin` and the `RDNA4_SURFSEQ` and
  `RDNA4_SLOWRUN` switches. The author tested it on an RX 9070 with Sequoia 15.8.2. On an RX 9070 XT with Tahoe 26.6.2,
  merged with #118, the full suite passed with no GPU hangs.

- **Second HDMI display with nonstandard 1080p60 porches** (#113). A sink whose own 1080p60 has CEA VIC 16's clock and
  total size but other porches (vfp 2 / vbp 38 instead of 4 / 36), and that does not list VIC 16, got no mode on the
  second pipe and stayed dark, with no hot-plug watch. Its timing is now replaced by VIC 16's, which the pipe lights.
  Host-tested only: no HDMI display was available for a card run.

## 0.5.5 (2026-12-12)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144, unless a line says otherwise).
Faster Metal and OpenCL compute from AizawaHikaru233 (#102, #103: Geekbench 7 Metal 23,285 -> 124,195 on the author's card),
the memory clock held on modes whose blank is too short to hide a switch (the thin flickering lines of #104), a Vulkan game no
longer starves the desktop of GPU time, `efi.sh` checks the EFI's free space first, and a failing texture copy no longer stops a
command buffer (rndllb, #96). This release was not run on the card as one build (the rig was unavailable); its parts were: #103
merged with #105 and #110 passed the suite (Metal probes, vkQuake, vkQuake2, MetalQuake, Quake 2 (Metal), OpenMW, OpenMW RTX,
Daggerfall Unity, Safari) with no hangs or crashes, and each other change ran on the card as its entry says.

- **Memory clock held for modes with a short vertical blank** (#104): a blank under 600 us (was 450) cannot hide a memory clock
  switch, and such a mode now holds the memory clock at its top level instead of leaving it free with switches refused. 2560x1440 at
  59.951 Hz (a 462 us blank) flickered thin lines across the screen during video with the memory clock free, and ran clean held.
  Costs idle power on those modes (most high-refresh modes); `rdna4-uclk=<MHz>` still overrides.
- **Metal compute speed and fixes** (AizawaHikaru233, #103): Managed, Private and heap buffers and textures of every process but
  WindowServer live in VRAM (`RDNA4_VRAM_MANAGED=0` turns that off), synced on the card with CP DMA, and read back to the CPU only
  after the GPU wrote them; a VRAM pool and a ring code cache, chained and packed compute dispatches, command buffers finished
  asynchronously outside WindowServer; in the translator `acos`/`asin`/`pow` edge cases, read-only/no-alias and fast-math attributes,
  and `-O3` for the driver. Geekbench 7 Metal 23,285 -> 124,195 on the author's card (Path Tracer now passes validation). On an
  RX 9070 XT: vkQuake2 draws right at 64-65.6 fps (60.2 with VRAM off), vkQuake 83-86 fps, the rest of the suite unchanged.
- **OpenCL compute fixes and speed-ups** (AizawaHikaru233, #102): `__local` and threadgroup memory laid out from a table, scratch for
  private arrays, ring chaining, an import cache and `-O3` code for compute kernels in the translator; OpenCL processes keep their
  Managed buffers in VRAM (#103 then extended this to every process but WindowServer). On an RX 9070 XT: OpenCL work-groups up
  to 256 compute right; vkQuake2 draws right by default; the rest of the suite unchanged.
- **`efi.sh install` and `remove` check the EFI's free space first**: on a full EFI they stop before writing anything and say what
  usually takes the room (OpenCore's `opencore-*.txt` logs, the old kexts kept in `rdna4-backups`). A full EFI had stopped an install
  halfway (issue 77, lico88888). A kext copy that fails anyway is cleaned up, and the config is left as it was. Tested on 4 MB and
  24 MB FAT volumes and in `test/test-efi.sh`.
- **The desktop waits less behind a Vulkan game's GPU work**: a RADV client keeps at most one submission on the graphics ring
  at a time (`rdna4-n48ndepth=1`, built in; `sysctl debug.rdna4_n48ndepth` changes it live, 0 = no limit). The rest wait in
  the kext, which feeds them in as the ring drains, so the app's submit still returns at once. The command processor runs the
  ring while it has work, and 83 % of WindowServer's wait behind OpenMW RTX was behind the game's work queued there, not
  behind the job already running. OpenMW RTX with its window visible: 720 frames in 8.6 s instead of 9.2 s, frame p95 35 ->
  19 ms, 1% low 27 -> 32-41 fps; WindowServer's time a submission 14 -> 5.5-9 ms. A Vulkan client's fence waits now look
  every 100 us instead of every 1 ms. What is left of the wait is behind the job already running: preemption.
- **Vulkan windows stall less while on screen** (Mesa patch 0017): a RADV window's frame now takes its Metal drawable in the
  present thread, after the frame's GPU work, instead of at acquire, so the layer no longer runs out of drawables. OpenMW RTX
  with its window visible: 720 frames in 8.4 s instead of 9.05 s, the present time's p95 24 -> 16 ms; covered, unchanged
  (7.9 s). Its 1% low stays about 27 fps while visible: WindowServer's compositing then waits behind the game's GPU work
  (23 ms from commit to done on average, up to 98 ms), which needs gfx preemption. The suite's OpenMW RTX numbers were never
  a regression: the steady runs (about 92 fps, 1% low near 60) were the ones where Safari's window happened to cover the
  game.
- **A whole-image texture copy that fails when it runs is left out**, and the command buffer goes on. The slice-and-level form (and
  `copyFromTexture:toTexture:` where it goes through it) already left out an image it could not copy; a copy that failed later still
  stopped the command buffer, which the iOS Simulator takes as fatal. No real copy is known to fail this way. (rndllb). On an RX 9070 XT,
  macOS Tahoe 26.7.3, with the failure put in by `test/blit-failed-copy-probe.mm`: 3 of 7 cases fail without the change, 0 with it;
  `test/blit-view-probe.mm` passes 230 of 230.

## 0.5.4 (2026-12-10)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144). One fix: GFXOFF works again
while MES runs, so an idle desktop draws less power. Ran on the card installed: the suite (Metal probes, vkQuake, vkQuake2,
MetalQuake, Quake 2 (Metal), OpenMW, OpenMW RTX, Daggerfall Unity, Safari) with no hangs or crashes, a system sleep and wake,
and two idle soaks of about 4 hours each, one with GFXOFF and one without, with no freeze.

- **GFXOFF with MES running**: GFX powers down when idle on the default desktop again (MES had held it off since 0.5.0): about 3 W
  less with the displays asleep. The compute queues' write pointers go where the power-up restore reads them, CP_STAT's top bit (set
  while MES runs) no longer counts as busy, and reading the SMU's metrics no longer wakes GFX. `debug.rdna4_mesgfxoff=0` turns it off.
  The rig froze once while idle with this change in (no panic, cause unknown); the two idle soaks after it did not reproduce
  the freeze, with or without GFXOFF.

## 0.5.3 (2026-12-09)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144, unless a line says otherwise; the
entries below and the commits have the details). Every change ran on the card installed, in batches against the build before it:
Metal probes, vkQuake, vkQuake2, MetalQuake, Quake 2 (Metal), OpenMW, OpenMW RTX, Daggerfall Unity and Safari, with no hangs or
crashes.
- **Video memory** (mostly rndllb): a 16 GB card hands out about 15 GiB, not 8; 256 GPU client slots instead of 64; page table lookups stay
  fast in large clients; a buffer refused or not mapped is logged with the program and the size. Clients kept across a system sleep
  come back when gigabytes were saved (a sleep still keeps none above about 4 GiB).
- **Shaders that hung the card or failed their pipeline** (rndllb): a load through a null pointer in a vertex or fragment shader no
  longer hangs the card, a shader too long for its slot leaves its draws out, and neither change costs vkQuake its models.
- **Metal and OpenGL fixes** (rndllb): programs without vertex attributes, signed normalized formats, `RG11B10Float` clears, buffer
  textures from newer compilers, a draw into several attachments as one draw, cheaper explicit-level sampling (shader packs), OpenGL
  views of some widths without a CPU copy, a surface handed to Core Animation drawn before it is shown, sandboxed apps following
  `rdna4-appheld=0`, and the iOS Simulator's home screen.
- **Vulkan and FSR 4**: sparse resources in RADV; AMD's FSR 4 runs on the card through RADV, in Vulkan and in D3D12 under Wine; RDNA4
  Gadget installs FSR 4 into a Wine prefix (AMD's DLL is downloaded from AMD, never shipped).
- **Display** (b4rightnow): IOSurface is found even when Lilu misses its load (a black desktop with only the cursor before), and a
  boot display the GOP lit in an unlisted mode can switch back to it; notes for passing the card through to a Proxmox VM.

- **IOSurface found without Lilu's notice**: on boots where Lilu missed IOSurface's load, every pipe transaction lacked a
  surface and the displays stayed black but for the cursor (seen on an R9700 under Sequoia 15.8.1, and on our rig on
  2026-12-06). Its functions are now solved from the kernel's kext list when first needed. `debug.rdna4_accelpipes` counts
  transactions per pipe: performed, with a surface, shown. (b4rightnow, from #46.)
- **The boot display can switch back to its boot mode** when the GOP lit it in a mode Linux's request-timing table lacks
  (3440x1440@60 on an LG ULTRAGEAR): the plane's request timing as the GOP set it is kept and written back. 3440x1440@60 ->
  1600x900 -> 3440x1440 measured 60.002 Hz on the R9700; it was refused for good before. (b4rightnow, from #46.)
- **Passing the card through to a Proxmox VM**: `docs/passthrough-proxmox.md` and `tools/vm/proxmox/rdna4-passthrough.sh`
  (the VM's settings, a small VRAM BAR, a cold card, and the host freeze on the second VM start that a cycle through the
  host's amdgpu prevents). (b4rightnow, from #46.)

  On an RX 9070 XT, macOS Tahoe 26.6.2, the three together: boot normal (Lilu reported IOSurface, so the fallback did not
  run; it cannot be made to here), every transaction on both displays with a surface and shown; the Samsung's switches
  between 4K144 DSC, 4K60 and 1080p went through the DSC path, so the boot-mode code did not run; the suite as before.

- **A buffer refused for lack of video memory is logged.** The caller only got `kIOReturnNoMemory`, with no line in the kext
  log to say why. The log now names the process, the size asked for and how much of the heap is free, rate limited like the
  other refusals. (rndllb). Builds and passes `make test`; a kext from this branch has not been booted, and the line has not
  been seen printing.
- **RDNA4 Gadget installs FSR 4 into a Wine prefix.** A new section in the Tweaks tab (above Anti-Lag; the tab now scrolls) puts Proton's
  `amdxc64.dll` (shipped in the app when `tools/build/amdxc64.sh` has built it) and AMD's `amdxcffx64.dll` 4.0.0 (downloaded from
  AMD, checked by size and SHA-256, never shipped) into the chosen prefix's `system32`, and sets `FSR4_UPGRADE=1` in its
  `HKCU\Environment`, which Wine hands to every program. Remove takes them out again. It refuses while `wineserver` runs, which
  would write the registry back. `RDNA4Gadget --fsr4 install|remove <prefix>` does the same from a terminal. On an RX 9070 XT,
  macOS Tahoe 26.6.2, Wine 11.23: install from the command line, then `fsr4probe12` with nothing set in its launcher is offered
  FSR 4.0.0 (0.94 ms a frame); after remove it gets 3.1.4 and the registry key is as before. The tab's scrolling and the new
  section were looked at on the card; the buttons themselves were not clicked.

- **AMD's FSR 4 upscaler runs on the card through RADV.** FSR 4 asks for a 500 MiB descriptor pool, which RADV puts in video
  memory the CPU can write. That part of VRAM is 96 MiB, and the kext refused a buffer that did not fit, where amdgpu tries again
  in system memory. The kext now does the same, and its per-client system memory caps rose from 512 MiB (64 MiB a buffer) to
  2 GiB (1 GiB a buffer). `userspace/vulkan/fsr4probe.cpp` (Vulkan) and `fsr4probe12.cpp` (D3D12 through vkd3d-proton) are
  Windows test programs for Wine with AMD's FidelityFX SDK 2.4.0 DLLs, which are not in this repository. On an RX 9070 XT, macOS Tahoe
  26.6.2, Wine 11.23: the SDK's Vulkan DLL offers FSR 4.1.2 and it upscales 960x540 to 1920x1080 in 0.97 ms a frame (FSR 3.1.6:
  0.41 ms). Through D3D12 as games use it (FSR 3.1's SDK 1.1.4 DLL, Proton's `amdxc64` shim, built by `tools/build/amdxc64.sh` from the new `lib/wine` submodule (ValveSoftware/wine, sparse, LGPL), and AMD's
  `amdxcffx64.dll` 4.0.0, which each user fetches from AMD) FSR 4.0.0 is offered and upscales in 0.94 ms a frame;
  `FSR4PROBE_DLL` picks the DLL. The probes' test is a moving 3D scene with exact depth and motion vectors, compared with a
  supersampled render: FSR 4 scores 26.9 dB (4.1.2) and 27.4 dB (4.0.0) against FSR 3.1's 25.7 dB and a bilinear stretch's
  22.6 dB, keeps thin wires whole that FSR 3.1 breaks up, and takes 0.55 to 0.62 ms at 1080p, 2.25 ms at 4K performance
  (FSR 3.1: 0.32 and 1.02 ms); details in docs/fsr2-fsr4-evaluation.md. The suite after the change: no hangs, no crashes,
  the game numbers as before.

- **Clients kept across a sleep come back at the wake when gigabytes were saved.** The sleep released the copy engine's 16 MiB
  physically contiguous bounce buffer, and with a few GiB of saved clients in host memory the wake could not get one again: the
  kept clients were then thrown away (`could not go back (no copy engine)`) and WindowServer crashed or vanished. The buffer is now
  kept through the sleep. Saving still stops at about 4 GiB, the most pageable kernel memory macOS gives on x86_64. On an RX 9070 XT,
  macOS Tahoe 26.6.2: 3561 MiB in 23 clients saved in 1068 ms and back in 422 ms, 2 GiB of render targets read back right, new
  clients and mtlprobe after the wake (two wakes like that, one more with nothing extra held); the first hung a gfx job about 45 s later, when a sleep request came during a
  2 GiB allocation, and that did not happen again.

- **Page table lookups stay fast in a client with more than about 4000 table pages.** `PtPages::dirHash` took 12 bits of its product
  whatever the directory's size, so with `kMaxPages` 8192 every search started in the first quarter of the 16384 slots: on the host,
  the four lookups of a 2 MiB mapping went from 14 ns to 700 ns at 6000 pages and 1.5 us at 8000. It takes as many bits as the table
  has now (14 ns throughout). The dirty-page scan also steps over eight clean pages at once (5 us to 0.8 us at 8000 pages), likely
  small next to the SDMA job each dirty page then costs. (rndllb). Timed on the host only. The change runs in a local 0.5.1 kext on
  an RX 9070 XT, macOS Tahoe 26.7.3, where no difference was measured; this branch's kext has not been booted.
- **A buffer that cannot be mapped into its program's GPU addresses is logged** (`buffer not mapped: ...`, with the program, the size,
  the address and the page table counts), for video memory buffers and mapped host memory. The caller only got `kIOReturnNoMemory`.
  Rate limited as the other refusals. (rndllb). A 0.5.1 version of this runs in a local kext on an RX 9070 XT; the line has not been
  seen printed there, and this branch's kext has not been booted.
- **A 16 GB card hands out about 15 GiB of video memory, not 8.** The kext's device heap stopped at half of VRAM and at most 8 GiB, which
  left half of an RX 9070 XT unused. It now runs from the pool's end up to 256 MiB below the DMUB mailbox, in whole 256 MiB; without the
  DMUB's address, or if that gives less, the old limit stays. A sleep still keeps no client when more video memory is in use than the kext can
  save: about 4 GiB, the most pageable kernel memory macOS gives on x86_64. (rndllb). On an RX 9070 XT, macOS Tahoe 26.7.3, with this
  change in a local 0.5.1 build (this branch's kext has not been booted): the heap is 15104 MiB (7896 by the old rule),
  `test/vram-heap-probe` held 40 render targets of 256 MiB (12247 MiB in use) and read every texel back right, with no new kext errors.
  The heap past about 12 GiB, a sleep, other cards and Vulkan have not been tried.
  Also booted on an RX 9070 XT, macOS Tahoe 26.6.2, as this branch's kext: heap 15104 MiB, the test suite as without it.
- **A load through a null pointer in a vertex or fragment shader no longer hangs the card.** A load through an address below 4 GiB (a
  null pointer or a small offset from one; Apple's GPUs read zeros there) did not come back on this card: the wave waited for ever and
  the gfx ring could not be reset before a power cycle. A vertex shader of Firefox's WebRender did that on Home Assistant's settings page:
  the registers in the hang dump show a float4x4 read through a null pointer. The translator now gives such a load zeros. Every vertex stage is guarded, fragment stages
  up to 20000 IR instructions; kernels, stores and atomics are not. `RDNA4_AIR2AMDGPU_NOGUARD=1` turns the guard off,
  `RDNA4_AIR2AMDGPU_FRAGCAP` moves the fragment limit, `RDNA4_AIR2AMDGPU_GUARDLOG=1` says what was done.
- **A shader too long for its slot leaves its pipeline's draws out instead of failing the pipeline**, which Core Animation answers by
  aborting WindowServer: with the guard on every stage its Xgc fragment shader grew from 489944 to 546520 bytes, past the slot's 523264,
  and WindowServer died at every start. A guarded shader that comes out near its slot's size is also compiled again without the guard.
- **A guarded shader whose local array would go to scratch is compiled again without the guard** instead of failing the pipeline: the
  guard's instructions can take a loop past what LLVM unrolls, which leaves the array's indices to run time (vkQuake's MD5 vertex shader
  quit the game this way). Run on the card: `test/null-load-probe.m` without `draw` has such a shader, refused before this for 336 bytes
  of scratch, now drawing the colour the CPU computes. Offline, of 329 shaders (195 captured from Firefox) 268 come out byte for byte as
  before and 59 are refused as before; only the other 2, which failed this way, now translate. The two null-load shaders come out byte for
  byte as in the build their draws ran on. Not run: vkQuake.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3), driver loaded by path: `test/null-load-probe.m draw` passes (the vertex and fragment
  null loads finish and read zeros, valid pointers draw as before), and a vertex shader over its slot gives a pipeline whose draw is left
  out (`next`: `not a vertex shader that fits its slot`). Offline: the 167 render functions of QuartzCore's, SkyLight's and CoreDisplay's
  libraries that translate, and 29 shaders Core Animation built in an offscreen render, all fit their slots; Xgc is 489856 bytes, as on
  `next`. Not run: the null loads without the guard, Home Assistant or WindowServer on this branch.

- **Sparse resources in Vulkan.** The kext's mapping call takes PRT ranges (pages that read zero and drop writes instead of
  faulting), REPLACE and CLEAR, as amdgpu's does (ABI 1.12), and RADV turns on sparse binding and residency when the kext reports
  it (Mesa patch 0015). An empty submission with semaphores to wait for, which sparse binding sends, no longer loses the device:
  RADV waits for them on the CPU (patch 0016). Through Wine and vkd3d-proton, D3D12 now reports tiled resources tier 4 and
  feature level 12_1 (was 11_1, the level FSR 4's path stopped at). On the RX 9070 XT, Tahoe 26.6.2: `d3d12probe` copies
  through a reserved buffer with two of four tiles backed, and the backed tiles hold the data, the others read zero; coopprobe
  unchanged; the new RADV on the old kext keeps sparse off. The installed driver bundle still carries the old RADV.

- **OpenGL programs that read no vertex attribute get their uniforms and textures.** A program that takes its corners from `gl_VertexID`
  has an empty vertex descriptor, which Metal serializes to nothing. The driver then gave Apple's GL renderer no reflection for the
  program, and GL bound it no uniform and no texture: they read 0 (Minecraft's clouds, and full-screen passes written this way). Such a
  program is now reflected with one attribute that the shader does not read. (rndllb). On an RX 9070 XT, macOS Tahoe 26.7.3, the driver
  built from this change and loaded by path: `test/gl-no-attribute-probe.c` fails 4 of 5 cases without it (the fifth, a control with an
  attribute, passes) and passes 5 of 5 with it. Minecraft was not run with this change alone.
- **Signed normalized textures and render targets** (R8, RG8, RGBA8, R16, RG16, RGBA16 snorm). The driver had no row for them: an OpenGL
  framebuffer with one was incomplete (`GL_FRAMEBUFFER_UNSUPPORTED`) and the texture sampled as zero. Shader packs keep normals in such a
  buffer (Minecraft with Iris, RGBA8 snorm the size of the screen). They are now textures, colour attachments and clear targets.
  (rndllb). On an RX 9070 XT, macOS Tahoe 26.7.3, the driver built from this change and loaded by path: `test/gl-snorm-probe.c` fails
  6 of 6 formats without it and passes 6 of 6 with it (clear, draw, read back and sample). `make test` covers the clear patterns.
- **Clearing an `RG11B10Float` target gives the colour, not black.** The driver had no clear value for the format, so a clear it filled in
  itself came out zero (OpenGL's `R11F_G11F_B10F`, a shader pack's colour buffers: Minecraft with Iris cleared its fog colour to black).
  (rndllb). On an RX 9070 XT, macOS Tahoe 26.7.3, the driver built from this change and loaded by path:
  `test/gl-rg11b10-clear-probe.c` fails 7 of 16 clears without it (the 64x64 ones; the 3440x1440 ones the card draws were right) and
  passes 16 of 16 with it. `make test` covers the value.
- **Buffer textures read the right texel in kernels built by newer compilers.** `texture_buffer<...>.read(i)` in a shader compiled from
  source on macOS Tahoe 26.7 (AIR 2.8) passes a sampler before the coordinate. The translator took the sampler as the coordinate, so
  reads past the first texel came back wrong, mostly zero: float, half, uint and int buffer textures alike. (rndllb). On an RX 9070 XT, macOS Tahoe 26.7.3:
  `test/texture-buffer-probe.m` fails 9 of 9 cases with `next`'s translator and passes 9 of 9 with this one.
- **256 GPU client slots instead of 64** (`kClientSlots`, `rdna4-vmshared=2`). A process holds one from opening a Metal device until it
  exits, and after a day of desktop use all 64 were taken: every program started after that got no Metal device. 256 is what the 12 KiB
  per-client pool areas fit below the gfx region, and a `static_assert` now holds the two together; the runtime's client records grow by
  192 KiB. Run on the card (RX 9070 XT, macOS Tahoe 26.7.3) as the same change in a 0.5.1 build: `test/client-slots-probe.m 100` got the
  card 100 times of 100, 145 clients open at once, and a Metal test passed from above them. This branch's kext builds and imports the
  same symbols as that one; it has not been booted.
- **OpenGL views of some widths no longer copy every frame through the CPU.** A flushed frame goes into AppKit's front buffer, an
  IOSurface from an `NSIOSurfacePool` that names no row size, so IOSurface rounds the row to 64 bytes. The card walks rows of a
  multiple of 128 only: at widths like 2241 or 3440 pixels the driver drew a copy and wrote the whole frame back with the CPU at
  every flush. In a GL process the driver now asks the pool for rows of a multiple of 256 bytes. This hooks a private AppKit
  selector; without it nothing changes. On an RX 9070 XT, macOS Tahoe 26.7.3: `test/gl-front-buffer-probe.m` fails 6 of its 8
  widths on `next` and none with this, and the driver's counter of bytes copied to such shadows goes from gigabytes to zero. Not run
  in a game from this change.

- **Sandboxed apps follow `rdna4-appheld=0` and `rdna4-nativeheld=0`.** The Metal driver read `kern.bootargs` with `sysctlbyname` and took
  a failed read as "on". An Electron app's GPU process (the Claude app, Cursor) is not allowed that sysctl, so it kept its drawables in
  VRAM although the boot-args said not to; with `rdna4-nativeheld=0` WindowServer then read only the surface's memory, which the app writes
  back after 100 ms without a command buffer: flicker and late text. The kext now reports both settings in the info call's flags
  (`RDNA4_FLAG_HELD`, `_APPHELD`, `_NATIVEHELD`; ABI unchanged) and the driver uses them, so a sandboxed app on default settings keeps
  the held path. `rdna4-nativeheld=0` also turns apps' held drawables off. With a kext that reports nothing the driver reads the
  boot-args as before, and holds nothing if it cannot. #58 (rndllb). On an RX 9070 XT, macOS Tahoe 26.7.3, with the installed kext
  (which reports nothing): `surfstale` (from #58) under `sandbox-exec` denying `kern.bootargs` had 20 of 20 frames stale with the
  `next` 0.6.0 driver, 0 of 20 with this one; unsandboxed 0 of 20 in both. The kext's answer was a stand-in there. The maintainer has since
  booted the kext's half on default settings, in a combined build (flags `0x3ed`, RX 9070 XT, Tahoe 26.6.2); neither setting at 0,
  and no sandboxed `surfstale`, has run with the kext answering.
- **The iOS Simulator's graphics helper waits for its draws before a command buffer counts as scheduled.** `SimMetalHost` hands a frame to
  the display at that point, and another process reads it on another queue, which nothing keeps behind the draws: the home screen showed
  black. In that helper, known by its path, a command buffer now ends by waiting for its draws, held surfaces written back, before it counts
  as scheduled. No other process changes. `RDNA4_DRAWNFIRST=1` does it everywhere, `0` nowhere. (rndllb). On an RX 9070 XT, macOS Tahoe
  26.7.3, driver loaded by path: `test/scheduled-drawn-probe.m` had every frame unfinished on `next` and none with this, with held surfaces
  on and off. This branch has not run in the Simulator, which loads the installed driver. The same step, added at run time to 0.5.0 with
  other Simulator fixes, made the home screen of the iOS 26.5 Simulator draw (macOS 26.6, `rdna4-appheld=0 rdna4-nativeheld=0`).

- **An OpenGL draw into several colour attachments is one draw.** The driver drew it once for each attachment, running the shaders each time
  and waiting between them, so a shader pack's g-buffer (Minecraft with Iris, two to five attachments) cost many times a one-attachment
  draw. For OpenGL pipelines the translator now exports every attachment when attachments 0..n-1 are written and none is read (record
  `MRTS`, asked for with `RDNA4_AIR2AMDGPU_MRT`), and the driver programs CB_COLOR1..7 and their blending. A draw a target as before:
  Metal's own pipelines, layered and depth-only passes, a hole in the written attachments, targets of different sizes or sample counts,
  a draw that samples one of its targets, and a process whose shaders are translated through the kext. `RDNA4_MRT=0` turns it off.
  On an RX 9070 XT, macOS Tahoe 26.7.3, driver loaded by path: `test/gl-mrt-probe.c` passes all 64 checks. 6 fail on `next`: in five an
  attachment after the first took a later fragment at the same depth, which GL_LESS rejects; in one attachment 0 lost its alpha with
  colour and alpha blended apart under GL_LESS (a one-target draw still does: not fixed here). 1500 draws a frame into 1, 2 and 3
  attachments of 1920x1080 took 3.5, 3.9 and 4.3 ms, on `next` 3.5, 21 and 31 ms (three runs each). Not run in a game with this branch.
- **Cheaper draws for shaders that sample at explicit levels** (GLSL's `textureLod`, which shader packs use, Metal's `level()`). Such
  a draw made and zeroed a 7 KB buffer when recorded and built and copied its whole 22 KB table page when run, however few textures
  it bound. The level tables now stay in the page and are updated for the textures the draw binds, and for those an earlier draw
  left there. For every draw, the two shader RSRC2 registers are set with the others instead of searched for in the stream, and the
  spare texel's descriptor is made once. On an RX 9070 XT, macOS Tahoe 26.7.3, `test/gl-level-table-probe.c`: 4.2 to 4.6 us of CPU a
  draw with explicit levels before, 3.0 to 3.2 after; 2.5 to 2.9 without them before, 2.2 to 2.4 after. Every pixel as before, there
  and in `test/level-table-probe.m`. Not run in a game from this change.
- **A surface handed to Core Animation is drawn first.** An app may set a layer's contents to an IOSurface right after committing the
  command buffer that draws it; nothing made the window server's reads wait for those draws, and it composed the surface unfinished.
  `-[CALayer setContents:]` and `-setContentsChanged` now wait, at most 250 ms, for the committed command buffers that write that surface.
  Not in WindowServer, not in an OpenGL app. `RDNA4_HANDOVERWAIT=0`: no wait. (rndllb). On an RX 9070 XT, macOS Tahoe 26.7.3, driver loaded
  by path: `test/layer-contents-probe.m` showed unfinished frames on `next` and none with this, with held surfaces on and off. No
  application is known to be fixed by it: the flicker in an Electron app that led to it was #58 (fixed by #67), and that app's GPU process
  was not seen to block in this wait. What the wait costs an app has not been measured.

## 0.5.2 (2026-12-08)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144 over DisplayPort, unless a line
says otherwise; the entries below and the commits have the details). All of it ran on the card installed, kext on the EFI and the
package's bundle in `/Library/GPUBundles`, against 0.5.1: Metal probes, vkQuake, vkQuake2, MetalQuake, Quake 2 (Metal), OpenMW,
OpenMW RTX, Daggerfall Unity, Safari, Chrome, kitty, Sublime Text and a WindowServer drag, with no hangs or crashes.
- **Metal for more apps** (rndllb): Firefox's GPU process no longer crashes at launch and its OpenGL windows draw (clip space, culling,
  managed textures in VRAM); Metal Performance Shaders and MPSGraph kernels translate (Geekbench 7's GPU benchmark runs); integer
  textures, heaps, depth texture copies, buffers over 256 MiB, command buffers that give up their resources, and compute scratch sized
  per shader engine.
- **A faster desktop** (AizawaHikaru233): WindowServer no longer writes its CoreDisplay staging surfaces back after every command
  buffer (about 15 times less memory traffic in a window drag), its draws overlap, read copies and surface copies are cached, and
  the kext's runtime lock is no longer held while host memory is wired or a freed buffer waits for the GPU.
- **Chromium and Electron**: bounded VRAM caches end their GPU process crashes, and stencil views work.
- **Video**: hardware HEVC encoding with temporal layers no longer smears, and its frame statistics kernel runs.
- **Display and power**: the memory P-state force survives the cold display init (SMU hangs at 4K 240 Hz), SMU metrics reads are
  cached and no longer hold the runtime lock, MES clients' frames are finished before they are copied to the screen, ODM 2:1 flips
  update both halves at once, SDMA compression without page tables is off, and a bring-up that stops early still saves power.


- **Firefox's GPU process no longer crashes in `objc_retain` on its first OpenGL program.** `glProgram` scanned the compiler
  service's reply for objects and retained every malloc block it found there; Firefox's WebRender shaders get a reply with a plain
  heap block among its words, and the retain crashed on it. A word now counts as an object only if its isa names a registered class,
  and nothing is retained before that. On an RX 9070 XT running Tahoe 26.7.3, with an empty Firefox profile and the driver under the
  test shim: `next` 0.6.0 crashed the GPU helper 4 times in 4 s, all in `objc_retain` under `glProgram`; with this change none of the
  crashes is there. The helper still crashes, now in another place (a null `GLRTextureResource` in Apple's GL engine), not fixed here.
- **Blits into and out of a managed texture that a render pass moved to the card's memory** no longer fail the command buffer. A managed
  2D texture of 4 MiB or more moves there when a pass first draws into it and has no host memory after that; a blit recorded before the
  pass ran after it, was refused (`a blit of a texture that is not a colour texture of this device in the CPU's memory`), and a command
  buffer stops at its first refused step and drops all the steps after it. Firefox's WebRender (OpenGL) keeps its glyph and icon atlases
  (2048x2048 BGRA8 and R8) as such textures: the uploads recorded before the first pass were lost when that frame was drawn while the
  app was active, so tab titles and the URL bar lost letters and toolbar icons were missing. Such a texture is now read and written
  through the kext by buffer and texture blits, as `replaceRegion` and `getBytes` already did.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the new `test/blit-vram-probe.mm`, with the driver executable loaded by path, passes
  all 16 checks (8 fail without the change); `test/blit-view-probe.mm` still passes all 203 cases, and `test/mip-vram-probe.mm` still
  passes.
- **OpenGL apps get OpenGL's clip space and face culling.** Apple's OpenGL renderer (on Metal) marks its pipelines `openGLModeEnabled`,
  clips depth -w..w, hands over the middle of its depth range as the viewport's znear and the far end as zfar, and relies on the cull
  mode and the front-face winding. Every pipeline was drawn as Metal's (clip depth 0..w, no culling), so everything in the near half of
  the depth range was clipped and culling was ignored: Minecraft 26.3 (Sodium) showed sky and no terrain, and Firefox's WebRender window
  stayed blank. A draw whose pipeline has `openGLModeEnabled` now clips -w..w (`DX_CLIP_SPACE_DEF` off, the viewport's depth range
  starting as far before znear as zfar is past it) and culls as `setCullMode:` and `setFrontFacingWinding:` say. Metal's own draws are
  as before: clockwise is the front, nothing is culled.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the new `test/cull-clip-probe.m`, with the driver executable loaded by path, gets
  0 of 48 cases wrong (12 wrong without the change, all of them OpenGL's; the 24 Metal cases pass both ways); `test/blit-view-probe.mm`
  still passes all 203 cases and `test/mip-vram-probe.mm` still passes. On a scratch merge of this change with the glProgram retain
  fix, the managed-texture blit fix and the signed-integer texture formats fix, Firefox with an empty profile painted its welcome
  dialog and toolbar and its GPU helper stayed up; without this change its window stayed blank.
- **2D textures of every signed-integer format** (R8, R16, RG8, RG16, RGBA8, RGBA16 and RGBA32 sint; R32 and RG32 were there) are built.
  Without a row in the format table the texture failed to build, Apple's OpenGL logged `unit 0 GLD_TEXTURE_INDEX_2D is unloadable and
  bound to sampler type (SignedInteger)`, and the process died with a null dereference (address 0x48) in
  `GLRTextureResource::getGLViewResource`. Firefox's WebRender (OpenGL) keeps its primitive headers in an RGBA32 sint 2D texture, and its
  GPU process crashed on it. Each new row has the selector bits and size of the uint row of the same width and the image format after it
  (6, 12, 19, 28, 47, 56, 62), the numbers of Mesa's `GFX11_FORMAT` (`src/amd/registers/gfx11-rsrc.json`), the table Mesa uses for gfx12
  too.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the new `test/gl-int-texture-probe.c`, with the driver executable loaded by path, passes
  all 45 cases (15 formats, 9 of them signed, each filled 3 ways); without the change each of the 7 added formats stops the process with
  a segmentation fault (exit 139), and R32 and RG32 pass. Only that one card and system were tried.
- **Metal Performance Shaders' and MPSGraph's kernels translate.** Geekbench 7's GPU benchmark quit in its Background Blur workload: MPS runs
  its own AMD convolution kernels, and others for softmax, reductions and the like, through the driver, `air2amdgpu` refused them one
  construct after another, and MPS aborted with `unable to load function`. The translator now takes `air.quad_broadcast`; `air.is_uniform`
  when only `llvm.assume` uses it (dropped as true); a constant-address-space global the compiler did not mark constant, when the module
  only loads it (`__metal_implicit_attr_int_expr`, an attribute's value from function constants); `get_null_texture_*` (what MPS fills
  unused texture-array slots with); linked functions (a call with more arguments than the stitched function takes keeps the leading ones,
  linked functions call each other in rounds, and the ones nothing calls and the linked modules' `llvm.used` helpers are dropped, not
  compiled); and AIR's tanh, exp10, log10, tan, sinpi, cospi, sinh, cosh, asinh, acosh and atanh, built from the instructions the card
  has (a few ulp, as fast math; a half is widened to float). The driver now passes a compute pipeline descriptor's private linked functions
  to the translator (it passed none).
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the new `test/mps-conv-probe.m` (17 MPSGraph convolutions against the CPU, with fused
  activations), `test/mps-ops-probe.m` (21 MPSGraph operations in float and half) and `test/mps-math-probe.m` (66 cases of the math above),
  with the driver executable loaded by path, pass 17 of 17, 42 of 42 and 66 of 66. On `next` every convolution case aborts in MPS, 34 of 42
  operation cases do, and all 66 math cases fail to translate. Of 1765 functions of the system's MPS, Core Image, QuartzCore and OpenGL
  renderer metallibs that `next`'s translator translates, 1762 give the same bytes now (the other 3 give one of two outputs run to run on
  `next` as well); so do the 195 captured Firefox shaders and the 26 captured Geekbench kernels that it translates. Geekbench 7 itself was run only on a local build that has these changes and others.
- **Shaders can sample integer textures and read integer buffer textures.** `air2amdgpu` refused `texture2d<uint>` and `texture2d<int>`
  sampled with a sampler (`air.sample_texture_2d.u.v4i32` and `.s.v4i32`) and integer buffer textures read with `read()`
  (`air.read_texture_buffer_1d.u.v4i32` and `.s.v4i32`, which OpenGL's `usamplerBuffer` and `isamplerBuffer` become) with "is not supported
  yet", so the kernel or shader did not build. Geekbench 7's Path Tracer samples a uint sky and scored 0; Minecraft 26.3's cloud faces are
  read from an R8 signed-integer buffer texture. The hardware gives the stored integers as they are when filtering is off, so these are
  loaded as `read_texture_2d` of an integer texture already was: the float4 that comes back is taken as the texel's bits and cast to the
  integer type, sign-extended for the signed formats.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the new `test/int-texture-probe.m`, with the driver executable loaded by path, samples
  integer 2D textures in compute kernels (R8, RG16, RGBA8 with two addressing modes, R32 and RGBA32 uint; R32 and RG32 sint) and passes 8 of
  8 cases; without the change all 10 cases fail with "is not supported yet". The other two signed formats it tries (RG16, RGBA8) are skipped:
  their rows are not in the format table yet. Integer buffer textures were not run through a Metal compute kernel (this macOS's compiler gives
  `read_texture_buffer_1d` a sampler operand that the translator does not take, for float buffer textures as well); they ran through OpenGL
  only, on a local build with other changes. On that build Geekbench 7's Path Tracer went from 0 to 28341.
- **A heap's buffers are pieces of the heap's memory.** Each buffer made from an `MTLHeap` had an allocation of its own, so the heap's size
  meant nothing and `makeAliasable` did nothing. MPS and MPSGraph take their temporaries from heaps and make them aliasable while the objects
  live on, and in Geekbench 7's loop these added up to the kext's 4 GiB of host memory per process. A piece now goes back to its heap when its
  buffer is made aliasable or released; `usedSize` and `maxAvailableSizeWithAlignment:` follow, and buffers answer `heap`, `heapOffset` and
  `isAliasable`. The memory is taken with the first buffer (a heap over 256 MiB a chunk at a time) and goes with the heap and its buffers.
  A buffer the heap has no room for gets memory of its own, and so do heap textures, which `usedSize` no longer counts. In WindowServer every
  buffer still has its own; `RDNA4_HEAPS=0` does that in every process.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the new `test/heap-probe.m`, with the driver executable loaded by path, passes all 9
  checks (6 fail without the change). `test/blit-view-probe.mm` still passes all 203 cases and `test/mip-vram-probe.mm` still passes. On a
  scratch merge with the MPS translation fix, its 17 convolution and 42 operation cases pass. Geekbench 7 was run only on a local build that
  has this change and others.
- **Command buffers give up what they bound once they have run** (buffers, textures, pipeline states, `set*Bytes` data), after their
  completion handlers, as Metal does. It was kept until the command buffer object itself went, so a loop that keeps its command buffers
  (Geekbench 7 keeps hundreds) reached the kext's 4 GiB of host memory per process, and MPS then retried the refused allocation without
  end.
- **A command queue allows 64 uncompleted command buffers**, or the count it was made with
  (`newCommandQueueWithMaxCommandBufferCount:`, the queue descriptor): `commandBuffer` waits for one to complete. A loop that never
  waits made them faster than the card ran them. If none completes within 5 s the queue drops its limit rather than hang.
  `RDNA4_CB_LIMIT=0` turns the limit off.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3) with the new `test/command-buffer-memory-probe.mm`: `limit` and `kept` pass, `kept`
  ending at 17 to 34 MB where `next` holds 2.5 GB after 149 command buffers. `graph` and `tiles` need the MPS translation of pull request
  #70 and ran with it merged in: 50 MB and at most 743 MB, where without this change both reach 2.5 GB (after 147 and 75 runs). Only that
  one card and system were tried.
- **Depth textures are copied.** `copyFromTexture:toTexture:` between two depth textures failed the command buffer, and the slice-and-level
  range form left them out. Both now copy single-sampled `Depth32Float` and `Depth16Unorm` textures of one format (2D, arrays and cubes,
  every level), each image whole on the card. Stencil (`Stencil8`, `Depth32Float_Stencil8`) and multisampled depth textures, and the copy
  with an origin and size, are as before.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): `test/blit-view-probe.mm`, with the driver executable loaded by path, passes all 230
  cases (16 of them fail without the change). Only that one card and system were tried.
- **Buffers over 256 MiB.** The kext makes at most 256 MiB in one buffer, so a larger `newBufferWithLength:` returned nil; Geekbench 7
  asks for a managed buffer of 573723936 bytes. The driver now builds such a buffer from memory of the process's own, imported in equal
  pieces of at most 256 MiB at GPU addresses that follow one another. A buffer may be up to 2 GiB and a process may hold 4 GiB of them,
  beside the kext's own 4 GiB, which does not count imports. Textures and acceleration structures that need that much host memory are made
  too. `newBufferWithBytesNoCopy:` over 256 MiB still returns nil, and `maxBufferLength` still answers 64 MiB.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the new `test/large-buffer-probe.m`, with the driver executable loaded by path,
  passes all 22 checks (on `next` it stops at the first buffer), and `test/blit-view-probe.mm` still passes all 203 cases. Geekbench 7
  was run only on a local build that has this change and others.
- **Compute scratch is sized per shader engine.** `COMPUTE_TMPRING_SIZE.WAVES` counts the waves of one shader engine (AMD's PAL, gfx12
  `ScratchRing::CalculateWaves`). The kext wrote 1024 there with a buffer for 1024 waves in all, so on a four-engine card the slots of three
  engines lay past its end: a VM fault, and the compute queues dead until a restart (2026-12-05). It now uses 256 waves in each engine, takes
  the engine count from IP discovery (no count, no scratch) and reports `RDNA4_FLAG_SCRATCH`. Metal kernels that need scratch (a local array
  not kept in registers, or spilled registers) are translated only on a kext with the flag; until now one that only spilled was translated on
  any kext. `RDNA4_SCRATCH=0` refuses them all, and so does the kext's translator helper, on any kext. This is the compute side; draws have
  their own ring.
- Run on the card (RX 9070 XT, macOS Tahoe 26.7.3): the kext built from this change has not been booted. The same sizing code ran in a local
  kext with other changes: there the new `test/compute-scratch-probe.mm`, with this change's driver and translator, passes all 15 cases.
  Other cards and engine counts are untested.
- Run on the card installed, with the rest of 0.5.2 (RX 9070 XT, macOS Tahoe 26.6.2): the kext logs `256 waves in each of 4 shader
  engines`, its info call reports `RDNA4_FLAG_SCRATCH`, and `test/compute-scratch-probe.mm` passes all 15 cases.
- **The paravirtual host's translator runs kernels that need scratch, too.** `air2amdgpu --serve`, the daemon that translates for the
  paravirtual host (the system's video services among others), was never told the kext runs them, so it refused every kernel with a
  private segment, AppleGVAHEVCEncoder's `frameStats16x16Tex` among them. The compute service now carries `Scratch` (the info call's
  test without a client), and the daemon allows them when it is true and `RDNA4_SCRATCH` is not 0; an older kext has no property.
  On the card a 20 s HEVC 1080p export translates the kernel, gets its scratch, and decodes cleanly.
- **SMU hangs at 4K 240 Hz** (AizawaHikaru233, #78): the cold display init (`dcn401_init_hw`) cleared the memory P-state force
  (`DCHUBBUB_ARB_DRAM_STATE_CNTL` bits 5:4) that the kext had set, and the kext still believed it set, so later mode switches left it
  off; with ODM 2:1 at 4K 240 Hz the SMU then stopped answering. The cold-boot path now forgets the state and sets it again, the force
  stays on while the memory clock is held at its top level, and `rdna4-dcfclk` is honoured on the ODM 2:1 path. SMU metrics reads are
  one cached table read (1 s), back off when idle, stop on a link that reads all ones, and no longer hold the runtime lock while the SMU
  works; a message that was never sent is told apart from one that timed out, so GFXOFF is not entered on an unsent message. Verified
  by the author at 4K 240 Hz over DP 2.1 UHBR13.5 (20 minutes with VRR, Metal and GFXOFF, no SMU errors).
- **Hardware HEVC encoding with temporal layers** (AizawaHikaru233, #79): AppleGVAHEVCEncoder's real-time mode references only the
  even frames; the encoder had two DPB slots and made every P-frame reference the one before, so dropped odd frames smeared the picture.
  It now tracks the encoder's reference and reconstruction surfaces. The frame statistics shader translates (`air.abs_diff`, and an
  NV12 plane viewed as a padded RGBA8 texture is allowed when its rows fit the IOSurface).
- **SDMA compression without page tables off, and power saved after a failed bring-up** (AizawaHikaru233, #80): `SDMA*_DCC_CNTL` boots
  with compression on for VMID 0 accesses (`0xaabe`), a likely cause of the stage 4 `WRITE_LINEAR` that never lands after a warm restart
  (issue #40); the kext clears it (`0xaaaa`). Stage 4 logs more when it fails and re-kicks only an unread packet. A bring-up that
  stops at stage 4 or later now applies clock gating and allows GFXOFF instead of idling at full power.
- **Chromium and Electron GPU processes** (AizawaHikaru233, #81): held VRAM copies and kept imports are bounded by count, bytes and age,
  and out of VRAM the driver gives them up and tries again; Dawn's depth and MSAA attachments failed and its error handling crashed the
  process. Stencil views and views of single levels and slices of depth textures are made; `maxBufferLength` says 256 MiB (was 64).
- **MES clients' frames finished before they are shown** (AizawaHikaru233, #82): WindowServer draws on its own MES queue while the
  copy to the screen runs on another; the kext now waits for the client's submitted work (up to 2 ms polled, then a wait) before the
  copy, which ended double images in window drags. ODM 2:1 flips write both halves' addresses under the update lock and count a buffer
  free only when neither half scans it out.
- **WindowServer compositing** (AizawaHikaru233, #83): CoreDisplay's 4K `CoreDisplay Scanout` staging surfaces are no longer written
  back after every command buffer (up to 30 GB in 5 s before), shadowed surfaces' copies and draws' read copies are cached (read copies
  with 2D dirty rectangles), and WindowServer's draws overlap with barriers kept where a draw reads its own target. On the card a window
  drag test wrote back 15 GB instead of 226 GB, with 60 moves a second and clean frames.
- **The runtime lock held for less** (AizawaHikaru233, #84): wiring host memory, setting up its DMA mapping and waiting for the GPU before
  a buffer is freed now happen without `rtLock`, which WindowServer's command submission needs; state is checked again once it is
  taken back.

## 0.5.1 (2026-12-06)

**In short** (on the RX 9070 XT, macOS Tahoe 26.6.2, Samsung 4K144 over DSC and Lenovo 1080p144 over DisplayPort, unless a line
says otherwise; the entries below and the commits have the details)
- **Displays**: DSC modes computed from any sink's EDID, up to 4K at 240 Hz with ODM 2:1; DisplayPort 2.1 UHBR as an opt-in
  (`rdna4-uhbr=1`); 180-degree panel rotation as an opt-in; HDR over DSC announced at 10 bits; the mode set before a power loss
  comes back after a cold start or system sleep with a DSC boot display.
- **Fewer stalls**: cursor images already loaded are not loaded again, sensor reads no longer wait 2 s for a busy SMU, video no
  longer waits 2.7 s on each memory clock change.
- **Metal fixes**: Safari's black and stale tiles, WindowServer running out of GPU address space with many tabs or video players,
  window flicker in Chromium apps, blits of slices and levels, mask-only fragment shaders, Preview's Core Image crash, and screenshots
  missing their top rows in third-party capture tools.

- **Metal** writes back IOSurfaces modified through fragment texture arguments. On an RX 9070 XT running Tahoe 26.7.3,
  Finder’s Clear Dark icon regained its right-hand face fill in the Dock after switching the icon style to Solid and back.
- **180-degree panel rotation (`rdna4-rot180=1`, `sysctl debug.rdna4_rot180=0/1`)**: off by default; for a panel mounted inverted,
  each flip keeps `DCSURF_SURFACE_CONFIG.ROTATION_ANGLE` at 180 degrees on the boot display's HUBP and the hardware cursor's image
  and position are mirrored with it. Tested on an RX 9070 XT under macOS Tahoe 26.6.2 (4K DisplayPort).
- **High-refresh DisplayPort DSC (up to 4K@240 Hz with ODM 2:1 + dual DSC and 1080p@480 Hz, plus VRR)**: generalizes boot-display
  DSC mode switching to compute OTG, DTO, DLG, `VTG0_CONTROL.FP2`, DSC engine, and PPS registers dynamically from any sink's
  EDID and DPCD 0x060–0x06F capabilities, and adds ODM 2:1 combine (`HUBP0+HUBP1`, `DSC0+DSC1`, 1000 MHz `DCFCLK`, dual-HUBP
  flip and hardware cursor, 1 ms VBL wrap floor) for modes exceeding the single-pipe `DISPCLK` ceiling. Verified on an RX 9070 XT
  under macOS Tahoe 26.6.2 (TCL 32X3B 4K@120/144/240 Hz and 1080p@480 Hz HDR10 + variable refresh).
- Metal now supplies the compiler used to retrieve stitchable functions’ return types and arguments.
  On an RX 9070 XT running Tahoe 26.7.3, Preview could open, zoom and reopen a PNG that previously crashed
  in Core Image’s `clamp_alpha` filter. A PNG with transparency also opened and zoomed successfully.
- **Texture-to-texture blits copy everything asked for.** The slice-and-level range form
  (`copyFromTexture:sourceSlice:sourceLevel:toTexture:destinationSlice:destinationLevel:sliceCount:levelCount:`) was answered by the
  catch-all and copied nothing; `copyFromTexture:toTexture:` copied level 0 of slice 0 only. Whole rows that are not a multiple of
  4 bytes (R8, RG8, small mip levels) now copy into textures only the card reaches. Depth, multisampled, 3D and block-compressed
  textures are as before, and the range form leaves out what it cannot copy instead of failing the command buffer.
- **Texture views** answer `parentRelativeLevel` and `parentRelativeSlice` (every view claimed level 0 of slice 0).
- Run on the card (RX 9070 XT, macOS Tahoe 26.6): `test/blit-view-probe.mm`, with the driver executable loaded by path, passes all 203
  cases (139 fail without the change). Installed on Tahoe 26.6.2, Safari, vkQuake and Sublime Text draw as before.
- **Safari's black, stale or misplaced tiles** (GitHub's dashboard): in an app, textures that only read an IOSurface read its memory,
  not the app's VRAM copy, which reaches that memory about once a second. They read the VRAM copy now. Six fresh loads: 4 of 6
  broken before, 0 of 6 after.
- **Page tables cover a client's whole sparse address space** (16 GiB, was 4 GiB): WindowServer ran out with about 30 Safari tabs
  (hundreds of `can't allocate memory` imports a minute) and with three 4K video players (it aborted). From #61 (jclsn); 12 loads
  with 30 tabs, no failures.
- **Video engine no longer waits 2.7 s on each memory clock change**: the change is allowed while every lit mode's vertical blank
  is at least 450 us long, else left as the firmware set it. **Scratch ring for draws** whose shaders spill (WindowServer's video
  wallpaper), refused for shaders needing more than it holds. **Out of memory**: kept imports and pooled buffers are dropped and the
  allocation tried once more. #61 (jclsn); two displays under load for two minutes with no display underflow.
- **Sensor reads give up on a busy SMU** after 5/50 ms instead of holding the driver's lock for 2 s each (whole-desktop freezes seen
  on an R9700). #48 (b4rightnow).
- **Cursor images already in the sprite are not loaded again**, and a new one clears only what the old one covered: games that set
  their cursor several times a frame made WindowServer skip frames for 40-110 ms. #55 (b4rightnow, R9700).
- **Window flicker in Chromium apps**: an app's held surface that WindowServer cannot read in VRAM is written back at the end of the
  command buffer that drew it (#49), and the table of surfaces shared in VRAM holds 2048, not 256 (#56). b4rightnow, R9700.
- **HDR over DSC** announces 10 bits a component in the VSC SDP (it said 8). #60 (AizawaHikaru233).
- **Fragment shaders that output only a sample mask or depth** (a stencil pass) are translated, with no colour export (they were
  refused). **Textures over one shadowed IOSurface** share one copy, so they no longer disagree. **Self-reading draws** copy all
  written rows outside WindowServer (the 16-row margin stays in WindowServer, where it was measured). **CPU reads of a held surface
  texture** (`getBytes`) see what the card drew. Issue #51 (rndllb's tests pass).
- **Screenshots in third-party capture tools** no longer miss a band at the top: a command buffer that drew into a held surface is
  scheduled only once that surface is written back. #64 (AizawaHikaru233); window drags measured unchanged (60 moves/s).
- **180-degree rotation with ODM 2:1**: the peer pipe is rotated too and the two halves swap. #62 (AizawaHikaru233); ODM 2:1 not run
  here (the Samsung tops out at 144 Hz).
- **DisplayPort 2.1 (128b/132b, UHBR10/13.5/20) over the HPO encoder**, opt-in with `rdna4-uhbr=1`; the default 8b/10b path is
  unchanged. #63 (AizawaHikaru233), verified by its author at 4K 240 Hz UHBR13.5; not run here (no DP 2.1 sink). With it, a cold
  start clears the DSC state it found, so the mode from before a system sleep is set again (4K144 over DSC came back on the 4K60 table
  before).

## 0.5.0 (2026-12-03)

**In short** (all on the RX 9070 XT, macOS Tahoe 26.6.2; the sections below and the commits have the details)
- **Hardware video, on by default**: VideoToolbox decodes H.264, HEVC (Main, Main 10, HEIC), VP9 and AV1 (8 and 10 bits, up to 4K)
  and motion JPEG on the card, and encodes H.264 and HEVC through its own hardware encoders; QuickTime Player, Safari and AVFoundation
  exports use it. Vulkan Video through RADV (`ffmpeg -hwaccel vulkan`). `rdna4-vcn=0` / `rdna4-gva=0` turn it off.
- **Games much faster**: apps' window frames and the textures their compute shaders write are kept in VRAM, WindowServer composites
  the frames from there, and Metal apps' kernels no longer hold the driver's lock: vkQuake 18 -> 47 fps at 5120x2880 and 29 -> 71 fps
  in a window; OpenMW about 15 -> 65 fps; openmw-rtx's Vulkan presents no longer wait for the frame (Mesa 0013/0014).
- **MES schedules the apps' graphics work**, each app on a hardware queue of its own (`rdna4-mes`, on by default).
- **Displays**: HDR, variable refresh, DisplayPort audio and the HiDPI "looks like" sizes on by default; 3840x2160 at 144 Hz over DSC;
  HDMI boot displays at their high refresh rates; HDR at 10 bits a component.
- **Upscaling and game settings**: MetalFX's spatial and temporal upscalers as AMD FSR 1 and FSR 3.1; Super Resolution and Anti-Lag in
  RDNA4Gadget; RDNA4Gadget also has fan control and update notices.
- **Power**: the memory clock scales under the displays again; GFXOFF (powered down when idle) where MES is off.
- **Sequoia 15.8.2** on the driver's own accelerator (Jan Claußen, PR 39), three 4K displays on an RX 9070.
- **RX 9060 XT (Navi 44)**: its firmware in every build; users run the accelerated desktop on it.
- Resizable BAR with OpenCore's `ResizeAppleGpuBars` at 10; settings that last (`rdna4-settings`); `tools/package/efi.sh` for the
  OpenCore side of the install; the licences of what the driver carries.


- **Hardware video on by default** (`rdna4-vcn`, `rdna4-gva`; `=0` turns either off): VideoToolbox decodes H.264, HEVC, VP9 and AV1
  and encodes H.264 and HEVC on the card, as described below.
- **Games and apps draw into VRAM**: an app's window frames (CAMetalLayer drawables) are drawn in VRAM and WindowServer composites them
  from there, and textures a game's compute shaders write (with their mip levels) live in VRAM. vkQuake's timedemo at 5120x2880
  went from 18 to 47 fps, in a 1920x1080 window from 29 to 71 fps; WindowServer's share of the card fell from a third to 7 %.
  `rdna4-appheld=0` keeps apps' frames in host memory as before.
- A Metal app's compute work no longer holds the driver's lock while the card runs it: WindowServer's presents went on beside
  vkQuake's kernels (494 -> 17 ms of waiting in 6 s).

- **Each app's graphics work on a hardware queue of its own, scheduled by the card's MES firmware**, on by default
  (`rdna4-mes`, `docs/mes-plan.md`): the kext starts MES (the PSP loads it), its scheduler takes the clients' gfx queues, and
  WindowServer's queue is kept to one command buffer (`rdna4-mesdepth=1`), so an app's frame waits behind at most one of
  WindowServer's: kitty's submissions waited 0.28 ms instead of 0.54 ms while the desktop drew glass. MES is halted for a system
  sleep and started again after it. `rdna4-mes=0` puts every app on the graphics ring as before. Not yet: preemption (no register
  shadow), and a draw that hangs on an app's queue still needs a reboot. On the rig since 2026-12-02, by default since 2026-12-03.
- **A GPU timeline** (`debug.rdna4_gputimeline=1`, `tools/rig/gpu-timeline.py`): when each graphics and Vulkan submission came
  in, got the driver's lock, started and finished on the card, and whom it waited behind, also as a Perfetto trace.
- **Vulkan windows present without waiting for the frame** (Mesa patches 0013 and 0014): RADV's presents into a Metal surface
  run on a thread of their own, and a present no longer blocks the app until the frame's GPU work is done. openmw-rtx: 64 -> 99
  fps offscreen at 1920x1080, 28 -> 33 fps in game at 4K.
- **AV1 from the first lookup**: in a process that has not made a Metal device yet, VideoToolbox's first decoder lookup loads
  the driver bundle while it runs and missed the driver's AV1 decoder (error -12906); the decoder now joins that lookup.
- **Safer register access** (PR 38): every register read and write is checked against the mapped register
  BAR without overflow, a BAR that maps badly is refused, PCI memory decoding is only turned on when the firmware left it off,
  and `rdna4-off=1` now starts nothing at all, not even the driver's log. `rdna4-pcidiag=1` logs the card's PCI state around
  the attach.
- `tools/rig/inspect-opencore.py` (PR 37) prints an OpenCore config's boot-relevant settings without its
  serial numbers, for bug reports (`docs/opencore-audit-report.md`).

- Hardware H.264 encoding through VideoToolbox (`docs/vcn-plan.md` step 3): with `rdna4-gva=1` the kext publishes AMD's
  encode keys, and VideoToolbox's own H.264 hardware encoder ("Apple H.264 (HW)") runs through AppleGVA into the VA driver,
  which encodes on the card with RADV's Vulkan Video at the QP AppleGVA's rate control picks. On the rig: 720p to 4K and odd
  sizes decode back cleanly (44-52 dB PSNR), requested bitrates and key-frame intervals are kept, and an AVFoundation export
  (`avconvert`) re-encodes through it. HEVC too, through VideoToolbox's own HEVC plug-in ("Apple HEVC (HW)"): the kext's
  accelerator also answers to AMD's Navi 21 name, and the installer links the plug-in's fixed AMD driver path
  (`/Library/GPUBundles/AMDRadeonVADriver2.bundle`) to ours; on the rig 720p to 4K decode back cleanly (44-52 dB PSNR) and
  `avconvert` exports HEVC through it. Also fixed: processes that only asked AppleGVA what the card can do (avconferenced,
  mediaanalysisd) each held one of the kext's three Vulkan sessions, so new Vulkan users were refused; and a crash in the
  decoder service when AppleGVA left an invalid slice pointer behind.

- The card's JPEG decoder (JPEG 5.0.0) starts with the video engine (`rdna4-vcn=1`, `docs/jpeg-plan.md`), and the Vulkan
  interface has a JPEG queue (ABI 1.11) whose command buffers the kext checks and runs from its own copy. The driver's
  VideoToolbox plug-in decodes motion JPEG on it, and the Metal driver registers it in every process. On the rig (run staged
  through vtdecode, the bundle not yet installed): 12 still JPEGs (4:2:0, 4:2:2, 4:4:4, greyscale, 4K, odd sizes, restart
  markers), a 30-frame 720p and a 300-frame 1080p movie, and two processes at once, all within ±1 of a CPU decode. Also fixed:
  work lost on the video queue was reported to the kext as the graphics queue's, so the graphics ring's recovery ran for it.
  ImageIO's hardware JPEG path on Intel Macs (AppleVPA) and what a driver would need to serve it are written up there.
  Command buffers on the JPEG queue may no longer write the block's fence command and its data (`GPCOM_CMD`/`DATA0`/`DATA1`),
  with which a client could have made the block write a word into the kext's memory; Mesa's decode command never writes
  them (host-tested). VideoToolbox now reports the driver's decoders as hardware decoders: its property queries had reached
  the wrong function of the plug-in, so every session said "not hardware" (on the rig: JPEG and AV1 report it, decoding
  unchanged). `rdna4-jpegprobe=1` runs a boot test for when a JPEG job is really done; on the card it showed that
  this block's register waits give up after their timer (9.6 ms at most), so the kext now runs each JPEG command buffer
  with the longest timer and every wait repeated, so a job's fence comes after its picture (the kext no longer polls the
  decoder's status for it).

- Sequoia 15.8.2 on the driver's own accelerator, on an RX 9070 with two Dell P2723QE behind passive DP++ adapters and an LG
  TV on HDMI (Jan Claußen's machine; none of it on Tahoe yet):
  - GFXOFF is left off for the boot once the SMU has answered AllowGfxOff late three times: there it took 2 to 4 s each time,
    and the desktop froze as long at the next GC access (205 times in 16 minutes).
  - Three 3840x2160 displays: each head gets an equal share of the DET buffer (7 of 21 segments, as Linux gives them), and the
    released boot plane gives its segments back. The third head used to get none.
  - `rdna4-boot4k` on macOS's own displays too: a head takes the HDMI boot display behind a DP++ adapter over at 3840x2160
    with all of its modes; the boot framebuffer stays shown to WindowServer without a display, with a hardware cursor
    nothing shows (WindowServer wants one on every framebuffer).
  - Hot-plug before Tahoe: the framebuffers without a monitor stay shown to WindowServer (`rdna4-accelbare`), and a head lit
    later gets a port. The LG TV, masked from the boot (`rdna4-hpdmask`), came up as a third accelerated display.
  - No HDR modes on a head: only the boot pipe sends the HDR metadata, and macOS had the LG TV in HDR10 while the TV showed
    its desktop as SDR, dark and dull.
  - OpenGL windows: before Tahoe a GL window's surface is WindowServer's, and the drawable had no size (kitty's window stayed
    empty). It now takes the size from the window system and draws into buffers of its own. kitty runs, resizing included.
  - A client may hold 4 GiB of host memory (1 GiB before), all of them 8 GiB: with three 4K displays WindowServer needed more
    than 1 GiB when the screen saver or the lock screen came up, MPS retried the refused allocation without end on its main
    thread, and the watchdog killed WindowServer.
  - OpenGL through Apple's renderer: a strip's and a fan's index kernel are replayed on the CPU as their own forms (as a
    list's, Mixxx's level meters came out as triangles; left on the card, every quad of Mixxx's waveforms and kitty's
    cells cost two barriers), and index memory counts as in use only until the card is done with it. A GL window's two
    buffers are one where the surface is WindowServer's (every other frame was the one before: Mixxx's waveforms jumped
    back and forth). Small buffers are pieces of 1 MiB slabs, not a kext buffer each: Mixxx behind the lock screen ran
    into the 8192 buffers a client and was aborted.
  - Smoother frames: 256 surfaces may be presented from the card's memory (32 before; with three 4K displays the rest went
    through host memory, 2.4 to 3.9 ms a frame). WindowServer no longer writes surfaces back that only it samples (3 GB/s)
    and its command buffers end beside the work queue, as a GL app's do; 512 draw slots (128 before). A GL window's buffers
    have rows the card draws in place, and small shadowed surfaces are written back by the card, not by the CPU after a
    wait. WindowServer's presents wait for its draws to be on the ring and its commits no longer do
    (`rdna4-earlypresent=0` turns that off), and the driver bundle is compiled with `-O2`. Mixxx's waveform, grabbed 149
    times in 5 s: frames shown twice 4 to 12 before, 0 to 1 now; 18 to 21 before and 0 to 12 now while System Settings is
    dragged on the display beside it (the grabs themselves load that display).
  - The boot: a head's scanout is cleared before it is lit (the card's memory kept the last session's desktop, shown after
    the boot log). The framebuffers get the same order on every boot, and the heads' monitors are known to IOFramebuffer
    before WindowServer starts: its display IDs changed from boot to boot, it started with the default arrangement and moved
    the displays at login, which ended loginwindow's transition early (a grey desktop, the windows animated in again).
    WindowServer is no longer held 15 s for display connects that never come.
  - Frame pacing: the heads' vertical blanks reach IOFramebuffer as VBL interrupts (`rdna4-headvbl=0` turns that off), so
    display links tick with the display: Mixxx, which paces its frames by one, drew 47 to 53 frames a second on a 60 Hz
    head. A frame whose copy is done no longer replaces one that still waits for its vertical blank (5 to 11 of 60 frames a
    second were never shown). The present statistics count the intervals between presents in the head's frames. Mixxx on
    a 60 Hz head, 10 s: 465 presents with 130 vertical blanks without a new frame before, 580 to 599 with 1 to 19 now.
  - OpenGL through Apple's renderer, Mixxx's high-detail waveforms (a 14056x1312 framebuffer object): a managed texture of
    4 MiB or more moves to the card's memory when a pass first draws into it (the renderer makes every texture managed,
    so it was drawn over PCIe), and a colour clear of 1 MiB or more is a draw. A command buffer from commit to done:
    20 ms before, 3 ms now. A commit that waits runs its command buffer on its own thread (`RDNA4_INPLACE=0` in the app's
    environment hands it to the work queue as before), a draw slot whose fence is known to have passed is not asked for
    in the kext again, and what AppKit asks WindowServer about a GL surface at every swap is kept for 250 ms
    (`RDNA4_SURFACEASK=0`). Not solved: the waveforms still miss one or two vertical blanks a second.

- The card's name (`model` in the I/O Registry) is published as bytes, as Apple's drivers and the firmware publish it,
  not as text: apps that read it as data got no GPU name. On the rig: `ioreg` shows `<"AMD Radeon RX 9070 XT">`, System
  Report the name as before.

- Hardware H.264, VP9 and AV1 decoding through the driver's own VideoToolbox decoder plug-in (`docs/vcn-plan.md` route
  4), in the Metal driver bundle: it parses each stream's headers itself and decodes on the card through RADV's Vulkan
  Video. Film grain is not applied; frame size changes and superres are declined. On the rig, with the plug-in registered
  in a test process: 6 H.264, 5 VP9 and 6 AV1 clips (8 and 10 bits, up to 4K) came out as the CPU decode's bytes. macOS
  loads plug-ins from `/Library/Video/Plug-Ins` only when Apple signed them, so the driver reaches macOS's players
  another way:
  - VP9 goes through AppleGVA, as HEVC does: with `rdna4-gva=1` the kext publishes `IOGVAXDecode` and the VA driver decodes
    AppleGVA's VP9 frames. On the rig, 7 clips up to 4K 10-bit came out as the CPU decode's bytes, and Safari's VP9 (WebM)
    played through it.
  - H.264 and AV1: the Metal driver registers the decoders in each process that makes its Metal device. On the rig,
    QuickTime Player played a 4K 10-bit AV1 clip through it, and Safari offers and plays AV1.
  - H.264 in QuickTime and Safari runs in VideoToolbox's decoder service, through VideoToolbox's own GVA decoder: the VA driver
    now serves it too. On the rig, 6 clips (up to 4K, four slices per picture, CAVLC, Apple's encoder) came out as the CPU
    decode's bytes, and QuickTime and Safari played H.264 on the card.

- Hardware HEVC decoding for macOS's own video (VideoToolbox), with `rdna4-vcn=1 rdna4-gva=1`, off by default
  (`docs/vcn-plan.md` route 3): the Metal driver bundle is also AppleGVA's video driver and decodes on the card through RADV's
  Vulkan Video in VideoToolbox's decoder service, H.265 Main and Main 10, scaling lists, several slices per picture, and
  HEIC images (tile decoding). On the rig: 8-bit 720p/1080p/4K clips (x265 with B-frames, custom and default scaling
  lists, four slices; Apple's encoder) and a 1080p Main 10 clip came out as the CPU decode's bytes, a 4K60 clip at 74
  frames/s, and the Wallpaper settings' HEIC previews drew. Not yet: long-term references, H.264, VP9.

- Hardware video on the card through Vulkan Video, with `rdna4-vcn=1`, off by default (`docs/vcn-plan.md` step 0): the
  video engine (VCN 5.0.0) starts on the kext's own firmware, the MM hub translates the Vulkan clients' address spaces for
  it, and RADV gets a video queue (Mesa patch 0011, built with every codec). Not yet used by macOS's own video playback. On
  the rig (Tahoe 26.6.2): `ffmpeg -hwaccel vulkan` decoded H.264, H.265, VP9 and AV1 clips to the same bytes as a CPU
  decoder, and encoded H.264 and H.265 (56-58 dB PSNR at QP 18); the displays unaffected.

- A restart or shutdown in the first two minutes after a boot no longer turns acceleration off for good: the boot guard was
  left "pending" as after a hang, so every boot after it skipped the accelerator until `debug.rdna4_accel=0` (reported in
  issue 34). On the rig: a restart 62 s after boot, and the next boot accelerated.

- An HDMI boot display gets its high refresh modes: the mode table held them to 25 % over the boot pixel clock, below the
  display clock the driver raises itself, so a 1080p monitor offered 60 Hz only. Found and fixed by the reporter of issue 34
  (Dell AW2720HF at 144 and 240 Hz on an RX 9060 XT); not run on the rig, which has no HDMI display.

- HDR in the HiDPI "looks like" sizes, and those sizes at the monitor's top refresh too (on the 4K144 mode over DSC), with
  variable refresh: "looks like 2560x1440" on the 4K Samsung at 144 Hz with HDR, drawn at 5120x2880 and scaled down, is as
  sharp as SDR, where 2560x1440 HDR (scaled up 1.5x) looked soft. Scaling up uses a bicubic filter now. On the rig: seen sharp,
  48-144 Hz (49 frames/s idle).

- HDR at 10 bits a component on the link (as Linux drives it), also without DSC (3840x2160@60): banding in PQ's gradients
  was the cost of 8. On the rig: 4K60 HDR at 10 bits and back to 8 with HDR off, both seen right.

- On by default now: variable refresh (`rdna4-vrr`), HDR (`rdna4-hdr`), audio over DisplayPort (`rdna4-audio`) and GFXOFF
  (`rdna4-gfxoff`); each turns off with `=0`. On the rig: a boot without any of them in the boot-args had all four.

- Variable refresh with HDR (`rdna4-vrr=1`, `rdna4-hdr=1`): macOS installs no variable timings on a display it counts as
  HDR-capable, so the Samsung had lost Variable altogether; the driver now lists variable copies of the top-refresh modes and
  their HDR twins itself. HDR switched on from a variable mode stays variable, and an HDR twin below 4K runs on the 4K mode
  nearest its refresh (2560x1440@144 HDR on 3840x2160@144 over DSC). On the rig: 48 frames/s idle at 2560x1440 variable,
  50 frames/s with HDR on; not yet looked at by eye.

- The hardware cursor is scaled with the frames in scaled modes: with HDR at 2560x1440 on a 4K monitor it was two thirds of
  its size (the "looks like" sizes had it too large). On the rig the Samsung's cursor came out at its size and on target.

- System sleep again with the 1 GiB BAR, HDR and audio: after the card's power loss the wake now sets the Resizable BAR
  sizes back (they came back at 256 MiB: both displays black), runs the VBIOS's asic_init, sets the display arbiter
  (watermarks, memory clock change control) back to the boot's (flickering lines on both displays), puts each display
  back into macOS's mode (a 144 Hz Lenovo relit at 60 Hz stayed black) and sets its audio up again. On the rig: both
  displays clean after the wake, with the memory clock held and free (HDR on), audio outputs back.

- Audio over DisplayPort, first steps (`rdna4-audio=1`, off by default): the boot display's audio is programmed as
  Linux does it, and the card's audio function is handed to Apple's AppleGFXHDA, which then lists the monitor as a
  sound output; each DisplayPort display gets its own, from its EDID. On the rig the Samsung Odyssey G70D and the
  Lenovo G25-10 appear in Sound settings, and Music plays through the Samsung (heard; the Lenovo not listened to).
  docs/audio-plan.md.

- HDR, first step (`rdna4-hdr=1`, off by default, needs `rdna4-vrr=1`): on a display whose EDID takes PQ the driver lists
  an HDR10 copy of every mode, which is what macOS needs to offer HDR, and switching HDR on sends the boot display (DP)
  the HDR static metadata (PQ) and, where the sink takes it, BT.2020 in a VSC SDP. The link stays 8 bits a component. On Tahoe 26.6.2 with the rig's Samsung Odyssey G70D,
  macOS reported HDR support, and the monitor's HDR Tone Mapping went active with HDR on and greyed out with it off; the
  picture looked normal. In a mode below a 4K monitor's size, HDR keeps the monitor on its 4K mode and scales the
  desktop up (as Windows does): the Samsung showed a real 2560x1440 HDR signal shrunk into its upper-left.
  The Lenovo (no HDR) got no copies. Display sleep and wake with HDR on passed; system sleep not
  run. Plan in docs/hdr-plan.md.

- Native Metal can copy a full shadowed video plane from its IOSurface to mip level zero with a compute dispatch.
  An offscreen RX 9070 XT test on Tahoe copied the 4K R16 and RG16 planes with two GPU dispatches, and every mip
  matched the CPU reference. Partial blits retained the previous path and preserved the surrounding pixels.

- Native Metal can sample large, shader-read-only Managed R16Unorm and RG16Unorm 2D textures at an implicit mip level.
  The whole chain fits in one GFX12 linear VRAM image. On an RX 9070 XT under Tahoe, a minified draw selected the expected
  levels from both planes and respected a two-level texture view. All levels of a decoded 4K frame matched the CPU reference.

- Native Metal generates mip levels directly in VRAM for large Managed R16Unorm and RG16Unorm 2D textures,
  keeping level 0 CPU-accessible. The host fallback walks rows directly. The reported working set includes
  cached host buffers, and Metal can release them and retry a refused allocation. The per-client host limit
  remains 1 GiB. The kext logs the first host allocation refusal for each client and resource immediately.
  Further refusals trigger at most one summary per second with the number of repeats since the previous report.
  The new bundle passed an on-card comparison against the CPU reference on an RX 9070 XT
  under Tahoe, including an odd-sized RG16 texture, texture views, blits and the small-texture host fallback.

- The primary DisplayPort framebuffer can offer EDID modes larger than the firmware console using a separate scanout
  surface and the boot pipe’s Linux DML table. This requires a single connected display. A second display at attach
  keeps the boot framebuffer on its console-sized surface. Host tests cover QHD and UHD plane programming and restoration of a
  stretched 1080p console. On Tahoe with an RX 9070 XT and a single Alienware AW2724DM, OpenCore supplied a 1920×1080
  console and Displays switched the desktop to 2560×1440 at 60 Hz (59.950 Hz measured). Bounding offline head mappings
  kept the 128 MiB compute pool at VRAM+128 MiB. SDMA passed its write and fill tests, and WindowServer used Metal.

- The boot framebuffer serves up to four EDID blocks over DisplayPort. On the maintainer's Samsung 4K display, macOS
  received the full 384-byte EDID, including the DisplayID extension.

- **AMD's firmware comes from a submodule**: `lib/linux-firmware` (upstream linux-firmware, pinned at the commit the firmware
  shipped so far came from, sparse: only the amdgpu files the driver embeds and AMD's licence) replaces the download in
  `tools/build/fetch-firmware.sh`, which now sets the submodule up. The Navi 48 firmware is byte for byte what it was; builds now
  also carry the Navi 44 set (RX 9060 XT) wherever that was missing.
- **amdgpu's code is no longer copied into the repository**: the GFX 12 clear-state tables are compiled from the `lib/linux`
  submodule; `tools/build/fetch-linux.sh` sets it up (sparse, one commit deep), and `make` says so when it is missing.
- **MetalFX's spatial upscaler works on the card, as AMD FSR 1**: MetalFX's own came back empty on our device, so games that ask
  for it got no upscaling. Quake II's Metal port with `r_metalfx 1` draws its view at half size and FSR brings it to full size, in 8-bit
  and in HDR colour.
- **MetalFX's temporal upscaler works on the card, as AMD FSR 3.1**: MetalFX's own ran nothing on our device. Its temporal scaler is
  now FSR 3.1's upscaler from AMD's FidelityFX SDK (v1.1.4, a submodule), its passes built into the driver bundle. Quake II's Metal port
  with `r_metalfx 2` draws at half size and gets a full-size, temporally anti-aliased picture, about 2.4 ms a frame at 3200x1800,
  in 8-bit and HDR colour; MetalQuake's MetalFX presets work too. RDNA4Gadget's Tweaks tab has a switch for it ("MetalFX upscaling:
  AMD FSR", on by default). Building it needs glslang and spirv-cross (Homebrew).
- **GFXOFF, opt-in (`rdna4-gfxoff=1`)**: the graphics block is powered down whenever it has been unused for 100 ms and
  woken for the next job; everything the power-down loses (every compute queue, the graphics ring, the gfx command
  processor's state) is set up again at each wake. About 3 W less while the screen is still or the displays sleep (15 W with
  the displays asleep on the test machine); `sysctl debug.rdna4_gfxoff` counts the cycles. A boot after a GFXOFF boot no
  longer skips the driver when the power firmware does not answer early.
- **The memory clock scales again under the displays**: the driver no longer holds it at its top level with one display or a
  4K one beside a smaller one, only while a second 4K-class display is lit. Idle power on the test machine (4K + 1080p): 47 -> about
  21 W. `rdna4-uclk=<MHz>` holds a minimum as before.
- **OpenGL games run further ahead of the card**: an OpenGL app may queue up to 32 command buffers while it holds under 3000 driver
  buffers (4 before). OpenMW at Seyda Neen: 21 -> 25 fps; a dozen cell loads in a row with no allocation failures.
- **Command buffers report GPU start and end times** (`GPUStartTime`, `GPUEndTime`), so games' own frame timings work.
- **Fan Control** in RDNA4Gadget's new Fans tab: Auto (the card's own) or a custom five-point curve, zero RPM and its stop
  temperature, within the card's limits, through the SMU's OverDrive table as Linux's amdgpu sets it. The package's root job
  `org.rdna4.fan` applies the settings at once and at every boot, without a password; each Apply is one change on the card.
- **Super Resolution (AMD FSR 1)**: games that draw below the screen's resolution are upscaled on the card with FSR 1 and sharpened,
  instead of stretched; a render scale (Ultra Quality 77 % to Performance 50 %) makes games draw fewer pixels for more frames. Off by
  default: RDNA4Gadget's Tweaks tab.
- **Anti-Lag**: keeps a game's CPU at most one frame ahead of the card (Tweaks tab). Anti-Lag 2 for Vulkan games that build it in, through
  Mesa's Anti-Lag layer, which the package now installs.
- **Faster page-table updates when apps allocate memory**: a changed page of an app's sparse page tables is staged through the
  write-combined mapping (PR 26 by cosminolaru-collab). In the PR's Quick Look test, the driver's lock was held 84 µs instead of 855 µs
  per allocation.
- **Apps no longer fail now and then at the end of a frame**: the last draw's own fence could show 2 µs after the batch's, and the command
  buffer failed with "the last stream's fence reads 0" (MetalGraphicsPlayground's MSAA sample, about one drain in a thousand).
- **Cube and array textures with mip levels, layered render passes**: every level of a cube or 2D array is kept (only level 0 was),
  drawn into a face and level at a time, sampled at an explicit LOD and counted by `get_num_mip_levels`; mipmapped depth cubes as
  attachments; a vertex shader's `[[render_target_array_index]]` draws into that layer (all six cube faces went into the first). With these
  MetalGraphicsPlayground's image-based lighting works: all twelve of its samples now draw.
- **More Metal shaders translate**: depth sampling with a sampler declared in the shader, `reverse_bits`, a cube texture's size and
  mip count, and depth reads without a sampler; RG32Float and R32Sint textures; a pipeline with no format at a colour attachment the
  pass has draws without writing it there, as Metal does (it was refused: MetalQuake's 5000 refused draws a run). Four of
  MetalGraphicsPlayground's samples that were black now draw (shadow mapping, IZB shadows, the scene graph, post-processing's lighting).
- **3D apps much faster: render targets in VRAM, clears on the card**: MetalQuake at 4K went from about 18 to about 110 fps. Private
  render targets were in host memory and drawn over PCIe; clear colours no 32-bit fill makes (16-bit float targets) were cleared by the
  CPU every frame with the card idle.
- **Apps that use multisampling no longer hang the GPU**: a view of a multisampled texture had address 0, so a shader reading
  through it faulted and its draw hung the graphics ring (Chess, within a few launches; issue 23).
- **Closing an app holds the driver's lock for less time**: its page-table changes are published once instead of once per
  buffer (PR 25 by cosminolaru-collab). In the PR's host test, 562 buffers took 18 page copies instead of 562.
- **GPU sensors where macOS tools look**: temperature, hotspot, power, fan, clocks, load and VRAM in the accelerator's
  `PerformanceStatistics` (AMD Power Gadget shows the card's temperature and power with no change to it).
- **RDNA4Gadget**: a menu bar app for the card's readings, driver updates (a notification when a release is out), install and
  removal (`make gadget`). The installer puts `RDNA4Gadget.app` in /Applications (a choice of its own, on by default).
- **Resizable BAR**: works with OpenCore's `ResizeAppleGpuBars` at 10 (a 1 GiB VRAM BAR for macOS). macOS gives a larger BAR no
  address, which left no desktop; `efi.sh` now sets 10 when it is -1 or above 10, and the driver's log says what to change.
- **Settings that last**: the `rdna4-settings` NVRAM variable (`debug.rdna4_settings`) for six options, turned off after a boot
  that does not last.
- **OpenMW about 15 -> 24 fps**: GL command buffers end off the work queue, Apple's `fixIndexBuffer` jobs run on the CPU, GL's
  flush commits no longer wait for the work queue (at most 4 behind), buffer copies run on the graphics ring.
- **Vulkan apps survive a system sleep**: RADV sessions are kept with the rest of the runtime (their page tables and buffers are
  in the saved VRAM); each gets its address space back at the wake, and its calls during the sleep wait for the wake instead of
  failing (a refused submit froze vkcube). The VRAM saved at sleep goes to host memory in 64 MiB pieces: one 542 MiB buffer
  could not be had, and the wake then dropped every client, WindowServer's included.
- **OpenMW's shader water works**: GL programs are compiled with their pipeline's stage data, as Metal's own requests are; the GL
  state sent in its place was read as an offset and crashed Metal's compiler service. Identical render pipelines are now reused:
  Apple's GL renderer asked for its blits thousands of times, until allocations failed and it aborted.
- **GL apps run their compute work on the graphics ring**: Apple's renderer runs a kernel per draw, and each was a round trip through
  the kext. OpenMW draws about twice as much (57k to 110k draws in 5 s). A dispatch on the ring waits for its kernel
  (`CS_PARTIAL_FLUSH`). `RDNA4_RINGDISPATCH=0` turns it off for a process.
- **OpenMW no longer hangs the GPU**: in about one launch in three its displays froze until a restart. A fragment shader whose wave
  had all its pixels discarded could export `done` twice, an illegal instruction that stops the wave for good. Every discard now
  comes before the shader's one final export.
- **No more black boxes in OpenMW's menus**: the pool of freed buffers is limited to 1024. Without a limit on their number it could use
  up the app's kext buffers, and new textures were refused.
- **OpenMW runs about half again as fast** (about 10 to 15 fps at one spot in Seyda Neen): a GL app's draws into one target now
  overlap on the card. Each used to wait for everything before it and flush the colour and depth caches behind it; now the end of
  the run flushes them. Apple's per-draw index job stays inside the run when its memory is none the run has used, and finding a
  draw's registers no longer walks its stream 60 times. `RDNA4_OVERLAP=0` turns the overlap off for a process.
- **No accelerator without what it needs**: a boot whose compute runtime does not come up (`rdna4-compute` below 6, a kext built without
  firmware, a failed bring-up, or the recovery boot after one that died)
  or without the Metal driver bundle (the macOS installer, Recovery) now stays on the plain framebuffers and says why in the log.
  WindowServer used to be sent to a device it could not open.
- **A GPU hang's log says who and where**: each stuck shader wave's line names its process, and each pipeline's first draw logs its
  code addresses, so a stuck program counter maps to a shader. The diagnostic boot-arg `rdna4-ih=1` also logs the address of a real GPU
  page fault. It is for diagnosis only: with it, a faulted compute job ends by timeout instead of being stopped early.
- **No more Metal aborts from precompiled archives**: Metal asserts when it loads a file-backed binary archive on a device with no target
  architecture, which crashed `iconservicesagent` and the Dock's extra on Tahoe 26.7.3. The driver now returns an error for such an
  archive and RenderBox carries on without it. From cosminolaru-collab's patch in issue 23.
- **The "looks like" sizes are back on the native desktop**: Displays offers 2048x1152 to 3360x1890 on a 4K display again. macOS draws in
  twice that size, the card scales each frame down to the display's largest mode, and the framebuffer's memory for such a mode is host
  memory (up to 97 MiB, wired from the first scaled switch to the next boot), as VRAM's CPU-visible part has no room for it. The pointer
  lands in the right place but is drawn at its unscaled size. `rdna4-pvscaled=0` turns these modes off.
- **A script for the OpenCore side of the install** (`tools/package/efi.sh`): `check`, `install` and `remove`. It backs up
  `config.plist` and the kext, adds the kext after Lilu, turns off drivers that claim the card, cleans old boot-args, lists
  `boot-args` under `NVRAM → Delete`, and `remove` restores the backup byte for byte. Tested against sample configs, not yet on a real EFI.
- **Licences**: the kext and driver bundle now carry the licence texts of what they contain (Lilu, MacKernelSDK, amdgpu, Mesa, LLVM,
  Navi48-MacOS); earlier releases carried only AMD's firmware licence. The README has the OpenCore settings in one table.

## 0.4.0 (2026-11-22)

**In short** (all on the RX 9070 XT, macOS Tahoe 26.6.2; the sections below and the commits have the details)
- **The native desktop is the default**: WindowServer composes on the driver's own Metal device, through the driver's own
  accelerator (an `IOGraphicsAccelerator2` derived at run time), its display pipes and a hardware cursor on both displays; not
  Apple's paravirtual GPU any more (`rdna4-accel=0 rdna4-pvgpu=1` brings that back). No boot-args are needed: the options the
  accelerated desktop needs are built in (`src/trial.cpp`). Updating from 0.3.3: README, "Updating from 0.3.3".
- **OpenGL on the native device** (Apple's GL-on-Metal renderer, `rdna4-accelgl`, on by default): kitty, Sublime Text, Mixxx.
- **Apps and games on the native device**: Safari and Chrome (WebGL), Maps, iTerm2/Metalterm, App Store and Finder icons, System
  Settings' Displays pane, the Dock and Liquid Glass; vkQuake through MoltenVK (argument buffers); MetalQuake and Quake II
  (BeauBender's `ref_metal`) with ray-traced shadows and effects (instance acceleration structures, ray queries in shaders, up to
  128 textures through handles); Daggerfall Unity and OpenMW (shadow maps, depth-only passes, several colour attachments, BC
  textures, depth views); plugin windows in Logic, Ableton Live 12 (Waves) and Cubase 11 (older AIR forms the translator now reads).
- **Vulkan**: RADV in windows on the accelerated desktop (`VK_EXT_metal_surface`), three RADV clients at a time.
- **One installer**: `AMDRadeonRDNA4-0.4.0.pkg` installs one driver bundle, `AMDRadeonRDNA4MTLDriver.bundle` (the Metal driver,
  `librdna4`, RADV, the shader translator and the helpers inside), its daemons and `rdna4-run`; it replaces 0.3's scripts.
- **System sleep on the native desktop**: both displays and the session come back (the runtime's clients and their VRAM kept
  across the sleep), about 30 s from Sleep to S3.
- **Navi 44 (RX 9060 XT)**: matched and given its firmware set; not run on a card.

**Navi 44 (RX 9060 XT), a first step: not run on a card**
- One kext for both chips: it carries the Navi 48 firmware set and the Navi 44 one (PSP 14.0.2, SMU 14.0.2, SDMA 7.0.0, GC 12.0.0),
  each when its files are in `firmware/amdgpu/`, and takes the set of the GC version the card's IP discovery table gives
  (`src/fwset.hpp`), as amdgpu names its files. `tools/build/fetch-firmware.sh` fetches both.
- The card is matched (`1002:7590`) and named, and a code object built for gfx1200 is taken as one built for gfx1201 is: LLVM 23
  gives every kernel in `src/shaders/` the same code for both.
- Host test (`make test`): the Navi 44 set goes through the firmware parsers (its sOS package has 9 parts, no RAS driver and no RL,
  where Navi 48's has 11; the same 19 images for the RLC autoload). The IP versions are from an RX 9060 XT 16 GB under Linux.
- On an RX 9060 XT under Linux (Gigabyte, 2026-11-21): `make test ROM=` passes on its VBIOS and IP discovery table (two DisplayPort
  paths and one HDMI); the IP register bases and `GB_ADDR_CONFIG` are the RX 9070 XT's, and 36 of the 37 GC registers of
  `src/linuxref.hpp` read the same; `tools/linux/linux-replay/run.sh` draws the kext's triangle through amdgpu, 8192 px in all
  seven variants, and the G4 colour triangle (`REPLAY_DRAW=col`) is right there too: 8192 px, every channel within 0.50 of the
  barycentric colour, centroid `0xff555654`, the RX 9070 XT's figures.
- The emulator can be an RX 9060 XT (`chip=navi44`) and can refuse a blob that is not from the chip's firmware set (`fwdir=`),
  `docs/emu-linux.md`. Emulated boots 1, 3 and 8 with that card's VBIOS give the RX 9070 XT's rows.
- The emulator draws the colour triangle (the attribute-ring path: `buffer_store_b128`, `ds_param_load`, `v_interp`) and its SMU's
  activity and power follow the model's state, so `gfx-col`, `gfx-app-tricol` and `post-idle` are no longer FAIL by construction:
  boots 3 and 8 have no FAIL row. Written from Mesa and `docs/g4-colour.md`, not from a card (`docs/emu-linux.md`).
- `tools/linux/linux-capture.sh` must not be run on an RX 9060 XT: the machine froze on its register sweep, and again when the
  same list was read one register at a time, at the read of `ODM_MEM_PWR_CTRL2` (`docs/emu-linux.md`).
- Not looked at: the display paths of a Navi 44 board driven on a card (the second display's sequences are the RX 9070 XT's), power
  management, the paravirtual GPU on two shader engines.

**Native Metal (spike, `docs/native-metal-spike.md`)**
- Apps, not only root: `rdna4-client-policy=local` lets the logged-in user open the kext's runtime client, only in a GPU address
  space of its own and only with what a graphics client needs (no display, sensors, sleep test or quiesce). Card (Tahoe 26.6.2,
  2026-11-19): the native device's compute, render and ray-query checks pass as a normal user; `rdna4-run sensors` is refused.
- Libraries from Metal source on the native device: Metal's own compiler makes them, and the device translates their AIR. Card
  (2026-11-19): `mtlprobe nativesrc` compiles a kernel from source and runs it, all right.
- On the screen: an app's window drawn by the native device through `CAMetalLayer`. The kext maps an app's own memory (its
  IOSurfaces, `newBufferWithBytesNoCopy:`) into its GPU address space (`rdna4_import_host`). Card (2026-11-19): `mtlprobe
  nativewin` draws a window at 60 frames a second, composited by WindowServer beside the rest of the desktop.
- 3D on the native device: depth buffers and the depth test, textures and samplers in shaders, indexed and instanced draws.
  Card (2026-11-19): `mtlprobe nativespin` shows nine lit, textured, depth-tested cubes in a window at 1920x1200 and 60 frames
  a second.
- A real queue on the native device: `commit` returns at once, command buffers complete in order on a work thread, draws go out
  without waiting for each other, and a blit encoder. Card (2026-11-19): four command buffers in flight complete in order and right,
  1000 draws in one command buffer at 64 us each, `nativespin` still at 60 frames a second.
- WindowServer on the native device (`rdna4-nativews=3`, Tahoe): both displays' menu bars show the app's menus; command buffers
  run in enqueue order (no more flashing or stale parts of windows); no more logouts to the login window (a texture leak and
  shaders that did not translate aborted WindowServer); about 3.5x the frames a second while windows move (draws written in
  place, a draw's own target copied on the card). Card (2026-11-20): 11 apps open, windows moved on both displays, no crash.
- Native WindowServer: no more torn frames while a window moves (a command buffer counts as scheduled once its draws are done);
  draws that read their own target copy only the rows they cover (the translator records the textures a shader uses and a
  matrix-times-attribute vertex position), and the wallpaper's video frame is no longer copied on the CPU every frame.
- Native WindowServer: a moving window's display at about 59 frames a second, not 30: IOSurface imports kept and shared between the
  textures made of them every frame, and freed host memory reused (each import, allocation and free was a kext call of about 1 ms).
- Native WindowServer: render-pass clears filled on the card in order with the draws, not by the CPU after waiting for all of them.
- Native WindowServer, `rdna4-nativeheld=1` (off by default): the displays' frames drawn in VRAM and presented from there (new runtime
  call `PresentSource`, WindowServer only); with many apps open a moving window's display 74 % -> 98 % of frames on time.
- Smoother cursor and frame pacing: a client's wait for its gfx fence no longer holds the runtime's lock while it polls, and the
  paravirtual host keeps moving the cursor and raising VBL events while it waits for the card (VBLs 2 ms or more late 15 -> 1 in 5 s).
- Native WindowServer: its main thread no longer waits for the card to finish each frame (a command buffer is scheduled once its draws
  are on the ring; 128 draw slots; the runtime takes 128 gfx submissions in flight), and its draws go onto the ring 32 at a time in one
  submit, not one kext call each.
- Native Metal for apps: `debug.rdna4_nativeapps` / `rdna4-nativeapps` name processes that get the native device besides WindowServer
  (Safari runs on it); sandboxed apps reach the runtime through the paravirtual accelerator; WebKit's GPU process gets Apple's Metal
  plug-in again (it had none since the native desktop: the plug-in name is now answered per process).
- Stencil and multisampling on the native device (ported from the paravirtual host): Depth32Float_Stencil8 and Stencil8
  attachments, front and back stencil states and references, depth and stencil clears as fills on the card, 2x and 4x colour and
  depth-stencil textures drawn with all their samples and resolved on the card (sRGB in linear light). Card (2026-11-20): `mtlprobe
  nativestencil` passes stencil, depth and resolve at 1x and 4x; Maps runs on the native device (`Safari,Maps`), its map, labels and
  pins as on Apple's paravirtual path.
- The paravirtual host opens the runtime from its tick (from a draw, IOLog ran the timer thread's stack out: a double fault).
- System sleep on the native desktop keeps the session: the runtime's clients, buffers, programs and page tables are kept, their
  VRAM copied to host memory before the card loses its power and back after the wake; calls during the sleep wait instead of
  failing. Before, WindowServer aborted at every sleep (the login window came back). `rdna4-sleepkeep=0` discards as before.
  Card (Tahoe 26.6.2, 2026-11-22): 19 clients, 325 MiB saved in 90 ms and restored in 37 ms, WindowServer and the session kept
  through two sleeps. Vulkan apps (`N48N`) still lose their session.
- System sleep on the native desktop in about 30 s, not two minutes: the framebuffers hidden from WindowServer are marked up for it
  in their IOGraphics controller, which otherwise held back the sleep's notification (WindowServer's 30 s ack, then a 90 s
  IOGraphics wait). Card (2026-11-22): S3 0.8 s after the runtime's quiesce; the 30 s left is `wifip2pd`'s own timeout.
- README: what to remove from the boot-args when updating from 0.3.3.
- The display pipes take WindowServer's frames while a display sleeps (dropped; the family answered "offline" to each, about 1.4
  failed submissions a second).
- After a sleep, a main display at another mode than the boot one (2560x1440) comes back, and so does the second one.
- `rdna4-pvgl` is off by default: OpenGL runs on the native accelerator (`rdna4-accelgl`); `rdna4-pvgl=1` for the paravirtual GPU.

## 0.3.3 (2026-11-19)

**Metal (`make PVGPU=1`)**
- Sublime Text draws (through OpenGL on Metal, `AppleMetalOpenGLRenderer`). Its window stayed black: its draws read
  their data from GL buffer textures, Metal texture buffers of 24576 RGBA32Float texels, wider than a T# holds (16384),
  and were refused. Such a row is now given as rows of 16384 texels, which the translator's texture-buffer reads index
  (x % 16384, x / 16384). Then its text came out as solid blocks: it blends subpixel text with dual-source blending
  (`Source1Color`), and the shader's second output (`[[color(0), index(1)]]`) replaced its colour. Both now go to the
  dual-source export targets, swizzled across lanes as gfx11+ wants (Mesa's), with the registers RADV sets for it
  (`SPI_SHADER_COL_FORMAT` and `CB_SHADER_MASK` for both, `DISABLE_DUAL_QUAD`, no SX blend optimisation). Without the
  second source's channels in `CB_SHADER_MASK`, every pixel at an even x was blended twice, the second time with its
  neighbour's values: subpixel text on a 1x display (the Lenovo) looked coarse, in Sublime Text and elsewhere.
  `mtlprobe dualsrc` checks every pixel of a dual-source draw. Card (Tahoe 26.6.2, 2026-11-19): Sublime Text readable,
  `mtlprobe dualsrc` and `mtlprobe all` pass.
- `debug.rdna4_pvframeport` plus 256: `debug.rdna4_pvframe` grabs the frame at full size (to look at single pixels).

## 0.3.2 (2026-11-19)

**Metal (`make PVGPU=1`)**
- RGBA8 IOSurfaces as colour attachments (only BGRA8 ones before): WindowServer renders an inactive window's material into
  one, and Safari's Downloads popover with another app in front kept an empty background, its text drawn over itself.
  Card (Tahoe 26.6.2, 2026-11-18): the popover's background stays.
- Viewports in fractions of a pixel set exactly (to 1/256 pixel), no longer rounded to whole pixels (up to half a pixel off):
  vkQuake through MoltenVK draws thousands of them. Card (2026-11-19): 7890 in a timedemo, 43.4 fps as before.
- A draw that samples a texture an earlier draw in the same batch drew into waits for it first (an idle barrier, the
  shader caches dropped): Tahoe's glass reads the display's frame around the pointer just after drawing into it, and
  read pixels from before those draws, blocks of old screen content flickering in Safari's tab bar while the pointer
  moved near it. Card (2026-11-18): the blocks are gone; about 660 draws a second take the barrier, vkQuake's timedemo
  unchanged (41.7-43.9 fps). The edges of a box around the pointer that were left went with the hardware cursor
  (below).

**Cursor**
- A hardware cursor for the paravirtual displays (on in `PVGPU=1` builds, `rdna4-pvcursor=0` turns it off): WindowServer's pointer
  image goes onto each display's cursor plane, and WindowServer stops redrawing the rectangle around the pointer as it
  moves (the lines along a box around the pointer over Tahoe's glass in Safari). HiDPI displays too: the host announces
  a 128-pixel cursor and crops each image to what it covers, as DCN 4.01's plane holds 64x64. Card (2026-11-19):
  WindowServer reports a hardware cursor, with a HiDPI and a 1x display, and moving the pointer no longer makes it
  redraw (about 15 frames in 5 s instead of about 250); one arrow on each display, and the box in Safari is gone.

**Native Metal (spike, `docs/native-metal-spike.md`)**
- First step towards our own Metal driver beside the paravirtual one (needed for ray tracing, which the paravirtual route
  cannot carry). `sudo sysctl debug.rdna4_nativemtl=1` publishes an `IOAccelerator` service
  naming our bundle (`tools/metal/native/`, installed into `/Library/GPUBundles`), and Metal loads it: its device class
  only has to be a `_MTLDevice`, not speak Apple's private accelerator protocol. The device exists only in processes
  started with `RDNA4_NATIVE_MTL=1`. Card (Tahoe 26.6.2, 2026-11-19): `mtlprobe devices` lists it beside the paravirtual
  device.
- The native device computes: buffers, metallib libraries, compute pipelines (the AIR translator in file mode) and command
  buffers run through the kext's runtime client (root only for now). Card (2026-11-19): `mtlprobe native` runs two
  dispatches (an add, then a scale by a `setBytes` constant) over 1000 floats, all right.
- The native device renders: 2D RGBA8 / BGRA8 textures, render pipelines (vertex and fragment functions through the
  translator) and render passes whose draws go to the card as the device's own gfx IBs, built as the paravirtual host
  builds its draws. Card (2026-11-19): `mtlprobe native` draws the kext's colour triangle into a cleared texture,
  8192 pixels, colours within half a step.
- Ray tracing on the native device: acceleration structures of triangles (a BVH the CPU builds, in a format of the
  device's own) and ray queries in kernels (`intersector<triangle_data>`), which the translator turns into a stackless
  traversal it links in (`tools/metal/m3/rtlib.c`). The paravirtual GPU has no way to build them. Card (2026-11-19):
  1024 rays against 300 triangles, every hit the same as the CPU's.

## 0.3.1 (2026-11-18)

**Cards**
- The RX 9070 GRE (device 0x7550, PCI revision 0xC2) is told apart: System Report and ioreg name it "AMD Radeon RX
  9070 GRE", and the fake paravirtual GPU reports its 48 compute units (`src/sku.hpp`). It is the same Navi 48 with
  12 GB on a 192-bit bus; the VRAM size, shader engines, display paths and the compute pool's place are read from the
  card, and a second-display plan whose link the VBIOS does not have is refused. The revision is from a driver
  database's hardware IDs, not from a card: not run on one yet.

**Metal (`make PVGPU=1`)**
- Vulkan games through MoltenVK (vkQuake). MoltenVK aborted at start: it makes a Metal argument encoder, which Apple's
  x86 paravirtual Metal driver does not have (`newIndirectArgumentEncoderWithLayout:` calls `abort()`), and Metal
  reports argument buffers on every device. `userspace/moltenvk/install.sh` sets `MVK_CONFIG_USE_METAL_ARGUMENT_BUFFERS=0`
  in the login session (a LaunchAgent), so apps started from the Finder have it. What its shaders and draws needed:
  - buffers 28-30 (MoltenVK's push constants at 28, its vertex buffers from 30 down), past the stage tables;
  - local arrays indexed at run time made into selects (a matrix's column, padded float3s), also in compute kernels,
    which are refused if they still need scratch; threadgroup variables' initial values dropped;
  - `[[sample_id]]` read as 0, `[[sample_mask]]` 0 discarding the pixel, `get_sample_position` the pixel's centre,
    integer `texture2d_ms` reads; the layer a vertex shader writes dropped (MoltenVK's layered blit);
  - viewports in fractions of a pixel rounded to whole ones, draw 0x005's primitive type read as 16 bits (vkQuake's
    carry 0x0004 or 0x010a above it);
  - depth textures (`Depth32Float`, `Depth32Float_Stencil8`) sampled from the card's depth buffer, which is kept by
    the texture a pass's view is of, and made with the pass's clear when no draw has used it yet;
  - its world: compute kernels with up to 31 buffers (8 before) and with arrays of textures (with the first
    descriptor's address in their place, the lightmap kernel hung the compute queue), texture atomics (the depth
    pyramid), texture-buffer reads; indirect indexed draws (0x011), their arguments read once the culling kernels
    that write them are done; resolves set at a pass's end (`setColorStoreAction`, how MoltenVK ends its passes),
    RGB10A2 samples resolved in their own format.
  Card (Tahoe 26.6.2, 2026-11-18): vkQuake started from the Finder plays, its world in the right colours; no draw
  left unrun but the culled ones. Not measured: its frame rate (each indirect draw waits for the card; the depth
  pyramid takes about 22 ms). Failed libraries are now kept in `/var/db/rdna4-air2amdgpu/failed` for translating
  them again by hand.
- Faster 3D: vkQuake's `timedemo demo1` at 4K, 30.0 frames a second with vsync and 41.8 without, now 43.7 and 43.5.
  An indirect draw waits for the card only when a pending dispatch writes its arguments (it waited at each: 2200 of
  the host's 2700 waits in 5 s); clears of buffers on the card (depth, multisampled colour) are drawn by the colour
  block as one linear R32Uint image between idle barriers, not filled by CP DMA (681 ms of each 5 s on the card, now
  211 ms; 37-39 frames a second for 41 with only this changed); the waits for a kernel poll for 20 ms before they
  sleep (2 ms before; 42.0 for 43.5). Left: the depth-pyramid kernel takes 8 ms a frame on the card (its mip
  textures are in the Mac's memory).
- A shadow of an IOSurface kept on the card is refreshed from the card copy, not from its memory (it had the pixels
  from before the draws). Safari's hovered tab still flickers (vertical lines).
- The blend colour on BGRA8 targets: drawn with the colour block's channel swap (`COMP_SWAP ALT`, how the host draws
  them in place and held since 2026-10), green took the alpha blend constant; no order of the `CB_BLEND_*` registers
  fixes it (green and alpha both read alpha's). A draw whose colour factors use the blend colour, with green and alpha
  differing, is now staged and swapped by the CPU. Card (Tahoe 26.6.2, 2026-11-17): `mtlprobe blendx` 0 of 16 channels
  off (2 before), `mtlprobe all` passes.
- RG16Uint render targets (WindowServer's `brim_init_lpf` and `brim_jump_lpf` at 4K, about 7000 draws not run in a
  session with a full-screen game before): 16_16 UINT, its clears as two 16-bit halves.

## 0.3.0 (2026-11-17)

**Displays**
- The display microcontroller can run the kext's own firmware (`rdna4-dmubload=1`): the first part of lighting the
  displays when nothing set them up (after a power loss, what system sleep waits for). After the PSP stage the PSP
  loads linux-firmware's `dcn_4_0_1_dmcub.bin` (0x0a005000), the GOP's firmware is stopped and the controller started
  on the new one with its windows in the compute pool, as amdgpu does at load (`src/dmubload.cpp`).
  `tools/gen/pipegen/dmubgen.sh` runs Linux's own DMUB code on the host and `make test` holds the kext's 101 register
  steps against it. The kext finds the command inbox from `DMCUB_INBOX1_BASE_ADDRESS` in whichever region holds it
  (the GOP's firmware: REGION4; Linux's: window 4); with REGION4 alone the new firmware read empty commands. With the
  boot-arg the firmware's trace is logged after each command. Card (Tahoe 26.6.2, 2026-11-14): the firmware comes up
  in 6 ms, the second display's mode switches go through it (1680x1050 measured 59.885 Hz, 1080p 60.003 Hz).
- The display hardware started from nothing, as Linux's dcn401_init_hw does it (`rdna4-dcninit=1`, a test on a warm
  card): the second part of lighting the displays when nothing set them up. `tools/gen/pipegen/run.sh <linux> init`
  runs Linux's own code on hardware with nothing running (all pipes and DIGs off) and records 168 steps
  (`src/dcn_init_linux.inc`: DCCG stream clocks off, the link encoders' AUX, plane power gating, every pipe blanked
  and gated, the DSCs, clock gating, the HPO block, the watermark sets as copies, the CRB). The test takes the
  GOP's DisplayPort boot display down (its link, then its timing generator as `optc401_disable_crtc` stops one),
  runs them, and lights pipe 0 again from a new Linux-generated table (`pipe2_linux_p0_dp1_uhd.inc`) with the
  kext's own link training; the second display then lights next to it as on every boot. The scanout address is
  computed (the MM hub's VRAM base plus the console's offset, as amdgpu addresses a buffer; the test requires it to
  equal the GOP's), and a pipe lit with nothing beside it leaves its VM aperture as the hardware has it, as amdgpu
  does on a discrete card (the second pipes go on copying it from the lit pipe). Still from the GOP: the clocks it starts
  from. Card (Tahoe 26.6.2, 2026-11-15): the Samsung down and back in 0.35 s, its link trained in
  one attempt (4 lanes HBR2), 60.001 Hz; the HDMI display lit after it at 60.002 Hz; desktop up. With the computed
  address and no aperture copies (2026-11-15, two boots): the same, 60.001 and 59.998 Hz.
- The test also stops the DCHUB global timer and starts it again as after a power loss: nothing else would, since
  Linux only reads it on DCN 4 (and requires it running) and the VBIOS's asic_init touches no display register (it
  waits for the PSP and the SMU). Its divider follows DC's rule from the VBIOS's display reference clock (`dce_info`,
  100 MHz: 2, a 50 MHz hub clock), set as `dcn10_hubbub_global_timer_enable` sets it. The kext's list of VBIOS data
  tables was one off from `dce_info` on (unused until now). Card (2026-11-15): the GOP's 0x00001002 stopped and
  started again as 0x00001002, the Samsung lit again at 59.996 Hz, the HDMI display at 60.004 Hz.
- The test now runs in a cold start's order: once the kext's DMUB firmware runs and the display clocks are raised
  (when the SMU is up, `deviceSmuReady`), where it ran before both on the GOP's firmware and clocks. The extra
  displays are lit by then: each is put to sleep by its table, its timing generator stopped as Linux stops one
  (pipegen records `optc401_disable_crtc` for all four OTGs now), an HDMI one's link then taken off as Linux's
  warm-card init does (`dce110_power_down`: the transmitter disable; the DIG back end as `releaseBootPipe` takes it),
  and after the boot display each is lit again by its own plan. The order matters: an HDMI timing generator runs on
  its link's clock and does not stop with the transmitter off. Card (2026-11-15): the Samsung lit again at
  59.996 Hz on the kext's DMUB firmware and clocks, the HDMI display at 59.998 Hz; no step timed out.
- A DisplayPort boot display's EDID blocks past the first extension are read (the E-DDC segment pointer first, as
  Linux's `drm_do_probe_ddc_edid` writes it) and logged with their DisplayID timings (Type I and VII, as Linux reads
  them); macOS's EDID and the modes stay the first two blocks. Card (2026-11-15): the Samsung's block 2 is DisplayID
  with 3840x2160@120 and @144, 2560x1440@144 (604.25 MHz) and 1920x1080@144. The same boot, the Lenovo through a
  passive DP-to-HDMI cable (DP++ type 1, 165 MHz) on the second DisplayPort connector: lit from its HDMI table,
  taken down and lit again by the cold-start test.
- A DisplayPort boot display takes modes above the pixel clock it booted with, up to what its trained link carries
  at 8 bpc and the DISPCLK the kext holds (650 MHz), with its DisplayID timings in the mode table; the stream is
  retimed on the link as it is (not retrained), above the boot clock only once the kext's clocks are raised.
  `rdna4-pvfast=1` gives the paravirtual displays the fastest refresh of each size for the boot display (macOS
  picks a size there, not a refresh). Card (2026-11-15, the Samsung booted by the GOP at 3840x2160@30, 297 MHz):
  2560x1440@120 (497.75 MHz) measured 120.003 Hz, then 3840x2160@60 (533.25 MHz) measured 59.994 Hz.
- System sleep is on by default (2026-11-15): `rdna4-syssleep=0` turns it off (macOS then refuses it, as before);
  off in VM test builds. It ran on the card with one and with two displays, the desktop back each time
  (`RDNA4Device::systemSleepWanted`, read by the device's sleep notifiers and the plugin's power routes).
- System sleep (`rdna4-syssleep=1`, roadmap item 5, stage 1): IONDRVFramebuffer refuses it for any framebuffer on
  IOBootNDRV, which ours always are (its `initForPM` sets `kIOPMPreventSystemSleep` in the power states it registers;
  IONDRVSupport of Tahoe 26.6.2, disassembled). The kext routes `IOService::registerPowerDriver` and takes that flag
  out for its own framebuffers, and logs the power calls they get. Card (2026-11-15): the machine sleeps (Sleep from
  the Apple menu, then 30 s without input) and wakes on a key; after the wake the card reads 0xffffffff, a
  framebuffer's wake times out after 45 s and the displays stay dark: bringing the card back is stage 2.
  Stage 2: the card's PCI state is logged at sleep and wake (it wakes at its power-on defaults, then answers unposted
  once macOS has restored its config space); without `rdna4-pm` (which stalls the sleep) the runtime is quiesced at
  the sleep notice and brought up again once the card's PCI device has powered on, the PSP, SMU, DMUB and clocks
  from nothing, and the cold start relights the displays from the GOP's state kept at boot. After a power loss the
  DisplayPort pads are out of AUX mode: the cold start puts them back, as Linux does for every AUX transfer. Card
  (2026-11-15): after a real sleep both displays lit again (DP trained at the first attempt, 60.002 Hz; HDMI on);
  VRAM does not survive the sleep; the desktop stays black: the paravirtual GPU's host still holds the runtime's old
  objects.
- The desktop back after a real system sleep (`rdna4-syssleep=1`): at the sleep request, while the card still takes
  submissions, the paravirtual GPU's host writes back what lives only in VRAM (held render targets, the surfaces kept on
  the card), then gives back everything it holds of the runtime and forgets the work in flight; it opens the runtime
  again once the wake has rebuilt it (`rtGeneration`). Card-verified 2026-11-15: the desktop comes back as it was on both
  displays (without the write-back, the DP display kept a black overlay until things were drawn again). The wake still
  takes about 95 s before the desktop shows (IONDRVFramebuffer's 45 s waits).
- Sleep and wake without IOGraphics' timeouts (`rdna4-syssleep=1`, IOGraphicsFamily routes in `src/plugin.cpp`,
  Tahoe 26.6.2 offsets, card-verified 2026-11-15): the wake shows the desktop within seconds instead of about 95 s, and
  the sleep no longer waits 90 s before the system powers down. Found with a trace of IOFramebuffer's power path:
  - On a board that names the GPU `VGA` (this one since the rebuild) IONDRVSupport's expander wraps our head nubs again,
    so six framebuffers shared three `IOFBDependentIndex` slots, and the controller's table, walked as a list that ends
    at the first empty slot, left some framebuffers without their power changes: a 45 s timeout each, at boot, sleep
    and wake. Each of our framebuffers now opens into its controller's first free slot, and one whose open fails leaves
    the table again.
  - The controller's state is cached, and a framebuffer without a WindowServer port (ours, hidden behind the
    paravirtual displays) never marked it: the sleep waited for a server that looked on (`gIOGNotifyTO`, 90 s). The
    controller is now marked after each notification, and our framebuffers' "not up for WindowServer" bits cleared.
  - In a dark wake (a key press wakes this board through GPE 8) the card powers on before
    `kIOMessageSystemWillPowerOn`: the card is now known to have lost its power when its PCI device powers on, so the
    displays are lit again.
  - A dark wake deadlocked WindowServer on the paravirtual framebuffer (`_extEntry` waiting for it to be on) until the
    watchdog panicked; it is now let through, and given its wake (`handleEvent(4)`) so its display pipe takes frames
    again ("Fallback GPU Display Pipe transaction submission failed" before).
  - The paravirtual framebuffer joined the power tree without power states, so its display could never sleep and
    WindowServer held back its answer to every system sleep for 30 s ("WindowServer timed out(30000 ms)"). It is now
    given the two states a framebuffer has, acknowledged at once (with IOFramebuffer's power work, one of two
    paravirtual framebuffers waited 45 s at each change); the system then sleeps about 2 s after macOS's own 30 s
    display-off step.
  - A second DisplayPort display after the wake: a power loss leaves its DDC pads in I2C mode, so no AUX transaction
    got a reply and its link did not train; set to AUX mode before it is lit again, as the boot display's.
  Card-verified 2026-11-15 with two DisplayPort displays: about 34 s from Sleep to off, both displays and the desktop
  back about 2 s after a key press (an `SSDT-USBW` for this board in the rig's OpenCore config, on GPE 8 where the
  key press wakes it, makes it a full wake; with USBWakeFixup).
- Two DisplayPort displays from boot (`rdna4-head2dp=1`, card-verified 2026-11-15: Odyssey G70D at 3840x2160 and a
  Lenovo G25-10 at 1920x1080 on a second DP port, link trained at the first attempt, 60.002 Hz, desktop on both). With
  the second one plugged in at boot the boot hung in the cold start (`rdna4-dcninit=1`): taking the extra DP pipe down
  ran its recorded sleep sequence, never run on the card before, and the next register access hung the machine. A warm
  boot with a lit DP extra pipe now leaves the cold start out (the boot display keeps the GOP's set-up); after a power
  loss such a pipe is only marked dark and lit again. Found with NVRAM breadcrumbs through `smuReady` and the cold
  start (`RDNA4Device::breadcrumb`, with the running timing generators), read back from Windows when macOS would not
  boot.
- A second DisplayPort display's own sleep (2026-11-16): DMUB's transmitter disable for link 1 stopped the whole card a
  fraction of a second after it ran (every register 0xffffffff, then a hard hang; the same command on link 0 is fine).
  It is left out on DisplayPort links other than 0 (`src/pipe2.cpp`, cause unknown): the rest of the sleep runs (stream
  blanked, sink in D3, stream encoder and its symbol clock off) and the wake trains the link again on the transmitter
  that was left on. The cold start now takes such a pipe down too (with its link encoder off) instead of leaving the
  cold start out. Found with `debug.rdna4_head2sleep` (1 sleeps the second display's pipe, 2 wakes it, each register
  step logged and left as an NVRAM breadcrumb, the run stopped when the card no longer answers). Card-verified: both
  DisplayPort displays through the cold start at boot, the second's sleep and wake.
- A real cold start (`rdna4-coldboot=1`): at boot, once the kext has read what the GOP left (the pipes, EDIDs, the
  boot link, the scanout address, the DCHUB timer), the card is reset as Linux resets it on this SMU (mode 1 through
  the SMU's debug mailbox, `amdgpu_device_mode1_reset`), its PCI config space (BARs, Resizable BAR) restored and the
  VBIOS's asic_init done (decoded: the PSP's mailbox ready at once, two registers). The PSP, the SMU and the kext's
  DMUB firmware come up as on every boot, then the cold start lights the displays; the extra displays are lit
  after it and only then set up as lit heads. Found on the card: VRAM survives a mode-1 reset, the timing generators
  keep running with their links dark. `rdna4-coldprobe=1` logs what the reset depends on and adds
  `sysctl debug.rdna4_coldreset=1`, the reset alone at run time (the GPU work running then hangs the machine).
  Card (Tahoe 26.6.2, 2026-11-15): both displays (DP 3840x2160 at 59.995 Hz, HDMI 1920x1080 at 59.997 Hz) and the
  desktop after the reset.
- The boot DisplayPort display's mode switches take the plane's request timing (HUBP DLG/TTU, DET) from Linux's DML
  for the mode, from pipe 0's table as the second pipes take theirs; before, every mode ran on the GOP's boot mode's,
  and 2560x1440@120 underflowed on the 4K mode's (its lines are delivered in 5.5 us, not 7.5). pipegen records the
  Samsung's fast modes for that table alone (`modes-boot-dp.txt`: 2560x1440 and 1920x1080 at 120 and 144 Hz); a
  mode without Linux's values that has to deliver its lines faster than the plane's are set for is refused.
  Card (2026-11-15): 2560x1440@120 in 112 steps, 120.018 Hz, no underflows; 2560x1440@144 (604.25 MHz, above the
  533.25 MHz boot mode) measured 143.999 Hz, no underflows, no glitches.
- Under the paravirtual displays the boot display goes to the mode macOS was given for its size at the first frame,
  also when the size is the one it runs (`PvScanout::wantsMode`): the GOP once lit the Samsung at 3840x2160@30 while
  macOS was told 60 Hz, and it stayed at 30 Hz until a switch to another size. Card (2026-11-15): a boot the GOP lit at
  60 Hz switches nothing; with the Samsung put into 2560x1440@60 behind macOS's back (a test-only sysctl), the next
  frame took it back to macOS's 2560x1440@120 (119.996 Hz).
- The extra displays' pipe selection is held under one lock from selection through use: the hot-plug poll, macOS's
  mode switches (paravirtual host thread or NDRV) and the heads' start-up selected pipes under one another (card
  2026-11-14: a switch logged another slot's empty mode). Card (2026-11-14): six switches of the HDMI display, each
  logged and measured as asked (1024x768, 1280x1024, 1920x1080).

**Metal (`make PVGPU=1`)**
- No more GPU resets while shaders are translated: Apple's display pipe resets the GPU when a present is not complete
  within 300 ms ("IOAccelDisplayPipeTransaction time out after 300ms"), and the host thread waited for the translator
  (up to 1.8 s a shader after the boot) with the display stopped. Translations now run before a draw or dispatch is
  built (and for the pipelines found between command buffers), and every 20 ms of the wait the host does a tick's
  display half: the display channels, stamps, flips, VBLs and the interrupt. A present waits at most 150 ms for its
  barriers, then shows its surface as it is. Card (Tahoe 26.6.2, 2026-11-15): with every translation moved aside
  (408 made again after the boot) no reset, two presents ran at 150 and 163 ms; the boot before, with the display
  channels alone, still reset at 44 s.
- The animated wallpapers (Tahoe's "Macintosh"; Jan saw the same on Sequoia) no longer slow everything down. Two host
  costs, found with timers on the draw path: a 4K RGBA16Float surface of 4 samples (255 MiB) was never cleared (the
  clear's 1 MiB packets did not fit its page), so every draw into it made and freed its memory again, 48 ms each;
  the clear now uses 32 MiB packets. And mappings of the guest's pages counted against the 1 GiB a client may pin,
  though nothing is allocated: the wallpaper's 66-130 MiB textures were mapped again every frame (2.5 s of every 5).
  They now count against the address space only. The 4K wallpaper is now drawn with its 4 samples (before, as one).
  Card (Tahoe 26.6.2, 2026-11-17): the host's time 4.5 s of every 5 -> 0.6 s, about 42 frames a second (was 6-10),
  the card 97 % busy at about 1.5 GHz. `debug.rdna4_pvnotrun` lists the draws not run since the boot by reason.
- 3D: shaders with a small local array read at a run-time index (a table of colours) translate: the array stayed in private
  memory behind flat pointers, which the translator refused; the pointers are now made private again so that AMDGPU keeps
  the array in registers (selects), and a shader whose array still needs scratch is refused by its scratch size. Only
  shaders that kept such an array get this, so those that translated before stay as they were (run on all of them, the
  passes gave one of WindowServer's 16 bytes of scratch). `mtlprobe cube` (a cube in perspective, a Depth32Float buffer,
  an indexed draw with its hidden faces last, each pixel's face checked against the CPU) and `mtlprobe spin` (nine lit,
  textured cubes in a window). Card (Tahoe 26.6.2, 2026-11-17): `cube` passes with the same pixels as Apple's GPU, `spin`
  runs at 60 frames a second (1920x1200), `mtlprobe all` passes but for `blendx` (the blend colour's green, 32 for 64:
  not from this change, its shaders keep no array; it passed in 2026-10).
- WebGL in Safari (`rdna4-pvmac2=1`, off by default): Tahoe x86's AppleParavirtGPUMetal reports feature profile 0x2710, which
  Metal gives Common1, Common2 and Mac1 alone, and ANGLE (Safari's and Chrome's WebGL) refuses a device without Mac GPU family 2
  (the context is lost at creation). With the boot-arg the kext patches that one value to 0x2711 (Common3, Mac2) where the
  bundle's page comes in from disk, as it patches the OpenGL renderer; the IOGPUFamily variant that takes it from the host's
  device info is ARM only. The translator takes `[[base_instance]]` (ANGLE's vertex shaders). `tools/metal/webgl/`: the cube
  check and the spinning cubes as a WebGL page, served with its results reported back. Card (Tahoe 26.6.2, 2026-11-17): in
  Safari the cube passes with Apple's GPU's pixels and the cubes run at 60 frames a second at 3840x1836. Off by default
  because Chrome then takes its Dawn path, whose shaders do not translate yet (buffer slots above 27, scratch memory), and
  WindowServer hung while it ran (the watchdog restarted it twice).
- MetalQuake runs on the card (`tools/metal/metalquake/`: a patch to the game and how to build it for Intel). The
  translator passes an array of textures or samplers (`array<texture2d, 16>`, AIR's pointer to n handles) as such an
  array: with the first T#'s address in its place, MetalQuake's UI shader read the T#'s bytes as handles, faulted at 0
  and hung the graphics ring at the game's first frame. The host's statistics count the draws into targets held on the
  card, in place, staged and multisampled. Card (Tahoe 26.6.2, 2026-11-17): the demo and e1m1 at 3840x1878 in HDR, 60
  frames a second on the display, the card at about 2.8 GHz.

## 0.2.2 (2026-11-14)

**OpenGL (`make PVGPU=1`)**
- On the card by default (`rdna4-pvgl=0` turns it off): the renderer is named on the accelerator only when its file
  on disk has the bytes the kext patches (Tahoe 26.6.2's); another renderer keeps OpenGL in software instead of
  aborting every GL app. Card (Tahoe 26.6.2, 2026-11-14, no `rdna4-pvgl` in the boot-args): the renderer named and
  patched, kitty draws on the card.

**Displays (`make PVGPU=1`, `rdna4-pvgpu-disp=7`)**
- A DisplayPort boot display has its modes as a paravirtual display: macOS was offered only 3840x2160 for it (the
  heads' mode lists only knew heads, and only an HDMI boot display behind an adapter becomes one). Port 0 now offers the
  boot framebuffer's own modes and switches through its mode-set engine (the stream retimed, the link as trained).
  A monitor's mode that is half of a scaled size above it is kept: 2560x1440 had gone beside 5120x2880, and macOS's
  1280x720 HiDPI with it. Card (Tahoe 26.6.2, 2026-11-14, Samsung 4K on DP): 2560x1440 and 1280x720 HiDPI listed,
  switched to 2560x1440 (measured 59.955 Hz) and back to 3840x2160.
- At most 15 modes are offered: macOS reads 4 blocks of the EDID the guest makes from them (5 modes a block) and lists
  only those; 17 were sent on the card and the last two (720x480, 640x480) never listed.
- The first WindowServer of a boot no longer dies: it opened 2 of the 8 framebuffers (ours refuse) and CoreDisplay
  asserted on that, every boot, so the desktop came about 10 s later from its restart. Our framebuffers are left out of
  user-space matching while the heads are the paravirtual displays, and WindowServer's first open of the GPU wrangler
  waits (about 2.5 s) until the paravirtual GPU and its accelerator are published, so that CoreDisplay opens their
  framebuffers with their display pipes. Card (Tahoe 26.6.2, 2026-11-14, two boots): the first WindowServer lives, both
  displays accelerated, no crash report.

**Metal (`make PVGPU=1`)**
- A mip level whose rows are not 128 bytes apart is sampled from its copy on the card (the one the pass that drew it
  left) instead of the level before: on most sizes WindowServer's glass blurs read level 0, and with Liquid Glass
  tinted the sidebar's colour flickered as a window was dragged. Card (Tahoe 26.6.2, 2026-11-14): mipprobe at 200x200
  and 100x100 matches 256x256, Finder dragged with the tint on does not flicker.
- The ranges dispatches in the draw batch write are kept for every batch that may be in flight (512), and those of
  finished batches dropped: 32, emptied only by waiting for all draws, made kitty's scrolling wait for the card 3158
  times in 5 s (each of GL's draws writes a new index buffer). Card (Tahoe 26.6.2, 2026-11-14, `seq 1 3000000` in
  kitty): those waits gone, time waiting for the card 635 -> 218 ms in 5 s, 5.1 us of the host's a draw as before.
- A render pass's multisample resolve is carried out: at the end of its encoder the multisampled texture (its samples
  averaged, next entry) is copied into the resolve texture (store action resolve, or store and resolve; level 0). The Sequoia and
  Macintosh wallpapers draw into a multisampled texture and resolve into their drawable, which stayed black. The
  translator (air2amdgpu) also takes `air.[fast_]sincos` (Sequoia's vertex shader). Card (Tahoe 26.6.2, 2026-11-14):
  both wallpapers show.
- The translator takes `air.simdgroup.barrier` (a SIMD group is one wave: a fence at the wave's scope); CoreImage's
  4:2:0 kernels were not translated without it. Card (2026-11-14): a kernel reading its neighbour's threadgroup memory
  after the barrier, 4096 of 4096 right.
- sRGB colour targets (BGRA8 and RGBA8 sRGB) are written as sRGB: the hardware encodes the shader's linear colour, as
  Metal does; unencoded, the Sequoia wallpaper came out dark and dull. Card (2026-11-14): its colours as Apple's.
- Multisampled colour attachments (2x and 4x, 4 or 8 bytes a pixel) are drawn with all their samples: into a 64KB_2D
  surface of the samples on the card (cleared there, with depth and stencil of as many samples), which the host's own
  kernel (`rdna4_resolve`, translated like a guest's; `rdna4_resolve_srgb` averages an sRGB target's in linear light)
  averages into the texture at the end of the pass, before the resolve copy. The translator reads `texture2d_ms`
  (`read`, `get_num_samples`, `get_width`/`get_height`). Clears of sRGB targets are encoded. Drawn as one sample, the
  Sequoia wallpaper's edges were rough; with the samples' spread left at 0 (`PA_SC_SAMPLE_PROPERTIES`) the rasterizer
  missed edge samples and lines of dots crossed it. Card (Tahoe 26.6.2, 2026-11-14): Sequoia's edges smooth, on the 4K
  DisplayPort display and the 1080p HDMI one.

## 0.2.1 (2026-11-14)

**OpenGL (`make PVGPU=1`, `rdna4-pvgl=1`)**
- macOS's OpenGL 4.1 on Metal (`AppleMetalOpenGLRenderer.bundle`) runs on the paravirtual GPU, so unmodified OpenGL
  programs draw on the card. `rdna4-pvgl=1` names the renderer on the accelerator (`IOGLBundleName`) and patches it
  where its pages come in (`cs_validate_page`): its GPU vendor test and the default raster sample count it sets on
  every pass, which the paravirtual device does not have. Tahoe 26.6.2's renderer only; off by default. Card
  (2026-11-12 to 2026-11-14): kitty 0.50.0 (GL 3.3 core) shows its text at once and scrolls smoothly, and Mixxx
  2.5.6 (GL 2.1) shows its waveforms.
- What GL needed of the host: `setViewports`/`setScissorRects` and viewports of negative height, the depth test with
  Depth32Float attachments, draws into a plain view's texture, RGBA16Unorm targets and textures, 2D array textures
  (and in the translator their samples and reads, and constant tables), every chunk of a split command buffer (only
  the last one ran), and a pipeline's function made from a metallib Apple's host reads at an address (looked for
  again once its pages are mapped: kitty's first window was dark).

**Metal (`make PVGPU=1`)**
- Faster with many small draws (kitty scrolling: the host's loop busy 0.75 s in 5 s at 78000 draws): compute
  dispatches go into the draw batch on the graphics ring, their buffers mapped in place, and buffers up to 512 KiB
  mapped by their 2 MiB window. Vertical blanks due inside a long command buffer are raised there (they were up to
  11 ms late).
- Mip levels: a render pass draws into the level its attachment names (each level's own memory, size and rows), clears
  it there, and blits copy any level; a shader that samples at an explicit LOD reads the two levels around it, each
  a level-0 image of the guest's memory, and blends them (`RDNA4_MTLC_LEVEL_FIRST`: the guest's levels are largest
  first, the hardware's linear ones smallest first, so one T# cannot hold them). Tahoe's glass blurs its backdrop
  that way; Finder's sidebar was black, now it is glass. Level 0 of a mipmapped RGBA8 texture was drawn as BGRA8
  (its format is past where it was looked for). A level whose rows are not 128 bytes apart is read as the level
  before it. Card (Tahoe 26.6.2, 2026-11-14): Finder's sidebar; `mipprobe` (four levels drawn and sampled at LODs
  0 to 3, shared and private) gives what an Apple GPU gives.
- RG32Uint and RG32Sint colour targets, as WindowServer's `brim_init_lpf` and `brim_jump_lpf` use: the translator
  exports a shader's integers as they are, the host draws them with an integer format, and clears them to a whole
  value. Card (2026-11-14): `intprobe`, shared, managed and private, drawn and cleared. WindowServer's own brim
  draws were not seen on the card again after this; a refused colour target now logs its format, size, rows and
  storage the first time each kind is refused.

## 0.2.0 (2026-11-12)

**Cards**
- The RX 9070 (device 0x7550, PCI revision 0xC3) is told apart from the RX 9070 XT (0xC0): System Report and
  ioreg name it "AMD Radeon RX 9070", and the fake paravirtual GPU reports its 56 compute units instead of 64
  (`src/sku.hpp`). The display paths of a Sapphire RX 9070 (1DA2:E489, VBIOS `2E489 Navi48 XT`) were read from its
  ROM and are the XT board's four (DP on HPD1/2, HDMI on HPD3/4), so the second-display tables apply unchanged; it
  uses the same firmware as the XT (the kicker variants are for revision 0xC8). Runs on a Sapphire RX 9070 under
  macOS Sequoia 15.8.2.

**Displays**
- A monitor on a DisplayPort connector through a passive DP++ (DP-to-HDMI) adapter: the boot display's EDID is
  read over DDC with the connector's pads switched to I2C mode (`DC_GPIO_DDCx_MASK.AUX_PADx_MODE`,
  `DC_GPIO_AUX_CTRL_5.DDC_PADx_I2CMODE`, `PHY_AUX_CNTL.AUXx_PAD_RXSEL`, as amdgpu's `hw_ddc.c` does), so it gets
  its name and mode list. Chosen when the lit pipe carries TMDS on a DP connector; another DP connector whose
  sink does not answer on AUX gets the same second try. Run on the card 2026-11-03 (Sapphire RX 9070, Dell
  P2723QE on both DP connectors through DP-to-HDMI cables, macOS 15.8.2): both EDIDs read, name and mode list.
- A second display behind such an adapter: the DP connectors have an HDMI table each as well
  (`pipe2_linux_dp{1,2}_tmds.inc`, pipegen's new `dpdual` scenario: a DisplayPort connector with an HDMI stream
  and sink, as amdgpu has a link with a DP-HDMI dongle). `Pipe2::use(hpd, tmds)` picks the one for the sink the
  connector has, and a hot-plug reads the EDID on AUX or DDC, whichever answers (a DP connector's sink that has
  not been read yet is offered with its HDMI table unless `rdna4-head2dp=1`). Not yet run on the card.
- What a passive DP++ adapter carries is read from its ID block (I2C 0x40, as amdgpu does): a type 2 adapter's
  maximum TMDS clock, otherwise 165 MHz. It caps the modes offered on that connector, for the boot display (never
  below its boot mode) and the second one; the boot log says `dp++: HPDn: ...`. The test card's cables are type 2
  (CS5216) at 300 MHz, which carries 3840x2160@30 but not 4K60 in RGB. Not yet run on the card.

- Boots where the kext never took over the display (only the firmware's picture, on the DisplayPort display) are
  explained: another kext (SimpleHDA, which restores AppleHDA on Tahoe) can load `IONDRVSupport` before Lilu notices
  kext loads, so the kext's hook never ran. From 30 s on the kext now checks whether it did, and if not routes
  `IONDRVSupport` itself and registers the GPU again. On two such boots (2026-10-22) this brought the boot display
  under the kext at 31-34 s. Not yet: the second display stays dark on these boots (it is made where the framebuffer
  starts, which happened before), and compute stopped at its PSP step on both (cause not known).

**Compute runtime**
- Address spaces lent per job (`rdna4-vmshared=2`), which lifts the 1 GiB limit of a client's address space, ran
  on the card for the first time on 2026-10-12: the diagnostic script's table all PASS, and the full benchmark in a
  client address space passes (SGEMM n=4096 at 12.1 TFLOPS, n=8192 at 12.8; the matrix units at 53 TFLOPS in FP16;
  host to GPU 4.1 GB/s). A client beyond 1 GiB works: `rdna4-run bigva 2048` fills 2 GiB of its address space and
  computes correctly on buffers past that. The default stays `rdna4-vmshared=1`, and the Vulkan interface does not
  open in mode 2.
- The copy engine's compression setting (`SDMA0_DCC_CNTL`, 0x0000aabe on this card) does not alter uniform blocks in
  any direction this kext copies in; the boot log says so at every start (`runtime: dma: SDMA0_DCC_CNTL ...`).

**Vulkan**
- Swapchains: the driver offers `VK_KHR_surface`, `VK_EXT_headless_surface` and `VK_KHR_swapchain`, and shows a
  headless swapchain on the boot display (Mesa patch 0008). Verified on the card 2026-10-13: `swapprobe`, 300
  frames in 5 s.
- A Vulkan application that is not ours: `make vkcube` builds Khronos's loader and `vkcube` beside the driver.
  Verified on the card 2026-10-13: the cube on the boot display for ten seconds, through the loader. Limits: the
  program has to be given the display's size, three images at most, B8G8R8A8 only, and every present waits for the
  GPU and copies the picture.

**Metal** (macOS Tahoe and Sequoia; built in only with `make PVGPU=1`, experimental; README *Metal*, `docs/m0-pvgpu.md`,
`docs/m1-stream.md` section 5b). Most of it by Jan Claußen (PR 6), reviewed and card-tested on Tahoe 26.6.2.
- A paravirtual GPU on the card: Apple's own `AppleParavirtGPU` driver runs on it, Metal finds an "Apple Paravirtual
  device", and the kext carries out its command stream on the RX 9070 XT.
- The displays: with `rdna4-pvgpu-disp=7` the heads are the paravirtual GPU's displays, their frames scanned out by the
  card's display engine, and WindowServer composites with Metal on the card. `rdna4-iop` (a LaunchDaemon) switches
  CoreDisplay's IOPresentment to what the boot needs. Verified on the card on Sequoia (2026-11-05, Jan Claußen) and on
  Tahoe 26.6.2 (2026-11-10): the login window, the desktop and apps' windows.
- Shaders are translated from Apple's AIR to gfx1201 at run time by a root helper (`tools/metal/m3/air2amdgpu.cpp`,
  `make metal-helper`). Compute: buffers, constant data, math, threadgroup memory and threadgroup buffers, barriers,
  atomics, SIMD-group functions, conversions (to bool as Metal does). Rendering: vertex and fragment functions, vertex
  descriptors, up to 16 values between the stages, `front_facing`, discard, several colour attachments.
- Drawing: every draw command form (64-bit counts and offsets, instances, base vertex and base instance), primitive
  restart for indexed strips, blending per attachment, the stencil test, viewports and scissors, clears to any colour
  in more formats; textures, samplers, texture views (also of a later mip level), textures over buffers; IOSurface
  targets (BGRA8, BGRA8 sRGB, RGBA16Float).
- Tahoe 26.6.2: the Dock with every icon (RenderBox's drawing; Metal's failures are ignored there because a binary
  archive asserts on the paravirtual device, `METAL_ERROR_MODE` set by `rdna4-iop`), Liquid Glass's brightness kernels,
  Finder's glass (2026-11-12). The device is published as soon as the card is up after `rdna4-pvgpu-delay` (about 15 s
  after boot with `rdna4-pvgpu-delay=5`; it waits up to 2 minutes for the card).
- Speed: targets, textures and buffers are mapped in place and kept between draws, textures drawn into are held on the
  card, copies run on the card, draws go to the card in batches.
- Checked by `tools/metal/m1/mtlprobe.m` (`mtlprobe all`: blits, compute, draws) on every run.
- Limits: it is Apple's paravirtual Metal: no Metal heaps, argument buffers or indirect command buffers, no texture
  swizzles (the Intel build of the guest driver drops them); OpenGL stays in software. The card ignores separate alpha
  blending here, so such draws run twice. Viewports in whole pixels. The IOSurface lookup depends on Tahoe 25G83's
  IOSurface internals. No device is published when the compute runtime does not come up (a build without
  `firmware/amdgpu/` never does).

**macOS Tahoe** (the rig runs 26.6.2, 25G83, since 2026-10-13)
- Restart and Shut Down from the Apple menu froze the whole machine whenever the paravirtual GPU's code was in the
  kext, even with `rdna4-off=1`. They were kernel panics the screen never showed: the kext linker had filled the
  device class's inherited vtable slots by redirecting the base-class symbols kext-wide, so every IOService of the
  kext ran `IOPCIDevice` methods (`IORegistryEntry::setProperty`, `getProperty`, ...). The device class now overrides
  them (found 2026-10-15, in `e27811a`), and `tools/metal/m0/check-vtable.py` finds such slots. The paravirtual GPU stays built
  in only with `make PVGPU=1`.

**Tools**
- `tools/rig/spike-bar.sh` and `tools/metal/air/sample-operands.py`, the two spikes of the roadmap (issue #3).
- `tools/rig/boot-history.sh` (how the last boots ended, from the log on disk) and `tools/rig/freeze-watch.sh` (a
  launch daemon that keeps each boot's kernel log on disk while it runs, so that a freeze leaves its last lines);
  both are in `bin/`. `rdna4-steptrace=<ms>`: a log line and a pause after each step of a compute client's open,
  info call and close and of the shutdown quiesce, for finding where a freeze happens.

**Layout and build**
- The repository is sorted: the submodules in `lib/`, the GPU test kernels' sources in `src/shaders/`, the programs
  that talk to the kext in `userspace/rdna4-run/` and `userspace/vulkan/`, the host tests in `test/`, and the
  development scripts by purpose in `tools/{build,gen,rig,vm,linux,metal}/` (`tools/README.md`). Paths written in
  older documents and logs were updated; a path in an old kernel log or test record names the old place.
- Everything that is built goes to `Build/`. The kext and the programs for the test machine land in
  `Build/AMDRadeonRDNA4-<version>-<CONFIG>/` (`AMDRadeonRDNA4.kext`, `bin/`, with `diagnostic-log.sh` in it), the VM
  variant under `Build/vmtest/`. `CONFIG` is `RELEASE` (the default: what ran on the card, same code as before the
  move) or `DEBUG` (`-O0`, `DEBUG` defined; not run on the card). `make product-dir` prints the directory.
- The `Makefile` works with GNU make (3.81 and later) and BSD make. `make clean` no longer removes the Mesa tree of
  `make mesa`; `make distclean` does. A firmware fetched after a build is now noticed (it was not before: the kext
  stayed without it until the objects were deleted).
- `AMDRadeonRDNA4.xcodeproj`: targets that run `make`, for building and browsing in Xcode.
- `make test` also runs three host tests that had to be started by hand (`test/test-gfx12tri.c`,
  `test-gfx12tricol.c`, `test-w12k-pm4.cpp`).
- The card's ROM dump is no longer in the repository (`firmware/README.md` says where it is to be had). Without it
  `make test` leaves out the AtomBIOS and IP discovery checks, says so, and runs the rest.

## 0.1.0 (2026-10-12)

**The name.** The driver is AMDRadeonRDNA4 (before: RDNA4FB). The bundle is `AMDRadeonRDNA4.kext`, its identifier
`com.hackintosh.AMDRadeonRDNA4`, its kernel-log lines begin `AMDRadeonRDNA4:`, its registry properties
`AMDRadeonRDNA4,`, and the diagnostic script writes `amdradeonrdna4-diag-<date>-<time>.txt`. The OpenCore entry has to
name the new bundle and executable. Boot-args (`rdna4-...`) are unchanged. Logs written by older kexts keep the old
names. The renamed build loaded on the card on 2026-10-12 (commit `5bdc020b`): both displays, the diagnostic
script's table all PASS.

**Builds say what they are.** The kernel log's first line and the registry property `AMDRadeonRDNA4,Build` give the
version and the commit, for example `0.1.0 (a634d7d9-dirty)`; the diagnostic script prints it.

**Displays** (verified on the card 2026-10-04 to 2026-10-06)
- A second display on the second pipe, on either HDMI connector, with its own modes; mode switching on both.
- Display sleep and wake; an HDMI boot display that really sleeps.
- Hot-plug of the second display, also through a long sleep and from one HDMI port to the other.
- DisplayPort link training by the kext (4 lanes HBR2).
- The top of the picture no longer cut off after a switch to a smaller mode.
- `rdna4-head2=4`, `rdna4-hotplug=2` and `rdna4-modeset=1` are the defaults.
- Not run on the card: HDMI 2.0 modes above 340 MHz, a second display on DisplayPort.

**Compute runtime** (verified on the card 2026-10-07)
- With `rdna4-vm=1` every client has its own GPU address space; the whole self-test passes, the graphics tests of
  `rdna4-run` included, and the GPU idles at 3 %.
- A job whose shader faults is ended and reported within milliseconds, and its queue runs the next job.

**Vulkan** (verified on the card 2026-10-06 and 2026-10-07)
- A kernel interface for the RADV driver (`userspace/vulkan/`): buffers, a private address space, submit and wait, and pictures
  on the boot display. `vkprobe` runs fills, a compute shader, a rendered triangle and 60 frames a second.
- It works in the same boot as the compute runtime's clients, and at the same time.
- A program whose compute shader hangs loses its own device after ten seconds; the graphics ring stays in service.
- Not solved: a draw that hangs still costs the ring until the reboot. No window-system layer; no Metal.

## 0.0.1 (`main`, 2026-08-21)

The display driver as a Lilu plugin under the name RDNA4FB: the boot display with its EDID modes through Apple's
generic framebuffer driver. The README of that commit says what had been verified.
