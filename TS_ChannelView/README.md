# ChannelView

A docked channel strip for REAPER: one editable control panel per plugin on
the selected track.

A user manual with screenshots, [TS_ChannelView_Manual.pdf](TS_ChannelView_Manual.pdf),
is installed with the scripts. This README is the full reference.

    ┌─ ChannelView ────────────────────────────────────────────────────┐
    │ View  Layouts                            Kick In · 3 plugins     │
    │ ┌─1 ReaEQ ──── B F = ┐ ┌─2 DF-SMACK ─ B F = ┐ ┌─3 Arousor ─────┐ │
    │ │  Freq    Gain      │ │  Input   Gain      │ │  Input  Ratio  │ │
    │ │   ◕       ◑        │ │   ◕       ◑        │ │   ◕      ◔     │ │
    │ │  1.2k    +3.0      │ │  0.0     0.0       │ │ -4.0    6:1    │ │
    │ │  BW      Wet       │ │  Output  Trim      │ │  Attack AtMod  │ │
    │ │   ◔       ●        │ │   ◑       ◐        │ │   ◑      ◐     │ │
    │ └────────────────────┘ └────────────────────┘ └────────────────┘ │
    │ [MASTER][1 Kick In][2 Snr Top][3 OH L][4 Bass DI][5 Gtr L]  ···  │
    └──────────────────────────────────────────────────────────────────┘

## Standard and Pro

ChannelView comes in two parts. **ChannelView** is free (MIT) and on
ReaPack. **ChannelView Pro** is an add-on to it, installed from its own
ReaPack link (see *Installing*); the two must be the same version. Parts of
this guide marked **(Pro)** need it.

Pro adds grid layouts and the grid editor (*Edit layout*), the Rack view,
the web companion, canvases (EQ, compressor and the rest, for any plugin,
and ReaEQ's and ReaComp's), knob and button styles and colours, faceplates,
finishes, sections and backgrounds, most of Options (the panel
colour and accent, default control styles, corners, the 3D effect's
lighting and shadows, presets), the plugin's own colours, vendor looks,
plugin pictures on action bars, VU meters and visualisers, more than one layout per plugin and
switching between them, the offer of a canvas for a new plugin, Show when
rules and virtual controls, the TS_CV Trimmer, the gain-reduction trace,
the patch bay (in the mixer and the TCP window), comparing two plugins,
Desk & Tape, Collisions and a plugin's own window in its panel
and ChannelView Strip.

Without Pro, everything else works as described, and a layout made with Pro
still works: its grid, Show rules and virtual controls are drawn as they
are, its knobs as the default Arc and its buttons flat, and nothing in it is
lost when it's saved. Pro's menu items are there, greyed and marked (Pro).

## Two views

A toggle in the header swaps the upper area between them, as does a
double-click on the header itself — anywhere nothing else lives — and the
**TS_ChannelView_ToggleMixer**
action, for a keyboard shortcut or a toolbar button (ChannelView's window
never gets the keyboard, so the shortcut has to be REAPER's; a toolbar
button for it lights while the mixer is showing). The track list
along the bottom belongs to both.

**Channel view** is one track in depth: its plugins, its channel strip,
its sends. **Mixer view** is every track at a glance, one strip each.

Double-click a strip to open it in channel view; double-click the Channel
panel's background, the empty space between plugin panels, or the empty
space to the right of the last mixer strip, to come back. Not the fader:
that means unity.

Double-click a track's name in the track list to rename it, as on REAPER's
track panel. A track with one of REAPER's spacers above it has a gap
before it, in the mixer and the track list, as wide as REAPER draws its
spacers (Preferences ▸ Appearance).

A name too long for its button is abbreviated the way a control's name is
(brackets first, then short forms, vowels and spaces, cutting only last),
keeping the track number: *1  Drms*, not *1  Dru.*

Mixer strip headers carry the track colour and no name. The name is
directly below at full width in the track list, and the header could only
have shown a truncation of it. Unselected, the header and its button
below dim to the same alpha -- one object, one selected state.

Clicking anywhere on a strip selects its track, the meter and the fader
included. Ctrl (or Cmd) adds and removes, Shift takes the range back to
the last click, and the track buttons answer the same gestures. Hidden
tracks are not in a range: the range is what you can see. And ctrl can
never take the selection down to nothing, because channel view has to
have a track to show. With REAPER's mixer set to *Scroll view when tracks
activated*, a click scrolls REAPER's mixer to the track too. A track
selected somewhere else (the arrange view, the track list) scrolls mixer
view just far enough to show its strip; one clicked in mixer view stays
where it is.

## Rack view (Pro)

**ChannelView Rack** (`TS_ChannelView_Rack.lua`, in the Actions list) is
ChannelView in a window of its own, laid out down a column: the selected
track's plugins top to bottom, for docking beside the arrange while
ChannelView stays where it is. It has no fader panel, mixer or track list:
the track is whichever you select in REAPER's mixer or track panel — or,
with the **padlock** in front of the track's name in its header bar, the
one it's locked to, whatever
you select (kept with the project; click it again to follow the
selection).

- **Click the track's name** in the header bar for the track menu:
  *Follow selected track*, *Its sends*, or any track of the project (the
  master too) to lock the rack to it. Locked, the name sits on an accent
  outline and the padlock is lit.
- **Its sends:** a tab across the top for each send of the selected track,
  in the colour and name of the track it goes to; click one to show that
  track's plugins (the header says which, "send 2/4"). A track with no
  sends shows itself.

- Every plugin is the column's width. A grid layout (see *Grid layouts*)
  is as tall as its grid; in a column narrower than it, its sections wrap
  onto new lines whole, and one wider than the column runs across then
  down (locked, it scrolls sideways instead). Any other layout takes the
  fewest rows that fit across the column, never fewer than its tallest
  control needs (a fader's length, a large knob; an upright fader at least
  two). A layout ChannelView shows too keeps at least the rows its
  controls fill in ChannelView's window, so it's arranged as it is there.
  A locked layout keeps its own rows.
  A gain-reduction meter stands at the side as in ChannelView (click it
  for its trace) on a panel three rows tall or more; on a shorter one it
  lies across the top instead, 0 dB at the right and the bar growing left
  as it pulls down, with no trace. A canvas (an EQ, a compressor, ReaEQ, ReaComp) spans the column,
  with the layout's other controls in rows under it.
- The macros and modulators are strips across the top, the sends and
  receives strips across the foot. They stay put while the plugins scroll
  between them. Its View menu shows or hides each of the four.
