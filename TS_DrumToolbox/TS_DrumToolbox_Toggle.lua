-- @noindex
--[[
  TS_DrumToolbox_Toggle.lua -- show or hide the DrumToolbox window, for a
  toolbar button or a key. If DrumToolbox isn't running it starts it; if it
  is, its window hides (everything keeps running: the view, a detection in
  progress) or comes back. The button lights while the window shows.
]]

local r = reaper
local EXT = "TS_DrumToolbox"
local _, _, sec, cmd = r.get_action_context()
r.SetExtState(EXT, "toggle_cmd", sec .. ":" .. cmd, false)

local alive = tonumber(r.GetExtState(EXT, "alive"))
local running = r.GetExtState(EXT, "running") == "1" and alive and r.time_precise() - alive < 2

if running then
  local hidden = r.GetExtState(EXT, "hidden") == "1"
  r.SetExtState(EXT, "toggle", "1", false)
  r.SetToggleCommandState(sec, cmd, hidden and 1 or 0)     -- it's about to show / hide
else
  local dir = debug.getinfo(1, "S").source:match("^@?(.*[\\/])") or ""
  local main = r.AddRemoveReaScript(true, 0, dir .. "TS_DrumToolbox.lua", true)
  if main and main ~= 0 then
    r.SetToggleCommandState(sec, cmd, 1)
    r.Main_OnCommand(main, 0)
  else
    r.MB("Couldn't find TS_DrumToolbox.lua beside this script.", "TS DrumToolbox", 0)
  end
end
r.RefreshToolbar2(sec, cmd)
r.defer(function() end)
