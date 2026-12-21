#!/bin/bash
#
# hdcp-capture.sh: record what Linux amdgpu does for HDCP on this card, to diff
# against AMDRadeonRDNA4's rdna4-hdcp path (docs/hdcp-plan.md: our handshakes
# pass, but the HDCP 1.4 TA step fails and HDCP 2.2 never reports encryption).
#
# For every connected DP/HDMI connector it sets the DRM "Content Protection"
# property to Desired (HDCP Content Type 0, then Type 1 = HDCP 2.x only), waits
# for amdgpu to report Enabled (or 30 s), saves the driver's own DTN log and
# DRM state and turns protection off again. No register reads of its own: the
# full DCN snapshot hung the machine on 2026-12-21 (as on 11-26). Meanwhile:
#   ta-trace.txt   every HDCP TA call: command, session, the input and the TA's
#                  output and status; DTM calls and the DTM buffer as amdgpu left
#                  it (bpftrace)
#   dmesg.txt      the kernel log with drm.debug=0x6 and amdgpu's [HDCP_*] lines
#   cp-<conn>-<type>.txt  the property values polled each 0.5 s
# plus linux-capture.sh's static context (firmware versions incl. the TA
# versions, EDIDs, IP discovery).
#
# It needs DRM master, which the desktop (or kmscon on Fedora's consoles)
# holds. Switch to an empty VT: the desktop lets go and the displays stay lit.
#   sudo systemctl mask --runtime autovt@tty6.service kmsconvt@tty6.service
#   sudo chvt 6
#   sudo bash tools/linux/hdcp-capture.sh        (over ssh)
#   sudo chvt 2; sudo systemctl unmask --runtime autovt@tty6.service kmsconvt@tty6.service
# Needs bash, python3; bpftrace for the TA trace (without it: everything else).
# Secure Boot (kernel lockdown) stops bpftrace: disable it for the capture.
# Output: rdna4-hdcp-<time>/ and a .tar.gz next to it.
#
# The one state change is the Content Protection property, set back to
# Undesired after each step and on exit.

HERE=$(cd "$(dirname "$0")" && pwd)
RDNA4_LIB_ONLY=1 . "$HERE/linux-capture.sh" || { echo "needs linux-capture.sh next to this script"; exit 1; }
NAME="rdna4-hdcp-$(date +%Y%m%d-%H%M%S)"
OUT="$OUT_BASE/$NAME"
TPID="" DPID="" DRMDBG=""

# The driver's view only (amdgpu reads its registers itself, power-aware).
state() {
	cat "$DRI/state" > "$OUT/drm-state-$1.txt" 2>/dev/null
	cat "$DRI/amdgpu_dm_dtn_log" > "$OUT/dtn-$1.txt" 2>/dev/null
	mark "state $1"
}

# bpftrace lines dumping <len> bytes at <expr>+<off>, 32 bytes a line, no loops
# (with for loops the kretprobe printed in the kprobe's formats on bpftrace 0.26;
# unrolled, the kretprobe never fired at all: the TA outputs need fexit).
bt_dump() {
	local tag=$1 expr=$2 off=$3 len=$4 o
	for ((o = off; o < off + len; o += 32)); do
		printf '  printf("%s %%04x: %%08x %%08x %%08x %%08x %%08x %%08x %%08x %%08x\\n", %d' "$tag" "$o"
		for k in 0 4 8 12 16 20 24 28; do printf ', *(uint32 *)(%s + %d)' "$expr" $((o + k)); done
		printf ');\n'
	done
}

