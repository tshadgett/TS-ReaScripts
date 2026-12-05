-- @noindex
-- Add layer track (copied from your layer template, armed)
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

reaper.Undo_BeginBlock()
L.newLayer()
reaper.Undo_EndBlock("TS Looper: add layer track", -1)
