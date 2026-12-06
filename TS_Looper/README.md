# TS Looper

A practice looper for REAPER. Type a chord progression, pick a groove, and it
builds a backing for the loop: drums, keys and, if you want it, a bass line,
with a region for each chord. Then record your own parts on top, one pass at
a time, and keep building the loop up layer by layer.

Needs the **ReaImGui** extension. **SWS** is optional (it lets *Rebuild
backing* read a preset straight from the clipboard).

## Getting started

1. Run **TS_Looper_Setup** and set the key, tempo, time signature, drum
   style, keys voicing and bass line.
2. Enter the progression: a chord name and a length in bars for each chord
   (`0.5` is half a bar). The `^` button moves a chord up, `x` removes
   it.
3. Select the track you play into (your guitar track, say) and click **Use
   selected track** under Recording.
4. Click **Build backing**, then **Chord window**.
5. Run **TS_Looper_PlayLoop** to play along, and **TS_Looper_RecordLayer**
   when you want to keep a pass.

## The actions

| Action | What it does |
|---|---|
| TS_Looper_Setup | The Setup window: progression, tempo, drums, keys, bass, presets, instruments, recording |
| TS_Looper_ChordWindow | A small dockable window: the current chord, the next one with a beat countdown, a beat bar and the loop with a playhead. Run again to close |
| TS_Looper_RebuildBacking | Builds the backing again from the current preset, or from a preset line on the clipboard (with SWS) |
| TS_Looper_PlayLoop | Plays from the top of the loop, with a live track armed to play into |
| TS_Looper_RecordLayer | Records one pass onto the live track, then arms a fresh one and keeps looping |
| TS_Looper_Stop | Stops, keeping anything being recorded |
| TS_Looper_AddLayer | Adds another armed layer track |
| TS_Looper_UndoLayer | Deletes the newest recorded layer; the empty live track stays |
| TS_Looper_ClearLayers | Deletes every layer and leaves one empty live track. The backing stays; it's undoable |

Each one can go on a shortcut, a toolbar button or a footswitch.

## The backing

Build backing makes **TSL Drums**, **TSL Keys** and, when a bass line is
chosen, **TSL Bass**, each with one MIDI item the length of the loop. It adds
a region named after each chord, sets the tempo, and sets the loop and time
selection over the progression with repeat on. Building again replaces the
MIDI and regions and leaves the tracks, their plugins and your settings
alone.

- **Drums:** rock, swing, funk, or a click on a side stick. General MIDI
  notes on channel 10: 36 kick, 37 side stick, 38 snare, 42 closed hat,
  44 pedal hat, 51 ride.
- **Keys:** pad (held), comp (short hits through the bar), or root and
  fifth.
- **Bass:** off (you play it), roots on the strong beats, root and fifth,
  or walking (a note a beat, chord tones with a half-step into the next
  chord). **Lowest** sets the
  bottom of its range (default C2).

The backing builds from the start of the project.

## Time signatures

4/4, 3/4, 6/8, 12/8, 5/4 and 7/8. Choose a **Grouping** for 5/4 (3+2 or
2+3) and 7/8 (2+2+3, 3+2+2 or 2+3+2): the kick and snare fall on the group
starts, and the bass and comping follow them.

- In 6/8 and 12/8 the BPM counts dotted quarters, so 80 means 80 dotted
  quarters a minute. Everywhere else it counts quarter notes.
- Build sets REAPER's time signature and tempo at the start of the project.
- One time signature per progression.

## Chords

A chord is a root (`C`, `F#`, `Bb`...) and a quality: `m`, `7`, `maj7`,
`m7`, `m7b5`, `dim`, `dim7`, `aug`, `sus2`, `sus4`, `7sus4`, `6`, `m6`, `9`,
`maj9`, `m9`, `add9`, `mmaj7`. A slash bass (`C/G`) is accepted and ignored.
A chord that can't be read shows a `?` beside it.

## Presets

Save presets by name in Setup. A preset is also one line of text:

```
key | bpm | meter | style | voicing | bass | chords
Bb | 96 | 4/4 | swing | pad | walking | ii:Cm7:2, V:F7:2, I:Bbmaj7:4
D | 120 | 7/8 2+2+3 | rock | comp | roots | D:1, G:1
```

Chords are `[roman:]name:bars`. **Copy as text** puts the current one on the
clipboard; **Paste preset** reads one from it. A line without the meter is
4/4, and one without the bass field means bass off.

## Instruments

Pick the instrument for each backing track from your installed instruments,
with a search box. **Automatic** tries EZdrummer 3, EZkeys 2 and EZbass, then
REAPER's ReaSynDr and ReaSynth. New tracks load your picks; **Swap on track**
changes the instrument on a track that's already there. **Rescan plugins**
reads REAPER's plugin list again (use *Scan for new plugins* in the FX browser
first for a plugin you've just installed).

Your picks are kept on your machine, not in presets, so a shared preset plays
on whatever each person has chosen. A drum instrument needs to follow the
General MIDI layout above.

## Recording layers

- **Layer template:** each new layer is a copy of the track you chose with
  *Use selected track* (input, colour, FX, sends), without its items, named
  `TSL Layer 1`, `TSL Layer 2`... With no template, the **Input** and
  **Stereo** settings are used.
- **Keep a live track armed** (on by default): there's always one empty,
  armed, monitoring layer at the end to play into.
- **One pass per layer** (on by default): at the end of the loop, recording
  stops and playback starts again straight away, so expect a tiny gap at the
  top of the loop. Turn it off to keep recording takes until you stop.
- Count-in follows your metronome's *count-in before recording* setting.

## Chord window

The current chord in large type with its Roman numeral, the next chord and how
many beats until it (dotted quarters in 6/8 and 12/8, eighths in 7/8), a bar
with one cell per beat, the beat within the bar,
and the whole loop with a playhead. Near a change the countdown and the bar
turn amber. Click the loop strip to move the play cursor.

It reads the chords from the regions inside the loop, so it works with
regions you've made yourself too. Right-click for options: the warning (2, 4
or 8 beats), the next two chords, and a compact view.