ta_program() {
	# psp_hdcp_invoke / psp_dtm_invoke(struct psp_context *psp, u32 ta_cmd_id), read
	# through amdgpu's BTF (psp_ta_invoke is inlined into them on Fedora's 7.3 kernel).
	# ta_hdcp_shared_memory: in_msg at 12, out_msg at 5136 (0x1410).
	# ta_dtm_shared_memory: in at 16. amdgpu adds displays to the DTM topology when
	# their streams come up (boot), so the DTM buffer as left then is dumped once.
	echo 'BEGIN { printf("# READY %llu\n", nsecs); }'
	cat <<EOF
kprobe:psp_hdcp_invoke {
  \$p = (struct psp_context *)arg0;
  \$b = (uint64)\$p->hdcp_context.context.mem_context.shared_buf;
  @ctx[tid] = arg0; @cmd[tid] = arg1;
  if (@dtm == 0) {
    @dtm = 1;
    \$d = (uint64)\$p->dtm_context.context.mem_context.shared_buf;
    printf("DTMBUF %llu session=%u\n", nsecs, \$p->dtm_context.context.session_id);
$(bt_dump dtm '$d' 0 256)
  }
  printf("CALL %llu ta=hdcp cmd=%u session=%u\n", nsecs, arg1, \$p->hdcp_context.context.session_id);
$(bt_dump in '$b' 0 128)
}
kretprobe:psp_hdcp_invoke /@ctx[tid]/ {
  \$p = (struct psp_context *)@ctx[tid];
  \$b = (uint64)\$p->hdcp_context.context.mem_context.shared_buf;
  printf("RET %llu ta=hdcp cmd=%u ret=%d resp_status=0x%x\n", nsecs, @cmd[tid], (int32)retval, \$p->hdcp_context.context.resp_status);
$(bt_dump hdr '$b' 0 32)
$(bt_dump out '$b' 5136 128)
  delete(@ctx[tid]); delete(@cmd[tid]);
}
kprobe:psp_dtm_invoke {
  \$p = (struct psp_context *)arg0;
  \$d = (uint64)\$p->dtm_context.context.mem_context.shared_buf;
  printf("DTMCALL %llu cmd=%u\n", nsecs, arg1);
$(bt_dump dtmin '$d' 0 128)
}
EOF
}

ta_start() {
	if ! command -v bpftrace >/dev/null 2>&1; then
		say "!! bpftrace missing: no TA trace ($(install_hint bpftrace))"
		return 1
	fi
	ta_program > "$OUT/ta-trace.bt"
	BPFTRACE_PERF_RB_PAGES=2048 bpftrace "$OUT/ta-trace.bt" > "$OUT/ta-trace.txt" 2> "$OUT/ta-trace.err" &
	TPID=$!
	for _ in $(seq 40); do
		grep -q "^# READY" "$OUT/ta-trace.txt" 2>/dev/null && { say "TA trace running (bpftrace pid $TPID)"; return 0; }
		kill -0 "$TPID" 2>/dev/null || break
		sleep 0.5
	done
	say "!! TA trace did not start: $(head -3 "$OUT/ta-trace.err" | tr '\n' ' ')"
	kill "$TPID" 2>/dev/null; TPID=""
	return 1
}

log_start() {
	DRMDBG=$(cat "$SYSFS/module/drm/parameters/debug" 2>/dev/null)
	echo 0x6 > "$SYSFS/module/drm/parameters/debug" 2>/dev/null || say "!! cannot set drm.debug"
	echo 'module amdgpu format "[HDCP_" +p' > "$DEBUGFS/dynamic_debug/control" 2>/dev/null ||
		say "note: no dynamic debug for amdgpu's [HDCP_TOP]/[HDCP_DDC] lines"
	dmesg -c > "$OUT/dmesg-before.txt" 2>/dev/null
	dmesg -w > "$OUT/dmesg.txt" 2>&1 &
	DPID=$!
}

cleanup() {
	[ -n "$TPID" ] && kill -INT "$TPID" 2>/dev/null && wait "$TPID" 2>/dev/null
	[ -n "$DPID" ] && kill "$DPID" 2>/dev/null
	[ -n "$DRMDBG" ] && echo "$DRMDBG" > "$SYSFS/module/drm/parameters/debug" 2>/dev/null
	echo 'module amdgpu format "[HDCP_" -p' > "$DEBUGFS/dynamic_debug/control" 2>/dev/null
	TPID="" DPID="" DRMDBG=""
}