- **Scrolling:** the wheel scrolls the column where no control takes it;
  a tilt wheel (or a trackpad's sideways swipe) always does, over a
  plugin's own window too: tilted right, down. The scrollbar at the right
  edge widens while the pointer is near it.
- Containers and parallel runs are bracketed down the left; only the
  plugins inside one move in to make room. Click a container's strip for
  its menu. Drag a panel by its header to move the plugin.
- Folding is its own, and so are its action bars: the four *Rack* places
  (a bar's right-click ▸ *Place*, or ☰ ▸ Drawers ▸ *New* in the rack).
  Its chevrons point up to fold a panel and down to open it.
- **Collapse all**: the double chevron in its header folds every plugin;
  pressed again, it opens only the ones it folded.
- **A layout of its own.** A plugin can have one layout laid out across
  for ChannelView and another laid out down for the rack: pick it from the
  panel's *Layout* menu in the rack, and *Make … the rack's default* for
  every instance there. Until you pick one in the rack, it uses
  ChannelView's.
- Layouts, labels and settings are shared: change one in either window and
  the other follows.
- **☰ ▸ Run when REAPER starts** starts the rack with REAPER, on its own:
  ChannelView's option and the rack's are separate.

## Popped-out panels (Pro)

A copy of a plugin's panel in a window of its own, floating or in any
docker, while ChannelView keeps showing it too: the bus compressor beside
the arrange, the kick's and the bass's EQs side by side, an instrument
next to the MIDI editor.

- **Pop out**: a panel's right-click ▸ *Pop out* ▸ *In a window of its
  own*, or *Into* a window you already have. Or drag the panel by its
  header out of ChannelView: dropped over a popped-out window it goes
  into it, anywhere else into a window of its own.
- A popped-out panel is **pinned**: that plugin on that track, whatever
  you select. Its track's name is over it.
- A window holds as many panels as you like, from any tracks: side by
  side, or stacked down when the window is taller than it's wide, each
  panel then laid out as the Rack view lays it out (as wide as the
  window, as tall as it needs). The window's menu (right-click the space
  round the panels, or a panel's ≡ ▸ *Window*): *Add from* the selected
  track, *Rename*, *Panels* (by the window's shape, side by side or
  stacked down), *Dock* and *Close* (the plugins stay where they are).
- A popped-out panel's right-click has *Move left* / *Move right*, *Move
  to* another window, and *Take it out of this window*, with the rest of
  the panel's usual menu.
- **A layout of its own.** Pick another from a popped-out panel's
  *Layout* menu and it shows there only: ChannelView, the rack and the
  popped-out panel can each show a different one. Until you pick one, it
  shows ChannelView's (side by side) or the rack's (stacked down).
  Folding is the window's own too. Meters work as they do in ChannelView.
- The windows are saved with the project and come back with it. A panel
  whose plugin has gone says so, with a button to take it out.
- They're ChannelView's own windows, so they show while ChannelView runs
  (not from the rack).

## A plugin's own window in its panel (Pro)

A panel can show the plugin's own interface instead of ChannelView's
controls: the plugin's window sits in the panel, in ChannelView's row, a
popped-out panel, the rack and the TCP window's open row. Needs the **TS_FXFrame** extension
(see *Installing*); Windows, Linux and macOS.

- **Switch it** with the panel's plugin-window button (in its header):
  its controls, its own window, and cropped where it has a crop (below).
  The **TS_ChannelView_SelectedPluginOwnWindow** action does the same for
  the selected plugin (the panel last clicked), for a keyboard shortcut.
  Or right-click ▸ *Its own window* ▸ *In this panel*; *In every one of
  its panels* makes it that plugin's way everywhere, unless an instance
  says otherwise. How you last left a plugin is how its next new instance
  starts.
- **By default:** Options ▸ Panels ▸ *Plugin's own GUI* — *Off*,
  *Unmapped* (plugins without a layout of their own; ReaEQ, ReaComp, the
  Trimmer and the Rea plugins with canvases keep their panels) or *All*.
  ChannelView, the rack and the TCP window each have their own.
- **A plugin of a fixed size** has its window brought in to fit it, so its
  panel has no empty space round it (needs js_ReaScriptAPI); in the rack it
  sits in the middle of the column.
- **Its size.** On opening, a plugin that can resize fills the panel (the
  row's height; in the rack, the column's width). Drag the panel's right
  edge (in the rack, its bottom edge) to resize it; that size is kept for
  that plugin, ChannelView, the rack and the TCP window each their own.
  Double-click the edge to fill the panel again. One too big for its
  place scrolls in the panel.
- **The horizontal wheel** over a plugin scrolls the row, as over the
  rest of ChannelView.
- **Typing and undo.** A change you make in the plugin is an undo point,
  as in REAPER's own window. A plugin whose typing REAPER's shortcuts
  take: right-click ▸ *Its own window* ▸ **Send all keys to the plugin**
  (for that plugin, every instance), and keys go to it while it has the
  keyboard focus, Space included. Floated, it's the same: ChannelView turns
  on REAPER's own *Send all keyboard input to plug-in* for it.
- **Float** opens the plugin in REAPER's own floating window, where
  typing into it and undo are REAPER's own; every panel showing it shows
  its controls meanwhile. Close that window, or Float again, or the
  panel's plugin-window button, and it's back in its panel.
- **One place at a time.** A plugin's window shows in one of ChannelView,
  its popped-out panels, the rack and the TCP window: the last one you
  showed it in. The others show its controls, and their plugin-window
  button brings it there.
  ChannelView Strip (below) comes first: while it shows a plugin, the
  others show that plugin's controls.
- **A JSFX without an interface of its own** (only REAPER's sliders)
  shows its controls: there's no plugin-window button for it, and Float
  opens REAPER's window.
- Plugins you've just left stay open, hidden, for two minutes (the 8 most
  recent), so going back to a track is instant.
- **REAPER's "Only allow one FX floating at a time"** (Preferences ▸
  Plug-ins) is turned off, and kept off: each plugin shown in a panel
  keeps one of REAPER's floating windows, hidden.

**Linked: macros and modulators on its window**

ChannelView can't draw over a plugin's own window, so its links sit in a
strip under it, **Linked** (only while the panel shows the plugin's
window or its crop).

- **Link by touch:** drop a macro's or modulator's ◯ on the panel, or
  **+** in the strip and pick one. The panel's edge takes the source's
  colour and the strip asks you to move a control: the next control you
  move in the plugin is linked. Click the strip or press Esc to cancel.
- This works in popped-out panels too, and from the Macros and
  Modulators of the rack or the TCP window onto a plugin in another of
  them.
- **Each link** is an entry: the source's dot, the parameter, a bar of
  where it is now, the source's name. Hover one for a line back to its
  source; hover a source's ◯ to light its entries; move a linked control
  and its entry lights. Alt-click an entry to unlink it.
- **Click an entry** for its settings: the **Range** bar (a modulator: at
  rest and at full; a macro: at 0% and at 100%; drag an end, or between
  them to move both), then *Invert* and *Bipolar* (a modulator) or *Swap*
  and *Whole range* (a macro), *Unlink*, and × to go back.
- **Many links:** a source with several folds into a chip (click it for
  its links), and **+N** shows them all.

**Cropped: a part of its window**

A panel can show just a part of the plugin's window: one module of a
channel strip (VMR, MixBox, InfiniStrip, Omni Channel), so modules from
several plugins make a strip of your own.

- **Set crop…** (right-click ▸ *Its own window*): the whole window shows
  with rulers above and beside it. Drag the amber markers to move an
  edge, or the shaded band between them to move the crop; while you drag
  (or hold Shift) the plugin is cut to the crop. Ctrl drags finer; the
  arrow keys nudge the edge last touched (with Shift, 10 pixels).
- **For:** *This preset*, *Choose presets…* (tick the ones it's for) or
  *Every preset* (one crop for all of them). Then *Apply*.
- **The plugin-window button** then goes round its controls, its own
  window and cropped (amber). The crop follows the preset: load another
  and its crop shows, or the whole window when it has none.
- **Presets** saved from the panel's preset bar keep the crop showing;
  renamed, the crop goes with the name; deleted, it goes too.
- **Cropped: zoom to fit** (right-click ▸ *Its own window*, for each
  plugin): the plugin is asked for a bigger window, so its part fills the
  row's height (in the rack, the column's width). For plugins that zoom
  evenly.
- **At another size** (the plugin's own zoom) a crop doesn't fit: the
  whole window shows, with a red dot on the button, until you set it
  again.
- **Clear the crop** forgets the crop of the preset loaded.
- Not in ChannelView Strip; Float always shows the whole window. Crops
  are kept for every project, in `TS_ChannelView_Crops.ini` beside your
  layouts.

**Known limits**

- Windows (64-bit), Linux (x86_64; tried on Ubuntu 24.04, X11 and
  Wayland) and macOS 11 or later (Apple silicon and Intel).
- On Linux, Cockos' own plugins (ReaEQ and the like) and JSFX interfaces
  sit in a window of their own over the panel: it hides while
  ChannelView's window is being moved, and can flicker as it opens. Other
  plugins are part of ChannelView's window, as on Windows. The horizontal
  wheel over a plugin stays with the plugin.
- ChannelView draws nothing over a plugin's window (its macros and
  modulators link through *Linked*, above), and its tooltips go under it. A menu over a plugin hides it while
  the menu is open.
- Typing into some plugins (Softube's, for one) works only in REAPER's own
  window, even with *Send all keys to the plugin*: use the panel's Float
  button for those.
- The tilt wheel over a UAD plugin stays with the plugin (it uses it for
  its own controls), so the row doesn't scroll there.
- A plugin that changes its own size (on a preset, say) keeps that size
  as if you'd resized it.
- Plugins in a track's input FX or inside a container can open floating
  when a project loads.

## ChannelView Strip (Pro, Windows)

One dockable window showing the selected track's channel strip as the
plugin's own window: for projects with the same strip on most tracks
(InfiniStrip, Neutron, Nectar, an SSL or Plugin Alliance channel). Run
*TS_ChannelView_Strip* from the Actions list. Needs the **TS_FXFrame**
extension (see *Installing*).

- **Your channel strips:** ≡ ▸ *Channel strips…* — type a name, or part
  of one (any case; no "VST3:" or vendor needed), or *Add from list…* to
  pick an installed plugin. The first in the list that's on the track is
  shown; ↑ ↓ to reorder.
- **Follows the selected track.** With more than one listed plugin on a
  track, ≡ ▸ *Show the next match on this track*.
- **No strip on the track:** *Add ▾* offers your list; a name that matches
  several installed plugins opens a list of them.
- **Its size.** The plugin fills the window in proportion and stays in
  its middle, fitted again when you resize the window. Resize the plugin
  itself and that size is kept for it; ≡ ▸ *Fit to the window* goes back
  to fitting.
- **Header:** the track, the plugin, bypass, Float (out into a window of
  its own) and ≡ (*Run when REAPER starts*, *Dock*, *Close*).
- While the Strip shows a plugin, ChannelView, the rack and the TCP window
  show its controls.

## Comparing two plugins (Pro)

Hear two plugins side by side on the same signal, one at a time, before
choosing one. A panel's right-click ▸ **Compare with**:

- **Another copy of this one**, to try other settings.
- For an EQ, compressor or limiter with a canvas: those **ready to copy**
  (the same kind of canvas, an EQ's learned), and **Set one up ▸**, the
  others in its REAPER category. Picking one of those starts the compare
  and opens its canvas setup.
- **Any plugin ▸**: the whole plugin list, with a search box at the top
  (start typing; arrows and Enter pick).

The plugin and the one picked go into a container named *Compare*, with
ChannelView's switch after them. Both get the same signal and keep
running, so both meters stay live, and their latency stays lined up. In
place of the container's bracket, a bar:

- **A** / **B**: which is heard. It switches with a short crossfade. The
  one not heard is dimmed. *TS_ChannelView_CompareSwitch* does the same
  from a shortcut or a controller button.
- **Match level** trims B to A's loudness (K-weighted, over a few seconds,
  while there's sound), so neither wins for being louder.
- **Match GR** (two compressors or limiters) sets B's threshold, or its
  input, while playing until its gain reduction matches A's.
- **Copy A → B** (two EQs, compressors or limiters with the same kind of
  canvas) sets B as near A as it can go. Two EQs: B's controls are fitted
  to A's curve. Compressors and limiters: control by role, in real units,
  attack and release by their measured times. Threshold and makeup are
  left to the matching. Any other pair is compared by ear.
- **Blind** hides which is which in a shuffled order: the panels become
  boxes 1 and 2, with an ear on the one heard (click a box to hear it).
- **Keep A**, **Keep B** or **×** (keeps A) take the container apart and
  leave the one kept where the plugin was. Keeping a trimmed B asks what
  to do with the trim: fold it into B's makeup, keep it as a Volume
  Adjustment after B, or drop it.

One compare per track, saved with the project.

## The patch bay (Pro)

Rest the pointer on the track row's bottom edge, under its scrollbar, for
half a second and a small **Patch bay** chip grows up out of it; click it,
and the patch bay opens under the name buttons: every send as a cable. In
mixer view the strips and names lift to show it; in channel view the panels
do. *View ▸ Patch bay* turns it off altogether. The
actions *TS_ChannelView_PatchBay* and
*TS_ChannelView_TCP_PatchBay* open and close it from a shortcut, a toolbar
button (lit while it's open) or a control surface.

- Each track has an **IN** jack and an **OUT** jack (the master IN only);
  the audio device's outputs sit at the right end.
- A cable runs from the sending track's OUT to the receiving track's IN,
  in the sending track's colour, as thick as the send is loud: solid
  post-fader, dashed pre-fader, dotted pre-FX, faded when muted, amber
  when it lands on 3/4 (a sidechain). The selected tracks' cables are
  bright, the rest dimmed.
- Above the jacks, **rails**: each track's send to its parent, the master
  or its folder, one tier for each folder depth, ending in an arrow into
  the parent's IN. Drag a track's drop off the rail, or Alt-click it, to
  switch that send off (it shows hollow); click it, or drag it back onto
  the rail, to switch it on.
- **Drag** from a jack to another track's (OUT to IN, or IN to OUT: the
  jacks say which way the audio goes), or from an OUT to an output, and
  let go: choose the channels, the mode and the level, then **Connect**,
  or **Sidechain → 3/4**.
- Over a cable: what it is; the wheel sets its level (Shift: finer),
  Alt-click removes it. Grab a cable near one end (just off its jack) and
  drop that end on another jack to move the send there, its settings
  with it; drop it in empty space to remove it.
- A collapsed folder stands for the tracks folded inside it: their cables
  come from and go to its jacks, fainter.
- In mixer view the strips are dimmed and hold still while it's open. A
  click anywhere outside the bay, Escape, or moving the pointer away from
  the track row closes it. The pin at its bottom left keeps it open, and a
  pinned bay is open again next time.

**In the TCP window** the bay opens to the left of the track rows, from the
chip that grows out of the window's left edge when you rest on it;
the pin at the bay's top left keeps it open. Drag a cable past the top or
bottom of the rows and they scroll, faster the further you go; the cable
stays on its jack while its track is out of sight. The
jacks sit level with their tracks (IN above OUT), the rails run up beside
the rows, and the outputs' box is under the last track. The docker widens
to make room and REAPER's arrange view moves over; closing the bay gives
the width back. (The docker is widened by dragging its edge for you, so the
pointer jumps there and back.) The rows stay live: select a track to
brighten its cables. Moving the pointer out to the arrange view closes it,
and the wheel over the bay scrolls the rows.

## The overview in the TCP window (Pro)

ChannelView's TCP window can show every track's plugins beside its row:
settings menu ▸ **Overview**, or the **TS_ChannelView_TCP_Overview**
action (a toolbar button for it lights while it's on). REAPER's arrange
view moves over to make room. It works with ChannelView open or closed.
Drag the line between the tracks and the overview to share the window
between them; both widths are kept, through restarts.

**Click a row to open it.** The open row is ChannelView, in the TCP
window: the plugins' panels with every menu, editor and window
ChannelView has, brackets over containers and parallel plugins, shared
meters between panels, the + tile to add a plugin, and *Compare with* in
a panel's menu. Down its left the Console, DrumToolbox, fader, Macros
and Modulators panels, Sends and Receives at the far right; the fader
panel folds to a narrow strip from its header. Frozen plugins sit as
narrow strips where they were. Drag a panel's header along the row to
move it, onto another row to copy it there (Alt: move), or out of the
window to pop it out (*Pop out* is in its menu too; both need ChannelView
open, which draws popped-out panels). Alt+click a panel's name to take
the plugin out.

**The rows around it** are a lens, in whole rows of controls. Settings
menu ▸ **Lens size** sets the open row's neighbours to 1, 2 or 3 rows of
controls; **Minimum height** sets every other row: names, faceplates, or
rows of controls up to the lens size (the rows two away sit halfway
between). While a row is open the lens rows' heights are the lens's: only
the open row's own edge drags, and that height is kept for every open row
from then on (double-click it to go back to filling the view).

**With no row open**, set rows to the same steps yourself: the track
menu's **Height** (the tracks it's for, or *All tracks*), settings menu ▸
**All tracks**, or the actions *TS_ChannelView_TCP_Height_Names*,
*_Faceplates*, *_1Row*, *_2Rows*, *_3Rows* and *_Cycle* (names, 1 row,
2 rows), each for the selected tracks, and an *_All_* version of each for
every track. The actions work with the TCP window closed too.

- **Medium rows** show the panels themselves, header and foot hidden (the
  header slides in under the pointer; the foot stays hidden), only whole
  rows of controls (the wheel scrolls a locked panel a row at a time).
  Each panel is a **tile**: its name down a tab at its left (right-click
  it for the plugin's menu, Shift+click to bypass, Alt+click to take it
  out, drag to move it), and a canvas layout's canvas under the whole
  panel with its controls over its left side. Under 2 rows there's no
  header at all: the tab does its jobs.
- **A layout's 2 rows and 1 row forms** (Edit layout ▸ *Form*) are what a
  medium row 2 rows or 1 row tall shows; one not set up shows the whole
  layout, a row at a time.
- **Short rows** show each plugin's faceplate with its name, or a tile,
  with bypass and plugin-window buttons; "+3" says how many more there
  are. Click one to open the row.
- **The wheel** steps from track to track, the open row easing along;
  **Shift+wheel** scrolls a row sideways.
- Right-click a plugin on a medium or short row for a shorter menu: its
  window, bypass, offline, collapse, move, duplicate, insert a plugin
  before or after it, remove it.

**The track's side** of the open row lists its chain (click to scroll to
a plugin, the dot bypasses; red while a plugin or the whole chain is
bypassed). Down its left, the chain's own glyphs as ChannelView's header
has them: **FX chain bypass**, **Load FX chain**, the chain's
**oversampling** and **Freeze**. The pin at the bottom left (REAPER 7.83
and later) pins the track to the top of the arrange view, or unpins it; a
medium row has it too. The master, and a track pinned to the top, open at
full height in their band.

**The rail** at the start of the open row, before its panels, keeps its
place while the row scrolls: **Probes**, **Trimmer** and **MIDI learn**
(which slides the MIDI learn bar down over the top of the overview), then
which panels the open row shows (Desk & Tape when there's no console
yet; DrumToolbox only on a drum's tracks), each in its own colour, lit
while on. Right-click the rail or the chain's glyphs to choose which show.

**Under the chain**, where there's room, Track Analyser's two views of the
track, from its probes (TS_TrackProbe 2.9.0 or later: reopen a project
after updating):

- **Spectrum:** what goes into the chain in grey, what comes out in front.
  Pick a track on its header to compare with, and the bands they share
  show red inside the spectrum (the lamp turns that on and off).
- **Dynamics:** the waveform going in (grey, outlined) and coming out,
  with each plugin's gain reduction hanging from the top and a bar each
  at the right. Its window is a number of beats, held to the beat so hits
  land in the same place, or a number of seconds, running free.
- **Smoothing and a crosshair.** Options ▸ *TCP window* ▸ *Panels* ▸
  *Under the chain* has each view on a row of its own, its tick and
  **Smooth**: *Off*, *Light*, *Some* or *More*. With the pointer over
  either view, a crosshair and a box say what's there: the frequency and
  the levels before and after on the spectrum; the moment, the levels
  before and after and each plugin's reduction on the dynamics.

Both show one over the other when there's room, else tabs choose; each
folds from its header, and ↗ opens Track Analyser. Options ▸ *TCP window* ▸
*Panels* ▸ *Under the chain* turns either off. With fixed lanes showing, a
track's lane buttons sit at the overview's far right. The overview keeps
its own layout pick for each plugin, apart from ChannelView's and the
rack's.

**Comparing blind**, the overview keeps it blind: medium rows show the
numbered boxes, short rows numbered tiles (click one to hear it), and
the chain list says *Blind 1* and *Blind 2*.

The overview's toolbars: with it on, the TCP window's toolbar stops where
the rows end and **Overview toolbar** takes the room over the overview;
the footer toolbar splits the same way, with **Overview footer toolbar**
under it. Both are action bars like any other.

## Freeze

The **❄** button in the header (ChannelView and the rack) freezes the
track with REAPER's own freeze: **Freeze track**, **Freeze up to** the
selected plugin (click its panel first), and **Unfreeze**. The freeze is
stereo. Frozen plugins stay where they were, as ice strips at the start of
the chain; in the rack, a *frozen above* line with an Unfreeze button sits
under them. Click a strip for the same menu. The button is lit while the
track has frozen plugins. The tablet page has them too (see *On a tablet*).

ChannelView's own plugins are never frozen: the probes and ChannelView
Modulators move to just after the plugins being frozen, so they go on
measuring and modulating the live chain, and go back to their places at
any unfreeze, ChannelView's or REAPER's own. With *Freeze up to*, the
plugins after the chosen one are taken offline while REAPER freezes and
put back online when it's done. REAPER's freeze includes the track's
receives.

## Ganging

Select six tracks, touch one, and all six follow. `TS_CV_Gang.lua` is the
layer between a control deciding what it wants and the tracks that end up
with it, and it draws nothing and knows nothing about ImGui.

Two kinds of edit. Mute, solo, record arm, phase, monitoring, automation
mode and collapse are **absolute** -- every ganged track takes the same
value, because there is no sensible "proportionally muted". Volume and
pan are **relative** -- every track keeps its own value and moves *by*
the same amount. Volume by the same ratio, which on linear gain is the
same number of dB; pan by the same offset, because a ratio would leave a
centred track centred however far you dragged. A balance you spent an
hour on is a thing you are trying to move, not a thing you are trying to
flatten.

Double-click is the exception inside the exception: unity and centre are
places rather than distances, so they set the whole gang *to* them.

An edit gangs only when the track you touched is itself one of several
selected. Touching an unselected track's fader while five others are
selected moves that one track -- you reached for it specifically, and an
edit that jumped to five tracks you did not touch is the kind of surprise
that ends in an undo and a lost afternoon. A track at -inf stays at -inf,
and a track that hasn't got the property at all (record arm on the
master, where REAPER answers nil rather than 0) is skipped rather than
written to.

Everything absolute goes through one function -- the Channel panel's
`set` *is* `G.set` -- so there is no control that quietly forgot.

A collapsed strip is the exception that proves the rule. Its ghost fader
lies right over the meter, so there is no background left to click -- and
selecting on the press would break a gang the instant you reached for the
level. `W.fader` therefore reports a press that was let go without ever
moving, on release rather than on press, and the collapsed strip selects
on that. Click picks the track, drag rides the level.

Grabbing a control does not select the track. That is REAPER's own
behaviour, and it is the one that works: select three tracks to gang
them, reach for a fader, and a select-on-touch would throw the other two
away before the move started. The select target is the strip's background
button, submitted before everything else, so a knob or a fader under the
pointer swallows the click; the header, the meter and the space around
things fall through to it. That is also why the meter's tooltip hovers by
rectangle rather than hanging off an invisible button -- a button is an
item, and an item over the meter would eat the click the background needs.

## The level meter

The dB ladder is printed over the bars rather than in a gutter beside
them, which is what lets the bars have the meter's whole width. One
fixed ink would need a gutter -- any single colour is unreadable over
signal for half its range. Each figure instead asks
whether the bar directly behind it is lit at its own level and takes dark
ink if it is, light ink if it is not. That is one comparison and one draw
per figure, which is the part that matters: thirty strips redrawing five
figures sixty times a second leaves no room for haloes or outlined text.

The figure itself is centred, with a dash reaching in from each edge. A
centred figure straddles both channels, and the two are not always lit to
the same height, so it is drawn twice -- each half clipped to one channel
and inked from that channel. Taking one ink from the louder bar would
lose half the glyph into the quieter one's unlit bar every time the two
sat either side of a mark, and two draws with two clip rects are cheap
next to that. The dashes sit squarely on one bar each, so they simply ask
it.

The two inks are theme colours, not fixed ones, and a test measures that
they straddle the bar colours by a comfortable margin in luminance. A
palette entry is data, so nothing in the code would otherwise notice a
theme change that made the scale invisible.

Both figures under the meter are held and both are per channel, one
column under each bar. The RMS figure holds with the same hold and fall
as the peak one: a live figure changes sixty times a second, and beside
one that does not, neither reads well. The moving strip beside the bar is
live -- that is what a strip is for, and what a figure is for is
catching a value and keeping it still long enough to look at.

The bars themselves hold REAPER's peak for a quarter of a second and fall
20 dB a second from it, so a steady tone reads as a steady bar rather than
one that dances with the wave.

How many bars get drawn comes from the track's own channel count, capped
at two. REAPER never takes a track below two channels, so this always
answers two in practice -- which is also what REAPER itself draws for a
mono track, and matching it is deliberate. A mono source on a stereo
track has a silent right channel and ought to look like it.

Peak hold is kept per channel and drawn per channel, each line only as
wide as its own bar: one line across the whole meter is the louder
channel's peak printed on the quieter one's bar, which is a statement
about the right channel that happens to be about the left. Each line also
stops at the RMS hairline instead of running over it -- peak and RMS are
two readings of the same channel, and a hold line laid across the strip
hides whichever one you were looking at, so each gets a lane of its own. The readout
under the meter still takes the higher of the two, because one number for
the strip is what a readout is for. The RMS hairline beside each bar is a
fixed few pixels (`C.RMS_STRIP_W`) rather than a share of the bar width --
a proportion stops being a hairline as soon as the bars get wider.

## Selection marks

The selected strip is outlined in a brightened version of its own track
colour rather than in one accent colour for every track (`C.SEL_OUTLINE`,
`"track"` or `"accent"`). It has to be brightened rather than used
straight: on the selected strip the fill is already that colour, so the
outline would have nothing to stand against.

## Collisions (Pro)

The track buttons can mark the tracks that share the space of the one
you're looking at (in mixer view, the selected track): right-click a
track button ▸ **Collisions** ▸ *Bands* or *Dot* (*Off* to stop).

- **Bands:** ten small bars along the top of a track's button, low to
  high, each as strong as that track shares this one's space there.
- **Dot:** one mark in the button's corner, as strong as its strongest
  band.
- **Hover** a marked button for where and how often: "Keys and Vox share
  1.1–3.6 kHz, most of the time".

In each band, a mark is the stronger of how close the two tracks' levels
are where both are there (the same level marks solid, 20 dB apart nothing)
and how far the other covers this one (Track Analyser's masking model, so a
track buried under a louder one marks fully). Then:

- **How much of the time:** counted over the moments the track in view
  is sounding in that band. Viewing a kick, a bass under every hit marks
  within a few hits; viewing the bass, the kick (there only on its hits)
  marks less. A clash that stops fades over a few seconds of playing;
  stopped, the marks stay as they were.
- **Lows to highs at mixing levels:** a band counts when it's within 35 dB
  of the track's loudest at that moment, so a kick's and a bass's lows
  count and a noise floor doesn't.
- **The bands that matter:** a band weighs fully near a track's own
  loudest bands and nothing 24 dB under them, so the marks keep to the
  frequencies the two tracks are about, not every band both touch.
- **Every listed track** against the one in view, not one you pick.
- **Panning:** a track panned to one side shares half as much with one in
  the centre, and nothing with one on the other side.
- Each track at its fader; muted tracks, and the track's own folder
  parents and children (they carry it), are left out.

Collisions hears each track through its probes (TS_TrackProbe 2.8.0 or
later). Turning it on offers a probe pair to the listed tracks without one
(asked first), and the menu offers it again for tracks added later. A
track without probes says so on hover. Reopen a project after updating,
so its probes are the new ones.

## What it does

* **Channel** pinned hard left — pan across the top, then the fader (with a
  unity detent marked either side of the slot) and a labelled level meter
  taking **half the panel's width each**, each with its own readout
  underneath: fader dB on the left, peak hold and RMS on the right. Mute,
  solo, phase and monitoring sit in a button grid at the bottom, with
  **record arm on a full-width row of its own** — it's the one you hit in a
  hurry and the one whose state you check from across the room. Right-click
  the pan knob for the track's **pan mode** (REAPER's own: Stereo balance,
  Stereo pan, Dual pan, or the project's default): Stereo pan shows Pan and
  Width, Dual pan Left and Right, as two knobs when the strip is wide enough
  and as one concentric knob (the middle the first, the ring the second)
  when it isn't. It sits outside the scrolling row on purpose: the fader is the one
  control you reach for regardless of which plugin you were looking at.
  Collapses to a bar like any panel, keeping the meter, mute and solo
  reachable. Monitoring cycles – / IN / AU and shows *auto* in its own
  colour — auto is a different behaviour from input monitoring, not a
  stronger one, so the same green would read as "on, but more".
* A **routing button** on the Sends header — opens REAPER's routing and
  I/O window for the track, with the same three lamps as its mixer button:
  parent/master send, sends out, receives in. It stays there when Sends
  is folded away. An unlit lamp is drawn
  rather than omitted, because three slots that are always there say
  *which* one is missing, where two lines and a space only say "two of
  something". There is no API that takes a track, only an action for the
  last-touched one, so the track is selected first — and only if it isn't
  already, since clobbering a multi-track selection to open a window would
  be a poor trade.
* **Sends** pinned hard right — laid out on **the same grid the plugin
  panels use, in double-width cells**, so a send lines up row-for-row with
  the parameters beside it. The destination's colour is a bar down the LEFT
  edge, the way a mixer marks a strip, with its name across the top of the
  cell, the level knob under it and mute / sidechain / pre-post to the
  right, centred on the knob's face. The
  `+` tile is simply the next cell on the grid rather than something bolted
  on the end. The add menu lists **every** track — the one you're sending
  from is disabled rather than dropped, because a number missing from the
  middle of the list reads as a bug in the list — and respects both spacer
  tracks and REAPER's own TCP spacers (`I_SPACER`) as gaps — as does the
  track strip along the bottom, which draws a hairline down the middle of
  the gap: the gap alone reads as a gap between two buttons, the rule says
  somebody meant it. Grouping you set up in the project is worth something
  in every list that shows the project. The add menu hovers the same way the
  insert one does: **Direct** or **Sidechain** first, then the project's
  tracks with a colour swatch each. Sidechain lands on channels 3/4 and
  widens the destination to four channels if it needs it — REAPER won't,
  and a sidechain send into a two-channel track passes no audio. Right-click
  a send to switch it between direct and sidechain, or remove it.
* A **header bar**: on the left the **☰** menu (*View*, *Layouts*, *Web
  companion*, *Desk & Tape…*, *DrumToolbox…*, *Options…*, *Dock* and
  *Run when REAPER starts*) and the view toggle, then
  the **MIDI learn** and **Probes** buttons; the track's colour chip, number
  and name **centred**; and on the right **OS**, the FX chain button and the
  **FX chain bypass** — which bypasses every plugin on the track at once, a
  different thing from bypassing one panel, and belongs where it's always
  visible. While the whole chain is bypassed the header glows red along its
  bottom edge and every panel says BYPASSED (in the rack, the overview,
  pop-outs and the web companion too). The bar's height comes from `C.MENU_PAD_Y`; see *Header
  height* in `dev/NOTES.md` for why that is the only number that moves it.
* **Run when REAPER starts** under **☰** — see below; it edits
  `Scripts/__startup.lua`, carefully.
* One panel per plugin on the selected track, REAPER 7 FX Containers
  expanded so nested plugins get their own panel too.
* Each panel header has the chain position, the plugin name, and four icon
  buttons: collapse, bypass (power), float (opens the plugin's own window)
  and the panel menu. The **TS_ChannelView_FloatSelectedPlugin** action
  does what float does, for the selected plugin (the panel last clicked,
  outlined), so it can go on a keyboard shortcut or a toolbar button.
* **Float plugins without controls** (Options ▸ Behaviour): a plugin whose layout has no
  controls — an instrument you'd rather play from its own window, say —
  opens its own window when you come to its track, a moment after so
  stepping through tracks doesn't flash windows open, and closes it when
  you move on. While it's open, a **pin** in its panel's header keeps it
  open across track changes. A window you opened yourself is never closed,
  and one you close stays closed until you come back. The rack has its own
  setting.
* **Drag a panel by its name** to reorder the chain, into and out of FX
  containers too: dropped on the left half of a panel it lands before that
  plugin, on the right half after it, in that plugin's container. A blue
  line shows where it will land (violet when it's going into a container);
  the move goes through REAPER's undo.
* **Drag a panel onto another track** in the track list along the bottom
  to copy the plugin there, with its settings, to the end of that track's
  chain. The track it'll go to is outlined. Hold Alt as you let go to move
  it instead. One undo step.
* **Alt+click a panel's name** to remove the plugin from the chain, as in
  REAPER's FX chain. ChannelView asks first; Undo puts it back.
* **Shift+click a panel's name** to bypass the plugin, or bring it back,
  as in REAPER's mixer.
* **A bypassed plugin's panel** is darkened with **BYPASSED** across it,
  and its controls are locked until you switch it back on (its header and
  power button still work). The web page shows it the same way.
* **Parallel FX and containers.** A bracket over the panels marks what runs
  together: a parallel group (marked `||`) and each FX container (marked
  with a small square, in a colour of its own). Panels only drop as far as
  their own brackets need. A panel's menu ▸ **Route** sets how a plugin is routed
  against the one before it — *In series*, *In parallel with previous*, or
  *In parallel, merge MIDI* — and *Put in a new container* wraps it in one.
  Click a container's square for its menu: bypass it, set its routing, add
  a plugin into it, unpack it (its plugins move out to where it was),
  remove it, or save it as an FX chain. *Move left / right* and *Remove*
  work anywhere in the chain.
* **Knobs on a container.** Right-click a control on a plugin inside a
  container ▸ *On its container* (or *On the outer container*, when it's
  nested) and it shows on the container's own panel too, at the head of
  its bracket: turning either turns both. These are REAPER's container
  parameters, so they're saved with the project and go with the container
  into an FX chain or a track template. Each control that's on a container
  has a corner in the container's colour on its plugin's panel. A macro or
  modulator on it shows its reach on both knobs, and can be dropped on,
  or adjusted from, either. On the
  container's panel, a control's right-click ▸ *Take off the container*
  (*Hide from the container* when a macro or modulator drives it: the
  link runs through that container parameter, so REAPER keeps it).
  A parameter mapped in REAPER's own container window shows there as well;
  the ones a macro or modulator link passes through stay off unless you
  put them on. The container's menu ▸ **Fold to its panel** leaves just
  that panel in the row, standing for everything inside (its bracket says
  how many); *Unfold* brings them back. The web companion (Pro) shows a
  container's panel and its corners too, and its container sheet folds
  and unfolds it; putting a control on a container is done here, on the
  desktop. A container panel's layout and looks are shared by every
  container with the same name and the same knobs on it, so one inserted
  again from an FX chain or a track template, or on a copied track, looks
  the same. Rename it in ChannelView and its layout goes with the name.
* **Oversampling.** REAPER's own, set from ChannelView: **OS** in a panel's
  foot oversamples that plugin, a container's menu ▸ *Oversample everything
  in it* does a container, and **OS** in the header bar does the whole
  chain. The choices are REAPER's — *up to* 96, 192, 384 or 768 kHz — each
  with what it means at the rate you're running (at 48 kHz, up to 192 kHz
  is 4x; at 96 kHz it's 2x). While it's on, the switch is lit with the
  factor (a collapsed panel and a container's bracket show it too), so you
  can't miss it. Outlined **OS** means the plugin is oversampled from
  around it (its container or the chain), or is set to a rate REAPER
  already runs at. REAPER applies a change when playback next starts.
* **Auto-hide this header** (View): for a small screen. The panels take
  the header's room, and the header slides out over them while the
  pointer is at the window's top edge (a short line marks it), staying
  while you're on it or in one of its menus. The rack has its own setting.
* **A short fader panel.** When the panel is too short for the fader to
  be of use, the volume becomes a knob with the level meter as a ring
  round it (left inside, right outside, a tick at the peak hold).
  Double-click it for unity, right-click for the fader's menu. Shorter
  still, the pan knob goes and the volume takes its place.
* **Strip width.** Options ▸ *Faders & strips* sets how wide the
  fader panel, every mixer strip and the track name buttons are (the
  *Default* row, 72 to 240 px, 112 to start), and folder parents, VCA
  leaders and FX returns can each have their own. The meter grows and
  shrinks with it, the fader a little; collapsed strips keep their width.
  The web companion follows.
* **Offline.** A panel's menu ▸ *Set offline* unloads the plugin — unlike
  bypass, it frees its CPU and memory — and the panel's header and foot
  turn steel blue, with *Bring online* where its controls were.
* **A sidechain into a container.** A container passes only two channels
  in until it's widened, so a compressor inside one never hears a
  sidechain on the track's 3/4. When that's the case, the plugin's menu
  offers *Pass the sidechain into its container*, which widens it.
* **Collapse a panel to a bar** (the chevron, or double-click the name) —
  a narrow vertical strip with the name running down it, keeping bypass and
  float reachable. Collapsed state is per FX instance and saves with the
  project, so collapsing the reverb on the drum bus leaves the vocal's
  alone. ChannelView also remembers it per plugin: a plugin you last left
  collapsed comes in collapsed when you add it to the track you're on.
* **(Pro) ReaComp** gets a panel of its own, as ReaEQ does: a transfer curve
  you drag. The threshold is a line across it (drag it up or down); the
  grips on its edges widen the knee, which turns the line into a band as
  wide as the knee and rounds the curve's corner; the curve's right-hand
  end sets the ratio (flat at the top is ∞:1). The dotted line is where the
  signal would go uncompressed, and the faint amber wedge between it and
  the curve is the reduction. Behind the curve are the plugin's level and
  gain reduction over the last few beats on the same dB scale, and a
  **live dot** shows where the signal is on the curve right now, with a
  short tail: a hit lands on the dotted line and sinks onto the curve at
  the attack speed, and drifts back at the release speed. At the foot,
  attack, release and pre-comp are an **envelope** — the reduction rising
  over the attack and falling straight into the release from the moment
  the signal crosses the threshold (the dotted tick). Drag the top node for
  attack, the end node for release, and the start node back before the
  tick for pre-comp (ReaComp's lookahead, which adds that much latency);
  **A** is auto release. Wet, dry and auto make-up sit beside it, the
  reduction and output meters run down the right, and the **detector** —
  main input or sidechain, RMS, its low- and high-pass, and headphones to
  hear what it hears — is in a drawer underneath. The level history and the dot come from the track's
  TS_TrackProbe pair, connected while the panel is open. ReaComp's *Limit
  output* switch isn't one of its parameters, so the panel can't offer it.
* **Duplicate** a plugin or a container from its menu: a copy, settings and
  all, in the slot right after it.
* **Parameter modulation.** Right-click a control ▸ *Parameter
  modulation…* opens REAPER's Parameter Modulation / Link window for that
  parameter (ticked while its modulation is on). A control with REAPER's
  own LFO or audio follower on shows a mark — a dot in the middle of a
  knob, a corner on a button, dropdown or fader — in the accent colour, or
  black or white where the accent wouldn't show. A control driven by a
  macro or modulator shows that instead (see *Macros and modulators*).
* **Automation lanes.** Right-click any control ▸ *Automation lane* shows
  its lane in the arrange view (ticked while it's showing, with *has
  automation* beside it when it has some), and *Remove the lane* takes the
  lane away, asking first if there's automation on it. An XY pad or a
  concentric knob has one of each for its two parameters. The Channel
  panel's fader menu has *Volume automation lane*, a right-click on its pan
  knob *Pan automation lane* (and *Width*, or *Left pan* and *Right pan*, as
  the pan mode has them), and a ReaEQ band's menu *Automation lanes ▸
  Frequency / Gain / Q*. REAPER switches a parameter's modulation on when
  it makes a lane for it, which holds the control where it is; ChannelView
  switches that straight back off.
* **FX chains.** The chain button in the header, left of the FX bypass,
  loads an FX chain onto the track — after its plugins, or with *Replace
  the existing FX* ticked, in their place (the probes, Trimmer and
  ChannelView Modulators stay); it can also **save this track's chain**
  under a name of your own (in a folder of your FXChains folder, if you
  like) and **delete** a chain. A container's menu saves just that
  container as a chain. They're REAPER's own `.RfxChain` files, so REAPER's
  FX browser sees them too.
* **Add a plugin** from the dashed `+` tile at the end of the row (adds to
  the end), or a panel's menu ▸ *Insert plugin before / after* to land it at
  a specific slot. Both open a **cascading menu** — Recent, All plugins,
  Folders, Categories, Developers — navigated entirely by hovering, with the
  plugins themselves at the last level. "All plugins" is split by initial so
  no one submenu is a scroll marathon, and a submenu's contents are only
  built when it opens, so a large collection costs nothing until you look at
  it. Every entry is prefixed with its **format** (VST3, CLAP, JS…) in a
  fixed-width field, which lines up down the list and tells apart the two
  entries a plugin installed in more than one format produces — they
  otherwise have identical names.

  **Favourites**: click the ☆ beside a plugin's format to make it a
  favourite (★); click again to take it off. Favourites come first in the
  list and in searches, have their own *Favourites* submenu and filter, and
  the web page's plugin picker shows the same stars.

  **Scan for new plugins**, at the foot of the menu, runs REAPER's own scan
  from its FX browser and reads the list again when it's done. Without
  js_ReaScriptAPI (or on a Mac), it opens the FX browser for you to press
  F5 there; the list is read again when you close it.

  A plugin you've taken out of its developer in REAPER's FX browser
  (right-click ▸ *Remove from developer*) is left out of the menu and the
  search too, so one gesture hides it everywhere; one already on a track
  keeps its panel. Shell plugins such as Waves are matched to REAPER's
  developers, categories and folders build by build. **Developers** are
  exactly REAPER's list: JS effects have no developer there, so they are
  found through All plugins, the search and your folders instead.

  **FX folders** are REAPER's own (the ones its FX browser shows), and the
  menu edits them: right-click any plugin for *Add to folder* (or a new
  folder, named on the spot) and *Remove from folder*; right-click a folder
  in *Folders* to remove it (its plugins stay installed), or use *Remove
  this folder…* inside it; the name box and **[+]** at the foot of the list
  make a new one. A backup of REAPER's folders file is kept before each
  change. **Smart folders** (a saved search in REAPER's browser) list
  every plugin their search matches, as REAPER's do: words all present,
  *OR* between alternatives, *NOT* to leave out, "quotes" for a phrase.
  They're searches, so plugins aren't added to or removed from them. To
  make one, type a search and pick *Save as a smart folder…* (in the
  search dialog, *save as smart folder*): name it, adjust the search, and
  the window lists what it will match. Right-click a smart folder, or open
  it, for *Change its search…*. REAPER's own browser picks up a new one
  when REAPER next starts.

  The menu's first item opens a **search dialog** for when you know the name
  and typing is quicker: any words you type must all match somewhere in the
  name, format or vendor, so `fab sat` finds FabFilter Saturn. It carries
  the same Folders / Categories / Developers filter, and filter and search
  compose — pick FabFilter, type `pro`, get the Pro- series. Arrows move,
  Enter adds, and the last ten you added sit at the top. The search box at
  the top of the menu itself works the same way: type, Up and Down to pick,
  Enter to add. It keeps the keyboard while the menu's open: typing with a
  category open types there.

  A plugin with presets (your own and its factory ones) has a ▸ beside
  it: point at it and pick one, and the plugin is added with that preset
  loaded. A click on the name adds it as it loads. The search dialog has
  the same choice beside *Add*, and so has *New track with plugin*.
* **Gain reduction meter** — a full-height strip down the edge of the panel
  for plugins that report GR to REAPER. Turn it on per plugin (panel menu,
  or the editor) and it saves with that plugin's layout like everything
  else. It costs 14px, not a whole 58px column, and it stays visible when
  the panel is collapsed, so a folded-down chain still shows which
  compressor is working. On a track with a TS_TrackProbe pair it shows the
  *Measured* reading once the plugin's zero is measured, or *The plugin's
  own* figure: the drop-down next to the tick in the editor, for every
  plugin that reports its own (many read 1–3 dB high, by our tests). A
  gate or expander keeps its own figure (shut on the quiet test signal
  the probes use, it can't show its zero), and so does a multiband
  compressor, de-esser or dynamic EQ, whose reduction is in a band, not
  the whole signal. Either figure is read as a meter reads: the most it
  reached over the last 0.3 s, then falling no faster than 15 dB a second,
  so a reduction that moves with the wave (a low note, a fast detector)
  holds steady at its peak, the plugin's window open or shut.

  ReaComp is the plainest case. The figure it reports is its reduction at
  the moment REAPER asks: with a fast attack and release on a sustained
  low note, that rises and falls with every cycle of the wave, so read
  many times a second it jumps about, which the hold above steadies. It
  also reports a little more with its window open than shut (about 1 dB
  in our tests, on the same audio): that is ReaComp's own figure, and
  ChannelView shows what it's given. A compressor that reports a smoothed
  figure (Pro-C 3, say) does neither. On a track with probes, *Measured*
  reads the same with the window open or shut.
  The held peak sits under the bar as e.g. `6.4 dB`,
  in a smaller face so the bar itself stays thin — stacking the value over
  the unit when the space is too narrow for one line, as in a collapsed
  panel.

  The per-plugin range is a **minimum, not a ceiling**: if the plugin pulls
  down harder than that the scale steps up a ladder (6/12/20/30/40/60 dB)
  and steps back once the peak has stayed low for a few seconds — so a
  meter set for gentle bus compression still tells the truth when something
  slams, without the scale flickering on every transient.
* **Dividers** — a rule between groups of controls inside one panel, for
  separating an EQ section from a dynamics section. A divider **splits the
  panel into sections**, each laid out in its own block of columns, so
  whatever follows one always starts a new column — however the previous
  section ended, part-filled, padded with gaps, or exactly full. The rule
  itself is a narrow gutter rather than a cell, and is vertical in either
  flow. Its "Line" switch in the editor turns the rule off while
  keeping the column break, for spacing two groups apart without a
  visible line between them.
* **Half-gap** — a control type that staggers whatever comes after it
  half a row down, to mimic the staggered knob layouts some hardware
  (and hardware-emulation plugins) use. It costs no cell of its own —
  it's pure vertical offset for the next control — and, like a divider,
  it's a column-flow feature only.
* **Remove a plugin** from a panel's menu. One undo step, no prompt — same
  as deleting from REAPER's own FX chain.
* *Options ▸ Panels ▸ Panel alignment* centres the panels instead of
  packing them left.
* *View ▸ Macros*, *Modulators*, *Sends* and *Receives* show or hide those
  panels; a hidden one gives its room to the plugins.
* *Options ▸ Colour* has a **Hue** slider: the whole palette is generated
  from one hue, so it can be brought into line with a REAPER theme without
  picking thirty colours. Bypass and warning colours deliberately don't
  follow it, and lightness never changes — the contrast relationships are
  what make it readable.
* The selected track's colour runs as a hairline along the top and bottom of
  the window, with a colour chip and the track's number and name at the top
  right — in view wherever you happen to be looking.
* Knobs, buttons and stepped values write straight to the plugin's
  parameters — no JSFX in the chain, no parameter links, nothing added to
  your projects.
* What a panel shows is **saved per plugin**, so once DF-SMACK is set up it
  looks the same on every track in every project.
* Parameters can be given an **alias** — your name for one of the plugin's
  parameters, which follows it everywhere rather than being tied to one
  knob. Right-click a control and set it there, or use the editor.
* The strip along the bottom mirrors REAPER's track selection both ways.

## The Trimmer (Pro)

ChannelView's own first-in-the-chain plugin (`TS_CV_Trimmer.jsfx`, shown as
**Trimmer**): two VU meters, a trim for each channel, and a low cut and a
high cut. The header's Trimmer button adds one with a click, after an ARA
plugin, the pre probe and the modulators; with one there, it's the menu.
*Add TS_CV Trimmer to selected tracks* does the same from the Action List.

- **Meters.** VU, after the trim and the filters, sine-calibrated: a sine
  at the 0 VU reference reads 0. The lamp lights when a peak goes over the
  peak ceiling. Right-click a meter: the 0 VU reference (−24 to −12 dBFS,
  or your own), *Set 0 VU to this level*, the peak ceiling, and *Set as
  default* for new Trimmers.
- **Trims.** ±24 dB, linked or not (the rings between them): linked, moving
  one moves the other by the same amount.
- **Auto.** Sets the trim from the track's items: their average on 0 VU and
  their peaks under the ceiling, whichever needs less, the loudest item
  deciding, inside the time selection when there is one. The items
  themselves aren't touched. *Auto trim TS_CV Trimmer on selected tracks*
  does a whole selection, or the session.
- **Listen.** For a track with nothing recorded: press it, play the
  loudest part, press Stop, and the trim is set by the same rule.
- **Filters.** 6 to 48 dB/oct, each off at the end of its range (low cut
  all the way left, high cut all the way right). Over the spectrum (the
  switch by the slope lists): drag a handle, wheel over it for the slope,
  or double-click the canvas to put the low cut (under 1 kHz) or the high
  cut there. With the spectrum off, two knobs.
- **Layouts of its own.** The panel menu's *Layout ▸ Copy to new layout*
  starts one from the Trimmer's panel: a stereo VU meter, the trims, Auto,
  Listen and the link, then the filters, each a control you can move,
  resize and style. *Add* has *Auto*, *Listen* and *Trimmer filters* for
  it, and its VU meters read the Trimmer's own meters, 0 VU and ceiling.
  The Standard layout stays the Trimmer's own panel.

## Desk & Tape (Pro)

**☰ ▸ Desk & Tape…** (or the *TS_ChannelView_ConsoleSetup* action) sets
up a console plugin and tape machines you own across the session and
keeps them in step. Gain staging sits at the top; below it, a **Desk** tab
for the console and a **Tape** tab for the machines. Each has its own
**Apply** (*Not applied* says something's waiting); closing the window
drops what wasn't applied.

**Gain staging.** Each track is brought to the level of whatever comes
first on it, the console or a tape machine (the *First stage* column says
which): *Into the first stage* for the session (RMS, and drums by peak),
and a *Gain Target* of its own for any bus or track. *Gain on* is where
the gain goes: **Item volume** (every item on the track by the same
amount, so their balance stays), the **console's input gain** (item
volume when a machine comes first), or the **Trimmer**. **Apply ▾** stages
the whole session, the selected tracks, the track in channel view or a
folder; *Only tracks not staged yet* leaves the rest as they are. ⟳ on a
row stages that track, *Stage bus* a bus's channels. A track with
Melodyne first is left alone: render it first.

**Desk.** Consoles: **Slate VCC**, **Waves NLS**, **RiverFlux RF-SUM** (its
five consoles as types), **Sonimus** (its A, N, S and T consoles as types),
**The Analog Molecule Deluxe with The Hot Summer
Plus**, and **The Analog Molecule with The Hot Summer**. Consoles that
aren't installed are listed greyed out.

- **Who's who.** A top-level folder is a bus, the tracks inside it are its
  channels, a top-level track with audio receives is an FX return. The
  Analog Molecule and The Hot Summer sum on a track named *SUM*, which
  Apply makes.
- **The tab.** Pick the console and the mix's type; each bus can have its
  own type (its channels follow it) and its own group, numbered 1 to 8
  (RF-SUM 1 to 64) on Apply where the console has groups. *Tracks* takes the whole session or
  the selected buses. The table shows each track's stage, type, in,
  group, channel number and gain. Apply places the stages, numbers the
  channels, routes and sets the types. **Check routing** looks again; a
  row's note says what's missing, with a button to fix it.
- **Another console, or None.** Applying a different console replaces the
  one that's there, after asking; *None* takes every console plugin out
  of the project, after asking. Leaving The Hot Summer sends its buses back
  to the master.
- **Waves NLS** and **RF-SUM** can go last on each channel (a summing box)
  or first (preamp colour): *Channel stage*.
- **RF-SUM** is a Channel on every track and one Desk on the master. A
  folder inside a bus is skipped (Apply takes its Channel off if it has
  one): the tracks in it have theirs. Audio on such a folder itself goes
  through no Channel. A bus
  has no plugin: it's a group on the Desk, and that group's strip (drive,
  width, fader, EQ) works on the bus's channels. Each channel gets its own
  *Card*, so no two are quite alike.
- **The Analog Molecule and The Hot Summer** have a row of their own: the
  engine, the crosstalk and The Hot Summer's flavours.

**Tape.** Multitrack style: a machine on every channel, as if each track
had been recorded to it. Machines: **Softube Tape** and **Dirty Tape**,
**Waves J37** and **Kramer Master Tape**, **IK Tape Machine 24, 80, 440
and 99**, **UADx Studer A800**, **Ampex ATR-102** and **Oxide**,
**u-he Satin**, and **Riverflux RF-A80**, **RF-37** and **RF-AT12**.
Machines that aren't installed are listed greyed out.

- **The mix.** *Machine*, *Position* (before the console's channel stage,
  or after it), *Speed* and *Tape* where the machine has them, *Noise* and
  *Wow/flutter* (off by default: each instance wobbles on its own, so
  tracks would drift apart).
- **Buses** can follow the mix, take another machine or have *No tape*;
  their channels follow. **The master** has its own mixdown machine (None
  to start).
- **Channels:** *In* and *Drive* of their own.
- **Drive** pushes a machine harder at the same level: machines that
  compensate for it themselves do, and ChannelView turns the others'
  output down by the amount each was measured to rise. **Off** is the
  machine's bypass (or Thru on UADx), so the latency stays the same.

**Following the session.** A track added later gets its stages, a track
moved to another bus takes that bus's type, group and machine. With
*Hide its plugins* on (each tab has one, off to start) the plugins are left
out of channel view's row and kept in their slots; with it off they show
there like any other, and stay where you move them. On the Tape tab it
covers the machine set up there: a tape plugin you put on a track yourself
keeps its panel and its place in the chain either way.

**The console panel.** With *Show on Strip* on, a console panel sits
before the fader in channel view. With a console and tape in the project
it has a **Desk** and a **Tape** tab; folded, its title names both.

- **Desk:** the type, **Drive**, *Console in* and **A / B** for the whole
  mix; *This channel* for the track it's showing (Sonimus's Fat, its
  and RF-SUM's low and high cut, NLS's Mic, the console's noise); with
  RF-SUM, **Weight** on every channel beside Drive, and under *Desk* the
  Desk's own Drive, crosstalk (*X-talk*) and supply sag (*Sag*), and under
  *This channel* the group it's sent to, which Apply keeps; and a
  row per bus with its type, in, group, noise and drive.
- **Tape:** the mix's machine with **Drive**, *Tape in* and **A / B**;
  *This channel*'s machine with its in and drive; a row per bus (its
  machine, in and drive); and the master's machine.

Its title follows the bus of the track it's showing, and its outline
lights while the console is in. The plugin button opens the console's own
window, or on the Tape tab the machine's. Fold it with the button in its
header. With The Analog Molecule and The Hot Summer, the triangle at its
right edge opens The Hot Summer's settings beside it.

## DrumToolbox (Pro)

With **DrumToolbox Pro** installed (its own ReaPack package; see the
[DrumToolbox README](../TS_DrumToolbox/README.md)), a drum's channel shows
its DrumToolbox panel after the console panel, before the fader, and
DrumToolbox's own plugins are left out of the plugin row, as the console's
are. Tracks DrumToolbox isn't working on show nothing new.

**☰ ▸ DrumToolbox…** opens DrumToolbox's window (ticked while it's open);
it's in the menu whenever DrumToolbox is installed.

## Macros and modulators

Two panels sit between the Channel panel and the plugins: **Macros** and
**Modulators**. Both start folded; click the header to open one. The
dashed tile at the end of each adds one, and the foot says how many of
the track's 16 macros or 8 modulators are in use.

They live in one small plugin, **ChannelView Modulators**
(`TS_CV_Modulators.jsfx`), which ChannelView puts on the track when you
add the first macro or modulator and takes off again with the last (unless
it has automation lanes). It sits at the start of the chain, after the
pre probe and behind an ARA plugin such as Melodyne, and is kept out of
the plugin row. Controls follow it through REAPER's own parameter links,
so the track plays back the same without ChannelView running, and every
macro and every modulator setting is a parameter you can automate, learn
to a control surface, or draw in a lane.

**Macros** are a knob, an on/off button, a fader, a dropdown or an XY pad
(which uses two macros, X and Y). Right-click a macro's name to rename
it, change its colour, change what it's shown as, open its automation
lane, see what it drives, or remove it. A **dropdown** has 2 to 8 named
choices, spread evenly (right-click ▸ *Choices…*); drop one on a stepped
parameter and it offers to take that parameter's own choices.

**Modulators** are an **LFO** (six shapes, a rate synced to the tempo or
in Hz, phase, depth, smoothing, and a trigger as an MSEG's), a **Follower** (the track's own
audio or its sidechain on 3/4, attack, release, floor and ceiling, or a
gate that's on above the floor) or **MIDI** (velocity, note, CC, pitch
bend or aftertouch, on any channel or one, with the note range, CC number
or a velocity hold as fits), **Steps** or an **MSEG** (below). MIDI passes
through untouched. Click a tile's
name to open its settings; every setting has a small lane button for its
automation lane.

**MIDI envelopes.** A MIDI modulator's second row of sources sets off an
envelope with each note in its range: **Envelope** (attack, decay, sustain,
release), **Env × vel** (the same, its peak the note's velocity) and
**Duck** (the envelope upside down: it dips on each note and comes back over
the release, for sidechain-style pumping). Drag the curve's three corners
(attack; decay and sustain; release) or turn the knobs under it.
**Retrigger** starts it again on every note; **Legato** only on a note
played after silence. **Exp curve** makes the decay and release fall away
rather than run in straight lines. Channel and Low / High set which notes
trigger it.

**Notes from another track.** *Notes from* at the foot of a MIDI
modulator takes its notes from any other track instead of this one's own:
a kick track ducking a bass, say. ChannelView adds a MIDI send (no audio)
from that track, on a MIDI bus of the modulator's own, and the notes stop
at ChannelView Modulators, so nothing else on this track plays them.
*This track's own* takes the send away again, and so does removing the
modulator.

**Audio envelopes.** A Follower sets off the same three envelopes from
its audio: **Envelope**, **Env × level** (its peak how loud the hit is,
full at the Ceiling) and **Duck**, in the row under Track / Sidechain
(click the lit one again to follow the level). It starts when the level
rises above the **Threshold**, holds at its sustain while the level stays
above, and lets go when it falls back below. **Retrigger** starts it from
nothing on every rise; **Legato** carries on from where it is when the
audio comes back while it's letting go. On *Sidechain*, a kick can fire
an envelope on a bass.

**Audio from another track.** On *Sidechain*, *Audio from* at the foot of
a Follower picks the track that feeds this one's sidechain: ChannelView
adds a pre-fader send (audio only) from it to this track's 3/4. Every
Follower on Sidechain hears it, and so does a plugin keying from 3/4.
*This track's sidechain (3/4)* takes the send away again; a sidechain
send you made yourself is left alone.

**Steps** plays a sequence you draw: up to 32 steps, each as long as its
*Step* (synced) or at a rate in Hz, forward, reverse, ping pong or at
random. Open its tile (it takes two columns) and drag across the bars to
paint them, or pick **Line** and drag a straight line across them; the
wheel over a step nudges it, a double-click puts it back. The dots under
the bars sit between the steps: click one to **join** the two steps
either side into one held step (again to split them), or drag along them
to join a run. **Bipolar** steps up and down from the middle. ◀ ▶ shift
the pattern a step; **Randomise** and **Clear**. *Glide* slides from one
step into the next, *Swing* lengthens every first step of a pair.
**MIDI out** sends the steps as well: **CC** (a controller number, on a
channel), or **Notes**, each run of joined steps one note, its height
across a range (From, To) kept to a scale and key, a step at the very
bottom a rest; *Gate* is how much of its run each note lasts, and every
note has the same *Velocity*. Notes play only while the transport runs,
out of the modulator plugin to whatever follows it on the track.
**Starts** is its trigger, as an MSEG's (below).

**MSEG** (multi-segment envelope) plays a shape you draw. Open its tile
and drag the points; double-click empty space to add one (up to 16) or a
point to take it away; drag the small circle half way along a segment up
or down to bend it. **Snap** puts points on the grid (**Grid** 4 to 32).
Its length is synced (1/16 to 8 bars) or a rate in Hz. Its trigger:
**Song** (it follows the song position), **Free**, **Note** (each note in
its range starts it again) or **Audio** (the track's level, or its
sidechain's, going over a threshold). An LFO and a Steps have the same
four (a project made with an earlier version: reopen it first). **Loop** off, a trigger runs it
once and it holds at its end, an envelope. **Presets** has ramps, a
triangle, a pump, a half sine and steps, and keeps your own (*Save this
as…*).

A Steps' bars and an MSEG's points are kept by the modulator plugin with
the project, so they play with ChannelView closed; they aren't
parameters, so they can't be automated (their settings can). On the web
page their tiles show the bars or the curve as they play, the steps can
be painted, an MSEG's points edited as here (double-tap for double-click),
and their settings set.

A modulator's buttons light in its own colour.

**Bypass, to compare.** The power button in a tile's name row holds that
modulator still; the one in the Modulators panel's header holds all of
them. Bypassed, every control a modulator drives sits where it's set, so
you hear the track with and without the movement; macros carry on. The
**TS_ChannelView_BypassModulation** action does the same for the selected
tracks, from a shortcut or a toolbar button (lit while they're bypassed).
Each bypass is a parameter of ChannelView Modulators, so it can be
automated too, and works with ChannelView closed. The web page has the
same buttons.

**Linking.** Drag the ◯ on a macro or modulator onto any control, or
right-click a control ▸ *Link to a macro or modulator*. One source can
drive as many controls as you like; a control takes one source, and
dropping a different one on it asks first. An XY pad or a concentric knob
takes one per parameter: drop on the pad's left or right half for X or Y,
on the knob's ring or its inner knob. Linking switches off any LFO or
audio follower REAPER itself had on that parameter. Hover a ◯ to see
faint lines to everything it drives, or hover a driven control for the
line back to its source.

A driven control **follows its source** as it moves, and shows its reach:
a ring around a knob, a bar beside a fader or along an XY pad's edges.
Turn the control itself and the whole range moves with it.

- From a **macro**, the two handles are where the control sits with the
  macro at 0% and at 100%. They can cross, to run it backwards. A new link
  takes the control's whole range. The control's menu has the same as
  *At 0%* and *At 100%*, *Swap the ends* and *Whole range*.
- From a **modulator**, the handles are the two ends of its swing, at rest
  and at full. A control that sits in the middle of its range (a gain in
  ±dB, a pan) swings both ways round where it's set; others swing one way.
  The control's menu has *Depth*, *Invert* and *Bipolar*.

**EQ nodes (Pro).** A node on an EQ canvas takes links too: drag a ◯ to
either side of a node for its frequency, above or below it for its gain,
or onto it for its Q. A linked node shows a faint ghost where it's set
and moves with its source; a line from the ghost ends in a dot at the
reach. Drag the ghost to move the setting, the dot to change the reach;
Alt-click the dot to remove the link. Dragging the node itself moves the
setting too. A linked Q shows as an arc round it, like a knob's reach: drag
its tick (the setting) or its dot (the reach) round.

**Dynamics handles (Pro).** A compressor's, gate's or limiter's handles
take links the same way: the envelope nodes (pre-open, attack, hold,
release), the ratio, the knee and a gate's range (drop a ◯ on it), and
the level lines (threshold, a gate's open and close, a limiter's ceiling:
drop it anywhere along the line). A linked line shows its setting as a
faint dashed line and its reach as a line in the source's colour, the span
between them lit. The ghost, the reach dot and Alt-click to unlink work as
on an EQ node.

**Every canvas (Pro).** The other canvases' handles take links the same
way:
- **Delay:** the echo time, the right side's time, the feedback, each
  tap's time (either side of its dot) and level (above or below), and the
  cuts under it (the gate's detector filters as well).
- **De-esser:** its frequency, its band's edges and its threshold (drop
  along the line).
- **Saturation:** the drive, its setting and reach along the diagonal.
- **Reverb:** the pre-delay, the decay, the early level (or early / late
  balance); in the strip under it, each side's crossover and decay, the
  tone, the shelves and the cuts.
- **Envelope:** each time, the sustain and each curve.
- **Modulation:** the depth, the rate, the phases and the voices' pans.
- **Multiband:** the crossovers (drop anywhere down one), each band's
  threshold and its small sliders.

The buttons, rows of settings and lists on a canvas take links as a panel's
do: drop a ◯ on one; a linked one shows a corner in the source's colour,
hovering it shows the line back to its source, and Alt-click unlinks it.

A handle's ghost and reach are placed with the other modulated controls at
their settings, and a canvas's scales are framed for every modulated
control's whole swing, so they hold still while the music moves.

The small knobs on a canvas (wet, dry, make-up, mix, the detector's RMS and
filters, a delay's or reverb's) take links as a panel's knobs do: an arc
round the knob shows the reach, with a tick at the setting and a dot at the
reach to drag round.

Right-click a lane button (on a macro, or on a modulator setting) to show
or hide its lane, or to remove it, automation and all after asking. A
lane that exists but is hidden shows faintly in the source's colour.

**Modulators moved by macros and modulators.** A modulator's own settings
take links too: drag a macro's or another modulator's ◯ onto a knob in an
open modulator tile — an LFO's depth, rate, phase or smoothing; a
Follower's depth, attack, release, floor, ceiling or smoothing; a MIDI
modulator's depth, low, high or smoothing. Each modulator takes up to two
of these. They behave like any linked control: the knob follows its
source, a ring shows the reach with a handle at each end to drag, Alt-click
a reach's handle to remove it, and turning the knob moves the setting under
them. A modulator moving another is read a block late, so two can move
each other without a loop; a modulator can't move itself.

A **button or dropdown macro** can also drive a switch: an LFO's shape,
sync or free, a Follower's source or gate, a MIDI modulator's hold. Dropped
on one, a dropdown offers to take the switch's own choices (so a dropdown
dropped on *Shape* becomes Sine, Triangle, … and picks the shape); right-
click the switch to set which setting each choice gives, or to remove the
link. The switch shows the setting in use.

Dots after a tile's name, in the sources' colours, say what moves it; the
tile's name menu and a knob's right-click list them. All of this lives in
the Modulators plugin, so it plays back without ChannelView running. A
project still running an older copy of the plugin gets it once it's
reopened (until then REAPER runs the plugin as it was loaded, and
ChannelView doesn't offer it).

## MIDI learn

The **MIDI** button in the header opens a bar under it, full width: the
parameter you last touched — a ChannelView control or one in a plugin's
own window — on the left, the MIDI control you last moved on the right,
and a link button between them. Click it to link the two (hollow blue: not
linked; filled green: linked; click a green one to unlink). The link is
REAPER's own MIDI learn, the same one REAPER's learn window makes, so it
shows there too and works without ChannelView.

It takes CCs, notes (a footswitch, say), program change and pitch bend.
The mode is guessed from what the control sends — an endless encoder's
1/127 is *Relative 1*, a control swept from 0 to 127 is *Absolute*, a note
is *Toggle* — and can be changed before or after linking. *Only when its
track is selected* (on by default) and *Soft takeover* sit beside it. The
**+** left of the parameter shows its automation lane; **More…** opens
REAPER's own learn window for it (OSC and anything else). A control's
right-click ▸ *Automate* ▸ *MIDI learn…* opens the bar with that
parameter in it.

## Action bars

Rows (or columns) of buttons that run any REAPER action — native, SWS,
your own scripts — built and arranged in one place and shown wherever you
put them. Every bar is global, not per project.

- **Where a bar goes.** A *drawer* in ChannelView's window: along the top
  (above the MIDI learn bar), down the left or right, or along the bottom
  under the track names. A bar in **its own window**, floating or in one of
  REAPER's dockers (wider than tall: rows; taller: a column). The TCP
  window's toolbar by the ruler or by the transport (and, Pro, over and
  under its overview), or the web companion's
  Actions bar. Or **nowhere**, kept for later. One place per bar; the TCP's
  and the web's take one bar each, and moving a bar onto one swaps it
  with the bar there. The header's drawers button lists the drawers and
  windowed bars (click to open or close one), makes new ones and opens
  **Organise actions**. The **TS_ChannelView_ToggleToolbars** action hides
  every drawer in ChannelView's window and brings the same ones back (for
  a shortcut, or a button on another toolbar, which lights while they're
  out); **TS_ChannelView_ToggleRackToolbars** (Pro) does the same for the
  Rack's. Bars in their own windows stay as they are.
- **Too long for its place.** A bar's right-click ▸ Show ▸ *When it's too
  long*: **Extend** takes more rows (a drawer up to three; what still
  doesn't fit is in its menu), **Scroll** keeps one row (a side drawer, one
  column) and moves it along with the wheel, a drag on its empty space or
  the arrows at its ends, faded where there's more. Kept with each bar; on
  the web page's Actions bar too, where a swipe moves it.
- **Menus.** A button can be a menu of actions, separators and further
  menus, nested as deep as you like. Clicking it always opens the menu.
  *Large submenus* (its right-click, or in Organise actions) shows the
  submenus inside it as buttons like the bar's own. The web page shows the
  same menus (a sheet, with *‹ Back* for a submenu).
- **Plugins and FX chains.** A button that adds a plugin, or an FX chain,
  with one click — no Insert FX action in REAPER's Action List. *+ Plugin*
  and *+ FX chain* in Organise actions: the menu stays open, each click
  makes a button and a second click takes it off again; in *Search…*, tick
  several and *Add* them together. A click adds it to the selected tracks
  (the last touched one when none is): after the plugin selected in
  ChannelView (the panel last clicked, outlined), else at the end of the
  chain, never ahead of the Trimmer, the pre probe or the modulators. Its
  window stays closed. The button lights while the selected track has that
  plugin, and gets an icon for its type (EQ, compressor, reverb…). They
  work on every bar, the web page's included; REAPER's own toolbars can't
  hold them. An FX chain button's **When clicked** (its right-click, or in
  Organise actions) is *Add it*, *Replace the plugins* (the chain takes
  their place; the probes, Trimmer and ChannelView Modulators stay) or
  *Ask each time* (a click asks which, on the web page too). A plugin
  button can add its plugin with a preset: the ▸ beside the plugin in
  *+ Plugin*, or the button's right-click ▸ *Preset*.
- **Plugin pictures (Pro).** Rest the pointer on a plugin button, or on a
  plugin in the add-a-plugin list, and a picture of the plugin's window
  shows beside it, so you can tell one instrument from another. The
  picture is taken when you make the button (the plugin opens on a
  hidden, temporary track, then goes), and the first time a plugin's own
  window is open with nothing over it. It waits until the window holds
  still, so a plugin that opens blurred or fades in is taken once it's
  sharp (at most ten seconds). *Picture* in a plugin panel's
  right-click, a plugin button's right-click or the list's takes it
  again, sets it from an image file or removes it. From the panel it's
  taken from the plugin's window as you have it, so set the view you
  want first. On Windows it needs js_ReaScriptAPI; on macOS REAPER needs
  Screen Recording permission; elsewhere, set them from files. They're
  kept in `Data/TS_ChannelView_Thumbs`, one per plugin (its VST2, VST3
  and CLAP share it). Many at once: a bar's right-click ▸ *Take plugin button pictures*
  (every bar's plugin buttons without one), or *Take their pictures* at
  the top of a developer's list in the add-a-plugin menu. They're taken
  one after another, never while REAPER plays; a line at the foot of
  REAPER's window says how far it's got, and the same menu stops it.
  Each bar shows them its own way: right-click it ▸ *Show* ▸ **Plugin
  buttons** — *Names*, *Pictures* (the picture is the button), *Tiles*
  (the picture with the name under it; the bar's rows grow to fit) or
  *Picture icons* (a square of it beside the name) — and **Plugins in
  menus** — *Names*, *Thumbnails*, *Large thumbnails* or *Grid*. *Plugin
  pictures on hover* turns the hover picture off for a bar. Organise
  actions has the same.
- **Toolbar switches.** A button that puts another bar in this bar's place
  — its spot, width, docker or window position — and puts this one away;
  lit while its bar is the one showing, so a row of them copied onto each
  bar of a set works as tabs. Or a **menu of every bar** to pick from.
  Right-click a bar ▸ *Add toolbar switch*, or *+ Switch* in Organise
  actions; *Switch to* in a bar's right-click does the same once. They work
  on the TCP's bars and the web page too.
- **Icons.** ChannelView has its own icons, drawn sharp at any size in the
  bars' colours (lit on the accent while a toggle is on): REAPER's main
  toolbar, transport, editing, markers and regions, fixed lanes and
  comping, the View menu, SWS windows, ChannelView's own scripts,
  instruments and effect types, nearly 300 in all. A button added from the
  Action List, or copied from a REAPER toolbar, gets the icon made for its
  action without being asked; right-click a bar ▸ *Use ChannelView icons*
  gives every button its icon. The icon picker has a *ChannelView* tab
  (the icon made for that action first) and *Your PNGs* (from
  `Data/toolbar_icons`; *Add a PNG…* copies one there from anywhere).
  The web page draws the same icons from the same
  file, `TS_CV_ActionIcons.json`.
- **Look.** *Icons and labels* or *Icons*, a **Size** per bar (Small,
  Normal, Large, Extra large) and where the buttons sit (**Align** left,
  centre or right; top, centre or bottom), in a bar's right-click ▸
  *Show* or in Organise actions. The TCP's bars still fit the ruler's
  height.
- **Colours.** A button can have a colour (its right-click ▸ *Colour*, or
  Organise actions; the first swatch is *no colour*). Each bar shows them
  as **underlines** or as **coloured icons**, where the icon and label
  are drawn in the colour and the button fills with it while on; a
  button with your own PNG icon keeps the underline. A button can go its
  own way: *Underline* and *Colour the icon* under its colour, either,
  both or neither. **…** beside the swatches opens ChannelView's colour
  dialog for any other colour (palettes, a picker, the eyedropper). In a
  menu, a button's colour is a strip down its row's edge, beside its icon.
  The web page shows the same.
- **(Pro) Vendors.** Organise actions ▸ *Vendors…* gives each plugin developer
  a colour, initials and a look, and every plugin button of theirs picks
  it up, new ones included: *Colour only*, *Initials tile* (the initials
  in a tile where the icon goes), *Colour fill* (the button's ground in
  the colour) or *Prefix* ("IKM - Tape Machine 24"). The list shows the
  vendors on your bars; *Scan plugins* adds every developer among your
  installed plugins, as REAPER's FX browser lists them, with how many each
  has; *Set up* one, or *Set up all* (each gets a colour of its own).
  *Same as…* gives one vendor another's look (Brainworx as Plugin
  Alliance). A colour or a PNG icon set on a button itself still wins, and
  so does a look of its own: **Vendor look** (a plugin button's
  right-click, or beside its colour in Organise actions) picks any of the
  four for that one plugin, or *No vendor look*; *As its vendor* follows
  the vendor again. The web page shows the same.
- **Organise actions** (the drawers button, a bar's right-click, or the
  *Organise actions* action, which works without ChannelView open): every
  bar by place on the left; the selected bar's buttons as a tree in the
  middle — drag rows to reorder, drop onto a menu to put it inside,
  Alt+click a row to remove it, + adds
  actions, menus, switches, separators and gaps, *Import* copies a REAPER
  toolbar or menu; the selected button's label, icon, action and (web)
  colour on the right, with *Copy to* another bar. The web companion's
  list is edited here too.
- **Import / export.** The drawers button ▸ *Export bars to file* writes
  any of your bars to a text file; *Import bars from file* brings them in
  (new ones, or replacing yours of the same name), naming any action the
  importing REAPER doesn't have.
- **Bars in their own windows** are drawn by **ChannelView toolbars**
  (`TS_ChannelView_Toolbars.lua`), started for you when a bar goes in a
  window; it can run when REAPER starts (a windowed bar's right-click).
  A bar in a window shows its name as a drawer does (at the start of a
  row, over a column), as a docker doesn't always show a window's title.
  **Background** (its right-click, or in Organise actions) gives it a
  colour of its own: a faceplate colour or any colour at all. Its
  buttons and menus are drawn on it too, dark on a light colour and
  light on a dark one.

## Panels are a fixed height and grow in columns

Rows fall out of the window height. Controls flow down a column and wrap
into a new one, so a panel never scrolls vertically — the row of panels
scrolls sideways instead. Make the dock taller and panels get narrower;
make it shorter and they spread out. A grid layout keeps its own
arrangement instead (below).

## Stacks (Pro)

Plugins showing their own window come in every shape: a 500-series unit
is tall and thin, a rack unit short and wide. **Stacks** puts them under
one another, so a tall row isn't half empty. Options ▸ Panels ▸
**Arrangement**: *One row* or *Stacks* (the rack: *One per row* or
*Stacks*), for ChannelView, the rack and the TCP window's open row each.

- **In ChannelView and the TCP window:** a plugin's window goes under the
  one before it where it fits the row's height; otherwise it starts a new
  stack. Read down each stack, then across. A panel of ChannelView's
  controls takes the room left under a plugin when a row of controls
  fits there, otherwise a stack of its own; nothing goes under it.
- **Even:** a stack of plugins' windows is scaled to reach the foot of
  the row (at most 150%), and every panel in a stack is its width, the
  plugin in the middle of its plate. A plugin that keeps its size (one
  that doesn't resize, a cropped one, one you've sized) stays as it is,
  and the room left is shared among the stack's panels.
- **In the rack,** the same on its side: plugins' windows go side by side
  where they fit the column's width, read across, then down. Each row of
  them is scaled to the column's width (at most 150%), its panels one
  height. ChannelView's controls, a plugin wider than the column, and
  anything in a container or a parallel bracket take a row of their own,
  as in *One per row*.
- **Its size:** a plugin starts at the size you left it at (or its own).
  Resize it in a stack, by its edge or the plugin's own corner, and it
  keeps that size, the stack arranged again round it. Double-click the
  edge and it scales with its stack again.
- **On their own,** the row's height: folded panels, containers,
  canvases and locked grid layouts.
- **Dragging a panel** over one with another above or below it (in the
  rack, beside it), the marker shows where it lands in that stack;
  elsewhere it goes between stacks.
- No shared In / Out meters between panels in Stacks. With *Panel
  alignment: Centred*, ChannelView's stacks sit in the middle while they
  fit; the TCP window's open row starts at the left.
- Plugins out of sight are opened, hidden, to arrange the row, so it's in
  place before you scroll to them.

## Grid layouts (Pro)

A layout can be a grid: every control has a place of its own on it, in
quarter cells (an ordinary knob is 4 × 4, a small one 4 × 2, a large one
6 × 6), and ChannelView, the rack and the web page all show it as it is.
**Edit layout** makes a layout a grid as it opens it, keeping the
arrangement it has now, in the rows the panel has: each control where it
is, each divider a line, each column of controls between dividers a
section, and a gap's background a section. The gaps themselves become
empty space. Undo puts it back.

- **Sections and lines.** A section is a group: a rectangle round some
  controls, with an inset, a faceplate or a colour of your own behind
  them, or none, and an outline, or none. A line is only a line, from one
  corner of the grid to another, any way, in the theme's colour or
  another. An outline's or a line's colour offers what a background
  does: the faceplates', the plugin's own (From the plugin), recent
  ones, or one of your own.
- **2 rows and 1 row.** **Form** in the grid editor's toolbar switches
  between the whole grid (*Full*) and its two short forms, for a panel
  only that many rows of controls tall (the overview's medium rows, a
  short dock). Each form is a layout of its own: its own controls, sizes
  and looks, so a knob made bigger to be usable on 1 row stays as it was
  on Full. The canvas, faceplate, names and ranges are Full's. A form not
  set up yet shows Full's top rows in the editor and becomes its own the
  first time you change it; until then the panel shows the whole layout,
  a row at a time. *Start again from Full* and *Clear this form* are on
  the form's sheet. A panel takes the 2 rows form once it's under 3 rows
  of controls tall, the 1 row form under 2.
- **Locked to start with.** A layout made a grid is locked: where it
  doesn't fit it scrolls, up and down in ChannelView, sideways in the
  rack. Unlock it (the padlock in the panel's foot, or **Locked** in the
  grid editor) to have it flow instead.
- **Too small for it, unlocked.** Where the grid doesn't fit (ChannelView
  shorter than it, a rack column narrower) it flows: each section, with what's
  on it, as one, and the controls on no section a run at a time. One that
  fits keeps its arrangement and only moves; one that doesn't is laid out
  afresh, its background stretched round it. In ChannelView they go down
  then across, in the rack across then down. A line between two of them
  is drawn between them still.
- A control added to a grid layout goes on a new row under it.
- **Anchors.** In a panel bigger or smaller than its grid, an item can
  keep to an edge. On its sheet in the grid editor (or with several
  selected), **Anchor** has two rows. *Up / down*: **Top** (as it is),
  **Bottom** (it keeps its distance from the panel's foot) or **Stretch**
  (a visualiser, an EQ curve, a VU meter, a picture or a section grows
  and shrinks with the panel, down to its least). *Across*: **Left**,
  **Right** or **Stretch**, the same way with the panel's width. Knobs,
  buttons and the rest only move; they never change size. Everything
  anchored to an edge moves together, so a group keeps its shape, and in
  a panel smaller than the grid it comes back in as far as what's before
  it allows. The rack and the web page follow them too.
- **A grid panel's size.** Drag a grid panel's right edge to make it
  wider (in the rack, its bottom edge to make it taller); double-click
  the edge for its own size again. What's anchored goes with it.

**Edit layout…** (the panel's ☰ menu, or a control's right-click) opens
the grid editor, a window of its own. A layout that isn't a grid yet
becomes one as it opens, arranged as it was (**Undo** puts it back).

- **On the left**, the plugin's parameters (find one by name) and what
  else a layout can hold: a line, a section, text, a virtual knob, button
  or selector, and the visualisers (below). Drag any of them onto the
  grid, or double-click a parameter to put it where it first fits. Click a
  heading (*Parameters*, *Add*, *Visualisers*) to fold it away; they stay
  as you leave them, and finding or learning a parameter opens the list. With **Learn** on, touching a control in
  the plugin's own window puts it on the panel. A parameter already on the
  panel is greyed: click it to select it there, drag it to move it.
- **In the middle**, the panel as it is, with the grid over it in quarter
  cells. **Snap**, in the toolbar, sets how finely things move and size:
  a quarter of a cell, an eighth, a sixteenth or a thirty-second (Alt held
  while dragging: a step finer). Drag a control to move
  it, and its corner to resize it: a knob's width steps it small, medium,
  large and extra large, and it can be made taller than it needs (a small
  one a step taller shows its name); a fader goes upright or across, a
  dropdown takes any width, a section any size. A section shows as an
  outline: drag it by its edge, and what's on it goes with it (inside it,
  the grid works as anywhere else). To draw lines, click **Line** on the
  left, then press on one corner of the grid and let go on another, any
  way; click Line again (or right-click the grid) to stop. Drag a line's
  end to move it, or the line to move it all. Two controls can't share a place unless
  they have Show rules (they take turns). Drag a control, a line or a
  section back to the list, or use **Take it off the panel** on the right,
  to remove it: over the list, it turns red and the list shows a bin and
  *Release to remove*. A section comes off on its own; what's on it stays. The
  numbers under and beside the grid insert or delete a column or row of
  cells; **+** adds one at the end.
- **On the right**, everything about what's selected. For a control: its
  type, its alias and label, its values and scale, state names,
  Show when, a virtual control's name, choices and actions, its **Layer**
  (a picture, a visualiser or an EQ curve: *Normal*, or *Behind*, drawn
  under everything else so controls can sit over it), then its
  **Style**, **Background** and **Copy and paste the style**, as its
  right-click has them (automation stays on the right-click). Its size
  (a knob's or a button's, a fader's length, thickness and way) is what
  you draw it on the grid. A control that changes shape (a dropdown shown
  as buttons, say) takes its own size where it is, if there's room.
  **Place in its frame** puts a knob, a dropdown or a button at the top of
  its place (the usual), its centre or its bottom; a knob's name, dial and
  value keep the same gaps whatever its size. **Name when** (Pro) gives it
  other names, each while a parameter reads a given way (as Show when's
  rules), the first that holds shown and its own when none does: Mid or
  Left on a gain that follows a Stereo Mode switch. A text element has
  **Text when** the same way. An EQ curve or a visualiser has
  **Frame**: *Shown* or *Hidden*. For a
  section, **Outline** and **Fill**, side by side: click either for its
  choices (the fill's finish and corners too). For a line, **Colour**. With nothing
  selected, the panel itself: locked, fit the grid to what's on it, the
  meters and live names, the faceplate, and **Switch layouts
  automatically…**. The look menus work while ChannelView shows the
  plugin's track.
- **In ChannelView** and **In the rack** show the panel at a window height
  or a column width of your choosing, flowing as it would there.
- **Layout**, at the top: the plugin's layouts. The one picked is the one
  this instance shows, and the one you edit. **New layout…** makes
  another, under a name you give it: a copy of this one, empty (your
  parameter names come with it), or **With a canvas** (an EQ, compressor
  or other canvas, this layout's controls beside it), which opens the
  canvas's setup.
- On a canvas layout (an EQ, compressor or other canvas), the grid is the
  controls beside the canvas, or under it in the rack. **Set up the
  canvas…** on the right opens the canvas's own setup. **In ChannelView**
  has a **Canvas width** too, and **In the rack** a **Canvas height**: the
  canvas's own size for this layout (**Reset**: the usual). You can also
  drag the panel's right edge in ChannelView, or its bottom edge in the
  rack, on any canvas panel, ReaEQ's and ReaComp's own included, and on
  the TS_CV Trimmer's panel; double-click the edge for the usual size.
  Keep dragging a canvas layout's edge in past the canvas and the controls
  beside it (under it in the rack) fold away: a small tab on the edge
  brings them out over the next panel while the pointer is on it or on
  them. Drag the edge back out to unfold them.
- **Several at once.** Ctrl+click adds a control to the selection or
  takes it out, Shift+click adds it; drag a box on empty grid round what
  you want (Ctrl+drag adds to it), Ctrl+click or Shift+click in the
  parameter list, or **Select all**. Drag any of them and they all move,
  as they are; drag them to the list to take them all off the panel. On
  the right: **Align** (left, centre, right, top, middle, bottom),
  **Distribute** (equal gaps across or down, three or more), and the
  settings the controls share (size, scale, Show when, centred, reverse,
  style, background), made on all of them. **Copy** and **Paste** make
  copies where they first fit, here or in another of the plugin's
  layouts: a virtual control gets a name of its own, a parameter already
  on the panel isn't pasted, and text, pictures and visualisers always
  are. Into another plugin's layout, each
  goes to the parameter of the same name there (or your alias for it),
  keeping its look and place; any that plugin hasn't got are left out and
  named. With several selected, a control's right-click has **Paste
  style to the selected** (after *Copy style* on any control).
- **Text** is words anywhere on the grid, over anything: across, or up
  when its place is taller than wide. On the right: what it says, its
  **Font** (the panel's text font, one from the list, or *Other…* to type
  any installed font), **Size** in px, **Style** (*Bold*, *Italic*,
  *Underline*, *Strikethrough*, *All caps*), **Letter spacing**, its
  place along its room and its colour. Text going up is always in
  capitals and takes the font and size only.
- **Image** is a picture of your own anywhere on the grid, behind the
  controls: a logo, a badge, a panel graphic. On the right: **Your
  pictures** (one click puts one on, with its settings; drag to move,
  right-click to rename, the x takes it away) or **Browse...**; how it
  fills its place (**Fit**, **Stretch**, **Fill**, **Tile** or **Edges**
  kept), **Opacity** and **Rounded corners**. The web page shows it too. With **Layer**
  on *Behind* it fills its place to the edge, so a faceplate lines up with
  the controls over it.
- **Visualisers** draw a part of a canvas in a place on the grid, from a
  few of the plugin's controls, on the panel's colour (*Colours ▸
  Background* gives one its own). Dropped on the grid, one finds its
  controls by their names; **Set up its controls…** on the right picks
  them, **Guess them again** starts over. Drag their handles as on a
  canvas. Each draws as it would on its canvas:
  - **Spectrum**: the track's spectrum, nothing to set up. **Draw**:
    *Line*, *Fill* or *Both*; **Smooth**: *Off*, *Light*, *Some* (the
    usual) or *More*. Put it *Behind* for a plugin's own backdrop.
  - **EQ curve**: an EQ's bands. On a layout with an EQ canvas, the
    canvas's bands (several curves share them, and there's no canvas
    beside the controls); otherwise bands of its own, guessed and set up
    like a canvas's (*Set up its bands…*, learned the same way).
  - **Filters** and **Filter strip**: a low cut and a high cut, large over
    the spectrum (drag a cut, wheel for its slope, double-click to switch
    it) or as a thin strip.
  - **Compressor envelope**: attack, hold, release and pre-open.
  - **Threshold**: the signal scrolling past its threshold, with what's
    being reduced, and its range.
  - **Limiter**: the threshold or input, ceiling and release.
  - **Drive meter**, **Harmonics** and **Saturation curve**: a
    saturator's drive against where its learned curve starts to bite, the
    harmonics it adds, and its curve with the drive on it. Learned as the
    saturation canvas is; on a saturation layout they take its curve.
  - **Frequency range**: up to four bands over the spectrum (a
    de-esser's, or a multiband's), each with what it's reducing, and a
    **Line** across it that can be any control: a dB one on the
    spectrum's scale, any other along its range.
  - **Width**: a stereo imager's width as a wedge over a scope of the
    plugin's output, turned by its pan, with the correlation under it and
    the frequency it makes mono below (*Mono*) as a slider.
  - **VU meter**: the plugin's input or output level, or its gain
    reduction, picked on the **IN · OUT · GR** buttons under it. In and
    Out move as a VU does, with 0 VU at -18 dBFS (or -24 to -12); GR runs
    across the whole scale, 0 at the far right. Looks: *Classic* (a cream
    face), *Dark* (black, an amber needle), *Analogue* (lit from behind,
    under glass), *Amber* and *Warm white* (an orange or a cream face lit
    from behind) or *Bar*. **Face**: its look's own, the panel's, or a
    colour. **Buttons**: the In / Out / GR buttons' style, or *Hide
    buttons*. **Stereo**: two meters, left and right (GR stays one). A
    peak lamp lights at -1 dBFS. A layout made with a faceplate can have
    the **faceplate's own** meter instead: its printed scale stays on the
    picture, and only the needle, or the lights, move over it.

  The meters, Spectrum, Threshold, Frequency range and Width are measured by the
  TS_TrackProbe pair (Width and the stereo VU need TS_TrackProbe 2.4.0:
  reopen a project after updating); choosing one offers to add the pair.
  The web page shows VU meters too, its In / Out / GR buttons changing
  them in ChannelView as well; a visualiser shows there as a gap.
- **Canvas colours.** With nothing selected, a canvas layout has its own
  colours: the curve (the threshold and their handles), the fill under it
  (the curve's until you set it), the highlight (a compressor's input
  bar, the reduction wedge, a de-esser's band and the other gold handles
  and markers), the background, the grid and its text, the meters
  (levels, gain reduction and the live dots), the track's spectrum (the
  meters' until you set it), the canvas's small knobs, and an EQ's bands
  one by one. ✕ puts one back to the theme's;
  *From the faceplate* makes a set to match the layout's faceplate;
  *Copy* and *Paste* move a set between canvases.
- Every change is saved as you make it. **Undo** and **Redo** step back
  and forward through what you've done since the window opened.

## Panel layout: sizes, button rows and sections

Controls sit on a grid of half-cells. An ordinary control is one cell;
**Options ▸ Sizes** sets how wide a column is (46–64 px, 50 by
default), for ChannelView, the TCP window and the web page (each its own,
or following ChannelView's).

- **Sizes.** *Size* in the editor (with Pro, also right-click a knob ▸
  Style ▸ Size): *Small* is half height — a
  small dial alone, its name and value in the tooltip — so two stack in one
  cell; *Large* is half again as big; *Extra large* twice, two cells by two
  (a big gain knob). A toggle can be *Small*
  too: a half-height lit push-button with its name on it. A large knob in a
  panel one row tall draws at medium.
- **Button rows.** Right-click a dropdown ▸ Show as ▸ *Buttons across*,
  *Buttons down* or *Buttons grid*: one button per choice, the current one
  lit. A grid is as near square as its count allows (16 as 4 × 4, 12 as
  4 × 3). For 2 to 64 choices; buttons too tall for the panel show as a
  dropdown. On a grid layout the buttons fill their place. Under them in
  the same menu, *Gap between buttons*: none, 2 px (the usual), 4, 6 or
  8. Right-click ▸ *Reverse* lights every button but the current one.
- **Step button.** Right-click a dropdown ▸ Show as ▸ *Step button*: one
  button that steps through the choices — click for the next (round from
  the end), Shift+click back, the wheel along them — with an LED for each
  choice (an API 2500's *Thrust*). Under it in the same menu: *LEDs
  beside* (with the choices' names, or not), *LEDs over it* (the choice's
  name on the button), *LEDs in a column over it* (their names on their
  left) or *No LEDs* (the name in the choice's colour); then *Each its own
  LED*, *Light up to it* (every LED up to the choice's) or *A pattern of
  LEDs*. Each LED lights in its choice's colour (*Choice colours*), else
  the button's. Click an LED or its name to go straight to that choice;
  *No button, just the list* (LEDs beside or in a column, with names)
  leaves the list alone, like radio buttons. A pattern gives the button LEDs of its own, up to eight,
  each with its name and colour, and each setting lights any of them (a
  Distressor's *Detector*: HP, Band and Link, two at once for *HP + Link*).
  It's guessed from the settings' names, and Edit layout sets it: the
  LEDs, and a lamp for each setting and LED to click. Its Style
  is a button's, or a *Lamp button*, *Round button* or *Jewel lamp*, or
  pictures of your own (Style ▸ *Image...*: Off, and On, or a frame for
  each choice); it lights, or shows On, while it's held down, as a
  momentary button does. For 2
  to 16 choices; the editor has the same, and the web page shows it.
- **Wide dropdowns.** Right-click a dropdown ▸ Look ▸ *Width*: one to
  four cells. A wide one has arrows each side that step back and forward
  through its choices (round from the end); click its name for the list.
  The list shows every choice, read from the plugin without moving it,
  scrolls past 14, and has a search box on top past 12 (Enter takes the
  first match). On a grid a dropdown is as wide as its place, and one in
  a place half a cell tall is just its box, its name in the tooltip;
  three quarters of a cell tall, a dropdown or a button is its name and
  its box with nothing under it. Dropdowns shown as buttons do the same:
  half a cell tall, just the buttons.
- **(Pro) Raised dropdowns.** Right-click a dropdown ▸ Style ▸ *Raised*: the box
  becomes a dark cap like a *Backlit* button (unlit), standing off the
  faceplate with a shadow under it; *Flat* (the default) prints it on the
  panel. *Apply to every dropdown on this panel* does the rest.
- **(Pro) Dropdown colours.** Right-click a dropdown ▸ Style ▸ *Text
  colour* sets the colour of its text, *Box colour* the colour of its box
  (its text, unless you've set one, turns light or dark to read on it),
  and *Choice colours* gives any of
  its choices a colour of its own: the dropdown's text takes the colour of
  the choice it's on, and its list shows each in its colour. On a dropdown
  shown as buttons, each choice's button lights in its own colour. The web
  page shows them too.
- **(Pro) Sections.** A divider owns the controls after it, up to
  the next divider. Right-click any of them ▸ Section to put them on an
  **inset** or on a **faceplate of their own**. To style the first group,
  start the panel with a divider with *Line* off.
- **(Pro) Backgrounds.** Right-click a control ▸ Background for an inset or a
  faceplate behind that one control, over its section's. Neighbours with
  the same background — side by side, stacked, or facing each other across
  a divider — join into one rounded shape, always the full width of their
  column. Gaps and half-gaps (right-click the empty space) can have one too.
  Backgrounds and sections can have a **Finish** and the **Metallic flake**
  (in the same menus), like a faceplate's, and **Corners**: *Square*,
  *Soft* or *Round*. Sections in a row with the same style, faceplate,
  finish and corners join into one.
- **Faders of any shape.** Right-click a fader ▸ Style ▸ Shape, or in the
  editor: *Direction* up or across, *Length* 1, 2, 3 or 4 rows (columns,
  across) or *Full*, *Thickness* a whole column (row) or half of one. Up
  and full is the standard fader, a column of its own at the panel's full
  height. The rest sit among the controls, their name over
  them and the plugin's value under them — half-width ones side by side
  make a graphic EQ's row of bands. A full-length fader across runs from
  where it lands to the panel's right edge.
- **XY pad.** Show as ▸ *XY pad*: two parameters on one pad, the first
  across (X) and a second, chosen in the control's menu or the editor, up
  and down (Y). 2×2, 3×2, 2×3 or 3×3 cells. Click or touch to put the dot
  there; Shift-drag moves it finely without a jump; double-click puts both
  back; the wheel moves Y, Shift+wheel X.
- **Concentric knob.** Show as ▸ *Concentric knob*: two parameters on one
  knob, as on a stacked pot — the outer ring turns the first, the inner
  knob (in the cap colour) a second, chosen in the control's menu or the
  editor. Where a drag starts decides which turns; the wheel turns the
  inner knob, Shift+wheel the ring; double-click puts back the one under
  the pointer. Medium, large or extra large. Either half of a concentric knob or an XY
  pad can be reversed on its own. Its **Style** is *Default* (a lit ring
  round a soft dome), *Arc (flat)* (the outer value as an arc round a flat
  knob that shows the inner one, and how it draws with the 3D effect off),
  or any knob recipe for the outer knob with another for the inner;
  *Customise…* edits either, with an *Outer / Inner* switch. (Pro)
  *Outer image…* and *Inner image…* make either half a picture of your
  own (below, Your own pictures).
- **Where they go.** Controls fill a column top to bottom, then the next,
  in the panel list's order. A fader among the controls or an XY pad takes
  every cell it covers — like merged cells in a spreadsheet — and what
  comes after flows round it: below it in its own column, then above or
  below it in the columns it runs into. A fader across and an XY pad run
  over a divider (its line stops at their edges); everything else starts a
  new column at one. Panels with neither are laid out as usual.
- **Pages.** A **Page** break (the editor's *Page* button, beside Gap,
  Half-gap and Divider) starts a new page: everything after it, up to the
  next break, is a page of its own, and the panel shows one page at a time
  with a tab strip under its header. Controls before the first break are
  page 1. Select a break in the editor to name its tab and pick its
  colour (the stripe over the name; the theme's accent unless you choose
  one). Click a tab, or roll the wheel over the strip, to change page;
  right-click a tab for its colour. Dividers inside a page split its
  columns as usual. The panel is as wide as its widest page, and keeps
  the page it's on with the project. In **Edit layout** (Pro) the panel's
  tabs work too: click one for its page, with its break's tab name and
  colour in the sheet (as Edit parameters has them), *Move* and *Remove
  this page* (what was on it goes on the page before, where it fits);
  right-click a tab for any colour; drag a tab along to reorder; drop
  controls on a tab to move them to its page. **Page** in the list's
  *Add* puts in a new page after the one shown (the first splits the
  panel in two).
- **(Pro) Show when.** A control can be shown only while another parameter of
  the plugin — on the panel or not — reads a given way: *is*, *is not*,
  *is above*, *is below* or *is between*. Set it in the editor's *Show
  when* row: pick the parameter, then the comparison and the value, from
  its choices for a switch or dropdown, or on a slider in the plugin's own
  readout for a knob. A hidden control takes no room, so two side by side
  with opposite rules swap in one place: a delay's sync switch showing its
  note knob when on and its ms knob when off. A rule can follow one of the
  layout's **virtual controls** too (below). Right-click a control ▸ *Show
  when* for the quick ones: *Always*, or one click on any button,
  dropdown, stepped knob or virtual control on the layout; anything else
  opens the editor at that control. Conditional controls are marked ◐ in
  the editor's panel list. A rule can name several of a dropdown's
  settings: tick them in the right-click's list (it stays open) or the
  editor's, and the control shows while it's on any of them (*is not*:
  hidden on any of them). The setting it's on is matched by its name, so
  a plugin that keeps a setting anywhere along its range still counts.
- **(Pro) Virtual controls.** A layout can have controls of its own that drive
  no parameter: a **button** (two named states), a **selector** (choices,
  as chips or a dropdown) or a **knob**. Add one with the editor's
  *Virtual* button; change its kind under *Type*. They're drawn in violet,
  and their state is kept per instance, with the project. Their job is to
  drive *Show when* rules and layout switching: a VIEW button that swaps
  two sets of controls in one place, or a selector that pages through a
  plugin's sections. Two layouts of the same plugin with a virtual control
  of the same name share its state. Right-click one for *Back to where it
  starts*. Each setting can also run a REAPER action (*Actions* in the
  editor: one per setting, a button's Off and On), from the panel and from
  the web page alike.
- **Lock layout.** The padlock at the left of a panel's foot locks that
  plugin's layout, on every track: no more edits, and the controls keep the
  arrangement they had however the panel is resized — a panel too short
  for it scrolls up and down instead (the wheel scrolls when it isn't on a
  control). Meters aren't part of it: they can still be switched on and
  off, and the trace opened. Click the padlock again to unlock.

## Naming: alias vs label

Two different things, kept apart on purpose:

* An **alias** is your name for one of the plugin's *parameters*. It follows
  the parameter everywhere — every panel, and the editor's lists — whether
  or not it's currently on a panel. This is the one you want for a plugin
  whose own parameter names are cryptic.
* A **label** is a caption for *one slot* on the panel, for when a layout is
  cramped and that particular knob needs something shorter.

Right-click a control ▸ **Name** has both — the alias, and this slot's
label — and *Live name*, which shows whatever the plugin calls the
parameter right now (for plugins that rename their parameters as you use
them). Setting the alias there clears the slot's label, so the new name
shows on the control you renamed. The editor has the same: *Alias*,
*Label* and *Live name*.

**Hiding a name.** Right-click ▸ Name ▸ *Show name* (or Edit layout's
*Hide its name*, for several at once) takes a control's name off the
panel, and the room it took with it: the control moves up into it, and on
a grid its place is that much shorter. Its name shows when you hover it.
On the web page too.

**Value inside the knob.** Right-click ▸ Name ▸ *Value inside the knob*
(or Edit layout's checkbox of that name) shows a knob's value in its
middle, without its units, and drops the value line under it, so the
knob takes less room (on a grid, its place gets shorter). Hover it for the full value. It works on knobs,
stepped knobs, picture knobs and concentric knobs (the inner knob's value
inside, the ring's under it), and on the web page.

A **toggle** says what its state is called: your **state names** if you've
set them (right-click ▸ Name ▸ State names, or the editor's *State names*
row), else the plugin's own word for the state, and ON/OFF only when the
plugin just reports a number. **Button text** (under State names in both
places) puts other words on the button itself: the state names then read
under it (IN on the button, *Active* under it).

A **dropdown** (or a stepped knob) can have your own **choice names**:
right-click ▸ Name ▸ *Choice names*, or the editor's *Choice names* row,
has a box for each of its choices with the plugin's name for it greyed in.
Leave a box empty to keep the plugin's. They're the plugin's everywhere
that parameter shows: the dropdown and its list, a dropdown shown as
buttons, a stepped knob, tooltips, the Show-rule pickers and the web page.
Each follows its choice by the plugin's name for it, so a plugin that
reorders its list keeps them right. A dropdown's have a **Folder** box
beside each: choices in the same folder open as a submenu of the list
(those with none at the top), the current one's folder in the accent
colour; searching the list looks in them all. **Names follow** sets them per
setting of another control, for a list that changes with it and only
numbers its choices (a reverb's presets by bank): pick the setting to name
in *Naming* (which switches the plugin to it). **How many** leaves the
rest out of the list, and ✕ leaves one out (↺ puts it back).

A **plugin instance** renamed in REAPER's FX chain shows that name on its
panel and keeps its layout, which belongs to the plugin. The panel menu's
name box renames it the same way (empty goes back to the plugin's name).

Every text box takes **Enter**: a name box does what its button does, and a
filter box takes the first match.

## Setting a plugin up

Right-click a control for the quick things. The menu is in four parts:
**Control** — what it does: *Show as*, *Name*, *Values*, *Centred fill* (a
fader's; a knob's is *Style ▸ Value arc ▸ Centred*),
*Reverse*, *Show when* (Pro); **Look** (Pro) — *Style*, *Background*,
*Section*, *Copy style* and *Paste style*; **Automate** — macros and modulators, its
automation lane and REAPER's parameter modulation; **Arrange** — *Insert
before* a gap, half-gap or divider, and *Remove from panel*. *Plugin ▸*
at the foot collapses, moves or opens the whole plugin. Everything under
Control is in the editor too; looks are set from the right-click only.
*Edit parameters…* from a control opens the editor with that control
selected. With Pro, **Edit layout…** (see *Grid layouts*) takes its
place.

The panel menu (**=**) is in three parts: **Layout** (which layout, *Edit
parameters…*, *Faceplate*, *Meters*, *Reset layout* — auto-fill, clear,
forget), **Plugin** (collapse, its window, the FX chain, oversampling,
offline) and **Chain** (move, route, duplicate, insert, containers), with
*Remove* at the foot.

For the full dialog: panel menu **=** ▸ *Edit parameters…*, or just click an
unconfigured panel. What the panel shows on the left, the plugin's
parameters in the middle, `<< Add` / `Remove >>` under them, and the
selected control's settings in a column on the right — one per row, only
the ones its type has. **Drag a row in the panel list
anywhere you like** — it lands where you drop it, not one place per nudge —
or use ▲/▼. Added parameters land *below* whatever is selected, since a
panel gets built by working down it.
Turn on **Learn** and touching a control in the plugin's own window adds
that parameter. **Auto-fill** grabs the plugin's first eight parameters as a
starting point.

Nothing is written until you hit **Save** — and Save changes the panel of
every instance on that layout, which the dialog says at the top.

### More than one layout for a plugin (Pro)

A plugin's layout is shared by every instance of it, which is usually what
you want. When it isn't — a Kontakt with a piano on one track and strings
on another — the panel menu's **Layout** (at the top) picks which layout
this instance shows: *Standard*, the plugin's own, or any you've made. Type
a name in the box and **Copy to new layout** makes a copy of the one
you're on, or **New empty layout** starts with no controls (your names for
the plugin's parameters come with it); either switches this instance to
it. Pick it on any other instance from the same menu. *Delete layout…*
removes one, and the instances using it go back to the plugin's default.
Each instance's choice is kept with the project; the layouts themselves are
in the library like any other, as `<plugin> :: <name>`.

A plugin's layouts can also **switch themselves**: Edit Parameters ▸
*Switch layouts automatically* holds rules such as *use "Dual" when Mode
is Dual*, on any parameter or one of the layout's virtual controls (*is*,
*is not*, *is above*, *is below*, *is between*). The first rule that
matches decides; when none does, the instance's own pick applies. A rule
on a knob has a little slack, so a knob sitting on the line doesn't
flicker. The panel's header shows which layout a rule chose, and the
*Layout* menu says which rule is in charge. The rules belong to the
plugin and are saved as you change them.

Any of them can be the plugin's **default**: *Make "<name>" the default* in
the same menu. New instances, and any not set to another, show it; the
menu marks it *(default)*. *Standard* is the default until you choose
another.

*Edit Parameters* has the same at the top of its window: which layout
you're editing (switching it switches the instance, and asks first if
you've changes you haven't saved), and *Copy to new layout* / *New empty
layout*, which work from what's in the editor — unsaved changes go to the
new layout and the one you started from is left as it was.

### Canvas layouts for any plugin (Pro)

**The offer.** A plugin with no layout of its own that's clearly a kind
of canvas, by its name and its controls, gets a box across the top of its
panel: *Looks like a compressor (Threshold, Ratio, Attack, Release)*. One
it can't place gets no box. **Use the canvas**
makes a layout with that canvas, makes it the plugin's default and opens
its setup; **Other…** picks another kind; **Not now** hides it until
ChannelView starts again; **Never** stops it for that plugin. *Options ▸
Behaviour ▸ Offer canvases for new plugins* turns the offers off (on
again, it asks again for every plugin).

ReaEQ and ReaComp have canvases of their own, and ReaGate and ReaLimit
start with a gate and a limiter canvas already set up (Set up the canvas…
changes it, as for any other): ReaGate's with its pre-open drawn before the
attack, its RMS time a slider under the envelope, and its detector filters
in a panel along the foot, drawn as a delay's filters are (drag the
high-pass and low-pass; the headphones button lets you hear what it
listens to); ReaLimit's with its *True peak*, *Constant gain* and *Low
latency* options as buttons above its release (they're kept in ReaLimit's
own settings, not as parameters, so they can't be automated). A gate's line for where it
closes is dragged by its grip, in the middle, so the threshold's line can
always be taken anywhere else. ReaXcomp starts with the multiband canvas
(every band it has, up to eight, with its own switches; **+** in a band's
strip splits it in two, **×** takes it away, and a preset with more or
fewer bands is followed), and ReaSynth with
its oscillator over its envelope: one cycle of the wave (drag its pulse
width on the square's edge, its volume up or down), drawbars for the
square, saw, triangle and extra sine, a pitch ruler for the detune and the
extra sine's tuning, and a glide ramp as long as the portamento.
Rather have knobs? These eight (ReaEQ, ReaComp, ReaGate, ReaLimit,
ReaDelay, ReaVerbate, ReaXcomp, ReaSynth) have the *Layout* menu
every plugin has: their panel is the *Standard* layout, and **Copy to new
layout** makes a normal layout of their controls (or *New empty layout*,
or *New canvas layout*), edited like any plugin's; *Make … the default*
for every instance. Any other plugin of the right
kind can have one too, as a layout: panel menu **=** ▸ *Layout* ▸ **New
canvas layout** ▸ *EQ*, *Compressor*, *Multiband*, *Gate*, *Limiter*,
*De-esser*, *Saturation*, *Delay*, *Reverb*, *Modulation* or *Envelope*.
ReaDelay and ReaVerbate set themselves up. The canvas fills the left of the panel and
the plugin's other controls sit in columns beside it: the new layout starts
with the controls of the one you made it from, less those the canvas takes,
with their looks and the faceplate. Set it up in the window that opens —
name the plugin's controls for each role, or let **Guess from names** do
it; *Set up this layout…* in the same menu, the panel's own
button, or *Set up the … canvas…* in Edit Parameters brings it back.
Canvases show no text readouts of what they measure: they draw it.

**An EQ layout** has up to 24 bands. Name each band's controls — frequency,
gain, Q, a shape switch, an On switch, its Solo and its Stereo placement;
any can be left out — or **Guess** them from the parameters' names (it
looks for 16 bands, and keeps what's been learned). Drag a band's colour swatch up or down to
move it in the list; **Sort** puts the bands in the plugin's own order. A plugin's controls don't say what shape a
band is, so ChannelView **learns** it: it puts a copy of the plugin on a
hidden track between a pair of its own measuring plugins
(`TS_CV_Learn.jsfx`), plays noise through it and measures what each
setting does — every position of a switch, a range of gains (boost and cut
separately, since many EQs differ), each shape and the Q. A band whose
plugin reports its frequency, gain and Q (or whose controls read that way
through a custom range, *Values* below) needs only a quick check of each
shape, at each gain; bands that are alike (the same shape switch) are
learned once and share it. REAPER has to be processing FX while stopped
(Preferences ▸ Audio ▸ *Run FX when stopped*, on by default). The canvas is
ready once every band is learned; change a band's controls and it learns
that band again.
On the canvas, drag a node across for frequency (a switch snaps to its
settings) and up or down for gain; the wheel turns Q; double-click takes
the band out (flat, or off); Alt+click switches it off, or on again (it
stays, dim). The same works on ReaEQ's panel. Right-click a node for its shapes (a long
list comes in groups, by model), its slope, its stereo placement and its
On switch, or Alt+wheel to step the shape. The nodes say what the plugin's
own controls read. Where nodes sit together, band 1 is on top. A band
that isn't in use (Pro-Q's *Used* off) has no node. Over empty canvas a
faint band shows what a double-click there adds, its shape by where it is
(a high-pass at the bottom, then a low shelf, a bell, a high shelf, a
low-pass at the top); double-click puts it in the next free band.

**The spectrum.** An EQ canvas, ReaEQ's included, draws the track's
spectrum behind its curve, from the track's TS_TrackProbe (2.6.0): the
probe that measured gain reduction, input/output meters or Track Analyser
put there. Rest the pointer on the spectrum's line for a moment and it
holds, as a thick outline of the loudest it's been since you stopped, with
nodes on its peaks. Drag from a peak for a new bell there (up boosts, down
cuts); once you let go it's a band like any other. Move away and the
outline fades.

**Listening to a band.** Hover a band's node for a headphone button beside
it, and hold it to hear that band alone. A plugin with a solo of its own
for each band (Pro-Q 3 and 4) uses it; on any other, ReaEQ included, the
track's probe plays only the band's part of the sound.

**Stereo placement.** A band whose Stereo control is mapped has a letter
by its node — L, R, M or S, none for stereo; click it for the next, or
right-click ▸ *Stereo*. The main curve is the stereo bands'; each
placement in use has its own curve, in its own colour.

**ReEQ2** needs no learning: *Guess* (or a new EQ canvas) maps all 16 of
its bands from ReEQ2's own formulas, its frequency, Q and slopes, its
dynamics, and each of its 14 types drawn as ReEQ2 builds it. Its *Mode*
works as in ReEQ2: *Off* takes a band out, *Disabled* turns it off. Its
knobs read in Hz, Q, dB and dB/oct everywhere, without a layout too.
From ReEQ2 2.3 its Low Cut and High Cut are drawn resonant by their Q.
Its steeper bells and shelves are drawn at 12 dB/oct: ReEQ2 keeps their
slope to itself, not as a parameter.

**Ready to use.** Pro-Q 3 and 4, Kirchhoff-EQ and ReEQ2 come with their EQ
canvas mapped and learned, and Pro-C 2, Pro-C 3 and Cenozoix Compressor
with their compressor canvas mapped and measured. A plugin of these with
no layout of its own opens on it.

Bands can be any shape: bell, shelves, cuts at any slope up to 96 dB/oct
and brickwall, notch, band pass, tilt shelf, flat tilt, flat top, sword and
all pass. A plugin that names its shapes (Pro-Q's *Notch*, Kirchhoff-EQ's
*E LMF* or *Wall LP*) is drawn by the name it shows now, and its slope is
read from its own *Slope* control, so a change made in the plugin shows at
once. A switch with up to 64 settings can be learned.

Learning also keeps what a shape does that no formula catches — a console
type's long tail, a shelf's bump or dip, a boost shaped unlike its cut —
and the canvas draws it, smoothly, at any gain. The *Learned* column in the
setup says *measured shape* where a band has one. A plugin-wide switch that
changes every band (TDR Slick EQ's *EQ Model*) can be named as the
**Model** in the setup (ChannelView guesses it from the names; clear it if
it guessed wrong): learning measures every setting of it, which takes as
many times longer, and the canvas draws the one the plugin is on. Layouts
learned with an earlier ChannelView keep drawing as they did; learn again
(*Set up this layout…* ▸ *Learn*) to have the measured shapes.

An EQ layout can be a **dynamic EQ**: turn on *Dynamics* in its setup and map
each band's threshold, range, ratio, attack, release and dynamics switch.
Learning holds the dynamics off; the canvas draws each dynamic band's
reach, with its range node to drag, and the picked band's level going in
against its threshold. *DYN* on a band that isn't dynamic yet makes it
dynamic, with a range of −3 dB to start; on one that is, it turns its
dynamics on and off. Click a dynamic band's node for its dynamics
controls; click empty canvas to put them away.

**A compressor layout** maps roles to the plugin's controls: Threshold,
Input, Ratio, Knee, Attack, Hold, Release, Make-up and Mix, each optional.
The canvas takes the plugin's own values as fact, and a control that
doesn't read in its role's unit (a 1176's attack of 1 to 7) runs along its
range instead. A compressor's dB isn't always dBFS (an SSL bus compressor's
0 dB is −22 dBFS), so **Measure threshold** in its setup plays a sine
through a hidden copy at rising levels and finds where it starts to
compress; the canvas then draws and drags the threshold in true dBFS.
An attack or release that doesn't read in ms (a 0–10 knob, a 1176's 1 to
7) can be **measured**: *Measure timing* (measure the threshold first)
steps a tone through a hidden copy at five settings of each and times the
gain reduction. The panel then shows each one's real time beside its
setting, and Compare's *Copy A → B* matches them by time. A
knee reading 0–1 is drawn as a share, and ratios under 1:1 (expansion)
are drawn as such. Turn on **Reversed** for a *Compression* or
*Peak reduction* control (more of it is a lower threshold), or an attack,
hold or release that's fastest at the top. A compressor with no threshold
maps its **Input**: its threshold is drawn fixed (measured, or a guessed
−10 dBFS), and the input as a gain bar raised towards it from where a
signal at its 0 dB sits (−18 dBFS unless you set it); map its Output as
Make-up. A switched ratio or time snaps to the plugin's own settings (a
release's *Auto* sits after its longest time). Hold draws as a flat top on
the envelope. With a probe pair on the track, a live dot rides the curve.

**Gate and limiter.** A gate draws its open and close thresholds (solid
and dashed), the range floor and the ratio, with a lamp that lights while
it's open; a limiter its level history with the threshold (or input gain)
and the ceiling.

**Multiband.** Up to eight bands, split by shared crossovers or by each
band's own edges (as Pro-MB does). *All bands* shows the bands over the
spectrum, each with its threshold as a line across its range (drag it
up or down), and a strip each — sliders for ratio, attack, release, RMS
and gain — plus solo, bypass, a band's own
automatic make-up, automatic release and feedback-detector switches
where it has them, and its in-use setting; + BAND takes an unused band
into use. Click a band for the full compressor canvas. One reduction
meter for the whole plugin. The bands' levels and reductions are measured
for up to four bands (past four, the first three).

**De-esser.** Its band (split-band above the frequency, or around it) over
the spectrum, filled from the top as it reduces, and the waveform with the
reduced part in the reduction colour.

**Saturation.** ChannelView **learns** the plugin's curve on a hidden copy
— a sine at three levels, across the drive's positions and each style —
and draws it with the music's level riding it, the harmonics it adds, and
a VU-style drive meter: 0 is where the curve starts to bite. Tone controls
are held where they're set while it learns.

**Delay.** Every delay is drawn as echoes on one timeline: left above the
line, right below, the time across (in note values when synced), feedback
as the second echo, ping-pong, stereo modes (their meanings set in setup),
offsets and ratios. Up to 10 **taps** with their own time, level, pan and
feedback — click a tap's dot for its own controls. A *Filters* strip
draws the low and high cuts. ReaDelay's taps are added (+) and removed on
the canvas.

**Reverb.** Its energy over time — the pre-delay gap, early reflections
spaced by size and thinned by diffusion, the tail falling to −60 dB at
the decay time (or held, when frozen) — and, under it, *decay by
frequency* with the lows' and highs' crossovers and multipliers, a tone
tilt or shelves, and the low and high cuts. Style chips and FREEZE along
the top. A decay that doesn't read in seconds can be **measured**
(*Measure decay* plays bursts through a hidden copy). With a pre-delay
sync switch and note control mapped (*Pre-delay sync*, *Pre-delay note*),
a synced pre-delay is drawn as its note value at the project's tempo and
dragged from one note value to the next.

**Modulation.** A scope of its LFO whose timebase follows the rate, depth,
rate and phase handles, shape chips, and up to three **voices** (a
chorus's L/C/R, each in its own colour, with its pan). **Envelope:** the
ADSR with its curve handles.

**A short canvas** (under 200 px tall: a medium row in the TCP window's
overview, a short dock) keeps its graph and its handles. A compressor's,
gate's and limiter's times, and a de-esser's range, move from their boxes
to a strip along its foot: drag each along it (Shift: fine), or use the
wheel; double-click for its default. A compressor drops its make-up and
mix there, a saturation its harmonics (its knobs move off the curve), a
reverb its decay-by-frequency strip (under 260 px).

**On the overview's medium rows** a canvas fills its tile without its
free text (scales, readings, labels: hover a handle for its value), and
its own controls that have no room left, attack, release and mix and the
like, sit along its foot as values to drag, right of the layout's
controls and leaving out any that are already among them: a
compressor's times, make-up and mix, a gate's times, a limiter's release,
a de-esser's range (and its threshold, when there's no room for its
waveform), a delay's cross, width and mix, a reverb's size, diffusion and
mix, a modulation's delay, feedback and mix, a saturation's tone, output
and mix. Too many for the room, the lesser ones go first. A multiband's
bands show their switches alone.

### Values: when a plugin won't say

Some plugins report their values as bare numbers (Acustica's, for one:
a frequency as 0.35). Right-click a knob or fader ▸ **Values** ▸ *Custom
range*: type what its ends read (20 to 20k), the unit and the curve
(linear, log, squared), and it reads as that everywhere — the panel, the
tooltip, the numbers round the dial and the web page. *The plugin's own*
goes back. A plugin whose numbers are right but have no unit (a cutoff
reading 20000) needs no range: **Values** ▸ **Unit** ▸ *Hz* reads its own
number in that unit (20 kHz), whatever its range runs to. A readout that
has a unit of the same kind already is put in it too: *ms* on one reading
2000.0 ms shows 2.00 s. The same is in
the editor's *Values* row. For a knob, *Values* also holds the **numbers
round the dial**: *None*, *Values*, *0–10* or *Nothing* (no numbers and no
value under it either: the value's in its tooltip). A concentric knob's
has *Under it*: *Values* or *Nothing*.

## Options

**☰ ▸ Options…** is one window for how ChannelView looks and behaves. It
also opens from the TCP window's settings menu, and from a track fader's
right-click ▸ *Group looks…*.

- **Tabs:** the looks, ChannelView, Rack (Pro), TCP window and Web (Pro),
  then **Behaviour** and **Track rules** (below). Each look has settings
  of its own. The Rack, the TCP window and the web page *Follow
  ChannelView* to start; untick it to give one its own (it starts as a
  copy of ChannelView's). Changes show at once, in every window that's
  open.
- **Presets (Pro)** along the top: *Standard*, *Minimal dark*, *Minimal
  light* and *Studio*, and your own (**+** saves, renames or deletes). A
  preset sets every setting of the tab; your own keep *Faders & strips*
  too. A * after its name means something's changed since.
- **By time (Pro)**, beside the presets: the tab changes preset at the
  times you list, each preset holding until the next time (07:00 *Minimal
  light* and 19:00 *Minimal dark* to start). The arrow shows or hides the
  list; the lamp marks the one on now. A preset picked by hand stays until
  the next time; turning By time off keeps the preset that's on.
- **Colour:** Hue and Tint (shared with the other TS_ tools), the panel
  colour (Pro: any colour, light or dark, with the window, headers and
  text following it), and under **Colours** the palette: its greys, then
  three to pick (Pro; click a swatch to choose, right-click for its
  default again): the **accent** (from the hue), the **second accent**
  (across the wheel from the accent: a centred control's fill and the
  like) and **warnings** (red-orange: warnings and a bypassed plugin).
- **Controls (Pro):** the default knob (any style or recipe, or your own
  with *Customise…*, its colour and a value arc), button, dropdown and
  plugin fader — what a control with no style of its own draws as. For
  every tab: **Values under controls** (off, a value shows while you
  hover its control).
- **Panels (Pro):** corner rounding, the power switch (an icon or a
  lamp; the TCP window's take ChannelView's, as for the next), the
  header and foot hidden until the pointer is over them, and
  **Meter scales**: figures on the GR and In / Out meters, as on the
  fader meters (the web page's GR meters too). **Meter width**, those
  meters: *Normal*, *Narrow* (no readouts under them and no figures on
  them; hover for the readings) or *Thin* (narrower still), the TCP
  window's its own. On the ChannelView and
  Rack tabs: **Panel alignment**, left or centred. **Arrangement**
  (ChannelView, the Rack and the TCP window each): *One row* or *Stacks*
  (see *Stacks*).
- **Track buttons:** the track's colour on its name button (Pro: *Bar
  below*, *Bar above* or *Filled*) and the track icons.
- **Faders & strips:** each group's fader style and colour, strip width
  and background tint (folder parents, VCA leaders, FX returns and the
  Default), each group's **track colour** (see Track rules), REAPER's
  spacer size (needs SWS), and **Folder borders**: a
  bar down the left of a folder's strip in its colour and down the right
  of its last track's in that track's, name buttons included, 1 to 8 px, with a pair for
  each folder inside another. They describe tracks, not a window, so
  every tab shares them.
- **Text:** the font for the panels' text, for their headers, and for the
  action bars, each with its size and Bold, Italic and Underline. *Default*
  is ReaImGui's own; headers and action bars can follow the text. Pick a
  font from the list, *sans-serif*, *serif* or *monospace*, or type any
  installed font's name under *Other…*. A larger header font makes the
  header taller; control cells keep their size. Presets keep the fonts.
- **Sizes:** *Overall size*, 50% to 150%: everything together (controls, text, panels, meters, bars and the track row), each of ChannelView, the rack and the TCP window its own; then control spacing.
- **Depth (Pro):** the 3D effect, Lighting and Shadows.
- **The TCP window's tab** has its rows' own settings too: corner rounding
  for its track panels (Pro; the panels' own, or its own), background
  tint, folder indent (0 for none) and which track buttons show.
- **Behaviour:** *Float plugins without controls* (ChannelView and the
  rack each their own), *Offer canvases for new plugins* (Pro), *Use mouse
  wheel on controls*, *Adaptive units* (a readout of 1000 ms or more in
  seconds, of 1000 Hz or more in kHz) and *Return keyboard focus to REAPER*
  (needs js_ReaScriptAPI or SWS). The layout editor keeps Delete,
  Backspace and Ctrl+Z, C and V for itself while you work in it.
- **Track rules:** what happens when ChannelView adds or duplicates
  tracks, and how tracks are coloured and spaced (below).

The preview at the right shows the tab's look as you change it, and its
controls work.

## Hardware looks (Pro)

Everything here is Pro except **Track faders** and **Background tint**, at
the end. Right-click a knob or fader ▸ **Style** to give it a hardware face, and the
panel's **=** menu ▸ **Faceplate** to change the panel behind it.

- **Knobs:** *Arc* (the theme's own, and the default), *Skirted*, *Pointer*,
  *Trim pot*, *Round nose* (a round cap whose short, blunt nose is the
  pointer), *Bar* (a dome with a raised bar across it), *Fluted* (a domed
  body with finger flutes), *Bezel* (a black centre in a chrome ring),
  *Reverse bezel* (a satin black ring round a metal centre), *Hi-fi* (a
  spun-aluminium knob), *LED ring* (a ring of lamps close round an
  encoder, lit up to the value, or out from the middle on a centred
  control, in its cap colour), *Minimal* (the arc alone, with a pointer
  from the centre in its colour) and *Studio* (a shaded body, a white
  pointer and a thin arc just outside it). Knob caps are matte, the way the skirted
  knob's skirt is. Then the **recipes**, built from parts: *Bakelite*,
  *Machined*, *Red gloss*, *Chicken-head*, *Printed skirt*,
  *Soft-touch*, *Chrome*, *Two-tone*, *Cream fluted*, *Coin edge*,
  *Washer*, *Console*, *White rim*, *Dial*, *British* and *Wing*.
  The Style menu shows them all as pictures.
- **Value arc.** Style ▸ *Value arc* puts a lit arc round any knob in place
  of its ticks or dots: *Positive* (from the start of its travel up to the
  value), *Negative* (from the end back to it) or *Centred* (out from the
  middle), in the theme's fill colour or one you pick under *Arc colour*;
  on an Arc knob it sets which way its arc fills (its colour is the
  knob's). *Centred* also makes the knob centred: an Arc or LED ring
  face fills from the middle, and a modulator swings it both ways round
  its setting. *The same for its section* and *For the whole panel* pass
  it on. The web page shows it too.
- **Your own knobs.** Style ▸ **Customise…** opens the *Knob look* window:
  start from any recipe and change its body, grip (and how many flutes or
  grooves), top, pointer, material, colours (body, sides, rim, pointer
  ink), skirt (its material, colour, print and size, a knurled
  edge), washer, hex nut, inner cap, scale and **Shadow** (*Normal*, *None*
  for a knob sitting flush, *Tall*). Apply it to this knob, this section
  or every knob on the panel, and **Save as recipe** to have it under
  *Your recipes* in every Style menu. Recipes are kept in
  `TS_ChannelView_Recipes.ini` beside your layouts. **Faders:** *Flat* (the default), *Console*, *Rail* and
  *Slim* (a fine groove and a small cap, filled to the value in its
  colour — made for rows of narrow faders), *Dot* (a dot on a line,
  filled up to it) and *Ball* (a lit ball in a slot sunk into the panel).
- **Your own pictures.** Style ▸ **Image...** gives a knob a picture of
  your own: a **filmstrip** (a frame for each position, as KnobMan and
  WebKnobMan export them, running down or across) or one picture that
  **turns** with the value. ChannelView counts the frames from the gaps
  between them (with js_ReaScriptAPI), or from square frames; set
  *Frames* yourself if it's wrong. *First frame*: the lowest position or
  the highest. *Size*: smaller, fitting the dial, or larger. The value
  arc, the numbers round it and the modulation ring can be drawn over it.
  A button's Style ▸ **Image...** takes a strip of two frames (Off, then
  On) or a picture for each. A button that steps through its choices can
  have a strip with a frame for each choice; with its lamps set to none,
  the picture fills its place. A concentric knob's Style has **Outer
  image...** and **Inner image...**: the ring as a picture, the inner knob
  as another, or either one alone with the other drawn; **Matched to the
  outer** is for an inner picture made at the outer's size, the knob in
  its middle. A fader's Style ▸ **Image...** takes a **cap** over a
  **slot** (the slot stretched to the fader, or *kept* to its own shape)
  or a filmstrip; the cap travels the fader's place. *Shadow*: none (for pictures with their own),
  normal or tall, cast by the picture's own shape. Apply it to the one control, its section or
  every one on the panel. Pictures are copied into `Images/` beside your
  layouts, and the web page shows them too. Every picture you add goes
  into **Your pictures**, with its settings, for any panel: at the top of
  the Image... window, and under your recipes in the Style menu, where
  one click puts it on. Drag a picture or a recipe onto another to move
  it there; right-click one to rename it. The x in a
  picture's or a recipe's corner takes it away (it asks first); controls
  using it keep it, and a picture's file goes once nothing uses it. A
  knob's pictures and a button's are kept apart (right-click one to move
  it). The Style menu's lists (the styles, your recipes, your pictures)
  each fold away under their heading. Exporting layouts leaves them
  out unless you tick *Include their pictures*: share only pictures that
  are yours to share.
- **Cap colours:** Accent, Red, Orange, Yellow, Green, Blue, Grey, Cream,
  Silver, Stone, Black, White, Brown and Gold. *Apply to every knob on this panel* copies one
  control's look to the rest. **Copy style** (right-click any control)
  takes its style, colour, size (a fader's shape), scale, background and
  finish; **Paste style** puts it on another control, on any panel,
  *Paste style to every knob (fader, button) ▸ In this section / On this
  panel* does the lot, and in Edit layout, with several selected, *Paste
  style to the selected* does those. A pasted look takes only what fits: a knob's style stays
  with knobs, but its colour goes onto a fader or a button. A toggle's Style is the colour it lights
  when on (Amber, Green, Red, Blue, Yellow, White or the theme's), and so
  is a button row's, along with its face: *Flat*, *Lit lens* (dark tinted
  glass that glows when on), *LED window* (a lamp strip across its top),
  *Backlit* (a dark cap whose edge and lettering light up), *Minimal* (a
  flat block) or *Solid* (solid when lit, a fine edge when not). A toggle can
  also be a **switch**: *Bat toggle*, *Paddle toggle*, *Pill rocker*, *Lit
  rocker*, *Slide*, *Pill slider*, *Lamp button*, *Round button*, *Jewel
  lamp* or *Guarded toggle* (a cover to lift first), lit in its colour —
  except the *Pill rocker*, which doesn't light: its colour is the colour
  of its cap (black when it has none). With the 3D effect off the levers
  draw as the pill slider. Under either row of swatches, **[+]** opens the colour
  picker for any colour at all, with your recent colours beside it.
- **Defaults.** A control with no style of its own draws as Visual
  Options' default for its kind (*Controls*), so changing a default
  changes every such control on every panel. Style ▸ *Reset to default*
  puts a control back on it.
- **Faceplates:** Theme, Charcoal, Gunmetal, Aluminium, Steel blue, Navy,
  Cream, Cobalt, Amber, Stone, Racing green, Oxblood and Gold — or any
  colour at all: **[+] Custom colour…** after the list opens the colour
  picker (palettes, a picker and an eyedropper, below), and **Recent
  colours** keeps the colours of your own you've used since ChannelView
  started, for going back and forth between a few. The same goes for
  backgrounds and sections. Labels, values and scale ticks switch ink to
  stay readable on each, a custom colour's worked out from the colour
  itself. In the Faceplate menu, **Finish** gives any of them a surface:
  *Plain*, *Brushed* (aluminium's own unless you change it), *Anodised*,
  *Bright*, *Satin*, *Tolex*, *Leather*, *Wood*, *Crinkle*, *Enamel*,
  *Hammertone* or *Checker plate*, each in the faceplate's colour.
  **Strength**, under the list, sets how strongly it shows (0 to 200 %),
  for the faceplate, and for each section and background in theirs. The
  **Metallic flake** (a fine flake and sheen, like metallic paint) goes
  over any of them. **Gradient** (in the Faceplate menu, and a section's
  on a faceplate) runs from its colour to another: *Down*, *Across* or
  *Radial* (its colour in the middle). **Picture...** (in the Faceplate menu, a section's and a
  background's) puts a picture of your own on it instead: **Stretch**ed
  over it, **Fill**ing it (cut to its shape), **Tile**d at its own size,
  or with its **Edges kept** (the corners and edges as they are, the
  middle stretched, for a rack panel with screws at any size). A
  faceplate's picture **Covers** *The panel*, or *The grid*: over the
  grid's place alone, so a plugin's own face can be laid out on it. The labels
  on it take their ink from the picture's colour. Your surface pictures
  are kept in Your pictures, shown in those menus too: one click puts one
  on. The menus' lists of faceplates and pictures fold away. (On the web
  page a control's own background with Edges kept is stretched.)
- **The plugin's own colours** (Windows, with js_ReaScriptAPI). Every
  colour menu — faceplate, section, background, knob and fader caps, lit
  colours — has a **From the plugin** row: the eyedropper reads the
  plugin's window (it comes to the front for a moment, and closes again
  if ChannelView opened it) and keeps its main colours and its accents
  with the layout, one click each from then on. **Faceplate ▸ Match the
  plugin** does the lot: the faceplate in its main colour, section
  faceplates and backgrounds in the next ones, and its accent on buttons,
  Arc and LED ring knobs and Slim faders.
- **Numbered scales:** knobs print numbers round their dial — **Values**
  (the plugin's own, units left off and thousands as k, so 12000 Hz reads
  12k) unless a knob's **Values** menu (or the editor's *Scale*) says **0–10**, **None** or **Nothing**. A large knob has room for seven
  values (eleven for 0–10, or every step of a stepped knob with up to
  eleven); a medium one for three, its ends and middle (six for 0–10, or
  every step up to five). The knob keeps its size, so a number with no
  room for it in the cell is left out (its tick stays); a medium knob's
  value moves to its tooltip, and a small knob has no room for numbers.
  **Numbers in cap colour** (Style) prints them in the knob's colour
  instead of the faceplate's.

Only *Theme* and the *Accent* cap follow Hue/Tint; every other faceplate and
cap colour is fixed, the way hardware is. The menus stay open while you
click through them, so you can try a few and watch the panel change.
Options ▸ *Depth* ▸ **3D effect** (on by default) lights the panels
from the top left:
a gentle gradient on the faceplates (Theme stays flat), panel edges that
catch the light, and shadows under knobs, switches, styled buttons and
fader caps (not the Arc knob, which is a printed scale, nor flat buttons and
flat dropdowns, which are printed on the panel). One light lights everything, so
highlights stay put as a knob turns. **Lighting** sets how strongly (a
more pronounced gradient on faceplates and knobs above 100%), and
**Shadows** how deep and far the shadows fall.

Like everything else on a panel, the look is saved with the plugin's layout,
so every instance of that plugin wears it.

**Copy panel style** in a panel's menu takes its whole look — the
faceplate, its canvas colours, and for each kind of control (knobs,
buttons, button rows, dropdowns, faders, sections, lines, text) the look
most of that kind wear — and **Paste panel style** puts it on another
panel, any plugin's: every control of a kind the copied panel had takes
that kind's look. The copy stays until you copy another, so you can paste
it panel after panel.

**Track faders** — the Channel panel's, a mixer strip's, the TCP window's —
have looks too: right-click the fader for its **Style** (any of the fader
styles) and **Colour** (the cap colours, [+] for any colour, recent colours).
It acts on the selection when the track is part of it, as REAPER's menus
do, and is saved with the track in the project. **Group looks…** in the
same menu opens Options ▸ *Faders & strips*, which gives every **folder parent**, **VCA leader** and **FX return** (a
track with receives that's neither a folder parent nor in a folder) a look
of its own, and **Default** covers every other track — and whatever a
group leaves unset — all kept with ChannelView for every project. A
track's own choice wins, then its group's, then the Default, part by part,
and *Reset to default* takes it back to its group's (or the Default).
A VCA leader that's also a folder parent counts as a VCA leader.

**Background tint** gives a track's mixer strip, its name button and the
Channel panel a share of the track's colour. Each group in *Faders &
strips* has a **Background** strength (folder parents at 60% and everything else at
15%, say), and a track can have its own in the fader menu's **Background**
slider; *As group* goes back to its group's. Off by default. A light
colour is held back so the readouts on it stay readable. The TCP window's
rows follow, unless Options ▸ TCP window ▸ *Background tint* is
off; the fader
panel it opens always does. The web page has it too.

The Channel panel's header, like the fader panel the TCP window opens, is
in the track's colour.

## Controls

| | |
|---|---|
| drag up/down | change value |
| wheel over empty space | scroll the row of panels sideways |
| hold Shift | fine |
| mouse wheel | step (unless *Options ▸ Behaviour ▸ Use mouse wheel on controls* is off: then it only ever scrolls) |
| double-click | back to 0 when its range runs through 0 (a gain to 0 dB), else to its centre; the plugin's own 0, even with a custom range |
| hover | the current value, in a tooltip that stays put |
| right-click | control menu |
| click a stepped value | its list of choices |

In ChannelView's option sheets and dialogs every setting has its name in
small letters above it. A switch is a chip with a light: click it on or
off. A choice of a few is a row of joined chips. A slider shows its value
at the right; double-click or Ctrl-click it to type one.

### Lamps

A knob can have a lamp before its name, lit by the plugin's gain
reduction: right-click it ▸ **Lamp**.

- *Reduction* (compressors, limiters, clippers, a saturator's drive):
  green with signal and no reduction, amber reducing by up to 6 dB, red
  past that.
- *Gate:* green open, amber partly closed, red closed.
- *Automatic*, to start: on a layout without a canvas, a plugin whose
  gain reduction is metered gets one on its Threshold (a limiter's or
  clipper's Ceiling when it has no Threshold), as a gate's when its name
  says gate or expander. A canvas shows all this already.
- *None:* only the knobs you've set have one.

It's dark with no signal, or with the plugin bypassed. A plugin that
doesn't report its gain reduction has it measured by a TS_TrackProbe pair
(*Measured gain reduction*, below): choosing a lamp turns that on, and
offers to add the pair. The web page (Pro) shows the lamps too.

## Presets

The bar along the foot of each panel is the plugin's preset box: the
current preset in the middle (a `*` after it means the plugin has changed
since it was loaded), previous and next beside it, and **+** for *Save
preset…*, *Save as default…*, *Rename* and *Delete*. The default is the
preset REAPER loads whenever the plugin is added; ★ marks it in the list.

These are REAPER's presets, not ChannelView's: the same `presets/*.ini`
files, written exactly as REAPER writes them, so whatever you save shows up
in the plugin window's own preset box and the other way round. Saving
works for VST2, VST3, JS and CLAP; AU presets load but can't be saved from
here. **View ▸ Preset bar** hides the bar; the foot itself stays, for
the layout lock at its left.

Some plugins change programs without telling REAPER their parameters
moved, which would leave the controls where they were. After loading a factory
preset, ChannelView checks, and if nothing moved it hands the plugin its
own state back so REAPER reads every parameter again. A plugin that's slow
to say what preset it's on (VSL's Synchron Player takes a third of a
second) is asked only now and then.

## The master

With the master selected, the Sends panel shows its hardware **Outputs**
instead: level, mute and pre/post as on a send, and a button showing which
of the audio device's channels it goes to ("1/2", "5") — click it to move
the output or remove it. The add tile lists the stereo pairs and, under
Mono, the single channels. The master has no Receives panel. Its strip has
a **Mono** switch where other tracks have record arm (REAPER's *Master
track: Toggle stereo/mono*).

## Track colours

Right-click a track ▸ *Colour…*. The palette dropdown has what REAPER
7.81's colour picker has — the project's colours, the built-in palettes and
User 1 to 4 (from `reaper-colors.ini`) — and the old 16 custom colours
(`custcolors` in reaper.ini, the list SWS palettes load into). A click on a
swatch colours the track and closes; *REAPER's colour picker…* opens
REAPER's own, which works on the selected tracks. The built-in palettes
aren't saved anywhere REAPER can be asked for them, so ChannelView carries
a copy of 7.81's.

Under *Any colour*, the **eyedropper** beside the picker takes the colour
of anything on screen, in REAPER or out of it: switch it on, point, and
click — or press Enter, so the click doesn't land on another program —
and Esc puts it away. It needs the js_ReaScriptAPI extension (from
ReaPack). Every colour picker in ChannelView and the TCP window has it.

For its first 20 seconds the TCP window keeps REAPER's own track panel
shut: REAPER sometimes opens it again at startup.

Select a track anywhere (the mixer, ChannelView, a control surface) and
the TCP window brings it into view, scrolling the arrange view with it as
REAPER's own track panel does. Tracks pinned to the top (REAPER 7.83 and
later) stay in their band at the top of the window as the rest scroll
under it. A folder's tracks have its border round them when Options ▸
*Folder borders* is on, and with the overview on a selected track is
outlined from its row across to its plugins.

With ChannelView closed, the TCP window keeps the selected tracks right
as ChannelView would: probes in place and paired, ChannelView's helpers
back after an unfreeze, a console's stages following new and moved
tracks, and the settings a copied track carries. Whichever of the two is
open does it, never both. Collisions (Pro) mark the track buttons in the
TCP window too, along the foot of each row's panel.

In the TCP window, the settings menu's **Plugin delay (PDC) under
meters** shows each track's plugin delay compensation under its meter,
in samples and milliseconds — on tracks with any, when the row is tall
enough.

Options ▸ TCP window ▸ **Track buttons** choose which of monitoring,
record arm, mute and solo are on every row; with *Show the others while
on*, the rest appear only while they're on. Each keeps its own place, in
that order, so they line up down the panel. Press mute, solo or record arm
and drag down the column to set a run of tracks, as in the mixer;
double-click clears one. Monitoring cycles off, input and auto. A lane's
menu in the TCP window has **Remove envelope**, which asks first when the
lane has automation.

The TCP window's two toolbars are action bars like any other (see
*Action bars*): right-click one ▸ **Copy a REAPER toolbar** to fill it
with the buttons of any toolbar you've customised in REAPER. A button
whose action has a ChannelView icon gets that; otherwise REAPER's own
icon comes too, found in `Data/toolbar_icons` and the current theme's
folder as REAPER's toolbars find them (a toggle with an `_off` icon shows
its `_on` partner while it's on).

## Track templates

Right-click a track ▸ *Save as track template…* (with several selected, it
saves those). It opens REAPER's own dialog, with its usual options and
folder. With measurement taps on the track, ChannelView asks first whether
to keep them: *Yes* saves the track as it is, taps and channels included;
*No* leaves them out (and any plugin held at a channel count for them),
and they go back once it's saved. The probes stay either way. *Add track
▸ New track from template* brings one in, and **Add child from template**
or **Add sibling from template** (see Track rules) puts one in a folder
with the track.

Right-click a track ▸ **Duplicate track** copies it with its items;
**Duplicate track without items** copies everything else.

Each plugin's own ChannelView settings (the layout it shows, a folded
panel, a virtual control's setting, its page) go with the track: into a
template, a duplicated track, or a track copied and pasted. The copy takes
them up the first time ChannelView shows it.

## Track rules

*Options ▸ Track rules* sets what happens when ChannelView adds or
duplicates tracks, and how tracks are coloured and spaced. Everything
starts off: until you tick something, tracks are added as REAPER adds
them.

**Add child from template / Add sibling from template** (the **+** menu,
and right-click a track ▸ *Add track*): the name says what it does beside
the track you're on.

- On a top-level track that isn't a folder, it becomes one, with the
  template's tracks inside.
- On a folder parent, the template's tracks go into its folder, at the
  top or the bottom (*New children go*).
- On a track inside a folder, they go after it, in the same folder.

A template's own folders are flattened, or kept as a folder inside
(*Template's folders*).

**Adding and duplicating**

- **Number them:** Guitar 1 beside Guitar 1 becomes Guitar 2, in its
  folder or across the project; a lone Guitar beside numbered ones becomes
  Guitar 1. *Templates with more than one track keep their names* (a kit's
  Rack Tom 1 and 2), and *Leave these folders alone* lists folders that
  aren't numbered or sorted (Drums, say).
- **Sort the folder:** A–Z, or *Keep a series together* (Guitar 3 goes
  beside Guitars 1 and 2; nothing else moves).
- **Select and arm the new track:** the one with sends, when one has any
  (an instrument with its outputs), or all of them. *Disarm the others*,
  and with TS_TrackingMode installed, *Only in Tracking mode*.

**FX returns:** the sends panel's *New track*, *New track from template*,
*New track with FX chain* and *New track with plugin* (pick one from the
plugin list; the track takes its name) make a return: at the end of the
project or into a folder you name, numbered, and coloured as an FX return.

**Keep at the end:** a track's name (SUM to start, Desk & Tape's
summing track). Anything ChannelView adds at the end goes before it.

**Colours,** first match wins: your name rules (*contains* or *is* a
word, and a colour), then each group's track colour (*Faders & strips*:
VCA leaders, folder parents, FX returns), then the folder's colour or
shades of it. A template's own colour can win. A track you've coloured
yourself is left alone.

**Spacers:** before each folder, after each folder's last track, before
the FX returns, before the track kept at the end. With any of them on, ChannelView keeps the
spacers, and takes out others.

**When:** only on tracks ChannelView adds, or as tracks are added and
moved (also by REAPER or other scripts: a track added there takes the
rules' colour whatever colour it came with). *Apply to the project now* puts
every track right: it numbers every series (renaming as few tracks as it
can: Gtr DI 1, Gtr DI 1, Gtr DI 2 becomes 1, 3, 2), sorts the folders,
colours and spaces, and asks first about tracks coloured by hand. With SWS
auto colouring or auto layout on, the tab says so: the two would fight.

**Toolbar actions:** right-click a template or an FX chain in any of
ChannelView's menus ▸ *Make toolbar action…*. A template's action adds it
as a child or sibling of the selected track; a chain's adds an FX return
with it, sent from the selected track. They're in the action list as
*ChannelView - Add from template - …* and *ChannelView - New FX return -
…*, and their scripts in `Scripts/TS_ChannelView actions`.

## Files

| | |
|---|---|
| `TS_ChannelView.lua` | entry point — run this one |
| `TS_CV_Config.lua` | sizes, colours, glyphs, behaviour. All hand-editable |
| `TS_CV_Util.lua` | name cleaning, INI, parameter helpers |
| `TS_CV_FXTree.lua` | container-aware FX chain walk |
| `TS_CV_Containers.lua` | a container's own panel: the controls put on it, folding to it |
| `TS_CV_Mappings.lua` | the layout library |
| `TS_CV_Edition.lua` | Standard or Pro: finds Pro's files, and greys Pro's menu items without them |
| `TS_CV_Pro.lua` | ChannelView Pro's package; Standard looks for it (Pro) |
| `TS_CV_GridEditor.lua` | the grid editor (*Edit layout*) (Pro) |
| `TS_CV_Widgets.lua` | knob / button / stepped-value drawing |
| `TS_CV_Style.lua` | the look of option sheets and dialogs: captions, chips, switches, sliders |
| `TS_CV_VisualOptions.lua` | ☰ ▸ Options: its window, its presets, and each window's settings |
| `TS_CV_TrackRules.lua` | Track rules: adding from a template beside a track, numbering, sorting, colours, spacers, toolbar actions |
| `TS_CV_Panel.lua` | one plugin's panel |
| `TS_CV_Editor.lua` | the Setup Edit Parameters dialog |
| `TS_CV_Mixer.lua` | mixer view, and the shared track row (`MX.draw_row`) both views draw into |
| `TS_CV_PatchBay.lua` | the patch bay, under the name buttons and in the TCP window (Pro) |
| `TS_ChannelView_TCP.lua` | **ChannelView TCP**: ChannelView's track panel, beside REAPER's arrange view |
| `TS_CV_Arrange.lua` | where REAPER's arrange view and its tracks are, for the TCP window |
| `TS_CV_Overview.lua` | the TCP window's overview (Pro) |
| `TS_CV_OverviewAnalysis.lua` | under the overview's open row's chain: its spectrum (Pro) |
| `TS_ChannelView_TCP_Overview.lua` | the *Overview* action: the TCP window's overview on or off (Pro) |
| `TS_CV_RowHeight.lua`, `TS_ChannelView_TCP_Height_*.lua` | the row height actions: the overview's rows to names, faceplates or 1 to 3 rows of controls, for the selected tracks or all (Pro) |
| `TS_CV_Menus.lua` | the panels' menus, shared by ChannelView and the overview |
| `TS_CV_Upkeep.lua` | keeping the selected tracks right, by whichever window is open |
| `TS_CV_TrackStrip.lua` | asks the track row to scroll to the selection |
| `TS_CV_Browser.lua` | the add-a-plugin picker |
| `TS_CV_Search.lua` | the forgiving, ranked plugin search (picker, [+] menu and web page) |
| `TS_CV_FXIndex.lua` | REAPER's Developers / Categories / FX Folders metadata |
| `TS_CV_Channel.lua` | the pinned Channel panel |
| `TS_CV_Taps.lua` | routing for measured gain reduction, and reading it back |
| `TS_CV_ProbeLink.lua` | talking to TS_TrackProbe: through shared memory, or parameters on older probes |
| `TS_CV_MidiLearn.lua` | the MIDI learn bar |
| `TS_CV_Trace.lua` | the gain-reduction trace's data, shared with the web page |
| `TS_CV_Mod.lua` | macros and modulators: the plugin, the links, ranges and swings |
| `TS_CV_ModRack.lua` | the Macros and Modulators panels |
| `TS_CV_ModPat.lua` | the Steps' and MSEGs' patterns, to and from the modulator plugin |
| `TS_CV_Modulators.jsfx` | the ChannelView Modulators plugin. Goes in `Effects/` |
| `TS_CV_CanvasSetup.lua` | setting up a canvas layout for any plugin (Pro) |
| `TS_CV_CanvasMod.lua` | macros and modulators on a canvas's handles (Pro) |
| `TS_CV_RolePanel.lua` | the canvases for gates, limiters, multiband, de-essers, saturation, delays, reverbs, modulation and envelopes (Pro) |
| `TS_CV_Delay.lua` | the delay canvas's model: every delay as echo lines or taps (Pro) |
| `TS_CV_ReaFX.lua` | ReaDelay's and ReaVerbate's canvases, and adding and removing ReaDelay taps |
| `TS_CV_Busy.lua` | backing off while REAPER is busy |
| `TS_CV_MapPanel.lua` | an EQ layout's canvas (Pro) |
| `TS_CV_MapEQ.lua` | an EQ layout's bands: their shapes, reading and setting them (Pro) |
| `TS_CV_AutoFloat.lua` | Float plugins without controls: opening and closing their windows |
| `TS_CV_PluginColours.lua` | A plugin's own colours, read off its window (Pro) |
| `TS_CV_Freeze.lua` | freezing: REAPER's own, with the frozen plugins shown where they were and ChannelView's own plugins kept live |
| `TS_CV_Learn.lua` | learning and measuring on a hidden copy of the plugin: gain knobs; with Pro, EQ bands, thresholds, reverb decay, saturation |
| `TS_CV_Learn.jsfx` | the measuring pair it uses. Goes in `Effects/` |
| `TS_CV_GainCheck.lua` | checking a plugin's gain knobs, and measuring them |
| `TS_CV_Trimmer.jsfx` | the Trimmer plugin. Goes in `Effects/` (Pro) |
| `TS_CV_Trimmer.lua`, `TS_CV_TrimmerPanel.lua` | the Trimmer's insert, auto trim and listen; its panel (Pro) |
| `TS_CV_Units.lua` | reading a plugin's values from its own text (dB, Hz, ms, ratios) |
| `TS_TrackProbe.jsfx` | the probe that measures it (shared with Track Analyser). Goes in `Effects/` |
| `TS_CV_Sends.lua` | the pinned Sends panel and its add menu |
| `TS_CV_Share.lua` | importing and exporting layouts (*Layouts ▸ Import / Export*) |
| `TS_CV_ColourPick.lua` | the colour picker every colour dialog shares: palettes, eyedropper, recent colours |
| `TS_ChannelView_ToggleMixer.lua` | the *Toggle mixer view* action, for a shortcut or toolbar |
| `TS_ChannelView_PatchBay.lua`, `TS_ChannelView_TCP_PatchBay.lua` | open or close the patch bay, in ChannelView or its TCP window (Pro) |
| `TS_ChannelView_BypassModulation.lua` | the *Bypass modulation* action: every modulator on the selected tracks held still, or moving again |
| `TS_ChannelView_FloatSelectedPlugin.lua` | the *Float* action: the selected plugin's window opened or closed |
| `TS_ChannelView_SelectedPluginOwnWindow.lua` | the selected plugin's panel between its controls, its own window and cropped (Pro) |
| `TS_ChannelView_ToggleToolbars.lua` | the *Show/hide toolbars* action: ChannelView's drawers hidden, or the same ones back |
| `TS_ChannelView_ToggleRackToolbars.lua` | the same for the Rack's drawers (Pro) |
| `TS_CV_Toolbar.lua` | an action bar: its buttons, menus, switches, icon picker |
| `TS_CV_Thumbs.lua` | pictures of plugins for the plugin buttons and the plugin list (Pro) |
| `TS_CV_PopOut.lua` | popped-out panels: their windows, saved with the project (Pro) |
| `TS_CV_FXButtons.lua` | buttons that add a plugin or an FX chain |
| `TS_CV_Vendors.lua` | a colour, initials and a look per plugin vendor (Pro) |
| `TS_CV_Finish.lua`, `textures/` | faceplate, section and background finishes, and their texture tiles (copied to `reaper_www_root/` for the web page) (Pro) |
| `TS_CV_Switches.lua` | the switch styles for toggles (Pro) |
| `TS_CV_Light.lua` | the one light and the shadows (Pro) |
| `TS_CV_VU.lua` | the VU meter a layout can hold (Pro) |
| `TS_CV_Consoles.lua` | Desk & Tape's consoles: what goes where, gain staging, switching (Pro) |
| `TS_CV_ConsoleSetup.lua` | the Desk & Tape window (Pro) |
| `TS_CV_Tape.lua` | Desk & Tape's tape machines: what each one has, placing, drive, switching (Pro) |
| `TS_CV_ConsoleDrawer.lua` | the console panel in channel view (Pro) |
| `TS_CV_ConsoleState.lua` | reading and writing a Sonimus console's saved state (Pro) |
| `TS_CV_DrumPanel.lua` | DrumToolbox Pro's drum panel in channel view (Pro) |
| `TS_CV_Collisions.lua` | Collisions: the marks on the track buttons (Pro) |
| `TS_CV_Mask.lua` | the masking model Collisions uses (Track Analyser's TS_TA_Mask) (Pro) |
| `TS_ChannelView_ConsoleSetup.lua` | the action that opens Desk & Tape (Pro) |
| `TS_CV_KnobParts.lua` | knobs drawn from parts, for the recipes and your own looks |
| `TS_CV_KnobEditor.lua` | the *Knob look* window (Pro) |
| `TS_CV_Recipes.lua` | your knob recipes (Pro) |
| `TS_ChannelView_Rack.lua` | **ChannelView Rack**: the plugins down a column (Pro) |
| `TS_CV_Drawers.lua` | every action bar and where it is: drawers, windows, the TCP's, the web's |
| `TS_CV_ActionEditor.lua` | the Organise actions window, and importing and exporting bars |
| `TS_CV_ActionIcons.lua` | drawing ChannelView's icons, and finding the one made for an action |
| `TS_CV_ActionIcons.json` | the icons themselves, shared with the web page. Goes in `reaper_www_root/` |
| `TS_ChannelView_Toolbars.lua` | **ChannelView toolbars**: bars in windows of their own |
| `TS_ChannelView_OrganiseActions.lua` | the *Organise actions* action |
| `TS_CV_Startup.lua` | the Run-when-REAPER-starts option, and the `__startup.lua` surgery |
| `TS_CV_State.lua` | per-instance view state (collapsed), saved in the project |
| `TS_CV_Carry.lua` | those per-instance settings carried on the track, for copies and templates |
| `TS_CV_Steps.lua` | cached choices for stepped parameters (derived, deletable) |
| `TS_ChannelView_Web.lua` | the web companion's bridge — see *On a tablet* (Pro) |
| `TS_ChannelView.html` | the web companion's page. Goes in `reaper_www_root/` (Pro) |
| `TS_ChannelView.webapp.json`, `TS_ChannelView-*.png` | what lets a tablet install the page as an app, and its icons. Go in `reaper_www_root/` (Pro) |
| `dev/TS_CV_Test.lua` | offline tests — see `dev/NOTES.md`. Not installed |
| `dev/NOTES.md` | developer notes: how parts of it work and the pitfalls behind them. Not installed |
| `TS_CV_Diag.lua` | dumps what REAPER reports about the selected track's FX, and how much of your plugin collection the FX index resolves |
| `dev/TS_CV_Audit.py` | checks every ImGui call against your installed ReaImGui. Not installed |
| `TS_ChannelView_Mappings.ini` | your layouts (created on first save) |
| `TS_ChannelView_Recipes.ini` | your knob recipes (created when you save one) |

The layout library is plain text and safe to edit by hand; *Layouts ▸ Reload
library from disk* picks up changes without restarting. Every save keeps one
generation of backup as `TS_ChannelView_Mappings.bak.ini`.

### Sharing layouts

*Layouts ▸ Export layouts to file…* lists your saved layouts — the ones for
the selected track's plugins already picked — and writes the ones you pick
to a file you name. Send it to someone, and they use *Layouts ▸ Import
layouts from file…*: it lists what's in the file, marked *new*, *replaces
yours* or *same as yours*, and brings in the ones they pick. New ones start
picked; ones that would replace a layout you already have don't,
and importing them asks first. A layout you've locked here isn't replaced
(it shows as *yours is locked*) until you unlock it. The library as it was
is kept as the `.bak`. The file is an ordinary layout library, so a whole
`TS_ChannelView_Mappings.ini` imports too.

## On a tablet: the web companion (Pro)

`TS_ChannelView.html` puts ChannelView in a browser — built for an iPad in
landscape beside the desk, and fine in any modern browser. It shows the
selected track as ChannelView does (your layouts, styles and faceplates),
with the transport, macro buttons, sends and receives, the ReaEQ and
ReaComp canvases, gain-reduction traces, a mixer and a session navigator.

Two pieces, both installed by ReaPack with ChannelView:

| | |
|---|---|
| `TS_ChannelView.html` | the page. Lives in `REAPER/reaper_www_root/`, where REAPER's web interface serves it (with `TS_ChannelView.webapp.json` and its icons, for installing it as an app) |
| `TS_ChannelView_Web.lua` | the bridge: a background script that publishes the selected track's chain and applies what the page sends back. Runs whether or not ChannelView's window is open |

### Setting it up

1. **Turn on REAPER's web interface.** *Options ▸ Preferences ▸
   Control/OSC/web ▸ Add*, and choose **Web browser interface**. Pick a port
   (8080 is usual) and set a username and password under access control:
   anyone on your network who can reach that port can drive REAPER. The
   dialog shows the address REAPER is listening on.
2. **Start the bridge.** *Actions ▸ Show action list*, run
   **Script: TS_ChannelView_Web.lua**. It keeps running in the background
   (the action shows as on); run it again to stop it. To start it with
   REAPER, tick ChannelView's *☰ ▸ Web companion ▸ Start it with REAPER*, or
   run the **TS_ChannelView_Web_Startup** action. While it runs, a
   thin strip along the top of ChannelView's header shows it: green with a
   page connected, fainter green with none, amber when a page is open but
   the bridge isn't running. *☰ ▸ Web companion* starts and stops it.
3. **Open the page on the tablet**, on the same network:
   `http://<your computer's address>:8080/TS_ChannelView.html`. If Windows
   asks whether REAPER may accept connections on private networks, allow it.
4. **On an iPad**, *Share ▸ Add to Home Screen* opens it full-screen, like
   an app.
5. **On Android** (a Galaxy Tab, say), the full-screen button (four corner
   marks) at the right of the transport bar makes the page full screen — no
   address bar, no status bar. It remembers: a page left full screen goes
   full screen again at the first tap after it's opened (browsers only
   allow it from a tap).

### As an app on Android

Chrome can install the page as an app that always opens full screen, with
its own icon. It only installs from secure addresses, and REAPER's web
interface is plain `http`, so Chrome has to be told to trust this one
address, once:

1. In Chrome on the tablet, open `chrome://flags`, find **Insecure origins
   treated as secure**, enable it, and enter the page's address without the
   page name — e.g. `http://192.168.1.20:8080`.
2. Relaunch Chrome, open the page, and choose **⋮ ▸ Install app** (or *Add
   to home screen ▸ Install*).

The app is tied to that address, so give the computer a fixed address on
your network (a DHCP reservation in your router), or the app will lose it.

Installing by hand instead of with ReaPack: copy `TS_ChannelView.html`,
`TS_ChannelView.webapp.json` and the three `TS_ChannelView-*.png` icons into
`REAPER/reaper_www_root/` and `TS_ChannelView_Web.lua` into
`REAPER/Scripts/TS_ChannelView/` beside the other modules, then load the
script into the action list.

### What needs what

- Gain-reduction meters and traces need **TS_TrackProbe** on the track, as
  on the desktop.
- The spectrum behind an EQ canvas comes from the track's **TS_TrackProbe**
  (2.6.0), as on the desktop. Without one the canvas has no backdrop.
- Choices made on the page — collapsed panels, open traces and their
  windows, the mixer's height, whether the navigator and Actions bar show,
  which Macros and Modulators panels are open — are kept by the browser,
  so a tablet and a laptop can differ. Action buttons are stored in
  REAPER, so every device shares one set.

### Using it

- **Plugins:** knobs drag up and down; double-tap for the default. ⋯ on a
  header inserts, moves, opens or removes a plugin, sets its routing (in
  series or parallel), puts it in a new container. Press and hold a header,
  then drag, to reorder — into and out of containers, as on the desktop.
  Tap a container's square for its options. The dashed + adds to the end
  of the chain, and the chevron collapses a panel on this device.
  Oversampling is in the preset bar (or ⋯), a container's options, and
  **OS** under the fader for the whole chain; lit while it's on. ⋯ also
  sets a plugin offline or brings it back.
- **Freeze:** frozen plugins show where they were, as ice strips at the
  start of the chain; tap one to unfreeze. The **❄** beside **OS** under
  the fader freezes the track, or up to one of its plugins, or unfreezes
  it, as the desktop's button does.
- **Show:** the button with the columns icon, beside the Actions button,
  shows or hides the console, macros, modulators, sends and receives on
  this device.
- **Looks:** finishes, corners, switches, knob recipes, your own knob
  looks and concentric pairs draw as on the desktop. Options' *Web*
  tab (or ChannelView's, while it follows it) sets its colours, default
  styles, corners, power switch, auto-hidden header and foot, track
  buttons, Lighting and Shadows.
- **XY pads and concentric knobs** play here too: touch the pad to put the
  dot there; on a concentric knob, start on the inner knob or the ring.
  Modulated controls carry the same marks as on the desktop.
- **ReaEQ:** drag a node for frequency and gain, double-tap empty space to
  add a band, tap a node to select it and set its type and Q underneath.
- **EQ canvases** (ReaEQ's and the layouts'): touch and hold the spectrum
  for its held outline and peak nodes, and drag from a peak for a new
  bell. While a finger is down on empty space a faint band shows what a
  double-tap adds there. A band's stereo letter steps its placement when
  tapped, and its strip has a picker for it; each placement in use has its
  own curve. Hold the headphone button in a band's strip to hear it alone.
- **ReaComp:** the same canvas as on the desktop — drag the threshold line,
  the knee grips, the curve's end for ratio and the envelope's nodes; tap
  the Detector tab for the drawer.
- **Canvas layouts** of other plugins show their canvas too, with the
  layout's other controls beside it: drag an EQ node for frequency and
  gain, double-tap it to take the band out, tap it to select it for its Q,
  shape and slope underneath; drag a compressor's threshold, the curve's end for
  ratio (snapping to a switch's settings) and the envelope's nodes; the
  other kinds' handles, chips and taps work as on the desktop. They're set
  up on the desktop.
- **Pages, conditional controls and virtual controls** work as on the
  desktop: tap a tab to change page (the page is remembered per device), a
  control with a *Show when* rule comes and goes as its parameter or
  virtual control changes, and a layout switching rule switches the layout
  here too. Each plugin shows its instance's layout, as chosen on the
  desktop.
- **Wet:** in a panel's head where there's room (tap it for a slider), and
  a slider at the top of every plugin's ⋯ sheet and container's sheet.
- **Gain reduction:** tap a meter to open its trace; tap the trace for its
  window.
- **Mixer:** drag the bar labelled MIXER to any height (right down closes
  it, right up fills the page); the height is remembered on that device.
  Tap the bar to close it, and again to open it at that height. When it's
  short, the pan knobs go first, then the faders become knobs. Press M, S
  or R and drag along the row to set a run of tracks at once.
  Touching one of several selected tracks moves them all, as in REAPER. Tap
  a strip's empty space to select its track; double-tap it (or its name
  button) to collapse it to a narrow strip, and again to open it.
- **Folders:** tap the folder icon on a folder's name button to step it
  full → collapsed → hidden — REAPER's own folder state, so the track panel
  follows.
- **Master:** its Sends column is its hardware Outputs; tap an output's
  channel button to move it. The Mono switch sits under M and S.
- **Fader panel:** double-tap its empty space to collapse it, and again to
  open it.
- **Navigator:** the button to the left of the Actions button. Tap to move the
  edit cursor, tap a region's name to go to it, drag the box to scroll
  REAPER's arrange view.
- **Presets:** the bar along the foot of a panel — tap the name for the
  list, ‹ › to step, + to save, save as default, rename or delete.
- **Actions:** the bar of action buttons.
  The pencil turns on editing. + adds a button for any action (searchable)
  or a spacer, tap a button to change it (its label, icon and colour),
  press and drag to move it, × removes it. Menus, toolbar switches and
  ChannelView's icons from the desktop's Organise actions show here, and
  the bar reloads when it's changed there.
- **Keys** (with a keyboard): Space play / stop, R record, L loop, Home and
  End the start and end, ← → the previous and next marker, ↑ ↓ the previous
  and next track, M and S mute and solo it, Ctrl+Z undo, Ctrl+Shift+Z redo,
  X the mixer open or closed, and ? lists them. They do nothing while you
  type in a box.
- **Macros and modulators:** their panels sit beside the fader strip,
  staying put while the plugins scroll (Show
  hides them), folded until you open them. Macros play here — knobs,
  buttons, faders, dropdowns and XY pads — and a modulator's tile opens to
  its settings. Controls they drive follow them and show their range or
  swing, as on the desktop. The + tile adds a macro or a modulator.
  **Linking:** tap a macro's or modulator's ◯ (an XY pad has one for X and
  one for Y), then tap controls to link or unlink them, and Done. Hold a
  linked control (or right-click it) for its range: *At 0%*, *At 100%*,
  *Swap the ends*, *Whole range* from a macro; *Depth*, *Invert*,
  *Bipolar* from a modulator; and *Unlink*. Hold a macro or a modulator to
  link, rename or remove it. Colours and lanes are set on the desktop.
- **Console:** with a console set up in the project (Desk & Tape), its
  panel sits left of the fader strip, folded until you open it, as on the
  desktop (outlined while the console is in): the mix's type, Drive, *Console in*, A / B (hold it to hear the
  mix without the console), this channel's own switches, and a row for
  each bus (its level, type, in or out, group, noise, and its own drive or
  Fat). With TAMD + THS, The Hot Summer's controls are under the buses. Its
  plugins stay out of the row, as on the desktop. Setting it up is done on
  the desktop.

## While REAPER is busy

On a long job — a plugin scan, say — REAPER keeps running scripts behind
its progress window, and ChannelView reading plugins every frame would
get in the way. It times its own frames, and when they suddenly take many times
longer than usual it shows *ChannelView is waiting while REAPER is busy…*
and stops reading plugins, trying again once a second until REAPER is
free. A machine that's simply slow never trips it: it goes by what a frame
usually costs on that machine. If frames stay slow for 15 seconds, that's
taken as what a frame costs now and it carries on, so it can never be left
waiting. The web companion backs off the same way.

## Installing

**ChannelView:** Extensions ▸ ReaPack ▸ Browse packages ▸ *TS_ChannelView*
(the TS-ReaScripts repository) ▸ Install, then run it from the Actions
list. Needs the **ReaImGui** extension (ReaPack). SWS is optional — it only
powers *Layouts ▸ Show the library file*.

**ChannelView Pro:** Extensions ▸ ReaPack ▸ Import repositories ▸ paste the
link that comes with Pro, then Browse packages ▸ *ChannelView Pro* ▸
Install, beside ChannelView. Keep the two on the same version: update them
together. If they differ, ChannelView says which one to update (once, and
on a button in its header until then) and runs without Pro meanwhile; the
Rack and the web companion say so and don't start. For the tablet page,
see *On a tablet* above.

**TS_FXFrame** (Pro: Windows, Linux and macOS), for a plugin's own window in its panel and
ChannelView Strip: in
the same Pro repository, Browse packages ▸ *TS_FXFrame* ▸ Install, then
restart REAPER (an extension loads as REAPER starts). Without it, panels
show their controls as before.

## Stepped parameters

A stepped parameter (filter type, oversampling, a mode selector) opens a
list of the plugin's own choices. Those labels have to be **discovered by
sweeping the parameter** — the ReaScript API has no read-only enumeration,
so the only way to learn what position 3 is called is to set it and read
the formatted value back. The sweep runs once, restores the original value,
and is cached for the session.

Each plugin is swept **once, ever** — the results go into
`TS_ChannelView_Steps.ini`, so a plugin you've used before has its list ready
the moment it appears, with no sweep at all. That file is derived data:
delete it and it rebuilds. *Rescan choices* on a control drops one entry and
sweeps again, which is the fix if a plugin update renames its positions.

Scanning is also budgeted — `C.SCAN_BUDGET` parameters per frame — because
the first frame a chain is drawn would otherwise try to sweep every stepped
parameter at once. Spread over frames it finishes within a second and
nothing stutters.

**Clicking a control always gets you the list**, whatever the transport is
doing. Asking for it is a deliberate act, no different from turning the
knob, so it scans on the spot rather than refusing.

What the transport holds back is *background* scanning — the sweeping the
window does on its own when a chain appears. The reason to wait there is
that some plugins do expensive work on a parameter change (a convolution
reload, a linear-phase kernel rebuild, an oversampling reallocation), and
sweeping one of those unbidden mid-playback can cause a dropout. Set
`C.SCAN_WHILE_PLAYING = true` to let background scanning run too.

The one hard rule: **nothing sweeps while automation is recording**. A
sweep under write, touch or latch writes the whole sweep into the lane,
which is damage to the project rather than a click — so that is refused
even for an explicit click, and no setting overrides it.

Most plugins say what each setting is called without being moved, and a
dropdown reads its whole list that way when it's opened or stepped — no
sweep, and a list that changes with another control (a reverb's presets
with its bank) is always the current one. A plugin that only names the
setting it's on (Valhalla's) is moved through its range once, as above,
and put back; its dropdowns then step one setting at a time and open
their list.

Some plugins don't say a parameter has steps, though it does (Stepic's
pattern number). Where the plugin's readout along its range is a short
list (1 to 16, say), *Show as* ▸ *Dropdown*, *Stepped knob* or the button
rows find it and keep the count; otherwise right-click ▸ *Values* ▸
**Steps** sets it yourself (the editor has a *Steps* row too), each setting
an even step along its range.

A **stepped knob** (Show as ▸ *Stepped knob*) turns like a knob but lands
only on the parameter's positions — the plugin's own choices once they've
been read. It keeps count of a slow drag, so it clicks round one position
at a time; the wheel moves one position a notch.

Until a parameter has been scanned, the control steps instead: **clicking
cycles** through the positions and wraps around at the end, Shift-click goes
back. The wheel steps too but stops at each end rather than rolling over —
clicking is "give me the next one", where stopping dead looks broken, while
scrolling is a scrubbing gesture, where a silent wrap is a nasty surprise. A
small caret marks the controls that have a list.

## Run when REAPER starts

**☰ ▸ Run when REAPER starts** adds a fenced block to
`Scripts/__startup.lua` that calls this script's own action, the same way
Track Analyser does. It is careful with that file: it is the one thing
here that can break things **other than this project**, since everything
else you auto-start runs from it too. Three rules:

1. **A backup first**, every time, to `__startup.lua.bak`.
2. **The result is compiled before it is saved.** `load()` on the new
   text catches a mangled edit while it is still a string in memory. A
   startup file that doesn't parse is never written.
3. **Lines this script did not write are not touched.** Its block is
   fenced with markers and only that is ever removed. If the command id
   turns up *outside* the fence — added by hand, which is how most people
   get there first — the menu says so and leaves it alone rather than
   editing somebody else's line.

## Taking something out

A **send** carries a small **x** in its bottom-left corner, inset past the
colour bar. Only submitted while the pointer is over the cell, so it costs
nothing and hides nothing the rest of the time.

Sends only. A parameter comes off a panel from the setup dialog or its own
right-click menu; an x on every knob would be clutter buying nothing. A
send has nowhere else to be removed from, which is the whole argument for
putting one there.

## Double-click means default

Every control — knob, fader, toggle, stepped combo, channel button — goes
back to its default on a double-click:

| | |
|---|---|
| a plugin parameter | REAPER's own default, from `TrackFX_GetParamEx`'s `mid` |
| the channel fader | unity |
| pan | centre |
| a send's level | unity |
| pre/post | post-fader, which is REAPER's default for a new send |
| mute, solo, phase, record arm, sidechain | off |
| monitoring | off — the only way out of a three-state cycle without going round it |

**Ctrl+click** (Cmd+click on a Mac) a knob or fader to type a value:
a plugin's in its own terms (*-3*, *2k*, *250 ms*, *+5 semi*; a number
with no unit is in the unit it shows now), the channel's volume in dB
(*-6*, *-inf*) and its pan as *30L*, *15R* or *C*. Enter sets it, Escape
leaves it. A dropdown takes a setting by its name, or the start of it
(*pla* for *Plate A*), or a number, which picks the setting nearest it
(*-7* on a semitone list). On a dual knob it types into the part under
the pointer, the inner knob or the ring; on an XY pad, X on its left half
and Y on its right.

On a two-state button a double-click is the same as two clicks, so the
first click toggles and the second click's default wins. That is
deliberate: the result is the same either way, and the alternative is
swallowing clicks on the chance that a second one is coming.

## RMS, and what it actually is

REAPER exposes no sample-level RMS. `Track_GetPeakInfo` is a peak and
nothing else, and there is no second call that gives an average. So the
RMS reading here integrates the **per-frame peak envelope** over
`C.RMS_WINDOW`, in power rather than in decibels — averaging dB would read
high on peaky material and quietly flatter the mix.

That makes it a fast VU rather than a programme RMS: on dense material it
sits a few dB under a true one, on sparse material it tracks closely, and
it can't see anything that happens between two frames. Worth knowing
before you mix to it.

It's computed **per channel** and drawn as a narrow strip down the *outer*
edge of each channel's bar — left of the left bar, right of the right one.
The peak stays the wide bar and the thing you read first; the RMS sits
beside it without ever being mistaken for a channel of its own. The figure
is printed under the meter with an `r` after it.

## Clipping

Three steps, and the bar and the readout always agree because both come
from `W.level_colour`:

| | |
|---|---|
| below −6 dB | the normal colour |
| −6 to `C.LEVEL_HOT` (−0.2) | amber |
| `C.LEVEL_HOT` to `C.LEVEL_CLIP` (0) | orange — hot |
| at or above `C.LEVEL_CLIP` | **hard red** |

Clipping is a different *kind* of news from "hot", so it gets a colour of
its own rather than more of the same orange.

The peak-hold line takes `W.level_bar_colour` too — the colour the bar
*would* be at that level — so the line and the bar beneath it can never
say different things.

## Format badges

A plugin installed in more than one format produces entries with identical
names, and picking the wrong one is how you end up with the VST2. So each
entry in the add menu and the search dialog carries a coloured badge with
the format on it, drawn over the leading space of the label from the menu
item's own rectangle so it lines up whatever the font.

The hues in `C.FORMAT_HUE` are **absolute**, not theme-following: the badge
is an identity, not decoration, and VST3 has to stay the same colour
whatever the base hue is set to. A format that isn't listed still gets a
neutral badge rather than nothing.

## Spacer tracks in the send menu

Tracks whose name is nothing but punctuation — `--------`, `~~~~` — are
spacers people use to group a template, so the send menu shows them as a
gap rather than as somewhere you can send to. The rule is deliberately
strict: **punctuation only**. A labelled divider like `== BUSES ==` stays a
destination, because guessing wrong there hides a track you meant to send
to, which is worse than listing one you didn't.

## A bypassed plugin still answers

`GainReduction_dB` keeps reporting whatever the plugin last measured when
you bypass it. It has stopped processing, not stopped talking. Read as
is, the meter would freeze at the reduction it happened to be doing at
the moment you switched it off — a number that is not true of anything.

`T.gain_reduction` returns 0 for a disabled FX before asking. The peak
hold then decays from where it was rather than sticking, because it is
fed a real zero instead of a stale six.

## What it doesn't meter, and why

Gain reduction is **self-reported**: the plugin already computed it and
REAPER will hand it over (`GainReduction_dB`), so it costs one call and
touches no audio. There is no level equivalent in the API — nothing gives
you the signal at an arbitrary point in an FX chain. Per-plugin input and
output levels would mean inserting probe FX either side of every metered
plugin, with PDC compensation, and the reading would still only be a level
*difference* that makeup gain and wet/dry quietly corrupt.

So anything beyond self-reported reduction needs probes: the measured
gain reduction and input/output meters below use a TS_TrackProbe pair
(and, by default, so does the meter of a plugin that reports its own),
and ChannelView only adds one when you press a button that says so. A
whole track's signal path is Track Analyser's job.

### Measured gain reduction

A plugin that doesn't report its reduction can still be *measured*. Tick
**Measure gain reduction (estimated)** in its right-click menu or in Setup
Edit Parameters. Every instance between a TS_TrackProbe pair (one at the
start of the chain, one at the end) then gets a meter, in pink rather than
the reported amber.

The probes are a small JSFX installed with ChannelView. They don't change
the audio while you play and sit idle until something reads them. The
**Probes** button in the header bar adds a pair to the selected tracks
that lack one, after asking. Inside a container is fine, so a pair baked into
a track template works as is. On a track whose first plugin is an ARA plugin
such as Melodyne, which REAPER keeps first, the first probe goes second, and
an ARA plugin added from ChannelView goes in first, ahead of the probes. On
a track that starts with an instrument, the first probe goes after it: what
goes into an instrument is MIDI, and the probes' quiet test signal has to
reach the plugins after it. When the track gives the instrument audio
(armed with an audio input, a receive, an audio item: a vocoder, say), the
probe goes in front of it instead.

The probes are kept out of the plugin row, and the **Probes** button says
what's there: dim with none (click it to add a pair), lit with a pair,
teal when this track feeds TS Visualizer's spectrum, amber when one of
the pair is missing. A track left with one probe of the pair gets the other
back when ChannelView shows it, unless the other is frozen (it comes back
with the unfreeze). With any there, clicking it opens a menu: *Add the
missing probe*; *In the Visualizer's spectrum* — *Not included*, *Before
the chain* (the pre probe) or *After the chain* (the post probe); and
*Remove the probes…*, which asks first, saying how many plugins they
measure, and takes the measuring routing out with them. ChannelView keeps
them at the ends of the chain: insert, move or remove a plugin and the pre
probe goes back to first (second behind an ARA plugin) and the post probe
to last. One dragged into a container comes back out; a pair put together
inside a container is left there.

The probe has **no parameters**: nothing of it shows in automation or
learn lists, and measuring never makes it REAPER's *last touched*
parameter. ChannelView and Track Analyser talk to it through shared
memory, and the first probe on a track is the pre, the last the post. A
project saved with probes older than TS_TrackProbe 2.0.0 keeps running
them until it's reopened, and both work with them.

Nothing is inserted next to the plugin. ChannelView routes a copy of what
goes in and what comes out on spare channels, from 5/6 up, skipping any
pair a plugin, send or receive already uses; one routed onto theirs later
moves them to free channels. The post probe compares the
two in ten bands. Up to eight plugins per track (four with a probe older
than TS_TrackProbe 2.3.0, until the project is reopened). Only the tracks
on screen are measured: the one in channel view, the mixer strips in view,
and the web companion's. The rest cost nothing until you look at them,
and their zero is still measured while stopped, so they read right as
soon as they appear. What was changed is written
on the track (`P_EXT:TS_CV_TAPS`) and taken out exactly when you untick it.

When the copies need more channels than the track has, ChannelView raises
its channel count. Plugins that follow the track's channel count (many
VST3s: Pro-C 3 is stereo on a 2-channel track and 9.1.6 on 16) are held
at the count the track had first, so their layout and pins, a sidechain
included, stay as they were. One added later is held too. Removing the
probes puts the channel count back and lets them follow it again, unless
something else on the track now uses the channels above.

A plugin inside a container is measured too, however deep it sits. Each
container on the way gets the extra pins to carry the copies out. Pins are
only ever added, and the added ones are left empty when you untick. A
plugin running in parallel with another, or inside a container that does,
isn't measured, because its own output isn't what the chain passes on.

Its zero, what "no reduction" looks like, is measured while stopped: when
the plugin is first measured, and again after you touch it. The first probe
plays a second of pink noise at −60 dBFS and one at −50 through the chain
while the last probe keeps the track silent. It waits for a second of quiet,
stops if you play or anything comes in, and isn't done on a track armed to
record or while ChannelView is learning a plugin. It needs REAPER's *Run FX
when stopped* (on by default). Until then the zero is learnt from the music,
which reads low on a compressor that never lets go. A gate or expander is
shut on the test signal, so its zero is learnt from the music too; once
it's been seen opening it's known to be a gate, and while nothing comes
in its reading holds at its closed level rather than falling to 0. A
plugin at 50% mix reads about half. **Measure the zero while stopped** in
Setup turns it off.

**Make-up gain.** Moving a plugin's make-up gain changes its output as
reduction would, so the measured reading takes it out, automation
included, and moving it doesn't count as touching the plugin. The same
goes for its input and output gains (the extra reduction a higher input
brings is measured). Which controls: those named as a gain the whole
signal goes through (*Makeup*, *Make-up Gain*, *Out Gain*, *Output*,
*Output Trim*, ReaComp's *Wet*, *Input*, *Input Gain*, *Gain*), added
together; a compressor canvas's *Make-up*; a multiband canvas's *Output*
and each band's *Gain*; or, once checked, the ones you said. A knob that
reads 0 to 10 or 0 to 100 (Comprexxor's *Input*, White 2A's *Gain*), or
whose dB readout isn't its real gain (Comprexxor's *Output*), is measured
along its travel on a hidden copy of the plugin (your own plugin isn't
touched), and from then on followed like any other.
Needs TS_TrackProbe 2.5.1 (with ChannelView 4.0.2 and Track Analyser
2.7.1): reopen the project after updating.

**Checking a plugin's gain knobs.** The first time the probes measure a
plugin, a note on its panel asks *Check its gain knobs?* while playback
is stopped. **Check…** lists the knobs it found by name, each as an
*Input gain*, *Make-up gain*, *Output gain* or *Not a gain*: correct any,
add one it missed, then **Measure**. A small window shows which knob is
being measured and how long is left; you can carry on meanwhile, or
Cancel. A readout that turns out right is followed as it reads. *Not now*
asks again next time ChannelView starts; ✕ never asks for that plugin.
Panel menu **=** ▸ **Check gain knobs…** does it any time, and (Pro)
learning a compressor's canvas ends with it. What you say is the
plugin's, in all its layouts.

**While playing**, the measured zero is checked against the music. A
steady stretch where the plugin passes more than its zero allows means
its gain went up, and the zero follows. After you touch the plugin
(in ChannelView or its own window), quiet steady stretches bring the zero
back to where quiet passages sat before the touch, so a gain turned down
is caught too, and a threshold moved on a compressor that never lets go
isn't mistaken for one. A gain turned up and then back down is caught
without quiet passages: the zero goes back, never below where it was
measured. While a followed gain knob is moving, and for a second after,
the zero isn't checked. The next stop measures it again. Needs
TS_TrackProbe 2.7.4: reopen the project after updating.

A plugin's latency needs nothing: REAPER already holds back the channels a
plugin doesn't use by the latency it reports, so the copies arrive in line.
A plugin with a sidechain input on channels the track only has because of
the copies (3/4 on a two-channel track) has that input unplugged while the
probes are in, so it doesn't key from the silence there; it's plugged back
when they come out.

### Input/output meters

**Input/output meters** (right-click a plugin, or Setup) puts two slim meters
on its panel: what goes into the plugin and what comes out, from the same
probe copies. Under them is the change in level, output RMS minus input RMS.
It works for any plugin between the probes, including ones that report their
own reduction; those are tapped for their levels alone. Gain reduction and
levels together share the limit of eight plugins per track. On a canvas the
two meters run down the panel's left and right edges. An instrument (VSTi,
VST3i, CLAPi, AUi) at the start of the chain has its output meter only,
read by the first probe (TS_TrackProbe 2.10.0): what goes into it is
MIDI. One the track gives audio has both.

Two panels side by side with their meters on, the second plugin straight
after the first, **share one meter** in the gap between them: the first's
output is the second's input. Under it is the first plugin's change. Each
panel keeps its own where something sits between them (a plugin hidden,
folded or running in parallel, a container's edge).

### The gain-reduction trace (Pro)

**Click a gain-reduction meter** and it opens out into a trace beside it:
the plugin's own output waveform, its input faintly behind, and its
reduction drawn down from the top, the way Track Analyser draws the whole
track, for just this plugin. Click the meter again to close it.
Right-click the trace for its window: 1, 2, 4 or 8 beats (tempo-locked, so
hits land in the same place every pass) or 1, 2 or 4 seconds. Stop the
transport and the last pass stays on screen.

The trace lines itself up: about once a second it compares the plugin's
output with what went in, and its reports with the reduction that shows,
and draws each at the delay where they agree — a plugin whose meter runs
early, late or in step with its output all come out right.

The audio comes from the probes, so the track needs a TS_TrackProbe pair
(1.8.0 or newer: reopen the project after updating). A measured plugin is
already tapped, and so is one that reports its own reduction while its
meter is set to *Measured*; set to *The plugin's own*, it's tapped for its
levels while its trace is open, which counts toward the eight taps a track
can have.
The waveform shown is one track's at a time, the selected one's. With
nothing to show, the trace says why: *needs TS_TrackProbe* (no pair on the
track), *outside the probes* (the plugin isn't between them), *in
parallel* (it is, but runs in parallel, which a tap can't measure), or
*connecting…* while the tap is being laid.

### Wet

Every panel header shows the plugin's wet %, REAPER's own wet/dry mix,
where the panel has room for it. It's dim at 100% and highlighted
otherwise. Click it for a slider. The panel menu has the same **Wet**
slider at any width, and a container's menu has the container's.

## Where this came from

Macros and modulators are **Saxmand**'s idea (Jesper Ankarfeldt's **FX
Modulator Linking**), with thanks to him for his blessing to build on it.
What ChannelView takes from it: modulators living in the track's own chain
as a plugin whose parameters drive other plugins' through REAPER's
parameter links, so the modulation is part of the project rather than of
the script; the kinds of source (macros, an XY pad, an on/off button, an
LFO, an audio follower, MIDI sources); one source driving many controls;
reaching a plugin inside a container by exposing its parameter up through
each container; and the list of synced LFO rates. Apart from that list,
none of his code or JSFX is used. What ChannelView decided against: his
separate modulator plugins in a *Modulators* container (it has one plugin
of its own, ChannelView Modulators, at the top of the chain), and any
compatibility with his script — it doesn't read, control or need setups
made with it; the two are independent. Also left out: his A/B snapshot
slider, the curve-mapped (MSEG) and 4-in-1-out modulators, the counter,
and mapping by touching a plugin's parameter.

The parameter-mapping idea, the per-plugin layout library and its file
format were taken from Wormhole Labs' **StripLink** — the concepts and the
file format, not the code. No StripLink source is reproduced here.
StripLink puts the idea behind a JSFX embedded UI; ChannelView moves it
onto ReaImGui, so panels can be any size and write parameters directly.

The container-aware chain walk is ported from **RackLib.lua**, shared by my
own **Plugin Rack.lua** and **Docked Plugin Display.lua**. That code is
mine. The difference in approach is that Plugin Rack reparents each
plugin's real GUI into a pane, while ChannelView draws its own controls
instead.

The Hammertone finish is made from TextureCan's *Hammered Copper* height
map (CC0). The other finish textures are generated.

Nothing here derives from TK FX Browser, TK Workbench or any other
third-party script — I checked line by line before release.
