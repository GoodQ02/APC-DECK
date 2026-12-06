# APC-DECK — Akai APC Key 25 Stream Deck Controller & Mapper

Native Windows visual controller, hardware LED synchronizer, and Stream Deck–style action mapper for the **Akai Professional APC Key 25** (`USB\VID_09E8&PID_0027`).

![APC-DECK offline preview of the daily control layout](assets/apc-deck-ui.png)

## Peripheral Center and GoodDrive

With Peripheral Center running (visible or docked), select an APC pad, button or piano key, choose **Peripheral Center**, pick a **HUD command**, and click **Apply**. Use `Loadout` for a first test. Output profiles such as `G560`, `Naim`, `Logi` and `PS5` use the same routing policy as the HUD. Pad 31 sends `MicMute` to the HUD for the Windows default recording device. K5, Scene 85, and the APC footer follow the Windows communications microphone, which can be a different device. `ChairToggleBtn` explicitly toggles rumble. APC reports delivery and the HUD shows the resulting state.

For listening volume steps, use **Media control** with `VolumeUp` or `VolumeDown` while Peripheral Center handles media keys. **Windows default output volume** follows the Windows endpoint, which can be the Marshall Action 3. For a GoodDrive audio knob, choose **Application volume** and `chiaki`. Its level appears when the Windows playback session is available, and the existing pickup setting applies. Wheel, pedal and flight input configuration stays with the sim launcher.

`APC-DECK` turns all **90 mappable physical controls** on the Akai APC Key 25—**8 rotary knobs (`K1`–`K8` in a `2×4` bank)**, **40 RGB clip-launch pads (`5×8` matrix)**, **6 circular scene launch / stop buttons**, **8 circular track/knob-control buttons**, **3 transport/shift buttons (`PLAY/PAUSE`, `REC`, `SHIFT`)**, and **25 synth-action piano keys (`C3`–`C5` with 15 white keys + 10 recessed black sharp/flat keys)**—into a zero-latency audio mixer, device router, Bluetooth wake-up controller, and hotkey macro surface.

---

## Documentation Suite

| Document | Contents |
| :--- | :--- |
| **[README.md](README.md)** | Quick start, launching, default 90-control workstation layout, performance metrics, and verification |
| **[AGENTS.md](AGENTS.md)** | Authoritative repository-root instructions and architectural invariants for Codex / AI coding agents |
| **[docs/AGENT_HANDOFF.md](docs/AGENT_HANDOFF.md)** | Engineering handoff, measured fluidity results, accessibility qualification, runtime evidence, and preserved invariants |
| **[docs/USER_GUIDE.md](docs/USER_GUIDE.md)** | Hardware navigation, retained drafts, Apply/Revert/Test, background Refresh, keyboard access, text sizing, contrast themes, and Speechify reading |
| **[docs/HARDWARE_MIDI_SPEC.md](docs/HARDWARE_MIDI_SPEC.md)** | Complete Akai APC Key 25 (MK1) MIDI IN/OUT protocol, canonical `ControlId` coordinates, hardware LED velocity table, and WinMM lifecycle |
| **[docs/REA_STREAMDECK_ANALYSIS.md](docs/REA_STREAMDECK_ANALYSIS.md)** | Reverse-engineering dossier (REA Evidence IDs, SHA-256 digests, CoreAudio `IPolicyConfig` COM vtable, WinRT RFCOMM `0x111E` Bluetooth wake-up, and CoreAudio caching) |

---

## How to Open `APC-DECK`

1. **Desktop Shortcut (Recommended)**:
   - Double-click **`APC-DECK`** on your Windows Desktop (`C:\Users\jdben\Desktop\APC-DECK.lnk`).
   - If `APC-DECK` is already running in the background or minimized to the system tray, double-clicking the desktop shortcut immediately restores the window to the foreground on your primary display (`\\.\DISPLAY1`).
2. **From Any Terminal (PowerShell / CMD)**:
   ```powershell
   apc-deck
   ```