# The DRM side, by ioctl (no libdrm tools needed). Subcommands:
#   list                       connected DP/HDMI connectors: id name
#   run <id> <type> <outfile>  type 0/1: set HDCP Content Type and CP=Desired,
#                              poll to Enabled or 30 s, print the result
#   off <id>                   CP=Undesired
# Keeps the device open (= DRM master) only while it runs.
drm_py() {
	python3 - "$@" <<'EOF'
import ctypes, fcntl, glob, os, struct, sys, time

def iowr(nr, size): return (3 << 30) | (size << 16) | (ord('d') << 8) | nr
GETRES, GETCONN, GETPROP, SETPROP = iowr(0xA0, 64), iowr(0xA7, 80), iowr(0xAA, 64), iowr(0xBA, 24)
OBJ_CONNECTOR = 0xc0c0c0c0
TYPES = {10: 'DP', 11: 'HDMI-A', 12: 'HDMI-B', 14: 'eDP'}

def card():
    for p in sorted(glob.glob('/dev/dri/card*')):
        drv = os.path.basename(os.path.realpath('/sys/class/drm/%s/device/driver' % os.path.basename(p)))
        if drv == 'amdgpu': return os.open(p, os.O_RDWR)
    sys.exit('no amdgpu /dev/dri/card*')

def ioctl(fd, req, buf): fcntl.ioctl(fd, req, buf, True); return buf

def arr(n, fmt='I'): return (ctypes.c_uint32 * max(n, 1))() if fmt == 'I' else (ctypes.c_uint64 * max(n, 1))()

def connectors(fd):
    b = ioctl(fd, GETRES, bytearray(64))
    n = struct.unpack_from('4I', b, 32)[2]
    ids = arr(n)
    b = bytearray(64); struct.pack_into('Q', b, 16, ctypes.addressof(ids)); struct.pack_into('I', b, 40, n)
    ioctl(fd, GETRES, b)
    return list(ids)[:n]

def conn(fd, cid):
    for _ in range(3):
        b = bytearray(80); struct.pack_into('I', b, 48, cid)
        b = ioctl(fd, GETCONN, b)
        nmodes, nprops = struct.unpack_from('2I', b, 32)
        props, vals = arr(nprops), arr(nprops, 'Q')
        modes = (ctypes.c_uint8 * (68 * max(nmodes, 1)))()
        b2 = bytearray(80)
        struct.pack_into('4Q', b2, 0, 0, ctypes.addressof(modes), ctypes.addressof(props), ctypes.addressof(vals))
        struct.pack_into('2I', b2, 32, nmodes, nprops); struct.pack_into('I', b2, 48, cid)
        b2 = ioctl(fd, GETCONN, b2)
        if struct.unpack_from('I', b2, 36)[0] == nprops: break
    ctype, ctid, status = struct.unpack_from('3I', b2, 52)
    return TYPES.get(ctype, 'type%d' % ctype) + '-%d' % ctid, ctype, status, dict(zip(list(props)[:nprops], list(vals)[:nprops]))

def propname(fd, pid):
    b = bytearray(64); struct.pack_into('I', b, 16, pid)
    b = ioctl(fd, GETPROP, b)
    return b[24:56].split(b'\0')[0].decode()

def find(fd, cid, name):
    _, _, _, pv = conn(fd, cid)
    for pid, v in pv.items():
        if propname(fd, pid) == name: return pid, v
    return None, None

def setp(fd, cid, pid, v):
    b = bytearray(24); struct.pack_into('QIII', b, 0, v, pid, cid, OBJ_CONNECTOR); ioctl(fd, SETPROP, b)

fd, cmd = card(), sys.argv[1]
if cmd == 'list':
    for cid in connectors(fd):
        name, ctype, status, _ = conn(fd, cid)
        if status == 1 and ctype in TYPES: print(cid, name)
elif cmd == 'off':
    cid = int(sys.argv[2]); pid, _ = find(fd, cid, 'Content Protection')
    if pid: setp(fd, cid, pid, 0)
elif cmd == 'run':
    cid, typ, out = int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    cp, _ = find(fd, cid, 'Content Protection'); ct, _ = find(fd, cid, 'HDCP Content Type')
    if not cp: sys.exit('no Content Protection property on connector %d' % cid)
    with open(out, 'w') as f:
        if ct: setp(fd, cid, ct, typ)
        elif typ: print('no HDCP Content Type property: type 1 not possible'); sys.exit(0)
        t0 = time.monotonic(); setp(fd, cid, cp, 1)
        f.write('# %d %s CP=Desired type=%d at mono %.3f\n' % (cid, conn(fd, cid)[0], typ, t0))
        v = 1
        while time.monotonic() - t0 < 30:
            v = find(fd, cid, 'Content Protection')[1]
            f.write('%.3f CP=%d\n' % (time.monotonic() - t0, v)); f.flush()
            if v == 2: break
            time.sleep(0.5)
        print('ENABLED after %.1f s' % (time.monotonic() - t0) if v == 2 else 'not enabled in 30 s (CP=%d)' % v)
EOF
}

