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
"Known issues"). It is the link half only.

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

   **Status (2026-12-22): works on both DP displays, alone and together.**
   The test path is `sysctl debug.rdna4_hdcp=<aux>` (needs `rdna4-hdcp=1`;
   `-1-aux` ends the session; reading gives the protection level, or the
   failed step as a negative number, -9 = first part). Until then the first
   part failed in the TA although the DIG's engine said R0 and R0' match
   (`HDCP_LINK0_STATUS` 0x31001001); the cause was DTM's topology, see "Card
   run 2026-12-22". Not the cause, all tried on the card: the 100 ms R0'
   wait, DTM v2, the controller and DDC numbering, an HDCP INITIALIZE, the
   HDCP clock gates, `HDCP_INTERRUPT_DEST`, the auth interrupt masks, Bcaps
   forms, the load order, the PSP loading the DMCUB firmware. An HDCP soft
   reset (DIG_BE_CLK_CNTL bit 6) before the session makes CREATE_SESSION
   fail. The link check every 2 s and teardown are not written.
4. **HDCP 2.x** (`hdcp2_execution.c`): written for a DP sink that is no
   repeater (`sysctl debug.rdna4_hdcp=8+aux`, `16+aux` reads the open
   session's level). On the Samsung (2026-12-17, RxCaps 02 00 02) every
   step passes: CREATE_SESSION_V2, AKE_Init, the certificate, No_Stored_km,
   H' and pairing info, the locality check on the first try, SKE_Send_Eks
   with stream type 0, SET_ENCRYPTION (status 0). Since
   2026-12-22 `HDCP2_GET_ENCRYPTION_STATUS` says protection level 1 at once;
   it said 0 before, for the same reason as HDCP 1.4's failure.
   `HDCP2_ENABLE_DP_STREAM_ENCRYPTION` is refused (status 1) on single
   stream, as Linux's MST-only use suggests.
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

## Card run 2026-12-22: DTM has to know every lit display

The test path told DTM only about the display it was authenticating. With the
rig's other display lit and not in DTM's topology, the HDCP application
failed HDCP 1.4's first part, and authenticated HDCP 2.2 but left encryption
off. amdgpu adds each display when its stream comes up, so DTM always has
all of them.

How it showed: attempts succeeded only while the other display had a session,
even a failed one. The session handle did not matter (0 and 1 both work). An
HDCP 2.2 session waiting at level 0 went to level 1 when the other display's
session was opened and back to 0 when it was closed; opening and closing also
put that display into DTM's topology and took it out.

`hdcpAddDisplay` now reports every lit DisplayPort pipe before a handshake,
takes out those that went dark, and `hdcpStop` leaves a lit display in. RX
9070 XT, Samsung (AUX0) and Lenovo (AUX1), `rdna4-hdcp=1`:

- HDCP 1.4 with no other session open: 6 of 6 (3 on each display).
- HDCP 2.2 on the Samsung with no other session open: 2 of 2.
- Samsung on 2.2 and Lenovo on 1.4 together; the Samsung stays at level 1
  after the Lenovo's session is closed.
- After a display sleep and wake, new handshakes work (1.4 on both, 2.2 on the
  Samsung). Sessions open across it: the Lenovo's 1.4 session reads level 0
  and needs a new handshake; the Samsung's 2.2 session still reads level 1.

Also sent for each DIG since this run: `DMUB_CMD__IHC` (95) /
`SET_DIG_HDCP_INTERRUPT_DEST`, `to_dmu` 1, as `dcn401_init_hw` does. The
firmware consumes it. Alone it changed nothing; whether the working handshake
needs it was not tried (`rdna4-hdcpihc=0`: not sent).

Not done or not run: HDMI (a lit HDMI pipe is not reported to DTM, so a
DisplayPort display beside one would probably still fail), a handshake after
a system sleep or a mode switch.

## What is where

- `src/kext/amdgpu/psp.cpp`: `loadTa`, `invokeTa` (`psp_ta_load`, `psp_ta_invoke`).
- `src/kext/amdgpu/amdfw.cpp`: `parseTa` (`ta_firmware_header_v2_0`).
- `src/kext/compute/compute.cpp`: `stageHdcp`.
- Linux reference: `lib/linux/drivers/gpu/drm/amd/display/modules/hdcp/`
  (`hdcp_psp.h` has the shared-memory layouts; compile it on the host to
  read offsets rather than counting by hand).
- The DPCD and DDC transports: `RDNA4Device::dpcdRead`/`dpcdWrite`,
  `i2cTransfer` (`src/kext/display/device.cpp`).
