# HDCP on the display link

HDCP encrypts the link between the card and a monitor. amdgpu does it with
two trusted applications that run in the PSP (AMD's security processor) and
hold the keys: DTM (display topology) and HDCP. The driver never sees a key;
it tells DTM which display hangs off which encoder, carries HDCP's messages
to and from the monitor (DDC on HDMI, DPCD on DisplayPort), and asks HDCP to
start or check encryption. This port does the same, with AMD's own signed
applications from `psp_14_0_x_ta.bin`.

It does not make protected video play on macOS: FairPlay stops at the
decoder's key exchange, before the link matters (see the README's
"Not implemented yet"). It is the link half only.

Opt-in: `rdna4-hdcp=1`. Off by default.

## Milestones

1. **Load the applications** (done, card-verified 2026-12-16). After all IP
   firmware is in, as `psp_load_fw` does: `LOAD_ASD` (the PSP's driver for
   the applications), `LOAD_TA` DTM and HDCP, each with a 16 KiB shared
   buffer at `Psp::kTaShmOffset`. A `GET_SRM` to HDCP proves it runs
   commands and changes nothing. On the RX 9070 XT: sessions 0, 1, 2, every
   PSP status 0, `GET_SRM` TA status 0, SRM version 1, 48 bytes.
2. **Read each sink's HDCP capability** (read-only; done, card-verified
   2026-12-16): DisplayPort Bcaps (DPCD 0x68028), Bksv (0x68000), HDCP 2.2
   RxCaps (0x6921D); HDMI Bcaps and HDCP2Version over DDC at I2C address
   0x3a (0x74 >> 1). `RDNA4Device::probeHdcp`, in `probeEDID`. The rig's
   Samsung (DP): 1.4 and 2.2; its Lenovo (DP): 1.4 only. HDMI not run.
