-- @noindex
-- Rebuild backing from the current preset
-- If the clipboard holds a valid preset line, that is used instead (handy straight from chat).
local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

local p
if reaper.CF_GetClipboard then p = L.parsePreset(reaper.CF_GetClipboard()) end  -- needs SWS
p = p or L.currentPreset()
L.build(p)
