--========================================================
-- @description TS Looper -- a practice looper: backing from a chord progression, layers on top
-- @author Tim Shadgett
-- @version 1.1.0
-- @changelog
--  Time signatures: 3/4, 6/8, 12/8, 5/4 and 7/8 as well as 4/4, with a
--  choice of grouping for 5/4 and 7/8. Drums, keys and bass follow the
--  meter, and the chord window counts in its beats. In 6/8 and 12/8 the
--  BPM counts dotted quarters. Presets carry the meter; older ones load
--  as 4/4.
-- @about
--  # TS Looper
--
--  A practice looper for REAPER. Type a chord progression, pick a groove,
--  and it builds drums, keys and (optionally) bass for the loop, with a
--  region for each chord. Then record your own parts on top, one pass at
--  a time, building the loop up layer by layer.
--
--  * Setup: key, tempo, time signature (4/4, 3/4, 6/8, 12/8, 5/4, 7/8),
--    drum style, keys voicing, bass line, the chords
--    and their lengths. Presets, and a one-line preset format you can
--    paste in or share.
--  * Instruments: choose the instrument for each backing track from your
--    installed plugins, or let it pick EZdrummer 3, EZkeys 2 and EZbass,
--    falling back to REAPER's ReaSynDr and ReaSynth.
--  * Layers copy a track of yours (input, colour, FX), so recording a
--    guitar or bass layer is one key. An empty armed track is always
--    ready to play into.
--  * Chord window: the current and next chord, a beat countdown that
--    turns amber before each change, and the loop with a playhead.
--
--  Every step is an action, for shortcuts, toolbars or a footswitch.
--
--  Needs ReaImGui.
-- @license MIT
-- @provides
--   [nomain] TS_Looper_lib.lua
--   [main]   TS_Looper_ChordWindow.lua
--   [main]   TS_Looper_RebuildBacking.lua
--   [main]   TS_Looper_PlayLoop.lua
--   [main]   TS_Looper_RecordLayer.lua
--   [main]   TS_Looper_Stop.lua
--   [main]   TS_Looper_AddLayer.lua
--   [main]   TS_Looper_UndoLayer.lua
--   [main]   TS_Looper_ClearLayers.lua
--========================================================
-- TS_Looper_Setup.lua -- the Setup window: progression, tempo, drums,
-- keys, bass, presets, instruments and recording.

local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

if not reaper.ImGui_GetBuiltinPath then
  reaper.MB("TS Looper needs ReaImGui. Install it via ReaPack (ReaTeam Extensions).", "TS Looper", 0)
  return
end
package.path = reaper.ImGui_GetBuiltinPath() .. '/?.lua'
local ImGui = require 'imgui' '0.9'

local ctx      = ImGui.CreateContext('TS Looper')
local p        = L.currentPreset()
local presets  = L.loadPresets()
local presetIx = 0
local newName  = ""
local msg      = ""
local filters  = { drums = "", keys = "", bass = "" }

local function shortName(add)
  if add == "" then return nil end
  return (add:gsub("^%w+:", ""))
end

-- A combo of installed instruments with a search box; "" = automatic.
local function instrumentCombo(role, label)
  local cur = L.instrumentFor(role)
  local auto = "Automatic (" .. L.FX[role][1] .. ", else " .. L.FX[role][2] .. ")"
  ImGui.SetNextItemWidth(ctx, 290)
  if ImGui.BeginCombo(ctx, label .. "###inst_" .. role, shortName(cur) or auto) then
    ImGui.SetNextItemWidth(ctx, -1)
    if ImGui.IsWindowAppearing(ctx) then ImGui.SetKeyboardFocusHere(ctx) end
    _, filters[role] = ImGui.InputTextWithHint(ctx, "##f" .. role, "Search instruments", filters[role])
    if ImGui.Selectable(ctx, auto, cur == "") then L.setInstrumentFor(role, "") end
    local f = filters[role]:lower()
    for _, ins in ipairs(L.instruments()) do
      if f == "" or ins.label:lower():find(f, 1, true) then
        if ImGui.Selectable(ctx, ins.label, cur == ins.add) then L.setInstrumentFor(role, ins.add) end
      end
    end
    ImGui.EndCombo(ctx)
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Swap on track##" .. role) then
    local got, err = L.replaceInstrument(role)
    msg = got and (label .. " now uses " .. (shortName(got) or got)) or err
  end
end

local function combo(label, list, value)
  local cur = 0
  for i, v in ipairs(list) do if v == value then cur = i - 1 end end
  local _, n = ImGui.Combo(ctx, label, cur, table.concat(list, "\0") .. "\0")
  return list[n + 1]
