# src/kext/dirs.mk — the kext's directories, for src/kext/kext.mk (sources and headers) and the Makefile (headers, for the programs and
# host tests that share them). K is the way to src/kext. File names are unique in the kext: an include names the file alone, and make
# finds a source by its name. A new directory is one more entry in both lists.
KEXT_DIRS = $(K)/accel:$(K)/amdgpu:$(K)/atombios:$(K)/audio:$(K)/common:$(K)/compute:$(K)/display:$(K)/display/pipe2:$(K)/dmub:$(K)/gfx:$(K)/gpuvm:$(K)/io/dp:$(K)/io/hdmi:$(K)/pvgpu:$(K)/shaders:$(K)/vcn
KEXT_INC  = -I$(K) -I$(K)/include -I$(K)/accel -I$(K)/amdgpu -I$(K)/atombios -I$(K)/audio -I$(K)/common -I$(K)/compute \
            -I$(K)/display -I$(K)/display/pipe2 -I$(K)/dmub -I$(K)/gfx -I$(K)/gpuvm -I$(K)/io/dp -I$(K)/io/hdmi -I$(K)/pvgpu \
            -I$(K)/shaders -I$(K)/vcn
