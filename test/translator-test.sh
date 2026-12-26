#!/bin/sh
# The translator's exit code, on which the driver decides whether an app gets a pipeline (translateFunctionNow): 0 with a code object, or
# not 0 with a reason and no file. $1: the translator (make metal-helper); skipped, loudly, where it was not built.
set -u
TOOL=${1:-Build/m3/x86_64/air2amdgpu}
if ! [ -x "$TOOL" ]; then
	echo "translator-test: SKIPPED ($TOOL not found; make metal-helper, or set AIR2AMDGPU)"
	exit 0
fi
T=$(mktemp -d "${TMPDIR:-/tmp}/rdna4-translator-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
unset RDNA4_ALLOW_SCRATCH
fail=0

# a kernel r[i] = f(r[i]) as Metal's compiler writes it, the function f from stdin
kernel() {   # name
	cat > "$T/$1.ll" <<'LL'
target datalayout = "e-p:64:64:64-i1:8:8-i8:8:8-i16:16:16-i32:32:32-i64:64:64-f32:32:32-f64:64:64-v16:16:16-v24:32:32-v32:32:32-v48:64:64-v64:64:64-v96:128:128-v128:128:128-v192:256:256-v256:256:256-v512:512:512-v1024:1024:1024-n8:16:32"
target triple = "air64_v27-apple-macosx15.0.0"
define void @k(ptr addrspace(1) %r, i32 %i) {
  %at = zext i32 %i to i64
  %p = getelementptr inbounds float, ptr addrspace(1) %r, i64 %at
  %x = load float, ptr addrspace(1) %p, align 4
  %y = call float @f(float %x)
  store float %y, ptr addrspace(1) %p, align 4
  ret void
}
!air.kernel = !{!0}
!0 = !{ptr @k, !1, !2}
!1 = !{}
!2 = !{!3, !4}
!3 = !{i32 0, !"air.buffer", !"air.location_index", i32 0, i32 1, !"air.read_write", !"air.address_space", i32 1, !"air.arg_type_size", i32 4, !"air.arg_type_align_size", i32 4, !"air.arg_type_name", !"float", !"air.arg_name", !"r"}
!4 = !{i32 1, !"air.thread_position_in_grid", !"air.arg_type_name", !"uint", !"air.arg_name", !"i"}
LL
	cat <&3 >> "$T/$1.ll"
}
check() {   # name, ok | refused [what it has to say]
	# (killed after a minute: a translation without an end)
	{ perl -e 'alarm 60; exec @ARGV' "$TOOL" "$T/$1.ll" k "$T/$1.out" > "$T/$1.said" 2>&1; } 2> /dev/null
	code=$?
	if [ "$2" = ok ]; then
		[ $code = 0 ] && [ -s "$T/$1.out" ] && return
	else
		[ $code != 0 ] && ! [ -e "$T/$1.out" ] && grep -q "$3" "$T/$1.said" && return
	fi
	echo "translator-test: FAIL: $1: exit code $code, $([ -e "$T/$1.out" ] && echo a file || echo no file), $2 expected: $(head -c 300 "$T/$1.said")"
	fail=1
}

kernel plain 3<<'LL'
define internal float @f(float %x) {
  %y = fadd float %x, 1.0
  ret float %y
}
LL
check plain ok

# f(x) = -f(-x) below 0: once
kernel odd 3<<'LL'
define internal float @f(float %x) {
  %below = fcmp olt float %x, 0.0
  br i1 %below, label %minus, label %plus
minus:
  %n = fneg float %x
  %m = call float @f(float %n)
  %o = fneg float %m
  ret float %o
plus:
  %s = fmul float %x, %x
  ret float %s
}
LL
check odd ok

# f(x) = f(x / 2) above 1: as often as the value says
kernel halving 3<<'LL'
define internal float @f(float %x) {
  %above = fcmp ogt float %x, 1.0
  br i1 %above, label %again, label %done
again:
  %h = fmul float %x, 0.5
  %y = call float @f(float %h)
  %z = fdiv float 3.0, %y
  ret float %z
done:
  ret float %x
}
LL
check halving refused "calls itself"

# a call of itself that a constant integer ends: 5 * 4 * 3 * 2 * x
kernel factorial 3<<'LL'
define internal float @g(i32 %n, float %x) {
  %end = icmp sle i32 %n, 1
  br i1 %end, label %done, label %more
more:
  %m = add i32 %n, -1
  %r = call float @g(i32 %m, float %x)
  %k = sitofp i32 %n to float
  %p = fmul float %r, %k
  ret float %p
done:
  ret float %x
}
define internal float @f(float %x) {
  %y = call float @g(i32 5, float %x)
  ret float %y
}
LL
check factorial ok

# an operation the backend cannot make: it ends the process
kernel backend 3<<'LL'
declare ptr @llvm.stacksave.p0()
define internal float @f(float %x) {
  %s = call ptr @llvm.stacksave.p0()
  %n = ptrtoint ptr %s to i32
  %y = uitofp i32 %n to float
  ret float %y
}
LL
check backend refused "LLVM"

printf 'no bitcode' > "$T/garbage.ll"
check garbage refused .

[ $fail = 0 ] && echo "translator-test: ok"
exit $fail
