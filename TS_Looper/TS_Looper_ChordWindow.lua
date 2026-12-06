-- @noindex
-- Chord window (current and next chord, beat countdown, loop strip)
-- Requires ReaImGui. Dock it anywhere (right-click the title bar > Dock).
-- Reads the chords from the project's regions, so it works with any
-- regions you've drawn yourself as well as the ones Build backing makes.
-- Right-click inside the window for options. Run the action again to close.

local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

if not reaper.ImGui_GetBuiltinPath then
  reaper.MB("The chord window needs ReaImGui. Install it via ReaPack (ReaTeam Extensions).", "TS Looper", 0)
  return
end
package.path = reaper.ImGui_GetBuiltinPath() .. '/?.lua'
local ImGui = require 'imgui' '0.9'

-- toggle: a second run closes the open window
local _, _, sec, cmd = reaper.get_action_context()
if reaper.GetExtState(L.SECTION, "chordwin_alive") ~= "" and
   math.abs(reaper.time_precise() - (tonumber(reaper.GetExtState(L.SECTION, "chordwin_alive")) or 0)) < 1 then
  reaper.SetExtState(L.SECTION, "chordwin_quit", "1", false)
  return
end
reaper.SetExtState(L.SECTION, "chordwin_quit", "", false)
reaper.SetToggleCommandState(sec, cmd, 1)
reaper.RefreshToolbar2(sec, cmd)

local ctx    = ImGui.CreateContext('TS Looper chords')
local fBig   = ImGui.CreateFont('sans-serif', 44)
local fMid   = ImGui.CreateFont('sans-serif', 22)
ImGui.Attach(ctx, fBig)
ImGui.Attach(ctx, fMid)

-- colours (0xRRGGBBAA), matching the TS toolbar palette
local ACCENT  = 0x1ABC98FF
local WARN    = 0xEF9F27FF
local DIM     = 0x818989FF
local TRACK   = 0x3A3F3FFF
local TRACK2  = 0x4C5252FF
local REC     = 0xE24B4AFF

local opt = {
  warn    = tonumber(L.get("cw_warn", "4")) or 4,     -- beats of warning
  ahead   = tonumber(L.get("cw_ahead", "1")) or 1,    -- next chords shown
  compact = L.get("cw_compact", "0") == "1",
}
local function save()
  L.set("cw_warn", opt.warn); L.set("cw_ahead", opt.ahead)
  L.set("cw_compact", opt.compact and "1" or "0")
end

