-- @noindex
-- Play loop from the top (with a live track armed to play into)
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

local s, e = L.getLoop()
if e - s < 0.1 then return end
if L.keepLive() then
  reaper.Undo_BeginBlock()
  L.liveLayer(true)
  reaper.Undo_EndBlock("TS Looper: live track", -1)
end
reaper.OnStopButton()
reaper.GetSetRepeat(1)
reaper.SetEditCurPos(s, false, false)
reaper.OnPlayButton()
