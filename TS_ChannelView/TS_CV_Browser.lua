-- @noindex
-- Not a package of its own: installed by TS_ChannelView.lua's @provides.
--[[
  TS_CV_Browser.lua -- the add-a-plugin picker.

  A search box rather than a menu tree. With a real collection, typing
  three letters beats walking a submenu of two hundred vendors, and it
  costs nothing to also match on the vendor, so "fab sat" finds
  FabFilter Saturn.

  Alongside it, a filter carrying the same three trees REAPER's own Add FX
  browser has -- your FX Folders, Categories, and Developers -- read from
  REAPER's metadata rather than guessed at (see TS_CV_FXIndex.lua for why
  that matters). Folders come first because they're the ones you curated.
  Filter and search compose: pick FabFilter, then type "pro" to narrow to
  their Pro- series.

  Two implementation details worth knowing:

    * Insert by `ident`, never by display name. EnumInstalledFX hands back
      a type-prefixed identifier precisely so it round-trips into
      TrackFX_AddByName unambiguously -- plain names collide across
      formats, and you end up inserting the VST2 when you picked the VST3.
    * TrackFX_AddByName's `instantiate` argument doubles as a position:
      -1000 - n inserts at top-level slot n, while -1 appends. That's why
      a top-level insert never has to add-then-move.
--]]

local C  = require("TS_CV_Config")
local ST = require("TS_CV_Style")
local U  = require("TS_CV_Util")
local SR = require("TS_CV_Search")
local IX = require("TS_CV_FXIndex")
local T  = require("TS_CV_FXTree")
local PR = require("TS_CV_Presets")

local B = {}
local ImGui

local TITLE       = "Add plugin"
local RECENT_KEY  = "recent_fx"
local FAV_KEY     = "fav_fx"
local RECENT_MAX  = 10
local ROW_H       = 18

-- One active filter at a time: kind is "", "fav", "folder", "cat" or "dev".
local NO_DEV = "\1none"         -- the bucket for plugins REAPER can't attribute

local st = {
  open      = false,
  request   = false,
  insert_at = nil,     -- top-level slot, or nil to append
  track     = nil,     -- the track to insert on, when not the caller's
  input     = false,   -- into the input (monitoring) FX chain instead
  query     = "",
  kind      = "",          -- "", "fav", "folder", "cat", "dev"
  val       = nil,         -- folder id, or category/developer name
  fkey      = "",          -- cached "kind\0val", to spot changes
  last_q    = nil,
  last_v    = nil,
  devfilt   = "",          -- search box inside the filter dropdown
  results   = {},
  sel       = 1,
  focus     = false,
}

local all_fx   = nil   -- lazily built; EnumInstalledFX is slow on a big rig
local devs, cats, folds = nil, nil, nil
local by_fold, by_cat, by_dev, by_letter = nil, nil, nil, nil

function B.attach(imgui) ImGui = imgui end
function B.is_open() return st.open end

local installed

