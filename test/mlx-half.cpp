// MLX's matmul of float16 and bfloat16 on the card against the CPU's float32 product, exactly (small whole numbers), over shapes and
// transposes that reach its tiled, split-depth and edge kernels: the translator's matrix units (matrixUnits, air2amdgpu.cpp).
// Built and run as test/mlx-ops.cpp is.
#include "mlx/mlx.h"
#include <cstdio>
#include <iterator>
#include <random>
#include <vector>
namespace mx = mlx::core;
int main() {
	std::mt19937 g(7); int bad = 0;
	const int shapes[][3] = {{64,64,64},{128,128,128},{512,512,512},{1024,1024,1024},{1000,1000,1000},{1030,770,1111},{65,2048,300},{2048,48,2048},{300,1500,64},{33,33,33},{1536,40,1536},{1100,24,1100}};
	for (auto t : {mx::float16, mx::bfloat16}) for (auto &s : shapes) for (int tr = 0; tr < 4; tr++) {
		const int m = s[0], k = s[1], n = s[2];
		std::vector<float> a(size_t(m) * k), b(size_t(k) * n);
		for (auto &x : a) x = int(g() % 3) - 1;   // sums stay below 2048 in size: exact in half; bfloat rounds past 256
		for (auto &x : b) x = (g() % 8 == 0) ? int(g() % 3) - 1 : 0;
		mx::array A = tr & 1 ? mx::transpose(mx::array(a.data(), {k, m}, mx::float32)) : mx::array(a.data(), {m, k}, mx::float32);
		mx::array B = tr & 2 ? mx::transpose(mx::array(b.data(), {n, k}, mx::float32)) : mx::array(b.data(), {k, n}, mx::float32);
		mx::array want = mx::astype(mx::matmul(A, B, mx::Device::cpu), t, mx::Device::cpu);
		mx::array got = mx::matmul(mx::astype(A, t), mx::astype(B, t));
		float d = mx::max(mx::abs(mx::subtract(mx::astype(want, mx::float32, mx::Device::cpu), mx::astype(got, mx::float32, mx::Device::cpu), mx::Device::cpu), mx::Device::cpu), mx::Device::cpu).item<float>();
		if (d != 0) { bad++; printf("WRONG %s %dx%dx%d tr %d: max error %g\n", t == mx::float16 ? "f16" : "bf16", m, k, n, tr, d); }
	}
	printf("mm: %d wrong of %d\n", bad, int(2 * 4 * std::size(shapes)));
	return bad != 0;
}