3. **HDCP 1.4 on a DisplayPort display**, amdgpu's `hdcp1_execution.c`:
   DTM `TOPOLOGY_UPDATE_V3` for the display (OTG, DIG front and back end,
   DDC line, encoder type), `HDCP1_CREATE_SESSION` (An, Aksv), An and Aksv
   to the sink, Bksv and R0' back, `HDCP1_FIRST_PART_AUTHENTICATION`,
   `HDCP1_ENABLE_ENCRYPTION`, `HDCP1_GET_ENCRYPTION_STATUS`. Then the link
   check every 2 s, and teardown on unplug, mode change and sleep.

   **Status (2026-12-16): first part fails in the TA, cause unknown.** The
   test path is `sysctl debug.rdna4_hdcp=<aux>` (needs `rdna4-hdcp=1`;
   `-1-aux` tears down; reading gives the last step's result, -9 = first
   part). On both DP displays: DTM accepts the display, the session gives
   An and Aksv, the sink takes them and answers with Bksv and R0', and the
   DIG's HDCP engine compares R0 and R0' and says they match
   (`HDCP_LINK0_STATUS` 0x31001001: AUTH_SUCCESS, RI_MATCHES,
   R0_COMPUTATION_DONE, keys loaded). Yet `HDCP1_FIRST_PART_AUTHENTICATION`
   returns TA status 1 (generic failure), authentication 1 (first part
   failed). A deliberately wrong R0' makes the engine report AUTH_FAIL
   instead, so the TA does hand our R0' to the engine; the failure comes
   after the compare. Ruled out on the card: the 100 ms R0' wait; DTM v2
   instead of v3, the controller and DDC numbering; an HDCP INITIALIZE
   (not in this TA); the HDCP clock gates (DIO_CLK_CNTL), the per-DIG
   interrupt destination (HDCP_INTERRUPT_DEST); Bcaps forms; loading HDCP
   before DTM and no GET_SRM (Linux's order; now the default). An HDCP soft
   reset (DIG_BE_CLK_CNTL bit 6) before the session makes CREATE_SESSION
   fail. Also ruled out: the auth interrupt masks (with the destination set
   to the host or to the DMU; AUTH_SUCCESS_INT latches and nobody acks it),
   and the PSP loading the DMCUB firmware itself as Linux does
   (`psp_load_non_psp_fw`, with rdna4-dmubload=1). The Samsung (AUX0, DIG0)
   fails exactly like the Lenovo, so it is not the display. No lead left;
   next would be comparing register state with a Linux boot doing HDCP on
   this card.
4. **HDCP 2.x** (`hdcp2_execution.c`): written for a DP sink that is no
   repeater (`sysctl debug.rdna4_hdcp=8+aux`, `16+aux` reads the open
   session's level). On the Samsung (2026-12-17, RxCaps 02 00 02) every
   step passes: CREATE_SESSION_V2, AKE_Init, the certificate, No_Stored_km,
   H' and pairing info, the locality check on the first try, SKE_Send_Eks
   with stream type 0, SET_ENCRYPTION (status 0). The sink never raises
   REAUTH_REQ or a link integrity failure (RxStatus 0x00). But
   `HDCP2_GET_ENCRYPTION_STATUS` says protection level 0, at once and 5 s
   later, so whether the link really encrypts is unknown: Linux never reads
   that command for HDCP 2, and no public DCN 4.01 register shows HDCP 2
   state (`HDCP_LINK0_STATUS` stays 0x30000300, it is HDCP 1.4's).
   `HDCP2_ENABLE_DP_STREAM_ENCRYPTION` is refused (status 1) on single
   stream, as Linux's MST-only use suggests. The same pattern as 1.4: the
   protocol passes, the TA does not report encryption.
5. **HDMI**, the same over DDC.
6. **Tell macOS**: report the link's real protection level where
   IOFramebuffer asks for it. Never report protection the link does not have.

## Linux on this card (2026-12-21)

Fedora 45 (kernel 7.3.4) on the rig, `tools/linux/hdcp-capture.sh`
(captures in `Build/linux-captures/`, not in git):

- amdgpu enables HDCP on both monitors in about 2.5 s: the Samsung (DP-1)
  with content type 0 and 1 (HDCP 2.2), the Lenovo (DP-2) with type 0
  (HDCP 1.4: CREATE_SESSION, FIRST_PART, ENABLE_ENCRYPTION, all pass; no
  second part, it is no repeater). Type 1 on the Lenovo never enables (1.4
  only), as expected.
- Same TAs as ours: HDCP 0x17000053, DTM 0x1200001f (psp_14_0_3_ta.bin).
- Linux's TA inputs match ours byte for byte in layout: CREATE_SESSION
  display_handle = the DTM display index (0 Samsung, 1 Lenovo; we pass the
  AUX number, the same values if the Lenovo is AUX1); FIRST_PART session 0,
  Bksv at in+4, Bcaps (0x01) at in+14, R0' at in+16, low byte first. The
  Samsung's DTM TOPOLOGY_UPDATE_V3 (left in the DTM buffer from boot):
  handle 0, active 1, controller 1, ddc_line 1, link_enc 0, stream_enc 0,
  max version 23, encoder DIG (16), phy 0, link_hdcp_cap 1, DIO direct,
  dio_output_id 0: exactly what hdcpAddDisplay sends for AUX0/OTG0/DIG0.
- amdgpu adds displays to the DTM topology when their streams come up
  (boot), not when protection is asked for.
- HDCP 2.2: Linux calls it enabled on SET_ENCRYPTION's success, the same
  signal our path already gets on the Samsung; it never asks
  GET_ENCRYPTION_STATUS. So our 2.2 result stands at Linux's evidence level.
- Registers read by the host (HDCP_LINK0_STATUS 0x30000300, I2C_CONTROL,
  DIG_BE_CLK_CNTL 0x1810, HDCP_CLK_STATUS 0x202) are the same with HDCP off
  and on: they do not show the TA's state. DIG1-3 have no HDCP_LINK0_STATUS
  in dcn_4_1_0; our log's 0x20c1 + DIG * 0x124 is only right for DIG0.
- Not captured: the TA's outputs (kretprobes on psp_hdcp_invoke never
  fired; try fexit next time).
- So the HDCP 1.4 FIRST_PART failure is not in the buffers we send. Left:
  what happens before them (TA load and initialisation, the PSP's state)
  and the DIG/DIO programming the TA relies on.
- Warning: the full DCN snapshot (`linux-capture.sh --snap-only`) froze
  Linux at 4K144 DSC; `dsc-snap.py` (248 registers) is safe. Fedora's
  console is kmscon, which holds DRM master: switch to an empty VT
  (`chvt 6`, autovt masked) so the desktop lets go with the displays lit.

## Leads for the next card run (2026-12-21, read from lib/linux, not run)

- `dcn401_init_hw` sends every link's DIG a DMUB command, `DMUB_CMD__IHC` (95) /
  `SET_DIG_HDCP_INTERRUPT_DEST` with `to_dmu` 1: "Setup corresponding HDCP XFER DEST
  interrupt to go to DMCUB". The DIG's HDCP engine then has the firmware serve its I2C
  transfer requests. Our earlier test only wrote `HDCP_INTERRUPT_DEST`; the firmware was
  never told. If the TA reads R0' itself through the engine (as it would, not trusting the
  host's copy), that read never finishes, which fits a TA failure after a matching compare.
  `hdcpAddDisplay` now sends it for the DIG (`rdna4-hdcpihc=0`: not sent). Test with
  `rdna4-hdcp=1`, `sysctl debug.rdna4_hdcp=<aux>`, on the GOP's firmware and on ours
  (`rdna4-dmubload=1`); the log says whether the firmware consumed the command.
- Linux, if that is not it: the TA's outputs with `fexit:psp_hdcp_invoke` (kretprobes never
  fired), and the Lenovo's DTM topology, by tracing `psp_dtm_invoke` across a modeset off/on
  on tty6 (amdgpu adds displays when their streams come up).

## Card run 2026-12-22: HDCP 1.4 works when another session is open

Kext 0.6.0 (v0.5.10-13-gb7423104, IHC command in), Samsung on AUX0/DIG0 and Lenovo on
AUX1/DIG1, both DP, boot-args `rdna4-hdcp=1`; one boot with the IHC command, one with
`rdna4-hdcpihc=0`.

- The IHC command makes no difference: the firmware consumes it ("DMU: consumed", trace
  code 0x16 with 0x5f), and the results below are the same with and without it.
- `FIRST_PART_AUTHENTICATION` succeeds exactly when another HDCP 1 session is already open
  in the TA, even a failed one, and fails (status 0x1, authentication 1) when none is.
  It does not matter which display goes first. Over 20 attempts on two boots there was no
  exception. Closing every session (`sysctl debug.rdna4_hdcp=-1-aux`) and retrying fails
  again, so it is not the number of sessions since the TA loaded.
- A failed attempt leaves its session open (`hdcp1Start` does not destroy it), so the next
  attempt on that display gets `CREATE_SESSION` status 0x3 until it is stopped.
- Both displays encrypted at once, by this order: 0 (fails, session kept), 1
  (authenticated), -1 (AUX0 closed), 0 (authenticated). `HDCP_LINK0_STATUS` reads
  0x31001001 after the first part whether it failed or not.

Next: log each session handle (the first may be 0, and something may treat 0 as "none");
compare with Linux's first `psp_hdcp_invoke` after boot, if the capture can be made without
the tty6 freeze. The sequence that worked needs a second display, so it is not a fix for one display.

## What is where

- `src/psp.cpp`: `loadTa`, `invokeTa` (`psp_ta_load`, `psp_ta_invoke`).
- `src/amdfw.cpp`: `parseTa` (`ta_firmware_header_v2_0`).
- `src/compute.cpp`: `stageHdcp`.
- Linux reference: `lib/linux/drivers/gpu/drm/amd/display/modules/hdcp/`
  (`hdcp_psp.h` has the shared-memory layouts; compile it on the host to
  read offsets rather than counting by hand).
- The DPCD and DDC transports: `RDNA4Device::dpcdRead`/`dpcdWrite`,
  `i2cTransfer` (`src/device.cpp`).
