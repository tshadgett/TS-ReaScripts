-- @noindex
-- Undo last layer (deletes the newest recorded layer; the empty live track stays)
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

local ls = L.layers()
local target
for i = #ls, 1, -1 do
  if reaper.CountTrackMediaItems(ls[i].track) > 0 then target = ls[i].track break end
end
target = target or (ls[#ls] and ls[#ls].track)
if not target then return end
reaper.Undo_BeginBlock()
reaper.DeleteTrack(target)
reaper.Undo_EndBlock("TS Looper: remove last layer", -1)