main() {
	if [ "$(id -u)" -ne 0 ]; then echo "run with sudo: sudo bash $0"; exit 1; fi
	mkdir -p "$OUT" || exit 1
	trap 'cleanup; for c in $CONNS; do drm_py off "$c"; done; finish; exit 1' INT TERM
	mark start
	hdr "preflight"
	find_card || { say "!! no amdgpu card"; exit 1; }
	say "GPU: $CARD  $BDF  [$PCI_ID]"
	find_dri && say "debugfs: $DRI" || say "!! no debugfs dri dir"
	dmu_bases || say "!! DMU bases not found, using the default"
	[ "$HAVE_PY" = 1 ] || { say "!! python3 is needed"; exit 1; }
	m=$(awk 'NR > 1 && $4 == "y" {print $1 " (pid " $2 ")"}' "$DRI/clients" 2>/dev/null)
	if [ -n "$m" ]; then
		say "!! $m holds DRM master. Switch to an empty console so it lets go, without turning the displays off:"
		say "     sudo systemctl mask --runtime autovt@tty6.service kmsconvt@tty6.service; sudo chvt 6"
		say "   (back afterwards: sudo chvt <the desktop's VT, often 2>; sudo systemctl unmask --runtime autovt@tty6.service kmsconvt@tty6.service)"
		exit 1
	fi

	hdr "static info"
	collect_system; collect_fw; collect_ipd; collect_connectors
	grep -i -E "TA (HDCP|DTM)|DMCUB" "$OUT/firmware.txt" 2>/dev/null | sed 's/^/   /' | tee -a "$OUT/capture.log"
	for d in "$DRI"/*/hdcp_sink_capability; do
		[ -r "$d" ] && say "$(basename "$(dirname "$d")") sink: $(cat "$d" | tr '\n' ' ')"
	done
	state before

	hdr "logging + TA trace"
	log_start
	ta_start
	trace_start   # linux-capture.sh's DMUB command trace, for completeness

	CONNS=$(drm_py list | awk '{print $1}')
	drm_py list | tee "$OUT/connectors-tested.txt" | sed 's/^/   connector /'
	[ -n "$CONNS" ] || say "!! no connected DP/HDMI connector found"
	for c in $CONNS; do
		n=$(awk -v c="$c" '$1 == c {print $2}' "$OUT/connectors-tested.txt")
		for t in 0 1; do
			hdr "$n: HDCP, content type $t"
			mark "hdcp-$n-type$t"
			say "   $(drm_py run "$c" "$t" "$OUT/cp-$n-type$t.txt")"
			state "$n-type$t"
			drm_py off "$c"
			mark "off-$n-type$t"
			sleep 3
		done
	done

	cleanup
	sleep 1
	state after
	grep -c "^CALL" "$OUT/ta-trace.txt" 2>/dev/null | sed 's/^/TA calls traced: /' | tee -a "$OUT/capture.log"
	finish
}

main "$@"
