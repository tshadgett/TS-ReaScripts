-- @noindex
-- Record next layer: one pass onto the armed live layer, then keep looping

local dir = debug.getinfo(1, 'S').source:match('^@?(.*[/\\])')
local L = dofile(dir .. 'TS_Looper_lib.lua')

local s, e = L.getLoop()
if e - s < 0.1 then
  reaper.MB("No loop set. Build the backing first.", "TS Looper", 0)
  return
end
if reaper.GetPlayState() & 4 == 4 then return end  -- already recording

-- record onto the empty live layer you've been playing into, or a new one
reaper.Undo_BeginBlock()
local tr = L.liveLayer(true)
reaper.Undo_EndBlock("TS Looper: layer track", -1)

reaper.OnStopButton()
reaper.Main_OnCommand(40252, 0)  -- Record: set record mode to normal
reaper.GetSetRepeat(1)
reaper.SetEditCurPos(s, false, false)
reaper.Main_OnCommand(1013, 0)   -- Transport: Record (count-in follows your metronome prefs)

if L.get("one_pass", "1") ~= "1" then return end  -- loop-record takes until you stop

local function finish()
  reaper.Main_OnCommand(40667, 0)  -- Transport: Stop (save all recorded media)

  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  for i = reaper.CountTrackMediaItems(tr) - 1, 0, -1 do
    local it  = reaper.GetTrackMediaItem(tr, i)
    local pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
    if pos >= e - 0.01 then
      reaper.DeleteTrackMediaItem(tr, it)          -- sliver from the second pass
    else
      if reaper.CountTakes(it) > 1 then             -- keep the first pass only
        reaper.SetActiveTake(reaper.GetTake(it, 0))
        reaper.Main_OnCommand(40289, 0)             -- Item: Unselect all items
        reaper.SetMediaItemSelected(it, true)
        reaper.Main_OnCommand(40131, 0)             -- Take: Crop to active take in items
      end
      local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
      if pos + len > e then reaper.SetMediaItemInfo_Value(it, "D_LENGTH", e - pos) end
    end
  end
  reaper.SetMediaTrackInfo_Value(tr, "I_RECARM", 0)
  reaper.SetMediaTrackInfo_Value(tr, "I_RECMON", 0)
  if L.keepLive() then L.newLayer() end   -- a fresh armed track to keep playing into
  reaper.PreventUIRefresh(-1)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock("TS Looper: record layer", -1)

  reaper.SetEditCurPos(s, false, false)
  reaper.OnPlayButton()                             -- keep the loop going
end

local last, started = -1, false
local function watch()
  if reaper.GetPlayState() & 4 == 0 then return end  -- stopped by hand
  local pos = reaper.GetPlayPosition2()
  if pos > s + 0.05 then started = true end
  if started and pos < last - 0.1 then finish() return end  -- wrapped: one pass done
  last = pos
  reaper.defer(watch)
end
reaper.defer(watch)