3. **Direct PowerShell Launch**:
   ```powershell
   pwsh -NoLogo -NoProfile -STA -File C:\Tools\apc-midi-deck\Open-ApcDeck.ps1
   ```
4. **CLI Modes**:
   ```powershell
   # Start minimized in the Windows System Tray (via apc-deck shim or pwsh)
   apc-deck -Minimized
   apc-deck -Mode Tray

   # Inspect live MIDI indices, 90-control count, audio endpoints, and Bluetooth status as JSON
   pwsh -NoLogo -NoProfile -File C:\Tools\apc-midi-deck\Open-ApcDeck.ps1 -Mode Snapshot

   # Reset all 90 controls to the default workstation layout
   pwsh -NoLogo -NoProfile -File C:\Tools\apc-midi-deck\Open-ApcDeck.ps1 -Mode ResetDefaults

   # Stop a running background instance cleanly (clears hardware LEDs)
   pwsh -NoLogo -NoProfile -File C:\Tools\apc-midi-deck\Open-ApcDeck.ps1 -Mode Stop
   ```

---

## Key Capabilities & Runtime Performance

- **Responsive Mapping and Device Refresh**:
  - Each control retains its own draft; **Apply / Revert / Test** remain visible. Target choices update without rebuilding unchanged dropdowns or discarding typed targets.
  - **F5 / More actions → Refresh devices & LEDs** performs cold device-name discovery in the background while editing and controller input continue. One refresh runs at a time; completion reads current audio state, updates choices, and synchronizes physical LEDs. Failures show a retry message.
  - In the November 4 isolated measurements, repeated dropdown population fell from **19.27 to 0.69 ms**, and device-knob selection/repaint from **41.87 to 21.47 ms**. Refresh started in **8.57 ms median**; discovery took **1.37 seconds elapsed** with the UI message pump running, followed by **31.73 ms median** completion/repaint (**142.35 ms** first-run maximum). These are workstation observations, not physical MIDI-to-audio latency guarantees. [Method and limits](docs/AGENT_HANDOFF.md#14-measured-fluidity--implemented-2026-11-04).
- **60 Hz Sub-Millisecond Rotary Knobs (`K1`–`K8`) with Clean `0%` Zero-Out**:
  - Uses a 4-tier in-memory CoreAudio `MMDevice` & `FriendlyName` cache (`$script:EndpointCache`, `$script:SnapshotDevices`, `$script:FriendlyNameCache`, `$script:NegativeEndpointCache`) plus single-control GDI+ invalidation (`Invalidate-ApcControl`) so turning any knob adjusts volume and repaints in **`0.15 ms – 1.0 ms`**, with **`0.0 ms/sec` idle CPU usage**.
  - **Deadzone Zero-Out (`CC <= 1` → `0%` & Auto-Mute)**: After pickup is acquired (or with pickup disabled), turning a knob fully counter-clockwise snaps cleanly to `0%` and mutes the device; turning it up (`CC >= 2`) automatically unmutes. Turning fully clockwise (`CC >= 126`) snaps cleanly to `100%`.
  - **Pickup enabled at startup**: **Pickup — prevent volume jumps** waits until the physical knob reaches the observed Windows level (within one percentage point) or crosses it in either direction. Zero does not bypass pickup; once acquired, the existing zero/mute and full-scale behavior applies.
  - **App-volume readback and independent pickup**: Chrome and other application mappings observe matching sessions across active outputs. Mixed levels show a range and each session catches independently. External changes and restarted/new sessions rearm pickup. Discovery and app-session writes run on one audio worker; knob dispatch queues cached-handle work without scanning sessions on the UI thread.
  - **Recent events and recovery (F9)**: a modeless window retains up to 50 session events with full selectable details. Unreviewed failures remain visible in the footer through later selections/knob turns. Retry Refresh directly, or review the current draft before retrying Apply/Test. No audio or shortcut action is replayed automatically.
  - **1-Click Zero-Out Button**: Click **Zero-Out Selected Knob / Device (0% Mute)** in the Inspector to immediately zero and mute any selected knob or audio device.
- **Full Hardware Pad & Visual Piano Key Color Customization**:
  - Configure both the **Active / ON Hardware LED & Key Color** (`Auto`, `Green`, `BlinkGreen`, `Amber`, `BlinkAmber`, `Red`, `BlinkRed`, `Off`) and **Standby / Muted / OFF Pad LED Color** (`Auto`, `Amber`, `Red`, `Green`, `BlinkAmber`, `BlinkRed`, `BlinkGreen`, `Off`) for any pad.
  - Use the **1-Click Instant Hardware Pad / Key Color Swatches** (`Green`, `Amber`, `Red`, `Blink G`, `Blink A`, `Blink R`, `Off`) to recolor any physical pad or on-screen piano key (`C3`–`C5`) immediately.
  - **Differential USB MIDI LED Sync**: `Sync-ApcHardwareLeds` caches the last velocity sent per note (`$script:LastSentLedVel`) and only transmits `midiOutShortMsg` when a pad's state actually changes.
- **Stream Deck–Style MIDI Learn & Right-Click Instant Test**:
  - Touch any knob, pad, scene/track button, transport button, or piano key on the physical APC Key 25 to highlight it in cyan and load its mapping in the right-hand Inspector. Queued knob volume updates run before one coalesced inspector selection.
  - **Right-click** any pad, button, knob, or piano key directly on the UI canvas to select and test its bound action immediately without touching the hardware.
  - Check **Edit-Only Mode (Mute actions while mapping)** to press pads/keys or turn knobs freely while assigning them without firing hotkeys or changing volumes.

---

## Default 90-Control Layout

| Section | Control IDs | MIDI Coordinates | Default Assignment |
| :--- | :--- | :--- | :--- |
| Knobs K1–K8 | `Knob_48`–`Knob_55` | Ch 1 CC 48–55 | Windows default output, GoodDrive (chiaki), Logitech Zone Vibe 100 output, Woojer Vest 3, Windows communications mic, M-Audio Producer mic, Logitech Zone Vibe 100 mic, Chrome |
| Top row | `Pad_32`–`Pad_39` | Ch 1 notes 32–39 | G560 (32), Logitech Zone Vibe 100 (33), Focal / Naim (34), audio HUD (39) |
| Second row | `Pad_24`–`Pad_31` | Ch 1 notes 24–31 | Volume down (24), output mute (25), volume up (26), microphone mute (31) |
| Other square pads | Remaining 32 pads | Ch 1 notes 0–39 | Unassigned with LEDs off |
| Scene and track buttons | `Scene_81`–`Scene_86`, `Track_64`–`Track_71` | Ch 1 notes 81–86, 64–71 | Media transport, communications microphone mute, volume and Windows sound settings. Select (86) is unassigned. |
| Transport and Shift | `Trans_91`, `Trans_93`, `Trans_98` | Ch 1 notes 91, 93, 98 | Play/pause, dictate, and unassigned Shift |
| Piano keys | `Key_48`–`Key_72` | Ch 2 notes 48–72 | Audio HUD (48), G560 (50), app routing (52). Other keys are unassigned. |

---

For an editable overlay, run `python Export-AudioOverlay.py --photo <MK1-orthographic-JPEG>`. It reads the saved profile and writes an assignment CSV and an SVG with the supplied photo to the local profile’s **Audio overlay** folder. The SVG is a label proof without physical print calibration.

## Testing & Verification

Run the automated verification suite (validates 90-control profile schema, knob `0%`/`100%` deadzone clamping, hotkey chord parser, LED velocity overrides, live endpoint snapshot, WinForms UI smoke test, and the `< 500 ms` 8-knob sweep latency gate):

```powershell
pwsh -NoLogo -NoProfile -File C:\Tools\apc-midi-deck\Test-ApcDeck.ps1
```
