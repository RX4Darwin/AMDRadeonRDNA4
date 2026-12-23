// mlx-latency: the time of one small MLX product after another, evaluated one by one: median, best and the CPU's part.
// clang++ -std=c++20 -I<mlx> test/mlx-latency.cpp -L<build> -lmlx
#include "mlx/mlx.h"
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
namespace mx = mlx::core;
int main(int argc, char **argv) {
	const int n = argc > 1 ? atoi(argv[1]) : 1024, rounds = argc > 2 ? atoi(argv[2]) : 500;
	auto a = mx::astype(mx::random::normal({n, n}), mx::float16), b = mx::astype(mx::random::normal({n, n}), mx::float16);
	mx::eval(a, b);
	std::vector<double> us;
	const clock_t cpu = clock();
	for (int i = 0; i < rounds; i++) {
		const auto t = std::chrono::steady_clock::now();
		mx::eval(mx::matmul(a, b));
		us.push_back(std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now() - t).count());
	}
	const double spent = double(clock() - cpu) / CLOCKS_PER_SEC * 1e6 / rounds;
	std::sort(us.begin(), us.end());
	printf("%d^3 f16: median %.0f us, best %.0f, 90%% %.0f, CPU %.0f; %.1f TFLOP/s\n", n, us[us.size() / 2], us[0], us[us.size() * 9 / 10], spent,
	       2.0 * n * n * n / us[us.size() / 2] / 1e6);
}