---------------------------------------------------------------- data
local function regions()
  local out = {}
  local _, nm, nr = reaper.CountProjectMarkers(0)
  for i = 0, nm + nr - 1 do
    local _, isr, pos, rend, name = reaper.EnumProjectMarkers3(0, i)
    if isr then
      local roman, chord = name:match("^(%S+)%s%s+(.+)$")
      out[#out + 1] = { s = pos, e = rend, roman = roman or "", chord = chord or name }
    end
  end
  table.sort(out, function(a, b) return a.s < b.s end)
  -- inside the loop, when there is one
  local ls, le = L.getLoop()
  if le - ls > 0.1 then
    local inLoop = {}
    for _, r in ipairs(out) do
      if r.s >= ls - 0.001 and r.e <= le + 0.001 then inLoop[#inLoop + 1] = r end
    end
    if #inLoop > 0 then return inLoop, ls, le end
  end
  if #out == 0 then return out, 0, 0 end
  return out, out[1].s, out[#out].e
end

local function status()
  local recording = reaper.GetPlayState() & 4 == 4
  for _, l in ipairs(L.layers()) do
    if reaper.GetMediaTrackInfo_Value(l.track, "I_RECARM") == 1 then
      return (recording and "Recording " or "Armed: ") .. L.LAYER .. " " .. l.n, recording
    end
  end
  return recording and "Recording" or "", recording
end

---------------------------------------------------------------- drawing
local function bar(dl, x, y, w, h, col) ImGui.DrawList_AddRectFilled(dl, x, y, x + w, y + h, col, 2) end

local function draw()
  local list, ls, le = regions()
  if #list == 0 then
    ImGui.TextDisabled(ctx, "No chord regions yet. Build the backing in Looper Setup.")
    return
  end
  local playing = reaper.GetPlayState() & 1 == 1
  local pos = playing and reaper.GetPlayPosition() or reaper.GetCursorPosition()

  local ci
  for i, r in ipairs(list) do if pos >= r.s and pos < r.e then ci = i break end end
  local cur = ci and list[ci]
  local function nextAt(k)                     -- k-th chord after the current (wraps)
    local base = ci or 0
    if not ci then
      for i, r in ipairs(list) do if r.s > pos then base = i - 1 break end end
    end
    local j = base + k
    if j > #list then
      if reaper.GetSetRepeat(-1) == 1 then j = ((j - 1) % #list) + 1 else return nil end
    end
    return list[j]
  end

  -- counted in felt beats: quarters, dotted quarters in 6/8 and 12/8, eighths in 7/8
  local num, den = reaper.TimeMap_GetTimeSigAtTime(0, pos)
  local barQN = num * 4 / den
  local unit = (den == 8 and num % 3 == 0 and num > 3) and 1.5 or (4 / den)
  local perBar = math.max(1, math.floor(barQN / unit + 0.5))
  local qPos = reaper.TimeMap2_timeToQN(0, pos)
  local qS = cur and reaper.TimeMap2_timeToQN(0, cur.s) or qPos
  local qE = cur and reaper.TimeMap2_timeToQN(0, cur.e) or qPos
  local len = math.max(1, math.floor((qE - qS) / unit + 0.5))
  local into = (qPos - qS) / unit
  local left = math.max(0, math.ceil((qE - qPos) / unit - 1e-6))
  local beatsIn, measure = reaper.TimeMap2_timeToBeats(0, pos)
  local beatInBar = math.floor(beatsIn * (4 / den) / unit + 1e-6)
  local soon = cur and left <= opt.warn
  local nextCol = soon and WARN or DIM

  -- header
  if not opt.compact then
    local bpm = reaper.Master_GetTempo() / (unit == 1.5 and 1.5 or 1)
    ImGui.TextDisabled(ctx, ("%s BPM"):format(math.floor(bpm + 0.5)))
    ImGui.SameLine(ctx)
    local p = ("%d.%d"):format(measure + 1, beatInBar + 1)
    ImGui.SetCursorPosX(ctx, ImGui.GetContentRegionMax(ctx) - ImGui.CalcTextSize(ctx, p))
    ImGui.TextDisabled(ctx, p)
  end

  -- current chord (left) and next chord(s) (right)
  local x0 = ImGui.GetCursorPosX(ctx)
  local y0 = ImGui.GetCursorPosY(ctx)
  if not opt.compact and cur and cur.roman ~= "" then ImGui.TextDisabled(ctx, cur.roman) end
  ImGui.PushFont(ctx, fBig)
  ImGui.Text(ctx, cur and cur.chord or "–")
  ImGui.PopFont(ctx)
  local yEnd = ImGui.GetCursorPosY(ctx)

  local right = ImGui.GetContentRegionMax(ctx)
  local nx = nextAt(1)
  if nx then
    local count = cur and ((left <= 1) and "next beat" or ("in " .. left .. " beats")) or ""
    ImGui.PushFont(ctx, fMid)
    local w = ImGui.CalcTextSize(ctx, nx.chord)
    ImGui.PopFont(ctx)
    local cw = ImGui.CalcTextSize(ctx, count)
    local y = y0 + (opt.compact and 0 or ImGui.GetTextLineHeight(ctx))
    ImGui.SetCursorPos(ctx, right - math.max(w, cw), y)
    ImGui.PushFont(ctx, fMid)
    ImGui.TextColored(ctx, nextCol, nx.chord)
    ImGui.PopFont(ctx)
    ImGui.SetCursorPosX(ctx, right - cw)
    ImGui.TextColored(ctx, nextCol, count)
    for k = 2, opt.ahead do
      local n2 = nextAt(k)
      if n2 then
        local t = "then " .. n2.chord
        ImGui.SetCursorPosX(ctx, right - ImGui.CalcTextSize(ctx, t))
        ImGui.TextDisabled(ctx, t)
      end
    end
    yEnd = math.max(yEnd, ImGui.GetCursorPosY(ctx))
  end
  ImGui.SetCursorPos(ctx, x0, yEnd + 4)

  -- beat bar for the current chord: one cell per beat, a gap at each barline
  local dl = ImGui.GetWindowDrawList(ctx)
  local sx, sy = ImGui.GetCursorScreenPos(ctx)
  local W = ImGui.GetContentRegionAvail(ctx)
  local gap, barGap = 3, 6
  local bars = math.ceil(len / perBar)
  local cell = (W - gap * (len - bars) - barGap * (bars - 1)) / len
  local x = sx
  local done = math.floor(into) + 1
  for b = 1, len do
    local col = (cur and b <= done) and (soon and WARN or ACCENT) or TRACK2
    bar(dl, x, sy, cell, 8, col)
    x = x + cell + ((b % perBar == 0) and barGap or gap)
  end
  ImGui.Dummy(ctx, W, 12)

  if opt.compact then return end

  -- beat-in-bar dots
  sx, sy = ImGui.GetCursorScreenPos(ctx)
  for i = 0, perBar - 1 do
    local on = beatInBar == i and playing
    local col = on and (i == 0 and ACCENT or 0xE6E6E6FF) or TRACK2
    ImGui.DrawList_AddCircleFilled(dl, sx + 6 + i * 16, sy + 6, 5, col)
  end
  ImGui.Dummy(ctx, perBar * 16, 14)

  -- loop strip with the playhead
  sx, sy = ImGui.GetCursorScreenPos(ctx)
  local H = 24
  local span = math.max(0.001, le - ls)
  for i, r in ipairs(list) do
    local a = sx + (r.s - ls) / span * W
    local b = sx + (r.e - ls) / span * W
    ImGui.DrawList_AddRectFilled(dl, a, sy, b - 1, sy + H, i == ci and (ACCENT & 0xFFFFFF00 | 0x40) or TRACK, 3)
    local tw = ImGui.CalcTextSize(ctx, r.chord)
    if tw < b - a - 4 then
      ImGui.DrawList_AddText(dl, a + (b - a - tw) / 2, sy + (H - ImGui.GetTextLineHeight(ctx)) / 2,
        i == ci and ACCENT or DIM, r.chord)
    end
  end
  if pos >= ls and pos <= le then
    local px = sx + (pos - ls) / span * W
    ImGui.DrawList_AddLine(dl, px, sy - 2, px, sy + H + 2, ACCENT, 2)
  end
  ImGui.InvisibleButton(ctx, "##strip", W, H)
  if ImGui.IsItemClicked(ctx) then               -- click the strip to jump there
    local mx = ImGui.GetMousePos(ctx)
    reaper.SetEditCurPos(ls + (mx - sx) / W * span, true, true)
  end

  -- layer status
  local st, rec = status()
  if st ~= "" then
    ImGui.Spacing(ctx)
    if rec then ImGui.TextColored(ctx, REC, "REC") ImGui.SameLine(ctx) end
    ImGui.TextDisabled(ctx, st)
  end
end

local function menu()
  if ImGui.BeginPopupContextWindow(ctx) then
    ImGui.TextDisabled(ctx, "Warn before a change")
    for _, b in ipairs({ 2, 4, 8 }) do
      if ImGui.MenuItem(ctx, b .. " beats", nil, opt.warn == b) then opt.warn = b; save() end
    end
    ImGui.Separator(ctx)
    if ImGui.MenuItem(ctx, "Show the next two chords", nil, opt.ahead == 2) then
      opt.ahead = (opt.ahead == 2) and 1 or 2; save()
    end
    if ImGui.MenuItem(ctx, "Compact", nil, opt.compact) then opt.compact = not opt.compact; save() end
    ImGui.EndPopup(ctx)
  end
end

---------------------------------------------------------------- loop
local function loop()
  reaper.SetExtState(L.SECTION, "chordwin_alive", tostring(reaper.time_precise()), false)
  if reaper.GetExtState(L.SECTION, "chordwin_quit") == "1" then return end
  ImGui.SetNextWindowSize(ctx, 340, 230, ImGui.Cond_FirstUseEver)
  local visible, open = ImGui.Begin(ctx, 'Looper chords', true)
  if visible then
    draw()
    menu()
    ImGui.End(ctx)
  end
  if open then reaper.defer(loop) end
end

reaper.atexit(function()
  reaper.SetExtState(L.SECTION, "chordwin_alive", "", false)
  reaper.SetToggleCommandState(sec, cmd, 0)
  reaper.RefreshToolbar2(sec, cmd)
end)
reaper.defer(loop)
