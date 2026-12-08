--========================================================
-- @title TS_Visualizer Modular
-- @description TS_Visualizer Modular
-- @author Tim Shadgett (with Claude) -- fork of JKK_Visualizer by Junki Kim
-- @noindex
-- Not a package of its own: installed by TS_Visualizer.lua's @provides.
--
-- A floating window of meter tiles you can drag, resize and arrange
-- freely (edge snapping, add / auto-tile / lock). Reads the same
-- TS_Visualizer_Mem gmem block as the docked TS_Visualizer window, fed by
-- TS_Visualizer.jsfx on the master; per-track views come from
-- TS_TrackProbe (Track Analyser package). Needs ReaImGui.
--========================================================

-- Same gmem block as the docked TS_Visualizer.lua. TS_Visualizer.jsfx
-- writes the live data; this window reads it (and shares a few settings
-- addresses with the docked window).
reaper.gmem_attach('TS_Visualizer_Mem')

local ctx = reaper.ImGui_CreateContext('TS_Visualizer Modular')
local font_ui    = reaper.ImGui_CreateFont('Arial', 13)
local font_label = reaper.ImGui_CreateFont('Arial', 12) -- reserved: panel title/readout text
reaper.ImGui_Attach(ctx, font_ui)
reaper.ImGui_Attach(ctx, font_label)

----------------------------------------------------------
-- Live-data constants: the jsfx's buffer layout and gain mapping, so they
-- match TS_Visualizer.lua.
----------------------------------------------------------
local LIVE_BUF_LEN = 100000      -- waveform ring buffer length (gmem 10000.. / 110000..)
local LIVE_G_GAIN_MIN, LIVE_G_GAIN_MAX = 0.0, 2.0   -- Gonio/Symbiote gain mapping
local LIVE_ZOOM_MIN, LIVE_ZOOM_MAX     = 0.0, 2.5   -- Scope zoom mapping

----------------------------------------------------------
-- Window chrome colours (fixed). The data colours further down follow the
-- shared hue/tint palette.
----------------------------------------------------------
local COL_WINDOW_BG   = 0x14171aff
local COL_PANEL_BG    = 0x1b1f24ff
local COL_PANEL_BORDER= 0x2a2f37ff
local COL_PANEL_BORDER_HOVER = 0x3a4250ff
local COL_OVERLAY_BG  = 0x000000b0
local COL_TEXT        = 0xd7dde3ff
local COL_TEXT_DIM    = 0x8a93a0ff
local COL_ACCENT      = 0x4da6ffff
local COL_ACCENT_BG   = 0x4da6ff40
local COL_CLOSE_HOVER = 0xff5a5fff
local COL_CLOSE_HOVER_BG = 0xff5a5f40
local COL_HOVER_BG    = 0xffffff1a

----------------------------------------------------------
-- Modules: the docked window's seven, then the optional panels
----------------------------------------------------------
local MODULES = {
    {id = 'lufs',  title = 'LUFS',        w = 200, h = 230},
    {id = 'gonio', title = 'GONIOMETER',  w = 230, h = 230},
    {id = 'symb',  title = 'SYMBIOTE',    w = 230, h = 230},
    {id = 'scope', title = 'SCOPE',       w = 300, h = 180},
    {id = 'spec',  title = 'SPECTRUM',    w = 420, h = 230},
    {id = 'sgram', title = 'SPECTROGRAM', w = 420, h = 220},
    {id = 'dyn',   title = 'DYNAMICS',    w = 260, h = 220},
    -- Optional panels from here on: not in default_layout(), added from the
    -- Add-panel popover.
    {id = 'corr',  title = 'CORRELATION', w = 260, h = 160},
    {id = 'loudhist', title = 'LOUDNESS HISTORY', w = 320, h = 160},
    {id = 'numbers', title = 'NUMBERS', w = 220, h = 140},
    {id = 'widthbal', title = 'WIDTH / BALANCE', w = 260, h = 140},
    {id = 'reference', title = 'REFERENCE', w = 320, h = 160},
    {id = 'vu', title = 'VU', w = 280, h = 170},
    {id = 'wfall', title = 'WATERFALL', w = 420, h = 240},
}
local function find_module(id)
    for _, m in ipairs(MODULES) do
        if m.id == id then return m end
    end
    return nil
end

