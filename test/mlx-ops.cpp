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

// Values from -1 to 1 without order, the same on both devices (made on the CPU).
static mx::array varied(mx::Shape shape, mx::Dtype t = mx::float32) {
	int n = 1;
	for (int d : shape)
		n *= d;
	auto x = mx::remainder(mx::multiply(mx::arange(n, mx::int32, mx::Device::cpu), mx::array(7919), mx::Device::cpu), mx::array(10007), mx::Device::cpu);
	x = mx::subtract(mx::divide(mx::astype(x, mx::float32, mx::Device::cpu), mx::array(5003.5f), mx::Device::cpu), mx::array(1.0f), mx::Device::cpu);
	return mx::astype(mx::reshape(x, shape, mx::Device::cpu), t, mx::Device::cpu);
}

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
	{ "sdpa_f16_causal", [](auto s) {
		 auto q = varied({ 2, 8, 300, 64 }, mx::float16);
		 return mx::astype(mx::fast::scaled_dot_product_attention(q, q, q, 0.125f, -1, "causal", {}, {}, false, s), mx::float32, s);
	 } },
	{ "random_bits", [](auto s) { return mx::astype(mx::bitwise_and(mx::random::bits({ 1000 }, 4, mx::random::key(7), s), mx::array(0xffffu), s), mx::float32, s); } },
	{ "random_uniform", [](auto s) { return mx::random::uniform({ 33, 31 }, mx::float32, mx::random::key(3), s); } },
	{ "random_normal", [](auto s) { return mx::random::normal({ 64, 64 }, mx::float32, mx::random::key(3), s); } },
	{ "random_f16", [](auto s) { return mx::astype(mx::random::uniform({ 777 }, mx::float16, mx::random::key(5), s), mx::float32, s); } },
	{ "prod", [](auto s) { return mx::prod(mx::add(mx::array(1.0f), mx::multiply(varied({ 5000 }), mx::array(0.01f), s), s), s); } },
	{ "prod_i32", [](auto s) { return mx::astype(mx::prod(mx::add(mx::remainder(mx::arange(4096, mx::int32, s), mx::array(2), s), mx::array(1), s), 0, false, s), mx::float32, s); } },
	{ "prod_axis", [](auto s) { return mx::prod(mx::add(mx::array(1.0f), mx::multiply(varied({ 64, 100 }), mx::array(0.1f), s), s), 1, false, s); } },
	{ "min_f16", [](auto s) { return mx::astype(mx::min(varied({ 64, 500 }, mx::float16), 1, false, s), mx::float32, s); } },
	{ "max_i8", [](auto s) { return mx::astype(mx::max(mx::astype(mx::multiply(varied({ 64, 500 }), mx::array(100.0f), s), mx::int8, s), 1, false, s), mx::float32, s); } },
	{ "min_u16", [](auto s) { return mx::astype(mx::min(mx::astype(mx::multiply(mx::abs(varied({ 100000 }), s), mx::array(60000.0f), s), mx::uint16, s), s), mx::float32, s); } },
	{ "sum_i8", [](auto s) { return mx::astype(mx::sum(mx::astype(mx::multiply(varied({ 64, 500 }), mx::array(100.0f), s), mx::int8, s), 0, false, s), mx::float32, s); } },
	{ "sum_5d", [](auto s) { return mx::sum(varied({ 4, 5, 6, 7, 8 }), std::vector<int> { 0, 2, 4 }, false, s); } },
	{ "cumprod", [](auto s) { return mx::cumprod(mx::add(mx::array(1.0f), mx::multiply(varied({ 50, 100 }), mx::array(0.05f), s), s), 1, false, true, s); } },
	{ "cummax", [](auto s) { return mx::cummax(varied({ 3000 }), 0, false, true, s); } },
	{ "cumsum_i32_rev", [](auto s) { return mx::astype(mx::cumsum(mx::arange(5000, mx::int32, s), 0, true, false, s), mx::float32, s); } },
	{ "logsumexp", [](auto s) { return mx::logsumexp(varied({ 64, 300 }), 1, false, s); } },
	{ "astype_bf16", [](auto s) { return mx::astype(mx::astype(mx::astype(varied({ 999 }), mx::float16, s), mx::bfloat16, s), mx::float32, s); } },
	{ "layer_norm", [](auto s) { return mx::fast::layer_norm(varied({ 16, 300 }), mx::ones({ 300 }, mx::float32, s), mx::zeros({ 300 }, mx::float32, s), 1e-5f, s); } },
	{ "conv1d", [](auto s) { return mx::conv1d(varied({ 2, 100, 8 }), varied({ 16, 5, 8 }), 2, 1, 1, 1, s); } },
	{ "conv2d_winograd", [](auto s) { return mx::conv2d(varied({ 2, 40, 40, 32 }), varied({ 64, 3, 3, 32 }), { 1, 1 }, { 1, 1 }, { 1, 1 }, 1, s); } },
	{ "conv2d_5x5", [](auto s) { return mx::conv2d(varied({ 1, 33, 35, 16 }), varied({ 24, 5, 5, 16 }), { 2, 2 }, { 2, 2 }, { 1, 1 }, 1, s); } },
	{ "conv2d_depthwise", [](auto s) { return mx::conv2d(varied({ 1, 33, 35, 32 }), varied({ 32, 3, 3, 1 }), { 1, 1 }, { 1, 1 }, { 1, 1 }, 32, s); } },
	{ "conv2d_f16", [](auto s) { return mx::astype(mx::conv2d(varied({ 1, 32, 32, 16 }, mx::float16), varied({ 32, 3, 3, 16 }, mx::float16), { 1, 1 }, { 1, 1 }, { 1, 1 }, 1, s), mx::float32, s); } },
	{ "conv3d", [](auto s) { return mx::conv3d(varied({ 1, 10, 12, 14, 8 }), varied({ 16, 3, 3, 3, 8 }), { 1, 1, 1 }, { 1, 1, 1 }, { 1, 1, 1 }, 1, s); } },
	{ "fft", [](auto s) { return mx::abs(mx::fft::fft(varied({ 8, 1024 }), 1024, 1, mx::fft::FFTNorm::Backward, s), s); } },
	{ "fft_odd", [](auto s) { return mx::abs(mx::fft::fft(varied({ 3, 211 }), 211, 1, mx::fft::FFTNorm::Backward, s), s); } },
	{ "rfft2", [](auto s) { return mx::abs(mx::fft::rfft2(varied({ 64, 96 }), std::vector<int> { 0, 1 }, mx::fft::FFTNorm::Backward, s), s); } },
	{ "take", [](auto s) { return mx::take(varied({ 500, 20 }), mx::remainder(mx::multiply(mx::arange(300, mx::int32, s), mx::array(37), s), mx::array(500), s), 0, s); } },
	{ "scatter_add", [](auto s) {
		 return mx::scatter_add(mx::zeros({ 100 }, mx::float32, s), { mx::remainder(mx::arange(1000, mx::int32, s), mx::array(100), s) }, mx::reshape(varied({ 1000 }), { 1000, 1 }, s),
		                        std::vector<int> { 0 }, s);
	 } },
	{ "argsort", [](auto s) { return mx::take_along_axis(varied({ 20, 700 }), mx::argsort(varied({ 20, 700 }), 1, s), 1, s); } },
	{ "partition", [](auto s) { return mx::slice(mx::sort(mx::partition(varied({ 3000 }), 100, 0, s), 0, s), { 0 }, { 3000 }, s); } },
	{ "where", [](auto s) { return mx::where(mx::greater(varied({ 50, 50 }), mx::array(0.0f), s), varied({ 50, 50 }), mx::array(-1.0f), s); } },
	{ "gemv_wide", [](auto s) { return mx::matmul(mx::transpose(varied({ 3000, 70 }), s), varied({ 3000, 1 }), s); } },
	{ "matmul_batch", [](auto s) { return mx::matmul(varied({ 5, 40, 70 }), varied({ 5, 70, 90 }), s); } },
	{ "matmul_masked", [](auto s) {
		 return mx::block_masked_mm(varied({ 128, 128 }), varied({ 128, 128 }), 32, mx::greater(varied({ 4, 4 }), mx::array(-0.3f), s), std::nullopt, std::nullopt, s);
	 } },
	{ "matmul_complex", [](auto s) { return mx::abs(mx::matmul(mx::astype(varied({ 65, 65 }), mx::complex64, s), mx::multiply(varied({ 65, 65 }), mx::array(mx::complex64_t { 0.5f, 1.0f }), s), s), s); } },
	{ "addmm", [](auto s) { return mx::addmm(varied({ 100, 130 }), varied({ 100, 60 }), varied({ 60, 130 }), 2.0f, 0.5f, s); } },
	{ "cross_large_k", [](auto s) { return mx::matmul(varied({ 32, 5000 }), varied({ 5000, 40 }), s); } },   // (split along K)
	{ "erfinv", [](auto s) { return mx::erfinv(mx::multiply(varied({ 1000 }), mx::array(0.9f), s), s); } },
	{ "hadamard", [](auto s) { return mx::hadamard_transform(varied({ 4, 1024 }), std::nullopt, s); } },
	{ "bitwise", [](auto s) { return mx::astype(mx::right_shift(mx::bitwise_xor(mx::arange(4096, mx::int32, s), mx::array(0x5a5), s), mx::array(3), s), mx::float32, s); } },
