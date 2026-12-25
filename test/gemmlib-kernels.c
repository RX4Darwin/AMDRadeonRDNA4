// gemmlib-kernels: src/gpubundle/mlx/gemmlib.c's functions as kernels of their own, with MLX's arguments, for gemmlib-probe.c.
//
//   clang -x c -target amdgcn-amd-amdhsa -mcpu=gfx1201 -mcumode -O3 -nogpulib -Isrc/gpubundle/mlx -c test/gemmlib-kernels.c -o k.o
//   ld.lld -shared k.o -o k.hsaco
#define ENTRY static inline __attribute__((always_inline)) void
#include "gemmlib.c"
#define K(name, fn, ta, tb, bf, add) __attribute__((amdgpu_kernel, reqd_work_group_size(128, 1, 1), amdgpu_flat_work_group_size(128, 128))) void name(GLOBAL const short *A, GLOBAL const short *B, GLOBAL const short *C, GLOBAL short *D, GLOBAL const Params *p, GLOBAL const AddParams *q) \
{ uint t = __builtin_amdgcn_workitem_id_x(); fn(A, B, C, D, p, add ? q : 0, __builtin_amdgcn_workgroup_id_x(), __builtin_amdgcn_workgroup_id_y(), __builtin_amdgcn_workgroup_id_z(), t % 32, t / 32, ta, tb, bf); }
K(g64_nn_h, rdna4_gemm16_64, 0, 0, 0, 0)
K(g64_nt_h, rdna4_gemm16_64, 0, 1, 0, 0)
K(g64_tn_h, rdna4_gemm16_64, 1, 0, 0, 0)
K(g64_tt_h, rdna4_gemm16_64, 1, 1, 0, 0)
K(g64_nn_b, rdna4_gemm16_64, 0, 0, 1, 0)
K(g64_nt_b, rdna4_gemm16_64, 0, 1, 1, 0)
K(g64_nt_h_add, rdna4_gemm16_64, 0, 1, 0, 1)
K(g32_nn_h, rdna4_gemm16_32, 0, 0, 0, 0)
K(g32_nt_h, rdna4_gemm16_32, 0, 1, 0, 0)
K(g32_nt_b, rdna4_gemm16_32, 0, 1, 1, 0)
