#!/usr/bin/env python3
"""The driver's rule for modes its boot display table lacks (src/kext/display/pipe2/pipe2.cpp ruleValue) against Linux's own code.

  tools/gen/pipegen/checkrule.py [count] [seed]

Needs what run.sh built (PIPEGEN_BUILD, or pipegen-build in the temporary directory): random timings through pipegen, as run.sh's
table for pipe 0 on the first DisplayPort connector, and through Pipe2::modeSteps; every register a mode switch writes is compared.
"""
import os, random, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

repo = os.path.realpath(os.path.join(os.path.dirname(__file__), '../../..'))
build = os.environ.get('PIPEGEN_BUILD') or os.path.join(os.environ.get('TMPDIR', '/tmp'), 'pipegen-build')
count, seed = (int(a) for a in (sys.argv[1:] + ['2000', '1'][len(sys.argv) - 1:]))
sizes = [(640, 480), (800, 600), (1024, 768), (1152, 864), (1280, 720), (1280, 800), (1280, 1024), (1366, 768), (1440, 900), (1600, 900),
         (1600, 1200), (1680, 1050), (1920, 1080), (1920, 1200), (1920, 1440), (2048, 1152), (2560, 1080), (2560, 1440), (2560, 1600),
         (2880, 1620), (2880, 1800), (3200, 1800), (3440, 1440), (3840, 1080), (3840, 1600), (3840, 2160)]
rng, modes = random.Random(seed), []
while len(modes) < count:
    w, h = rng.choice(sizes)
    if rng.random() < .5:   # reduced blanking, as most monitors' fast modes
        hf, hs, hb, vf, vs, vb = rng.choice([8, 24, 48]), 32, rng.choice([40, 66, 80, 120]), rng.choice([1, 3, 8, 25]), rng.choice([5, 6, 8, 10]), rng.randint(6, 160)
    else:
        hf, hs, hb, vf, vs, vb = rng.randint(8, 240), rng.randint(16, 200), rng.randint(16, 400), rng.randint(1, 60), rng.randint(2, 10), rng.randint(7, 200)
    khz = int((w + hf + hs + hb) * (h + vf + vs + vb) * rng.uniform(48, 370) / 1000)
    if 25000 <= khz <= 1080000:
        modes.append((w, hf, hs, hb, h, vf, vs, vb, khz, rng.randint(0, 1), rng.randint(0, 1), 0))


def linux(mode):   # {(seg, dword): value} once the mode is lit, or None where DML refuses it
    r = subprocess.run([build + '/pipegen', 'dplink', 'a', '0', '0', 'on', '3840', '2160', '0', '0', '0', '1', *map(str, mode)],
                       capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode:
        assert 'mode not supported' in r.stderr, r.stderr
        return None
    state = {}
    for p in (l.split() for l in r.stdout.splitlines() if l.strip()):
        if p[0] == 'MARK' and p[1] == 'begin:sleep':
            break
        if p[0] in ('W', 'U'):
            key, m, v = (int(p[1]), int(p[2], 0)), int(p[3], 16), int(p[4], 16)
            state[key] = v if p[0] == 'W' else state.get(key, 0) & ~m | v
    return state


DRIVER = r'''
#include "pipe2.hpp"
#include <cstdio>
int main() {
	unsigned w, hf, hs, hb, h, vf, vs, vb, khz, hp, vp, vic;
	Pipe2::use(1, false, 0, true);
	while (scanf("%u %u %u %u %u %u %u %u %u %u %u %u", &w, &hf, &hs, &hb, &h, &vf, &vs, &vb, &khz, &hp, &vp, &vic) == 12) {
		Edid::DetailedTiming t { khz, (uint16_t)w, (uint16_t)(hf + hs + hb), (uint16_t)hf, (uint16_t)hs, (uint16_t)h, (uint16_t)(vf + vs + vb),
		                         (uint16_t)vf, (uint16_t)vs, hp != 0, vp != 0, false };
		static ModeSet::Step s[Pipe2::kMaxModeSteps];
		const size_t n = Pipe2::modeSteps(t, s, Pipe2::kMaxModeSteps);
		printf("%d", Pipe2::modeKnown(t));
		for (size_t i = 0; i < n; i++)
			printf(" %u:%u:%u:%u:%s", s[i].seg, s[i].dword, s[i].mask, s[i].value, s[i].what);
		puts("");
	}
}
'''
with tempfile.TemporaryDirectory() as d:
    open(d + '/m.cpp', 'w').write(DRIVER)
    src = [f'{repo}/src/{n}.cpp' for n in ('pipe2', 'pipe', 'modes', 'edid', 'otgtiming', 'modeset', 'dptrain', 'dpphy', 'dsc', 'hpo', 'drr', 'audio')]
    subprocess.run(['c++', '-std=c++17', '-w', '-O1', f'-I{repo}/src', f'-I{repo}/include', d + '/m.cpp', *src, '-o', d + '/m'], check=True)
    ours = subprocess.run([d + '/m'], input='\n'.join(' '.join(map(str, m)) for m in modes), capture_output=True, text=True, check=True).stdout.splitlines()
with ThreadPoolExecutor() as pool:
    theirs = list(pool.map(linux, modes))
wrong, refused, compared = {}, 0, 0
for mode, line, state in zip(modes, ours, theirs):
    known, *steps = line.split()
    assert known == '1' and steps, f'{mode}: not covered by the rule'
    if state is None:
        refused += 1
        continue
    for step in steps:
        seg, dword, mask, value, name = step.split(':')
        want = state[(int(seg), int(dword))] & int(mask)
        compared += 1
        if want != int(value):
            wrong.setdefault(name, []).append((mode, hex(int(value)), hex(want)))
for name, cases in wrong.items():
    print(f'{name}: {len(cases)} wrong, the first {cases[0]} (ours, Linux)')
print(f'{count} timings, {refused} refused by DML, {compared} registers compared, {sum(map(len, wrong.values()))} differ')
sys.exit(bool(wrong))
