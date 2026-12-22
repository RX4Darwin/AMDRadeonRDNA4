// mlx-ops: MLX operations one at a time on the GPU (our Metal device), each checked against the same operation on the CPU.
// One op per run (`mlx-ops <op>`; `mlx-ops list`), so a kernel the translator refuses or crashes on ends only its own run.
// `mlx-ops bench [n]`: matrix multiply throughput (n^3, 4096 if not given; float32 / float16 / bfloat16, median of 5 after a warm-up).
//
//   clang++ -std=c++17 -arch x86_64 -mmacosx-version-min=26.0 -I<mlx> -L<mlx>/build-x64 -lmlx test/mlx-ops.cpp -o mlx-ops
//   for op in $(mlx-ops list); do DYLD_LIBRARY_PATH=<dir of libmlx.dylib> mlx-ops $op; done
#include "mlx/mlx.h"

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <functional>
#include <map>
#include <string>

namespace mx = mlx::core;

static const std::map<std::string, std::function<mx::array(mx::StreamOrDevice)>> kOps = {
	{ "add", [](auto s) { return mx::add(mx::arange(4096.0f, s), mx::full({ 4096 }, 3.0f, s), s); } },
	{ "mul", [](auto s) { return mx::multiply(mx::arange(4096.0f, s), mx::arange(4096.0f, s), s); } },
	{ "exp", [](auto s) { return mx::exp(mx::divide(mx::arange(1024.0f, s), mx::array(512.0f), s), s); } },
	{ "sum", [](auto s) { return mx::sum(mx::arange(1 << 20, mx::float32, s), s); } },
	{ "max_axis", [](auto s) { return mx::max(mx::reshape(mx::arange(4096.0f, s), { 64, 64 }, s), 1, false, s); } },
	{ "softmax", [](auto s) { return mx::softmax(mx::reshape(mx::arange(4096.0f, s), { 64, 64 }, s), std::vector<int> { 1 }, false, s); } },
	{ "transpose", [](auto s) { return mx::contiguous(mx::transpose(mx::reshape(mx::arange(4096.0f, s), { 64, 64 }, s), s), false, s); } },
	{ "astype_f16", [](auto s) { return mx::astype(mx::astype(mx::arange(4096.0f, s), mx::float16, s), mx::float32, s); } },
	{ "matmul_64", [](auto s) {
		 auto a = mx::reshape(mx::divide(mx::arange(4096.0f, s), mx::array(4096.0f), s), { 64, 64 }, s);
		 return mx::matmul(a, a, s);
	 } },
	{ "matmul_512", [](auto s) {
		 auto a = mx::reshape(mx::divide(mx::arange(512.0f * 512, s), mx::array(512.0f * 512), s), { 512, 512 }, s);
		 return mx::matmul(a, a, s);
	 } },
	{ "matmul_f16", [](auto s) {
		 auto a = mx::astype(mx::reshape(mx::divide(mx::arange(512.0f * 512, s), mx::array(512.0f * 512), s), { 512, 512 }, s), mx::float16, s);
		 return mx::matmul(a, a, s);
	 } },
	{ "matvec", [](auto s) {
		 auto a = mx::reshape(mx::divide(mx::arange(512.0f * 512, s), mx::array(512.0f * 512), s), { 512, 512 }, s);
		 return mx::matmul(a, mx::ones({ 512, 1 }, mx::float32, s), s);
	 } },
	{ "argmax", [](auto s) {   // (a permutation of 0..4095: one exact maximum, unlike sin's near-ties)
		 return mx::astype(mx::argmax(mx::astype(mx::remainder(mx::multiply(mx::arange(4096, mx::int32, s), mx::array(37), s), mx::array(4096), s),
		                                          mx::float32, s), s), mx::float32, s);
	 } },
	{ "cumsum", [](auto s) { return mx::cumsum(mx::ones({ 4096 }, mx::float32, s), 0, false, true, s); } },
	{ "sort", [](auto s) { return mx::sort(mx::sin(mx::arange(4096.0f, s), s), s); } },
	{ "rms_norm", [](auto s) {
		 return mx::fast::rms_norm(mx::reshape(mx::arange(4096.0f, s), { 16, 256 }, s), mx::ones({ 256 }, mx::float32, s), 1e-5f, s);
	 } },
	{ "rope", [](auto s) {
		 return mx::fast::rope(mx::reshape(mx::divide(mx::arange(4096.0f, s), mx::array(4096.0f), s), { 1, 1, 32, 128 }, s), 128, false,
		                       10000.0f, 1.0f, 0, std::nullopt, s);
	 } },
	{ "sdpa", [](auto s) {
		 auto q = mx::reshape(mx::divide(mx::arange(4096.0f, s), mx::array(4096.0f), s), { 1, 1, 32, 128 }, s);
		 return mx::fast::scaled_dot_product_attention(q, q, q, 0.088f, -1, "", {}, {}, false, s);
	 } },
};

int main(int argc, char **argv) {
	if (argc < 2 || !strcmp(argv[1], "list")) {
		for (auto &[name, _] : kOps)
			printf("%s\n", name.c_str());
		return 0;
	}
	if (!strcmp(argv[1], "bench")) {
		for (auto t : { mx::float32, mx::float16, mx::bfloat16 }) {
			const int n = argc > 2 ? atoi(argv[2]) : 4096;
			// (not mx::random: its kernel walks a constant table by pointer, which the translator refuses so far)
			auto m = mx::divide(mx::remainder(mx::arange(n * n, mx::float32), mx::array(7.0f)), mx::array(7.0f));
			auto a = mx::astype(mx::reshape(m, { n, n }), t), b = mx::astype(mx::transpose(mx::reshape(m, { n, n })), t);
			mx::eval(a, b);
			double best[5];
			for (int r = -1; r < 5; r++) {
				auto t0 = std::chrono::steady_clock::now();
				auto c = mx::matmul(a, b);
				mx::eval(c);
				if (r >= 0)
					best[r] = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
			}
			std::sort(best, best + 5);
			printf("matmul %d^3 %-9s %7.2f TFLOP/s (%.1f ms)\n", n, t == mx::float32 ? "float32" : t == mx::float16 ? "float16" : "bfloat16",
			       2.0 * n * n * n / best[2] / 1e12, best[2] * 1e3);
		}
		return 0;
	}
	auto op = kOps.find(argv[1]);
	if (op == kOps.end())
		return fprintf(stderr, "no op %s\n", argv[1]), 2;
	try {
		mx::array want = op->second(mx::Device::cpu);
		mx::eval(want);
		auto t0 = std::chrono::steady_clock::now();
		mx::array got = op->second(mx::Device::gpu);
		mx::eval(got);
		const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
		mx::array err = mx::max(mx::abs(mx::subtract(mx::astype(got, mx::float32, mx::Device::cpu), mx::astype(want, mx::float32, mx::Device::cpu),
		                                             mx::Device::cpu), mx::Device::cpu), mx::Device::cpu);
		mx::array scale = mx::max(mx::abs(mx::astype(want, mx::float32, mx::Device::cpu), mx::Device::cpu), mx::Device::cpu);
		const float e = err.item<float>(), m = scale.item<float>();
		const bool ok = e <= 1e-3f * std::max(1.0f, m);
		printf("%-12s %s  max error %g (of %g), %.2f ms\n", argv[1], ok ? "PASS" : "WRONG", e, m, ms);
		return ok ? 0 : 1;
	} catch (const std::exception &x) {
		printf("%-12s FAIL  %s\n", argv[1], x.what());
		return 1;
	}
}
