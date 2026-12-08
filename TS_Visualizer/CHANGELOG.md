# TS_Visualizer — changelog

## 3.0.1 — Modular keeps running

- **Fixed:** TS_Visualizer Modular could stop with *expected a valid
  ImGui_Context\** — after picking reference audio, or while REAPER was
  busy. The file picker now opens between frames, and if REAPER drops the
  window's context anyway it makes a new one and carries on.
- **Reference:** no text over the plot. Hover it to see what it compares
  against, the response, the level match and the scale.
- **Dynamics:** the target zones are a faint blue, the Spectrum's colour,
  instead of grey.
- **Fixed:** the Spectrogram could start out full of random coloured dots
  and patches (its new image wasn't cleared).

## 3.0.0 — TS_Visualizer Modular

- **A new window, TS_Visualizer Modular** (`TS_Visualizer_Modular.lua`): a
  floating window of meter tiles you drag, resize and arrange freely, with
  edges that snap to each other, Add / Auto-tile / Lock buttons, and a
  theme menu (Hue, Tint, Sync with ChannelView, per-swatch colours). Each
  tile's settings are in its own menu (the "…" in its header), and the
  mouse wheel sets gain, zoom or time span over a tile. Built for a second
  monitor; the docked window is unchanged and the two can run together.
- **Its tiles:** LUFS (momentary, short-term and integrated bars, true
  peak, horizontal or vertical), Goniometer, Symbiote, Scope (free,
  milliseconds or beats, with hold / lock to beat), Spectrum (20 Hz to
  20 kHz), Spectrogram,
  Dynamics — and new ones: Correlation, Loudness History, Numbers,
  Width / Balance, Reference, VU (needles or bars, 0 VU = -18 dBFS by
  default) and Waterfall.
- **Per-track views:** Spectrum, Spectrogram and Waterfall each pick their
  own tracks (any track with a watched TS_TrackProbe) and colour the
  master where each track is loudest; Spectrogram and Waterfall can also
  show the tracks alone, blended. LUFS can compare two groups of tracks
  (feed groups) as coloured ticks on its bars (needs TS_TrackProbe 2.11.0,
  in Track Analyser 2.8.0).
- **Reference profiles:** load reference tracks (whole-track analysis of
  the tonal balance and short-term loudness/PSR) or capture the master,
  tick the ones to compare against or save them as a named preset. The
  Reference tile shows where the mix sits outside the references' range;
  Spectrum can draw the range over the live curve, the Spectrogram marks it
  down its right edge, and Dynamics can use the references' loudness and
  PSR as its targets.
- **Ballistics measured in audio time,** so meters behave the same at any
  redraw rate: Spectrum (rise 30 ms, fall 36 dB/s, peak hold 0.5 s, scaled
  by Response / Decay speed), Goniometer persistence (80 / 200 / 500 ms),
  stereo meters (0.4 / 1 / 3 s), and a proper VU movement.
- **JSFX:** gated integrated loudness (BS.1770) and an all-time peak,
  reset with the transport; analysis frames aligned to the project
  timeline; and its last 32 spectra kept for the new window, so the
  Spectrogram gets a column every 20 ms. Nothing the docked window reads
  changes.
- Needs ReaImGui (0.10 or newer draws the Spectrogram as one image; older
  versions fall back to slower drawing). js_ReaScriptAPI lets you pick
  several reference files at once and hands keyboard focus back to REAPER
  after a click (SWS works for the focus too).

## 2.3.0 — the Editor's new look

- **The Editor in ChannelView's look:** every setting has its name above
  it, switches are chips with a light (Follow, beside each colour), a
  choice of a few is a row of joined chips (the slope guide, the spectrum
  tilt), and sliders show their value at the right (double-click or
  Ctrl-click to type one). Two gains or speeds to a row.
- *Reset to defaults* is spelled right.

## 2.2.1 — tidier code

- Code comments and the README tidied: what the code does and why, without
  the development history. Nothing changes in use.

## 2.2.0 — works with TS_TrackProbe 2.0.0

- Reads the per-track spectrum from the new TS_TrackProbe (2.0.0, no
  parameters), as well as older ones. With the new probe, which of a
  track's pair is included is chosen from ChannelView's Probes button
  (*In the Visualizer's spectrum*); the probe's own checkbox is gone, so a
  choice made there needs making again once the project is reopened.
- The settings descriptions in the Editor are shorter.

## 2.1.0 — release cleanup, Junki credited, Dynamics/targets persist

Public-release pass: README, LICENSE (MIT), and this entry, ahead of adding
the tool to the TS-ReaScripts repository. No change to the metering math.

- **Junki Kim is now credited in both places that matter for a release**:
  a Credits section in the new README, and a quiet, permanent text line in
  the Editor window itself ("Fork of JKK_Visualizer by Junki Kim —
  junkikim.sound@gmail.com"). The old hover-only credit (shown on the logo
  image) and the logo image itself were removed earlier in this cycle at
  Tim's own request; the new line replaces it rather than restoring the
  logo, since a static line can't end up hidden behind another panel's
  tooltip the way the hover version could.
- **Loudness and Genre/Dynamics targets now persist.** Previously lost on
  every reload; now saved per-project (travels with the song) and
  remembered as a global default for new projects.
- **Permanent per-track labels on the Spectrum overlay swatches**, replacing
  an earlier hover-tooltip approach that could be covered by the Spectrum
  panel's own frequency tooltip.
- **A right-edge margin on the swatch strip**, so it clears the panel's own
  edge.
- **Dividers between every module boundary, always on top.** Some
  boundaries (Dynamics/Loudness, Spectrogram/Scope, Spectrogram/
  Dynamics-Loudness) could lose their divider line to a module's own
  background paint depending on draw order. Dividers are now collected
  during layout and drawn in one final pass, guaranteed topmost.
- **Reliable colours on REAPER startup.** Base Hue, Tint, the Sync-with-
  ChannelView toggle, and all seven per-role "follow the hue" flags are now
  restored before the very first frame, not only when the Editor has been
  opened at least once.
- **Grid-role opacity fixed** (0.20 → 1.00, matching TS_TrackAnalyser's own
  always-opaque grid role) — grid lines were barely visible against bright
  content, most noticeably the Spectrum panel's own trace.
- **Logo image removed** from the Editor, along with the blank space it
  reserved; the hover-description layout above "Visual Size" is now sized
  dynamically instead of jumping to a hardcoded offset tuned for the old
  logo row.

## 2.0.1 — one palette across the TS_ tools

- **Follows the shared hue and tint.** Sync to ChannelView now reads
  `TS_Palette`, the section the TS_ tools share, rather than reaching
  into ChannelView's own -- so it follows a change made in any of them,
  not only one made in ChannelView. The old location is still read when
  the new one is empty, so an existing setting survives the update.

  The Sync tick box is unchanged and still decides whether Visualizer
  follows the shared colour at all. This changes where the setting
  lives, not Visualizer's right to ignore it. The editor's message now
  says "the shared TS Hue/Tint" rather than naming ChannelView.

## 2.0.0 and earlier

Not recorded. This file starts here.