end

local function validate()
  for _, c in ipairs(p.chords) do
    if not L.parseChord(c.name) then return false, "Can't read chord: " .. c.name end
  end
  return true
end

local function frame()
  ------------------------------------------------ presets
  ImGui.SeparatorText(ctx, "Preset")
  if ImGui.Button(ctx, "Paste preset") then
    local np, err = L.parsePreset(ImGui.GetClipboardText(ctx) or "")
    if np then p = np; msg = "Preset loaded" else msg = err end
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Copy as text") then
    ImGui.SetClipboardText(ctx, L.serialize(p)); msg = "Copied to clipboard"
  end

  if #presets > 0 then
    local names = {}
    for i, e in ipairs(presets) do names[i] = e.name end
    ImGui.SetNextItemWidth(ctx, 200)
    local rv, n = ImGui.Combo(ctx, "##saved", presetIx, table.concat(names, "\0") .. "\0")
    if rv then
      presetIx = n
      p = L.parsePreset(presets[n + 1].str) or p
      msg = "Loaded " .. presets[n + 1].name
    end
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Delete") then
      table.remove(presets, presetIx + 1); L.savePresets(presets); presetIx = 0
    end
  end
  ImGui.SetNextItemWidth(ctx, 200)
  _, newName = ImGui.InputTextWithHint(ctx, "##name", "Preset name", newName)
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Save preset") and newName ~= "" then
    L.savePreset(newName, L.serialize(p)); presets = L.loadPresets(); msg = "Saved " .. newName
  end

  ------------------------------------------------ backing
  ImGui.SeparatorText(ctx, "Backing")
  ImGui.SetNextItemWidth(ctx, 70);  p.key = combo("Key", L.KEYNAMES, p.key)
  ImGui.SameLine(ctx)
  ImGui.SetNextItemWidth(ctx, 100)
  local _, bpm = ImGui.InputInt(ctx, "BPM", math.floor(p.bpm))
  p.bpm = math.max(30, math.min(300, bpm))
  ImGui.SetNextItemWidth(ctx, 70);  p.meter = combo("Time", L.METERS, p.meter or "4/4")
  local groups = L.GROUPINGS[p.meter]
  if groups then
    if not p.group or p.group == "" then p.group = groups[1] end
    ImGui.SameLine(ctx); ImGui.SetNextItemWidth(ctx, 80)
    p.group = combo("Grouping", groups, p.group)
  else
    p.group = ""
  end
  if L.meterInfo(p.meter).qnBpm ~= 1 then
    ImGui.SameLine(ctx); ImGui.TextDisabled(ctx, "BPM counts dotted quarters")
  end
  ImGui.SetNextItemWidth(ctx, 90);  p.style = combo("Drums", L.STYLES, p.style)
  ImGui.SameLine(ctx)
  ImGui.SetNextItemWidth(ctx, 90);  p.voicing = combo("Keys", L.VOICINGS, p.voicing)
  ImGui.SetNextItemWidth(ctx, 90);  p.bass = combo("Bass", L.BASSLINES, p.bass or "off")
  if p.bass == "off" then
    ImGui.SameLine(ctx); ImGui.TextDisabled(ctx, "(you're on bass)")
  else
    ImGui.SameLine(ctx); ImGui.SetNextItemWidth(ctx, 100)
    local low = tonumber(L.get("bass_low", "36")) or 36
    local rvL, nl = ImGui.InputInt(ctx, "Lowest " .. L.noteName(low) .. "###bass_low", low)
    if rvL then L.set("bass_low", math.max(24, math.min(48, nl))) end
  end

  ------------------------------------------------ progression
  ImGui.SeparatorText(ctx, "Progression")
  local remove, up
  for i, c in ipairs(p.chords) do
    ImGui.PushID(ctx, tostring(i))
    ImGui.SetNextItemWidth(ctx, 50)
    _, c.roman = ImGui.InputTextWithHint(ctx, "##r", "ii", c.roman)
    ImGui.SameLine(ctx); ImGui.SetNextItemWidth(ctx, 90)
    _, c.name = ImGui.InputText(ctx, "##n", c.name)
    ImGui.SameLine(ctx); ImGui.SetNextItemWidth(ctx, 110)
    local _, bars = ImGui.InputDouble(ctx, "bars", c.bars, 0.5, 1, "%.2g")
    c.bars = math.max(0.25, bars)
    ImGui.SameLine(ctx); if ImGui.Button(ctx, "^") and i > 1 then up = i end
    ImGui.SameLine(ctx); if ImGui.Button(ctx, "x") then remove = i end
    if not L.parseChord(c.name) then
      ImGui.SameLine(ctx); ImGui.TextColored(ctx, 0xFF6060FF, "?")
    end
    ImGui.PopID(ctx)
  end
  if up then p.chords[up], p.chords[up - 1] = p.chords[up - 1], p.chords[up] end
  if remove and #p.chords > 1 then table.remove(p.chords, remove) end
  if ImGui.Button(ctx, "Add chord") then
    p.chords[#p.chords + 1] = { roman = "", name = "C", bars = 2 }
  end
  local total = 0
  for _, c in ipairs(p.chords) do total = total + c.bars end
  ImGui.SameLine(ctx)
  local mi = L.meterInfo(p.meter, p.group)
  ImGui.TextDisabled(ctx, ("Loop: %g bars, %.1f s per pass"):format(total, total * mi.bar * 60 / (p.bpm * mi.qnBpm)))

  ------------------------------------------------ recording
  ImGui.SeparatorText(ctx, "Instruments")
  for _, r in ipairs(L.ROLES) do instrumentCombo(r[1], r[2]) end
  if L.scan then
    local sc = L.scan
    local frac = sc.total > 0 and math.min(1, sc.i / sc.total) or -1 * reaper.time_precise()
    ImGui.ProgressBar(ctx, frac, 290, 0,
      ("Scanning plugins: %d read, %d instruments"):format(sc.i, #sc.found))
  else
    if ImGui.SmallButton(ctx, "Rescan plugins") then L.startScan() end
    ImGui.SameLine(ctx)
    ImGui.TextDisabled(ctx, ("%d instruments. New tracks load your picks; Swap changes an existing track."):format(#L.instruments()))
  end

  ImGui.SeparatorText(ctx, "Recording")
  local tmpl = L.templateTrack()
  local tname = tmpl and select(2, reaper.GetTrackName(tmpl)) or nil
  ImGui.Text(ctx, "Layer template:")
  ImGui.SameLine(ctx)
  if tname then ImGui.Text(ctx, tname) else ImGui.TextDisabled(ctx, "none (uses the input below)") end
  if ImGui.Button(ctx, "Use selected track") then
    local t = reaper.GetSelectedTrack(0, 0)
    if t then L.setTemplate(t); msg = "Layers will copy " .. select(2, reaper.GetTrackName(t))
    else msg = "Select your guitar track first" end
  end
  if tname then
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Forget template") then L.setTemplate(nil) end
  end
  if not tname then
    ImGui.SetNextItemWidth(ctx, 90)
    local rvI, inp = ImGui.InputInt(ctx, "Input", tonumber(L.get("rec_input", "1")) or 1)
    if rvI then L.set("rec_input", math.max(1, inp)) end
    ImGui.SameLine(ctx)
    local rvS, st = ImGui.Checkbox(ctx, "Stereo", L.get("rec_stereo", "0") == "1")
    if rvS then L.set("rec_stereo", st and "1" or "0") end
  end
  local rvO, op = ImGui.Checkbox(ctx, "One pass per layer", L.get("one_pass", "1") == "1")
  if rvO then L.set("one_pass", op and "1" or "0") end
  ImGui.SameLine(ctx)
  local rvK, kp = ImGui.Checkbox(ctx, "Keep a live track armed", L.keepLive())
  if rvK then L.set("auto_next", kp and "1" or "0") end

  ------------------------------------------------ go
  ImGui.Spacing(ctx)
  if ImGui.Button(ctx, "Build backing", 140, 28) then
    local ok, err = validate()
    if ok then L.build(p); msg = "Backing built: " .. total .. " bars" else msg = err end
  end
  ImGui.SameLine(ctx)
  if ImGui.Button(ctx, "Chord window", 140, 28) then
    local id = reaper.AddRemoveReaScript(true, 0, dir .. "TS_Looper_ChordWindow.lua", true)
    if id and id > 0 then reaper.Main_OnCommand(id, 0) else msg = "Couldn't start the chord window" end
  end
  if msg ~= "" then ImGui.Text(ctx, msg) end
end

L.startScan()

local function loop()
  if L.scan then L.scanStep(150) end
  ImGui.SetNextWindowSize(ctx, 520, 640, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, 'TS Looper', true)
  if visible then
    frame()
    ImGui.End(ctx)
  end
  if open then reaper.defer(loop) end
end

reaper.defer(loop)
