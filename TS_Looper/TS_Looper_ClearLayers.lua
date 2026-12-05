-- @noindex
-- Clear all layers (backing stays; undoable)
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

local ls = L.layers()
reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)
for i = #ls, 1, -1 do reaper.DeleteTrack(ls[i].track) end
if L.keepLive() then L.newLayer() end   -- back to one empty track to play into
reaper.PreventUIRefresh(-1)
reaper.Undo_EndBlock("TS Looper: clear all layers", -1)