#define QUANTIZED(name, bits, group, rows, t) \
	{ name, [](auto s) { \
		 auto q = mx::quantize(mx::astype(varied({ 512, 256 }), t), group, bits, "affine", std::nullopt, mx::Device::cpu); \
		 return mx::astype(mx::quantized_matmul(mx::astype(varied({ rows, 256 }), t), q[0], q[1], q[2], true, group, bits, "affine", std::nullopt, s), mx::float32, s); \
	 } }
	QUANTIZED("quant4_rows", 4, 64, 40, mx::float32), QUANTIZED("quant4_one", 4, 64, 1, mx::float32), QUANTIZED("quant4_f16", 4, 32, 1, mx::float16),
	QUANTIZED("quant8_rows", 8, 64, 40, mx::float16), QUANTIZED("quant8_one", 8, 32, 1, mx::float32), QUANTIZED("quant2_one", 2, 64, 1, mx::float32),
	QUANTIZED("quant3_rows", 3, 64, 7, mx::float32), QUANTIZED("quant6_one", 6, 32, 1, mx::float32), QUANTIZED("quant5_rows", 5, 128, 33, mx::float32),
	{ "quant4_vm", [](auto s) {   // x W, not transposed
		 auto q = mx::quantize(varied({ 512, 256 }), 64, 4, "affine", std::nullopt, mx::Device::cpu);
		 return mx::quantized_matmul(varied({ 3, 512 }), q[0], q[1], q[2], false, 64, 4, "affine", std::nullopt, s);
	 } },
	{ "quant_quad", [](auto s) {   // (a small K: the quad kernels)
		 auto q = mx::quantize(varied({ 512, 128 }), 64, 4, "affine", std::nullopt, mx::Device::cpu);
		 return mx::quantized_matmul(varied({ 1, 128 }), q[0], q[1], q[2], true, 64, 4, "affine", std::nullopt, s);
	 } },
	{ "quantize", [](auto s) {
		 auto q = mx::quantize(varied({ 64, 256 }), 64, 4, "affine", std::nullopt, s);
		 return mx::dequantize(q[0], q[1], q[2], 64, 4, "affine", std::nullopt, std::nullopt, s);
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