----------------------------------------------------------
-- Panel state (free-form tiles on the canvas; order in this array is
-- back-to-front, i.e. panels[#panels] draws last and sits on top)
----------------------------------------------------------
local panels = {}
local MIN_W, MIN_H = 120, 90
local SNAP_THRESH = 8
local GRIP = 14
local HOVER_STRIP_H = 22

local function panel_exists(id)
    for _, p in ipairs(panels) do
        if p.id == id then return true end
    end
    return false
end

local function bring_to_front(p)
    for i, q in ipairs(panels) do
        if q == p then
            table.remove(panels, i)
            panels[#panels + 1] = p
            return
        end
    end
end

local function add_panel(id, x, y, w, h)
    if panel_exists(id) then return end
    local mod = find_module(id)
    if not mod then return end
    panels[#panels + 1] = {
        id = id,
        title = mod.title,
        x = x or (20 + (#panels % 5) * 24),
        y = y or (20 + (#panels % 5) * 20),
        w = w or mod.w,
        h = h or mod.h,
    }
end

local function remove_panel(id)
    for i, p in ipairs(panels) do
        if p.id == id then
            table.remove(panels, i)
            return
        end
    end
end

local function default_layout()
    panels = {}
    add_panel('lufs',  14,  14, 200, 230)
    add_panel('gonio', 224, 14, 230, 230)
    add_panel('symb',  464, 14, 230, 230)
    add_panel('scope', 704, 14, 300, 180)
    add_panel('spec',  14,  254, 420, 230)
    add_panel('sgram', 444, 254, 420, 220)
    add_panel('dyn',   874, 254, 260, 220)
end

----------------------------------------------------------
-- Persistence. Layout is saved as "id,x,y,w,h;..." on drag/resize release
-- and on exit. Settings live in this window's own ExtState section; the
-- per-project track list (project key 'TS_Visualizer', FolderOverlayGUIDs)
-- is shared with the docked window on purpose.
----------------------------------------------------------
local EXT_SECTION = 'TS_Visualizer_Modular'
local EXT_SECTION_OLD = 'TS_Visualizer' -- where these same keys used to live
local EXT_KEY = 'UndockedLayout'

-- One-time copy of settings saved before this window had its own ExtState
-- section (they lived in the docked window's 'TS_Visualizer'). Never
-- overwrites, never deletes.
do
    local MIGRATE_KEYS = {
        'UndockedLayout', 'ScopeTimeScale', 'ScopeTimeMode', 'ScopeWindowMs',
        'ScopeWindowBeats', 'ScopeLock', 'SpecSmoothOct', 'SpecPeakEnabled',
        'LufsOrientation',
    }
    for _, key in ipairs(MIGRATE_KEYS) do
        if reaper.GetExtState(EXT_SECTION, key) == '' then
            local old_val = reaper.GetExtState(EXT_SECTION_OLD, key)
            if old_val ~= '' then
                reaper.SetExtState(EXT_SECTION, key, old_val, true)
            end
        end
    end
end

-- Scope time-base multiplier (Free mode). Global setting.
local scope_time_scale = tonumber(reaper.GetExtState(EXT_SECTION, 'ScopeTimeScale')) or 1.0
if not scope_time_scale or scope_time_scale <= 0 then scope_time_scale = 1.0 end

-- Scope window mode, as in Track Analyser's scope: 1 Free (wheel),
-- 2 Milliseconds, 3 Beats at project tempo. The last two can hold the
-- window still (Hold window / Lock to beat).
local scope_time_mode = tonumber(reaper.GetExtState(EXT_SECTION, 'ScopeTimeMode')) or 1
local scope_window_ms = tonumber(reaper.GetExtState(EXT_SECTION, 'ScopeWindowMs')) or 300
local scope_window_beats = tonumber(reaper.GetExtState(EXT_SECTION, 'ScopeWindowBeats')) or 1
local scope_lock_enabled = reaper.GetExtState(EXT_SECTION, 'ScopeLock')
if scope_lock_enabled == '' then scope_lock_enabled = true else scope_lock_enabled = (scope_lock_enabled == '1') end

-- Spectrum frequency smoothing width in octaves (default 1/3 octave).
local SPEC_SMOOTH_OCT_DEFAULT = 1 / 3
local spec_smooth_octaves = tonumber(reaper.GetExtState(EXT_SECTION, 'SpecSmoothOct')) or SPEC_SMOOTH_OCT_DEFAULT

-- Spectrum peak-hold line on/off (default on).
local spec_peak_enabled = reaper.GetExtState(EXT_SECTION, 'SpecPeakEnabled')
spec_peak_enabled = (spec_peak_enabled == '') or (spec_peak_enabled == '1')

-- LUFS meter layout: 'horizontal' (stacked bars, default) or 'vertical'
-- (side by side, meter-bridge style).
local lufs_orientation = reaper.GetExtState(EXT_SECTION, 'LufsOrientation')
if lufs_orientation ~= 'vertical' then lufs_orientation = 'horizontal' end

local function save_layout()
    local parts = {}
    for _, p in ipairs(panels) do
        parts[#parts + 1] = table.concat(
            {p.id, math.floor(p.x), math.floor(p.y), math.floor(p.w), math.floor(p.h)}, ',')
    end
    reaper.SetExtState(EXT_SECTION, EXT_KEY, table.concat(parts, ';'), true)
end

local function load_layout()
    local saved = reaper.GetExtState(EXT_SECTION, EXT_KEY)
    if not saved or saved == '' then
        default_layout()
        return
    end
    panels = {}
    for entry in saved:gmatch('[^;]+') do
        local id, x, y, w, h = entry:match('([^,]+),([^,]+),([^,]+),([^,]+),([^,]+)')
        if id and find_module(id) then
            add_panel(id, tonumber(x), tonumber(y), tonumber(w), tonumber(h))
        end
    end
    if #panels == 0 then default_layout() end
end
load_layout()

----------------------------------------------------------
-- Magnetic edge snapping -- independent per axis, checked against every
-- other panel's edges plus the canvas's own bounds.
----------------------------------------------------------
local function nearest_snap(value, candidates, threshold)
    local best, best_d = nil, threshold
    for _, c in ipairs(candidates) do
        local d = math.abs(value - c)
        if d <= best_d then best_d = d; best = c end
    end
    return best
end

-- Returns nx, ny, snap_x (canvas-local, or nil), snap_y (or nil)
local function apply_snap_drag(p, nx, ny, cw, ch)
    local xs, ys = {0, cw}, {0, ch}
    for _, q in ipairs(panels) do
        if q ~= p then
            xs[#xs + 1] = q.x; xs[#xs + 1] = q.x + q.w
            ys[#ys + 1] = q.y; ys[#ys + 1] = q.y + q.h
        end
    end
    local snap_x, snap_y = nil, nil
    local L = nearest_snap(nx, xs, SNAP_THRESH)
    local R = nearest_snap(nx + p.w, xs, SNAP_THRESH)
    if L and R then
        if math.abs(nx - L) <= math.abs((nx + p.w) - R) then nx = L; snap_x = L
        else nx = R - p.w; snap_x = R end
    elseif L then nx = L; snap_x = L
    elseif R then nx = R - p.w; snap_x = R end

    local T = nearest_snap(ny, ys, SNAP_THRESH)
    local B = nearest_snap(ny + p.h, ys, SNAP_THRESH)
    if T and B then
        if math.abs(ny - T) <= math.abs((ny + p.h) - B) then ny = T; snap_y = T
        else ny = B - p.h; snap_y = B end
    elseif T then ny = T; snap_y = T
    elseif B then ny = B - p.h; snap_y = B end

    return nx, ny, snap_x, snap_y
end

-- Resize only grows/shrinks the bottom-right corner; top-left stays put.
local function apply_snap_resize(p, nw, nh, cw, ch)
    local xs, ys = {cw}, {ch}
    for _, q in ipairs(panels) do
        if q ~= p then
            xs[#xs + 1] = q.x; xs[#xs + 1] = q.x + q.w
            ys[#ys + 1] = q.y; ys[#ys + 1] = q.y + q.h
        end
    end
    local snap_x, snap_y = nil, nil
    local R = nearest_snap(p.x + nw, xs, SNAP_THRESH)
    local B = nearest_snap(p.y + nh, ys, SNAP_THRESH)
    if R then nw = R - p.x; snap_x = R end
    if B then nh = B - p.y; snap_y = B end
    return nw, nh, snap_x, snap_y
end

local function auto_tile(cw, ch)
    local n = #panels
    if n == 0 then return end
    local cols = math.ceil(math.sqrt(n))
    local rows = math.ceil(n / cols)
    local cell_w = cw / cols
    local cell_h = ch / rows
    local pad = 6
    for i, p in ipairs(panels) do
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        p.x = col * cell_w + pad
        p.y = row * cell_h + pad
        p.w = cell_w - pad * 2
        p.h = cell_h - pad * 2
    end
    save_layout()
end

----------------------------------------------------------
-- Real per-module rendering: LUFS, Gonio, Symbiote, Scope. Maths and gmem
-- addresses follow TS_Visualizer.lua's draw_* functions, translated from
-- gfx to ReaImGui DrawList calls.
----------------------------------------------------------
local function pack_rgba(r, g, b, a)
    local function c(v) return math.max(0, math.min(255, math.floor(v * 255 + 0.5))) end
    return (c(r) << 24) | (c(g) << 16) | (c(b) << 8) | c(a)
end

local function center_text(dl, cx, y, text, col)
    local tw = reaper.ImGui_CalcTextSize(ctx, text)
    reaper.ImGui_DrawList_AddText(dl, cx - tw * 0.5, y, col, text)
end

-- 3-stop gradient, same shape as TS_Visualizer.lua's own gonio/symbiote/
-- scope colour ramps (a 2-segment lerp through a midpoint, each segment
-- eased by `steepness`).
local LERP_MIDPOINT, LERP_STEEPNESS = 0.5, 1.2
local function lerp3(t, r1,g1,b1,a1, r2,g2,b2,a2, r3,g3,b3,a3)
    if t < LERP_MIDPOINT then
        local lt = (t / LERP_MIDPOINT) ^ LERP_STEEPNESS
        return r1 + (r2-r1)*lt, g1 + (g2-g1)*lt, b1 + (b2-b1)*lt, a1 + (a2-a1)*lt
    else
        local lt = ((t - LERP_MIDPOINT) / (1 - LERP_MIDPOINT)) ^ LERP_STEEPNESS
        return r2 + (r3-r2)*lt, g2 + (g3-g2)*lt, b2 + (b3-b2)*lt, a2 + (a3-a2)*lt
    end
end

-- Data colours (0..1). These defaults are replaced by the shared hue/tint
-- palette every frame (folder_overlay.sync_and_build_palette).
local DOT1 = {046/255, 110/255, 150/255, 0.10}
local DOT2 = {078/255, 154/255, 200/255, 0.80}
local DOT3 = {232/255, 194/255, 090/255, 1.00}
local LINE_COL = {138/255, 147/255, 156/255, 1.0}

local function lerp3_col(t)
    local r, g, b, a = lerp3(t,
        DOT1[1], DOT1[2], DOT1[3], DOT1[4],
        DOT2[1], DOT2[2], DOT2[3], DOT2[4],
        DOT3[1], DOT3[2], DOT3[3], DOT3[4])
    return pack_rgba(r, g, b, a)
end

-- LUFS: momentary, short-term, integrated and peak (gmem 20-22, 27, 28).
-- Holding the tile (which is also how it's dragged) writes gmem 30, the
-- jsfx's reset -- the same as clicking the docked window's LUFS panel.
-- Bars run -40..0 LUFS, the same range as Dynamics' LUFS axis.
local LUFS_BAR_MIN, LUFS_BAR_MAX = -40, 0
local function lufs_bar_t(v)
    if v <= -100 then return 0 end
    return math.max(0, math.min(1, (v - LUFS_BAR_MIN) / (LUFS_BAR_MAX - LUFS_BAR_MIN)))
end

local function draw_lufs_bar(dl, bx, by, bw, bh, val, peak_val)
    reaper.ImGui_DrawList_AddRectFilled(dl, bx, by, bx + bw, by + bh, COL_PANEL_BORDER, 2)
    local t = lufs_bar_t(val)
    if t > 0.001 then
        local tr, tg, tb = lerp3(t,
            DOT1[1], DOT1[2], DOT1[3], DOT1[4],
            DOT2[1], DOT2[2], DOT2[3], DOT2[4],
            DOT3[1], DOT3[2], DOT3[3], DOT3[4])
        reaper.ImGui_DrawList_AddRectFilled(dl, bx, by, bx + bw * t, by + bh, pack_rgba(tr, tg, tb, 1.0), 2)
    end
    if peak_val and peak_val > -100 then
        local px = bx + bw * lufs_bar_t(peak_val)
        reaper.ImGui_DrawList_AddLine(dl, px, by - 2, px, by + bh + 2,
            pack_rgba(DOT3[1], DOT3[2], DOT3[3], 1.0), 2.0)
    end
end

-- Vertical bar: same fill and peak tick as draw_lufs_bar, filling up.
local function draw_lufs_bar_vertical(dl, bx, by, bw, bh, val, peak_val)
    reaper.ImGui_DrawList_AddRectFilled(dl, bx, by, bx + bw, by + bh, COL_PANEL_BORDER, 2)
    local t = lufs_bar_t(val)
    if t > 0.001 then
        local tr, tg, tb = lerp3(t,
            DOT1[1], DOT1[2], DOT1[3], DOT1[4],
            DOT2[1], DOT2[2], DOT2[3], DOT2[4],
            DOT3[1], DOT3[2], DOT3[3], DOT3[4])
        local fill_h = bh * t
        reaper.ImGui_DrawList_AddRectFilled(dl, bx, by + bh - fill_h, bx + bw, by + bh,
            pack_rgba(tr, tg, tb, 1.0), 2)
    end
    if peak_val and peak_val > -100 then
        local py = by + bh - bh * lufs_bar_t(peak_val)
        reaper.ImGui_DrawList_AddLine(dl, bx - 2, py, bx + bw + 2, py,
            pack_rgba(DOT3[1], DOT3[2], DOT3[3], 1.0), 2.0)
    end
end

-- Horizontal layout: three bars stacked, each filling left to right, with
-- label and value above.
local function draw_lufs_horizontal(dl, sx, sy, w, h, cx, line_col, val_col, peak_col,
                                     mom_val, mom_peak, short_val, int_val, peak_tp,
                                     m_str, s_str, p_str, i_str, tp_str)
    local bar_x, bar_w, bar_h = sx + 14, math.max(10, w - 28), 7

    -- Three equal sections: label, value, bar.
    center_text(dl, cx, sy + h * 0.04, 'MOMENTARY', COL_TEXT_DIM)
    center_text(dl, cx, sy + h * 0.12, m_str, val_col)
    draw_lufs_bar(dl, bar_x, sy + h * 0.24, bar_w, bar_h, mom_val, mom_peak)
    center_text(dl, cx, sy + h * 0.30, p_str, peak_col)

    reaper.ImGui_DrawList_AddLine(dl, sx + 10, sy + h * 0.345, sx + w - 10, sy + h * 0.345, line_col, 1.0)

    center_text(dl, cx, sy + h * 0.39, 'SHORT-TERM', COL_TEXT_DIM)
    center_text(dl, cx, sy + h * 0.47, s_str, val_col)
    draw_lufs_bar(dl, bar_x, sy + h * 0.59, bar_w, bar_h, short_val, nil)

    reaper.ImGui_DrawList_AddLine(dl, sx + 10, sy + h * 0.675, sx + w - 10, sy + h * 0.675, line_col, 1.0)

    center_text(dl, cx, sy + h * 0.72, 'INTEGRATED', COL_TEXT_DIM)
    draw_lufs_bar(dl, bar_x, sy + h * 0.84, bar_w, bar_h, int_val, peak_tp)
    center_text(dl, cx - w * 0.16, sy + h * 0.93, i_str, val_col)
    center_text(dl, cx + w * 0.20, sy + h * 0.93, tp_str, peak_col)
end

-- Vertical layout -- three tall bars side-by-side (M, S, I), each filling
-- bottom-up, closer to a traditional meter-bridge look. Labels sit above
-- each column, the numeric readout below the bar (True Peak appended
-- under Integrated's, same combined-readout convention as horizontal).
local function draw_lufs_vertical(dl, sx, sy, w, h, cx, line_col, val_col, peak_col,
                                   mom_val, mom_peak, short_val, int_val, peak_tp,
                                   m_str, s_str, p_str, i_str, tp_str)
    local col_w = w / 3
    local bar_w = math.max(8, col_w * 0.42)
    local bar_top, bar_bot = sy + h * 0.18, sy + h * 0.82
    local bar_h = bar_bot - bar_top

    local function col_cx(i) return sx + col_w * (i - 0.5) end

    center_text(dl, col_cx(1), sy + h * 0.02, 'M', COL_TEXT_DIM)
    draw_lufs_bar_vertical(dl, col_cx(1) - bar_w * 0.5, bar_top, bar_w, bar_h, mom_val, mom_peak)
    center_text(dl, col_cx(1), bar_bot + h * 0.04, m_str, val_col)
    center_text(dl, col_cx(1), bar_bot + h * 0.11, p_str, peak_col)

    center_text(dl, col_cx(2), sy + h * 0.02, 'S', COL_TEXT_DIM)
    draw_lufs_bar_vertical(dl, col_cx(2) - bar_w * 0.5, bar_top, bar_w, bar_h, short_val, nil)
    center_text(dl, col_cx(2), bar_bot + h * 0.04, s_str, val_col)

    center_text(dl, col_cx(3), sy + h * 0.02, 'I', COL_TEXT_DIM)
    draw_lufs_bar_vertical(dl, col_cx(3) - bar_w * 0.5, bar_top, bar_w, bar_h, int_val, peak_tp)
    center_text(dl, col_cx(3), bar_bot + h * 0.04, i_str, val_col)
    center_text(dl, col_cx(3), bar_bot + h * 0.11, tp_str, peak_col)

    reaper.ImGui_DrawList_AddLine(dl, sx + col_w, sy + h * 0.1, sx + col_w, bar_bot + h * 0.12, line_col, 1.0)
    reaper.ImGui_DrawList_AddLine(dl, sx + col_w * 2, sy + h * 0.1, sx + col_w * 2, bar_bot + h * 0.12, line_col, 1.0)
end

local function draw_lufs_real(dl, sx, sy, w, h, body_active)
    local mom_val = reaper.gmem_read(20)
    local short_val = reaper.gmem_read(21)
    local mom_peak = reaper.gmem_read(22)
    -- gmem 27/28: gated integrated loudness (BS.1770) and all-time peak from
    -- the jsfx. The peak is drawn as the I bar's peak tick.
    local int_val = reaper.gmem_read(27)
    local peak_tp = reaper.gmem_read(28)
    if body_active then reaper.gmem_write(30, 1) end

    local cx = sx + w * 0.5
    local line_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], LINE_COL[4])
    local val_col = pack_rgba(DOT2[1], DOT2[2], DOT2[3], DOT2[4])
    local peak_col = pack_rgba(DOT3[1], DOT3[2], DOT3[3], DOT3[4])

    local m_str = (mom_val <= -100) and '- Inf' or string.format('%.1f', mom_val)
    local s_str = (short_val <= -100) and '- Inf' or string.format('%.1f', short_val)
    local p_str = (mom_peak <= -100) and '- Inf' or string.format('%.1f', mom_peak)
    local i_str = (int_val <= -100) and '- Inf LUFS-I' or string.format('%.1f LUFS-I', int_val)
    local tp_str = (peak_tp <= -100) and '- Inf dBTP' or string.format('%.1f dBTP', peak_tp)

    if lufs_orientation == 'vertical' then
        draw_lufs_vertical(dl, sx, sy, w, h, cx, line_col, val_col, peak_col,
            mom_val, mom_peak, short_val, int_val, peak_tp, m_str, s_str, p_str, i_str, tp_str)
    else
        draw_lufs_horizontal(dl, sx, sy, w, h, cx, line_col, val_col, peak_col,
            mom_val, mom_peak, short_val, int_val, peak_tp, m_str, s_str, p_str, i_str, tp_str)
    end
end

-- Goniometer: dot trail from the waveform ring (gmem 10000/110000), a
-- correlation bar, and red dots where a sample reached full scale.
local gonio_peaks = {}
local gonio_phase_smooth = 0
local GONIO_PEAK_HOLD_TIME = 2.0
local GONIO_MAX_PEAK_DOTS = 150
local GONIO_MAX_TRAIL = 2400 -- most dots drawn per redraw (the trail is thinned to this)

local function draw_gonio_real(dl, sx, sy, w, h, gain, body_hovered, corr_in, tau_in)
    local srate = reaper.gmem_read(1)
    if srate <= 0 then srate = 44100 end
    -- Persistence in audio time (folder_overlay.gonio_persist, passed in by
    -- the caller since this function sits above folder_overlay).
    local tau = tau_in or 0.2
    if body_hovered then tau = tau * 3 end
    local trail_len = math.min(math.floor(3 * tau * srate), LIVE_BUF_LEN - 1)
    local stride = math.max(1, math.ceil(trail_len / GONIO_MAX_TRAIL))
    local inv_tau_s = 1 / (tau * srate)

    local cx, cy = sx + w * 0.5, sy + h * 0.45
    local dim_limit = math.min(w, h)
    local guide_size = dim_limit * 0.37
    local dot_size = dim_limit * 0.25 * gain
    local now = reaper.time_precise()

    local true_zero_limit = 1.0
    local visual_limit = guide_size / (2 * dot_size)

    local guide_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], math.min(1.0, LINE_COL[4] * 1.5))
    reaper.ImGui_DrawList_AddLine(dl, cx - guide_size, cy - guide_size, cx + guide_size, cy + guide_size, guide_col, 1.0)
    reaper.ImGui_DrawList_AddLine(dl, cx + guide_size, cy - guide_size, cx - guide_size, cy + guide_size, guide_col, 1.0)

    local write_idx = reaper.gmem_read(0)
    -- Only samples written since the last redraw can add red dots. The last
    -- write index is kept under a string key on gonio_peaks (doesn't affect
    -- # or ipairs).
    local last_wi = gonio_peaks.wi or write_idx
    gonio_peaks.wi = write_idx
    local fresh = math.floor((write_idx - last_wi) % LIVE_BUF_LEN)
    if fresh > 8192 then fresh = 8192 end
    -- every new sample is checked for clipping, not just the thinned
    -- trail's, so a short over still gets its red dot
    for i = fresh - 1, 0, -1 do
        if #gonio_peaks >= GONIO_MAX_PEAK_DOTS then break end
        local idx = (write_idx - i - 1) % LIVE_BUF_LEN
        local l, r = reaper.gmem_read(10000 + idx), reaper.gmem_read(110000 + idx)
        if math.max(math.abs(l), math.abs(r)) >= true_zero_limit then
            local ls = (l >= 0 and 1 or -1) * (math.abs(l) ^ 0.8)
            local rs = (r >= 0 and 1 or -1) * (math.abs(r) ^ 0.8)
            ls = math.max(-visual_limit, math.min(visual_limit, ls))
            rs = math.max(-visual_limit, math.min(visual_limit, rs))
            gonio_peaks[#gonio_peaks + 1] = { px = cx + (rs - ls) * dot_size, py = cy - (rs + ls) * dot_size, time = now }
        end
    end

    for i = trail_len - (trail_len % stride), 0, -stride do
        local idx = (write_idx - i - 1) % LIVE_BUF_LEN
        local l, r = reaper.gmem_read(10000 + idx), reaper.gmem_read(110000 + idx)

        local exp = 0.8
        local l_scaled = (l >= 0 and 1 or -1) * (math.abs(l) ^ exp)
        local r_scaled = (r >= 0 and 1 or -1) * (math.abs(r) ^ exp)
        local peak_intensity = math.max(math.abs(l), math.abs(r))

        local cl = math.max(-visual_limit, math.min(visual_limit, l_scaled))
        local cr = math.max(-visual_limit, math.min(visual_limit, r_scaled))
        local px, py = cx + (cr - cl) * dot_size, cy - (cr + cl) * dot_size

        local t = math.min(1.0, peak_intensity / visual_limit)
        local tr, tg, tb = lerp3(t,
            DOT1[1], DOT1[2], DOT1[3], DOT1[4],
            DOT2[1], DOT2[2], DOT2[3], DOT2[4],
            DOT3[1], DOT3[2], DOT3[3], DOT3[4])
        local col = pack_rgba(tr, tg, tb, math.exp(-i * inv_tau_s))
        reaper.ImGui_DrawList_AddRectFilled(dl, px, py, px + 1, py + 1, col)
    end

    for i = #gonio_peaks, 1, -1 do
        local p = gonio_peaks[i]
        if (now - p.time) > GONIO_PEAK_HOLD_TIME then
            table.remove(gonio_peaks, i)
        else
            reaper.ImGui_DrawList_AddRectFilled(dl, p.px - 1, p.py - 1, p.px + 1, p.py + 1, pack_rgba(1, 0, 0, 1))
        end
    end

    local idx = (write_idx - 1) % LIVE_BUF_LEN
    local l = reaper.gmem_read(10000 + idx)
    local r = reaper.gmem_read(110000 + idx)
    local denom = math.sqrt((l * l) * (r * r))
    local current_phase = (denom > 0.000001) and ((l * r) / denom) or 0
    if corr_in then
        gonio_phase_smooth = corr_in -- shared windowed correlation
    else
        gonio_phase_smooth = gonio_phase_smooth + (current_phase - gonio_phase_smooth) * 0.1
    end

    local bar_h = 4
    local bar_w = w * 0.6
    local bar_x = sx + (w - bar_w) * 0.5
    local bar_y = sy + h - 15
    local line_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], LINE_COL[4])
    reaper.ImGui_DrawList_AddRect(dl, bar_x, bar_y, bar_x + bar_w, bar_y + bar_h, line_col)
    reaper.ImGui_DrawList_AddLine(dl, bar_x + bar_w * 0.5, bar_y - 2, bar_x + bar_w * 0.5, bar_y + bar_h + 2, line_col, 1.0)

    local indicator_x = bar_x + (bar_w * 0.5) + (gonio_phase_smooth * (bar_w * 0.5))
    local ind_col = (gonio_phase_smooth >= 0) and pack_rgba(DOT2[1], DOT2[2], DOT2[3], 0.8) or pack_rgba(1, 0, 0, 0.8)
    reaper.ImGui_DrawList_AddRectFilled(dl, indicator_x - 1, bar_y - 2, indicator_x + 2, bar_y + bar_h + 2, ind_col)

    center_text(dl, bar_x - 10, bar_y + bar_h * 0.5 - 6, '-1', line_col)
    center_text(dl, bar_x + bar_w + 10, bar_y + bar_h * 0.5 - 6, '+1', line_col)
end

-- Symbiote -- organic bass-reactive blob (gmem FFT bins 300000+2..16 for
-- bass energy, plus the last waveform sample for volume/width). Persisted
-- smoothing state mirrors TS_Visualizer.lua's own module-level locals.
local sym_s_bass_smooth = 0
local sym_s_width_smooth = 0
local sym_spikiness = 0
local sym_time_accum = 0
local sym_last_time = nil
local SYM_POINTS = 150
local SYM_NOISE_SPEED = 5.0
local SYM_SIZE_RATIO = 0.3
local SYM_MIN_SCALE = 0.1
local SYM_LAYERS = 25

local function draw_symbiote_real(dl, sx, sy, w, h, gain)
    local base_attack, base_release = 0.3, 0.3
    local sym_base_radius = math.min(w, h) * 0.45 * SYM_SIZE_RATIO
    local fixed_cx, fixed_cy = sx + w * 0.5, sy + h * 0.5

    local time = reaper.time_precise()
    local drift_radius, drift_speed = 10.0, 0.7
    local drift_x = math.sin(time * drift_speed) * drift_radius
        + math.cos(time * drift_speed * 1.3) * (drift_radius * 0.5)
    local drift_y = math.cos(time * drift_speed * 0.8) * drift_radius
        + math.sin(time * drift_speed * 1.7) * (drift_radius * 0.5)
    local cx, cy = fixed_cx + drift_x, fixed_cy + drift_y

    local write_idx = reaper.gmem_read(0)
    local idx = (write_idx - 1) % LIVE_BUF_LEN
    local l = reaper.gmem_read(10000 + idx)
    local r = reaper.gmem_read(110000 + idx)

    local target_vol = (math.abs(l) + math.abs(r)) * 0.5 * gain
    local target_width = math.abs(l - r) * gain
    sym_s_width_smooth = sym_s_width_smooth + (target_width - sym_s_width_smooth) * 0.1

    local bass_sum = 0
    for k = 2, 16 do bass_sum = bass_sum + reaper.gmem_read(300000 + k) end
    local current_bass = (bass_sum / 16) * gain * 0.032

    local att = reaper.gmem_read(4); if att <= 0 then att = 1.0 end
    local rel = reaper.gmem_read(5); if rel <= 0 then rel = 1.0 end
    local size_attack = base_attack * att
    local size_release = base_release * rel

    local smoothing = (current_bass > sym_s_bass_smooth) and size_attack or size_release
    sym_s_bass_smooth = sym_s_bass_smooth + (current_bass - sym_s_bass_smooth) * smoothing

    local spike_raw = 0
    if current_bass > 1.7 then spike_raw = (current_bass - 0.25) * 2 end
    spike_raw = math.min(0.5, spike_raw)
    local spike_attack = size_attack * 1.5
    local spike_release = size_release * 1.0
    local spike_smoothing = (spike_raw > sym_spikiness) and spike_attack or spike_release
    sym_spikiness = sym_spikiness + (spike_raw - sym_spikiness) * math.min(1.0, spike_smoothing)

    local cur_time = reaper.time_precise()
    if not sym_last_time then sym_last_time = cur_time end
    sym_time_accum = sym_time_accum + (cur_time - sym_last_time) * (0.3 + target_vol * 12.0)
    sym_last_time = cur_time

    local max_allowed_r = (math.min(w, h) * 0.5) - 5
    local raw_r_dyn = sym_base_radius * (1 + sym_s_bass_smooth * 0.5)
    local stretch = 1.0 + (sym_s_width_smooth * 2.0)

    local shape_points = {}
    for i = 0, SYM_POINTS do
        local angle = (i / SYM_POINTS) * 2 * math.pi
        local n1 = math.sin(angle * 3 + sym_time_accum * SYM_NOISE_SPEED)
        local n2 = math.cos(angle * 5 - sym_time_accum * (SYM_NOISE_SPEED * 0.2))
        local wobble = (n1 + n2) * 0.12
        local spike = math.sin(angle * 8 + sym_time_accum) * sym_spikiness * 0.3
        local r_final = raw_r_dyn * (1 + wobble + spike)

        local dx = math.cos(angle) * r_final * stretch
        local dy = math.sin(angle) * r_final * stretch
        local abs_dx, abs_dy = dx + drift_x, dy + drift_y
        local dist_from_fixed = math.sqrt(abs_dx * abs_dx + abs_dy * abs_dy)
        if dist_from_fixed > max_allowed_r then
            local scale = max_allowed_r / dist_from_fixed
            dx = abs_dx * scale - drift_x
            dy = abs_dy * scale - drift_y
        end
        shape_points[i] = {dx = dx, dy = dy}
    end

    for j = SYM_LAYERS, 1, -1 do
        local layer_t = j / SYM_LAYERS
        local col = lerp3_col(layer_t)
        local first_x, first_y, prev_x, prev_y
        for i = 0, SYM_POINTS do
            local p = shape_points[i]
            local px, py = cx + p.dx * layer_t, cy + p.dy * layer_t
            if i == 0 then
                first_x, first_y, prev_x, prev_y = px, py, px, py
            else
                reaper.ImGui_DrawList_AddTriangleFilled(dl, cx, cy, prev_x, prev_y, px, py, col)
                prev_x, prev_y = px, py
            end
        end
        reaper.ImGui_DrawList_AddTriangleFilled(dl, cx, cy, prev_x, prev_y, first_x, first_y, col)
    end

    local outline_col = pack_rgba(DOT3[1], DOT3[2], DOT3[3], 1.0)
    local pp = shape_points[0]
    for i = 1, SYM_POINTS do
        local cp = shape_points[i]
        reaper.ImGui_DrawList_AddLine(dl, cx + pp.dx, cy + pp.dy, cx + cp.dx, cy + cp.dy, outline_col, 1.3)
        pp = cp
    end
    reaper.ImGui_DrawList_AddLine(dl, cx + pp.dx, cy + pp.dy, cx + shape_points[0].dx, cy + shape_points[0].dy, outline_col, 1.3)
end

-- Scope: oscilloscope over the waveform ring. Holding the tile (which is
-- also how it's dragged) freezes it.
local scope_last_idx = nil
local scope_lock = {}            -- anchor/step cache for Hold window / Lock to beat
local scope_window_readout = ''  -- set each render, read by the options popover

local function draw_scope_real(dl, sx, sy, w, h, zoom, body_hovered, body_active)
    local cy = sy + h * 0.5
    local is_frozen = body_active

    if not scope_last_idx then scope_last_idx = reaper.gmem_read(0) end
    local write_idx = is_frozen and scope_last_idx or reaper.gmem_read(0)
    if not is_frozen then scope_last_idx = write_idx end

    local srate = reaper.gmem_read(1)
    if srate <= 0 then srate = 44100 end

    -- Free keeps the wheel multiplier; Milliseconds and Beats set a real time
    -- window, clamped to what the ring holds (LIVE_BUF_LEN / srate, ~2s).
    local max_window_sec = (LIVE_BUF_LEN / srate) * 0.98
    local step, beat_sec, effective_sec = nil, nil, nil

    if scope_time_mode == 2 then
        effective_sec = math.min(scope_window_ms / 1000, max_window_sec)
        step = effective_sec * srate / w
    elseif scope_time_mode == 3 then
        local bpm = reaper.Master_GetTempo()
        if bpm and bpm > 1 then
            beat_sec = 60 / bpm
            effective_sec = math.min(scope_window_beats * beat_sec, max_window_sec)
            step = effective_sec * srate / w
        end
    end
    if not step then
        -- Free, or Beats with no readable tempo: the wheel multiplier drives it.
        local scope_speed = 0.1 * scope_time_scale
        step = (LIVE_BUF_LEN / w) * scope_speed * (srate / 44100)
    end
    -- The hover quick-scan preview only applies in Free mode, so a window
    -- locked to a length or beat count stays as set.
    if body_hovered and scope_time_mode == 1 then
        step = (LIVE_BUF_LEN / w) * 0.3 * (srate / 44100)
    end

    -- Hold window / Lock to beat (Track Analyser's trigger technique): the
    -- right edge only advances in whole steps (one window or one beat), snapped
    -- to the playhead's beat position while playing, so the picture stands
    -- still instead of scrolling.
    local anchor = write_idx
    if scope_lock_enabled and (scope_time_mode == 2 or scope_time_mode == 3) then
        local lock_step = (scope_time_mode == 3 and beat_sec and beat_sec * srate)
            or (scope_time_mode == 2 and effective_sec and effective_sec * srate)
        if lock_step and lock_step >= 1 then
            if scope_lock.step ~= lock_step or not scope_lock.anchor then
                scope_lock.step = lock_step
                scope_lock.anchor = write_idx
                if scope_time_mode == 3 and beat_sec and (reaper.GetPlayState() & 1) == 1 then
                    local qn = reaper.TimeMap2_timeToQN(0, reaper.GetPlayPosition())
                    local frac = qn - math.floor(qn)
                    scope_lock.anchor = write_idx - frac * beat_sec * srate
                end
            end
            local guard = 0
            while ((write_idx - scope_lock.anchor) % LIVE_BUF_LEN) >= lock_step and guard < 256 do
                scope_lock.anchor = scope_lock.anchor + lock_step
                guard = guard + 1
            end
            anchor = scope_lock.anchor % LIVE_BUF_LEN
        else
            scope_lock.anchor = nil
        end
    else
        scope_lock.anchor = nil
    end

    -- Readout for the options popover.
    if scope_time_mode == 2 and effective_sec then
        scope_window_readout = string.format('%.0f ms%s%s', effective_sec * 1000,
            (effective_sec * 1000 < scope_window_ms - 0.5) and ' (capped)' or '',
            scope_lock_enabled and '  held' or '')
    elseif scope_time_mode == 3 and effective_sec and beat_sec then
        local shown_beats = effective_sec / beat_sec
        scope_window_readout = string.format('%.1f beats  %.0f ms%s%s', shown_beats, effective_sec * 1000,
            (shown_beats < scope_window_beats - 0.05) and ' (capped)' or '',
            scope_lock_enabled and '  locked' or '')
    elseif scope_time_mode == 3 then
        scope_window_readout = 'no tempo available'
    else
        scope_window_readout = string.format('~%.0f ms window', 1000 * step * w / srate)
    end

    -- Beat grid (Beats mode only), every 4th line brighter.
    if scope_time_mode == 3 and beat_sec and effective_sec and effective_sec > 0 then
        local shown_beats = effective_sec / beat_sec
        if shown_beats >= 0.5 then
            local per_beat_px = w / shown_beats
            local nlines = math.floor(shown_beats) + 1
            for b = 0, nlines do
                local bx = sx + w - b * per_beat_px
                if bx >= sx then
                    local bar = (b % 4 == 0)
                    reaper.ImGui_DrawList_AddLine(dl, bx, sy, bx, sy + h,
                        pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], bar and 0.35 or 0.15), 1.0)
                end
            end
        end
    end

    local scan_stride = 2

    local iw = math.floor(w)
    for m = 0, iw - 1 do
        local start_pos = (anchor - (iw - m) * step)
        local max_v, min_v, abs_peak = -100, 100, 0
        for s = 0, step - 1, scan_stride do
            local read_ptr = math.floor(start_pos + s) % LIVE_BUF_LEN
            local raw_val = reaper.gmem_read(10000 + read_ptr)
            if raw_val > max_v then max_v = raw_val end
            if raw_val < min_v then min_v = raw_val end
            local abs_v = math.abs(raw_val)
            if abs_v > abs_peak then abs_peak = abs_v end
        end

        local y_top = cy - (max_v * zoom * 0.5 * h)
        local y_bottom = cy - (min_v * zoom * 0.5 * h)
        y_top = math.max(sy, math.min(sy + h, y_top))
        y_bottom = math.max(sy, math.min(sy + h, y_bottom))

        local t = math.min(1.0, abs_peak * zoom)
        local col = lerp3_col(t)

        if math.abs(y_bottom - y_top) < 1 then
            reaper.ImGui_DrawList_AddRectFilled(dl, sx + m, y_top, sx + m + 1, y_top + 1, col)
        else
            reaper.ImGui_DrawList_AddLine(dl, sx + m, y_top, sx + m, y_bottom, col, 1.0)
        end
    end

    if is_frozen then
        center_text(dl, sx + w - 30, sy + 5, 'FREEZE', pack_rgba(227/255, 219/255, 142/255, 1.0))
    end
end

-- Dynamics: short-term LUFS against PSR (peak to short-term ratio), with a
-- fast comet trail and a slower cloud that clears when the transport stops.
-- Reads gmem 21 (short-term LUFS), 23 (short-term peak), 25/26 (Loudness /
-- Genre target), as TS_Visualizer.lua's draw_dynamics does.
local dyn_trail = {}
local dyn_cloud = {}
local DYN_CLOUD_MAX = 20000
local dyn_last_sample_time = 0
local dyn_cloud_last_time = 0
local dyn_was_playing = false
local DYN_TRAIL_INTERVAL = 0.05
local DYN_CLOUD_INTERVAL = 0.25
local DYN_TRAIL_FADE_SEC = 3.0
local DYN_CLOUD_COL = pack_rgba(006/255, 143/255, 195/255, 0.30)
local DYN_Y_MIN, DYN_Y_MAX = -40, 0
local DYN_X_MIN, DYN_X_MAX = 0, 28

-- Index 1..19 = jsfx slider6 / gmem 25 values 1..19 (0 = Off).
local LOUDNESS_TARGETS = {
    -6, -7, -8, -9, -10, -11, -12, -13, -14, -15, -16, -17, -18, -19, -20, -21, -22, -23, -24,
}
-- Index 1..13 = jsfx slider7 / gmem 26 values 1..13 (0 = Off). Ranges as
-- TS_Visualizer.lua's GENRE_TARGETS.
local GENRE_TARGET_NAMES = {
    'Universal', 'Acoustic', 'Classical', 'Country', 'EDM', 'Funk', 'Hip Hop',
    'Jazz', 'Metal', 'Pop', 'R&B', 'Rock', 'Speech',
}
local GENRE_TARGET_RANGES = {
    {9.4, 14.4}, {10.5, 14.5}, {12.4, 15.4}, {12.2, 15.2}, {8.3, 12.3}, {11.8, 16.8},
    {9.9, 13.9}, {12.7, 15.7}, {8.9, 12.9}, {9.1, 13.1}, {10.2, 15.2}, {10.0, 13.0}, {12.1, 20.1},
}

-- Names as in TS_Visualizer.jsfx's slider6/slider7 lists (Off first).
-- Writing gmem 25/26 also moves the plugin's own sliders: the jsfx copies a
-- changed value back into its slider and automates it.
local LOUDNESS_TARGET_NAMES = {
    'Off', '-6 LUFS (Loud/Rock)', '-7 LUFS', '-8 LUFS', '-9 LUFS', '-10 LUFS', '-11 LUFS',
    '-12 LUFS', '-13 LUFS', '-14 LUFS (Streaming)', '-15 LUFS', '-16 LUFS', '-17 LUFS',
    '-18 LUFS', '-19 LUFS', '-20 LUFS', '-21 LUFS', '-22 LUFS', '-23 LUFS', '-24 LUFS (Broadcast)',
}
-- ImGui_Combo needs the item list closed with a double null.
local LOUDNESS_TARGET_ITEMS = table.concat(LOUDNESS_TARGET_NAMES, '\0') .. '\0\0'
local GENRE_TARGET_ITEMS_LIST = { 'Off' }
for _, n in ipairs(GENRE_TARGET_NAMES) do GENRE_TARGET_ITEMS_LIST[#GENRE_TARGET_ITEMS_LIST + 1] = n end
local GENRE_TARGET_ITEMS = table.concat(GENRE_TARGET_ITEMS_LIST, '\0') .. '\0\0'

local function draw_dynamics_real(dl, sx, sy, w, h, body_hovered, dref)
    local short_lufs = reaper.gmem_read(21)
    local peak_db = reaper.gmem_read(23)
    local has_signal = (short_lufs > -100) and (peak_db > -100)
    local metric_val = 0
    if short_lufs > -100 then metric_val = peak_db - short_lufs end

    local plot_x, plot_y = sx + 8, sy + 20
    local plot_w, plot_h = math.max(10, w - 16), math.max(10, h - 40)

    local function to_px(mx, my)
        local tx = (mx - DYN_X_MIN) / (DYN_X_MAX - DYN_X_MIN)
        local ty = (my - DYN_Y_MIN) / (DYN_Y_MAX - DYN_Y_MIN)
        tx = math.max(0, math.min(1, tx))
        ty = math.max(0, math.min(1, ty))
        return plot_x + tx * plot_w, plot_y + plot_h - ty * plot_h
    end

    local play_state = reaper.GetPlayState()
    local is_playing = (play_state & 1) == 1
    if dyn_was_playing and not is_playing then dyn_cloud = {} end
    dyn_was_playing = is_playing

    local now = reaper.time_precise()
    if has_signal and (now - dyn_last_sample_time) > DYN_TRAIL_INTERVAL then
        dyn_last_sample_time = now
        dyn_trail[#dyn_trail + 1] = {mx = metric_val, my = short_lufs, t = now}
    end
    while #dyn_trail > 0 and (now - dyn_trail[1].t) > DYN_TRAIL_FADE_SEC do
        table.remove(dyn_trail, 1)
    end
    if has_signal and (now - dyn_cloud_last_time) > DYN_CLOUD_INTERVAL then
        dyn_cloud_last_time = now
        dyn_cloud[#dyn_cloud + 1] = {mx = metric_val, my = short_lufs}
        if #dyn_cloud > DYN_CLOUD_MAX then table.remove(dyn_cloud, 1) end
    end

    -- Sparse grid: lines every 10 LUFS (20 if the panel is short), labelled
    -- above each line at the left with the unit on the top one; PSR lines
    -- every 5 dB (10 if narrow), labelled under the axis with the unit on the
    -- last. A label that would touch its neighbour is skipped.
    do
        local grid_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.10)
        local lab_col = COL_TEXT_DIM
        local y_step = (plot_h / ((DYN_Y_MAX - DYN_Y_MIN) / 10) >= 22) and 10 or 20
        local v = DYN_Y_MAX
        while v > DYN_Y_MIN do
            local _, gy = to_px(DYN_X_MIN, v)
            if v < DYN_Y_MAX then
                reaper.ImGui_DrawList_AddLine(dl, plot_x, gy, plot_x + plot_w, gy, grid_col, 1.0)
            end
            local lab = (v == DYN_Y_MAX) and (v .. ' LUFS') or tostring(v)
            reaper.ImGui_DrawList_AddText(dl, plot_x + 2, gy - 14, lab_col, lab)
            v = v - y_step
        end
        local cw = reaper.ImGui_CalcTextSize(ctx, '00')
        local x_step = (plot_w / ((DYN_X_MAX - DYN_X_MIN) / 5) >= cw + 14) and 5 or 10
        local ty = plot_y + plot_h + 3
        local xmax_str = 'PSR ' .. DYN_X_MAX .. ' dB'
        local xmax_w = reaper.ImGui_CalcTextSize(ctx, xmax_str)
        local right_lim = plot_x + plot_w - xmax_w - 6
        local last_end = -1e9
        local xv = DYN_X_MIN
        while xv < DYN_X_MAX do
            local gx = to_px(xv, DYN_Y_MIN)
            if xv > DYN_X_MIN then
                reaper.ImGui_DrawList_AddLine(dl, gx, plot_y, gx, plot_y + plot_h, grid_col, 1.0)
            end
            local lab = tostring(xv)
            local lw = reaper.ImGui_CalcTextSize(ctx, lab)
            local lx = (xv == DYN_X_MIN) and gx or (gx - lw * 0.5)
            if lx > last_end + 6 and lx + lw < right_lim then
                reaper.ImGui_DrawList_AddText(dl, lx, ty, lab_col, lab)
                last_end = lx + lw
            end
            xv = xv + x_step
        end
        reaper.ImGui_DrawList_AddText(dl, plot_x + plot_w - xmax_w, ty, lab_col, xmax_str)
    end

    -- Target zones in the Spectrum's colour (DOT2), faint.
    local band_col = pack_rgba(DOT2[1], DOT2[2], DOT2[3], 0.10)
    local border_col = pack_rgba(DOT2[1], DOT2[2], DOT2[3], 0.35)

    local genre_idx = math.floor(reaper.gmem_read(26) + 0.5)
    local genre_range = GENRE_TARGET_RANGES[genre_idx]
    local loud_lo, loud_hi = nil, nil
    if dref then
        -- Reference mode: the reference's 10th-90th percentile ranges replace the
        -- combos -- PSR as the vertical band, short-term LUFS as the horizontal
        -- one (passed in by the dispatcher, since this function sits above
        -- folder_overlay).
        genre_range = nil
        if not dref.missing then
            genre_range = { dref.psr_lo, dref.psr_hi }
            loud_lo, loud_hi = dref.s_lo, dref.s_hi
        end
    end
    local genre_rect = nil
    if genre_range then
        local lo_x = to_px(genre_range[1], DYN_Y_MIN)
        local hi_x = math.max(lo_x + 1, to_px(genre_range[2], DYN_Y_MIN))
        genre_rect = {x0 = lo_x, y0 = plot_y, x1 = hi_x, y1 = plot_y + plot_h}
        reaper.ImGui_DrawList_AddRectFilled(dl, lo_x, plot_y, hi_x, plot_y + plot_h, band_col)
    end

    local loud_idx = math.floor(reaper.gmem_read(25) + 0.5)
    local loud_lufs = (not dref) and LOUDNESS_TARGETS[loud_idx] or nil
    if loud_lufs then loud_lo, loud_hi = loud_lufs - 2.5, loud_lufs + 2.5 end
    local loud_rect = nil
    if loud_lo then
        local _, y_hi = to_px(DYN_X_MIN, loud_hi)
        local _, y_lo = to_px(DYN_X_MIN, loud_lo)
        local top = math.min(y_hi, y_lo)
        local bottom = math.max(top + 1, math.max(y_hi, y_lo))
        loud_rect = {x0 = plot_x, y0 = top, x1 = plot_x + plot_w, y1 = bottom}
        reaper.ImGui_DrawList_AddRectFilled(dl, plot_x, top, plot_x + plot_w, bottom, band_col)
    end

    -- Guide lines: the genre band's two vertical edges and the loudness
    -- band's two horizontal edges (the other edges would only retrace the
    -- plot's border), each with a gap where it crosses the other band, so the
    -- area where both targets agree stays clear.
    local crossover = nil
    if genre_rect and loud_rect then
        local ix0 = math.max(genre_rect.x0, loud_rect.x0)
        local iy0 = math.max(genre_rect.y0, loud_rect.y0)
        local ix1 = math.min(genre_rect.x1, loud_rect.x1)
        local iy1 = math.min(genre_rect.y1, loud_rect.y1)
        if ix1 > ix0 and iy1 > iy0 then
            crossover = {x0 = ix0, y0 = iy0, x1 = ix1, y1 = iy1}
        end
    end

    -- A vertical line at `x` from `y0` to `y1`, gapped over [gap0, gap1]
    -- if that range actually falls inside it.
    local function vline_gapped(x, y0, y1, gap0, gap1)
        if gap0 and gap1 and gap1 > y0 and gap0 < y1 then
            if gap0 > y0 then reaper.ImGui_DrawList_AddLine(dl, x, y0, x, gap0, border_col, 1.0) end
            if gap1 < y1 then reaper.ImGui_DrawList_AddLine(dl, x, gap1, x, y1, border_col, 1.0) end
        else
            reaper.ImGui_DrawList_AddLine(dl, x, y0, x, y1, border_col, 1.0)
        end
    end
    -- A horizontal line at `y` from `x0` to `x1`, gapped over [gap0, gap1].
    local function hline_gapped(y, x0, x1, gap0, gap1)
        if gap0 and gap1 and gap1 > x0 and gap0 < x1 then
            if gap0 > x0 then reaper.ImGui_DrawList_AddLine(dl, x0, y, gap0, y, border_col, 1.0) end
            if gap1 < x1 then reaper.ImGui_DrawList_AddLine(dl, gap1, y, x1, y, border_col, 1.0) end
        else
            reaper.ImGui_DrawList_AddLine(dl, x0, y, x1, y, border_col, 1.0)
        end
    end

    if genre_rect then
        local gap0, gap1 = crossover and crossover.y0, crossover and crossover.y1
        vline_gapped(genre_rect.x0, genre_rect.y0, genre_rect.y1, gap0, gap1)
        vline_gapped(genre_rect.x1, genre_rect.y0, genre_rect.y1, gap0, gap1)
    end
    if loud_rect then
        local gap0, gap1 = crossover and crossover.x0, crossover and crossover.x1
        hline_gapped(loud_rect.y0, loud_rect.x0, loud_rect.x1, gap0, gap1)
        hline_gapped(loud_rect.y1, loud_rect.x0, loud_rect.x1, gap0, gap1)
    end

    for i = 1, #dyn_cloud do
        local p = dyn_cloud[i]
        local px, py = to_px(p.mx, p.my)
        reaper.ImGui_DrawList_AddRectFilled(dl, px - 0.5, py - 0.5, px + 1.5, py + 1.5, DYN_CLOUD_COL)
    end

    local n = #dyn_trail
    for i = 1, n do
        local p = dyn_trail[i]
        local age = now - p.t
        local t = math.max(0, 1 - age / DYN_TRAIL_FADE_SEC)
        local cr = DOT2[1] + (DOT3[1] - DOT2[1]) * t
        local cg = DOT2[2] + (DOT3[2] - DOT2[2]) * t
        local cb = DOT2[3] + (DOT3[3] - DOT2[3]) * t
        local col = pack_rgba(cr, cg, cb, 0.10 + t * 0.75)
        local px, py = to_px(p.mx, p.my)
        local r = (1 + t * 2.5) * 0.5
        reaper.ImGui_DrawList_AddCircleFilled(dl, px, py, r, col)
    end

    if has_signal then
        local px, py = to_px(metric_val, short_lufs)
        -- Reference mode: the dot turns the shared "outside the reference" red
        -- when it leaves either reference range.
        local dot_col = pack_rgba(1, 1, 1, 1)
        if dref and not dref.missing and dref.s_lo then
            if metric_val < dref.psr_lo or metric_val > dref.psr_hi
                or short_lufs < dref.s_lo or short_lufs > dref.s_hi then
                dot_col = pack_rgba(0.90, 0.33, 0.30, 1.00)
            end
        end
        reaper.ImGui_DrawList_AddCircleFilled(dl, px, py, 4, dot_col)

        if body_hovered then
            local info_text = string.format('%.1f LUFS   PSR %.1f dB', short_lufs, metric_val)
            local tw, th = reaper.ImGui_CalcTextSize(ctx, info_text)
            local tx, ty = px + 8, py - th - 8
            if tx + tw > sx + w then tx = px - tw - 8 end
            if ty < sy then ty = py + 8 end

            reaper.ImGui_DrawList_AddRectFilled(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BG)
            reaper.ImGui_DrawList_AddRect(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BORDER)
            reaper.ImGui_DrawList_AddText(dl, tx, ty, COL_TEXT, info_text)
        end
    end

    -- Target tag (top right), as the docked window shows beside its title.
    if dref then
        if not dref.missing and dref.s_med and dref.psr_med then
            local mx, my = to_px(dref.psr_med, dref.s_med)
            reaper.ImGui_DrawList_AddLine(dl, mx - 5, my, mx + 5, my, border_col, 1.0)
            reaper.ImGui_DrawList_AddLine(dl, mx, my - 5, mx, my + 5, border_col, 1.0)
        end
        local tag = 'Ref: ' .. tostring(dref.label) .. (dref.missing and ' (no loudness data)' or '')
        local tw = reaper.ImGui_CalcTextSize(ctx, tag)
        reaper.ImGui_DrawList_AddText(dl, sx + w - tw - 6, sy + 5, COL_TEXT_DIM, tag)
    elseif loud_lufs or genre_range then
        local loud_name = loud_lufs and (loud_lufs .. ' LUFS') or nil
        local genre_name = genre_range and GENRE_TARGET_NAMES[genre_idx] or nil
        local tag = (loud_name or '') .. ((loud_name and genre_name) and ' / ' or '') .. (genre_name or '')
        local tw = reaper.ImGui_CalcTextSize(ctx, tag)
        reaper.ImGui_DrawList_AddText(dl, sx + w - tw - 6, sy + 5, COL_TEXT_DIM, tag)
    end
end

-- Track probe overlay: per-track spectra from TS_TrackProbe, following
-- TS_Visualizer.lua's "Track Spectrum Overlay" (with_ta_mem / find_probe_fx
-- / poll_folder_overlay / read_folder_overlay_bands), with addresses from
-- TS_TrackProbe.jsfx's VIS_SLOT_BASE / VIS_SLOT_STRIDE / VIS_H_* constants.
--
-- Which tracks are watched lives in project ExtState
-- ('TS_Visualizer' / 'FolderOverlayGUIDs'), shared with the docked window.
-- Each window keeps its own slot table (folder_overlay.armed); there is no
-- slot handshake between windows, so if both are open and managing the
-- same track, the last one to write its slot wins until the next 0.5s poll.
local TA_NAMESPACE = 'TS_TA_Mem'
local TA_CTRL_FFT = 65
local SLOT_BASE, SLOT_STRIDE, MAX_SLOTS = 0x40000, 2048, 16
local SLOT_H_BANDN, SLOT_H_BANDLO, SLOT_H_BANDHI = 1, 2, 3
local SLOT_OFF_BAND = 16

-- Every gmem call targets whatever was last attached, and this script
-- assumes TS_Visualizer_Mem. A visit to TS_TA_Mem (the probes' block) must
-- always switch back, or later calls would read the wrong plugin's memory.
local function with_ta_mem(fn)
    reaper.gmem_attach(TA_NAMESPACE)
    local ok, a, b, c = pcall(fn)
    reaper.gmem_attach('TS_Visualizer_Mem')
    if not ok then
        -- Logged on every occurrence: it should never fire in normal use.
        reaper.ShowConsoleMsg(('TS_Visualizer Modular: with_ta_mem error: %s\n'):format(tostring(a)))
        return nil
    end
    return a, b, c
end

local TRACKPROBE_NAME = 'TS_TrackProbe'
-- Probes (as TS_Visualizer.lua's PB / find_probe_fx). A current
-- TS_TrackProbe has no parameters: each track carries a PRE/POST pair, and
-- which one the Visualizer watches is kept on the track in
-- P_EXT:TS_TrackProbe_vis ("pre"/"post"), set by ChannelView. An old-style
-- probe (more than REAPER's 3 built-in params) still works through its
-- Include/Slot sliders.
local TRACKPROBE_VIS_INCLUDE_PARAM = 3 -- old-style only (slider4, 0-based)
local TRACKPROBE_VIS_SLOT_PARAM = 4    -- old-style only (slider5, 0-based)
local PB = { BASE = 0x100000, STRIDE = 128, VIS_EXT = 'P_EXT:TS_TrackProbe_vis' }

local function PB_top_probes(tr)
    local out = {}
    for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
        local ok, nm = reaper.TrackFX_GetFXName(tr, i, '')
        if ok and nm and nm:find(TRACKPROBE_NAME, 1, true) then out[#out + 1] = i end
    end
    return out
end
local function PB_is_old(tr, i)
    return (reaper.TrackFX_GetNumParams(tr, i) or 0) > 3
end
local function PB_block_of(tr)
    local n = reaper.GetMediaTrackInfo_Value(tr, 'IP_TRACKNUMBER')
    local idx = (n == -1) and -1 or (n and n >= 1) and (math.floor(n) - 1) or nil
    return idx and (PB.BASE + (idx + 1) * PB.STRIDE) or nil
end
local function PB_gw(i, v)
    if reaper.gmem_read(i) ~= v then reaper.gmem_write(i, v) end
end

-- The probe this track is watched through: its index, "pre"/"post" (a new
-- probe -- both nil for an old one), and the pair's indices. nil when not
-- opted in (no pre/post pair on the track, or P_EXT not set to
-- "pre"/"post" -- ChannelView hasn't pointed the Visualizer at it).
local function find_probe_fx(tr)
    local list = PB_top_probes(tr)
    if #list == 0 then return nil end
    if PB_is_old(tr, list[1]) then
        for _, i in ipairs(list) do
            local incl = reaper.TrackFX_GetParam(tr, i, TRACKPROBE_VIS_INCLUDE_PARAM)
            if incl and incl >= 0.5 then return i end
        end
        return nil
    end
    if #list < 2 then return nil end
    local _, which = reaper.GetSetMediaTrackInfo_String(tr, PB.VIS_EXT, '', false)
    if which == 'pre' then return list[1], 'pre', list[1], list[#list] end
    if which == 'post' then return list[#list], 'post', list[1], list[#list] end
    return nil
end

local function set_probe_param(tr, fx_idx, param, value)
    if not reaper.ValidatePtr2(0, tr, 'MediaTrack*') then return end
    pcall(reaper.TrackFX_SetParam, tr, fx_idx, param, value)
end

-- On a new probe, vis_slot is the whole of what this side owns -- its own
-- Publish/role bookkeeping belongs to Track Analyser/ChannelView and is
-- never touched from here. The block is re-written on every poll for an
-- already-armed new probe too (see poll_folder_overlay below), so a slot
-- follows its track if it moves and survives another script clearing it.
local function arm_probe(e)
    if not e.which then
        set_probe_param(e.track, e.fx_idx, TRACKPROBE_VIS_SLOT_PARAM, e.slot)
        return
    end
    if not reaper.ValidatePtr2(0, e.track, 'MediaTrack*') then return end
    local b = PB_block_of(e.track)
    local off = (e.which == 'pre') and 5 or 6
    if e.blk and e.blk ~= b then PB_gw(e.blk + off, 0) end -- the block it left
    e.blk = b
    if not b then return end
    PB_gw(b + 0, e.pre + 1)
    PB_gw(b + 1, e.post + 1)
    PB_gw(b + off, e.slot + 1)
end
local function disarm_probe(e)
    if not e.which then
        set_probe_param(e.track, e.fx_idx, TRACKPROBE_VIS_SLOT_PARAM, -1)
        return
    end
    if e.blk then PB_gw(e.blk + ((e.which == 'pre') and 5 or 6), 0) end
end

local folder_overlay = { armed = {} }
local FOLDER_DOMINANT_MIN_T = 0.03

local function claim_free_slot()
    local used = {}
    for _, e in pairs(folder_overlay.armed) do used[e.slot] = true end
    for s = 0, MAX_SLOTS - 1 do
        if not used[s] then return s end
    end
    return nil
end

local function disarm_folder_overlay()
    if next(folder_overlay.armed) then
        with_ta_mem(function()
            for _, e in pairs(folder_overlay.armed) do disarm_probe(e) end
        end)
    end
    folder_overlay.armed = {}
end

local folder_poll = -1
local function poll_folder_overlay()
    local now = reaper.time_precise()
    if now - folder_poll < 0.5 then return end
    folder_poll = now

    local _, csv = reaper.GetProjExtState(0, 'TS_Visualizer', 'FolderOverlayGUIDs')
    local wanted = {}
    for g in csv:gmatch('[^,]+') do wanted[g] = true end

    local to_drop = {}
    for guid, e in pairs(folder_overlay.armed) do
        if not (wanted[guid] and reaper.ValidatePtr2(0, e.track, 'MediaTrack*')) then
            to_drop[#to_drop + 1] = guid
        end
    end
    if #to_drop > 0 then
        with_ta_mem(function()
            for _, guid in ipairs(to_drop) do disarm_probe(folder_overlay.armed[guid]) end
        end)
        for _, guid in ipairs(to_drop) do folder_overlay.armed[guid] = nil end
    end

    -- New probes armed already: written again on every poll, so a slot
    -- follows its track when it moves and survives another script
    -- clearing a PB block (old-style probes don't need this -- their
    -- slot lives in the FX's own param and nothing else writes it).
    do
        local any = false
        for _, e in pairs(folder_overlay.armed) do if e.which then any = true break end end
        if any then
            with_ta_mem(function()
                for _, e in pairs(folder_overlay.armed) do
                    if e.which then arm_probe(e) end
                end
            end)
        end
    end

    local pending, pending_n = {}, 0
    for guid in pairs(wanted) do
        if not folder_overlay.armed[guid] then pending[guid] = true; pending_n = pending_n + 1 end
    end
    if pending_n > 0 then
        local newly_armed = {}
        local count = reaper.CountTracks(0)
        for i = 0, count - 1 do
            local tr = reaper.GetTrack(0, i)
            local _, guid = reaper.GetSetMediaTrackInfo_String(tr, 'GUID', '', false)
            if pending[guid] then
                local fx_idx, which, pre, post = find_probe_fx(tr)
                local slot = fx_idx and claim_free_slot()
                if fx_idx and slot then
                    local r, g, b = 1, 1, 1
                    local native = reaper.GetTrackColor(tr)
                    if native ~= 0 then
                        local rr, gg, bb = reaper.ColorFromNative(native)
                        r, g, b = rr / 255, gg / 255, bb / 255
                    end
                    folder_overlay.armed[guid] = { track = tr, fx_idx = fx_idx, slot = slot, r = r, g = g, b = b,
                                                    which = which, pre = pre, post = post }
                    newly_armed[#newly_armed + 1] = folder_overlay.armed[guid]
                end
            end
        end
        if #newly_armed > 0 then
            with_ta_mem(function()
                if reaper.gmem_read(TA_CTRL_FFT) ~= 4096 then
                    reaper.gmem_write(TA_CTRL_FFT, 4096)
                end
                for _, e in ipairs(newly_armed) do arm_probe(e) end
            end)
        end
    end
end

local function read_folder_overlay_bands()
    if not next(folder_overlay.armed) then return nil end
    return with_ta_mem(function()
        local out = {}
        for guid, e in pairs(folder_overlay.armed) do
            local base = SLOT_BASE + e.slot * SLOT_STRIDE
            local nb = reaper.gmem_read(base + SLOT_H_BANDN)
            if nb and nb > 0 then
                local lo = reaper.gmem_read(base + SLOT_H_BANDLO)
                local hi = reaper.gmem_read(base + SLOT_H_BANDHI)
                if lo and lo > 0 and hi and hi > lo then
                    local ratio = math.log(hi / lo)
                    -- TS_TrackProbe publishes amplitude-normalised dB (its sc = 4/fftsz),
                    -- while the master magnitudes (gmem 300000+bin) are raw fft() output,
                    -- about 20*log10(4096/4) = 60 dB higher. The floor/range used for
                    -- colouring are set on the master's scale, so the probe's bands are moved
                    -- onto it here. 4096 is the jsfx's fft_size (FFT_SIZE is declared further
                    -- down and would resolve as a global here).
                    local PROBE_DB_SCALE_CORRECTION = 20 * math.log(4096 / 4, 10)
                    local bands = {}
                    for i = 0, nb - 1 do
                        local db = reaper.gmem_read(base + SLOT_OFF_BAND + i) + PROBE_DB_SCALE_CORRECTION
                        bands[#bands + 1] = { hz = lo * math.exp(ratio * (i + 0.5) / nb), db = db }
                    end
                    out[#out + 1] = { guid = guid, r = e.r, g = e.g, b = e.b, bands = bands,
                                       nb = nb, lo = lo, hi = hi, ratio = ratio }
                end
            end
        end
        return out
    end)
end

-- Track legend: swatch + name for each track shown on a panel (drawn on
-- the canvas, not clickable). The picker itself is in the panel's options
-- popover.
local LEGEND_SWATCH = 10
local LEGEND_PAD = 6
local LEGEND_ROW_H = 16

local function get_selected_track_guids()
    local _, csv = reaper.GetProjExtState(0, 'TS_Visualizer', 'FolderOverlayGUIDs')
    local set, ordered = {}, {}
    for g in csv:gmatch('[^,]+') do
        if not set[g] then set[g] = true; ordered[#ordered + 1] = g end
    end
    return set, ordered
end

local function set_selected_track_guids(ordered)
    reaper.SetProjExtState(0, 'TS_Visualizer', 'FolderOverlayGUIDs', table.concat(ordered, ','))
end

-- LUFS feed-groups: armed tracks can be put in Group A or B, and each
-- group's level is marked on the M/S bars. Uses the same armed-track set
-- as the Spectrum overlay; group membership is its own project-scoped
-- state, since a track can be watched without being in a group.
function folder_overlay.get_group_names()
    local _, a = reaper.GetProjExtState(0, 'TS_Visualizer', 'LufsGroupNameA')
    local _, b = reaper.GetProjExtState(0, 'TS_Visualizer', 'LufsGroupNameB')
    if a == '' then a = 'Group A' end
    if b == '' then b = 'Group B' end
    return a, b
end
function folder_overlay.set_group_name(which, name)
    reaper.SetProjExtState(0, 'TS_Visualizer', which == 'A' and 'LufsGroupNameA' or 'LufsGroupNameB', name)
end
function folder_overlay.get_group_members()
    local _, csv = reaper.GetProjExtState(0, 'TS_Visualizer', 'LufsGroupMembers')
    local out = {}
    for guid, grp in csv:gmatch('([^,:]+):([^,:]+)') do out[guid] = grp end
    return out
end
function folder_overlay.set_group_members(tbl)
    local parts = {}
    for guid, grp in pairs(tbl) do parts[#parts + 1] = guid .. ':' .. grp end
    reaper.SetProjExtState(0, 'TS_Visualizer', 'LufsGroupMembers', table.concat(parts, ','))
end
-- Putting a track in a group arms it (otherwise there'd be no data).
-- Removing it from a group leaves it armed, since a panel may still be
-- showing it.
function folder_overlay.set_track_group(guid, group)
    local members = folder_overlay.get_group_members()
    members[guid] = group
    folder_overlay.set_group_members(members)
    if group then
        local selected_set, selected_ordered = get_selected_track_guids()
        if not selected_set[guid] then
            selected_ordered[#selected_ordered + 1] = guid
            set_selected_track_guids(selected_ordered)
        end
    end
end

-- Per-group level: power average across the group's tracks, not a dB
-- average. A track with no data yet (at the -144 floor) is left out rather
-- than counted as silence.
function folder_overlay.read_group_levels()
    local members = folder_overlay.get_group_members()
    if not next(members) then return nil end
    return with_ta_mem(function()
        -- n_m / n_s count only the tracks with data for that metric, separately
        -- from count (all tracks in the group).
        local sums = { A = { m = 0, s = 0, n_m = 0, n_s = 0, count = 0 },
                       B = { m = 0, s = 0, n_m = 0, n_s = 0, count = 0 } }
        for guid, grp in pairs(members) do
            local e = folder_overlay.armed[guid]
            if e and (grp == 'A' or grp == 'B') then
                local base = SLOT_BASE + e.slot * SLOT_STRIDE
                local m_db = reaper.gmem_read(base + 5) -- VIS_H_LUFS_M in TS_TrackProbe.jsfx
                local s_db = reaper.gmem_read(base + 6) -- VIS_H_LUFS_S in TS_TrackProbe.jsfx
                sums[grp].count = sums[grp].count + 1
                if m_db and m_db > -140 then
                    sums[grp].m = sums[grp].m + 10 ^ (m_db / 10)
                    sums[grp].n_m = sums[grp].n_m + 1
                end
                if s_db and s_db > -140 then
                    sums[grp].s = sums[grp].s + 10 ^ (s_db / 10)
                    sums[grp].n_s = sums[grp].n_s + 1
                end
            end
        end
        local out = {}
        for _, grp in ipairs({ 'A', 'B' }) do
            local sm = sums[grp]
            if sm.count > 0 then
                out[grp] = {
                    n = sm.count,
                    m_db = (sm.n_m > 0) and (10 * math.log(sm.m / sm.n_m, 10)) or -144,
                    s_db = (sm.n_s > 0) and (10 * math.log(sm.s / sm.n_s, 10)) or -144,
                }
            end
        end
        return out
    end)
end

local swatch_tracks, swatch_tracks_polled = {}, -1
local function refresh_swatch_tracks()
    local now = reaper.time_precise()
    if now - swatch_tracks_polled < 1.0 then return end
    swatch_tracks_polled = now
    swatch_tracks = {}
    local count = reaper.CountTracks(0)
    for i = 0, count - 1 do
        local tr = reaper.GetTrack(0, i)
        local fx_idx = find_probe_fx(tr)
        if fx_idx then
            local _, name = reaper.GetSetMediaTrackInfo_String(tr, 'P_NAME', '', false)
            if not name or name == '' then name = ('Track %d'):format(i + 1) end
            local _, guid = reaper.GetSetMediaTrackInfo_String(tr, 'GUID', '', false)
            local r, g, b = 0.55, 0.55, 0.55
            local native = reaper.GetTrackColor(tr)
            if native ~= 0 then
                local rr, gg, bb = reaper.ColorFromNative(native)
                r, g, b = rr / 255, gg / 255, bb / 255
            end
            swatch_tracks[#swatch_tracks + 1] = { name = name, guid = guid, r = r, g = g, b = b }
        end
    end
end

-- Shared by the options-popover picker list below: flip one track's
-- membership in the project-scoped GUID selection.
local function toggle_track_selection(guid)
    local selected_set, selected_ordered = get_selected_track_guids()
    if selected_set[guid] then
        for j = #selected_ordered, 1, -1 do
            if selected_ordered[j] == guid then table.remove(selected_ordered, j) end
        end
    else
        selected_ordered[#selected_ordered + 1] = guid
    end
    set_selected_track_guids(selected_ordered)
end

-- Each panel (Spectrum, Spectrogram, Waterfall) picks its own tracks:
-- project ExtState 'SpecTrackGUIDs' / 'SgramTrackGUIDs' / 'WfallTrackGUIDs'
-- ('none' = deliberately empty). The FolderOverlayGUIDs list that arms the
-- probes is the union of everything still wanted (any panel or a LUFS feed
-- group), so a probe keeps publishing while anything uses it. A project
-- that had tracks shown before these lists existed starts Spectrum and
-- Spectrogram from that.
function folder_overlay.view_key(panel)
    if panel == 'sgram' then return 'SgramTrackGUIDs' end
    if panel == 'wfall' then return 'WfallTrackGUIDs' end
    return 'SpecTrackGUIDs'
end

function folder_overlay.view_set(panel, no_seed)
    local key = folder_overlay.view_key(panel)
    local _, csv = reaper.GetProjExtState(0, 'TS_Visualizer_Modular', key)
    if csv == '' then
        -- Never set: Spectrum/Spectrogram start from what was already shown, the
        -- Waterfall starts empty. A read from another panel's check (no_seed)
        -- never creates it.
        if no_seed then return {}, {} end
        if panel == 'wfall' then
            reaper.SetProjExtState(0, 'TS_Visualizer_Modular', key, 'none')
            return {}, {}
        end
        local set, ordered = get_selected_track_guids()
        reaper.SetProjExtState(0, 'TS_Visualizer_Modular', key,
            (#ordered > 0) and table.concat(ordered, ',') or 'none')
        return set, ordered
    end
    local set, ordered = {}, {}
    for g in csv:gmatch('[^,]+') do
        if g ~= 'none' and not set[g] then set[g] = true; ordered[#ordered + 1] = g end
    end
    return set, ordered
end

function folder_overlay.view_save(panel, ordered)
    reaper.SetProjExtState(0, 'TS_Visualizer_Modular', folder_overlay.view_key(panel),
        (#ordered > 0) and table.concat(ordered, ',') or 'none')
end

function folder_overlay.view_toggle(panel, guid)
    local set, ordered = folder_overlay.view_set(panel)
    local sel_set, sel_ordered = get_selected_track_guids()
    if set[guid] then
        for j = #ordered, 1, -1 do
            if ordered[j] == guid then table.remove(ordered, j) end
        end
        folder_overlay.view_save(panel, ordered)
        local used_elsewhere = false
        for _, op in ipairs({ 'spec', 'sgram', 'wfall' }) do
            if op ~= panel and folder_overlay.view_set(op, true)[guid] then used_elsewhere = true end
        end
        local in_group = folder_overlay.get_group_members()[guid] ~= nil
        if sel_set[guid] and not used_elsewhere and not in_group then
            for j = #sel_ordered, 1, -1 do
                if sel_ordered[j] == guid then table.remove(sel_ordered, j) end
            end
            set_selected_track_guids(sel_ordered)
        end
    else
        ordered[#ordered + 1] = guid
        folder_overlay.view_save(panel, ordered)
        if not sel_set[guid] then
            sel_ordered[#sel_ordered + 1] = guid
            set_selected_track_guids(sel_ordered)
        end
    end
end

-- Armed-track band data filtered to one panel's own selection (nil if
-- that leaves nothing).
function folder_overlay.panel_groups(panel)
    if not next(folder_overlay.armed) then return nil end
    local groups = read_folder_overlay_bands()
    if not groups then return nil end
    local want = folder_overlay.view_set(panel)
    local out = {}
    for _, g in ipairs(groups) do
        if g.guid and want[g.guid] then out[#out + 1] = g end
    end
    return (#out > 0) and out or nil
end

-- The legend: drawn only while at least one track is actually armed (a
-- just-ticked track may not have claimed a slot yet). Small box, top right.
local function draw_spectrum_legend(dl, x, y, w, h, panel)
    if not next(folder_overlay.armed) then return end
    local want = panel and folder_overlay.view_set(panel) or nil

    local rows = {}
    for guid, e in pairs(folder_overlay.armed) do
      if (not want) or want[guid] then
        local name = '?'
        if reaper.ValidatePtr2(0, e.track, 'MediaTrack*') then
            local _, nm = reaper.GetSetMediaTrackInfo_String(e.track, 'P_NAME', '', false)
            if nm and nm ~= '' then name = nm end
        end
        rows[#rows + 1] = { name = name, r = e.r, g = e.g, b = e.b }
      end
    end
    if #rows == 0 then return end
    table.sort(rows, function(a, b) return a.name < b.name end)

    local max_tw = 0
    for _, row in ipairs(rows) do
        local tw = reaper.ImGui_CalcTextSize(ctx, row.name)
        if tw > max_tw then max_tw = tw end
    end
    local box_w = LEGEND_PAD * 2 + LEGEND_SWATCH + 6 + max_tw
    local box_h = LEGEND_PAD * 2 + #rows * LEGEND_ROW_H
    local bx = x + w - box_w - 8
    local by = y + 8

    reaper.ImGui_DrawList_AddRectFilled(dl, bx, by, bx + box_w, by + box_h, pack_rgba(0, 0, 0, 0.55), 3)
    reaper.ImGui_DrawList_AddRect(dl, bx, by, bx + box_w, by + box_h, COL_PANEL_BORDER, 3)

    for i, row in ipairs(rows) do
        local ry = by + LEGEND_PAD + (i - 1) * LEGEND_ROW_H
        local sw_y = ry + (LEGEND_ROW_H - LEGEND_SWATCH) / 2
        reaper.ImGui_DrawList_AddRectFilled(dl, bx + LEGEND_PAD, sw_y,
            bx + LEGEND_PAD + LEGEND_SWATCH, sw_y + LEGEND_SWATCH, pack_rgba(row.r, row.g, row.b, 1.0), 2)
        reaper.ImGui_DrawList_AddText(dl, bx + LEGEND_PAD + LEGEND_SWATCH + 6, ry + 1, COL_TEXT, row.name)
    end
end

-- LUFS feed-groups readout: a short tick across the M and S bars at each
-- group's level, in the group's colour. Nothing is drawn until a group has
-- data.
--
-- The bar geometry is repeated from draw_lufs_horizontal /
-- draw_lufs_vertical (this function has to sit below folder_overlay);
-- keep the two in step if either layout changes.
function folder_overlay.draw_readout(dl, x, y, w, h)
    local levels = folder_overlay.read_group_levels()
    if not levels or (not levels.A and not levels.B) then return end

    -- Group colours, distinct from the meter's own gradient and peak tick.
    local GROUP_COL = {
        A = pack_rgba(0.95, 0.55, 0.15, 1.0), -- warm orange
        B = pack_rgba(0.30, 0.75, 0.95, 1.0), -- cool cyan
    }

    local function tick_horizontal(bar_x, bar_y, bar_w, bar_h, val, col)
        if not val or val <= -100 then return end
        local tx = bar_x + bar_w * lufs_bar_t(val)
        reaper.ImGui_DrawList_AddLine(dl, tx, bar_y - 3, tx, bar_y + bar_h + 3, col, 2.0)
    end
    local function tick_vertical(bar_x, bar_y, bar_w, bar_h, val, col)
        if not val or val <= -100 then return end
        local ty = bar_y + bar_h - bar_h * lufs_bar_t(val)
        reaper.ImGui_DrawList_AddLine(dl, bar_x - 3, ty, bar_x + bar_w + 3, ty, col, 2.0)
    end

    if lufs_orientation == 'vertical' then
        local col_w = w / 3
        local bar_w = math.max(8, col_w * 0.42)
        local bar_top, bar_bot = y + h * 0.18, y + h * 0.82
        local bar_h = bar_bot - bar_top
        local m_cx, s_cx = x + col_w * 0.5, x + col_w * 1.5
        for _, grp in ipairs({ 'A', 'B' }) do
            local lv = levels[grp]
            if lv then
                tick_vertical(m_cx - bar_w * 0.5, bar_top, bar_w, bar_h, lv.m_db, GROUP_COL[grp])
                tick_vertical(s_cx - bar_w * 0.5, bar_top, bar_w, bar_h, lv.s_db, GROUP_COL[grp])
            end
        end
    else
        local bar_x, bar_w, bar_h = x + 14, math.max(10, w - 28), 7
        local m_y, s_y = y + h * 0.24, y + h * 0.59
        for _, grp in ipairs({ 'A', 'B' }) do
            local lv = levels[grp]
            if lv then
                tick_horizontal(bar_x, m_y, bar_w, bar_h, lv.m_db, GROUP_COL[grp])
                tick_horizontal(bar_x, s_y, bar_w, bar_h, lv.s_db, GROUP_COL[grp])
            end
        end
    end
end

----------------------------------------------------------
-- Palette engine, as TS_Visualizer.lua's build_palette() /
-- sync_and_build_palette() plus the Hue/Tint/Sync/Follow part of its
-- Initialize_System(). This window computes the palette itself every frame
-- from the shared gmem/ExtState inputs, so theming works without the docked
-- window open (the Editor only writes Hue/Tint; the docked window is what
-- turns them into colours). Both computing it at once is harmless.
----------------------------------------------------------
folder_overlay.role_names = { 'bg', 'grid', 'text', 'zero', 'mid', 'peak', 'frez' }
folder_overlay.role_palette = {
    { mem = 1000, role = 'tint',  dh =   -9.0, sat = 0.130, lum = 0.090, alpha = 1.00 },
    { mem = 1010, role = 'tint',  dh =   -6.3, sat = 0.126, lum = 0.171, alpha = 1.00 },
    { mem = 1020, role = 'tint',  dh =   -9.0, sat = 0.083, lum = 0.576, alpha = 1.00 },
    { mem = 1030, role = 'tint',  dh =  -15.9, sat = 0.531, lum = 0.384, alpha = 0.10 },
    { mem = 1040, role = 'solid', dh =  -16.4, sat = 0.526, lum = 0.545, alpha = 0.80 },
    { mem = 1050, role = 'solid', dh = -175.1, sat = 0.755, lum = 0.631, alpha = 1.00 },
    { mem = 1060, role = 'tint',  dh =   -9.0, sat = 0.078, lum = 0.451, alpha = 1.00 },
}

-- As TS_Visualizer.lua's hsl_to_rgb().
function folder_overlay.hsl_to_rgb(h, s, l)
    h = (h % 360) / 360
    s = math.max(0, math.min(1, s))
    l = math.max(0, math.min(1, l))
    local function hue2(p, q, t)
        if t < 0 then t = t + 1 elseif t > 1 then t = t - 1 end
        if t < 1 / 6 then return p + (q - p) * 6 * t end
        if t < 1 / 2 then return q end
        if t < 2 / 3 then return p + (q - p) * (2 / 3 - t) * 6 end
        return p
    end
    if s == 0 then return l, l, l end
    local q = (l < 0.5) and (l * (1 + s)) or (l + s - l * s)
    local p = 2 * l - q
    return hue2(p, q, h + 1 / 3), hue2(p, q, h), hue2(p, q, h - 1 / 3)
end

-- As build_palette(): only writes a role whose follow flag (gmem 1510+i)
-- is on, so a swatch picked by hand stays put.
function folder_overlay.build_palette(base_hue, tint)
    for i, e in ipairs(folder_overlay.role_palette) do
        if reaper.gmem_read(1510 + i) ~= 0 then
            local sat = (e.role == 'tint') and (e.sat * tint) or e.sat
            local r, g, b = folder_overlay.hsl_to_rgb(base_hue + e.dh, sat, e.lum)
            reaper.gmem_write(e.mem,     r)
            reaper.gmem_write(e.mem + 1, g)
            reaper.gmem_write(e.mem + 2, b)
            reaper.gmem_write(e.mem + 3, e.alpha)
        end
    end
end

-- As pal_read(): the shared TS_Palette section, falling back to
-- ChannelView's own section.
function folder_overlay.pal_read(k)
    local v = reaper.GetExtState('TS_Palette', k)
    if v == '' then v = reaper.GetExtState('TS_ChannelView', k) end
    return v ~= '' and v or nil
end

-- As sync_and_build_palette(): hue/tint from the shared palette when Sync
-- is on, else the manual gmem 1470/1480, rebuilt every frame (a follow flag
-- can change while hue/tint don't).
function folder_overlay.sync_and_build_palette()
    local base_hue, tint
    if reaper.gmem_read(1490) ~= 0 and folder_overlay.pal_read('base_hue') then
        base_hue = tonumber(folder_overlay.pal_read('base_hue')) or reaper.gmem_read(1470)
        tint     = tonumber(folder_overlay.pal_read('tint')) or reaper.gmem_read(1480)
        reaper.gmem_write(1470, base_hue)
        reaper.gmem_write(1480, tint)
    else
        base_hue = reaper.gmem_read(1470)
        tint     = reaper.gmem_read(1480)
    end
    folder_overlay.build_palette(base_hue, tint)
end

-- Run once at startup: reloads Hue/Tint/Sync/Follow flags from the shared
-- 'TS_Visualizer' ExtState keys (as Initialize_System() and the Editor do),
-- or seeds the defaults (Hue 219, Tint 1.0, Sync on, all swatches
-- following). gmem doesn't survive a REAPER restart, so without this the
-- theme would be blank whenever this window is the first to run.
function folder_overlay.palette_bootstrap()
    -- Fresh REAPER process (gmem 1003 still 0): gain/zoom for Gonio, Symbiote,
    -- Scope, Spectrum (and Spectrogram, unused) start at 0.5, as the docked
    -- window's init_default_colors() does -- at 0 the Gonio and Scope draw
    -- nothing visible. Checked before the palette reload below, which makes
    -- gmem 1003 nonzero.
    if reaper.gmem_read(1003) == 0 then
        reaper.gmem_write(2, 0.5)
        reaper.gmem_write(6, 0.5)
        reaper.gmem_write(7, 0.5)
        reaper.gmem_write(8, 0.5)
        reaper.gmem_write(9, 0.5)
    end
    for i, name in ipairs(folder_overlay.role_names) do
        local key = 'FollowHue_' .. name
        if reaper.HasExtState('TS_Visualizer', key) then
            reaper.gmem_write(1510 + i, tonumber(reaper.GetExtState('TS_Visualizer', key)))
        else
            reaper.gmem_write(1510 + i, 1)
        end
    end
    -- Hand-picked swatch colours (roles not following hue/tint): the Editor
    -- saves them as 'MEM_<addr>' keys; reload the seven roles' RGBA (1000-1063)
    -- so an unfollowed swatch isn't transparent black on a fresh start.
    for i = 1000, 1063 do
        local key = 'MEM_' .. i
        if reaper.HasExtState('TS_Visualizer', key) then
            reaper.gmem_write(i, tonumber(reaper.GetExtState('TS_Visualizer', key)))
        end
    end
    if reaper.HasExtState('TS_Visualizer', 'BaseHue') then
        reaper.gmem_write(1470, tonumber(reaper.GetExtState('TS_Visualizer', 'BaseHue')))
    else
        reaper.gmem_write(1470, 219)
    end
    if reaper.HasExtState('TS_Visualizer', 'Tint') then
        reaper.gmem_write(1480, tonumber(reaper.GetExtState('TS_Visualizer', 'Tint')))
    else
        reaper.gmem_write(1480, 1.0)
    end
    if reaper.HasExtState('TS_Visualizer', 'SyncChannelView') then
        reaper.gmem_write(1490, tonumber(reaper.GetExtState('TS_Visualizer', 'SyncChannelView')))
    else
        reaper.gmem_write(1490, 1)
    end
    folder_overlay.sync_and_build_palette()
end
folder_overlay.palette_bootstrap()

-- Correlation: a scrolling line of the shared stereo correlation
-- (folder_overlay.stereo_values), -1..+1.
function folder_overlay.draw_correlation_real(dl, sx, sy, w, h, body_hovered, body_active)
    local CORR_HISTORY_SEC = 8.0
    local CORR_PUSH_INTERVAL = 0.03

    local now = reaper.time_precise()
    local smooth = folder_overlay.stereo_values().corr
    folder_overlay.corr_history = folder_overlay.corr_history or {}
    local hist = folder_overlay.corr_history

    -- Holding the tile (which is also how it's dragged) freezes it.
    local is_frozen = body_active
    if not is_frozen then
        local last = hist[#hist]
        if not last or (now - last.t) >= CORR_PUSH_INTERVAL then
            hist[#hist + 1] = {t = now, v = smooth}
        end
        while hist[1] and (now - hist[1].t) > (CORR_HISTORY_SEC + 1.0) do
            table.remove(hist, 1)
        end
    end

    -- Background: green for +1..0, red for 0..-1.
    local mid_y = sy + h * 0.5
    reaper.ImGui_DrawList_AddRectFilled(dl, sx, sy, sx + w, mid_y, pack_rgba(0.10, 0.55, 0.30, 0.14))
    reaper.ImGui_DrawList_AddRectFilled(dl, sx, mid_y, sx + w, sy + h, pack_rgba(0.75, 0.20, 0.20, 0.14))

    local line_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], LINE_COL[4])
    reaper.ImGui_DrawList_AddLine(dl, sx, mid_y, sx + w, mid_y, line_col, 1.0)
    center_text(dl, sx + 14, sy + 4, '+1', line_col)
    center_text(dl, sx + 14, sy + h - 16, '-1', line_col)

    -- Newest value at the right edge; scrolls in real time, not per redraw.
    local trace_col = pack_rgba(DOT2[1], DOT2[2], DOT2[3], 1.0)
    local prev_x, prev_y = nil, nil
    for i = 1, #hist do
        local pt = hist[i]
        local age = now - pt.t
        if age <= CORR_HISTORY_SEC then
            local px = sx + w - (age / CORR_HISTORY_SEC) * w
            local py = mid_y - pt.v * (h * 0.5)
            if prev_x then
                reaper.ImGui_DrawList_AddLine(dl, prev_x, prev_y, px, py, trace_col, 1.5)
            end
            prev_x, prev_y = px, py
        end
    end

    if is_frozen then
        center_text(dl, sx + w - 30, sy + 5, 'FREEZE', pack_rgba(227/255, 219/255, 142/255, 1.0))
    end

    reaper.ImGui_DrawList_AddText(dl, sx + 6, sy + h - 18, COL_TEXT, ('%+.2f'):format(smooth))
end

-- Loudness History: momentary (gmem 20) and short-term (gmem 21) LUFS over
-- time, with the loudness target line and red marks where momentary goes
-- over it. The wheel sets the window (folder_overlay.lh_window_sec).
function folder_overlay.draw_loudness_history_real(dl, sx, sy, w, h, body_hovered, body_active)
    local LH_HISTORY_SEC = folder_overlay.lh_window_sec() -- wheel-zoomable
    -- History is always kept for the longest window, so zooming out shows
    -- what was already recorded.
    local LH_KEEP_SEC = 600
    local LH_PUSH_INTERVAL = 0.1
    local LH_Y_MIN, LH_Y_MAX = -40, 0
    local LH_GRID_DB = {0, -10, -20, -30, -40}

    local now = reaper.time_precise()
    local mom = reaper.gmem_read(20)
    local short = reaper.gmem_read(21)
    local loud_idx = math.floor(reaper.gmem_read(25) + 0.5)
    local target = (loud_idx > 0) and LOUDNESS_TARGETS[loud_idx] or nil

    folder_overlay.lh_history = folder_overlay.lh_history or {}
    local hist = folder_overlay.lh_history

    local is_frozen = body_active
    if not is_frozen then
        local last = hist[#hist]
        if not last or (now - last.t) >= LH_PUSH_INTERVAL then
            hist[#hist + 1] = {
                t = now, mom = mom, short = short,
                over = (target ~= nil and mom > target) or false,
            }
        end
        while hist[1] and (now - hist[1].t) > (LH_KEEP_SEC + 1.0) do
            table.remove(hist, 1)
        end
    end

    local function y_of(val)
        local c = math.max(LH_Y_MIN, math.min(LH_Y_MAX, val))
        return sy + h - ((c - LH_Y_MIN) / (LH_Y_MAX - LH_Y_MIN)) * h
    end
    local function x_of(age)
        return sx + w - (age / LH_HISTORY_SEC) * w
    end

    local line_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], LINE_COL[4])
    -- dB scale: gridlines every 10 dB with labels at the left.
    local grid_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.25)
    for _, db in ipairs(LH_GRID_DB) do
        local gy = y_of(db)
        reaper.ImGui_DrawList_AddLine(dl, sx, gy, sx + w, gy, grid_col, 1.0)
        local label_y = (db == 0) and (gy + 2) or (gy - 12)
        reaper.ImGui_DrawList_AddText(dl, sx + 4, label_y, line_col, tostring(db))
    end

    if target then
        local ty = y_of(target)
        reaper.ImGui_DrawList_AddLine(dl, sx, ty, sx + w, ty, pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.5), 1.0)
        reaper.ImGui_DrawList_AddText(dl, sx + w - 54, ty - 14, line_col, ('%.0f target'):format(target))
    end

    local short_col = pack_rgba(DOT1[1], DOT1[2], DOT1[3], 1.0)
    local mom_col = pack_rgba(DOT2[1], DOT2[2], DOT2[3], 1.0)
    local over_col = pack_rgba(1, 0, 0, 1)

    local prev_x, prev_sy, prev_my = nil, nil, nil
    local nh = #hist
    for i = 1, nh do
        local pt = hist[i]
        local age = now - pt.t
        if age <= LH_HISTORY_SEC then
            local px = x_of(age)
            -- Long windows hold thousands of points: skip ones that would
            -- land within the same pixel (overs are always drawn).
            if (not prev_x) or (px - prev_x) >= 1.0 or pt.over or i == nh then
                local psy = y_of(pt.short)
                local pmy = y_of(pt.mom)
                if prev_x then
                    reaper.ImGui_DrawList_AddLine(dl, prev_x, prev_sy, px, psy, short_col, 1.0)
                    reaper.ImGui_DrawList_AddLine(dl, prev_x, prev_my, px, pmy, mom_col, 1.3)
                end
                if pt.over then
                    reaper.ImGui_DrawList_AddRectFilled(dl, px - 1, pmy - 1, px + 1, pmy + 1, over_col)
                end
                prev_x, prev_sy, prev_my = px, psy, pmy
            end
        end
    end

    if not is_frozen then
        local win_txt = (LH_HISTORY_SEC >= 60) and ('last %.1f min'):format(LH_HISTORY_SEC / 60)
            or ('last %ds'):format(math.floor(LH_HISTORY_SEC + 0.5))
        local wtw = reaper.ImGui_CalcTextSize(ctx, win_txt)
        reaper.ImGui_DrawList_AddText(dl, sx + w - wtw - 6, sy + 4, COL_TEXT_DIM, win_txt)
    end

    if is_frozen then
        center_text(dl, sx + w - 30, sy + 5, 'FREEZE', pack_rgba(227/255, 219/255, 142/255, 1.0))
    end

    -- Current values bottom right (the scale owns the left edge).
    local ms_text = ('M %.1f  S %.1f'):format(mom, short)
    local ms_tw = reaper.ImGui_CalcTextSize(ctx, ms_text)
    reaper.ImGui_DrawList_AddText(dl, sx + w - ms_tw - 6, sy + h - 18, COL_TEXT, ms_text)
end

-- Numbers: a 2x2 tile, each cell showing a stat picked in the options
-- popover (LUFS-I, True Peak, Momentary, Short-term, Correlation). State
-- on folder_overlay.
function folder_overlay.draw_numbers_real(dl, sx, sy, w, h, body_hovered, body_active)
    if not folder_overlay.NUMBERS_STATS then
        -- Colours match the rest of the window: Momentary/Short-term as Loudness
        -- History draws them, Correlation as the Gonio bar (red below 0), LUFS-I
        -- the peak colour, True Peak neutral until within 1 dB of full scale, then
        -- red.
        folder_overlay.NUMBERS_STATS = {
            { label = 'LUFS-I',      read = function() return reaper.gmem_read(27) end,
              color = function() return pack_rgba(DOT3[1], DOT3[2], DOT3[3], 1.0) end },
            { label = 'True Peak',   read = function() return reaper.gmem_read(28) end,
              color = function(v) return (v >= -1.0) and pack_rgba(1, 0, 0, 1) or COL_TEXT end },
            { label = 'Momentary',   read = function() return reaper.gmem_read(20) end,
              color = function() return pack_rgba(DOT2[1], DOT2[2], DOT2[3], 1.0) end },
            { label = 'Short-term',  read = function() return reaper.gmem_read(21) end,
              color = function() return pack_rgba(DOT1[1], DOT1[2], DOT1[3], 1.0) end },
            { label = 'Correlation', read = function()
                return folder_overlay.stereo_values().corr
            end,
              color = function(v) return (v >= 0) and pack_rgba(DOT2[1], DOT2[2], DOT2[3], 1.0) or pack_rgba(1, 0, 0, 1) end },
        }
    end
    if not folder_overlay.numbers_cells then
        folder_overlay.numbers_cells = { 1, 2, 5, 3 } -- LUFS-I, True Peak, Correlation, Momentary
        for i = 1, 4 do
            local saved = tonumber(reaper.GetExtState(EXT_SECTION, 'NumbersCell' .. i))
            if saved then folder_overlay.numbers_cells[i] = saved end
        end
    end

    local stats = folder_overlay.NUMBERS_STATS
    local half_w, half_h = w * 0.5, h * 0.5
    local line_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.4)
    reaper.ImGui_DrawList_AddLine(dl, sx + half_w, sy, sx + half_w, sy + h, line_col, 1.0)
    reaper.ImGui_DrawList_AddLine(dl, sx, sy + half_h, sx + w, sy + half_h, line_col, 1.0)

    -- Text scales with the cell (clamped), pushed per cell.
    local value_fsize = math.max(13, math.min(44, half_h * 0.34))
    local label_fsize = math.max(10, math.min(16, half_h * 0.13))
    local block_gap = 4

    for cell_i = 1, 4 do
        local row, col = math.floor((cell_i - 1) / 2), (cell_i - 1) % 2
        local cx = sx + col * half_w + half_w * 0.5
        local cy = sy + row * half_h + half_h * 0.5
        local stat = stats[folder_overlay.numbers_cells[cell_i]] or stats[1]
        local val = stat.read()
        local text = (stat.label == 'Correlation') and ('%+.2f'):format(val) or ('%.1f'):format(val)
        local val_col = stat.color and stat.color(val) or COL_TEXT

        local block_h = value_fsize + block_gap + label_fsize
        local value_y = cy - block_h * 0.5
        local label_y = value_y + value_fsize + block_gap

        reaper.ImGui_PushFont(ctx, font_ui, value_fsize)
        local vtw = reaper.ImGui_CalcTextSize(ctx, text)
        reaper.ImGui_DrawList_AddText(dl, cx - vtw * 0.5, value_y, val_col, text)
        reaper.ImGui_PopFont(ctx)

        reaper.ImGui_PushFont(ctx, font_ui, label_fsize)
        local ltw = reaper.ImGui_CalcTextSize(ctx, stat.label)
        reaper.ImGui_DrawList_AddText(dl, cx - ltw * 0.5, label_y, COL_TEXT_DIM, stat.label)
        reaper.ImGui_PopFont(ctx)
    end
end

-- Width / Balance: bars from the shared stereo averages
-- (folder_overlay.stereo_values):
--   balance = (R energy - L energy) / (R + L energy), -1..+1
--   width   = side energy / (mid + side energy), 0 (mono) .. 1
-- A single hard-panned source reads 50% width.
function folder_overlay.draw_width_balance_real(dl, sx, sy, w, h, body_hovered, body_active)
    local is_frozen = body_active
    -- Holding the tile freezes the display.
    if not is_frozen or not folder_overlay.wb_hold then
        folder_overlay.wb_hold = folder_overlay.stereo_values()
    end
    local balance = folder_overlay.wb_hold.balance
    local width = folder_overlay.wb_hold.width

    local line_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 1.0)
    local dim_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.5)
    local fill_col = pack_rgba(DOT2[1], DOT2[2], DOT2[3], 1.0)

    local bar_x, bar_w, bar_h = sx + 14, math.max(10, w - 28), 10

    -- Balance: bipolar bar, fills from center toward the dominant side.
    center_text(dl, sx + w * 0.5, sy + h * 0.06, 'BALANCE', COL_TEXT_DIM)
    local bal_y = sy + h * 0.22
    reaper.ImGui_DrawList_AddRectFilled(dl, bar_x, bal_y, bar_x + bar_w, bal_y + bar_h, COL_PANEL_BORDER, 2)
    local bal_cx = bar_x + bar_w * 0.5
    local bal_px = bar_x + bar_w * ((balance + 1) * 0.5)
    if bal_px >= bal_cx then
        reaper.ImGui_DrawList_AddRectFilled(dl, bal_cx, bal_y, bal_px, bal_y + bar_h, fill_col, 2)
    else
        reaper.ImGui_DrawList_AddRectFilled(dl, bal_px, bal_y, bal_cx, bal_y + bar_h, fill_col, 2)
    end
    reaper.ImGui_DrawList_AddLine(dl, bal_cx, bal_y - 2, bal_cx, bal_y + bar_h + 2, dim_col, 1.0)
    reaper.ImGui_DrawList_AddText(dl, bar_x - 2, bal_y + bar_h + 4, COL_TEXT_DIM, 'L')
    local r_tw = reaper.ImGui_CalcTextSize(ctx, 'R')
    reaper.ImGui_DrawList_AddText(dl, bar_x + bar_w - r_tw + 2, bal_y + bar_h + 4, COL_TEXT_DIM, 'R')
    center_text(dl, sx + w * 0.5, bal_y + bar_h + 4, ('%+.0f%%'):format(balance * 100), COL_TEXT)

    -- Width: plain 0..1 bar, mono (left, empty) .. wide (right, full).
    center_text(dl, sx + w * 0.5, sy + h * 0.56, 'WIDTH', COL_TEXT_DIM)
    local wid_y = sy + h * 0.72
    reaper.ImGui_DrawList_AddRectFilled(dl, bar_x, wid_y, bar_x + bar_w, wid_y + bar_h, COL_PANEL_BORDER, 2)
    if width > 0.001 then
        reaper.ImGui_DrawList_AddRectFilled(dl, bar_x, wid_y, bar_x + bar_w * width, wid_y + bar_h, fill_col, 2)
    end
    reaper.ImGui_DrawList_AddText(dl, bar_x - 2, wid_y + bar_h + 4, COL_TEXT_DIM, 'MONO')
    local wide_tw = reaper.ImGui_CalcTextSize(ctx, 'WIDE')
    reaper.ImGui_DrawList_AddText(dl, bar_x + bar_w - wide_tw + 2, wid_y + bar_h + 4, COL_TEXT_DIM, 'WIDE')
    center_text(dl, sx + w * 0.5, wid_y + bar_h + 4, ('%.0f%%'):format(width * 100), COL_TEXT)

    if is_frozen then
        center_text(dl, sx + w - 30, sy + 5, 'FREEZE', pack_rgba(227/255, 219/255, 142/255, 1.0))
    end
end

-- Shared Profile system: named reference presets built from master
-- captures and/or analysed audio files, averaged in the power domain, with
-- tolerance = the dB spread across sources. One popover
-- (folder_overlay.draw_profile_popover) serves Spectrum, Dynamics and
-- Reference, so there is one setting.
function folder_overlay.profile_init()
    if folder_overlay.profile_inited then return end
    folder_overlay.profile_inited = true

    local hz_min, hz_max, n = 20, 20000, 24
    local bands = {}
    local log_min, log_max = math.log(hz_min), math.log(hz_max)
    for i = 1, n do
        local t = (i - 1) / (n - 1)
        bands[i] = math.exp(log_min + (log_max - log_min) * t)
    end
    folder_overlay.PROFILE_BANDS_HZ = bands

    folder_overlay.profiles = {}       -- name -> {target_db={...}, tol_db={...}}
    folder_overlay.profile_order = {}  -- preset names, in save order
    folder_overlay.profile_staged = {} -- {label=.., band_db=.. or nil if unanalysed}
    folder_overlay.profile_active = nil
    folder_overlay.profile_capturing = false

    local names_csv = reaper.GetExtState(EXT_SECTION, 'ProfilePresetNames')
    if names_csv ~= '' then
        for name in names_csv:gmatch('[^|]+') do
            local enc = reaper.GetExtState(EXT_SECTION, 'Profile_' .. name)
            if enc ~= '' then
                local target_db, tol_db = {}, {}
                local i = 0
                for pair in enc:gmatch('[^,]+') do
                    i = i + 1
                    local t, tol = pair:match('([^:]+):([^:]+)')
                    target_db[i] = tonumber(t) or 0
                    tol_db[i] = tonumber(tol) or 0
                end
                if i == n then
                    folder_overlay.profiles[name] = { target_db = target_db, tol_db = tol_db }
                    folder_overlay.profile_order[#folder_overlay.profile_order + 1] = name
                    local denc = reaper.GetExtState(EXT_SECTION, 'ProfileDyn_' .. name)
                    if denc ~= '' then
                        local d = {}
                        for v in denc:gmatch('[^,]+') do d[#d + 1] = tonumber(v) end
                        if #d == 6 then folder_overlay.profiles[name].dyn = d end
                    end
                end
            end
        end
    end
    local active = reaper.GetExtState(EXT_SECTION, 'ProfileActive')
    if active ~= '' and folder_overlay.profiles[active] then
        folder_overlay.profile_active = active
    end
    -- Loaded here, not only when the popover opens, so a saved "Ticked staged
    -- sources" choice applies from startup.
    if folder_overlay.profile_compare_mode == nil then
        local m = reaper.GetExtState(EXT_SECTION, 'ProfileCompareMode')
        folder_overlay.profile_compare_mode = (m == 'staged') and 'staged' or 'preset'
    end
    folder_overlay.profile_staged_load()
    folder_overlay.profile_queue_restore()
end

-- A preset's target/tolerance dB at any Hz: linear in log-Hz between the
-- two nearest points of the fixed PROFILE_BANDS_HZ grid.
function folder_overlay.profile_value_at(preset, hz)
    local bands = folder_overlay.PROFILE_BANDS_HZ
    local n = #bands
    if hz <= bands[1] then return preset.target_db[1], preset.tol_db[1] end
    if hz >= bands[n] then return preset.target_db[n], preset.tol_db[n] end
    local log_hz = math.log(hz)
    for i = 1, n - 1 do
        if hz <= bands[i + 1] then
            local la, lb = math.log(bands[i]), math.log(bands[i + 1])
            local f = (lb > la) and (log_hz - la) / (lb - la) or 0
            local td = preset.target_db[i] + (preset.target_db[i + 1] - preset.target_db[i]) * f
            local tl = preset.tol_db[i] + (preset.tol_db[i + 1] - preset.tol_db[i]) * f
            return td, tl
        end
    end
    return preset.target_db[n], preset.tol_db[n]
end

-- ===== Shared measurement helpers =====
-- Both sides of a comparison -- a loaded file and the live master -- are
-- measured the same way: mean FFT power over every bin inside each of the
-- 24 bands (edges at the geometric midpoints between centres), on the
-- master display's raw-magnitude scale (TS_Visualizer.jsfx: 4096-point
-- symmetric Hamming, mono (L+R)/2, raw |X| at gmem 300000+k). Band-mean
-- power scales as N * mean(window^2) for tones and noise alike, so one
-- constant maps any frame length and window onto it.

-- Bin range [kl, kh] (0-based FFT bin indices) per band, N-point FFT.
function folder_overlay.profile_band_bins(N, sr)
    local bands = folder_overlay.PROFILE_BANDS_HZ
    local nb = #bands
    local half = math.floor(N / 2)
    local ratio = bands[2] / bands[1]
    local kl, kh = {}, {}
    for b = 1, nb do
        local lo = (b == 1) and (bands[1] / math.sqrt(ratio)) or math.sqrt(bands[b - 1] * bands[b])
        local hi = (b == nb) and (bands[nb] * math.sqrt(ratio)) or math.sqrt(bands[b] * bands[b + 1])
        local a = math.max(1, math.ceil(lo * N / sr))
        local z = math.min(half - 1, math.floor(hi * N / sr))
        if a > z then
            local c = math.floor(bands[b] * N / sr + 0.5)
            c = math.max(1, math.min(half - 1, c))
            a, z = c, c
        end
        kl[b], kh[b] = a, z
    end
    return kl, kh
end

-- mean(window^2) of the master's own analysis window, computed once.
function folder_overlay.master_win_ms()
    if not folder_overlay.master_win_ms_val then
        local Nm, acc = 4096, 0
        for j = 0, Nm - 1 do
            local v = 0.54 - 0.46 * math.cos(2 * math.pi * j / (Nm - 1))
            acc = acc + v * v
        end
        folder_overlay.master_win_ms_val = acc / Nm
    end
    return folder_overlay.master_win_ms_val
end

-- Light 1-2-1 smoothing across neighbouring bands (dB), for display.
-- Returns a new table.
function folder_overlay.profile_smooth_arr(a)
    local n = #a
    if n < 3 then return a end
    local out = {}
    out[1] = (2 * a[1] + a[2]) / 3
    for i = 2, n - 1 do out[i] = (a[i - 1] + 2 * a[i] + a[i + 1]) / 4 end
    out[n] = (a[n - 1] + 2 * a[n]) / 3
    return out
end

function folder_overlay.profile_smoothed(preset)
    if not preset then return nil end
    return { target_db = folder_overlay.profile_smooth_arr(preset.target_db),
             tol_db = folder_overlay.profile_smooth_arr(preset.tol_db), dyn = preset.dyn }
end

-- q-quantile of an unsorted list (copies, then sorts).
function folder_overlay.quantile(vals, q)
    local n = #vals
    if n == 0 then return nil end
    local t = {}
    for i = 1, n do t[i] = vals[i] end
    table.sort(t)
    return t[math.floor(q * (n - 1)) + 1]
end

-- Dynamics reference stats: {S p10, S p50, S p90, PSR p10, PSR p50, PSR p90}.
function folder_overlay.dyn_from_lists(s_vals, psr_vals)
    if not s_vals or #s_vals == 0 or not psr_vals or #psr_vals ~= #s_vals then return nil end
    local q = folder_overlay.quantile
    return { q(s_vals, 0.1), q(s_vals, 0.5), q(s_vals, 0.9),
             q(psr_vals, 0.1), q(psr_vals, 0.5), q(psr_vals, 0.9) }
end

-- |H(f)|^2 of the ITU-R BS.1770 K-weighting (high shelf, then RLB
-- high-pass), derived for sample rate sr from the analog prototypes
-- (pyloudnorm's formulas), at every bin 1..N/2-1. Short-term readings land
-- within about 0.15 LU of ffmpeg's ebur128.
function folder_overlay.kweight_mag2_table(N, sr)
    local function coeffs(shelf, G, Q, fc)
        local A = 10 ^ (G / 40)
        local w0 = 2 * math.pi * fc / sr
        local alpha = math.sin(w0) / (2 * Q)
        local c = math.cos(w0)
        local b0, b1, b2, a0, a1, a2
        if shelf then
            local sA = math.sqrt(A)
            b0 = A * ((A + 1) + (A - 1) * c + 2 * sA * alpha)
            b1 = -2 * A * ((A - 1) + (A + 1) * c)
            b2 = A * ((A + 1) + (A - 1) * c - 2 * sA * alpha)
            a0 = (A + 1) - (A - 1) * c + 2 * sA * alpha
            a1 = 2 * ((A - 1) - (A + 1) * c)
            a2 = (A + 1) - (A - 1) * c - 2 * sA * alpha
        else
            b0 = (1 + c) / 2; b1 = -(1 + c); b2 = (1 + c) / 2
            a0 = 1 + alpha; a1 = -2 * c; a2 = 1 - alpha
        end
        return b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    end
    local function mag2(b0, b1, b2, a1, a2, w)
        local c1, s1 = math.cos(w), -math.sin(w)
        local c2, s2 = math.cos(2 * w), -math.sin(2 * w)
        local nr, ni = b0 + b1 * c1 + b2 * c2, b1 * s1 + b2 * s2
        local dr, di = 1 + a1 * c1 + a2 * c2, a1 * s1 + a2 * s2
        return (nr * nr + ni * ni) / (dr * dr + di * di)
    end
    local s0, s1c, s2c, sa1, sa2 = coeffs(true, 3.999843853973347, 0.7071752369554196, 1681.974450955533)
    local h0, h1, h2, ha1, ha2 = coeffs(false, 0, 0.5003270373253953, 38.13547087613982)
    local t = {}
    for k = 1, math.floor(N / 2) - 1 do
        local w = 2 * math.pi * k / N
        t[k] = mag2(s0, s1c, s2c, sa1, sa2, w) * mag2(h0, h1, h2, ha1, ha2, w)
    end
    return t
end

-- Smooth (Catmull-Rom in log-Hz) version of profile_value_at, so the
-- reference reads as a curve rather than straight segments. Clamped to
-- the band grid's 20Hz-20kHz; callers decide whether to draw outside it.
function folder_overlay.profile_value_smooth(preset, hz)
    local bands = folder_overlay.PROFILE_BANDS_HZ
    local n = #bands
    if hz <= bands[1] then return preset.target_db[1], preset.tol_db[1] end
    if hz >= bands[n] then return preset.target_db[n], preset.tol_db[n] end
    local j = n - 1
    for i = 1, n - 1 do
        if hz <= bands[i + 1] then j = i; break end
    end
    local la, lb = math.log(bands[j]), math.log(bands[j + 1])
    local t = (lb > la) and (math.log(hz) - la) / (lb - la) or 0
    local t2, t3 = t * t, t * t * t
    local function cr(a)
        local p0, p1, p2, p3 = a[math.max(1, j - 1)], a[j], a[j + 1], a[math.min(n, j + 2)]
        return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
            + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
    end
    return cr(preset.target_db), cr(preset.tol_db)
end

function folder_overlay.profile_start_capture()
    folder_overlay.profile_init()
    folder_overlay.profile_capturing = true
    folder_overlay.profile_capture_start = reaper.time_precise()
    folder_overlay.profile_capture_sum = {}
    folder_overlay.profile_capture_n = 0
    folder_overlay.profile_capture_s = {}
    folder_overlay.profile_capture_psr = {}
end

function folder_overlay.profile_stop_capture()
    if not folder_overlay.profile_capturing then return end
    folder_overlay.profile_capturing = false
    local n = folder_overlay.profile_capture_n or 0
    if n > 0 then
        local band_db = {}
        for i = 1, #folder_overlay.PROFILE_BANDS_HZ do
            band_db[i] = 10 * math.log((folder_overlay.profile_capture_sum[i] or 0) / n + 1e-20, 10)
        end
        folder_overlay.profile_staged[#folder_overlay.profile_staged + 1] =
            { label = ('Master capture %d'):format(#folder_overlay.profile_staged + 1), band_db = band_db,
              dyn = folder_overlay.dyn_from_lists(folder_overlay.profile_capture_s, folder_overlay.profile_capture_psr),
              selected = true }
        folder_overlay.profile_staged_save()
    end
    folder_overlay.profile_capture_sum = nil
    folder_overlay.profile_capture_n = nil
    folder_overlay.profile_capture_s = nil
    folder_overlay.profile_capture_psr = nil
end

-- Live master band reading, once per frame from loop(). Used by Reference,
-- Spectrum's reference overlay, the Spectrogram strip and "Capture from
-- master". Advances only while playing/recording, so stopping holds the
-- last reading. Response (Reference's popover): Fast (~0.5s), Slow (~3s,
-- default) or Integrate (power average since playback started).
function folder_overlay.ref_track()
    folder_overlay.profile_init()
    if folder_overlay.ref_response == nil then
        local r = reaper.GetExtState(EXT_SECTION, 'RefResponse')
        if r ~= 'fast' and r ~= 'integrate' then r = 'slow' end
        folder_overlay.ref_response = r
    end
    local now = reaper.time_precise()
    local dt = now - (folder_overlay.ref_last_t or now)
    if dt < 0 then dt = 0 end
    if dt > 0.5 then dt = 0.5 end
    folder_overlay.ref_last_t = now

    local playing = (reaper.GetPlayState() & 5) ~= 0
    if playing and not folder_overlay.ref_was_playing then
        folder_overlay.ref_int_sum, folder_overlay.ref_int_n = nil, 0
    end
    folder_overlay.ref_was_playing = playing
    if not playing then return end

    local srate = reaper.gmem_read(1)
    if not srate or srate <= 0 then srate = 48000 end
    if folder_overlay.ref_bins_sr ~= srate then
        folder_overlay.ref_kl, folder_overlay.ref_kh = folder_overlay.profile_band_bins(4096, srate)
        folder_overlay.ref_bins_sr = srate
    end
    local kl, kh = folder_overlay.ref_kl, folder_overlay.ref_kh
    local nb = #kl
    local bp = {}
    local any = false
    for b = 1, nb do
        local acc = 0
        for k = kl[b], kh[b] do
            local m = reaper.gmem_read(300000 + k)
            acc = acc + m * m
        end
        bp[b] = acc / (kh[b] - kl[b] + 1)
        if bp[b] > 1e-12 then any = true end
    end
    if not any then return end

    local tau = (folder_overlay.ref_response == 'fast') and 0.5 or 3.0
    local alpha = 1 - math.exp(-dt / tau)
    local ema = folder_overlay.ref_ema
    if not ema or #ema ~= nb then
        ema = {}
        for b = 1, nb do ema[b] = bp[b] end
        folder_overlay.ref_ema = ema
    else
        for b = 1, nb do ema[b] = ema[b] + (bp[b] - ema[b]) * alpha end
    end
    local isum = folder_overlay.ref_int_sum
    if not isum then
        isum = {}
        for b = 1, nb do isum[b] = 0 end
        folder_overlay.ref_int_sum = isum
        folder_overlay.ref_int_n = 0
    end
    for b = 1, nb do isum[b] = isum[b] + bp[b] end
    folder_overlay.ref_int_n = (folder_overlay.ref_int_n or 0) + 1

    if folder_overlay.profile_capturing and folder_overlay.profile_capture_sum then
        local cs = folder_overlay.profile_capture_sum
        for b = 1, nb do cs[b] = (cs[b] or 0) + bp[b] end
        folder_overlay.profile_capture_n = (folder_overlay.profile_capture_n or 0) + 1
        local sv = reaper.gmem_read(21)
        local pk = reaper.gmem_read(23)
        if sv > -70 and pk > -100 then
            local sl, pl = folder_overlay.profile_capture_s, folder_overlay.profile_capture_psr
            sl[#sl + 1] = sv
            pl[#pl + 1] = pk - sv
        end
    end
end

-- The live master reading per band (dB, master raw convention) for the
-- chosen response, or nil before anything has played.
function folder_overlay.ref_current_db()
    local src
    if folder_overlay.ref_response == 'integrate' then
        local n = folder_overlay.ref_int_n or 0
        if n <= 0 or not folder_overlay.ref_int_sum then return nil end
        src = {}
        for b, v in ipairs(folder_overlay.ref_int_sum) do src[b] = v / n end
    else
        src = folder_overlay.ref_ema
        if not src then return nil end
    end
    local out = {}
    for b = 1, #src do out[b] = 10 * math.log(src[b] + 1e-20, 10) end
    return out
end

-- Lowest band centre the master's 4096-point FFT resolves cleanly (2 bins
-- up). Below it the reading is mostly leakage from the bass above, so
-- Reference greys that region out and level matching ignores it.
function folder_overlay.ref_min_valid_hz()
    local srate = reaper.gmem_read(1)
    if not srate or srate <= 0 then srate = 48000 end
    return 2 * srate / 4096
end

-- Mean (current - target) over 60Hz-12kHz: the overall level difference
-- "Match overall level" removes, so Reference shows tonal shape rather
-- than "your mix is quieter than a mastered record".
function folder_overlay.ref_level_offset(cur_db, target_db)
    local bands = folder_overlay.PROFILE_BANDS_HZ
    local minhz = math.max(60, folder_overlay.ref_min_valid_hz())
    local sum, n = 0, 0
    for b = 1, #bands do
        if bands[b] >= minhz and bands[b] <= 12000 and cur_db[b] and target_db[b] then
            sum = sum + (cur_db[b] - target_db[b]); n = n + 1
        end
    end
    if n == 0 then return 0 end
    return sum / n
end

-- One reference colour language everywhere: the reference range is a
-- neutral haze, the averaged mix is orange, outside the range is red (both
-- directions).
function folder_overlay.ref_colours()
    if not folder_overlay.ref_cols then
        folder_overlay.ref_cols = {
            band = pack_rgba(1, 1, 1, 0.09),
            out = pack_rgba(0.90, 0.33, 0.30, 0.55),
            out_solid = pack_rgba(0.90, 0.33, 0.30, 1.00),
            mix = pack_rgba(1.00, 0.55, 0.23, 1.00),
            centre = pack_rgba(1, 1, 1, 0.35),
        }
    end
    return folder_overlay.ref_cols
end

-- Everything a reference display needs for this frame, or nil when there
-- is no comparison or nothing measured yet: the (smoothed) reference, the
-- (smoothed) averaged mix, the level-match offset and the lowest frequency
-- the master can measure.
function folder_overlay.ref_compare_state()
    folder_overlay.profile_init()
    local preset = folder_overlay.profile_smoothed(folder_overlay.profile_get_comparison())
    if not preset then return nil end
    local cdb = folder_overlay.ref_current_db()
    if not cdb then return nil end
    local mix = folder_overlay.profile_smooth_arr(cdb)
    local offset = folder_overlay.ref_level_match_on() and folder_overlay.ref_level_offset(mix, preset.target_db) or 0
    return { preset = preset, mix = { target_db = mix, tol_db = mix }, offset = offset,
             min_hz = folder_overlay.ref_min_valid_hz() }
end

-- (deviation dB, tolerance dB) of the averaged mix at `hz`, or nil where
-- there's nothing to say (outside 20Hz-20kHz, or below the master's
-- resolution floor). Tolerance floored at 3dB, same as everywhere else.
function folder_overlay.ref_deviation_at(st, hz)
    local bands = folder_overlay.PROFILE_BANDS_HZ
    if hz < bands[1] or hz > bands[#bands] or hz < st.min_hz then return nil end
    local tgt, tol = folder_overlay.profile_value_smooth(st.preset, hz)
    if tol < 3 then tol = 3 end
    local cur = folder_overlay.profile_value_smooth(st.mix, hz)
    return cur - tgt - st.offset, tol
end

-- Spectrogram's reference strip: a thin column at the tile's right edge,
-- one row per pixel on the Spectrogram's own frequency axis (hz_of_y maps
-- a screen y to Hz) -- neutral where the averaged mix is within the
-- reference range, red where it's outside, stronger the further out.
function folder_overlay.draw_ref_strip(dl, x, y, w, h, hz_of_y, hovered)
    local st = folder_overlay.ref_compare_state()
    if not st then return false end
    local cols = folder_overlay.ref_colours()
    for py = math.floor(y), math.floor(y + h) - 1 do
        local hz = hz_of_y(py + 0.5)
        local dev, tol = folder_overlay.ref_deviation_at(st, hz)
        if dev then
            local excess = math.abs(dev) - tol
            local col = cols.band
            if excess > 0 then
                col = pack_rgba(0.90, 0.33, 0.30, 0.30 + 0.60 * math.min(1, excess / 6))
            end
            reaper.ImGui_DrawList_AddRectFilled(dl, x, py, x + w, py + 1, col)
        end
    end
    -- Hovering the strip says what it is and what it shows at that height.
    if hovered then
        local mx, my = reaper.ImGui_GetMousePos(ctx)
        if mx >= x - 4 and mx <= x + w and my >= y and my <= y + h then
            local hz = hz_of_y(my)
            local dev, tol = folder_overlay.ref_deviation_at(st, hz)
            local hz_txt = (hz >= 1000) and ('%.1f kHz'):format(hz / 1000) or ('%.0f Hz'):format(hz)
            local txt
            if dev then
                txt = ('Reference strip  %s: mix %+.1f dB vs reference (range +/-%.1f)'):format(hz_txt, dev, tol)
            else
                txt = ('Reference strip  %s: not measured here'):format(hz_txt)
            end
            local tw, th = reaper.ImGui_CalcTextSize(ctx, txt)
            local tx, ty = x - tw - 12, my - th * 0.5
            reaper.ImGui_DrawList_AddRectFilled(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BG)
            reaper.ImGui_DrawList_AddRect(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BORDER)
            reaper.ImGui_DrawList_AddText(dl, tx, ty, COL_TEXT, txt)
        end
    end
    return true
end

function folder_overlay.sgram_ref_strip_on()
    if folder_overlay.sgram_ref_strip == nil then
        folder_overlay.sgram_ref_strip = (reaper.GetExtState(EXT_SECTION, 'SgramRefStrip') ~= '0')
    end
    return folder_overlay.sgram_ref_strip
end

-- Frame timing, measured once per loop: smoothed frame interval, worst
-- frame in the last 2s, and per-tile Lua drawing cost (perf_tile). Not
-- shown anywhere now; kept for diagnosing a slow window.
function folder_overlay.perf_frame()
    local now = reaper.time_precise()
    local last = folder_overlay.perf_last
    folder_overlay.perf_last = now
    if not last then return end
    local dt = now - last
    if dt <= 0 or dt > 2 then return end
    local ema = folder_overlay.perf_dt
    folder_overlay.perf_dt = ema and (ema + (dt - ema) * 0.1) or dt
    if (not folder_overlay.perf_worst) or dt > folder_overlay.perf_worst
        or now - (folder_overlay.perf_worst_t or 0) > 2 then
        folder_overlay.perf_worst, folder_overlay.perf_worst_t = dt, now
    end
end

function folder_overlay.perf_tile(id, secs)
    folder_overlay.perf_tiles = folder_overlay.perf_tiles or {}
    local prev = folder_overlay.perf_tiles[id]
    folder_overlay.perf_tiles[id] = prev and (prev + (secs - prev) * 0.1) or secs
end

-- Analysis frames for the Spectrogram, Waterfall and Spectrum.
-- TS_Visualizer.jsfx keeps its last 32 spectra in a ring (gmem
-- 400000 + slot*2048, frame counter at 399999, slot count 32 at 399998,
-- seconds per frame at 399996), so this returns every frame that arrived
-- since the last redraw, each with its duration, whatever the redraw rate.
-- Falls back to one live reading per redraw when the ring isn't there
-- (older jsfx) or hasn't moved for half a second.
function folder_overlay.sgram_feed(dt, fs)
    -- fs = this consumer's own cursor (each reader keeps its own position).
    fs = fs or folder_overlay.sgram_fs_main
    if not fs then
        fs = {}
        folder_overlay.sgram_fs_main = fs
    end
    local feed = {}
    local now = reaper.time_precise()
    local ring = reaper.gmem_read(399998) == 32
    local cnt = reaper.gmem_read(399999)
    if ring then
        if cnt ~= fs.seen then
            fs.seen = cnt
            fs.t = now
        elseif now - (fs.t or now) > 0.5 then
            ring = false
        end
    end
    if ring then
        local hop = reaper.gmem_read(399996)
        if not hop or hop <= 0 or hop > 0.2 then hop = 0.02 end
        folder_overlay.sgram_hop = hop
        local last = fs.last
        if not last or cnt < last then last = cnt end
        local missed = 0
        if cnt - last > 31 then
            missed = cnt - last - 31
            last = cnt - 31
        end
        for f = last + 1, cnt do
            local dur = hop
            if f == last + 1 then dur = dur + missed * hop end
            feed[#feed + 1] = { base = 400000 + ((f - 1) % 32) * 2048, src = f, dur = dur }
        end
        fs.last = cnt
        fs.ring_mode = true
    else
        fs.last = nil
        fs.ring_mode = false
        fs.batch = (fs.batch or 0) + 1
        feed[1] = { base = 300000, src = -fs.batch, dur = dt }
    end
    if fs == folder_overlay.sgram_fs_main then folder_overlay.sgram_ring_mode = fs.ring_mode end
    return feed
end

-- Spectrogram colours. 'spectrum' (default): the Spectrum's main fill
-- colour (DOT2), loudness as brightness/opacity only, so per-track tints
-- are the only other hues. 'heat': the DOT1 -> DOT2 -> DOT3 gradient.
function folder_overlay.sgram_colour_mode()
    if not folder_overlay.sgram_colour then
        folder_overlay.sgram_colour =
            (reaper.GetExtState(EXT_SECTION, 'SgramColourMode') == 'heat') and 'heat' or 'spectrum'
    end
    return folder_overlay.sgram_colour
end

-- Spectrogram colour table, built once per frame (the palette can change
-- live): packed colour, straight RGBA, and the per-track tint alpha (hot
-- half only) for each of the 64 levels.
function folder_overlay.sgram_lut()
    local lut, hot, comps = {}, {}, {}
    local mono = (folder_overlay.sgram_colour_mode() == 'spectrum')
    local w_sptr2_a = DOT2[4] * 0.7
    for q = 1, 64 do
        local intensity = q / 64
        local cr, cg, cb, ca
        if mono then
            local lift = 0.25 * intensity * intensity
            cr = DOT2[1] + (1 - DOT2[1]) * lift
            cg = DOT2[2] + (1 - DOT2[2]) * lift
            cb = DOT2[3] + (1 - DOT2[3]) * lift
            ca = 0.08 + 0.92 * intensity
            if intensity >= 0.5 then hot[q] = (intensity - 0.5) * 2.0 end
        elseif intensity < 0.5 then
            local tc = intensity * 2.0
            cr = DOT1[1] + (DOT2[1] - DOT1[1]) * tc
            cg = DOT1[2] + (DOT2[2] - DOT1[2]) * tc
            cb = DOT1[3] + (DOT2[3] - DOT1[3]) * tc
            ca = DOT1[4] + (w_sptr2_a - DOT1[4]) * tc
        else
            local tc_hot = (intensity - 0.5) * 2.0
            cr = DOT2[1] + (DOT3[1] - DOT2[1]) * tc_hot
            cg = DOT2[2] + (DOT3[2] - DOT2[2]) * tc_hot
            cb = DOT2[3] + (DOT3[3] - DOT2[3]) * tc_hot
            ca = w_sptr2_a + (DOT3[4] - w_sptr2_a) * tc_hot
            hot[q] = tc_hot
        end
        lut[q] = pack_rgba(cr, cg, cb, ca)
        comps[q] = { cr, cg, cb, ca }
    end
    return lut, hot, comps
end

-- Spectrogram as an image: one ReaImGui image (a texel per column x row,
-- ReaImGui 0.10's CreateImageFromSize + Image_SetPixels_Array, pixels
-- 0xRRGGBBAA) used as a ring. Each new column is painted once; each redraw
-- is two AddImage calls whose texture coordinates put the newest column at
-- the right edge. Per-track tint is composited into the pixel when painted.
-- Any failure, or an older ReaImGui, falls back to rectangles for the rest
-- of the session (logged once).
function folder_overlay.sgram_img_fail(err)
    if folder_overlay.sgram_img then pcall(reaper.ImGui_Detach, ctx, folder_overlay.sgram_img) end
    folder_overlay.sgram_img = nil
    folder_overlay.sgram_img_failed = true
    if not folder_overlay.sgram_img_warned then
        folder_overlay.sgram_img_warned = true
        reaper.ShowConsoleMsg(('TS_Visualizer Modular: spectrogram image drawing unavailable, using rectangles instead (%s)\n')
            :format(tostring(err)))
    end
end

function folder_overlay.sgram_ensure_img(rw, rh)
    if folder_overlay.sgram_img_failed then return nil end
    local img = folder_overlay.sgram_img
    if not (img and folder_overlay.sgram_img_w == rw and folder_overlay.sgram_img_h == rh) then
        if not (reaper.APIExists('ImGui_CreateImageFromSize') and reaper.APIExists('ImGui_Image_SetPixels_Array')
                and reaper.APIExists('ImGui_DrawList_AddImage')) then
            folder_overlay.sgram_img_fail('needs ReaImGui 0.10 or newer')
            return nil
        end
        if img then pcall(reaper.ImGui_Detach, ctx, img) end
        folder_overlay.sgram_img = nil
        local ok, new = pcall(reaper.ImGui_CreateImageFromSize, rw, rh)
        if not ok or not new then
            folder_overlay.sgram_img_fail(new)
            return nil
        end
        pcall(reaper.ImGui_Attach, ctx, new)
        folder_overlay.sgram_img, folder_overlay.sgram_img_w, folder_overlay.sgram_img_h = new, rw, rh
        folder_overlay.sgram_img_clear = true
    end
    if folder_overlay.sgram_img_clear then
        folder_overlay.sgram_img_clear = false
        -- reaper.new_array(n) isn't zeroed: clear it, or the new image starts
        -- full of whatever was in that memory (random coloured dots).
        local blank = reaper.new_array(rw * rh)
        blank.clear(0)
        local ok, err = pcall(reaper.ImGui_Image_SetPixels_Array, folder_overlay.sgram_img, 0, 0, rw, rh, blank)
        if not ok then
            folder_overlay.sgram_img_fail(err)
            return nil
        end
    end
    return folder_overlay.sgram_img
end

-- Paint one stored column into image column x (0-based).
function folder_overlay.sgram_paint_col(x, col, comps, hot, rh)
    local img = folder_overlay.sgram_img
    if not img then return end
    local px = {}
    local dr_t, dg_t, db_t = col.domr, col.domg, col.domb
    for row = 0, rh - 1 do
        local q = col[row] or 0
        local v = 0
        if col.pk then
            v = col.pk[row] or 0
        elseif q > 0 then
            local c = comps[q]
            local r, g, b, a = c[1], c[2], c[3], c[4]
            local dr = dr_t and dr_t[row]
            local a2 = hot[q]
            if dr and a2 then
                local oa = a2 + a * (1 - a2)
                if oa > 0 then
                    r = (dr * a2 + r * a * (1 - a2)) / oa
                    g = (dg_t[row] * a2 + g * a * (1 - a2)) / oa
                    b = (db_t[row] * a2 + b * a * (1 - a2)) / oa
                    a = oa
                end
            end
            v = pack_rgba(r, g, b, a)
        end
        px[row + 1] = v
    end
    local ok, err = pcall(reaper.ImGui_Image_SetPixels_Array, img, x, 0, 1, rh, reaper.new_array(px))
    if not ok then folder_overlay.sgram_img_fail(err) end
end

-- Two texture-mapped quads: older columns (slots k..rw-1) on the left,
-- newest (slots 0..k-1) on the right, k = number written this lap.
function folder_overlay.sgram_draw_img(dl, sx, sy, w, h, write_idx, rw)
    local img = folder_overlay.sgram_img
    if not img then return false end
    local k = write_idx - 1
    local split_x = sx + w * (rw - k) / rw
    local ok, err = pcall(function()
        if k < rw then
            reaper.ImGui_DrawList_AddImage(dl, img, sx, sy, split_x, sy + h, k / rw, 0, 1, 1, 0xFFFFFFFF)
        end
        if k > 0 then
            reaper.ImGui_DrawList_AddImage(dl, img, split_x, sy, sx + w, sy + h, 0, 0, k / rw, 1, 0xFFFFFFFF)
        end
    end)
    if not ok then
        folder_overlay.sgram_img_fail(err)
        return false
    end
    return true
end

-- Stereo measurement shared by Correlation, Gonio's correlation bar,
-- Numbers' Correlation and Width/Balance. Every sample written since the
-- last redraw (thinned to ~1000) feeds running L*L, R*R and L*R averages
-- with a time constant in audio time: Fast 0.4s (as Momentary loudness),
-- Medium 1s (default), Slow 3s (as Short-term). Correlation is Pearson's
-- LR / sqrt(LL*RR); balance and width come from the same averages.
function folder_overlay.stereo_tau()
    if not folder_overlay.stereo_resp then
        local r = reaper.GetExtState(EXT_SECTION, 'StereoResponse')
        if r ~= 'fast' and r ~= 'slow' then r = 'medium' end
        folder_overlay.stereo_resp = r
    end
    local r = folder_overlay.stereo_resp
    return (r == 'fast' and 0.4) or (r == 'slow' and 3.0) or 1.0
end

function folder_overlay.stereo_track()
    local wi = reaper.gmem_read(0)
    local sr = reaper.gmem_read(1)
    if not sr or sr <= 0 then sr = 48000 end
    local last = folder_overlay.st_last_idx
    folder_overlay.st_last_idx = wi
    if not last then return end
    local n = math.floor((wi - last) % LIVE_BUF_LEN)
    if n <= 0 then return end
    if n > LIVE_BUF_LEN / 2 then n = math.min(math.floor(sr * 0.5), LIVE_BUF_LEN - 1) end
    local stride = math.max(1, math.floor(n / 1024))
    local sll, srr, slr, k = 0, 0, 0, 0
    -- VU needles: a damped second-order movement driven by the full-wave
    -- rectified signal -- 99% of a step in 300ms with ~1.5% overshoot (zeta
    -- 0.80075, omega 13.126 rad/s). Stepped per sample read here, oldest to
    -- newest, so it follows the audio, not the frame rate.
    local vu = folder_overlay.vu_state
    if not vu then
        vu = { xl = 0, vl = 0, xr = 0, vr = 0 }
        folder_overlay.vu_state = vu
    end
    local xl, vl, xr, vr = vu.xl, vu.vl, vu.xr, vu.vr
    local hdt = stride / sr
    local W2, ZW2 = 13.12639 * 13.12639, 2 * 0.80075 * 13.12639
    for i = n, 1, -stride do
        local idx = (wi - i) % LIVE_BUF_LEN
        local l = reaper.gmem_read(10000 + idx)
        local r = reaper.gmem_read(110000 + idx)
        sll = sll + l * l
        srr = srr + r * r
        slr = slr + l * r
        k = k + 1
        local al = (l < 0) and -l or l
        local ar = (r < 0) and -r or r
        vl = vl + (W2 * (al - xl) - ZW2 * vl) * hdt
        xl = xl + vl * hdt
        vr = vr + (W2 * (ar - xr) - ZW2 * vr) * hdt
        xr = xr + vr * hdt
    end
    vu.xl, vu.vl, vu.xr, vu.vr = xl, vl, xr, vr
    if k == 0 then return end
    sll, srr, slr = sll / k, srr / k, slr / k
    local d = math.exp(-(n / sr) / folder_overlay.stereo_tau())
    local S = folder_overlay.st
    if not S then
        folder_overlay.st = { ll = sll, rr = srr, lr = slr }
    else
        S.ll = S.ll * d + sll * (1 - d)
        S.rr = S.rr * d + srr * (1 - d)
        S.lr = S.lr * d + slr * (1 - d)
    end
end

-- {corr = -1..1, balance = -1 (L) .. +1 (R), width = 0 (mono) .. 1}
function folder_overlay.stereo_values()
    local S = folder_overlay.st
    if not S then return { corr = 0, balance = 0, width = 0 } end
    local tot = S.ll + S.rr
    if tot < 1e-14 then return { corr = 0, balance = 0, width = 0 } end
    local den = math.sqrt(S.ll * S.rr)
    local corr = (den > 1e-14) and (S.lr / den) or 0
    corr = math.max(-1, math.min(1, corr))
    local balance = math.max(-1, math.min(1, (S.rr - S.ll) / tot))
    local width = math.max(0, math.min(1, (tot - 2 * S.lr) / (2 * tot)))
    return { corr = corr, balance = balance, width = width }
end

-- VU settings: style 'needles' (default) or 'bars'; 0 VU = -18 dBFS by
-- default (a sine at that level reads 0 VU), adjustable.
function folder_overlay.vu_style()
    if not folder_overlay.vu_style_v then
        folder_overlay.vu_style_v = (reaper.GetExtState(EXT_SECTION, 'VuStyle') == 'bars') and 'bars' or 'needles'
    end
    return folder_overlay.vu_style_v
end

function folder_overlay.vu_ref()
    if not folder_overlay.vu_ref_v then
        local v = tonumber(reaper.GetExtState(EXT_SECTION, 'VuRef'))
        folder_overlay.vu_ref_v = (v and v <= -6 and v >= -30) and v or -18
    end
    return folder_overlay.vu_ref_v
end

-- Needle readings in VU (dB re the reference). The movement averages the
-- rectified signal, so a sine of peak A settles at 2A/pi; 0 VU is a sine
-- whose level is the reference in dBFS (full-scale sine = 0 dBFS).
function folder_overlay.vu_values()
    local vu = folder_overlay.vu_state
    local ref = 0.63662 * 10 ^ (folder_overlay.vu_ref() / 20)
    local function db(x)
        if not x or x <= 1e-9 then return -60 end
        return 20 * math.log(x / ref, 10)
    end
    if not vu then return -60, -60 end
    return db(vu.xl), db(vu.xr)
end

-- VU scale position 0..1: a real VU scale is linear in voltage, so -20 VU
-- sits near the left stop, 0 VU at ~71% of the arc, +3 VU at the right.
function folder_overlay.vu_pos(v)
    local p = (10 ^ (v / 20)) / (10 ^ (3 / 20))
    if p < 0 then p = 0 elseif p > 1.04 then p = 1.04 end
    return p
end

function folder_overlay.draw_vu_real(dl, sx, sy, w, h, body_hovered, body_active)
    local vl, vr
    if body_active and folder_overlay.vu_hold then
        vl, vr = folder_overlay.vu_hold[1], folder_overlay.vu_hold[2]
    else
        vl, vr = folder_overlay.vu_values()
        folder_overlay.vu_hold = { vl, vr }
    end
    local red = pack_rgba(0.90, 0.30, 0.28, 1.0)
    local scale_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.85)
    local dim = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.45)
    local needle_col = pack_rgba(0.95, 0.95, 0.92, 1.0)
    local marks = { -20, -10, -7, -5, -3, -2, -1, 0, 1, 2, 3 }
    local labelled = { [-20] = true, [-10] = true, [-7] = true, [-5] = true, [-3] = true, [0] = true, [3] = true }
    local ref_txt = ('0 VU = %d dBFS'):format(folder_overlay.vu_ref())

    if folder_overlay.vu_style() == 'bars' then
        local top, bot = sy + 22, sy + h - 26
        local bw = math.max(10, math.min(40, w * 0.16))
        local cx = sx + w * 0.5
        local xs = { cx - bw - 10, cx + 10 }
        local vals = { vl, vr }
        local function y_of(v)
            local t = (math.max(-20, math.min(3, v)) + 20) / 23
            return bot - t * (bot - top)
        end
        for _, m in ipairs(marks) do
            if labelled[m] then
                local y = y_of(m)
                reaper.ImGui_DrawList_AddLine(dl, xs[1] - 6, y, xs[2] + bw + 6, y, dim, 1.0)
                local txt = (m > 0) and ('+' .. m) or tostring(m)
                local tw = reaper.ImGui_CalcTextSize(ctx, txt)
                reaper.ImGui_DrawList_AddText(dl, xs[1] - 10 - tw, y - 7, (m >= 0) and red or scale_col, txt)
            end
        end
        for c = 1, 2 do
            local x0 = xs[c]
            reaper.ImGui_DrawList_AddRectFilled(dl, x0, top, x0 + bw, bot, COL_PANEL_BORDER, 2)
            local yv = y_of(vals[c])
            local y0 = y_of(0)
            if vals[c] > -20 then
                reaper.ImGui_DrawList_AddRectFilled(dl, x0, math.max(yv, y0), x0 + bw, bot,
                    pack_rgba(DOT2[1], DOT2[2], DOT2[3], 1.0), 2)
                if vals[c] > 0 then
                    reaper.ImGui_DrawList_AddRectFilled(dl, x0, yv, x0 + bw, y0, red, 2)
                end
            end
            center_text(dl, x0 + bw * 0.5, bot + 4, (c == 1 and 'L ' or 'R ') .. ('%.1f'):format(vals[c]), COL_TEXT_DIM)
        end
        reaper.ImGui_DrawList_AddText(dl, sx + 6, sy + 4, COL_TEXT_DIM, ref_txt)
        return
    end

    -- Needles: two dials side by side (stacked if the tile is tall).
    local side = (w >= h * 1.25)
    local dials = {}
    if side then
        dials[1] = { sx + 4, sy + 4, w * 0.5 - 6, h - 8, 'L', vl }
        dials[2] = { sx + w * 0.5 + 2, sy + 4, w * 0.5 - 6, h - 8, 'R', vr }
    else
        dials[1] = { sx + 4, sy + 4, w - 8, h * 0.5 - 6, 'L', vl }
        dials[2] = { sx + 4, sy + h * 0.5 + 2, w - 8, h * 0.5 - 6, 'R', vr }
    end
    local A = math.rad(48) -- half-sweep of the arc
    for _, d in ipairs(dials) do
        local dx, dy, dw, dh, name, v = d[1], d[2], d[3], d[4], d[5], d[6]
        reaper.ImGui_DrawList_AddRectFilled(dl, dx, dy, dx + dw, dy + dh, pack_rgba(1, 1, 1, 0.035), 4)
        local px, py = dx + dw * 0.5, dy + dh * 0.92
        local R = math.min(dw * 0.5 / math.sin(A) * 0.9, dh * 0.78)
        local function at(p, rad)
            local ang = -A + 2 * A * p
            return px + math.sin(ang) * rad, py - math.cos(ang) * rad
        end
        -- scale arc: neutral up to 0 VU, red from 0 to +3
        local p0 = folder_overlay.vu_pos(0)
        local SEG = 24
        for i = 0, SEG - 1 do
            local pa, pb = i / SEG, (i + 1) / SEG
            local xa, ya = at(pa, R * 0.86)
            local xb, yb = at(pb, R * 0.86)
            local red_seg = (pa >= p0 - 1e-9)
            reaper.ImGui_DrawList_AddLine(dl, xa, ya, xb, yb, red_seg and red or scale_col, red_seg and 3.0 or 1.2)
        end
        for _, m in ipairs(marks) do
            local p = folder_overlay.vu_pos(m)
            local x1, y1 = at(p, R * 0.80)
            local x2, y2 = at(p, R * 0.90)
            reaper.ImGui_DrawList_AddLine(dl, x1, y1, x2, y2, (m >= 0) and red or scale_col, labelled[m] and 1.5 or 1.0)
            if labelled[m] and R > 40 then
                local lx, ly = at(p, R * 1.0)
                local txt = (m > 0) and ('+' .. m) or tostring(math.abs(m))
                center_text(dl, lx, ly - 7, txt, (m >= 0) and red or scale_col)
            end
        end
        center_text(dl, px + R * 0.42, py - R * 0.30, 'VU', COL_TEXT_DIM)
        reaper.ImGui_DrawList_AddText(dl, dx + 6, dy + dh - 18, COL_TEXT_DIM, ('%s %.1f'):format(name, v))
        -- needle (rests at the left stop below -20)
        local nx, ny = at(folder_overlay.vu_pos(v), R * 0.97)
        reaper.ImGui_DrawList_AddLine(dl, px, py, nx, ny, needle_col, 2.0)
        reaper.ImGui_DrawList_AddCircleFilled(dl, px, py, 4, needle_col)
    end
    local tw = reaper.ImGui_CalcTextSize(ctx, ref_txt)
    reaper.ImGui_DrawList_AddText(dl, sx + w - tw - 8, sy + 6, dim, ref_txt)
end

function folder_overlay.draw_vu_options()
    reaper.ImGui_Text(ctx, 'Style')
    local styles, slabels = { 'needles', 'bars' }, { 'Needles', 'Bars' }
    for i = 1, 2 do
        if i > 1 then reaper.ImGui_SameLine(ctx) end
        local active = (folder_overlay.vu_style() == styles[i])
        if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, slabels[i] .. '##vustyle' .. i) then
            folder_overlay.vu_style_v = styles[i]
            reaper.SetExtState(EXT_SECTION, 'VuStyle', styles[i], true)
        end
        if active then reaper.ImGui_PopStyleColor(ctx, 1) end
    end
    reaper.ImGui_Text(ctx, '0 VU =')
    local refs = { -20, -18, -14, -12 }
    for i, r in ipairs(refs) do
        reaper.ImGui_SameLine(ctx)
        local active = (folder_overlay.vu_ref() == r)
        if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, ('%d dBFS##vuref%d'):format(r, i)) then
            folder_overlay.vu_ref_v = r
            reaper.SetExtState(EXT_SECTION, 'VuRef', tostring(r), true)
        end
        if active then reaper.ImGui_PopStyleColor(ctx, 1) end
    end
    reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'A steady sine at this level reads 0 VU.')
end

-- The Response button row, shared by Correlation's and Width/Balance's
-- popovers (one setting for all the stereo meters).
function folder_overlay.draw_stereo_response()
    folder_overlay.stereo_tau()
    reaper.ImGui_Text(ctx, 'Response (all stereo meters)')
    local labels = { 'Fast 0.4s', 'Medium 1s', 'Slow 3s' }
    local vals = { 'fast', 'medium', 'slow' }
    for i = 1, 3 do
        if i > 1 then reaper.ImGui_SameLine(ctx) end
        local active = (folder_overlay.stereo_resp == vals[i])
        if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, labels[i] .. '##stresp' .. i) then
            folder_overlay.stereo_resp = vals[i]
            reaper.SetExtState(EXT_SECTION, 'StereoResponse', vals[i], true)
        end
        if active then reaper.ImGui_PopStyleColor(ctx, 1) end
    end
    reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Correlation, Gonio bar, Numbers and Width/Balance.')
end

-- "Tracks only" for the Spectrogram and Waterfall: the master feed off,
-- each selected track adding its own colour in proportion to its level,
-- so overlapping tracks mix.
function folder_overlay.sgram_source()
    if not folder_overlay.sgram_source_v then
        folder_overlay.sgram_source_v = (reaper.GetExtState(EXT_SECTION, 'SgramSource') == 'tracks') and 'tracks' or 'master'
    end
    return folder_overlay.sgram_source_v
end

function folder_overlay.wf_source()
    if not folder_overlay.wf_source_v then
        folder_overlay.wf_source_v = (reaper.GetExtState(EXT_SECTION, 'WfallSource') == 'tracks') and 'tracks' or 'master'
    end
    return folder_overlay.wf_source_v
end

-- A probed track's level (dB, master scale) at hz, interpolated between
-- its two nearest published bands. nil outside its range.
function folder_overlay.group_db_at(grp, hz)
    if not grp.nb or hz < grp.lo or hz > grp.hi then return nil end
    local bf = grp.nb * math.log(hz / grp.lo) / grp.ratio - 0.5
    local lo = math.floor(bf)
    local fr = bf - lo
    if fr < 0 then fr = 0 elseif fr > 1 then fr = 1 end
    local hi = lo + 1
    if lo < 0 then lo = 0 elseif lo > grp.nb - 1 then lo = grp.nb - 1 end
    if hi < 0 then hi = 0 elseif hi > grp.nb - 1 then hi = grp.nb - 1 end
    local a, b = grp.bands[lo + 1], grp.bands[hi + 1]
    if not a or not b then return nil end
    return a.db + (b.db - a.db) * fr
end

-- One Spectrogram column in "tracks only" mode: packed colour per row,
-- each track's colour weighted by its level (0..1 on Spectrum's own
-- floor/range), brightness from the loudest track.
function folder_overlay.sgram_tracks_column(groups, rh, min_bin, bin_range, expo, srate, fft, fl, rg)
    local pk = {}
    for row = 0, rh - 1 do
        local v = 0
        if groups then
            local norm_y = (rh - 1 - row) / rh
            local hz = (min_bin + bin_range * (norm_y ^ expo)) * srate / fft
            local sw, cr, cg, cb, imax = 0, 0, 0, 0, 0
            for _, grp in ipairs(groups) do
                local db = folder_overlay.group_db_at(grp, hz)
                if db then
                    local t = (db - fl) / rg
                    if t > 1 then t = 1 end
                    if t > 0 then
                        sw = sw + t
                        cr, cg, cb = cr + grp.r * t, cg + grp.g * t, cb + grp.b * t
                        if t > imax then imax = t end
                    end
                end
            end
            if sw > 0 and imax > 0.05 then
                v = pack_rgba(cr / sw, cg / sw, cb / sw, 0.08 + 0.92 * imax)
            end
        end
        pk[row] = v
    end
    return pk
end

-- Waterfall: recent spectrum slices stacked and receding, newest at the
-- front, each hiding what's behind it. Master mode builds each slice from
-- the same 20ms analysis frames as the Spectrogram (power-averaged over the
-- slice), with ticked tracks coloured where each is loudest; tracks-only
-- mode draws each track's own ridge in its colour, translucent so overlaps
-- blend. The wheel sets how much time the stack covers.
function folder_overlay.wf_span_sec()
    if not folder_overlay.wf_span then
        local v = tonumber(reaper.GetExtState(EXT_SECTION, 'WfallSpanSec'))
        folder_overlay.wf_span = (v and v >= 1 and v <= 20) and v or 4
    end
    return folder_overlay.wf_span
end

function folder_overlay.wf_zoom(notches)
    local v = folder_overlay.wf_span_sec() * (1.25 ^ (-notches))
    v = math.max(1, math.min(20, v))
    folder_overlay.wf_span = v
    reaper.SetExtState(EXT_SECTION, 'WfallSpanSec', ('%.2f'):format(v), true)
end

function folder_overlay.draw_wfall_real(dl, sx, sy, w, h, body_hovered, body_active)
    local P, M = 120, 32
    local HZ_LO, HZ_HI = 30, 20000
    local FFT = 4096
    local wf = folder_overlay.wf
    if not wf then
        wf = { slices = {}, fs = {}, acc = {}, acc_n = 0, acc_t = 0, hz = {} }
        for i = 1, P do wf.hz[i] = HZ_LO * (HZ_HI / HZ_LO) ^ ((i - 1) / (P - 1)) end
        folder_overlay.wf = wf
    end
    local srate = reaper.gmem_read(1)
    if not srate or srate <= 0 then srate = 48000 end
    local tilt = reaper.gmem_read(1410)
    local raw_gain = reaper.gmem_read(8)
    local fl = -45
    local rg = (100 + (20 - 100) * raw_gain) - fl
    local tracks_mode = (folder_overlay.wf_source() == 'tracks')
    local interval = folder_overlay.wf_span_sec() / M
    local now = reaper.time_precise()
    local dt = now - (wf.last_t or now)
    wf.last_t = now
    if wf.mode ~= (tracks_mode and 'tracks' or 'master') then
        wf.mode = tracks_mode and 'tracks' or 'master'
        wf.slices, wf.acc, wf.acc_n, wf.acc_t = {}, {}, 0, 0
    end

    local function smooth_db(pw)
        -- +/-2 points (about a third of an octave) in the power domain;
        -- points with no data (nil) stay nil and aren't averaged in
        local out = {}
        for i = 1, P do
            if pw[i] then
                local acc, n = 0, 0
                for j = math.max(1, i - 2), math.min(P, i + 2) do
                    if pw[j] then acc = acc + pw[j]; n = n + 1 end
                end
                out[i] = 10 * math.log(acc / n + 1e-20, 10)
            end
        end
        return out
    end

    if not body_active then
        if tracks_mode then
            wf.acc_t = wf.acc_t + dt
            if wf.acc_t >= interval then
                wf.acc_t = math.min(wf.acc_t - interval, interval)
                local groups = folder_overlay.panel_groups('wfall')
                local slice = { tracks = {} }
                if groups then
                    for _, g in ipairs(groups) do
                        local pw = {}
                        for i = 1, P do
                            local db = folder_overlay.group_db_at(g, wf.hz[i])
                            pw[i] = db and 10 ^ (db / 10) or nil
                        end
                        slice.tracks[#slice.tracks + 1] = { r = g.r, g = g.g, b = g.b, db = smooth_db(pw) }
                    end
                end
                wf.slices[#wf.slices + 1] = slice
            end
        else
            local feed = folder_overlay.sgram_feed(dt, wf.fs)
            for _, fr in ipairs(feed) do
                for i = 1, P do
                    local k = wf.hz[i] * FFT / srate
                    local i1 = math.floor(k)
                    local tf = k - i1
                    local p1 = reaper.gmem_read(fr.base + i1)
                    local p2 = reaper.gmem_read(fr.base + math.min(2047, i1 + 1))
                    local m = p1 + (p2 - p1) * tf
                    wf.acc[i] = (wf.acc[i] or 0) + m * m
                end
                wf.acc_n = wf.acc_n + 1
                wf.acc_t = wf.acc_t + fr.dur
                if wf.acc_t >= interval then
                    local pw = {}
                    for i = 1, P do pw[i] = (wf.acc[i] or 0) / wf.acc_n end
                    local slice = { db = smooth_db(pw) }
                    -- Track overlay: at each point, the loudest of this panel's ticked
                    -- tracks, if above the minimum audible level (0.03 on Spectrum's
                    -- floor/range) -- Spectrum's rule. Stored with the slice so older ridges
                    -- keep their colours.
                    local groups = folder_overlay.panel_groups('wfall')
                    if groups then
                        local dom = {}
                        for i = 1, P do
                            local best, bt = nil, 0
                            for _, g in ipairs(groups) do
                                local gdb = folder_overlay.group_db_at(g, wf.hz[i])
                                if gdb then
                                    local t = (gdb - fl) / rg
                                    if t > bt then best, bt = g, t end
                                end
                            end
                            if best and bt >= 0.03 then dom[i] = best end
                        end
                        slice.dom = dom
                    end
                    wf.slices[#wf.slices + 1] = slice
                    wf.acc, wf.acc_n = {}, 0
                    wf.acc_t = math.min(wf.acc_t - interval, interval)
                end
            end
        end
        while #wf.slices > M do table.remove(wf.slices, 1) end
    end

    local n = #wf.slices
    local front_y = sy + h - 20
    local depth_h = h * 0.40
    local amp_h = h * 0.48
    local cx = sx + w * 0.5
    local half_w = (w - 16) * 0.5
    local log_lo, log_span = math.log(HZ_LO), math.log(HZ_HI / HZ_LO)
    local tilt_i = {}
    for i = 1, P do tilt_i[i] = tilt * (math.log(wf.hz[i] / 1000) / math.log(2)) end
    local has_concave = reaper.APIExists('ImGui_DrawList_AddConcavePolyFilled')
    local bg = COL_PANEL_BG

    local function geometry(age)
        local d = (M > 1) and (age / (M - 1)) or 0
        local shrink = 1 - 0.30 * d
        return front_y - d * depth_h, half_w * shrink, amp_h * (1 - 0.35 * d), d
    end
    -- Points for the stretch of a slice that has data (a track only covers
    -- its own frequency range); nil if fewer than two points.
    local function curve(db, base_y, hw, amp)
        local pts = {}
        for i = 1, P do
            if db[i] then
                local v = (db[i] + tilt_i[i] - fl) / rg
                if v < 0 then v = 0 elseif v > 1 then v = 1 end
                pts[#pts + 1] = cx + ((i - 1) / (P - 1) - 0.5) * 2 * hw
                pts[#pts + 1] = base_y - v * amp
            end
        end
        if #pts < 4 then return nil end
        return pts
    end
    local function filled(pts, base_y, col)
        if not has_concave or not pts then return end
        local poly = {}
        for i = 1, #pts do poly[i] = pts[i] end
        poly[#poly + 1] = pts[#pts - 1]
        poly[#poly + 1] = base_y
        poly[#poly + 1] = pts[1]
        poly[#poly + 1] = base_y
        reaper.ImGui_DrawList_AddConcavePolyFilled(dl, reaper.new_array(poly), col)
    end
    -- an opaque, faintly Spectrum-tinted fill, so each ridge reads as a
    -- solid shape and hides the ones behind it
    local function surface(d)
        local a = 0.06 + 0.10 * (1 - d)
        local br, bgc, bb = 27 / 255, 31 / 255, 36 / 255
        return pack_rgba(br + (DOT2[1] - br) * a, bgc + (DOT2[2] - bgc) * a, bb + (DOT2[3] - bb) * a, 1)
    end

    for j = 1, n do
        local slice = wf.slices[j]
        local age = n - j
        local base_y, hw, amp, d = geometry(age)
        local fade = 0.25 + 0.75 * (1 - d)
        if slice.db then
            local pts = curve(slice.db, base_y, hw, amp)
            if pts then
                filled(pts, base_y, surface(d))
                reaper.ImGui_DrawList_AddPolyline(dl, reaper.new_array(pts),
                    pack_rgba(DOT2[1], DOT2[2], DOT2[3], fade), 0, (age == 0) and 1.6 or 1.0)
                -- Each run of points where one ticked track dominates gets a
                -- translucent fill and a line in that track's colour.
                local dom = slice.dom
                if dom then
                    local i = 1
                    while i <= P do
                        local g = dom[i]
                        if g then
                            local j = i
                            while j < P and dom[j + 1] == g do j = j + 1 end
                            local a, b = math.max(1, i - 1), math.min(P, j + 1)
                            local sub = {}
                            for k = a, b do
                                sub[#sub + 1] = pts[2 * k - 1]
                                sub[#sub + 1] = pts[2 * k]
                            end
                            if #sub >= 4 then
                                filled(sub, base_y, pack_rgba(g.r, g.g, g.b, 0.22 * fade))
                                reaper.ImGui_DrawList_AddPolyline(dl, reaper.new_array(sub),
                                    pack_rgba(g.r, g.g, g.b, fade), 0, (age == 0) and 1.8 or 1.2)
                            end
                            i = j + 1
                        else
                            i = i + 1
                        end
                    end
                end
            end
        elseif slice.tracks and #slice.tracks > 0 then
            -- occlude with the envelope of all tracks, then blend each track
            local env = {}
            for i = 1, P do
                local m = nil
                for _, t in ipairs(slice.tracks) do
                    if t.db[i] and (not m or t.db[i] > m) then m = t.db[i] end
                end
                env[i] = m
            end
            filled(curve(env, base_y, hw, amp), base_y, bg)
            for _, t in ipairs(slice.tracks) do
                local pts = curve(t.db, base_y, hw, amp)
                if pts then
                    filled(pts, base_y, pack_rgba(t.r, t.g, t.b, 0.16 * fade))
                    reaper.ImGui_DrawList_AddPolyline(dl, reaper.new_array(pts),
                        pack_rgba(t.r, t.g, t.b, fade), 0, (age == 0) and 1.6 or 1.0)
                end
            end
        end
    end

    -- frequency labels under the front slice
    for _, fhz in ipairs({ 100, 1000, 10000 }) do
        local x = cx + ((math.log(fhz) - log_lo) / log_span - 0.5) * 2 * half_w
        local label = (fhz >= 1000) and ((fhz / 1000) .. 'k') or tostring(fhz)
        reaper.ImGui_DrawList_AddLine(dl, x, front_y, x, front_y + 4, COL_TEXT_DIM, 1.0)
        center_text(dl, x, front_y + 4, label, COL_TEXT_DIM)
    end
    if tracks_mode and not folder_overlay.panel_groups('wfall') then
        center_text(dl, sx + w * 0.5, sy + h * 0.45, 'Tracks only: pick tracks in this panel\'s options', COL_TEXT_DIM)
    elseif n == 0 then
        center_text(dl, sx + w * 0.5, sy + h * 0.45, 'Waiting for audio...', COL_TEXT_DIM)
    end
    local span = folder_overlay.wf_span_sec()
    local st = (span >= 10) and ('%.0fs'):format(span) or ('%.1fs'):format(span)
    local tw = reaper.ImGui_CalcTextSize(ctx, st)
    reaper.ImGui_DrawList_AddText(dl, sx + w - tw - 6, sy + h - 18, COL_TEXT_DIM, st)
    if body_active then
        center_text(dl, sx + w - 30, sy + 5, 'FREEZE', pack_rgba(227 / 255, 219 / 255, 142 / 255, 1.0))
    end
end

-- Source buttons shared by the Spectrogram and Waterfall popovers.
function folder_overlay.draw_source_buttons(which)
    local cur = (which == 'wfall') and folder_overlay.wf_source() or folder_overlay.sgram_source()
    reaper.ImGui_Text(ctx, 'Show:')
    local vals, labels = { 'master', 'tracks' }, { 'Master', 'Tracks only' }
    for i = 1, 2 do
        reaper.ImGui_SameLine(ctx)
        local active = (cur == vals[i])
        if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, labels[i] .. '##src' .. which .. i) then
            if which == 'wfall' then
                folder_overlay.wf_source_v = vals[i]
                reaper.SetExtState(EXT_SECTION, 'WfallSource', vals[i], true)
            else
                if folder_overlay.sgram_source_v ~= vals[i] then folder_overlay.sgram_reset_req = true end
                folder_overlay.sgram_source_v = vals[i]
                reaper.SetExtState(EXT_SECTION, 'SgramSource', vals[i], true)
            end
        end
        if active then reaper.ImGui_PopStyleColor(ctx, 1) end
    end
    if cur == 'tracks' then
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Master hidden: each track adds its own colour,')
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'so overlapping tracks mix. Pick tracks below.')
    end
end

-- Spectrum ballistics: every 20ms frame from the jsfx's ring is processed
-- in order, per FFT bin, in audio time -- rise time constant 30ms, fall
-- 36 dB/s, peak hold 0.5s then 18 dB/s, at the "Response speed" / "Decay
-- speed" sliders' 1.0x (0.1x = ten times slower). Hovering halves the fall;
-- holding the tile freezes. Without the ring (older jsfx) it uses the live
-- frame and the real time since the last redraw.
function folder_overlay.spec_ballistics(is_frozen, hovered, att, rel)
    local B = folder_overlay.spb
    if not B then
        B = { sm = {}, pk = {}, hold = {} }
        folder_overlay.spb = B
        folder_overlay.spec_fs = {}
    end
    local now = reaper.time_precise()
    local dt = now - (B.t or now)
    B.t = now
    if dt > 0.5 then dt = 0.5 end
    local feed = folder_overlay.sgram_feed(dt, folder_overlay.spec_fs)
    if is_frozen or #feed == 0 then return B end
    local tau_a = 0.03 / att
    local fall = 36 * rel
    if hovered then fall = fall * 0.5 end
    local pfall = 18 * rel
    local hold_t = 0.5
    local sm, pk, hold = B.sm, B.pk, B.hold
    local log, exp, rd = math.log, math.exp, reaper.gmem_read
    local k10 = 20 / log(10)
    for _, fr in ipairs(feed) do
        local dur = fr.dur
        if dur > 0 then
            local a = 1 - exp(-dur / tau_a)
            local df, dpf = fall * dur, pfall * dur
            local base = fr.base
            for k = 0, 2047 do
                local raw = k10 * log(rd(base + k) + 0.0000001)
                local v = sm[k] or -140
                if raw >= v then
                    v = v + (raw - v) * a
                else
                    v = v - df
                    if v < raw then v = raw end
                end
                sm[k] = v
                local p = pk[k] or -144
                if raw >= p then
                    pk[k] = raw
                    hold[k] = hold_t
                else
                    local hl = (hold[k] or 0) - dur
                    if hl > 0 then
                        hold[k] = hl
                    else
                        hold[k] = 0
                        p = p - dpf
                        if p < raw then p = raw end
                        pk[k] = p
                    end
                end
            end
        end
    end
    return B
end

-- Goniometer persistence: dots from the last few persistence times of
-- audio, each fading as exp(-age / persistence) like a phosphor screen, so
-- the picture doesn't depend on the redraw rate. Short 80ms / Medium 200ms
-- (default) / Long 500ms; hovering triples it.
function folder_overlay.gonio_persist()
    if not folder_overlay.gon_resp then
        local r = reaper.GetExtState(EXT_SECTION, 'GonioPersist')
        if r ~= 'short' and r ~= 'long' then r = 'medium' end
        folder_overlay.gon_resp = r
    end
    local r = folder_overlay.gon_resp
    return (r == 'short' and 0.08) or (r == 'long' and 0.5) or 0.2
end

function folder_overlay.draw_gonio_options()
    folder_overlay.gonio_persist()
    reaper.ImGui_Text(ctx, 'Persistence (how long each dot glows)')
    local labels = { 'Short 80ms', 'Medium 200ms', 'Long 500ms' }
    local vals = { 'short', 'medium', 'long' }
    for i = 1, 3 do
        if i > 1 then reaper.ImGui_SameLine(ctx) end
        local active = (folder_overlay.gon_resp == vals[i])
        if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, labels[i] .. '##gonpers' .. i) then
            folder_overlay.gon_resp = vals[i]
            reaper.SetExtState(EXT_SECTION, 'GonioPersist', vals[i], true)
        end
        if active then reaper.ImGui_PopStyleColor(ctx, 1) end
    end
    reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Hover the panel to triple it. Correlation bar: see Correlation\'s Response.')
end

function folder_overlay.spec_mix_line_on()
    if folder_overlay.spec_mix_line == nil then
        folder_overlay.spec_mix_line = (reaper.GetExtState(EXT_SECTION, 'SpecShowMixLine') ~= '0')
    end
    return folder_overlay.spec_mix_line
end

function folder_overlay.ref_level_match_on()
    if folder_overlay.ref_level_match == nil then
        folder_overlay.ref_level_match = (reaper.GetExtState(EXT_SECTION, 'RefLevelMatch') ~= '0')
    end
    return folder_overlay.ref_level_match
end

-- Dynamics' targets from the reference. nil when Dynamics uses its
-- Loudness/Genre combos (the default); otherwise the active comparison's
-- short-term LUFS / PSR percentile ranges, or {missing=true} if it has no
-- loudness data.
function folder_overlay.dyn_ref_targets()
    if folder_overlay.dyn_target_source == nil then
        folder_overlay.dyn_target_source =
            (reaper.GetExtState(EXT_SECTION, 'DynTargetSource') == 'profile') and 'profile' or 'combo'
    end
    if folder_overlay.dyn_target_source ~= 'profile' then return nil end
    folder_overlay.profile_init()
    local cmp = folder_overlay.profile_get_comparison()
    local label = (folder_overlay.profile_compare_mode == 'staged') and 'ticked sources'
        or (folder_overlay.profile_active or 'no preset')
    if not cmp or not cmp.dyn then return { missing = true, label = label } end
    local d = cmp.dyn
    return { s_lo = d[1], s_med = d[2], s_hi = d[3], psr_lo = d[4], psr_med = d[5], psr_hi = d[6],
             label = label }
end

-- Loudness History's visible window: 5s-10min, wheel-zoomed, persisted.
function folder_overlay.lh_window_sec()
    if not folder_overlay.lh_window then
        local v = tonumber(reaper.GetExtState(EXT_SECTION, 'LoudHistSec'))
        folder_overlay.lh_window = (v and v >= 5 and v <= 600) and v or 20
    end
    return folder_overlay.lh_window
end

function folder_overlay.lh_zoom(notches)
    local v = folder_overlay.lh_window_sec() * (1.25 ^ (-notches))
    v = math.max(5, math.min(600, v))
    folder_overlay.lh_window = v
    reaper.SetExtState(EXT_SECTION, 'LoudHistSec', ('%.2f'):format(v), true)
end

-- Spectrogram time span: 1s-60s across the panel, x1.25 per wheel notch,
-- persisted. Default 4s (SGRAM_SCROLL_SECONDS, declared further down).
function folder_overlay.sgram_window_sec()
    if not folder_overlay.sgram_window then
        local v = tonumber(reaper.GetExtState(EXT_SECTION, 'SgramWindowSec'))
        folder_overlay.sgram_window = (v and v >= 1 and v <= 60) and v or 4
    end
    return folder_overlay.sgram_window
end

function folder_overlay.sgram_zoom(notches)
    local v = folder_overlay.sgram_window_sec() * (1.25 ^ (-notches))
    v = math.max(1, math.min(60, v))
    folder_overlay.sgram_window = v
    reaper.SetExtState(EXT_SECTION, 'SgramWindowSec', ('%.2f'):format(v), true)
end

-- Staged sources (and files still waiting to be analysed) survive a
-- script or REAPER restart: saved to persistent ExtState whenever the list
-- or the queue changes. Each source keeps its label, tick state, band
-- levels and loudness stats (not the audio). Text fields are %XX-escaped.
function folder_overlay.profile_esc(str)
    return (tostring(str or ''):gsub('[%%|;,\r\n]', function(ch) return ('%%%02X'):format(ch:byte()) end))
end

function folder_overlay.profile_unesc(str)
    return (str:gsub('%%(%x%x)', function(hx) return string.char(tonumber(hx, 16)) end))
end

function folder_overlay.profile_staged_save()
    local parts = {}
    for i, src in ipairs(folder_overlay.profile_staged or {}) do
        if i > 64 then break end
        local b, d = {}, {}
        if src.band_db then for j, v in ipairs(src.band_db) do b[j] = ('%.4f'):format(v) end end
        if src.dyn then for j = 1, 6 do d[j] = ('%.4f'):format(src.dyn[j]) end end
        parts[#parts + 1] = table.concat({
            folder_overlay.profile_esc(src.label),
            (src.selected == false) and '0' or '1',
            table.concat(b, ','),
            table.concat(d, ','),
            folder_overlay.profile_esc(src.path or ''),
        }, ';')
    end
    reaper.SetExtState(EXT_SECTION, 'ProfileStaged', table.concat(parts, '|'), true)
end

function folder_overlay.profile_staged_load()
    folder_overlay.profile_staged = {}
    local enc = reaper.GetExtState(EXT_SECTION, 'ProfileStaged')
    local nb = #folder_overlay.PROFILE_BANDS_HZ
    for rec in enc:gmatch('[^|]+') do
        local f = {}
        for field in (rec .. ';'):gmatch('([^;]*);') do f[#f + 1] = field end
        if #f >= 4 then
            local band_db, dyn = nil, nil
            local b = {}
            for v in f[3]:gmatch('[^,]+') do b[#b + 1] = tonumber(v) end
            if #b == nb then band_db = b end
            local d = {}
            for v in f[4]:gmatch('[^,]+') do d[#d + 1] = tonumber(v) end
            if #d == 6 then dyn = d end
            local path = f[5] and folder_overlay.profile_unesc(f[5]) or ''
            folder_overlay.profile_staged[#folder_overlay.profile_staged + 1] = {
                label = folder_overlay.profile_unesc(f[1]), selected = (f[2] ~= '0'),
                band_db = band_db, dyn = dyn, path = (path ~= '') and path or nil,
            }
        end
    end
end

-- Files picked but not finished yet (the one being analysed + the rest
-- of the queue). Restored on startup and simply analysed again.
function folder_overlay.profile_queue_save()
    local paths = {}
    local cur = folder_overlay.profile_analyze_current
    if cur and cur.path then paths[#paths + 1] = folder_overlay.profile_esc(cur.path) end
    for _, p in ipairs(folder_overlay.profile_analyze_queue or {}) do
        paths[#paths + 1] = folder_overlay.profile_esc(p)
    end
    reaper.SetExtState(EXT_SECTION, 'ProfileQueue', table.concat(paths, '|'), true)
end

function folder_overlay.profile_queue_restore()
    local enc = reaper.GetExtState(EXT_SECTION, 'ProfileQueue')
    if enc == '' then return end
    local paths = {}
    for p in enc:gmatch('[^|]+') do paths[#paths + 1] = folder_overlay.profile_unesc(p) end
    if #paths > 0 then folder_overlay.profile_analyze_enqueue(paths) end
end

-- A staged source with no 'selected' field counts as ticked.
function folder_overlay.profile_src_is_selected(src)
    return src.selected ~= false
end

-- Power-domain average of the staged sources that are ticked and
-- analysed (an unanalysed file is skipped, not treated as silence);
-- tolerance = dB standard deviation of the sources around it. Read-only
-- and recomputed on every call, so it follows ticking and newly finished
-- analyses. Used by "Save as..." and by the "Ticked staged sources"
-- comparison. nil when nothing qualifies.
function folder_overlay.profile_compute_from_staged()
    local bands = folder_overlay.PROFILE_BANDS_HZ
    local nb = #bands
    local target_db, tol_db = {}, {}
    local any = false
    for i = 1, nb do
        local sum_power, cnt = 0, 0
        local vals = {}
        for _, src in ipairs(folder_overlay.profile_staged) do
            if src.band_db and folder_overlay.profile_src_is_selected(src) then
                local db = src.band_db[i]
                sum_power = sum_power + 10 ^ (db / 10)
                cnt = cnt + 1
                vals[#vals + 1] = db
            end
        end
        if cnt == 0 then
            target_db[i], tol_db[i] = 0, 0
        else
            any = true
            local mean_power = sum_power / cnt
            target_db[i] = 10 * math.log(mean_power, 10)
            if cnt == 1 then
                tol_db[i] = 0
            else
                local mean_db = 0
                for _, v in ipairs(vals) do mean_db = mean_db + v end
                mean_db = mean_db / cnt
                local var = 0
                for _, v in ipairs(vals) do var = var + (v - mean_db) ^ 2 end
                tol_db[i] = math.sqrt(var / cnt)
            end
        end
    end
    if not any then return nil end
    -- Dynamics reference stats: plain average of each percentile across the
    -- ticked sources that have loudness data.
    local dsum, dn = { 0, 0, 0, 0, 0, 0 }, 0
    for _, src in ipairs(folder_overlay.profile_staged) do
        if src.band_db and src.dyn and folder_overlay.profile_src_is_selected(src) then
            for j = 1, 6 do dsum[j] = dsum[j] + src.dyn[j] end
            dn = dn + 1
        end
    end
    local dyn = nil
    if dn > 0 then
        dyn = {}
        for j = 1, 6 do dyn[j] = dsum[j] / dn end
    end
    return { target_db = target_db, tol_db = tol_db, dyn = dyn }
end

function folder_overlay.profile_save_from_staged(name)
    name = name:gsub('[|,:;]', '_')
    if name == '' then return end
    local computed = folder_overlay.profile_compute_from_staged()
    if not computed then return end
    folder_overlay.profile_save_preset(name, computed.target_db, computed.tol_db, computed.dyn)
    -- Remove only the sources that went into this save; the rest stay staged
    -- for another save.
    for i = #folder_overlay.profile_staged, 1, -1 do
        local src = folder_overlay.profile_staged[i]
        if src.band_db and folder_overlay.profile_src_is_selected(src) then
            table.remove(folder_overlay.profile_staged, i)
        end
    end
    folder_overlay.profile_staged_save()
end

-- What Reference, Spectrum's overlay and the Spectrogram strip compare
-- against: the active saved preset, or in "Ticked staged sources" mode a
-- live average of what's ticked. nil when neither is available.
function folder_overlay.profile_get_comparison()
    if folder_overlay.profile_compare_mode == 'staged' then
        return folder_overlay.profile_compute_from_staged()
    end
    return folder_overlay.profile_active and folder_overlay.profiles[folder_overlay.profile_active]
end

function folder_overlay.profile_save_preset(name, target_db, tol_db, dyn)
    if not folder_overlay.profiles[name] then
        folder_overlay.profile_order[#folder_overlay.profile_order + 1] = name
    end
    folder_overlay.profiles[name] = { target_db = target_db, tol_db = tol_db, dyn = dyn }
    folder_overlay.profile_active = name

    if dyn then
        local dp = {}
        for j = 1, 6 do dp[j] = ('%.3f'):format(dyn[j]) end
        reaper.SetExtState(EXT_SECTION, 'ProfileDyn_' .. name, table.concat(dp, ','), true)
    else
        reaper.DeleteExtState(EXT_SECTION, 'ProfileDyn_' .. name, true)
    end

    local parts = {}
    for i = 1, #target_db do
        parts[i] = ('%.3f:%.3f'):format(target_db[i], tol_db[i])
    end
    reaper.SetExtState(EXT_SECTION, 'Profile_' .. name, table.concat(parts, ','), true)
    reaper.SetExtState(EXT_SECTION, 'ProfilePresetNames', table.concat(folder_overlay.profile_order, '|'), true)
    reaper.SetExtState(EXT_SECTION, 'ProfileActive', name, true)
end

function folder_overlay.profile_delete(name)
    if #folder_overlay.profile_order <= 1 then return end
    folder_overlay.profiles[name] = nil
    for i, nm in ipairs(folder_overlay.profile_order) do
        if nm == name then table.remove(folder_overlay.profile_order, i); break end
    end
    reaper.DeleteExtState(EXT_SECTION, 'Profile_' .. name, true)
    reaper.DeleteExtState(EXT_SECTION, 'ProfileDyn_' .. name, true)
    reaper.SetExtState(EXT_SECTION, 'ProfilePresetNames', table.concat(folder_overlay.profile_order, '|'), true)
    if folder_overlay.profile_active == name then
        folder_overlay.profile_active = folder_overlay.profile_order[1]
        reaper.SetExtState(EXT_SECTION, 'ProfileActive', folder_overlay.profile_active or '', true)
    end
end

-- Reference-audio analysis:
--   * the whole track (capped at 20 minutes);
--   * each band = mean FFT power over every bin inside it;
--   * on the master display's scale (helpers above) -- within about 0.6 dB
--     of a simulated master reading from 36Hz up;
--   * short-term loudness (BS.1770 K-weighting per FFT bin, per channel,
--     ~3s windows) and 3s sample-peak PSR, kept as 10th/50th/90th
--     percentiles for Dynamics' reference targets.
-- Uses REAPER's native reaper.array fft_real. profile_fft_selftest() checks
-- its layout on a synthetic signal first and, if anything looks off, falls
-- back to per-band Goertzel (one bin per band, 240 frames spread across the
-- track, no loudness data).
-- Incremental: start() sets up, step() does a time-boxed slice per UI frame
-- (profile_analyze_tick), so REAPER stays responsive.
function folder_overlay.profile_fft_selftest()
    if folder_overlay.fft_test then return folder_overlay.fft_test end
    local res = { ok = false, scale = 1 }
    pcall(function()
        local N = 1024
        local k1, k2, kz = 37, 200, 123
        local t = {}
        for j = 0, N - 1 do
            t[j + 1] = 0.25 + math.cos(2 * math.pi * k1 * j / N) + 0.5 * math.cos(2 * math.pi * k2 * j / N)
        end
        local arr = reaper.new_array(t, N)
        arr.fft_real(N, true)
        local o = arr.table()
        local function pw(k)
            local re, im = o[2 * k + 1], o[2 * k + 2]
            return re * re + im * im
        end
        local p1, p2, pz = pw(k1), pw(k2), pw(kz)
        local dc = o[1]
        -- expected (any overall scale): |X37| : |X200| : |X0| = 1 : 0.5 : 0.5,
        -- and nothing in an unrelated bin.
        if p1 > 0 and math.abs(p2 / p1 - 0.25) < 0.01 and pz < p1 * 1e-8
            and math.abs(math.abs(dc) / math.sqrt(p1) - 0.5) < 0.01 then
            res.ok = true
            res.scale = ((N / 2) ^ 2) / p1
        end
    end)
    folder_overlay.fft_test = res
    return res
end

function folder_overlay.profile_analyze_start(path, label)
    local src = reaper.PCM_Source_CreateFromFileEx(path, true)
    if not src then return nil end

    local ok, state = pcall(function()
        local native_rate = reaper.GetMediaSourceSampleRate(src)
        if not native_rate or native_rate <= 0 then return nil end
        local src_len = reaper.GetMediaSourceLength(src)
        if not src_len or src_len <= 0 then return nil end
        local analyze_len = math.min(src_len, 1200)

        local nb = #folder_overlay.PROFILE_BANDS_HZ
        local nch = math.floor(reaper.GetMediaSourceNumChannels(src) or 1)
        if nch < 1 then nch = 1 end
        if nch > 8 then nch = 8 end

        -- Frame length scales with sample rate so low bands keep ~5-6Hz per bin
        -- (8192 @ 44.1/48k, 16384 @ 88.2/96k).
        local N = 8192
        if native_rate > 64000 then N = 16384 end
        if native_rate > 128000 then N = 32768 end
        local file_total = math.floor(analyze_len * native_rate)
        while N > 256 and N > file_total do N = math.floor(N / 2) end
        if file_total < N then return nil end
        local total_frames = math.max(1, math.floor(file_total / N))

        local st = {
            src = src, nb = nb, nch = nch, FRAME_LEN = N, native_rate = native_rate,
            starttime = 0.0, scanned = 0, eof = false, done = false,
            path = path, label = label or path,
            buf = reaper.new_array(N * nch * 2), power_sum = {},
        }
        for b = 1, nb do st.power_sum[b] = 0 end

        local test = folder_overlay.profile_fft_selftest()
        if test.ok then
            st.mode = 'fft'
            st.fft_scale = test.scale
            st.stride = 1
            st.total_frames_needed = total_frames
            local win, sw2 = {}, 0
            for j = 1, N do
                local v = 0.5 - 0.5 * math.cos(2 * math.pi * (j - 1) / N)
                win[j] = v; sw2 = sw2 + v * v
            end
            st.win, st.sw2 = win, sw2
            st.kl, st.kh = folder_overlay.profile_band_bins(N, native_rate)
            st.k2 = folder_overlay.kweight_mag2_table(N, native_rate)
            -- band-mean power (Hann, N) -> master convention (Hamming, 4096)
            st.conv_db = 10 * math.log(4096 * folder_overlay.master_win_ms() / sw2, 10)
            st.lwin = math.max(1, math.floor(3 * native_rate / N + 0.5))
            st.ring_e, st.ring_p = {}, {}
            st.s_vals, st.psr_vals = {}, {}
        else
            st.mode = 'goertzel'
            st.stride = math.max(1, math.ceil(total_frames / 240))
            st.total_frames_needed = math.floor((total_frames - 1) / st.stride) + 1
            local coeff = {}
            for i = 1, nb do
                local k = math.floor(0.5 + (N * folder_overlay.PROFILE_BANDS_HZ[i]) / native_rate)
                if k < 1 then k = 1 end
                coeff[i] = 2 * math.cos((2 * math.pi / N) * k)
            end
            st.coeff = coeff
            -- one rectangular-window bin -> master convention
            st.conv_db = 10 * math.log(4096 * folder_overlay.master_win_ms() / N, 10)
        end
        return st
    end)

    if not ok or not state then
        reaper.PCM_Source_Destroy(src)
        return nil
    end
    return state
end

-- Processes up to `max_frames` frames, stopping early once `budget_sec`
-- of wall time is used (always at least one frame per call). Returns
-- (done, band_db); state.dyn holds the loudness/PSR stats once done (fft
-- mode only). band_db nil = couldn't be analysed ("(no analysis yet)").
function folder_overlay.profile_analyze_step(state, max_frames, budget_sec)
    if state.done then return true, state.result end
    local t0 = reaper.time_precise()

    local ok = pcall(function()
        local N, nch = state.FRAME_LEN, state.nch
        local min_off = N * nch
        local half = math.floor(N / 2)
        local done_here = 0
        for _ = 1, max_frames do
            if state.scanned >= state.total_frames_needed or state.eof then break end
            if budget_sec and done_here > 0 and (reaper.time_precise() - t0) > budget_sec then break end
            state.buf.clear()
            local peaks = reaper.PCM_Source_GetPeaks(state.src, state.native_rate, state.starttime, nch, N, 0, state.buf)
            local got = peaks and (peaks & 0xfffff) or 0
            if got < N then
                state.eof = true
                break
            end
            -- GetPeaks layout (REAPER doc): tbl[1..N*nch] maximums, then
            -- tbl[N*nch+1..2*N*nch] minimums, each interleaved by channel. At native
            -- rate max == min == the sample.
            local tbl = state.buf.table()
            if state.mode == 'fft' then
                local win = state.win
                local chans = {}
                for ch = 1, nch do chans[ch] = {} end
                local pk = 0
                for j = 1, N do
                    local base = (j - 1) * nch
                    local wj = win[j]
                    for ch = 1, nch do
                        local mx, mn = tbl[base + ch], tbl[min_off + base + ch]
                        local amx = (mx >= 0) and mx or -mx
                        local amn = (mn >= 0) and mn or -mn
                        if amx > pk then pk = amx end
                        if amn > pk then pk = amn end
                        chans[ch][j] = (mx + mn) * 0.5 * wj
                    end
                end
                local scale, k2 = state.fft_scale, state.k2
                local sre, sim = {}, {}
                for k = 1, half - 1 do sre[k] = 0; sim[k] = 0 end
                local e_sum = 0
                for ch = 1, nch do
                    local arr = reaper.new_array(chans[ch], N)
                    arr.fft_real(N, true)
                    local o = arr.table()
                    local e = 0
                    for k = 1, half - 1 do
                        local re, im = o[2 * k + 1], o[2 * k + 2]
                        sre[k] = sre[k] + re
                        sim[k] = sim[k] + im
                        e = e + (re * re + im * im) * k2[k]
                    end
                    -- K-weighted mean square of this channel (Parseval,
                    -- window-power corrected); BS.1770 sums channels.
                    e_sum = e_sum + 2 * e * scale / (N * state.sw2)
                end
                -- Mono (L+R)/2 band-mean power, same as the master's input.
                local inv2 = scale / (nch * nch)
                for b = 1, state.nb do
                    local a0, z0 = state.kl[b], state.kh[b]
                    local acc = 0
                    for k = a0, z0 do acc = acc + sre[k] * sre[k] + sim[k] * sim[k] end
                    state.power_sum[b] = state.power_sum[b] + acc * inv2 / (z0 - a0 + 1)
                end
                -- Short-term loudness and PSR over the last ~3s of frames.
                local re_, rp = state.ring_e, state.ring_p
                re_[#re_ + 1] = e_sum
                rp[#rp + 1] = pk
                if #re_ > state.lwin then
                    table.remove(re_, 1)
                    table.remove(rp, 1)
                end
                if #re_ == state.lwin then
                    local es, pmax = 0, 0
                    for i = 1, #re_ do
                        es = es + re_[i]
                        if rp[i] > pmax then pmax = rp[i] end
                    end
                    local sv = -0.691 + 10 * math.log(es / #re_ + 1e-20, 10)
                    if sv > -70 and pmax > 0 then
                        state.s_vals[#state.s_vals + 1] = sv
                        state.psr_vals[#state.psr_vals + 1] = 20 * math.log(pmax, 10) - sv
                    end
                end
            else
                -- Goertzel fallback: mono mix, one bin per band.
                local inv = 0.5 / nch
                local sig = {}
                for j = 1, N do
                    local base = (j - 1) * nch
                    local acc = 0
                    for ch = 1, nch do
                        acc = acc + tbl[base + ch] + tbl[min_off + base + ch]
                    end
                    sig[j] = acc * inv
                end
                for b = 1, state.nb do
                    local c = state.coeff[b]
                    local s1, s2 = 0, 0
                    for j = 1, N do
                        local s0 = sig[j] + c * s1 - s2
                        s2 = s1
                        s1 = s0
                    end
                    state.power_sum[b] = state.power_sum[b] + (s1 * s1 + s2 * s2 - c * s1 * s2)
                end
            end
            state.scanned = state.scanned + 1
            done_here = done_here + 1
            state.starttime = state.starttime + state.stride * N / state.native_rate
        end
    end)

    if not ok then
        state.done = true
        state.result = nil
        reaper.PCM_Source_Destroy(state.src)
        return true, nil
    end

    if state.scanned >= state.total_frames_needed or state.eof then
        local result = nil
        if state.scanned > 0 then
            result = {}
            for b = 1, state.nb do
                result[b] = 10 * math.log(state.power_sum[b] / state.scanned + 1e-20, 10) + state.conv_db
            end
            if state.mode == 'fft' then
                state.dyn = folder_overlay.dyn_from_lists(state.s_vals, state.psr_vals)
            end
        end
        state.done = true
        state.result = result
        reaper.PCM_Source_Destroy(state.src)
        return true, result
    end

    return false, nil
end

-- Analysis queue: several files picked at once are analysed one at a
-- time, each with its own progress readout.
function folder_overlay.profile_analyze_enqueue(paths)
    folder_overlay.profile_analyze_queue = folder_overlay.profile_analyze_queue or {}
    for _, p in ipairs(paths) do
        folder_overlay.profile_analyze_queue[#folder_overlay.profile_analyze_queue + 1] = p
    end
    if not folder_overlay.profile_analyze_current then
        folder_overlay.profile_analyze_advance_queue()
    end
    folder_overlay.profile_queue_save()
end

function folder_overlay.profile_analyze_advance_queue()
    local queue = folder_overlay.profile_analyze_queue
    if not queue or #queue == 0 then
        folder_overlay.profile_analyze_current = nil
        return
    end
    local path = table.remove(queue, 1)
    local label = path:match('([^/\\]+)$') or path
    local state = folder_overlay.profile_analyze_start(path, label)
    if not state then
        -- Couldn't open the file: stage it as unanalysed and move on to the next.
        folder_overlay.profile_staged[#folder_overlay.profile_staged + 1] =
            { label = label, band_db = nil, selected = true, path = path }
        folder_overlay.profile_staged_save()
        folder_overlay.profile_analyze_advance_queue()
        return
    end
    folder_overlay.profile_analyze_current = state
end

-- Called once per frame from loop() (a no-op when nothing is analysing):
-- advances the current file, stages its result when done, starts the next.
function folder_overlay.profile_analyze_tick()
    local state = folder_overlay.profile_analyze_current
    if not state then return end
    -- Time-boxed (~12ms per UI frame), since frame cost varies with sample
    -- rate and channel count.
    local done, result = folder_overlay.profile_analyze_step(state, 64, 0.012)
    if done then
        folder_overlay.profile_staged[#folder_overlay.profile_staged + 1] =
            { label = state.label, band_db = result, dyn = state.dyn, selected = true, path = state.path }
        folder_overlay.profile_staged_save()
        folder_overlay.profile_analyze_advance_queue()
        folder_overlay.profile_queue_save()
    end
end

-- Compare two saved presets band by band: mean offset, spread, min/max.
-- A small spread means a flat level difference; a large one, a tonal one.
function folder_overlay.profile_compare(name_a, name_b)
    local pa = folder_overlay.profiles[name_a]
    local pb = folder_overlay.profiles[name_b]
    if not pa or not pb then return nil end
    local n = #folder_overlay.PROFILE_BANDS_HZ
    local diffs = {}
    local sum = 0
    for i = 1, n do
        local d = pa.target_db[i] - pb.target_db[i]
        diffs[i] = d
        sum = sum + d
    end
    local mean = sum / n
    local var = 0
    for i = 1, n do
        var = var + (diffs[i] - mean) ^ 2
    end
    local stdev = math.sqrt(var / n)
    local min_d, max_d = diffs[1], diffs[1]
    for i = 2, n do
        if diffs[i] < min_d then min_d = diffs[i] end
        if diffs[i] > max_d then max_d = diffs[i] end
    end
    return { mean = mean, stdev = stdev, min = min_d, max = max_d, diffs = diffs }
end

-- The reference file picker. Run from loop() before the frame starts, not
-- from the button: the dialog blocks REAPER, and a ReaImGui context that
-- isn't used for a defer cycle is destroyed mid-frame.
function folder_overlay.pick_reference_files()
    local picked = {}
    if reaper.APIExists('JS_Dialog_BrowseForOpenFiles') then
        local ext_list = "Audio files\0*.wav;*.mp3;*.flac;*.aif;*.aiff;*.ogg;*.m4a\0All files\0*.*\0\0"
        local ret, filenames = reaper.JS_Dialog_BrowseForOpenFiles(
            'Load reference audio (pick one or more)', '', '', ext_list, true)
        if ret and ret >= 1 and filenames and filenames ~= '' then
            local segs = {}
            for seg in filenames:gmatch('[^%z]+') do segs[#segs + 1] = seg end
            if #segs > 1 and reaper.GetOS():match('^Win') then
                -- Windows multi-select: the first segment is the folder, the rest are
                -- file names in it. Add a separator only if the folder lacks one.
                local folder = segs[1]
                if folder:sub(-1) ~= '\\' and folder:sub(-1) ~= '/' then folder = folder .. '\\' end
                for i = 2, #segs do picked[#picked + 1] = folder .. segs[i] end
            else
                for i = 1, #segs do picked[#picked + 1] = segs[i] end
            end
        end
    else
        -- No js_ReaScriptAPI: single-file picker.
        local ok, fn = reaper.GetUserFileNameForRead('', 'Load reference audio', '')
        if ok then picked[1] = fn end
    end
    if #picked > 0 then
        folder_overlay.profile_analyze_enqueue(picked)
    end
end

-- The shared Profile popover, used by Spectrum, Dynamics and Reference.
function folder_overlay.draw_profile_popover()
    folder_overlay.profile_init()
    reaper.ImGui_Text(ctx, 'Profile (shared: Spectrum + Dynamics)')

    -- Compare against the active saved preset (default) or a live average of
    -- the ticked staged sources.
    if folder_overlay.profile_compare_mode == nil then
        folder_overlay.profile_compare_mode = reaper.GetExtState(EXT_SECTION, 'ProfileCompareMode')
        if folder_overlay.profile_compare_mode == '' then folder_overlay.profile_compare_mode = 'preset' end
    end
    reaper.ImGui_Text(ctx, 'Compare against:')
    reaper.ImGui_SameLine(ctx)
    local cmp_is_preset = (folder_overlay.profile_compare_mode ~= 'staged')
    if cmp_is_preset then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
    if reaper.ImGui_Button(ctx, 'Saved preset') then
        folder_overlay.profile_compare_mode = 'preset'
        reaper.SetExtState(EXT_SECTION, 'ProfileCompareMode', 'preset', true)
    end
    if cmp_is_preset then reaper.ImGui_PopStyleColor(ctx, 1) end
    reaper.ImGui_SameLine(ctx)
    if not cmp_is_preset then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
    if reaper.ImGui_Button(ctx, 'Ticked staged sources') then
        folder_overlay.profile_compare_mode = 'staged'
        reaper.SetExtState(EXT_SECTION, 'ProfileCompareMode', 'staged', true)
    end
    if not cmp_is_preset then reaper.ImGui_PopStyleColor(ctx, 1) end

    if #folder_overlay.profile_order == 0 then
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'No presets yet -- capture from the master')
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'below, then average & save.')
    else
        for _, name in ipairs(folder_overlay.profile_order) do
            reaper.ImGui_PushID(ctx, 'profile_' .. name)
            local active = (folder_overlay.profile_active == name)
            if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
            if reaper.ImGui_Button(ctx, name) then
                folder_overlay.profile_active = name
                reaper.SetExtState(EXT_SECTION, 'ProfileActive', name, true)
            end
            if active then reaper.ImGui_PopStyleColor(ctx, 1) end
            if #folder_overlay.profile_order > 1 then
                reaper.ImGui_SameLine(ctx)
                if reaper.ImGui_Button(ctx, 'x') then
                    folder_overlay.profile_delete(name)
                end
            end
            reaper.ImGui_PopID(ctx)
        end
    end

    reaper.ImGui_Separator(ctx)
    if folder_overlay.profile_capturing then
        local elapsed = reaper.time_precise() - (folder_overlay.profile_capture_start or reaper.time_precise())
        -- '###' pins the ID: the visible text changes every frame (elapsed time),
        -- and a changing ID makes the button unclickable.
        if reaper.ImGui_Button(ctx, ('Stop capture (%.1fs, records while playing)###profstopcap'):format(elapsed)) then
            folder_overlay.profile_stop_capture()
        end
    else
        if reaper.ImGui_Button(ctx, 'Capture from master###profstartcap') then
            folder_overlay.profile_start_capture()
        end
    end
    reaper.ImGui_SameLine(ctx)
    if reaper.ImGui_Button(ctx, 'Load reference audio(s)...') then
        folder_overlay.pick_pending = true
    end

    if folder_overlay.profile_analyze_current then
        reaper.ImGui_Separator(ctx)
        local st = folder_overlay.profile_analyze_current
        local pct = (st.total_frames_needed > 0) and (st.scanned / st.total_frames_needed) or 1.0
        pct = math.max(0, math.min(1, pct))
        reaper.ImGui_Text(ctx, ('Analyzing %s... (%d%%%%)'):format(st.label, math.floor(pct * 100 + 0.5)))
        local avail_w = reaper.ImGui_GetContentRegionAvail(ctx)
        local bar_x, bar_y = reaper.ImGui_GetCursorScreenPos(ctx)
        local bar_w, bar_h = math.max(60, avail_w), 10
        local dl2 = reaper.ImGui_GetWindowDrawList(ctx)
        reaper.ImGui_DrawList_AddRect(dl2, bar_x, bar_y, bar_x + bar_w, bar_y + bar_h, COL_PANEL_BORDER, 2)
        if pct > 0.001 then
            reaper.ImGui_DrawList_AddRectFilled(dl2, bar_x, bar_y, bar_x + bar_w * pct, bar_y + bar_h,
                pack_rgba(DOT2[1], DOT2[2], DOT2[3], 1.0), 2)
        end
        reaper.ImGui_Dummy(ctx, bar_w, bar_h)
        if folder_overlay.profile_analyze_queue and #folder_overlay.profile_analyze_queue > 0 then
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM,
                ('%d more queued'):format(#folder_overlay.profile_analyze_queue))
        end
    end

    if #folder_overlay.profile_staged > 0 then
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Staged sources')
        -- A checkbox per staged source decides whether it goes into the next
        -- save or comparison (default on); [x] removes it from the list.
        for i = #folder_overlay.profile_staged, 1, -1 do
            local src = folder_overlay.profile_staged[i]
            if src.selected == nil then src.selected = true end
            reaper.ImGui_PushID(ctx, 'stage' .. i)
            local schanged, snew = reaper.ImGui_Checkbox(ctx, '##sel', src.selected)
            if schanged then
                src.selected = snew
                folder_overlay.profile_staged_save()
            end
            reaper.ImGui_SameLine(ctx)
            local label = src.label
            if not src.band_db then label = label .. ' (no analysis yet)' end
            if src.dyn then label = label .. ('  [%.1f LUFS, PSR %.1f]'):format(src.dyn[2], src.dyn[5]) end
            reaper.ImGui_Text(ctx, label)
            reaper.ImGui_SameLine(ctx)
            if reaper.ImGui_Button(ctx, 'x') then
                table.remove(folder_overlay.profile_staged, i)
                folder_overlay.profile_staged_save()
            end
            if reaper.ImGui_IsItemHovered(ctx) then
                reaper.ImGui_SetTooltip(ctx, 'Remove from staged sources')
            end
            reaper.ImGui_PopID(ctx)
        end
        local valid_n = 0
        for _, src in ipairs(folder_overlay.profile_staged) do
            if src.band_db and folder_overlay.profile_src_is_selected(src) then valid_n = valid_n + 1 end
        end
        if valid_n > 0 then
            local save_label = (valid_n == 1) and 'Save as...' or ('Average %d -> Save as...'):format(valid_n)
            if reaper.ImGui_Button(ctx, save_label) then
                local ok, nm = reaper.GetUserInputs('Save profile preset', 1, 'Name:', '')
                if ok and nm ~= '' then
                    folder_overlay.profile_save_from_staged(nm)
                end
            end
        else
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Tick at least one analysed source above to save.')
        end
    end

    if #folder_overlay.profile_order >= 2 then
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Compare presets (calibration)')
        for _, name in ipairs(folder_overlay.profile_order) do
            reaper.ImGui_PushID(ctx, 'cmp_' .. name)
            local is_a = (folder_overlay.compare_a == name)
            if is_a then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), pack_rgba(0.95, 0.55, 0.15, 1.0)) end
            if reaper.ImGui_Button(ctx, 'A##cmpa') then
                folder_overlay.compare_a = is_a and nil or name
            end
            if is_a then reaper.ImGui_PopStyleColor(ctx, 1) end
            reaper.ImGui_SameLine(ctx)
            local is_b = (folder_overlay.compare_b == name)
            if is_b then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), pack_rgba(0.30, 0.75, 0.95, 1.0)) end
            if reaper.ImGui_Button(ctx, 'B##cmpb') then
                folder_overlay.compare_b = is_b and nil or name
            end
            if is_b then reaper.ImGui_PopStyleColor(ctx, 1) end
            reaper.ImGui_SameLine(ctx)
            reaper.ImGui_Text(ctx, name)
            reaper.ImGui_PopID(ctx)
        end
        if folder_overlay.compare_a and folder_overlay.compare_b then
            local cmp = folder_overlay.profile_compare(folder_overlay.compare_a, folder_overlay.compare_b)
            if cmp then
                reaper.ImGui_TextColored(ctx, COL_TEXT_DIM,
                    ('A - B mean offset: %+.1fdB  (spread %.1fdB, range %+.1f..%+.1fdB)')
                        :format(cmp.mean, cmp.stdev, cmp.min, cmp.max))
                if cmp.stdev < 1.0 then
                    reaper.ImGui_TextColored(ctx, COL_TEXT_DIM,
                        'Low spread -- reads as a flat scale offset, not a tonal difference.')
                else
                    reaper.ImGui_TextColored(ctx, COL_TEXT_DIM,
                        'Spread is wide -- more than just a flat scale gap between these two.')
                end
            end
        else
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Pick an A and a B preset above to compare.')
        end
    end
end

-- Reference: the master's deviation from the active reference, per Hz,
-- against the reference's tolerance band. Master only.
function folder_overlay.draw_reference_real(dl, sx, sy, w, h, body_hovered, body_active)
    folder_overlay.profile_init()
    local raw = folder_overlay.profile_get_comparison()

    if not raw then
        if folder_overlay.profile_compare_mode == 'staged' then
            center_text(dl, sx + w * 0.5, sy + h * 0.5 - 10, 'No staged sources ticked yet -- tick one or', COL_TEXT_DIM)
            center_text(dl, sx + w * 0.5, sy + h * 0.5 + 6, 'more in Spectrum/Dynamics\' Profile popover.', COL_TEXT_DIM)
        else
            center_text(dl, sx + w * 0.5, sy + h * 0.5 - 10, 'No profile saved yet -- build one from', COL_TEXT_DIM)
            center_text(dl, sx + w * 0.5, sy + h * 0.5 + 6, "Spectrum's or Dynamics' options popover.", COL_TEXT_DIM)
        end
        return
    end

    -- Both curves lightly smoothed across bands; the live side is measured
    -- exactly like the reference (folder_overlay.ref_track) with a
    -- Fast/Slow/Integrate response, and the overall level difference is
    -- removed by default.
    local preset = folder_overlay.profile_smoothed(raw)
    local bands = folder_overlay.PROFILE_BANDS_HZ
    local nb = #bands

    local is_frozen = body_active -- same drag-hold-freezes convention as
    -- every other tile
    local cur_db
    if is_frozen and folder_overlay.ref_frozen_db then
        cur_db = folder_overlay.ref_frozen_db
    else
        local c = folder_overlay.ref_current_db()
        cur_db = c and folder_overlay.profile_smooth_arr(c) or nil
        folder_overlay.ref_frozen_db = cur_db
    end

    -- Same colours as Spectrum's overlay and the Spectrogram strip.
    local rcols = folder_overlay.ref_colours()
    local COL_TOL_BAND = rcols.band
    local COL_ZERO_LINE = rcols.centre
    local COL_GRID = pack_rgba(0.5, 0.52, 0.55, 0.35)
    local COL_NA = pack_rgba(1, 1, 1, 0.04)

    -- A single reference has no spread (tolerance 0), which would make any
    -- deviation at all read red -- give every band at least +/-3dB.
    local TOL_FLOOR = 3.0
    local max_tol = TOL_FLOOR
    for i = 1, nb do
        if preset.tol_db[i] > max_tol then max_tol = preset.tol_db[i] end
    end
    local half_range = math.max(6, math.min(24, max_tol * 2))

    local log_min, log_max = math.log(bands[1]), math.log(bands[nb])
    local function hz_to_x(hz) return sx + ((math.log(hz) - log_min) / (log_max - log_min)) * w end
    local min_hz = folder_overlay.ref_min_valid_hz()

    local ref_label = (folder_overlay.profile_compare_mode == 'staged')
        and 'ticked sources' or tostring(folder_overlay.profile_active)
    local resp = folder_overlay.ref_response or 'slow'
    local resp_label = (resp == 'fast') and 'Fast' or ((resp == 'integrate') and 'Integrate' or 'Slow')

    if not cur_db then
        center_text(dl, sx + w * 0.5, sy + h * 0.5 - 10, 'Press play -- the mix is measured while the', COL_TEXT_DIM)
        center_text(dl, sx + w * 0.5, sy + h * 0.5 + 6, 'transport runs and held when it stops.', COL_TEXT_DIM)
        return
    end

    local match = folder_overlay.ref_level_match_on()
    local offset = match and folder_overlay.ref_level_offset(cur_db, preset.target_db) or 0
    local cur_wrap = { target_db = cur_db, tol_db = cur_db }

    if min_hz > bands[1] then
        local xna = math.min(sx + w, hz_to_x(math.min(bands[nb], min_hz)))
        reaper.ImGui_DrawList_AddRectFilled(dl, sx, sy, xna, sy + h, COL_NA)
    end

    local zero_y = sy + h * 0.5
    local prev_px, prev_dev_y = nil, nil
    local pxA, pxB = math.floor(sx), math.floor(sx + w)
    for px = pxA, pxB do
        local x_norm = (px - sx) / w
        local hz = math.exp(log_min + (log_max - log_min) * x_norm)
        local tgt_val, tol_val = folder_overlay.profile_value_smooth(preset, hz)
        if tol_val < TOL_FLOOR then tol_val = TOL_FLOOR end

        local tol_top_t = math.max(0, math.min(1, (tol_val + half_range) / (2 * half_range)))
        local tol_bot_t = math.max(0, math.min(1, (-tol_val + half_range) / (2 * half_range)))
        reaper.ImGui_DrawList_AddRectFilled(dl, px, sy + h - tol_top_t * h, px + 1, sy + h - tol_bot_t * h, COL_TOL_BAND)

        if hz >= min_hz then
            local cur_val = folder_overlay.profile_value_smooth(cur_wrap, hz)
            local deviation = cur_val - tgt_val - offset
            local dev_clamped = math.max(-half_range, math.min(half_range, deviation))
            local dev_y = sy + h - ((dev_clamped + half_range) / (2 * half_range)) * h
            local tol_top_y = sy + h - tol_top_t * h
            local tol_bot_y = sy + h - tol_bot_t * h
            if dev_y < tol_top_y then
                reaper.ImGui_DrawList_AddRectFilled(dl, px, dev_y, px + 1, tol_top_y, rcols.out)
            elseif dev_y > tol_bot_y then
                reaper.ImGui_DrawList_AddRectFilled(dl, px, tol_bot_y, px + 1, dev_y, rcols.out)
            end
            if prev_px then
                reaper.ImGui_DrawList_AddLine(dl, prev_px, prev_dev_y, px, dev_y, rcols.mix, 2.0)
            end
            prev_px, prev_dev_y = px, dev_y
        end
    end

    reaper.ImGui_DrawList_AddLine(dl, sx, zero_y, sx + w, zero_y, COL_ZERO_LINE, 1.0)

    local freqs = { 100, 1000, 10000 }
    for _, fhz in ipairs(freqs) do
        local fx = hz_to_x(fhz)
        if fx >= sx and fx <= sx + w then
            reaper.ImGui_DrawList_AddLine(dl, fx, sy, fx, sy + h, COL_GRID, 1.0)
            local label = (fhz >= 1000) and ((fhz / 1000) .. 'k') or tostring(fhz)
            reaper.ImGui_DrawList_AddText(dl, fx + 3, sy + h - 16, COL_TEXT_DIM, label)
        end
    end
    -- No text on the plot itself: what it's comparing against, the response,
    -- the level match and the scale are in a tooltip while hovering.
    if body_hovered then
        local sub = match and ('level-matched (mix %+.1f dB vs reference)'):format(offset) or 'absolute level'
        reaper.ImGui_SetTooltip(ctx, ('Reference: %s\nResponse: %s, %s\nScale: +/-%.0f dB'):format(
            ref_label, resp_label, sub, half_range))
    end

    if is_frozen then
        reaper.ImGui_DrawList_AddText(dl, sx + w - 50, sy + 4, COL_ACCENT, 'FREEZE')
    end
end

-- The track picker: every track with a watched TS_TrackProbe, click a row
-- to show/hide it on this panel. Lives in the panel's options popover.
local function draw_spectrum_track_picker(panel)
    panel = panel or 'spec'
    refresh_swatch_tracks()
    if #swatch_tracks == 0 then
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'No TS_TrackProbe found with "Include')
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'in Visualizer Spectrum" ticked on any track.')
        return
    end
    local selected_set = folder_overlay.view_set(panel)
    for idx, t in ipairs(swatch_tracks) do
        reaper.ImGui_PushID(ctx, panel .. 'pick' .. idx)
        reaper.ImGui_ColorButton(ctx, '##c', pack_rgba(t.r, t.g, t.b, 1.0),
            reaper.ImGui_ColorEditFlags_NoTooltip() | reaper.ImGui_ColorEditFlags_NoBorder(), 14, 14)
        reaper.ImGui_SameLine(ctx)
        local is_sel = selected_set[t.guid] == true
        -- Keep the popover open across clicks (multi-select list).
        local clicked = reaper.ImGui_Selectable(ctx, t.name, is_sel, reaper.ImGui_SelectableFlags_NoAutoClosePopups())
        reaper.ImGui_PopID(ctx)
        if clicked then folder_overlay.view_toggle(panel, t.guid) end
    end
end

-- Spectrum / Spectrogram: the master FFT magnitudes TS_Visualizer.jsfx
-- writes (gmem 300000+bin), drawn as TS_Visualizer.lua's
-- draw_spectrum/draw_spectrogram do, plus the per-track overlay above.
local PEAK_LINE_COL = pack_rgba(106/255, 115/255, 124/255, 1.00)
local LINE_COL_PACKED = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], LINE_COL[4])
local FFT_SIZE = 4096 -- matches TS_Visualizer.jsfx's own FFT size; purely
                      -- a display-math constant here (bin <-> Hz mapping),
                      -- not something this script configures.

local NOTE_NAMES = {'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'}
local function freq_to_note(freq)
    if freq <= 0 then return 'N/A' end
    local n = 12 * (math.log(freq / 440, 2)) + 69
    local midi_int = math.floor(n + 0.5)
    local note_idx = (midi_int % 12) + 1
    local octave = math.floor(midi_int / 12) - 1
    return NOTE_NAMES[note_idx] .. octave
end


local function draw_spectrum_real(dl, sx, sy, w, h, body_hovered, body_active)
    local release = reaper.gmem_read(5); if release <= 0 then release = 1.0 end
    local attack  = reaper.gmem_read(4); if attack  <= 0 then attack  = 1.0 end

    local raw_gain = reaper.gmem_read(8)
    local ceil = 100 + (20 - 100) * raw_gain -- spec_ceil_min/max from TS_Visualizer.lua
    local floor = -45                         -- spec_floor_min == spec_floor_max there, always -45
    local range = ceil - floor

    local is_frozen = body_active -- drag-hold freezes, same trade-off as LUFS/Scope/Dynamics above
    -- Time-based, per-bin ballistics over every FFT frame (see
    -- folder_overlay.spec_ballistics).
    local B = folder_overlay.spec_ballistics(is_frozen, body_hovered, attack, release)
    local b_sm, b_pk = B.sm, B.pk

    local srate = reaper.gmem_read(1); if srate <= 0 then srate = 48000 end
    -- Frequency axis 20Hz-20kHz (the reference band's range), at any sample
    -- rate. x = (log k - k_min_log) / k_span; k = exp(k_min_log + x * k_span).
    local max_k = 20000 * FFT_SIZE / srate
    local k_max_log = math.log(max_k)
    local k_min_log = math.log(20 * FFT_SIZE / srate)
    local k_span = k_max_log - k_min_log

    local tilt_db_oct = reaper.gmem_read(1410)
    local k_1khz = 1000 * FFT_SIZE / srate
    local log2_const = math.log(2)

    local pts_x, pts_t, pts_p, pts_logk, np = {}, {}, {}, {}, 0
    local k = math.max(1, math.exp(k_min_log) * 0.97)
    while k <= max_k * 1.03 do
        local k_int = math.floor(k)
        local k_frac = k - k_int

        local s1, s2 = b_sm[k_int] or -140, b_sm[k_int + 1] or -140
        local smooth_db = s1 + (s2 - s1) * k_frac
        local p1, p2 = b_pk[k_int] or -144, b_pk[k_int + 1] or -144
        local peak_db = p1 + (p2 - p1) * k_frac
        local tilt_add = 0
        if tilt_db_oct ~= 0 then
            tilt_add = tilt_db_oct * (math.log(k / k_1khz) / log2_const)
        end
        if smooth_db < -120 then smooth_db = floor - 10 else smooth_db = smooth_db + tilt_add end
        if peak_db < -120 then peak_db = floor - 10 else peak_db = peak_db + tilt_add end

        local t_raw = math.max(0, math.min(1, (smooth_db - floor) / range))

        local pt = math.max(0, math.min(1, (peak_db - floor) / range))

        local log_k = math.log(k)
        local x_norm = (log_k - k_min_log) / k_span
        local dx = sx + x_norm * w

        np = np + 1
        pts_x[np], pts_t[np], pts_p[np], pts_logk[np] = dx, t_raw, pt, log_k

        local step
        if k <= 200 then step = 0.2 else step = k * 0.005 end
        k = k + step
    end

    -- Frequency smoothing in log-frequency space: two box passes (a
    -- triangular window) with the width set in octaves, as TS_TrackProbe
    -- smooths its response. The points aren't evenly spaced in log-frequency,
    -- so the window runs on pts_logk with two pointers (O(n) per pass).
    if spec_smooth_octaves > 0 and np > 1 then
        local half_width = spec_smooth_octaves * 0.5 * log2_const
        local function box_smooth_by_logk(vals)
            local out = {}
            local lo, hi = 1, 1
            local sum, cnt = 0, 0
            for i = 1, np do
                while hi <= np and pts_logk[hi] - pts_logk[i] <= half_width do
                    sum = sum + vals[hi]; cnt = cnt + 1; hi = hi + 1
                end
                while pts_logk[i] - pts_logk[lo] > half_width do
                    sum = sum - vals[lo]; cnt = cnt - 1; lo = lo + 1
                end
                out[i] = sum / cnt
            end
            return out
        end
        pts_t = box_smooth_by_logk(box_smooth_by_logk(pts_t))
        -- The peak-hold trace gets the same smoothing.
        pts_p = box_smooth_by_logk(box_smooth_by_logk(pts_p))
    end

    -- Read every armed track's bands once per frame, not once per pixel.
    local folder_groups = folder_overlay.panel_groups('spec')

    if np > 1 then
        local pxA, pxB = math.floor(sx), math.floor(sx + w)
        local j, prevX, prevY, prevP = 1, nil, nil, nil
        for px = pxA, pxB do
            while j < np - 1 and pts_x[j + 1] < px do j = j + 1 end
            local ta, tp
            if px <= pts_x[1] then
                ta, tp = pts_t[1], pts_p[1]
            elseif px >= pts_x[np] then
                ta, tp = pts_t[np], pts_p[np]
            else
                local xa, xb = pts_x[j], pts_x[j + 1]
                local f = (xb > xa) and (px - xa) / (xb - xa) or 0
                f = math.max(0, math.min(1, f))
                ta = pts_t[j] + (pts_t[j + 1] - pts_t[j]) * f
                tp = pts_p[j] + (pts_p[j + 1] - pts_p[j]) * f
            end

            -- Which armed track, if any, is loudest at this column's Hz, compared
            -- with the other armed tracks (not the master, which is nearly always
            -- louder). Only changes the fill's top colour stop, as in the docked
            -- window.
            local dom_r, dom_g, dom_b = nil, nil, nil
            if folder_groups then
                local x_norm_px = (px - sx) / w
                if x_norm_px >= 0 and x_norm_px <= 1 then
                    local k_val = math.exp(k_min_log + x_norm_px * k_span)
                    local hz = k_val * srate / FFT_SIZE
                    local best_t, best_grp = nil, nil
                    for _, grp in ipairs(folder_groups) do
                        if grp.nb and hz >= grp.lo and hz <= grp.hi then
                            local idx = math.floor(grp.nb * math.log(hz / grp.lo) / grp.ratio)
                            if idx < 0 then idx = 0 elseif idx >= grp.nb then idx = grp.nb - 1 end
                            local bnd = grp.bands[idx + 1]
                            if bnd then
                                local tg = math.max(0, math.min(1, (bnd.db - floor) / range))
                                if not best_t or tg > best_t then best_t, best_grp = tg, grp end
                            end
                        end
                    end
                    if best_grp and best_t >= FOLDER_DOMINANT_MIN_T then
                        dom_r, dom_g, dom_b = best_grp.r, best_grp.g, best_grp.b
                    end
                end
            end

            local cr, cg, cb, ca
            if ta < LERP_MIDPOINT then
                local lt = (ta / LERP_MIDPOINT) ^ LERP_STEEPNESS
                cr = DOT1[1] + (DOT2[1] - DOT1[1]) * lt
                cg = DOT1[2] + (DOT2[2] - DOT1[2]) * lt
                cb = DOT1[3] + (DOT2[3] - DOT1[3]) * lt
                ca = DOT1[4] + (DOT2[4] - DOT1[4]) * lt
            else
                local lt = ((ta - LERP_MIDPOINT) / (1 - LERP_MIDPOINT)) ^ LERP_STEEPNESS
                local strong_r, strong_g, strong_b = DOT3[1], DOT3[2], DOT3[3]
                if dom_r then strong_r, strong_g, strong_b = dom_r, dom_g, dom_b end
                cr = DOT2[1] + (strong_r - DOT2[1]) * lt
                cg = DOT2[2] + (strong_g - DOT2[2]) * lt
                cb = DOT2[3] + (strong_b - DOT2[3]) * lt
                ca = DOT2[4] + (DOT3[4] - DOT2[4]) * lt
            end
            local col = pack_rgba(cr, cg, cb, ca)

            local dy = sy + h - ta * h
            -- Fill as exact 1px rectangles: AddRectFilled has no edge feathering, so
            -- neighbouring columns tile without seams even at low alpha (AddLine
            -- columns showed fine vertical striping).
            reaper.ImGui_DrawList_AddRectFilled(dl, px, dy, px + 1, sy + h, col)

            if prevX then
                local edge_col = pack_rgba(cr + (1 - cr) * 0.30, cg + (1 - cg) * 0.30,
                    cb + (1 - cb) * 0.30, math.min(1.0, ca + 0.35))
                reaper.ImGui_DrawList_AddLine(dl, prevX, prevY, px, dy, edge_col, 1.0)
            end

            -- Peak-hold trace (on/off in the options popover).
            local pdy
            if spec_peak_enabled then
                pdy = sy + h - tp * h
                if prevP then
                    reaper.ImGui_DrawList_AddLine(dl, px - 1, prevP, px, pdy, PEAK_LINE_COL, 1.0)
                end
            end

            prevX, prevY, prevP = px, dy, pdy
        end
    end

    -- Reference band overlay ("Show reference band"), drawn as its own
    -- translucent pass after the curve fill.
    if folder_overlay.spec_show_profile_band == nil then
        folder_overlay.spec_show_profile_band = (reaper.GetExtState(EXT_SECTION, 'SpecShowProfileBand') == '1')
    end
    if folder_overlay.spec_show_profile_band then
        folder_overlay.profile_init()
        local preset = folder_overlay.profile_smoothed(folder_overlay.profile_get_comparison())
        if preset then
            -- The reference range as a soft band, smooth, drawn only between 20Hz and
            -- 20kHz; an orange line for the mix averaged (the same reading as the
            -- Reference tile -- the live curve is too fast to compare with a
            -- whole-song average); red where that line is outside the band.
            -- Follows Spectrum's tilt; with "Match overall level" on (the default)
            -- the band is moved to the mix's level so it shows tonal shape, not
            -- loudness.
            local cdb = folder_overlay.ref_current_db()
            local mix = cdb and folder_overlay.profile_smooth_arr(cdb) or nil
            local ov_offset = 0
            if mix and folder_overlay.ref_level_match_on() then
                ov_offset = folder_overlay.ref_level_offset(mix, preset.target_db)
            end
            local mix_wrap = mix and { target_db = mix, tol_db = mix } or nil
            local min_mix_hz = folder_overlay.ref_min_valid_hz()
            local bands_hz = folder_overlay.PROFILE_BANDS_HZ
            local hz_lo, hz_hi = bands_hz[1], bands_hz[#bands_hz]
            local log2c = math.log(2)
            -- A dark wash dims everything Spectrum already drew so the comparison
            -- reads first; the band is a plain neutral haze; "outside the range" is
            -- one colour both ways (which side of the band the orange line is on says
            -- which way).
            local wash_col = pack_rgba(27 / 255, 31 / 255, 36 / 255, 0.55)
            reaper.ImGui_DrawList_AddRectFilled(dl, sx, sy, sx + w, sy + h, wash_col)
            local rcols = folder_overlay.ref_colours()
            local band_col = rcols.band
            local over_col = rcols.out
            local under_col = over_col
            local mix_col = rcols.mix
            local function y_of_db(dbv)
                local t = math.max(0, math.min(1, (dbv - floor) / range))
                return sy + h - t * h
            end
            local prev_px, prev_top, prev_bot, prev_mix = nil, nil, nil, nil
            local pxA2, pxB2 = math.floor(sx), math.floor(sx + w)
            for px = pxA2, pxB2 do
                local x_norm_p = (px - sx) / w
                local k_p = math.exp(k_min_log + x_norm_p * k_span)
                local hz_p = k_p * srate / FFT_SIZE
                if hz_p >= hz_lo and hz_p <= hz_hi then
                    local tilt_p = tilt_db_oct * (math.log(hz_p / 1000) / log2c)
                    local target_db, tol_db = folder_overlay.profile_value_smooth(preset, hz_p)
                    if tol_db < 3 then tol_db = 3 end
                    target_db = target_db + ov_offset + tilt_p
                    local top_y = y_of_db(target_db + tol_db)
                    local bot_y = y_of_db(target_db - tol_db)
                    reaper.ImGui_DrawList_AddRectFilled(dl, px, top_y, px + 1, bot_y, band_col)
                    local mix_y = nil
                    if mix_wrap and hz_p >= min_mix_hz then
                        local mix_db = folder_overlay.profile_value_smooth(mix_wrap, hz_p) + tilt_p
                        mix_y = y_of_db(mix_db)
                        if mix_y < top_y then
                            reaper.ImGui_DrawList_AddRectFilled(dl, px, mix_y, px + 1, top_y, over_col)
                        elseif mix_y > bot_y then
                            reaper.ImGui_DrawList_AddRectFilled(dl, px, bot_y, px + 1, mix_y, under_col)
                        end
                        -- "Show averaged mix line" toggle; the red fill stays either way.
                        if prev_mix and folder_overlay.spec_mix_line_on() then
                            reaper.ImGui_DrawList_AddLine(dl, prev_px, prev_mix, px, mix_y, mix_col, 2.0)
                        end
                    end
                    prev_px, prev_top, prev_bot, prev_mix = px, top_y, bot_y, mix_y
                end
            end
        end
    end

    local freqs = {100, 1000, 10000}
    local labels = {'100', '1k', '10k'}
    for i, freq in ipairs(freqs) do
        local kf = freq * FFT_SIZE / srate
        if kf > 0 then
            local x_norm = (math.log(kf) - k_min_log) / k_span
            if x_norm > 0 and x_norm < 1 then
                local gx = sx + x_norm * w
                reaper.ImGui_DrawList_AddLine(dl, gx, sy, gx, sy + h, LINE_COL_PACKED, 1.0)
                reaper.ImGui_DrawList_AddText(dl, gx + 2, sy + h - 22, COL_TEXT_DIM, labels[i])
            end
        end
    end

    draw_spectrum_legend(dl, sx, sy, w, h, 'spec')

    if body_hovered then
        local mx, my = reaper.ImGui_GetMousePos(ctx)
        if mx >= sx and mx <= sx + w and my >= sy and my <= sy + h then
            local x_norm = (mx - sx) / w
            local k_val = math.exp(k_min_log + x_norm * k_span)
            local hz = k_val * srate / FFT_SIZE

            local slope_db_oct = reaper.gmem_read(1400)
            if slope_db_oct == 0 then slope_db_oct = 4.5 end
            if slope_db_oct ~= -1 then
                local pivot_t_raw = math.max(0, math.min(1, (sy + h - my) / h))
                local pivot_db = floor + pivot_t_raw * range
                local net_slope_db_oct = slope_db_oct - tilt_db_oct
                local guide_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.3)
                local guide_px, guide_py = nil, nil
                local w_int = math.floor(w)
                for px = 0, w_int do
                    local g_x_norm = px / w
                    local g_k = math.exp(k_min_log + g_x_norm * k_span)
                    local octaves = math.log(g_k / k_val) / log2_const
                    local g_db = pivot_db - net_slope_db_oct * octaves
                    local g_t = math.max(0, math.min(1, (g_db - floor) / range))
                    local g_dy = sy + h - g_t * h
                    local g_dx = sx + px
                    if guide_px then
                        reaper.ImGui_DrawList_AddLine(dl, guide_px, guide_py, g_dx, g_dy, guide_col, 1.0)
                    end
                    guide_px, guide_py = g_dx, g_dy
                end
            end

            local note = freq_to_note(hz)
            local info_text = string.format('%.0f Hz (%s)', hz, note)
            local tw, th = reaper.ImGui_CalcTextSize(ctx, info_text)
            local tx, ty = mx + 10, my - 20
            if tx + tw > sx + w then tx = mx - tw - 10 end
            if ty < sy then ty = my + 20 end
            reaper.ImGui_DrawList_AddRectFilled(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BG)
            reaper.ImGui_DrawList_AddRect(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BORDER)
            reaper.ImGui_DrawList_AddText(dl, tx, ty, COL_TEXT, info_text)

            local cursor_col = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.3)
            reaper.ImGui_DrawList_AddLine(dl, mx, sy, mx, sy + h, cursor_col, 1.0)
        end
    end

    if is_frozen then
        center_text(dl, sx + w - 30, sy + 5, 'FREEZE', pack_rgba(227/255, 219/255, 142/255, 1.0))
    end
end

-- Spectrogram: a scrolling time/frequency picture. Drawn into one image
-- (folder_overlay.sgram_* helpers above), with a rectangle fallback, from a
-- column-history table at a capped resolution. Columns come from the jsfx's
-- 20ms analysis frames; the wheel sets the time span.
local sgram_cols = {}
local sgram_res_w, sgram_res_h = nil, nil
local sgram_last_w, sgram_last_h = nil, nil
local sgram_write_idx = 1
local sgram_filled = 0
local sgram_accum = 0
local sgram_last_time = nil
local SGRAM_SCROLL_SECONDS = 4.0
local SGRAM_MAX_RES_W = 300
local SGRAM_MAX_RES_H = 160
local SGRAM_MIN_HZ = 50

local function draw_spectrogram_real(dl, sx, sy, w, h, body_hovered, body_active)
    if w ~= sgram_last_w or h ~= sgram_last_h then
        sgram_last_w, sgram_last_h = w, h
        sgram_res_w = math.max(2, math.min(SGRAM_MAX_RES_W, math.floor(w)))
        sgram_res_h = math.max(2, math.min(SGRAM_MAX_RES_H, math.floor(h)))
        sgram_cols = {}
        sgram_write_idx = 1
        sgram_filled = 0
        sgram_accum = 0
        folder_overlay.sgram_img_clear = true
    end
    if folder_overlay.sgram_reset_req then
        folder_overlay.sgram_reset_req = false
        sgram_cols = {}
        sgram_write_idx = 1
        sgram_filled = 0
        sgram_accum = 0
        folder_overlay.sgram_img_clear = true
    end

    local is_frozen = body_active
    local srate = reaper.gmem_read(1); if srate <= 0 then srate = 48000 end
    local min_bin = SGRAM_MIN_HZ * FFT_SIZE / srate
    local num_bins = FFT_SIZE / 2
    local bin_range = num_bins - min_bin
    local scale_exponent = 3.0
    -- Per-track tint: which armed track dominates is stored with each column
    -- when it's captured (this is a history, so older columns keep the track
    -- that was dominant then). Same rule as Spectrum: the loudest armed track
    -- on Spectrum's floor/range (floor -45, ceiling from the gain, gmem 8), if
    -- above FOLDER_DOMINANT_MIN_T.
    local sg_raw_gain = reaper.gmem_read(8)
    local sg_ceil = 100 + (20 - 100) * sg_raw_gain -- same formula as Spectrum's own ceil
    local sg_floor = -45
    local sg_range = sg_ceil - sg_floor
    -- The tint is drawn over the base colour by alpha compositing (mixing the
    -- hues directly goes muddy), with alpha rising through the hot half.

    local now = reaper.time_precise()
    if sgram_last_time == nil then sgram_last_time = now end
    local dt = now - sgram_last_time
    sgram_last_time = now

    local lut, hot, lut_comps = folder_overlay.sgram_lut()
    local sg_img = folder_overlay.sgram_ensure_img(sgram_res_w, sgram_res_h)
    if sg_img and folder_overlay.sgram_repaint then
        -- colour mode changed: repaint what's already on screen once
        folder_overlay.sgram_repaint = false
        for slot = 1, sgram_res_w do
            if sgram_cols[slot] then
                folder_overlay.sgram_paint_col(slot - 1, sgram_cols[slot], lut_comps, hot, sgram_res_h)
            end
        end
    end

    if not is_frozen then
        local col_interval = folder_overlay.sgram_window_sec() / sgram_res_w -- wheel-zoomable
        local inserted = 0
        -- Read the armed tracks' bands once per batch of new columns.
        local folder_groups = folder_overlay.panel_groups('sgram')
        local tracks_only = (folder_overlay.sgram_source() == 'tracks')
        local feed = folder_overlay.sgram_feed(dt)
        for _, fr in ipairs(feed) do
        sgram_accum = sgram_accum + fr.dur
        local src_base = fr.base
        while sgram_accum >= col_interval and inserted < sgram_res_w do
            sgram_accum = sgram_accum - col_interval
            inserted = inserted + 1

            local col = {}
            if tracks_only then
                -- Tracks only: master hidden, tracks blended.
                col.pk = folder_overlay.sgram_tracks_column(folder_groups, sgram_res_h, min_bin, bin_range,
                    scale_exponent, srate, FFT_SIZE, sg_floor, sg_range)
                for row = 0, sgram_res_h - 1 do col[row] = 0 end
            else
            if folder_groups then col.domr, col.domg, col.domb = {}, {}, {} end
            for row = 0, sgram_res_h - 1 do
                local norm_y = (sgram_res_h - 1 - row) / sgram_res_h
                local idx_float = min_bin + bin_range * (norm_y ^ scale_exponent)
                local i1 = math.floor(idx_float)
                local tfrac = idx_float - i1
                local i2 = math.min(num_bins - 1, i1 + 1)
                local p1 = reaper.gmem_read(src_base + i1)
                local p2 = reaper.gmem_read(src_base + i2)
                local raw = p1 + (p2 - p1) * tfrac
                if raw < 1e-10 then raw = 1e-10 end
                local db = 20 * math.log(raw, 10)
                -- Store the cell's colour level (0 = blank, 1..64), worked out once here,
                -- so drawing is a table lookup.
                local q = 0
                if db >= -20 then
                    local inten = math.min(1, ((db + 20) + 15) / 60.0)
                    if inten > 0.05 then q = math.max(1, math.ceil(inten * 64)) end
                end
                col[row] = q

                if folder_groups then
                    local hz = idx_float * srate / FFT_SIZE
                    local best_t, best_grp = nil, nil
                    for _, grp in ipairs(folder_groups) do
                        if grp.nb and hz >= grp.lo and hz <= grp.hi then
                            -- Interpolate between the two nearest probe bands (they're much coarser
                            -- than the rows; snapping looked blocky). Bands are centred at
                            -- (i+0.5)/nb (see read_folder_overlay_bands), hence the -0.5.
                            local bidx_f = grp.nb * math.log(hz / grp.lo) / grp.ratio - 0.5
                            local bidx_lo = math.floor(bidx_f)
                            local bfrac = math.max(0, math.min(1, bidx_f - bidx_lo))
                            local bidx_hi = bidx_lo + 1
                            if bidx_lo < 0 then bidx_lo = 0 elseif bidx_lo > grp.nb - 1 then bidx_lo = grp.nb - 1 end
                            if bidx_hi < 0 then bidx_hi = 0 elseif bidx_hi > grp.nb - 1 then bidx_hi = grp.nb - 1 end
                            local bnd_lo, bnd_hi = grp.bands[bidx_lo + 1], grp.bands[bidx_hi + 1]
                            if bnd_lo and bnd_hi then
                                local db_i = bnd_lo.db + (bnd_hi.db - bnd_lo.db) * bfrac
                                local tg = math.max(0, math.min(1, (db_i - sg_floor) / sg_range))
                                if not best_t or tg > best_t then best_t, best_grp = tg, grp end
                            end
                        end
                    end
                    if best_grp and best_t >= FOLDER_DOMINANT_MIN_T then
                        col.domr[row], col.domg[row], col.domb[row] = best_grp.r, best_grp.g, best_grp.b
                    end
                end
            end
            end -- tracks_only / master
            col.src = fr.src
            if folder_overlay.sgram_img then
                folder_overlay.sgram_paint_col(sgram_write_idx - 1, col, lut_comps, hot, sgram_res_h)
            end
            sgram_cols[sgram_write_idx] = col
            sgram_write_idx = sgram_write_idx % sgram_res_w + 1
            sgram_filled = math.min(sgram_filled + 1, sgram_res_w)
        end
        end
    end

    local thresh_db = -20 -- -100 + val_threshold(1.0)*80, both fixed constants in TS_Visualizer.lua
    local gain_boost = 15 -- val_gain(0.25)*60, likewise fixed there
    local block_w = w / sgram_res_w
    local block_h = h / sgram_res_h

    -- Rectangle fallback (when the image isn't available), run-length drawn:
    -- consecutive rows with the same level and tint become one rectangle, and
    -- neighbouring columns from the same analysis frame one wider rectangle.
    -- The per-track tint: hot half only, alpha rising with intensity, on top.
    local drew_img = folder_overlay.sgram_draw_img(dl, sx, sy, w, h, sgram_write_idx, sgram_res_w)
    local age = drew_img and sgram_filled or 0
    while age < sgram_filled do
        -- age 0 = most recently written column (rightmost on screen).
        local slot = ((sgram_write_idx - 1 - age) - 1) % sgram_res_w + 1
        local col = sgram_cols[slot]
        local span = 1
        if col and col.src then
            while age + span < sgram_filled do
                local s2 = ((sgram_write_idx - 1 - (age + span)) - 1) % sgram_res_w + 1
                local c2 = sgram_cols[s2]
                if c2 and c2.src == col.src then span = span + 1 else break end
            end
        end
        if col then
            local x1 = sx + w - age * block_w + 0.5
            local x0 = sx + w - (age + span) * block_w
            if col.pk then
                local row = 0
                while row < sgram_res_h do
                    local v = col.pk[row] or 0
                    local run = 1
                    while row + run < sgram_res_h and (col.pk[row + run] or 0) == v do run = run + 1 end
                    if v ~= 0 then
                        reaper.ImGui_DrawList_AddRectFilled(dl, x0, sy + row * block_h, x1,
                            sy + (row + run) * block_h + 0.5, v)
                    end
                    row = row + run
                end
            else
            local dr_t, dg_t, db_t = col.domr, col.domg, col.domb
            local row = 0
            while row < sgram_res_h do
                local q = col[row] or 0
                local dr = dr_t and dr_t[row]
                local dg = dg_t and dg_t[row]
                local dbb = db_t and db_t[row]
                local run = 1
                while row + run < sgram_res_h do
                    local r2 = row + run
                    if (col[r2] or 0) ~= q then break end
                    if (dr_t and dr_t[r2]) ~= dr then break end
                    if dr and (dg_t[r2] ~= dg or db_t[r2] ~= dbb) then break end
                    run = run + 1
                end
                if q > 0 then
                    local ry = sy + row * block_h
                    local ry2 = ry + run * block_h + 0.5
                    reaper.ImGui_DrawList_AddRectFilled(dl, x0, ry, x1, ry2, lut[q])
                    if hot[q] and dr then
                        reaper.ImGui_DrawList_AddRectFilled(dl, x0, ry, x1, ry2, pack_rgba(dr, dg, dbb, hot[q]))
                    end
                end
                row = row + run
            end
            end -- packed / levels
        end
        age = age + span
    end

    local function draw_freq_line(hz_val, label_text)
        local target_bin = hz_val * FFT_SIZE / srate
        if target_bin < min_bin then return end
        local norm_y = ((target_bin - min_bin) / bin_range) ^ (1 / scale_exponent)
        local line_y = sy + (1 - norm_y) * h
        reaper.ImGui_DrawList_AddLine(dl, sx, line_y, sx + w, line_y,
            pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.5), 1.0)
        reaper.ImGui_DrawList_AddText(dl, sx + 5, line_y - 12, COL_TEXT_DIM, label_text)
    end
    draw_freq_line(10000, '10k')
    draw_freq_line(1000, '1k')
    draw_freq_line(100, '100')

    -- Reference strip at the right edge: per frequency row, neutral where the
    -- averaged mix is inside the reference range, red where it's outside.
    if folder_overlay.sgram_source() == 'tracks' and not folder_overlay.panel_groups('sgram') then
        center_text(dl, sx + w * 0.5, sy + h * 0.45, 'Tracks only: pick tracks in this panel\'s options', COL_TEXT_DIM)
    end
    if folder_overlay.sgram_ref_strip_on() then
        local strip_ok, strip_err = pcall(folder_overlay.draw_ref_strip, dl, sx + w - 10, sy, 10, h, function(py)
            local norm_y = 1 - (py - sy) / h
            if norm_y < 0 then norm_y = 0 end
            return (min_bin + bin_range * (norm_y ^ scale_exponent)) * srate / FFT_SIZE
        end, body_hovered)
        if not strip_ok and not folder_overlay.ref_strip_warned then
            folder_overlay.ref_strip_warned = true
            reaper.ShowConsoleMsg(('TS_Visualizer Modular: spectrogram reference strip error: %s\n'):format(tostring(strip_err)))
        end
    end

    -- Track legend (same function as Spectrum's).
    draw_spectrum_legend(dl, sx, sy, w, h, 'sgram')

    if body_hovered then
        local mx, my = reaper.ImGui_GetMousePos(ctx)
        if mx >= sx and mx <= sx + w and my >= sy and my <= sy + h then
            local norm_y = 1 - (my - sy) / h
            local idx_float = min_bin + bin_range * (norm_y ^ scale_exponent)
            local hz = idx_float * srate / FFT_SIZE
            local note = freq_to_note(hz)
            local info_text = string.format('%.0f Hz (%s)', hz, note)
            local tw, th = reaper.ImGui_CalcTextSize(ctx, info_text)
            local tx, ty = mx + 10, my - 20
            if tx + tw > sx + w then tx = mx - tw - 10 end
            if ty < sy then ty = my + 20 end
            reaper.ImGui_DrawList_AddRectFilled(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BG)
            reaper.ImGui_DrawList_AddRect(dl, tx - 4, ty - 2, tx + tw + 4, ty + th + 2, COL_PANEL_BORDER)
            reaper.ImGui_DrawList_AddText(dl, tx, ty, COL_TEXT, info_text)
            reaper.ImGui_DrawList_AddLine(dl, sx, my, sx + w, my,
                pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 0.3), 1.0)
        end
    end

    if is_frozen then
        center_text(dl, sx + w - 30, sy + 5, 'FREEZE', pack_rgba(227/255, 219/255, 142/255, 1.0))
    end

    local span = folder_overlay.sgram_window_sec()
    local span_txt = (span >= 10) and ('%.0fs'):format(span) or ('%.1fs'):format(span)
    local stw = reaper.ImGui_CalcTextSize(ctx, span_txt)
    reaper.ImGui_DrawList_AddText(dl, sx + w - stw - 6, sy + h - 18, COL_TEXT_DIM, span_txt)
end

----------------------------------------------------------
-- Main loop
----------------------------------------------------------
local locked = false
local want_auto_tile = false
local want_close = false
local start_t = reaper.time_precise()
local render_errors_warned = {} -- module id -> true, once logged (see the real-render dispatch below)

local function draw_placeholder_content(dl, sx, sy, w, h, title)
    -- Placeholder for a panel whose renderer failed (see the render error
    -- log).
    reaper.ImGui_DrawList_AddText(dl, sx + 10, sy + h * 0.5 - 8, COL_TEXT_DIM, title)
    local t = reaper.time_precise() - start_t
    local n = 32
    local prev_x, prev_y
    for i = 0, n do
        local px = sx + 10 + (w - 20) * (i / n)
        local py = sy + h * 0.72 + math.sin(t * 1.6 + i * 0.5) * (h * 0.08)
        if prev_x then
            reaper.ImGui_DrawList_AddLine(dl, prev_x, prev_y, px, py, COL_ACCENT, 1.5)
        end
        prev_x, prev_y = px, py
    end
end

----------------------------------------------------------
-- Titlebar icon buttons, drawn with DrawList primitives (no dependence on
-- the font's character ranges).
----------------------------------------------------------
local ICON_BTN = 22

local function icon_add(dl, x, y, s, col)
    local cx, cy = x + s / 2, y + s / 2
    local r = s * 0.26
    reaper.ImGui_DrawList_AddLine(dl, cx - r, cy, cx + r, cy, col, 1.6)
    reaper.ImGui_DrawList_AddLine(dl, cx, cy - r, cx, cy + r, col, 1.6)
end

local function icon_autotile(dl, x, y, s, col)
    local pad = s * 0.24
    local gap = s * 0.12
    local cell = (s - pad * 2 - gap) / 2
    for row = 0, 1 do
        for colx = 0, 1 do
            local cx = x + pad + colx * (cell + gap)
            local cy = y + pad + row * (cell + gap)
            reaper.ImGui_DrawList_AddRect(dl, cx, cy, cx + cell, cy + cell, col, 1.0, 0, 1.3)
        end
    end
end

local function icon_lock(dl, x, y, s, col, locked_state)
    local body_w, body_h = s * 0.46, s * 0.32
    local bx, by = x + (s - body_w) / 2, y + s * 0.54
    reaper.ImGui_DrawList_AddRect(dl, bx, by, bx + body_w, by + body_h, col, 2.0, 0, 1.4)
    local shackle_r = s * 0.16
    -- Locked: shackle centred and closed. Unlocked: shifted right and
    -- lifted, reading as "open" without needing a second arc segment.
    local shackle_cx = locked_state and (bx + body_w / 2) or (bx + body_w * 0.78)
    local shackle_top = locked_state and (by - shackle_r * 1.05) or (by - shackle_r * 1.6)
    reaper.ImGui_DrawList_PathClear(dl)
    reaper.ImGui_DrawList_PathArcTo(dl, shackle_cx, shackle_top, shackle_r, math.pi, math.pi * 2, 0)
    reaper.ImGui_DrawList_PathStroke(dl, col, 0, 1.4)
end

local function icon_dock(dl, x, y, s, col)
    local pad = s * 0.22
    reaper.ImGui_DrawList_AddRect(dl, x + pad, y + pad, x + s - pad, y + s - pad, col, 2.0, 0, 1.3)
    local strip_h = (s - pad * 2) * 0.32
    reaper.ImGui_DrawList_AddRectFilled(dl, x + pad + 2, y + s - pad - strip_h, x + s - pad - 2, y + s - pad - 2, col, 1.0)
end

local function icon_close_x(dl, x, y, s, col)
    local cx, cy = x + s / 2, y + s / 2
    local r = s * 0.22
    reaper.ImGui_DrawList_AddLine(dl, cx - r, cy - r, cx + r, cy + r, col, 1.6)
    reaper.ImGui_DrawList_AddLine(dl, cx - r, cy + r, cx + r, cy - r, col, 1.6)
end

-- draw_icon(dl, x, y, size, col) draws into the button's box. Returns true
-- the frame the button is clicked. opts.danger: red hover (window close).
local function icon_button(id, draw_icon, opts)
    opts = opts or {}
    local bx, by = reaper.ImGui_GetCursorScreenPos(ctx)
    local clicked = reaper.ImGui_InvisibleButton(ctx, id, ICON_BTN, ICON_BTN)
    local hovered = reaper.ImGui_IsItemHovered(ctx)
    local dl = reaper.ImGui_GetWindowDrawList(ctx)

    if opts.active then
        reaper.ImGui_DrawList_AddRectFilled(dl, bx, by, bx + ICON_BTN, by + ICON_BTN, COL_ACCENT_BG, 4)
    elseif hovered and not opts.disabled then
        local hover_bg = opts.danger and COL_CLOSE_HOVER_BG or COL_HOVER_BG
        reaper.ImGui_DrawList_AddRectFilled(dl, bx, by, bx + ICON_BTN, by + ICON_BTN, hover_bg, 4)
    end

    local col
    if opts.disabled then col = COL_TEXT_DIM
    elseif opts.active then col = COL_ACCENT
    elseif hovered then col = opts.danger and COL_CLOSE_HOVER or COL_TEXT
    else col = COL_TEXT_DIM end
    draw_icon(dl, bx, by, ICON_BTN, col)

    if hovered and opts.tooltip then
        reaper.ImGui_SetTooltip(ctx, opts.tooltip)
    end

    return clicked and not opts.disabled
end

-- Keyboard focus hand-back, as ChannelView's TS_CV_Focus.lua. REAPER's
-- shortcuts (Space, arrows, every Main binding) only run while one of its
-- own windows has OS keyboard focus, so after a click here finishes and
-- nothing here still wants the keyboard (no held button, active item or
-- open popup), focus goes back to the arrange view (js_ReaScriptAPI, or
-- SWS's Focus arrange). Simpler than ChannelView's: this window never
-- selects tracks, opens routing windows or takes text entry.
local FOCUS_ARRANGE_ID = 1000 -- the arrange view's child id in REAPER's main window
local focus_state = {}

-- "js", "sws" or nil: what's available to move focus with.
local function focus_mechanism()
    if reaper.JS_Window_SetFocus and reaper.JS_Window_FindChildByID then return 'js' end
    if reaper.NamedCommandLookup and reaper.NamedCommandLookup('_BR_FOCUS_ARRANGE_WND') ~= 0 then return 'sws' end
    return nil
end

local function focus_to_arrange()
    local how = focus_mechanism()
    if how == 'js' then
        local main = reaper.GetMainHwnd()
        local arrange = reaper.JS_Window_FindChildByID(main, FOCUS_ARRANGE_ID)
        reaper.JS_Window_SetFocus(arrange or main)
        return true
    elseif how == 'sws' then
        reaper.Main_OnCommand(reaper.NamedCommandLookup('_BR_FOCUS_ARRANGE_WND'), 0)
        return true
    end
    return false -- neither js_ReaScriptAPI nor SWS installed: focus just stays here
end

-- One frame of the decision (as TS_CV_Focus.lua's F.step).
-- now.clicked: a mouse button went down over this window this frame.
-- now.busy: the keyboard/mouse is still in use here (held, an item active,
-- or a popup open) -- no hand-back while that holds.
local function focus_step(s, now)
    if now.clicked then s.armed = true end
    -- A popup closing is a hand-back point too (e.g. after picking a
    -- target from the Dynamics popover, the next key should be REAPER's).
    if s.popup_was and not now.popup then s.armed = true end
    s.popup_was = now.popup
    if s.armed and not now.busy then
        s.armed = false
        return true
    end
    return false
end

-- Call once per frame, after everything is drawn, while ctx is current.
local function focus_update()
    local over = reaper.ImGui_IsWindowHovered(ctx, reaper.ImGui_HoveredFlags_AnyWindow()
        | reaper.ImGui_HoveredFlags_AllowWhenBlockedByActiveItem()
        | reaper.ImGui_HoveredFlags_AllowWhenBlockedByPopup())
    local active = reaper.ImGui_IsAnyItemActive(ctx)
    local clicked, held = false, false
    for b = 0, 2 do
        if over and reaper.ImGui_IsMouseClicked(ctx, b) then clicked = true end
        if reaper.ImGui_IsMouseDown(ctx, b) then held = true end
    end
    -- An item becoming active means it was clicked, whatever the hover test
    -- said (by the end of the frame a clicked item is active, which hides the
    -- window from a plain hover test).
    if active and not focus_state.active_was then clicked = true end
    focus_state.active_was = active
    local popup = reaper.ImGui_IsPopupOpen(ctx, '',
        reaper.ImGui_PopupFlags_AnyPopupId() | reaper.ImGui_PopupFlags_AnyPopupLevel())
    local busy = held or popup or active
    if focus_step(focus_state, { clicked = clicked, busy = busy, popup = popup }) then
        focus_to_arrange()
    end
end

-- Per-panel options popover: a module needs an entry in
-- module_has_options and a branch in draw_panel_options.
local function module_has_options(id)
    return id == 'scope' or id == 'spec' or id == 'dyn' or id == 'lufs' or id == 'sgram'
        or id == 'numbers' or id == 'reference' or id == 'corr' or id == 'widthbal' or id == 'vu' or id == 'wfall' or id == 'gonio'
end

-- Button row for the Slope guide / Spectrum tilt pickers (the Editor's
-- SLOPE_VALUES / TILT_VALUES). Writes the same gmem address as the Editor.
local function gmem_option_row(label, addr, values, labels, off_is_zero)
    reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, label)
    local cur = reaper.gmem_read(addr)
    if off_is_zero and cur == 0 then cur = values[3] end -- Slope's own "0 == not yet set" fallback (4.5)
    for i = 1, #values do
        if i > 1 then reaper.ImGui_SameLine(ctx) end
        local active = math.abs(cur - values[i]) < 0.001
        if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, labels[i] .. '##' .. label .. i) then
            reaper.gmem_write(addr, values[i])
        end
        if active then reaper.ImGui_PopStyleColor(ctx, 1) end
    end
end

local function draw_panel_options(p)
    if p.id == 'scope' then
        reaper.ImGui_Text(ctx, 'Window')
        local mode_labels = { 'Free (wheel)', 'Milliseconds', 'Beats' }
        for i = 1, 3 do
            if i > 1 then reaper.ImGui_SameLine(ctx) end
            local active = (scope_time_mode == i)
            if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
            if reaper.ImGui_Button(ctx, mode_labels[i] .. '##tmode' .. i) then
                scope_time_mode = i
                reaper.SetExtState(EXT_SECTION, 'ScopeTimeMode', tostring(i), true)
                scope_lock.anchor = nil
            end
            if active then reaper.ImGui_PopStyleColor(ctx, 1) end
        end

        if scope_time_mode == 2 then
            local changed, new_val = reaper.ImGui_SliderDouble(ctx, 'Length', scope_window_ms, 20, 2000, '%.0f ms')
            if changed then
                scope_window_ms = new_val
                reaper.SetExtState(EXT_SECTION, 'ScopeWindowMs', tostring(scope_window_ms), true)
            end
            local lchanged, lval = reaper.ImGui_Checkbox(ctx, 'Hold window', scope_lock_enabled)
            if lchanged then
                scope_lock_enabled = lval
                reaper.SetExtState(EXT_SECTION, 'ScopeLock', lval and '1' or '0', true)
            end
        elseif scope_time_mode == 3 then
            local changed, new_val = reaper.ImGui_SliderInt(ctx, 'Beats', scope_window_beats, 1, 16)
            if changed then
                scope_window_beats = new_val
                reaper.SetExtState(EXT_SECTION, 'ScopeWindowBeats', tostring(scope_window_beats), true)
            end
            local lchanged, lval = reaper.ImGui_Checkbox(ctx, 'Lock to beat', scope_lock_enabled)
            if lchanged then
                scope_lock_enabled = lval
                reaper.SetExtState(EXT_SECTION, 'ScopeLock', lval and '1' or '0', true)
            end
        else
            local changed, new_val = reaper.ImGui_SliderDouble(ctx, 'Speed', scope_time_scale, 0.25, 4.0, '%.2fx')
            if changed then
                scope_time_scale = new_val
                reaper.SetExtState(EXT_SECTION, 'ScopeTimeScale', tostring(scope_time_scale), true)
            end
            if reaper.ImGui_Button(ctx, 'Reset') then
                scope_time_scale = 1.0
                reaper.SetExtState(EXT_SECTION, 'ScopeTimeScale', '1.0', true)
            end
        end
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, scope_window_readout)
    elseif p.id == 'gonio' then
        folder_overlay.draw_gonio_options()
    elseif p.id == 'spec' then
        gmem_option_row('Slope guide (while hovering)', 1400, { -1, 3.0, 4.5, 6.0 },
            { 'Off', '3', '4.5', '6 dB/oct' }, true)
        gmem_option_row('Spectrum tilt (about 1 kHz)', 1410, { 0, 3.0, 4.5, 6.0 },
            { 'Off', '3', '4.5', '6 dB/oct' }, false)
        reaper.ImGui_Separator(ctx)
        -- gmem 4/5 are the Editor's "Response speed" / "Decay speed" (0.1..1.0,
        -- right-click resets), shared with Symbiote.
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Ballistics (Spectrum + Symbiote)')
        local cur_att = reaper.gmem_read(4); if cur_att <= 0 then cur_att = 1.0 end
        reaper.ImGui_SetNextItemWidth(ctx, 180)
        local achanged, anew = reaper.ImGui_SliderDouble(ctx, 'Response speed', cur_att, 0.1, 1.0, '%.2fx')
        if reaper.ImGui_IsItemClicked(ctx, 1) then achanged, anew = true, 1.0 end
        if achanged then reaper.gmem_write(4, anew) end
        local cur_rel = reaper.gmem_read(5); if cur_rel <= 0 then cur_rel = 1.0 end
        reaper.ImGui_SetNextItemWidth(ctx, 180)
        local rchanged, rnew = reaper.ImGui_SliderDouble(ctx, 'Decay speed', cur_rel, 0.1, 1.0, '%.2fx')
        if reaper.ImGui_IsItemClicked(ctx, 1) then rchanged, rnew = true, 1.0 end
        if rchanged then reaper.gmem_write(5, rnew) end
        do -- what those sliders mean, in real time
            local a_now = reaper.gmem_read(4); if a_now <= 0 then a_now = 1.0 end
            local r_now = reaper.gmem_read(5); if r_now <= 0 then r_now = 1.0 end
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, string.format(
                'Rise %.0f ms, fall %.0f dB/s, peak hold 0.5 s then %.0f dB/s',
                30 / a_now, 36 * r_now, 18 * r_now))
        end
        -- Frequency smoothing: this window's own setting (see draw_spectrum_real's
        -- box_smooth_by_logk).
        reaper.ImGui_SetNextItemWidth(ctx, 180)
        local schanged, snew = reaper.ImGui_SliderDouble(ctx, 'Frequency smoothing', spec_smooth_octaves, 0, 2, '%.2f oct')
        if reaper.ImGui_IsItemClicked(ctx, 1) then schanged, snew = true, SPEC_SMOOTH_OCT_DEFAULT end
        if schanged then
            spec_smooth_octaves = snew
            reaper.SetExtState(EXT_SECTION, 'SpecSmoothOct', tostring(spec_smooth_octaves), true)
        end
        local pchanged, pnew = reaper.ImGui_Checkbox(ctx, 'Show peak-hold line', spec_peak_enabled)
        if pchanged then
            spec_peak_enabled = pnew
            reaper.SetExtState(EXT_SECTION, 'SpecPeakEnabled', pnew and '1' or '0', true)
        end
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, 'Tracks shown on Spectrum')
        draw_spectrum_track_picker('spec')
        reaper.ImGui_Separator(ctx)
        if folder_overlay.spec_show_profile_band == nil then
            folder_overlay.spec_show_profile_band = (reaper.GetExtState(EXT_SECTION, 'SpecShowProfileBand') == '1')
        end
        local bchanged, bnew = reaper.ImGui_Checkbox(ctx, 'Show reference band', folder_overlay.spec_show_profile_band)
        if bchanged then
            folder_overlay.spec_show_profile_band = bnew
            reaper.SetExtState(EXT_SECTION, 'SpecShowProfileBand', bnew and '1' or '0', true)
        end
        if folder_overlay.spec_show_profile_band then
            local lchanged, lnew = reaper.ImGui_Checkbox(ctx, 'Show averaged mix line', folder_overlay.spec_mix_line_on())
            if lchanged then
                folder_overlay.spec_mix_line = lnew
                reaper.SetExtState(EXT_SECTION, 'SpecShowMixLine', lnew and '1' or '0', true)
            end
        end
        folder_overlay.draw_profile_popover()
    elseif p.id == 'dyn' then
        folder_overlay.dyn_ref_targets() -- loads the saved choice
        reaper.ImGui_Text(ctx, 'Targets from:')
        reaper.ImGui_SameLine(ctx)
        local use_ref = (folder_overlay.dyn_target_source == 'profile')
        if not use_ref then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, 'Loudness/Genre##dyntsrc1') then
            folder_overlay.dyn_target_source = 'combo'
            reaper.SetExtState(EXT_SECTION, 'DynTargetSource', 'combo', true)
        end
        if not use_ref then reaper.ImGui_PopStyleColor(ctx, 1) end
        reaper.ImGui_SameLine(ctx)
        if use_ref then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, 'Reference profile##dyntsrc2') then
            folder_overlay.dyn_target_source = 'profile'
            reaper.SetExtState(EXT_SECTION, 'DynTargetSource', 'profile', true)
        end
        if use_ref then reaper.ImGui_PopStyleColor(ctx, 1) end
        if use_ref then
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Bands = where the reference spends 80 percent of')
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'its time (10th-90th percentile of short-term LUFS')
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'and PSR). The cross marks its median.')
        else
            local loud_cur = math.floor(reaper.gmem_read(25) + 0.5)
            local lchanged, lnew = reaper.ImGui_Combo(ctx, 'Loudness', loud_cur, LOUDNESS_TARGET_ITEMS)
            if lchanged then reaper.gmem_write(25, lnew) end
            local genre_cur = math.floor(reaper.gmem_read(26) + 0.5)
            local gchanged, gnew = reaper.ImGui_Combo(ctx, 'Genre', genre_cur, GENRE_TARGET_ITEMS)
            if gchanged then reaper.gmem_write(26, gnew) end
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Same targets as the plugin\'s own Loudness/')
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Genre sliders -- setting them here updates those too.')
        end
        reaper.ImGui_Separator(ctx)
        folder_overlay.draw_profile_popover()
    elseif p.id == 'lufs' then
        reaper.ImGui_Text(ctx, 'Layout')
        local orient_labels = { 'Horizontal', 'Vertical' }
        local orient_values = { 'horizontal', 'vertical' }
        for i = 1, 2 do
            if i > 1 then reaper.ImGui_SameLine(ctx) end
            local active = (lufs_orientation == orient_values[i])
            if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
            if reaper.ImGui_Button(ctx, orient_labels[i] .. '##lufsorient' .. i) then
                lufs_orientation = orient_values[i]
                reaper.SetExtState(EXT_SECTION, 'LufsOrientation', lufs_orientation, true)
            end
            if active then reaper.ImGui_PopStyleColor(ctx, 1) end
        end

        -- Feed groups: put armed tracks in A or B (assigning arms the track).
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, 'Feed groups')
        local name_a, name_b = folder_overlay.get_group_names()
        reaper.ImGui_SetNextItemWidth(ctx, 140)
        local nachanged, nanew = reaper.ImGui_InputText(ctx, 'Group A name', name_a)
        if nachanged then folder_overlay.set_group_name('A', nanew) end
        reaper.ImGui_SetNextItemWidth(ctx, 140)
        local nbchanged, nbnew = reaper.ImGui_InputText(ctx, 'Group B name', name_b)
        if nbchanged then folder_overlay.set_group_name('B', nbnew) end
        reaper.ImGui_Spacing(ctx)

        refresh_swatch_tracks()
        if #swatch_tracks == 0 then
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'No TS_TrackProbe found with "Include')
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'in Visualizer Spectrum" ticked on any track.')
        else
            local members = folder_overlay.get_group_members()
            -- A/B buttons in the groups' tick colours (folder_overlay.draw_readout's
            -- GROUP_COL -- keep the two in step).
            local GROUP_BTN_COL = {
                A = pack_rgba(0.95, 0.55, 0.15, 1.0), -- warm orange
                B = pack_rgba(0.30, 0.75, 0.95, 1.0), -- cool cyan
            }
            for idx, t in ipairs(swatch_tracks) do
                reaper.ImGui_PushID(ctx, 'lufsgrp' .. idx)
                reaper.ImGui_ColorButton(ctx, '##c', pack_rgba(t.r, t.g, t.b, 1.0),
                    reaper.ImGui_ColorEditFlags_NoTooltip() | reaper.ImGui_ColorEditFlags_NoBorder(), 14, 14)
                reaper.ImGui_SameLine(ctx)
                reaper.ImGui_Text(ctx, t.name)
                reaper.ImGui_SameLine(ctx, 160)
                local cur_grp = members[t.guid]
                local a_active = (cur_grp == 'A')
                if a_active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), GROUP_BTN_COL.A) end
                if reaper.ImGui_Button(ctx, 'A') then
                    folder_overlay.set_track_group(t.guid, a_active and nil or 'A')
                end
                if a_active then reaper.ImGui_PopStyleColor(ctx, 1) end
                reaper.ImGui_SameLine(ctx)
                local b_active = (cur_grp == 'B')
                if b_active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), GROUP_BTN_COL.B) end
                if reaper.ImGui_Button(ctx, 'B') then
                    folder_overlay.set_track_group(t.guid, b_active and nil or 'B')
                end
                if b_active then reaper.ImGui_PopStyleColor(ctx, 1) end
                reaper.ImGui_PopID(ctx)
            end
        end
    elseif p.id == 'sgram' then
        folder_overlay.draw_source_buttons('sgram')
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, 'Tracks shown on Spectrogram')
        draw_spectrum_track_picker('sgram')
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, 'Colours:')
        reaper.ImGui_SameLine(ctx)
        local cm_spec = (folder_overlay.sgram_colour_mode() == 'spectrum')
        if cm_spec then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, 'Spectrum colour##sgcol1') then
            folder_overlay.sgram_colour = 'spectrum'
            folder_overlay.sgram_repaint = true
            reaper.SetExtState(EXT_SECTION, 'SgramColourMode', 'spectrum', true)
        end
        if cm_spec then reaper.ImGui_PopStyleColor(ctx, 1) end
        reaper.ImGui_SameLine(ctx)
        if not cm_spec then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
        if reaper.ImGui_Button(ctx, 'Heat gradient##sgcol2') then
            folder_overlay.sgram_colour = 'heat'
            folder_overlay.sgram_repaint = true
            reaper.SetExtState(EXT_SECTION, 'SgramColourMode', 'heat', true)
        end
        if not cm_spec then reaper.ImGui_PopStyleColor(ctx, 1) end
        local schg, snew = reaper.ImGui_Checkbox(ctx, 'Show reference strip (right edge)', folder_overlay.sgram_ref_strip_on())
        if schg then
            folder_overlay.sgram_ref_strip = snew
            reaper.SetExtState(EXT_SECTION, 'SgramRefStrip', snew and '1' or '0', true)
        end
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Red rows = your averaged mix is outside the')
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'reference range at that frequency.')
    elseif p.id == 'numbers' then
        -- Per-cell stat picker, a button row per cell.
        if not folder_overlay.NUMBERS_STATS then
            -- Same bootstrap as draw_numbers_real's: the popover can open before the
            -- panel has drawn.
            folder_overlay.NUMBERS_STATS = {
                { label = 'LUFS-I',      read = function() return reaper.gmem_read(27) end },
                { label = 'True Peak',   read = function() return reaper.gmem_read(28) end },
                { label = 'Momentary',   read = function() return reaper.gmem_read(20) end },
                { label = 'Short-term',  read = function() return reaper.gmem_read(21) end },
                { label = 'Correlation', read = function()
                    return folder_overlay.stereo_values().corr
                end },
            }
        end
        if not folder_overlay.numbers_cells then
            folder_overlay.numbers_cells = { 1, 2, 5, 3 }
            for i = 1, 4 do
                local saved = tonumber(reaper.GetExtState(EXT_SECTION, 'NumbersCell' .. i))
                if saved then folder_overlay.numbers_cells[i] = saved end
            end
        end
        local stats = folder_overlay.NUMBERS_STATS
        for cell_i = 1, 4 do
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Cell ' .. cell_i .. ':')
            for i = 1, #stats do
                if i > 1 then reaper.ImGui_SameLine(ctx) end
                local active = (folder_overlay.numbers_cells[cell_i] == i)
                if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
                if reaper.ImGui_Button(ctx, stats[i].label .. '##numcell' .. cell_i .. '_' .. i) then
                    folder_overlay.numbers_cells[cell_i] = i
                    reaper.SetExtState(EXT_SECTION, 'NumbersCell' .. cell_i, tostring(i), true)
                end
                if active then reaper.ImGui_PopStyleColor(ctx, 1) end
            end
        end
    elseif p.id == 'corr' or p.id == 'widthbal' then
        folder_overlay.draw_stereo_response()
    elseif p.id == 'vu' then
        folder_overlay.draw_vu_options()
    elseif p.id == 'wfall' then
        folder_overlay.draw_source_buttons('wfall')
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, 'Tracks shown on Waterfall')
        if folder_overlay.wf_source() == 'master' then
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, '(coloured over the master where each is loudest)')
        end
        draw_spectrum_track_picker('wfall')
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Mouse wheel over the panel: how much time it covers.')
    elseif p.id == 'reference' then
        -- Master only. How the live mix is averaged, and whether overall level is
        -- removed (the default) so the plot shows tonal shape only.
        reaper.ImGui_Text(ctx, 'Response')
        local rlabels = { 'Fast', 'Slow', 'Integrate' }
        local rvals = { 'fast', 'slow', 'integrate' }
        for i = 1, 3 do
            if i > 1 then reaper.ImGui_SameLine(ctx) end
            local active = (folder_overlay.ref_response == rvals[i])
            if active then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), COL_ACCENT) end
            if reaper.ImGui_Button(ctx, rlabels[i] .. '##refresp' .. i) then
                folder_overlay.ref_response = rvals[i]
                reaper.SetExtState(EXT_SECTION, 'RefResponse', rvals[i], true)
            end
            if active then reaper.ImGui_PopStyleColor(ctx, 1) end
        end
        if folder_overlay.ref_response == 'integrate' then
            reaper.ImGui_SameLine(ctx)
            if reaper.ImGui_Button(ctx, 'Reset##refint') then
                folder_overlay.ref_int_sum, folder_overlay.ref_int_n = nil, 0
            end
        end
        reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Fast ~0.5s, Slow ~3s, Integrate = since play started.')
        local mchanged, mnew = reaper.ImGui_Checkbox(ctx, 'Match overall level', folder_overlay.ref_level_match_on())
        if mchanged then
            folder_overlay.ref_level_match = mnew
            reaper.SetExtState(EXT_SECTION, 'RefLevelMatch', mnew and '1' or '0', true)
        end
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, 'Profile')
        folder_overlay.draw_profile_popover()
    end
end

local function loop()
    if folder_overlay.pick_pending then
        folder_overlay.pick_pending = false
        local ok, err = pcall(folder_overlay.pick_reference_files)
        if not ok then
            reaper.ShowConsoleMsg(('TS_Visualizer Modular: file picker error: %s\n'):format(tostring(err)))
        end
    end
    -- A ReaImGui context lives only while it's used every defer cycle. One
    -- lost anyway (REAPER busy, a modal dialog) is made again, with the
    -- fonts and the Spectrogram image, which belonged to the old one.
    if not reaper.ImGui_ValidatePtr(ctx, 'ImGui_Context*') then
        ctx = reaper.ImGui_CreateContext('TS_Visualizer Modular')
        font_ui = reaper.ImGui_CreateFont('Arial', 13)
        font_label = reaper.ImGui_CreateFont('Arial', 12)
        reaper.ImGui_Attach(ctx, font_ui)
        reaper.ImGui_Attach(ctx, font_label)
        folder_overlay.sgram_img = nil
        folder_overlay.sgram_img_w, folder_overlay.sgram_img_h = nil, nil
        folder_overlay.sgram_repaint = true
    end
    -- Keeps this window's widgets from taking keys that aren't theirs; the
    -- focus hand-back (focus_update) is what gives REAPER its shortcuts.
    reaper.ImGui_SetNextFrameWantCaptureKeyboard(ctx, false)

    folder_overlay.perf_frame()
    local st_ok, st_err = pcall(folder_overlay.stereo_track)
    if not st_ok and not folder_overlay.stereo_warned then
        folder_overlay.stereo_warned = true
        reaper.ShowConsoleMsg(('TS_Visualizer Modular: stereo meter error: %s\n'):format(tostring(st_err)))
    end
    poll_folder_overlay()
    folder_overlay.profile_analyze_tick()
    local rt_ok, rt_err = pcall(folder_overlay.ref_track)
    if not rt_ok and not folder_overlay.ref_track_warned then
        folder_overlay.ref_track_warned = true
        reaper.ShowConsoleMsg(('TS_Visualizer Modular: reference tracking error: %s\n'):format(tostring(rt_err)))
    end

    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_WindowBg(), COL_WINDOW_BG)
    reaper.ImGui_SetNextWindowSize(ctx, 1160, 540, reaper.ImGui_Cond_FirstUseEver())
    -- NoDocking: the window is meant to float free (e.g. on a second monitor).
    local win_flags = reaper.ImGui_WindowFlags_NoTitleBar()
        | reaper.ImGui_WindowFlags_NoCollapse()
        | reaper.ImGui_WindowFlags_NoScrollbar()
        | reaper.ImGui_WindowFlags_NoScrollWithMouse()
        | reaper.ImGui_WindowFlags_NoDocking()

    local visible, open = reaper.ImGui_Begin(ctx, 'TS_Visualizer Modular###TS_Visualizer Undocked', true, win_flags)
    reaper.ImGui_PopStyleColor(ctx, 1)

    if visible then
        reaper.ImGui_PushFont(ctx, font_ui, 13)

        -- Custom slim titlebar; dragging an empty part of it moves the window
        -- (ImGui moves windows on background drag when NoTitleBar is set without
        -- NoMove).
        local title_row_y
        do
            local header_dl = reaper.ImGui_GetWindowDrawList(ctx)
            local dot_x, dot_y = reaper.ImGui_GetCursorScreenPos(ctx)
            title_row_y = dot_y
            reaper.ImGui_DrawList_AddCircleFilled(header_dl, dot_x + 5, dot_y + 8, 4, COL_ACCENT)
            reaper.ImGui_Dummy(ctx, 12, 1)
        end
        reaper.ImGui_SameLine(ctx)
        reaper.ImGui_Text(ctx, 'TS_Visualizer Modular')
        if reaper.ImGui_IsItemHovered(ctx) then
            reaper.ImGui_SetTooltip(ctx, 'Drag, resize and arrange panels freely -- live data from the same plugin as the docked window')
        end

        -- Icon row right-aligned against the titlebar's right edge, positioned in
        -- screen coordinates (GetWindowPos + GetWindowSize), leaving the middle
        -- of the titlebar as a drag area.
        local ICON_GAP = 4
        local N_ICONS = 6
        local icon_row_w = N_ICONS * ICON_BTN + (N_ICONS - 1) * ICON_GAP
        local right_pad = 8
        local win_x, win_y = reaper.ImGui_GetWindowPos(ctx)
        local win_w, win_h = reaper.ImGui_GetWindowSize(ctx)
        local icon_row_x = win_x + win_w - icon_row_w - right_pad
        reaper.ImGui_SetCursorScreenPos(ctx, icon_row_x, title_row_y)

        if icon_button('add', icon_add, {tooltip = 'Add a panel'}) then
            reaper.ImGui_OpenPopup(ctx, 'add_panel_popup')
        end
        if reaper.ImGui_BeginPopup(ctx, 'add_panel_popup') then
            local any_hidden = false
            for _, mod in ipairs(MODULES) do
                if not panel_exists(mod.id) then
                    any_hidden = true
                    if reaper.ImGui_Selectable(ctx, mod.title) then
                        add_panel(mod.id)
                        save_layout()
                    end
                end
            end
            if not any_hidden then
                reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'All panels are visible')
            end
            reaper.ImGui_EndPopup(ctx)
        end

        reaper.ImGui_SameLine(ctx, 0, ICON_GAP)
        if icon_button('autotile', icon_autotile, {tooltip = 'Auto-tile'}) then
            want_auto_tile = true
        end

        reaper.ImGui_SameLine(ctx, 0, ICON_GAP)
        if icon_button('lock', function(dl, x, y, s, col) icon_lock(dl, x, y, s, col, locked) end,
                {active = locked, tooltip = locked and 'Unlock' or 'Lock'}) then
            locked = not locked
        end

        -- Theme menu (hamburger): the settings no tile popover covers -- Hue,
        -- Tint, Sync with ChannelView, Reset, and per-swatch overrides.
        reaper.ImGui_SameLine(ctx, 0, ICON_GAP)
        if icon_button('theme', function(dl, x, y, s, col)
                local bar_w, bar_h = s * 0.68, math.max(1.5, s * 0.11)
                local bx = x + (s - bar_w) / 2
                for i = 0, 2 do
                    local by = y + s * 0.26 + i * (s * 0.24)
                    reaper.ImGui_DrawList_AddLine(dl, bx, by, bx + bar_w, by, col, bar_h)
                end
            end, {tooltip = 'Theme colours (Hue/Tint)'}) then
            reaper.ImGui_OpenPopup(ctx, 'theme_popup')
        end
        if reaper.ImGui_BeginPopup(ctx, 'theme_popup') then
            reaper.ImGui_Text(ctx, 'Theme (Hue / Tint)')
            reaper.ImGui_Spacing(ctx)

            local sync_val = reaper.gmem_read(1490)
            local sync_changed, sync_new = reaper.ImGui_Checkbox(ctx, 'Sync colour with ChannelView', sync_val ~= 0)
            if sync_changed then
                reaper.gmem_write(1490, sync_new and 1 or 0)
                reaper.SetExtState('TS_Visualizer', 'SyncChannelView', sync_new and '1' or '0', true)
            end
            if sync_val ~= 0 then
                reaper.ImGui_TextColored(ctx, COL_TEXT_DIM,
                    (reaper.HasExtState('TS_Palette', 'base_hue') or reaper.HasExtState('TS_ChannelView', 'base_hue'))
                    and 'Following the shared TS Hue/Tint live.'
                    or 'No shared colour set yet -- using the sliders below.')
            end

            local hue_val = reaper.gmem_read(1470)
            reaper.ImGui_SetNextItemWidth(ctx, 220)
            local hue_changed, hue_new = reaper.ImGui_SliderInt(ctx, 'Hue', math.floor(hue_val), 0, 359, '%d\xc2\xb0')
            if hue_changed then
                reaper.gmem_write(1470, hue_new)
                reaper.SetExtState('TS_Visualizer', 'BaseHue', tostring(hue_new), true)
            end

            local tint_val = reaper.gmem_read(1480)
            reaper.ImGui_SetNextItemWidth(ctx, 220)
            local tint_changed, tint_new = reaper.ImGui_SliderDouble(ctx, 'Tint', tint_val, 0.0, 2.0, '%.2f')
            if tint_changed then
                reaper.gmem_write(1480, tint_new)
                reaper.SetExtState('TS_Visualizer', 'Tint', tostring(tint_new), true)
            end

            if reaper.ImGui_Button(ctx, 'Reset Hue/Tint', -1, 24) then
                reaper.gmem_write(1470, 219)
                reaper.gmem_write(1480, 1.0)
                reaper.SetExtState('TS_Visualizer', 'BaseHue', '219', true)
                reaper.SetExtState('TS_Visualizer', 'Tint', '1', true)
                for i, name in ipairs(folder_overlay.role_names) do
                    reaper.gmem_write(1510 + i, 1)
                    reaper.SetExtState('TS_Visualizer', 'FollowHue_' .. name, '1', true)
                end
            end

            -- Per-swatch overrides (as the Editor's ColorEdit): turn a swatch's
            -- Follow off to pick its colour by hand. Reset above turns every Follow
            -- back on, which is all it takes to undo an override.
            reaper.ImGui_Separator(ctx)
            reaper.ImGui_Text(ctx, 'Per-swatch overrides')
            reaper.ImGui_TextColored(ctx, COL_TEXT_DIM, 'Turn Follow off to hand-pick a swatch.')
            local SWATCH_LABELS = {
                'Background', 'Grid & lines', 'Text & labels', 'Weak (zero)',
                'Normal (mid)', 'Strong (peak)', 'Peak line',
            }
            for i, name in ipairs(folder_overlay.role_names) do
                local mem = folder_overlay.role_palette[i].mem
                local sw_follow = reaper.gmem_read(1510 + i)
                reaper.ImGui_PushID(ctx, 'swatch_' .. i)
                if sw_follow ~= 0 then reaper.ImGui_BeginDisabled(ctx) end
                local sr = reaper.gmem_read(mem)
                local sg = reaper.gmem_read(mem + 1)
                local sb = reaper.gmem_read(mem + 2)
                local sa = reaper.gmem_read(mem + 3)
                local spacked = reaper.ImGui_ColorConvertDouble4ToU32(sr, sg, sb, sa)
                local sflags = reaper.ImGui_ColorEditFlags_NoInputs() |
                    reaper.ImGui_ColorEditFlags_AlphaPreviewHalf() | reaper.ImGui_ColorEditFlags_AlphaBar()
                local swchanged, swnew = reaper.ImGui_ColorEdit4(ctx, '##swatch', spacked, sflags)
                if swchanged then
                    local snr, sng, snb, sna = reaper.ImGui_ColorConvertU32ToDouble4(swnew)
                    reaper.gmem_write(mem, snr)
                    reaper.gmem_write(mem + 1, sng)
                    reaper.gmem_write(mem + 2, snb)
                    reaper.gmem_write(mem + 3, sna)
                    -- Saved under the Editor's 'MEM_<addr>' keys; palette_bootstrap()
                    -- reloads them on startup.
                    reaper.SetExtState('TS_Visualizer', 'MEM_' .. mem, tostring(snr), true)
                    reaper.SetExtState('TS_Visualizer', 'MEM_' .. (mem + 1), tostring(sng), true)
                    reaper.SetExtState('TS_Visualizer', 'MEM_' .. (mem + 2), tostring(snb), true)
                    reaper.SetExtState('TS_Visualizer', 'MEM_' .. (mem + 3), tostring(sna), true)
                end
                if sw_follow ~= 0 then reaper.ImGui_EndDisabled(ctx) end
                reaper.ImGui_SameLine(ctx, 0, 6)
                local sfchanged, sfnew = reaper.ImGui_Checkbox(ctx, 'Follow', sw_follow ~= 0)
                if sfchanged then
                    reaper.gmem_write(1510 + i, sfnew and 1 or 0)
                    reaper.SetExtState('TS_Visualizer', 'FollowHue_' .. name, sfnew and '1' or '0', true)
                end
                reaper.ImGui_SameLine(ctx, 0, 6)
                reaper.ImGui_Text(ctx, SWATCH_LABELS[i])
                reaper.ImGui_PopID(ctx)
            end

            reaper.ImGui_EndPopup(ctx)
        end

        reaper.ImGui_SameLine(ctx, 0, ICON_GAP)
        icon_button('dock', icon_dock, {disabled = true, tooltip = 'Dock to REAPER -- coming soon'})

        reaper.ImGui_SameLine(ctx, 0, ICON_GAP)
        if icon_button('closewin', icon_close_x, {tooltip = 'Close', danger = true}) then
            want_close = true
        end

        reaper.ImGui_PopFont(ctx)

        -- Canvas: a child window used as an absolutely positioned drawing and
        -- hit-testing surface.
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ChildBg(), COL_WINDOW_BG)
        local child_visible = reaper.ImGui_BeginChild(ctx, 'canvas', 0, 0,
            reaper.ImGui_ChildFlags_None(),
            reaper.ImGui_WindowFlags_NoScrollbar() | reaper.ImGui_WindowFlags_NoScrollWithMouse())

        if child_visible then
            local ox, oy = reaper.ImGui_GetCursorScreenPos(ctx)
            local cw, ch = reaper.ImGui_GetContentRegionAvail(ctx)
            local dl = reaper.ImGui_GetWindowDrawList(ctx)

            -- Live theme colours, once a frame: compute the palette
            -- (folder_overlay.sync_and_build_palette) and copy the roles into
            -- DOT1/DOT2/DOT3/LINE_COL/PEAK_LINE_COL. Skipped while gmem 1003 (bg alpha)
            -- is still 0, so the defaults stay rather than going to zeros.
            local pal_ok, pal_err = pcall(folder_overlay.sync_and_build_palette)
            if not pal_ok and not render_errors_warned['palette'] then
                render_errors_warned['palette'] = true
                reaper.ShowConsoleMsg(('TS_Visualizer Modular: palette error: %s\n'):format(tostring(pal_err)))
            end
            if reaper.gmem_read(1003) ~= 0 then
                -- LINE_COL follows the "text" role (gmem 1020): everything drawn with it
                -- here is a guide, cursor, legend or border meant to be seen, not the
                -- docked window's barely-there background grid.
                LINE_COL[1], LINE_COL[2], LINE_COL[3], LINE_COL[4] =
                    reaper.gmem_read(1020), reaper.gmem_read(1021), reaper.gmem_read(1022), reaper.gmem_read(1023)
                DOT1[1], DOT1[2], DOT1[3], DOT1[4] =
                    reaper.gmem_read(1030), reaper.gmem_read(1031), reaper.gmem_read(1032), reaper.gmem_read(1033)
                DOT2[1], DOT2[2], DOT2[3], DOT2[4] =
                    reaper.gmem_read(1040), reaper.gmem_read(1041), reaper.gmem_read(1042), reaper.gmem_read(1043)
                DOT3[1], DOT3[2], DOT3[3], DOT3[4] =
                    reaper.gmem_read(1050), reaper.gmem_read(1051), reaper.gmem_read(1052), reaper.gmem_read(1053)
                PEAK_LINE_COL = pack_rgba(reaper.gmem_read(1060), reaper.gmem_read(1061),
                    reaper.gmem_read(1062), reaper.gmem_read(1063))
                -- LINE_COL_PACKED is a cached pack of LINE_COL (Spectrum's frequency
                -- gridlines read it), so refresh it too.
                LINE_COL_PACKED = pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], LINE_COL[4])
            end

            if want_auto_tile then
                auto_tile(cw, ch)
                want_auto_tile = false
            end

            local snap_x, snap_y = nil, nil
            local to_close = nil
            local bring_front_id = nil -- applied after the loop: mutating
                                        -- `panels` mid-ipairs is unsafe

            for idx, p in ipairs(panels) do
                local sx, sy = ox + p.x, oy + p.y

                -- Body: drag to move. SetNextItemAllowOverlap lets the grip and close
                -- buttons submitted after it (inside its rect) win hover and clicks there.
                reaper.ImGui_PushID(ctx, p.id)
                reaper.ImGui_SetCursorScreenPos(ctx, sx, sy)
                reaper.ImGui_SetNextItemAllowOverlap(ctx)
                reaper.ImGui_InvisibleButton(ctx, 'body', p.w, p.h)
                local body_hovered = reaper.ImGui_IsItemHovered(ctx)
                local body_active = reaper.ImGui_IsItemActive(ctx)
                if reaper.ImGui_IsItemActivated(ctx) then
                    p.drag_start_x, p.drag_start_y = p.x, p.y
                    bring_front_id = p.id
                end
                if body_active and not locked then
                    local dx, dy = reaper.ImGui_GetMouseDragDelta(ctx, 0, 1.0)
                    local nx, ny = p.drag_start_x + dx, p.drag_start_y + dy
                    nx = math.max(0, math.min(cw - p.w, nx))
                    ny = math.max(0, math.min(ch - p.h, ny))
                    local sxv, syv
                    nx, ny, sxv, syv = apply_snap_drag(p, nx, ny, cw, ch)
                    p.x, p.y = nx, ny
                    if sxv then snap_x = sxv end
                    if syv then snap_y = syv end
                end
                if reaper.ImGui_IsItemDeactivated(ctx) then save_layout() end

                -- Resize grip (checked after the body, so it wins the
                -- overlap at the corner).
                reaper.ImGui_SetCursorScreenPos(ctx, sx + p.w - GRIP, sy + p.h - GRIP)
                reaper.ImGui_InvisibleButton(ctx, 'grip', GRIP, GRIP)
                local grip_hovered = reaper.ImGui_IsItemHovered(ctx)
                local grip_active = reaper.ImGui_IsItemActive(ctx)
                if reaper.ImGui_IsItemActivated(ctx) then
                    p.rs_start_w, p.rs_start_h = p.w, p.h
                    bring_front_id = p.id
                end
                if grip_active and not locked then
                    local dx, dy = reaper.ImGui_GetMouseDragDelta(ctx, 0, 1.0)
                    local nw = math.max(MIN_W, p.rs_start_w + dx)
                    local nh = math.max(MIN_H, p.rs_start_h + dy)
                    nw = math.min(nw, cw - p.x)
                    nh = math.min(nh, ch - p.y)
                    local sxv, syv
                    nw, nh, sxv, syv = apply_snap_resize(p, nw, nh, cw, ch)
                    p.w, p.h = nw, nh
                    if sxv then snap_x = sxv end
                    if syv then snap_y = syv end
                end
                if reaper.ImGui_IsItemDeactivated(ctx) then save_layout() end
                if grip_hovered or grip_active then
                    reaper.ImGui_SetMouseCursor(ctx, reaper.ImGui_MouseCursor_ResizeNWSE())
                end

                -- Close button: always submitted (only its drawing depends on hover).
                -- AllowOverlap items take an extra frame to accept hover, so gating the
                -- submit on hover made it flicker and miss clicks.
                local close_w = 16

                -- Options ("...") button, one slot left of close, for modules that have
                -- options.
                local has_opts = module_has_options(p.id)
                local opts_w = 16
                local opts_clicked, opts_hovered, opts_active = false, false, false
                if has_opts then
                    reaper.ImGui_SetCursorScreenPos(ctx, sx + p.w - close_w - 4 - opts_w - 4, sy + 3)
                    opts_clicked = reaper.ImGui_InvisibleButton(ctx, 'opts', opts_w, opts_w)
                    opts_hovered = reaper.ImGui_IsItemHovered(ctx)
                    opts_active = reaper.ImGui_IsItemActive(ctx)
                end

                reaper.ImGui_SetCursorScreenPos(ctx, sx + p.w - close_w - 4, sy + 3)
                local close_clicked = reaper.ImGui_InvisibleButton(ctx, 'close', close_w, close_w)
                local close_hovered = reaper.ImGui_IsItemHovered(ctx)
                local close_active = reaper.ImGui_IsItemActive(ctx)
                reaper.ImGui_PopID(ctx)

                if close_clicked then to_close = p.id end

                local hovered_any = body_hovered or body_active or grip_hovered or grip_active
                    or close_hovered or close_active or opts_hovered or opts_active

                -- The header chrome shows only when the mouse is over the header strip
                -- (or one of its buttons is hovered, or a drag/resize is underway); the
                -- border highlight and drag area still use the whole tile.
                local mx, my = reaper.ImGui_GetMousePos(ctx)
                local header_hovered = (mx >= sx and mx <= sx + p.w and my >= sy and my <= sy + HOVER_STRIP_H)
                    or close_hovered or close_active or opts_hovered or opts_active
                    or body_active or grip_active

                if has_opts and opts_clicked then
                    reaper.ImGui_OpenPopup(ctx, 'panel_options_' .. p.id)
                    reaper.ImGui_SetNextWindowPos(ctx, sx + 8, sy + HOVER_STRIP_H, reaper.ImGui_Cond_Appearing())
                end

                -- Draw: body fill + border (brighter border on hover).
                reaper.ImGui_DrawList_AddRectFilled(dl, sx, sy, sx + p.w, sy + p.h, COL_PANEL_BG, 4)
                reaper.ImGui_DrawList_AddRect(dl, sx, sy, sx + p.w, sy + p.h,
                    hovered_any and COL_PANEL_BORDER_HOVER or COL_PANEL_BORDER, 4)

                -- Mouse wheel over a tile: gain/zoom for Gonio (gmem 2), Symbiote (6),
                -- Scope (7) and Spectrum (8), same addresses and step as the docked
                -- window, so both windows share the value; time span for Loudness History,
                -- Spectrogram and Waterfall. ImGui's wheel delta is in whole notches.
                -- pcall-wrapped and logged once.
                local wheel_ok, wheel_err = pcall(function()
                    if body_hovered then
                        if p.id == 'loudhist' then
                            local wv = reaper.ImGui_GetMouseWheel(ctx)
                            if wv and wv ~= 0 then folder_overlay.lh_zoom(wv) end
                        elseif p.id == 'sgram' then
                            local wv = reaper.ImGui_GetMouseWheel(ctx)
                            if wv and wv ~= 0 then folder_overlay.sgram_zoom(wv) end
                        elseif p.id == 'wfall' then
                            local wv = reaper.ImGui_GetMouseWheel(ctx)
                            if wv and wv ~= 0 then folder_overlay.wf_zoom(wv) end
                        end
                        local wgmem = (p.id == 'gonio' and 2) or (p.id == 'symb' and 6)
                            or (p.id == 'scope' and 7) or (p.id == 'spec' and 8) or nil
                        if wgmem then
                            local wheel_val = reaper.ImGui_GetMouseWheel(ctx)
                            if wheel_val and wheel_val ~= 0 then
                                local change = wheel_val * 0.02
                                if math.abs(change) < 0.01 then change = (change > 0) and 0.02 or -0.02 end
                                local cur = math.max(0.0, math.min(1.0, reaper.gmem_read(wgmem) + change))
                                reaper.gmem_write(wgmem, cur)
                            end
                        end
                    end
                end)
                if not wheel_ok and not render_errors_warned[p.id .. '_wheel'] then
                    render_errors_warned[p.id .. '_wheel'] = true
                    reaper.ShowConsoleMsg(('TS_Visualizer Modular: %s wheel gain/zoom error: %s\n')
                        :format(p.id, tostring(wheel_err)))
                end

                -- Gain/zoom readout while hovering (the 0..1 gmem value as a percentage).
                local rgmem = (p.id == 'gonio' and 2) or (p.id == 'symb' and 6)
                    or (p.id == 'scope' and 7) or (p.id == 'spec' and 8) or nil
                if rgmem and body_hovered then
                    local rpct = math.floor(reaper.gmem_read(rgmem) * 100 + 0.5)
                    local rlabel = (p.id == 'scope') and 'Zoom' or 'Gain'
                    local rtext = ('%s: %d%%'):format(rlabel, rpct)
                    reaper.ImGui_DrawList_AddText(dl, sx + 6, sy + p.h - 18,
                        pack_rgba(LINE_COL[1], LINE_COL[2], LINE_COL[3], 1.0), rtext)
                end

                -- Render dispatch. Each renderer is pcall-wrapped: a failure falls back to
                -- the placeholder for that tile only and is logged once per module.
                local perf_t0 = reaper.time_precise()
                local drew_real, draw_err = false, nil
                if p.id == 'lufs' then
                    drew_real, draw_err = pcall(draw_lufs_real, dl, sx, sy, p.w, p.h, body_active)
                    -- Feed-groups readout, its own pcall on top of whichever layout drew.
                    if drew_real then
                        local readout_ok, readout_err = pcall(folder_overlay.draw_readout, dl, sx, sy, p.w, p.h)
                        if not readout_ok and not render_errors_warned['lufs_readout'] then
                            render_errors_warned['lufs_readout'] = true
                            reaper.ShowConsoleMsg(('TS_Visualizer Modular: lufs feed-group readout error: %s\n')
                                :format(tostring(readout_err)))
                        end
                    end
                elseif p.id == 'gonio' then
                    local gain = LIVE_G_GAIN_MIN + (LIVE_G_GAIN_MAX - LIVE_G_GAIN_MIN) * reaper.gmem_read(2)
                    local cok, cvals = pcall(folder_overlay.stereo_values)
                    drew_real, draw_err = pcall(draw_gonio_real, dl, sx, sy, p.w, p.h, gain, body_hovered, cok and cvals.corr or nil,
                        folder_overlay.gonio_persist())
                elseif p.id == 'symb' then
                    local gain = LIVE_G_GAIN_MIN + (LIVE_G_GAIN_MAX - LIVE_G_GAIN_MIN) * reaper.gmem_read(6)
                    drew_real, draw_err = pcall(draw_symbiote_real, dl, sx, sy, p.w, p.h, gain)
                elseif p.id == 'scope' then
                    local zoom = LIVE_ZOOM_MIN + (LIVE_ZOOM_MAX - LIVE_ZOOM_MIN) * reaper.gmem_read(7)
                    drew_real, draw_err = pcall(draw_scope_real, dl, sx, sy, p.w, p.h, zoom, body_hovered, body_active)
                elseif p.id == 'dyn' then
                    local dref_ok, dref = pcall(folder_overlay.dyn_ref_targets)
                    if not dref_ok then dref = nil end
                    drew_real, draw_err = pcall(draw_dynamics_real, dl, sx, sy, p.w, p.h, body_hovered, dref)
                elseif p.id == 'spec' then
                    drew_real, draw_err = pcall(draw_spectrum_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'sgram' then
                    drew_real, draw_err = pcall(draw_spectrogram_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'corr' then
                    drew_real, draw_err = pcall(folder_overlay.draw_correlation_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'loudhist' then
                    drew_real, draw_err = pcall(folder_overlay.draw_loudness_history_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'numbers' then
                    drew_real, draw_err = pcall(folder_overlay.draw_numbers_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'widthbal' then
                    drew_real, draw_err = pcall(folder_overlay.draw_width_balance_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'reference' then
                    drew_real, draw_err = pcall(folder_overlay.draw_reference_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'vu' then
                    drew_real, draw_err = pcall(folder_overlay.draw_vu_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                elseif p.id == 'wfall' then
                    drew_real, draw_err = pcall(folder_overlay.draw_wfall_real, dl, sx, sy, p.w, p.h, body_hovered, body_active)
                    if drew_real then pcall(draw_spectrum_legend, dl, sx, sy, p.w, p.h, 'wfall') end
                end
                folder_overlay.perf_tile(p.id, reaper.time_precise() - perf_t0)
                if draw_err and not render_errors_warned[p.id] then
                    render_errors_warned[p.id] = true
                    reaper.ShowConsoleMsg(('TS_Visualizer Modular: %s render error, showing placeholder instead: %s\n')
                        :format(p.id, tostring(draw_err)))
                end
                if p.id == 'lufs' or p.id == 'gonio' or p.id == 'symb' or p.id == 'scope' or p.id == 'dyn'
                    or p.id == 'spec' or p.id == 'sgram' or p.id == 'corr' or p.id == 'loudhist'
                    or p.id == 'numbers' or p.id == 'widthbal' or p.id == 'reference' or p.id == 'vu' or p.id == 'wfall' then
                    if not drew_real then
                        draw_placeholder_content(dl, sx, sy, p.w, p.h, p.title)
                    end
                else
                    draw_placeholder_content(dl, sx, sy, p.w, p.h, p.title)
                end

                -- Hover-reveal chrome: title + close, only while the mouse is near the
                -- header strip (or a drag/resize is underway).
                if header_hovered then
                    reaper.ImGui_DrawList_AddRectFilled(dl, sx, sy, sx + p.w, sy + HOVER_STRIP_H, COL_OVERLAY_BG, 4,
                        reaper.ImGui_DrawFlags_RoundCornersTop())
                    reaper.ImGui_DrawList_AddText(dl, sx + 8, sy + 4, COL_TEXT, p.title)
                    -- Close glyph as crossed lines, red fill behind it on hover.
                    if close_hovered then
                        reaper.ImGui_DrawList_AddRectFilled(dl, sx + p.w - close_w - 4, sy + 3,
                            sx + p.w - 4, sy + 3 + close_w, COL_CLOSE_HOVER_BG, 3)
                    end
                    local cx, cy = sx + p.w - 4 - 8, sy + 3 + 8
                    local close_col = close_hovered and COL_CLOSE_HOVER or COL_TEXT_DIM
                    reaper.ImGui_DrawList_AddLine(dl, cx - 4, cy - 4, cx + 4, cy + 4, close_col, 1.3)
                    reaper.ImGui_DrawList_AddLine(dl, cx - 4, cy + 4, cx + 4, cy - 4, close_col, 1.3)

                    if has_opts then
                        local ox1 = sx + p.w - close_w - 4 - opts_w - 4
                        if opts_hovered then
                            reaper.ImGui_DrawList_AddRectFilled(dl, ox1, sy + 3, ox1 + opts_w, sy + 3 + opts_w,
                                COL_HOVER_BG, 3)
                        end
                        local dot_col = opts_hovered and COL_TEXT or COL_TEXT_DIM
                        local dcy = sy + 3 + opts_w * 0.5
                        for di = -1, 1 do
                            reaper.ImGui_DrawList_AddCircleFilled(dl, ox1 + opts_w * 0.5 + di * 5, dcy, 1.4, dot_col)
                        end
                    end
                end

                -- Resize-grip glyph, same hover condition.
                if hovered_any then
                    reaper.ImGui_DrawList_AddLine(dl, sx + p.w - 2, sy + p.h - 8, sx + p.w - 8, sy + p.h - 2, COL_TEXT_DIM, 1.0)
                    reaper.ImGui_DrawList_AddLine(dl, sx + p.w - 2, sy + p.h - 4, sx + p.w - 4, sy + p.h - 2, COL_TEXT_DIM, 1.0)
                end

                -- Options popover body: not gated on hover, so it stays open while the
                -- mouse is on the popup.
                if has_opts and reaper.ImGui_BeginPopup(ctx, 'panel_options_' .. p.id) then
                    draw_panel_options(p)
                    reaper.ImGui_EndPopup(ctx)
                end
            end

            if bring_front_id then
                for _, q in ipairs(panels) do
                    if q.id == bring_front_id then bring_to_front(q); break end
                end
            end

            if to_close then
                remove_panel(to_close)
                save_layout()
            end

            -- Snap guide lines, drawn last (on top of every panel).
            if snap_x then
                reaper.ImGui_DrawList_AddLine(dl, ox + snap_x, oy, ox + snap_x, oy + ch, COL_ACCENT, 1.0)
            end
            if snap_y then
                reaper.ImGui_DrawList_AddLine(dl, ox, oy + snap_y, ox + cw, oy + snap_y, COL_ACCENT, 1.0)
            end
        end
        reaper.ImGui_EndChild(ctx)
        reaper.ImGui_PopStyleColor(ctx, 1)

        reaper.ImGui_End(ctx)

        -- After everything this frame drew, while ctx is still current.
        focus_update()
    end

    if open and not want_close then
        reaper.defer(loop)
    else
        save_layout()
    end
end

local function exit_cleanup()
    save_layout()
    -- Don't leave a probe armed and publishing after the window closes (as
    -- the docked window's exit_cleanup). The selection itself survives.
    disarm_folder_overlay()
end
reaper.atexit(exit_cleanup)

reaper.defer(loop)
