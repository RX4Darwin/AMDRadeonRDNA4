// mlx-shapes: MLX's x W^T (a language model's layers: M tokens by K, W of N x K) for a few M, and square products: ms and TFLOP/s of
// each, the median of 15 after 3 to warm up. Weights and inputs are made once.
//
//   clang++ -std=c++17 -arch x86_64 -mmacosx-version-min=26.0 -I<mlx> -L<mlx>/build-x64 -lmlx test/mlx-shapes.cpp -o mlx-shapes
#include "mlx/mlx.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>

namespace mx = mlx::core;

int main() {
	static const int shapes[][3] = { { 2, 4096, 4096 }, { 8, 4096, 4096 }, { 32, 4096, 4096 }, { 40, 4096, 4096 }, { 100, 4096, 4096 }, { 128, 4096, 4096 }, { 512, 4096, 4096 },
	                                 { 512, 14336, 4096 }, { 1024, 1024, 1024 }, { 2048, 2048, 2048 }, { 4096, 4096, 4096 } };   // M, N, K
	for (auto t : { mx::float16, mx::float32 })
		for (auto &s : shapes) {
			auto make = [&](int r, int c) {
				auto m = mx::astype(mx::reshape(mx::divide(mx::remainder(mx::arange(r * c, mx::float32), mx::array(7.0f)), mx::array(7.0f)), { r, c }), t);
				mx::eval(m);
				return m;
			};
			auto x = make(s[0], s[2]), w = make(s[1], s[2]);
			std::vector<double> ms;
			for (int r = -3; r < 15; r++) {
				auto t0 = std::chrono::steady_clock::now();
				auto y = mx::matmul(x, mx::transpose(w));
				mx::eval(y);
				if (r >= 0)
					ms.push_back(std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
			}
			std::sort(ms.begin(), ms.end());
			printf("%s %5d x %5d x %5d  %7.3f ms  %6.2f TFLOP/s\n", t == mx::float16 ? "f16" : "f32", s[0], s[1], s[2], ms[7], 2.0 * s[0] * s[1] * s[2] / ms[7] / 1e9);
		}
	return 0;
}