-- The installed plugin with this ident (EnumInstalledFX's), or nil.
function B.entry_of(ident)
  for _, e in ipairs(installed()) do if e.ident == ident then return e end end
  return nil
end

-- The installed plugins whose layout key (U.plugin_key) is `key`: the
-- same plugin in its formats. The one in `format` ("VST3", "CLAP"...)
-- first when there is one.
function B.by_key(key, format)
  local out = {}
  for _, e in ipairs(installed()) do
    if U.plugin_key(e.name) == key then out[#out + 1] = e end
  end
  if format then
    table.sort(out, function(a, b)
      local fa, fb = U.fx_format(a.name) == format, U.fx_format(b.name) == format
      if fa ~= fb then return fa end
      return a.name < b.name
    end)
  end
  return out
end

-- REAPER's categories for the plugin with layout key `key` (its FX
-- browser's, from reaper-fxtags.ini), as a list.
function B.cats_of_key(key)
  for _, e in ipairs(installed()) do
    if U.plugin_key(e.name) == key and e.cats then return e.cats end
  end
  return {}
end

-- The installed plugins in REAPER's category `cat`, one per plugin (the
-- one in `format` first), as { key, entry }, sorted by name.
function B.in_category(cat, format)
  local by = {}
  for _, e in ipairs(installed()) do
    for _, c in ipairs(e.cats or {}) do
      if c == cat then
        local k = U.plugin_key(e.name)
        local have = by[k]
        if not have or (format and U.fx_format(e.name) == format and U.fx_format(have.name) ~= format) then
          by[k] = e
        end
        break
      end
    end
  end
  local out = {}
  for k, e in pairs(by) do out[#out + 1] = { key = k, entry = e } end
  table.sort(out, function(a, b) return a.key:lower() < b.key:lower() end)
  return out
end

-- ---------------------------------------------------------------------

-- Forget the collection, so the next look reads it (and your FX Folders)
-- afresh -- after a folder has been edited.
function B.forget()
  all_fx, devs, cats, folds = nil, nil, nil, nil
  by_fold, by_cat, by_dev, by_letter = nil, nil, nil, nil
end

installed = function()
  if all_fx then return all_fx end
  local list, i = {}, 0
  while true do
    local ok, name, ident = reaper.EnumInstalledFX(i)
    if not ok then break end
    if name and ident and name ~= "" then
      list[#list + 1] = {
        name   = name,
        ident  = ident,
        short  = U.clean_fx_name(name),
        vendor = U.fx_vendor(name) or "",
        fmt    = U.fx_format(name) or "",
        lower  = name:lower(),
      }
    end
    i = i + 1
    if i > 30000 then break end        -- sanity stop, never reached in practice
  end
  table.sort(list, function(a, b) return a.short:lower() < b.short:lower() end)
  all_fx = list

  -- Developers, categories and folders all come from REAPER's own
  -- metadata, with counts over what's actually installed.
  devs, cats, folds = IX.build(list)

  -- Plugins REAPER has "removed from developer" are hidden from the
  -- browser altogether -- not listed, not searched (TS_CV_FXIndex sets
  -- e.hidden). A hidden plugin already on a track still gets its panel.
  do
    local kept = {}
    for _, e in ipairs(list) do if not e.hidden then kept[#kept + 1] = e end end
    list = kept
    all_fx = list
  end

  -- Reverse indexes, so the cascading menu can hand each submenu its own
  -- plugins without walking the whole collection per frame.
  by_fold, by_cat, by_dev, by_letter = {}, {}, {}, {}
  for _, e in ipairs(list) do
    for fid in pairs(e.folders or {}) do
      by_fold[fid] = by_fold[fid] or {}
      table.insert(by_fold[fid], e)
    end
    for _, c in ipairs(e.cats or {}) do
      by_cat[c] = by_cat[c] or {}
      table.insert(by_cat[c], e)
    end
    local d = e.dev or NO_DEV
    by_dev[d] = by_dev[d] or {}
    table.insert(by_dev[d], e)

    -- "All plugins" is fifteen hundred rows; split by initial so no one
    -- submenu is a scroll marathon.
    local ch = e.short:sub(1, 1):upper()
    if not ch:match("%a") then ch = "#" end
    by_letter[ch] = by_letter[ch] or {}
    table.insert(by_letter[ch], e)
  end
  return all_fx
end

-- Your favourites (the star on a plugin's row): its idents, kept in
-- ExtState (U.ext_join). They lead every list and every search.
local fav_cache, fav_raw = {}, nil
function B.favourites()
  local raw = reaper.GetExtState(C.EXT_SECT, FAV_KEY)
  if raw ~= fav_raw then
    fav_raw, fav_cache = raw, {}
    for _, id in ipairs(U.ext_split(raw)) do fav_cache[id] = true end
  end
  return fav_cache
end
function B.is_fav(ident) return B.favourites()[ident] == true end
function B.set_fav(ident, on)
  local set, out = B.favourites(), {}
  for id in pairs(set) do if id ~= ident then out[#out + 1] = id end end
  if on then out[#out + 1] = ident end
  table.sort(out)
  reaper.SetExtState(C.EXT_SECT, FAV_KEY, U.ext_join(out), true)
  st.last_q = nil        -- the list again, with it moved
end

local function filter_label()
  if st.kind == "" then return "All plugins" end
  if st.kind == "fav" then return "\u{2605} Favourites" end
  if st.kind == "folder" then
    for _, f in ipairs(folds or {}) do
      if f.id == st.val then return "\u{1F5C0} " .. f.name end
    end
    return "Folder"
  end
  if st.kind == "cat" then return "\u{25E7} " .. tostring(st.val) end
  if st.val == NO_DEV then return "(no developer)" end
  return tostring(st.val)
end

local function in_filter(entry)
  if st.kind == "" then return true end
  if st.kind == "fav" then return B.is_fav(entry.ident) end
  if st.kind == "folder" then
    return entry.folders ~= nil and entry.folders[st.val] == true
  end
  if st.kind == "cat" then
    for _, c in ipairs(entry.cats or {}) do
      if c == st.val then return true end
    end
    return false
  end
  if st.val == NO_DEV then return entry.dev == nil end
  return entry.dev == st.val
end

local function set_filter(kind, val)
  st.kind, st.val = kind, val
  st.fkey = tostring(kind) .. "\0" .. tostring(val)
  st.sel = 1
end

local function recents()
  local out = {}
  local raw = reaper.GetExtState(C.EXT_SECT, RECENT_KEY)
  for _, id in ipairs(U.ext_split(raw)) do out[#out + 1] = id end
  return out
end

local function remember(ident)
  local list, out = recents(), { ident }
  for _, id in ipairs(list) do
    if id ~= ident and #out < RECENT_MAX then out[#out + 1] = id end
  end
  reaper.SetExtState(C.EXT_SECT, RECENT_KEY, U.ext_join(out), true)
end

-- Searching is TS_CV_Search's: every term has to find a home in the full
-- name (format, name and vendor), but forgivingly -- "proq", "pq4" and
-- "saturm" all work -- and the best fit comes first. A recently used
-- plugin gets a nudge up the list.
-- A favourite leads whatever it matches.
local RECENT_BONUS, FAV_BONUS = 15, 100000
local function recent_bonus()
  local set = {}
  for _, id in ipairs(recents()) do set[id] = true end
  local fav = B.favourites()
  return function(e) return (set[e.ident] and RECENT_BONUS or 0) + (fav[e.ident] and FAV_BONUS or 0) end
end

local function rebuild()
  local list = installed()
  local q = U.trim(st.query):lower()

  -- Recents only lead when nothing is being narrowed. Once you've picked a
  -- developer you're browsing THEM, and a recents block from elsewhere on
  -- top of that list is just noise.
  local fav = B.favourites()
  if q == "" and st.kind == "" then
    -- your favourites, then the recent ones, then everything
    local by_ident = {}
    for _, e in ipairs(list) do by_ident[e.ident] = e end
    local out = {}
    for _, e in ipairs(list) do if fav[e.ident] then out[#out + 1] = e end end
    local n_fav = #out
    for _, id in ipairs(recents()) do
      if by_ident[id] then out[#out + 1] = by_ident[id] end
    end
    local n_recent = #out - n_fav
    for _, e in ipairs(list) do out[#out + 1] = e end
    st.results, st.n_recent, st.n_fav = out, n_recent, n_fav
  else
    local out
    if q == "" then
      -- (favourites first here too)
      out = {}
      for _, e in ipairs(list) do
        if in_filter(e) and fav[e.ident] then out[#out + 1] = e end
      end
      for _, e in ipairs(list) do
        if in_filter(e) and not fav[e.ident] then out[#out + 1] = e end
      end
    else
      out = SR.search(list, q, in_filter, recent_bonus())
    end
    st.results, st.n_recent, st.n_fav = out, 0, 0
  end

  st.last_q, st.last_v = st.query, st.fkey
  st.sel = math.min(math.max(1, st.sel), math.max(1, #st.results))
end

-- ---------------------------------------------------------------------

-- insert_at: top-level chain slot to insert before, or nil to append --
-- or { parent = a container's path, gap = the slot in it } to add into a
-- container (see TS_CV_FXTree.add_into).
-- `opts`, optional: { track = the track to add to (when it isn't the one
-- the dialog is drawn for), input = true for the input FX chain }.
function B.open(insert_at, opts)
  st.open      = true
  st.request   = true
  st.insert_at = insert_at
  st.track     = opts and opts.track or nil
  st.input     = (opts and opts.input) and true or false
  st.pick      = opts and opts.pick or nil
  st.picked    = opts and opts.picked or nil
  st.chosen    = {}           -- picking: the ones ticked, in the order ticked
  st.single    = (opts and opts.single) and true or false
  st.presets   = (opts and opts.presets) and true or false
  st.preset, st.pre_for = nil, nil
  st.query     = ""
  st.kind, st.val, st.fkey = "", nil, ""
  st.devfilt   = ""
  st.last_q    = nil
  st.last_v    = nil
  st.sel       = 1
  st.focus     = true
end

-- PICKING. Opened with opts.pick (B.open, B.menu_items), the plugin
-- chosen goes to pick(entry) instead of onto a track: how the action-bar
-- organiser makes a button that adds one (TS_CV_FXButtons).
local active_pick = nil
-- and, while picking, which plugins are already chosen (ticked): picking
-- several in a row, the menu stays open and a second click takes one off
local active_picked = nil
local function picked(e) return active_picked ~= nil and active_picked(e) == true end
-- (picking: whether what picks takes a preset with the plugin, opts.presets:
-- pick(entry, add, preset))
local active_presets = false
local active_multi = false     -- several in a row: the menu stays open

-- `input` puts it at the end of the input FX chain instead -- the
-- monitoring FX chain on the master, which is where REAPER keeps those.
-- A plugin just added, with `preset` (one of its own or a factory one,
-- by name) loaded: the one not in `before` (the chain's GUIDs), or the
-- input chain's last.
local function guids_of(track)
  local set = {}
  for _, fx in ipairs(T.collect(track)) do if fx.guid then set[fx.guid] = true end end
  return set
end
local function load_preset(track, before, preset, input)
  if input then
    local n = reaper.TrackFX_GetRecCount(track)
    if n > 0 then reaper.TrackFX_SetPreset(track, 0x1000000 + n - 1, preset) end
    return
  end
  for _, fx in ipairs(T.collect(track)) do
    if fx.guid and not before[fx.guid] then reaper.TrackFX_SetPreset(track, fx.addr, preset) return end
  end
end

-- `preset`: added with that preset loaded (picking: passed on with it).
local function insert(track, entry, at, input, preset)
  if active_pick and entry then
    if preset then active_pick(entry, true, preset) else active_pick(entry) end
    remember(entry.ident)
    return true
  end
  if not track or not entry then return false end
  local before = preset and guids_of(track)
  if type(at) == "table" and not input then
    reaper.Undo_BeginBlock()
    reaper.PreventUIRefresh(1)
    local ok = T.add_into(track, entry.ident, at.parent or {}, at.gap or 0)
    if ok and preset then load_preset(track, before, preset, false) end
    reaper.PreventUIRefresh(-1)
    reaper.Undo_EndBlock("ChannelView: add " .. entry.short, -1)
    if ok then remember(entry.ident) end
    return ok
  end
  -- instantiate doubles as a position: -1000 - n inserts at slot n.
  local instantiate = (at and not input) and (-1000 - at) or -1
  -- The first of the chain's own plugins, or an ARA plugin (REAPER only
  -- takes one as the very first): in front of ChannelView's probes, which
  -- then move behind it where they belong (TS_CV_Taps keep_in_place)
  if not input then
    local TP = require("TS_CV_Taps")
    if TP.ara_name((entry.ident or "") .. " " .. (entry.short or "")) or TP.only_probes_before(track, at) then
      instantiate = -1000
    end
  end
  reaper.Undo_BeginBlock()
  local idx = reaper.TrackFX_AddByName(track, entry.ident, input and true or false, instantiate)
  if idx and idx >= 0 and preset then load_preset(track, before, preset, input) end
  reaper.Undo_EndBlock("ChannelView: add " .. entry.short, -1)
  if idx and idx >= 0 then
    remember(entry.ident)
    return true
  end
  return false
end

-- ---------------------------------------------------------------------
-- cascading menu
-- ---------------------------------------------------------------------
-- The default way in. Browsing a collection by folder or developer is a
-- pointing exercise, and a menu does that with no dialog to open, aim at
-- and dismiss. Typing is still faster when you know the name, so the menu
-- opens the search dialog from its first item.

local MENU_ID = "addfxmenu"
local menu = { request = false, insert_at = nil, query = "", focus = false, sel = 1, scroll = false }

-- Where the menu's items insert: set by B.draw_menu for the chain, or by
-- B.menu_items when the same list is shown somewhere else (the input FX
-- button's menu).
local cur = { insert_at = nil, track = nil, input = false, search = false }

function B.open_menu(insert_at)
  menu.request   = true
  menu.insert_at = insert_at
end

local inserted_now = false
local search_results          -- (below, by the menu)
-- the search box of a list drawn by B.menu_items with opts.search
local msearch = { query = "", sel = 1, scroll = false }

-- A menu's search box keeps the keyboard while the menu's open (a
-- category the pointer opens takes the keyboard with it). Back to it whenever nothing else is in use and no category is open;
-- typed while one is, the keys go in it and it takes the keyboard back
-- (the category closing). Call just before the box; `m.live` is set
-- after it (whether it had the keyboard).
local function keep_search(ctx, m)
  if m.focus or m.live then return m.focus end
  -- (another field of the menu's, or a click on its way: theirs)
  if ImGui.IsAnyItemActive(ctx) or ImGui.IsMouseDown(ctx, ImGui.MouseButton_Left) then return false end
  local typed, i = {}, 0
  while true do
    local ok, c = ImGui.GetInputQueueCharacter(ctx, i)
    if not ok then break end
    if c >= 32 then typed[#typed + 1] = utf8.char(c) end
    i = i + 1
  end
  local back = ImGui.IsKeyPressed(ctx, ImGui.Key_Backspace)
  if #typed > 0 or back then
    local q = m.query or ""
    if back and #typed == 0 then
      local n = utf8.len(q)
      if n and n > 0 then q = q:sub(1, utf8.offset(q, n) - 1) end
    end
    m.query = q .. table.concat(typed)
    m.sel, m.scroll = 1, true
    return true
  end
  return not ImGui.IsPopupOpen(ctx, "", ImGui.PopupFlags_AnyPopupId)
end

-- A format badge drawn over the leading space of a menu label.
--
-- The format is what tells apart the two entries a plugin installed in
-- more than one format produces -- otherwise identical names, and picking
-- the wrong one is how you end up with the VST2. A padded label reserves
-- the room; the swatch is then painted into it from the item's own
-- rectangle, so it lines up whatever the font.
local BADGE_W    = 36    -- the swatch itself
local BADGE_LEFT = 4     -- margin from the item's left edge
local BADGE_GAP  = 7     -- clear air before the plugin name
local STAR_W     = 16    -- the favourite star, just right of the chip

-- How many spaces reserve the badge's room. Measured rather than
-- hardcoded: the label font is proportional and the space width moves
-- with the UI scale, and a count that is right on one machine overlaps
-- the name on another.
local function badge_pad(ctx)
  local sw = ImGui.CalcTextSize(ctx, " ")
  if not sw or sw <= 0 then return "          " end
  return (" "):rep(math.ceil((BADGE_LEFT + BADGE_W + STAR_W + BADGE_GAP) / sw))
end

-- A five-pointed star centred at cx, cy, r across: filled, or its outline.
local function star(dl, cx, cy, r, col, filled)
  local pts = {}
  for k = 0, 9 do
    local a = -math.pi / 2 + k * math.pi / 5
    local rr = (k % 2 == 0) and r or r * 0.45
    pts[#pts + 1] = { cx + math.cos(a) * rr, cy + math.sin(a) * rr }
  end
  if filled then
    for k = 1, 10, 2 do
      local p1, p2, p3 = pts[k], pts[(k % 10) + 1], pts[((k - 2) % 10) + 1]
      ImGui.DrawList_AddTriangleFilled(dl, cx, cy, p1[1], p1[2], p2[1], p2[2], col)
      ImGui.DrawList_AddTriangleFilled(dl, cx, cy, p3[1], p3[2], p1[1], p1[2], col)
    end
  else
    for k = 1, 10 do
      local p1, p2 = pts[k], pts[(k % 10) + 1]
      ImGui.DrawList_AddLine(dl, p1[1], p1[2], p2[1], p2[2], col, 1.0)
    end
  end
end
local FAV_COL = 0xf2c14eff

-- The star beside the last row's chip: a favourite's filled. `click`:
-- clickable (a button over the row; the row took overlap), and a click
-- turns it on or off. Returns true on that click.
local function fav_star(ctx, dl, e, click, id, rect)
  local x, y, y2
  if rect then x, y, y2 = rect[1], rect[2], rect[3]
  else
    x, y = ImGui.GetItemRectMin(ctx)
    y2 = select(2, ImGui.GetItemRectMax(ctx))
  end
  local on = B.is_fav(e.ident)
  local sx = x + BADGE_LEFT + BADGE_W + 2
  local cy = (y + y2) * 0.5
  local hov = false
  if click then
    -- Its height ends where the next row starts, so the cursor lands
    -- there by itself: a menu's last row may not be followed by any item,
    -- and a cursor moved back by hand would trip ImGui's boundary check.
    local _, keep_y = ImGui.GetCursorScreenPos(ctx)
    local _, sp_y = ImGui.GetStyleVar(ctx, ImGui.StyleVar_ItemSpacing)
    ImGui.SetCursorScreenPos(ctx, sx, y)
    local clicked = ImGui.InvisibleButton(ctx, "##fav" .. tostring(id), STAR_W,
      math.max(1, keep_y - y - (sp_y or 0)))
    hov = ImGui.IsItemHovered(ctx)
    if clicked then
      B.set_fav(e.ident, not on)
      return true
    end
    if hov then ImGui.SetTooltip(ctx, on and "Favourite: click to take it off" or "Make it a favourite") end
  end
  if on or hov or click then
    star(dl, sx + STAR_W * 0.5, cy, 5.5, on and FAV_COL or (hov and C.COL.header_text or ((C.COL.header_dim & 0xFFFFFF00) | 0x70)), on)
  end
  return false
end

local function badge(ctx, dl, fmt, rect)
  local x, y, y2
  if rect then x, y, y2 = rect[1], rect[2], rect[4]
  else
    x, y = ImGui.GetItemRectMin(ctx)
    y2 = select(2, ImGui.GetItemRectMax(ctx))
  end
  local col   = C.format_col(fmt)
  local txt   = (fmt ~= "" and fmt) or "?"
  local tw, th = ImGui.CalcTextSize(ctx, txt)
  -- Inset top and bottom as well: a swatch that runs the full row height
  -- reads as a selection highlight rather than as a label on the row.
  local cy = (y + y2) * 0.5
  local bh = math.min(y2 - y - 4, th + 4)
  ImGui.DrawList_AddRectFilled(dl, x + BADGE_LEFT, cy - bh * 0.5,
    x + BADGE_LEFT + BADGE_W, cy + bh * 0.5, col.bg, 3.0)
  ImGui.DrawList_AddText(dl, x + BADGE_LEFT + (BADGE_W - tw) * 0.5,
    cy - th * 0.5, col.fg, txt)
end

-- ---------------------------------------------------------------------
-- your FX Folders, edited from the picker
-- ---------------------------------------------------------------------
-- REAPER's own (reaper-fxfolders.ini, TS_CV_FXIndex): right-click a
-- plugin to add it to a folder or take it out of one; in the Folders
-- menu, right-click a folder to remove it, and the [+] row at the foot
-- makes a new one. Every write keeps the file as it was beside it (.bak).
-- REAPER's own Add FX browser keeps its copy in memory, so it may only
-- show a change after a restart.

local fold_m, fold_at = nil, -1
local function folder_model()
  local now = reaper.time_precise()
  if not fold_m or now - fold_at > 1 then fold_m, fold_at = IX.read_folders(), now end
  return fold_m
end

local function edit_folders(fn)
  local m, before = IX.read_folders()
  if not fn(m) then return end
  if IX.save_folders(m, before) then
    fold_m = nil
    B.forget()
    installed()            -- rebuilt now: the menus being drawn read it
  else
    reaper.MB("Couldn't write reaper-fxfolders.ini.", "ChannelView", 0)
  end
end

-- A name box and [+]: `make(name)` is called with what was typed.
local newfold = { buf = "" }
local function new_folder_row(ctx, id, make)
  ImGui.SetNextItemWidth(ctx, 160)
  local _, v = ImGui.InputTextWithHint(ctx, "##nf" .. id, "new folder\u{2026}", newfold.buf)
  local enter = ImGui.IsItemDeactivated(ctx) and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
                or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter))
  newfold.buf = v
  ImGui.SameLine(ctx)
  if (ImGui.SmallButton(ctx, "+##nfb" .. id) or enter) and U.trim(newfold.buf) ~= "" then
    make(U.trim(newfold.buf))
    newfold.buf = ""
  end
end

-- Removing a folder, after asking. The plugins in it stay installed.
local function remove_folder(f)
  if reaper.MB(("Remove the folder \"%s\"?\n\nThe plugins in it stay installed; " ..
      "only the folder goes."):format(f.name), "ChannelView", 4) == 6 then
    edit_folders(function(mm) return IX.folder_delete(mm, f.id) end)
  end
end

-- ---------------------------------------------------------------------
-- smart folders: a search saved as a folder, or one's search changed
-- ---------------------------------------------------------------------
-- A smart folder lists whatever its search matches, here and in REAPER's
-- own browser, which reads the search its way (IX.smart_match): so the
-- window shows that, not this picker's looser search.
local smart_ed = nil   -- { id (nil for a new one), name, q, focus }

-- Opens the window for folder `f` (a smart folder), or a new one from
-- search `q`.
function B.edit_smart(f, q)
  if f then
    smart_ed = { id = f.id, name = f.name, q = IX.smart_of(folder_model(), f.id) or "", focus = true }
  else
    smart_ed = { name = q or "", q = q or "", focus = true }
  end
end

local SMART_SHOWN = 8

local function draw_smart(ctx)
  local e = smart_ed
  if not e then return end
  ImGui.SetNextWindowSize(ctx, 360, 0, ImGui.Cond_Appearing)
  local visible, open = ImGui.Begin(ctx, (e.id and "Smart folder" or "New smart folder") .. "###tscv_smartfold",
    true, ImGui.WindowFlags_NoCollapse | ImGui.WindowFlags_AlwaysAutoResize | ImGui.WindowFlags_NoDocking)
  if visible then
    ST.caption(ctx, "Name")
    ImGui.SetNextItemWidth(ctx, 340)
    local _, nm = ImGui.InputText(ctx, "##sfname", e.name)
    e.name = nm
    ST.caption(ctx, "Search")
    if e.focus then ImGui.SetKeyboardFocusHere(ctx); e.focus = false end
    ImGui.SetNextItemWidth(ctx, 340)
    local _, q = ImGui.InputText(ctx, "##sfq", e.q)
    e.q = q
    ImGui.TextDisabled(ctx, "Every word, OR between choices, NOT to leave one out, \"a phrase\".")
    ImGui.Separator(ctx)
    -- what it lists, as REAPER will
    local hits = {}
    if U.trim(e.q) ~= "" then
      for _, it in ipairs(installed()) do
        if IX.smart_match(e.q, it.name, it.ident) then hits[#hits + 1] = it end
      end
      table.sort(hits, function(a, b) return a.short:lower() < b.short:lower() end)
    end
    ImGui.TextDisabled(ctx, #hits == 1 and "1 plugin matches" or (#hits .. " plugins match"))
    for k = 1, math.min(#hits, SMART_SHOWN) do ImGui.Text(ctx, "  " .. hits[k].short) end
    if #hits > SMART_SHOWN then ImGui.TextDisabled(ctx, ("  \u{2026}and %d more"):format(#hits - SMART_SHOWN)) end
    ImGui.Separator(ctx)
    local ok = U.trim(e.name) ~= "" and U.trim(e.q) ~= ""
    if ST.button(ctx, "Save", "main", 90, nil, { dim = not ok }) then
      edit_folders(function(mm)
        local id = e.id
        if id and not mm.folders[id] then return false end
        if id then IX.folder_rename(mm, id, e.name) else id = IX.folder_new(mm, U.trim(e.name)) end
        return IX.set_smart(mm, id, e.q)
      end)
      smart_ed = nil
    end
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Cancel", 90) then smart_ed = nil end
    ImGui.End(ctx)
  end
  if not open then smart_ed = nil end
end

-- A plugin's right-click menu: add it to a folder, take it out of one.
-- The plugin's picture (TS_CV_Thumbs, Pro) beside the row under the pointer.
local function preview(ctx, e)
  if not ImGui.IsItemHovered(ctx) then return end
  local th = require("TS_CV_Widgets").thumbs()
  if th then th.preview(ctx, th.key(e.name)) end
end

-- Its picture: taken now, from a file, or gone (Pro).
local function picture_actions(ctx, e)
  local th = require("TS_CV_Widgets").thumbs()
  if not th then return end
  local key = th.key(e.name)
  if not key then return end
  ImGui.Separator(ctx)
  if th.can_capture() and ImGui.MenuItem(ctx, th.has(key) and "Take its picture again" or "Take its picture") then
    th.want(e.ident, e.name, true)
  end
  if ImGui.MenuItem(ctx, "Picture from a file\u{2026}") then th.from_file(key) end
  if ImGui.MenuItem(ctx, "Remove its picture", nil, false, th.has(key)) then th.remove(key) end
end

local function folder_actions(ctx, e)
  picture_actions(ctx, e)
  ImGui.Separator(ctx)
  local kind = IX.kind_of(e.name)
  if not kind then
    ImGui.TextDisabled(ctx, "Folders can't hold this kind of plugin")
    return
  end
  local m = folder_model()
  local ins, outs = {}, {}
  for _, f in ipairs(IX.folder_list(m)) do
    if IX.folder_has(m, f.id, e.ident) then ins[#ins + 1] = f else outs[#outs + 1] = f end
  end
  if ImGui.BeginMenu(ctx, "Add to folder") then
    for _, f in ipairs(outs) do
      if ImGui.MenuItem(ctx, f.name .. "##af" .. f.id) then
        edit_folders(function(mm) return IX.folder_add(mm, f.id, e.ident, kind) end)
      end
    end
    if #outs > 0 then ImGui.Separator(ctx) end
    new_folder_row(ctx, "p", function(name)
      edit_folders(function(mm)
        IX.folder_add(mm, IX.folder_new(mm, name), e.ident, kind)
        return true
      end)
      ImGui.CloseCurrentPopup(ctx)
    end)
    ImGui.EndMenu(ctx)
  end
  if ImGui.BeginMenu(ctx, "Remove from folder", #ins > 0) then
    for _, f in ipairs(ins) do
      if ImGui.MenuItem(ctx, f.name .. "##rf" .. f.id) then
        edit_folders(function(mm) return IX.folder_remove(mm, f.id, e.ident) end)
      end
    end
    ImGui.EndMenu(ctx)
  end
end

-- ---------------------------------------------------------------------
-- a plugin's presets beside it (TS_CV_Presets' entry_presets): its row a
-- submenu of them -- its own, then its factory ones -- picked to add it
-- with that preset loaded; a click on the row's name adds it as it loads
-- ---------------------------------------------------------------------
local FACTORY_ROWS = 24          -- factory presets shown before their list scrolls
local row_rect = {}              -- row id -> { x1, y1, x2, y2 } (an open submenu hides it)

local function presets_of(e)
  if not e or not e.name or (active_pick and not active_presets) then return nil end
  return PR.entry_presets(e.name, e.ident)
end

-- The submenu's body: returns the preset picked, or nil.
local function preset_items(ctx, e, pres)
  local pick
  ImGui.TextDisabled(ctx, e.short)
  ImGui.Separator(ctx)
  for k, n in ipairs(pres.user) do
    if ImGui.MenuItem(ctx, n .. "##pu" .. k) then pick = n end
  end
  if #pres.factory > 0 then
    if #pres.user > 0 then ImGui.Separator(ctx) end
    ImGui.TextDisabled(ctx, "Factory")
    local function factory_rows()
      for k, n in ipairs(pres.factory) do
        if ImGui.Selectable(ctx, n .. "##pf" .. k) then pick = n end
      end
    end
    if #pres.factory > FACTORY_ROWS then
      local w = 220
      for _, n in ipairs(pres.factory) do w = math.max(w, ImGui.CalcTextSize(ctx, n) + 30) end
      if ImGui.BeginChild(ctx, "##pfac", math.min(w, 420), FACTORY_ROWS * ImGui.GetTextLineHeightWithSpacing(ctx), 0) then
        factory_rows()
        ImGui.EndChild(ctx)
      end
    else
      factory_rows()
    end
  end
  return pick
end

-- A plugin's row with its presets as a submenu (`label` as the row's
-- own). Returns: added as it loads (its name clicked), the preset picked,
-- the row's rectangle, and whether its submenu is open.
local function preset_row(ctx, e, pres, label, id)
  local open = ImGui.BeginMenu(ctx, label)
  local r
  if not open then
    local x1, y1 = ImGui.GetItemRectMin(ctx)
    local x2, y2 = ImGui.GetItemRectMax(ctx)
    r = { x1, y1, x2, y2 }
    row_rect[id] = r
  else
    r = row_rect[id]
  end
  local pick
  if open then
    pick = preset_items(ctx, e, pres)
    ImGui.EndMenu(ctx)
  end
  local plain = r ~= nil and ImGui.IsMouseClicked(ctx, ImGui.MouseButton_Left)
    and ImGui.IsMouseHoveringRect(ctx, r[1] + BADGE_LEFT + BADGE_W + STAR_W + 2, r[2], r[3], r[4])
  return plain, pick, r, open
end

local function plugin_items(ctx, track, list)
  local dl  = ImGui.GetWindowDrawList(ctx)
  local pad = badge_pad(ctx)
  for i, e in ipairs(list or {}) do
    local pres = presets_of(e)
    if active_multi then ImGui.PushItemFlag(ctx, ImGui.ItemFlags_AutoClosePopups, false) end
    if ImGui.SetNextItemAllowOverlap then ImGui.SetNextItemAllowOverlap(ctx) end
    local label = ("%s%s##m%d"):format(pad, e.short, i)
    local row, open
    if pres then
      local plain, pick, r, op = preset_row(ctx, e, pres, label, "m" .. e.ident)
      row, open = r and { r[1], r[2], r[4] } or nil, op
      if (plain or pick) and insert(cur.track or track, e, cur.insert_at, cur.input, pick) then inserted_now = true end
      if active_multi then ImGui.PopItemFlag(ctx) end
      if r then badge(ctx, dl, e.fmt, r) end
    else
      if ImGui.MenuItem(ctx, label, nil, picked(e)) then
        if insert(cur.track or track, e, cur.insert_at, cur.input) then inserted_now = true end
      end
      if active_multi then ImGui.PopItemFlag(ctx) end
      badge(ctx, dl, e.fmt)
      local rx, ry = ImGui.GetItemRectMin(ctx)
      row = { rx, ry, select(2, ImGui.GetItemRectMax(ctx)) }
    end
    if not open then
      preview(ctx, e)
      if ImGui.BeginPopupContextItem(ctx, "##fxctx" .. i) then
        ImGui.TextDisabled(ctx, e.short)
        ImGui.Separator(ctx)
        folder_actions(ctx, e)
        ImGui.EndPopup(ctx)
      end
    end
    if row then fav_star(ctx, dl, e, true, "m" .. i, row) end
  end
end

-- A submenu whose body is only built when it opens, which is what keeps a
-- menu over a large collection cheap.
-- A developer's plugins' pictures (TS_CV_Thumbs, Pro): all of them taken
-- one after another, at the top of its list.
local pic_count = {}       -- label -> { n, at }
local function group_pictures(ctx, label, list)
  local th = require("TS_CV_Widgets").thumbs()
  if not (th and th.can_capture()) then return end
  local done, total = th.progress()
  if done then
    if ImGui.MenuItem(ctx, ("Stop taking pictures (%d of %d)##grpic"):format(done, total)) then th.stop() end
  else
    local now = reaper.time_precise()
    local c = pic_count[label]
    if not c or now - c.at > 1 then c = { n = th.missing(list), at = now }; pic_count[label] = c end
    if ImGui.MenuItem(ctx, ("Take their pictures (%d)##grpic"):format(c.n), nil, false, c.n > 0) then
      th.want_many(list)
      pic_count[label] = nil
    end
    if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenDisabled) then
      ImGui.SetTooltip(ctx, c.n > 0 and "Those without a picture, one after another\n(not while REAPER plays)."
        or "They all have a picture.")
    end
  end
  ImGui.Separator(ctx)
end

local function group_menu(ctx, track, label, list, pictures)
  if not list or #list == 0 then return end
  if ImGui.BeginMenu(ctx, ("%s  (%d)"):format(label, #list)) then
    if pictures then group_pictures(ctx, label, list) end
    plugin_items(ctx, track, list)
    ImGui.EndMenu(ctx)
  end
end

-- The menu's body: Search, Recent, and the plugin trees. Shared by the
-- chain's own add menu and anything else that adds plugins.
local function items(ctx, track)
  installed()
  if not cur.search and ImGui.MenuItem(ctx, "Search\u{2026}") then
    B.open(cur.insert_at, { track = cur.track, input = cur.input, pick = active_pick, picked = active_picked,
                            single = active_pick ~= nil and not active_multi, presets = active_presets })
  end

  local rec = {}
  do
    local by_ident = {}
    for _, e in ipairs(installed()) do by_ident[e.ident] = e end
    for _, id in ipairs(recents()) do
      if by_ident[id] then rec[#rec + 1] = by_ident[id] end
    end
  end
  local favs = {}
  do
    local fav = B.favourites()
    for _, e in ipairs(installed()) do if fav[e.ident] then favs[#favs + 1] = e end end
  end
  if #favs > 0 and ImGui.BeginMenu(ctx, "Favourites") then
    plugin_items(ctx, track, favs)
    ImGui.EndMenu(ctx)
  end
  if #rec > 0 and ImGui.BeginMenu(ctx, "Recent") then
    plugin_items(ctx, track, rec)
    ImGui.EndMenu(ctx)
  end

  ImGui.Separator(ctx)

  if ImGui.BeginMenu(ctx, "All plugins") then
    local letters = {}
    for ch in pairs(by_letter or {}) do letters[#letters + 1] = ch end
    table.sort(letters)
    for _, ch in ipairs(letters) do
      group_menu(ctx, track, ch, by_letter[ch])
    end
    ImGui.EndMenu(ctx)
  end

  -- every folder, empty ones too, in REAPER's order with its separators;
  -- right-click one to remove it, [+] at the foot for a new one
  if ImGui.BeginMenu(ctx, "Folders") then
    local fm = folder_model()
    local row_h = ImGui.GetTextLineHeightWithSpacing(ctx)
    for _, f in ipairs(fm.order) do
      if IX.is_separator(f) then
        ImGui.Separator(ctx)
      else
        local members = (by_fold or {})[f.id] or {}
        -- the row's own rectangle, read before the submenu can open over it
        -- (across the whole menu window, not just the text)
        local _, y = ImGui.GetCursorScreenPos(ctx)
        local x = ImGui.GetWindowPos(ctx)
        local w = ImGui.GetWindowSize(ctx)
        -- (a folder's submenu opens as soon as its row is hovered, and an
        -- open submenu counts as a popup over this one: without the flag
        -- the window never reads as hovered while you're pointing at a row)
        if ImGui.IsMouseClicked(ctx, ImGui.MouseButton_Right)
           and ImGui.IsWindowHovered(ctx, ImGui.HoveredFlags_AllowWhenBlockedByPopup) then
          local mx, my = ImGui.GetMousePos(ctx)
          if mx >= x and mx <= x + w and my >= y and my < y + row_h then
            newfold.ctx = f
            ImGui.OpenPopup(ctx, "##foldctx")
          end
        end
        if ImGui.BeginMenu(ctx, ("%s  (%d)##fold%d"):format(f.name, #members, f.id)) then
          if #members == 0 then ImGui.TextDisabled(ctx, "Empty") end
          plugin_items(ctx, track, members)
          ImGui.Separator(ctx)
          if IX.is_smart(fm, f.id) and ImGui.MenuItem(ctx, "Change its search\u{2026}##sfe" .. f.id) then
            B.edit_smart(f)
          end
          if ImGui.MenuItem(ctx, "Remove this folder\u{2026}##rmf" .. f.id) then remove_folder(f) end
          ImGui.EndMenu(ctx)
        end
        -- and the row itself, which ImGui hands back as the last item
        -- once its submenu is done
        if ImGui.IsMouseClicked(ctx, ImGui.MouseButton_Right)
           and ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenBlockedByPopup) then
          newfold.ctx = f
          ImGui.OpenPopup(ctx, "##foldctx")
        end
      end
    end
    if #fm.order > 0 then ImGui.Separator(ctx) end
    new_folder_row(ctx, "f", function(name)
      edit_folders(function(mm) IX.folder_new(mm, name) return true end)
    end)
    if ImGui.BeginPopup(ctx, "##foldctx") then
      local f = newfold.ctx
      if f then
        ImGui.TextDisabled(ctx, f.name)
        ImGui.Separator(ctx)
        if IX.is_smart(fm, f.id) and ImGui.MenuItem(ctx, "Change its search\u{2026}") then B.edit_smart(f) end
        if ImGui.MenuItem(ctx, "Remove folder") then remove_folder(f) end
      end
      ImGui.EndPopup(ctx)
    end
    ImGui.EndMenu(ctx)
  end

  if #(cats or {}) > 0 and ImGui.BeginMenu(ctx, "Categories") then
    for _, c in ipairs(cats) do
      group_menu(ctx, track, c.name, by_cat[c.name])
    end
    ImGui.EndMenu(ctx)
  end

  if #(devs or {}) > 0 and ImGui.BeginMenu(ctx, "Developers") then
    for _, d in ipairs(devs) do
      group_menu(ctx, track, d.name, by_dev[d.name], true)
    end
    ImGui.EndMenu(ctx)
  end

  ImGui.Separator(ctx)
  local scanning = B.scanning()
  if ImGui.MenuItem(ctx, scanning and "Scanning for new plugins\u{2026}" or "Scan for new plugins", nil, false, not scanning) then
    B.scan()
  end
  if ImGui.IsItemHovered(ctx, ImGui.HoveredFlags_AllowWhenDisabled) then
    ImGui.SetTooltip(ctx, "REAPER's own scan, from its FX browser.")
  end
end

-- ---------------------------------------------------------------------
-- scanning for new plugins: REAPER's FX browser (View: Show FX browser
-- window, 40271) and its "Scan for new plugins" (F5), pressed for you
-- with js_ReaScriptAPI. The list is read again once its scan is over; the
-- browser is closed again if it wasn't open. Where F5 can't be pressed
-- (no js_ReaScriptAPI, or not on Windows), the browser is left open for
-- you, and the list is read again when you close it.
-- ---------------------------------------------------------------------
local scan = nil
local SCAN_CMD = 40271
function B.scanning() return scan ~= nil end

local function find_win(...)
  if not reaper.JS_Window_Find then return nil end
  for _, t in ipairs({ ... }) do
    local h = reaper.JS_Window_Find(t, false)
    if h then return h end
  end
  return nil
end

local function scan_tick()
  if not scan then return end
  local now = reaper.time_precise()
  local open = reaper.GetToggleCommandState(SCAN_CMD) == 1
  if not scan.posted and now - scan.t0 > 0.4 then
    local h = find_win("Add FX to", "FX Browser", "FX browser")
    if h and reaper.JS_WindowMessage_Post then
      reaper.JS_WindowMessage_Post(h, "WM_KEYDOWN", 0x74, 0, 0, 0)
      reaper.JS_WindowMessage_Post(h, "WM_KEYUP", 0x74, 0, 0, 0)
      -- (on Windows, a scan with nothing new to read can come and go
      -- unseen: taken as done after a few seconds)
      scan.pressed = (reaper.GetOS() or ""):match("^Win") ~= nil
    end
    scan.posted = now
  end
  if scan.posted then
    local quick = not scan.seen and now - scan.posted > 5 and scan.pressed
    if find_win("Scanning") then scan.seen = true
    elseif scan.seen or quick then
      -- its scan over: the list afresh, and its browser shut if it was
      IX.reset(); B.forget()
      if scan.opened and open then reaper.Main_OnCommand(SCAN_CMD, 0) end
      scan = nil
      return
    elseif not open or now - scan.posted > 600 then
      -- (left to you: the list afresh once the browser's closed)
      IX.reset(); B.forget()
      scan = nil
      return
    end
  end
  reaper.defer(scan_tick)
end

function B.scan()
  if scan then return end
  local open = reaper.GetToggleCommandState(SCAN_CMD) == 1
  if not open then reaper.Main_OnCommand(SCAN_CMD, 0) end
  scan = { t0 = reaper.time_precise(), opened = not open }
  reaper.defer(scan_tick)
end

-- The same list, drawn inside a menu that's already open -- a submenu of
-- the input FX button, say. `opts` as for B.open, and opts.search: a
-- search box at the top (as the add menu has, typed into straight away)
-- instead of "Search..." opening the dialog. Returns true on the frame a
-- plugin was inserted.
function B.menu_items(ctx, track, opts)
  inserted_now = false
  cur.insert_at = opts and opts.insert_at or nil
  cur.track     = opts and opts.track or nil
  cur.input     = (opts and opts.input) and true or false
  active_pick   = opts and opts.pick or nil
  active_picked = opts and opts.picked or nil
  active_multi  = active_pick ~= nil and not (opts and opts.single)
  active_presets = (opts and opts.presets) and true or false
  if active_multi then
    ImGui.TextDisabled(ctx, "Click to add a button, again to take it off")
    ImGui.Separator(ctx)
  end
  cur.search = (opts and opts.search) and true or false
  local q = ""
  if cur.search then
    if ImGui.IsWindowAppearing(ctx) then
      msearch.query, msearch.sel, msearch.live = "", 1, nil
      msearch.focus = true
    end
    if keep_search(ctx, msearch) then ImGui.SetKeyboardFocusHere(ctx); msearch.focus = false end
    ImGui.SetNextItemWidth(ctx, 240)
    local ch, nq = ImGui.InputTextWithHint(ctx, "##mfxq", "type to search\u{2026}", msearch.query)
    msearch.live = ImGui.IsItemActive(ctx)
    if ch then msearch.query = nq; msearch.sel, msearch.scroll = 1, true end
    q = U.trim(msearch.query)
  end
  if q ~= "" then
    ImGui.Separator(ctx)
    search_results(ctx, track, msearch, q)
  else
    items(ctx, track)
  end
  cur.search = false
  active_pick, active_picked, active_multi, active_presets = nil, nil, false, false
  return inserted_now
end

-- TYPE TO SEARCH. The menu opens with a search box at the top that already
-- has the keyboard, so typing searches straight away -- no "Search..." to
-- click first. Once there is something in it the trees give way to a flat
-- list of matches, best first (TS_CV_Search, as in the dialog); Enter takes
-- the first. With the box empty it's the usual menu of trees. The box
-- lives in the menu rather than handing over to the search dialog because
-- a text box that takes focus with text already in it selects that text,
-- and the next key typed would replace the first.
local MENU_MAX = 40
local MENU_ROWS = 14     -- matches shown before the list scrolls

-- Where the menu opens, and which way it grows. ImGui places a popup once,
-- when it opens, sized for what it held then, and leaves it there however
-- tall it gets after -- so a menu opened low on the screen (ChannelView
-- docked at the bottom, say) would have its matches pushed off the bottom
-- as you type. Opened in the lower half of the monitor, it's anchored by its
-- bottom edge at the mouse and grows upward instead; and the matches scroll
-- past MENU_ROWS rather than growing without end.
local function menu_anchor(ctx)
  local mx, my = ImGui.GetMousePos(ctx)
  local ok, top, bot = pcall(function()
    local conv = ImGui.PointConvertNative
    local nx, ny = mx, my
    if conv then nx, ny = conv(ctx, mx, my, true) end
    local l, t, r, b = reaper.my_getViewport(0, 0, 0, 0, nx, ny, nx + 1, ny + 1, true)
    local y0, y1 = t, b
    if conv then
      local _
      _, y0 = conv(ctx, l, t, false)
      _, y1 = conv(ctx, r, b, false)
    end
    return math.min(y0, y1), math.max(y0, y1)
  end)
  local up = ok and top and bot and bot > top and (my - top) > (bot - my) or false
  return mx, my, up
end

-- The matches in a list of their own that scrolls, as wide as the longest.
local function results_list(ctx, track, found, m)
  local row_h = ImGui.GetTextLineHeightWithSpacing(ctx)
  local pad = badge_pad(ctx)
  local w = 240
  for _, e in ipairs(found) do
    local tw = ImGui.CalcTextSize(ctx, pad .. e.short) + 28
    if tw > w then w = tw end
  end
  w = math.min(w, 520)
  local h = math.min(#found, MENU_ROWS) * row_h + 4
  if ImGui.BeginChild(ctx, "##addfxres", w, h, 0) then
    -- as plugin_items, but rows that show which one the arrow keys are on
    local dl = ImGui.GetWindowDrawList(ctx)
    for i, e in ipairs(found) do
      local pres = presets_of(e)
      if active_multi then ImGui.PushItemFlag(ctx, ImGui.ItemFlags_AutoClosePopups, false) end
      if ImGui.SetNextItemAllowOverlap then ImGui.SetNextItemAllowOverlap(ctx) end
      local label = ("%s%s##q%d"):format(pad, e.short, i)
      local row, open
      if pres then
        -- (the row the arrow keys are on, marked as a selectable's would be)
        local plain, pick, r, op = preset_row(ctx, e, pres, label, "q" .. e.ident)
        row, open = r and { r[1], r[2], r[4] } or nil, op
        if r and (m.sel == i or picked(e)) then
          ImGui.DrawList_AddRectFilled(dl, r[1], r[2], r[3], r[4], U.with_alpha(C.COL.accent, 0x40))
        end
        if (plain or pick) and insert(cur.track or track, e, cur.insert_at, cur.input, pick) then inserted_now = true end
        if active_multi then ImGui.PopItemFlag(ctx) end
        if r then badge(ctx, dl, e.fmt, r) end
      else
        if ImGui.Selectable(ctx, label, m.sel == i or picked(e)) then
          if insert(cur.track or track, e, cur.insert_at, cur.input) then inserted_now = true end
        end
        if active_multi then ImGui.PopItemFlag(ctx) end
        badge(ctx, dl, e.fmt)
        local rx, ry = ImGui.GetItemRectMin(ctx)
        row = { rx, ry, select(2, ImGui.GetItemRectMax(ctx)) }
      end
      if not open then
        preview(ctx, e)
        if ImGui.BeginPopupContextItem(ctx, "##fxqctx" .. i) then
          ImGui.TextDisabled(ctx, e.short)
          ImGui.Separator(ctx)
          folder_actions(ctx, e)
          ImGui.EndPopup(ctx)
        end
      end
      if m.sel == i and m.scroll then
        ImGui.SetScrollHereY(ctx, 0.5)
        m.scroll = false
      end
      if row then fav_star(ctx, dl, e, true, "q" .. i, row) end
    end
    ImGui.EndChild(ctx)
  end
end

local function quick_search(q)
  if #SR.terms(q) == 0 then return {} end
  return SR.search(installed(), q, nil, recent_bonus(), MENU_MAX)
end

-- The matches for `q` in a menu (`m`: its sel and scroll): the arrow keys
-- pick from the list while the search box keeps focus, as in REAPER's own
-- windows; Enter takes the one picked.
search_results = function(ctx, track, m, q)
  local found = quick_search(q)
  if #found == 0 then
    ImGui.TextDisabled(ctx, "No matches")
    return
  end
  local n = #found
  m.sel = math.max(1, math.min(n, m.sel or 1))
  if ImGui.IsKeyPressed(ctx, ImGui.Key_DownArrow) then
    m.sel, m.scroll = math.min(n, m.sel + 1), true
  elseif ImGui.IsKeyPressed(ctx, ImGui.Key_UpArrow) then
    m.sel, m.scroll = math.max(1, m.sel - 1), true
  end
  results_list(ctx, track, found, m)
  -- a click inside the list's own window doesn't close the menu by
  -- itself, as it would a row of the menu proper
  if inserted_now then ImGui.CloseCurrentPopup(ctx) end
  if #found >= MENU_MAX then ImGui.TextDisabled(ctx, "\u{2026}keep typing to narrow it") end
  if not inserted_now and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
                           or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter)) then
    if insert(cur.track or track, found[m.sel] or found[1], cur.insert_at, cur.input) then inserted_now = true end
    ImGui.CloseCurrentPopup(ctx)
  end
end

-- Returns true on the frame a plugin was inserted from the menu.
function B.draw_menu(ctx, track)
  if menu.request then
    ImGui.OpenPopup(ctx, MENU_ID)
    menu.request = false
    menu.query, menu.focus = "", true
    menu.ax, menu.ay, menu.up = menu_anchor(ctx)
    installed()                       -- index now, not mid-hover
  end
  inserted_now = false
  -- Only while it's open: a position set for a popup that then doesn't
  -- begin would land on whatever window begins next.
  if menu.ax and ImGui.IsPopupOpen(ctx, MENU_ID) then
    ImGui.SetNextWindowPos(ctx, menu.ax, menu.ay, ImGui.Cond_Always, 0, menu.up and 1 or 0)
  end
  if not ImGui.BeginPopup(ctx, MENU_ID) then return false end

  local where = type(menu.insert_at) == "table" and "Add into the container"
    or menu.insert_at and ("Insert at position " .. (menu.insert_at + 1))
    or "Add to the end of the chain"
  ImGui.TextDisabled(ctx, where)

  if menu.focus then menu.live = nil end
  if keep_search(ctx, menu) then
    ImGui.SetKeyboardFocusHere(ctx)
    menu.focus = false
  end
  ImGui.SetNextItemWidth(ctx, 240)
  local ch, q = ImGui.InputTextWithHint(ctx, "##addfxq", "type to search\u{2026}", menu.query)
  menu.live = ImGui.IsItemActive(ctx)
  if ch then menu.query = q; menu.sel, menu.scroll = 1, true end
  ImGui.Separator(ctx)

  cur.insert_at, cur.track, cur.input = menu.insert_at, nil, false
  if U.trim(menu.query) ~= "" then
    search_results(ctx, track, menu, U.trim(menu.query))
    if not inserted_now then
      ImGui.Separator(ctx)
      if ImGui.MenuItem(ctx, "Save as a smart folder\u{2026}") then B.edit_smart(nil, U.trim(menu.query)) end
    end
  else
    items(ctx, track)
  end
  ImGui.EndPopup(ctx)
  return inserted_now
end

-- Returns true on the frame a plugin was inserted.
-- `picking`: true from the organiser, which draws only a search opened
-- to pick a plugin; ChannelView's own call draws only the others.
function B.draw(ctx, track, picking)
  if not picking then draw_smart(ctx) end
  if not st.open then return false end
  if (st.pick ~= nil) ~= (picking == true) then return false end
  active_pick, active_presets = st.pick, st.presets
  local r = B._draw(ctx, track)
  active_pick, active_presets = nil, false
  return r
end

-- Picking in the search dialog: a click ticks a plugin or unticks it, and
-- Add makes a button for each ticked one, in the order they were ticked
-- (the one the arrow keys are on, when none is ticked).
local function chosen_has(e)
  for k, c in ipairs(st.chosen or {}) do if c == e then return k end end
  return nil
end
local function pick_chosen(fallback, preset)
  local several = st.chosen and #st.chosen > 0
  local list = several and st.chosen or { fallback }
  local any = false
  for _, e in ipairs(list) do
    if e and active_pick then
      active_pick(e, true, not several and preset or nil)   -- true: add it, even if it's on the bar already
      remember(e.ident)
      any = true
    end
  end
  st.chosen = {}
  return any
end

function B._draw(ctx, track)

  if st.request then
    ImGui.OpenPopup(ctx, TITLE)
    st.request = false
  end

  ImGui.SetNextWindowSize(ctx, 460, 420, ImGui.Cond_Appearing)
  local visible, open = ImGui.BeginPopupModal(ctx, TITLE, true,
    ImGui.WindowFlags_NoCollapse)
  local inserted = false

  if visible then
    if st.last_q ~= st.query or st.last_v ~= st.fkey then rebuild() end

    local where = st.pick and "pick the plugin for the button"
      or st.input and "add to the input FX chain"
      or (type(st.insert_at) == "table" and "add into the container")
      or (st.insert_at and ("insert at position " .. (st.insert_at + 1)))
      or "add to the end of the chain"
    ImGui.TextDisabled(ctx, where)

    if st.focus then
      ImGui.SetKeyboardFocusHere(ctx)
      st.focus = false
    end
    ImGui.SetNextItemWidth(ctx, -186)
    local ch, q = ImGui.InputTextWithHint(ctx, "##q",
      "search name or vendor\u{2026}", st.query)
    if ch then st.query = q; st.sel = 1 end

    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, filter_label() .. "  \u{25BE}###filter", -1) then
      ImGui.OpenPopup(ctx, "filterpop")
      st.devfilt = ""
    end

    -- Kind first, values in a submenu -- the same shape REAPER's own Add
    -- FX browser uses. A flat list of every folder, category and developer
    -- is a hundred-odd rows to scroll past before reaching anything, which
    -- is a poor trade for saving one click.
    --
    -- Typing in the box at the top flattens it back out, matching across
    -- all three kinds at once, so browsing and searching each stay fast.
    if ImGui.BeginPopup(ctx, "filterpop") then
      ImGui.SetNextItemWidth(ctx, 220)
      -- Enter takes the first match
      local _, fv = ImGui.InputTextWithHint(ctx, "##ffilt",
        "filter folders, categories, developers\u{2026}", st.devfilt)
      local f_enter = (ImGui.IsItemDeactivated(ctx) and (ImGui.IsKeyPressed(ctx, ImGui.Key_Enter) or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter)))
      st.devfilt = fv
      local needle = U.trim(st.devfilt):lower()
      local function keep(name)
        return needle == "" or name:lower():find(needle, 1, true) ~= nil
      end

      ImGui.Separator(ctx)
      if ImGui.Selectable(ctx, "All plugins", st.kind == "") then
        set_filter("", nil)
        ImGui.CloseCurrentPopup(ctx)
      end
      do
        local n = 0
        for _ in pairs(B.favourites()) do n = n + 1 end
        if ImGui.Selectable(ctx, ("\u{2605} Favourites  (%d)"):format(n), st.kind == "fav",
            n > 0 and 0 or ImGui.SelectableFlags_Disabled) then
          set_filter("fav", nil)
          ImGui.CloseCurrentPopup(ctx)
        end
      end

      local function folder_item(f)
        local lbl = ("%s  (%d)##fo%d"):format(f.name, f.count, f.id)
        if ImGui.Selectable(ctx, lbl, st.kind == "folder" and st.val == f.id) then
          set_filter("folder", f.id)
          ImGui.CloseCurrentPopup(ctx)
        end
        if ImGui.BeginPopupContextItem(ctx, "##fodctx" .. f.id) then
          ImGui.TextDisabled(ctx, f.name)
          ImGui.Separator(ctx)
          if ImGui.MenuItem(ctx, "Remove folder") then
            remove_folder(f)
            if st.kind == "folder" and st.val == f.id then st.kind, st.val, st.fkey = "", nil, "" end
          end
          ImGui.EndPopup(ctx)
        end
      end
      local function cat_item(c)
        local lbl = ("%s  (%d)##ca%s"):format(c.name, c.count, c.name)
        if ImGui.Selectable(ctx, lbl, st.kind == "cat" and st.val == c.name) then
          set_filter("cat", c.name)
          ImGui.CloseCurrentPopup(ctx)
        end
      end
      local function dev_item(d)
        local lbl = ("%s  (%d)##de%s"):format(d.name, d.count, d.name)
        if ImGui.Selectable(ctx, lbl, st.kind == "dev" and st.val == d.name) then
          set_filter("dev", d.name)
          ImGui.CloseCurrentPopup(ctx)
        end
      end

      if needle == "" then
        -- browse: three submenus, folders first since you curated those
        if ImGui.BeginMenu(ctx, ("Folders  (%d)"):format(#(folds or {})),
                           #(folds or {}) > 0) then
          for _, f in ipairs(folds or {}) do folder_item(f) end
          ImGui.EndMenu(ctx)
        end
        if ImGui.BeginMenu(ctx, ("Categories  (%d)"):format(#(cats or {})),
                           #(cats or {}) > 0) then
          for _, c in ipairs(cats or {}) do cat_item(c) end
          ImGui.EndMenu(ctx)
        end
        if ImGui.BeginMenu(ctx, ("Developers  (%d)"):format(#(devs or {})),
                           #(devs or {}) > 0) then
          for _, d in ipairs(devs or {}) do dev_item(d) end
          ImGui.EndMenu(ctx)
        end
      else
        -- search: flat matches, labelled by which kind they came from, in
        -- a list that scrolls rather than running off the screen
        local rows = 0
        for _, f in ipairs(folds or {}) do if keep(f.name) then rows = rows + 1 end end
        for _, c in ipairs(cats or {}) do if keep(c.name) then rows = rows + 1 end end
        for _, d in ipairs(devs or {}) do if keep(d.name) then rows = rows + 1 end end
        local lh = ImGui.GetTextLineHeightWithSpacing(ctx)
        local open_list = ImGui.BeginChild(ctx, "##filtres", 260, math.min(rows + 3, 18) * lh + 4, 0)
        local shown = false
        for _, f in ipairs(folds or {}) do
          if keep(f.name) then
            if not shown then ImGui.SeparatorText(ctx, "Folders"); shown = true end
            folder_item(f)
          end
        end
        shown = false
        for _, c in ipairs(cats or {}) do
          if keep(c.name) then
            if not shown then ImGui.SeparatorText(ctx, "Categories"); shown = true end
            cat_item(c)
          end
        end
        shown = false
        for _, d in ipairs(devs or {}) do
          if keep(d.name) then
            if not shown then ImGui.SeparatorText(ctx, "Developers"); shown = true end
            dev_item(d)
          end
        end
        if open_list then ImGui.EndChild(ctx) end
        if f_enter then
          local hit
          for _, f in ipairs(folds or {}) do if not hit and keep(f.name) then hit = { "folder", f.id } end end
          for _, c in ipairs(cats or {}) do if not hit and keep(c.name) then hit = { "cat", c.name } end end
          for _, d in ipairs(devs or {}) do if not hit and keep(d.name) then hit = { "dev", d.name } end end
          if hit then set_filter(hit[1], hit[2]); ImGui.CloseCurrentPopup(ctx) end
        end
      end

      ImGui.EndPopup(ctx)
    end

    -- Arrows move the selection while the search box keeps focus, so you
    -- never have to leave the keyboard to pick something.
    local n = #st.results
    if n > 0 then
      if ImGui.IsKeyPressed(ctx, ImGui.Key_DownArrow) then
        st.sel = math.min(n, st.sel + 1); st.scroll = true
      elseif ImGui.IsKeyPressed(ctx, ImGui.Key_UpArrow) then
        st.sel = math.max(1, st.sel - 1); st.scroll = true
      end
      if ImGui.IsKeyPressed(ctx, ImGui.Key_Enter)
         or ImGui.IsKeyPressed(ctx, ImGui.Key_KeypadEnter) then
        if st.pick then inserted = pick_chosen(st.results[st.sel], st.preset)
        else inserted = insert(st.track or track, st.results[st.sel], st.insert_at, st.input, st.preset) end
        if inserted then ImGui.CloseCurrentPopup(ctx); st.open = false end
      end
    end

    if ImGui.BeginChild(ctx, "list", 0, -30, 0) then
      for i, e in ipairs(st.results) do
        local nf, nr = st.n_fav or 0, st.n_recent or 0
        if nf + nr > 0 then
          if nf > 0 and i == 1 then ImGui.TextDisabled(ctx, "Favourites") end
          if nr > 0 and i == nf + 1 then
            if nf > 0 then ImGui.Spacing(ctx) end
            ImGui.TextDisabled(ctx, "Recent")
          end
          if i == nf + nr + 1 then
            ImGui.Spacing(ctx)
            ImGui.TextDisabled(ctx, "All plugins")
          end
        end
        -- Same badge as the cascading menu, for the same reason.
        local label = badge_pad(ctx) .. e.short
        if e.dev then label = label .. "   \u{00B7} " .. e.dev end
        local ticked = st.pick and not st.single and chosen_has(e)
        -- (the star over its row takes its own clicks)
        if ImGui.SetNextItemAllowOverlap then ImGui.SetNextItemAllowOverlap(ctx) end
        if ImGui.Selectable(ctx, (ticked and "\u{2713} " or "") .. label .. "##fx" .. i,
            st.sel == i or ticked ~= nil) then
          st.sel = i
          if st.pick and not st.single then
            if ticked then table.remove(st.chosen, ticked)
            else st.chosen[#st.chosen + 1] = e end
          end
        end
        badge(ctx, ImGui.GetWindowDrawList(ctx), e.fmt)
        local rx, ry = ImGui.GetItemRectMin(ctx)
        local row = { rx, ry, select(2, ImGui.GetItemRectMax(ctx)) }
        preview(ctx, e)
        -- right-click a result: the rest of that developer, or its folders
        if ImGui.BeginPopupContextItem(ctx, "##fxdctx" .. i) then
          ImGui.TextDisabled(ctx, e.short)
          ImGui.Separator(ctx)
          if ImGui.MenuItem(ctx, "More by " .. (e.dev or "the same developer")) then
            set_filter("dev", e.dev or NO_DEV)
            st.query = ""
          end
          folder_actions(ctx, e)
          ImGui.EndPopup(ctx)
        end
        if not (st.pick and not st.single) and ImGui.IsItemHovered(ctx)
           and ImGui.IsMouseDoubleClicked(ctx, ImGui.MouseButton_Left) then
          inserted = insert(st.track or track, e, st.insert_at, st.input, st.pre_for == e.ident and st.preset or nil)
          if inserted then ImGui.CloseCurrentPopup(ctx); st.open = false end
        end
        if st.sel == i and st.scroll then
          ImGui.SetScrollHereY(ctx, 0.5)
          st.scroll = false
        end
        -- the star last: the row's own hover, menu and double-click above
        -- are the row's, not the star's
        fav_star(ctx, ImGui.GetWindowDrawList(ctx), e, true, i, row)
      end
      ImGui.EndChild(ctx)
    end

    -- the selected plugin's presets (its own, then its factory ones): added
    -- with the one chosen loaded
    local sel_e = st.results and st.results[st.sel]
    if st.pre_for ~= (sel_e and sel_e.ident) then st.pre_for, st.preset = sel_e and sel_e.ident, nil end
    local pres = not (st.pick and not st.single and #(st.chosen or {}) > 0) and presets_of(sel_e)
    if pres then
      ImGui.SetNextItemWidth(ctx, 220)
      if ImGui.BeginCombo(ctx, "##addpre", st.preset or "No preset", ImGui.ComboFlags_HeightLarge) then
        if ImGui.Selectable(ctx, "No preset (as it loads)", st.preset == nil) then st.preset = nil end
        if #pres.user > 0 then ImGui.Separator(ctx) end
        for k, n in ipairs(pres.user) do
          if ImGui.Selectable(ctx, n .. "##du" .. k, st.preset == n) then st.preset = n end
        end
        if #pres.factory > 0 then
          ImGui.Separator(ctx)
          ImGui.TextDisabled(ctx, "Factory")
          for k, n in ipairs(pres.factory) do
            if ImGui.Selectable(ctx, n .. "##df" .. k, st.preset == n) then st.preset = n end
          end
        end
        ImGui.EndCombo(ctx)
      end
      if ImGui.IsItemHovered(ctx) then ImGui.SetTooltip(ctx, "Added with this preset loaded") end
      ImGui.SameLine(ctx)
    end
    local nch = st.pick and #(st.chosen or {}) or 0
    if ST.button(ctx, (nch > 1) and ("Add %d###addbtn"):format(nch) or "Add###addbtn", "main", 90) then
      if st.pick then inserted = pick_chosen(st.results[st.sel], st.preset)
      else inserted = insert(st.track or track, st.results[st.sel], st.insert_at, st.input, st.preset) end
      if inserted then ImGui.CloseCurrentPopup(ctx); st.open = false end
    end
    ImGui.SameLine(ctx)
    if ImGui.Button(ctx, "Cancel", 90) then
      ImGui.CloseCurrentPopup(ctx)
      st.open = false
    end
    ImGui.SameLine(ctx, 0, 16)
    if st.kind ~= "" then
      ImGui.TextDisabled(ctx, ("%d of %d  \u{00B7}  %s")
        :format(n, #installed(), filter_label()))
      ImGui.SameLine(ctx)
      if ImGui.SmallButton(ctx, "clear filter") then set_filter("", nil) end
    else
      ImGui.TextDisabled(ctx, ("%d of %d"):format(n, #installed()))
    end
    if U.trim(st.query) ~= "" then
      ImGui.SameLine(ctx)
      if ImGui.SmallButton(ctx, "save as smart folder") then
        B.edit_smart(nil, U.trim(st.query))
        ImGui.CloseCurrentPopup(ctx)
        st.open = false
      end
    end

    ImGui.EndPopup(ctx)
  end

  if not open then st.open = false end
  return inserted
end

-- for the tests
B._keep_search = function(...) return keep_search(...) end

return B
