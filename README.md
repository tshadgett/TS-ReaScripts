# TS-ReaScripts

Tools for REAPER, built for mixing through channel-strip plugins that
either have no GUI worth using or hide what they are doing — and for seeing
what the mix as a whole is doing.

| | |
|---|---|
| **[ChannelView](TS_ChannelView/)** | A docked channel strip: one editable control panel per plugin on the selected track. Pick the parameters you actually reach for, lay them out once, and every instance of that plugin comes up the same way. Gain reduction meters for every compressor, including ones that don't report it. **ChannelView Pro**, an add-on with its own ReaPack link, adds grid layouts, the rack, a tablet page, canvases and hardware looks. |
| **[Track Analyser](TS_TrackAnalyser/)** | A docked two-panel display showing what your processing is *doing* — the measured magnitude response of whatever sits between two probes, drawn over the spectrum, plus a before/after waveform with gain reduction over it. Nothing is modelled; both panels read the audio. |
| **[DrumToolbox](TS_DrumToolbox/)** | Drum editing for a whole multitrack kit at once: every hit on every drum found, the bleed between the mics discounted, then the kit aligned and quantised from that hit map. **DrumToolbox Pro**, an add-on with its own ReaPack link, adds levelling, a gate opened by the hits, tone bands, reinforcement with noise, samples or a kit instrument, and the drum's panel in ChannelView Pro. |
| **[TS_Visualizer](TS_Visualizer/)** | A docked metering window: LUFS, goniometer, oscilloscope, spectrum, spectrogram, a Dynamics plot of loudness against PSR with targets, and a per-track spectrum overlay. Plus **TS_Visualizer Modular**, a floating window of tiles you arrange freely — those meters and Correlation, Loudness History, Numbers, Width/Balance, VU, Waterfall and a Reference view that compares your mix with reference tracks. A fork of Junki Kim's JKK_Visualizer, sharing the other tools' colour controls. |
| **[TS Looper](TS_Looper/)** | A practice looper: type a chord progression and it builds drums, keys and a bass line for the loop, with a region per chord. Record your own parts on top a pass at a time, into copies of your own track, with a chord window counting down to each change. |

### The probes

Both tools use **TS_TrackProbe**, a small JSFX placed at each end of a
track's FX chain. Track Analyser reads its displays from the pair. ChannelView
uses it to measure gain reduction for plugins that don't report their own.
The probes don't change your audio and sit idle until one of the tools is
reading them. Each tool has a button that adds the pair to the selected
tracks after asking. It only ever adds. Both packages install the probe, so
either works on its own.

Both need the **ReaImGui** extension (v0.9 or newer), which ReaPack installs
for you.

## Installing with ReaPack

1. In REAPER: **Extensions ▸ ReaPack ▸ Import repositories…**
2. Paste this and click OK:

       https://github.com/tshadgett/TS-ReaScripts/raw/main/index.xml

3. **Extensions ▸ ReaPack ▸ Browse packages…**, search for `TS_`, right-click
   what you want and choose Install.

Updates then arrive through **ReaPack ▸ Synchronise packages**.

Don't have ReaPack? It lives at [reapack.com](https://reapack.com).

## Installing by hand

Download the repo, then:

- `TS_ChannelView/*.lua` → `REAPER/Scripts/TS_ChannelView/`
- `TS_TrackAnalyser/*.lua` → `REAPER/Scripts/TS_TrackAnalyser/`
- `TS_TrackAnalyser/TS_TrackProbe.jsfx` → `REAPER/Effects/TS_TrackAnalyser/`
  (ChannelView needs it too; one copy is enough)
- `TS_Visualizer/*.lua` → `REAPER/Scripts/TS_Visualizer/`, and
  `TS_Visualizer/TS_Visualizer.jsfx` → `REAPER/Effects/TS_Visualizer/`
- `TS_DrumToolbox/*.lua` → `REAPER/Scripts/TS_DrumToolbox/`
- `TS_Looper/*.lua` → `REAPER/Scripts/TS_Looper/`

Then **Actions ▸ Show action list ▸ New action ▸ Load ReaScript…** and pick
`TS_ChannelView.lua`, `TS_TrackAnalyser.lua`, `TS_Visualizer.lua` and
`TS_DrumToolbox.lua`, plus the `TS_Looper_*.lua` actions you want (not
`TS_Looper_lib.lua`).

Nothing assumes a fixed install path, so either route works.

## Where to start

Each tool has its own README with the reasoning behind it, not just the
controls:

- [ChannelView](TS_ChannelView/README.md) — what it does, how layouts are
  stored, and a long section of notes on the things that turned out to be
  harder than they looked.
- [Track Analyser](TS_TrackAnalyser/README.md) — why it measures rather than
  models, what the Collisions overlay is actually computing, and what it
  deliberately does not model.
- [TS_Visualizer](TS_Visualizer/README.md) — its modules, what this fork
  added to Junki Kim's original, and the loudness and dynamics targets.
- [DrumToolbox](TS_DrumToolbox/README.md) — the tabs from Setup to
  Reinforce, what's in Standard and what's Pro.
- [TS Looper](TS_Looper/README.md) — getting started, the actions, the
  preset line, instruments and recording layers.

## Working on these

The live copies run from REAPER's own `Scripts/` and `Effects/` folders;
this repo is what gets published. `tools/sync-from-reaper.sh` copies one
way, REAPER to repo, and skips the two things that must never ship: the
`.ini` layout and step caches, which are personal data, and a second copy
of LICENSE.

    ./tools/sync-from-reaper.sh          # from Git Bash

It then checks something easy to forget: **ReaPack pins a version to the
commit where it first appeared**, so changing a file without bumping
`@version` delivers nothing to anyone — no index change, no error, no
warning. The script says so plainly when it happens.

## Licence

MIT — see [LICENSE](LICENSE). Use it, change it, ship it; just keep the
copyright notice. ChannelView Pro and DrumToolbox Pro aren't in
this repo and aren't MIT.

## Credits

Written by Tim Shadgett, with Claude.

**TS_Visualizer is a fork of JKK_Visualizer by Junki Kim**, released here
with his permission. Its LUFS, goniometer, Symbiote, scope, spectrum and
spectrogram modules are his design and, at heart, his rendering code; the
Dynamics module, the per-track overlay, the colour system and the fixes
listed in its README were added on top. See [its README](TS_Visualizer/README.md).

No third-party code is reproduced in ChannelView or Track Analyser. ChannelView took the
parameter-mapping idea and the layout file format from Wormhole Labs'
**StripLink** — the concepts, not the source. Its container-aware FX chain
walk is ported from my own earlier, unreleased Plugin Rack and Docked Plugin
Display scripts.

Track Analyser's masking model is implemented from the published
literature — Glasberg & Moore's ERB-rate scale, Traunmüller's Bark scale and
Schroeder's spreading function — rather than ported from anyone's
implementation.
