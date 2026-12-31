--[[
    GAMESENSE (skeet) MENU  --  Lua port for the penablox Lua API
    ---------------------------------------------------------------------------
    Port of "gamesense-menu" (the pixel-matched Dear ImGui / D3D9 rebuild):
      * the real window: 669x564 frame, rainbow bar, dithered body, tab sidebar
        with the notch around the active tab, drag by the frame, resize grip
      * all 8 tabs (RAGE AA LEGIT VISUALS MISC SKINS PLAYERS CONFIG) with every
        groupbox / element generated from the original menu data (439 elements)
      * groupboxes: scrolling + scrollbar + fades, drag to swap/move on the
        24x24 block grid, resize grip, "Lock menu layout", "Reset menu layout"
      * widgets: Checkbox, Slider (drag, wheel+Ctrl, arrows, tips/units/steps),
        Combo + Multiselect (popup lists, scrolling), Hotkey (click to bind,
        right-click for Always on / On hotkey / Toggle / Off hotkey),
        ColorPicker (SV square, hue, alpha, Copy/Paste), Listbox (+search),
        Textbox, Button, Label, rage Weapon-type selector (per-weapon configs)
      * the original visibility rules (menu_rules.h), DPI scale 100-200%,
        menu colour, 150ms fade
    Fully custom: only Drawing.new() primitives, no menu.* / ui.* calls.

    Read values from your own script:
        local gs = require-or-loadfile("gamesense_menu.lua")
        gs.get("RAGE", "Aimbot", "Enabled")                 --> true / false
        gs.get("RAGE", "Aimbot", "Target selection")        --> item value
        gs.get("RAGE", "Aimbot", "Minimum hit chance")      --> number
        gs.get("RAGE", "Aimbot", "Enabled", 2)              --> hotkey that follows it
        gs.hotkey_active(el)                                --> hotkey state
        gs.on("RAGE", "Aimbot", "Enabled", function(el) end)
    Toggle key: the "Menu key" hotkey in MISC > Settings (default CFG.TOGGLE_KEY).

    SKINS tab (knife icon) = PENABLOX FEATURES: every element ui.list() reports is mirrored there.
      Pick a category, pick a section, change values - they are written straight to the Penablox element
      (ref:set) and read live (ref:get), so both UIs always agree. Toggles, sliders, combos, multiselects,
      colour pickers, textboxes, buttons and keybinds are supported (mirrored keybinds also feed the keybind
      list). Metadata (type / range / options) is probed at runtime: if something is detected wrong run
        gs.penablox_dump()
      and override it with  CFG.PEN_META["Flag_Or_Path"] = { kind="slider", min=0, max=100, step=1, unit="%" }
      (kinds: bool slider combo multi color keybind text button label). "Refresh features" re-scans.

    HUD (works with the menu closed):
      * Watermark  - MISC > Miscellaneous > "Watermark" (+ colour) and "Watermark Elements"
                     (Fps, Ping, Kdr, Time, Map name, Tickrate, Duck amount, Enemies, Server ip,
                     Username, Time + seconds). Top-right, rainbow line, same frame as the original.
      * Keybinds   - VISUALS > Other ESP > "Hotkey list": lists every bound hotkey in the menu that is
                     currently active (not "Always on"), e.g. "Double tap [on]".
      * Spectators - VISUALS > Other ESP > "Spectators". Roblox can't tell who is watching you, so feed
                     it yourself:  gs.set_spectators({ "name", ... })  or  gs.set_spectators(function() return {...} end)
      * Watermark, keybind list and spectator list can all be dragged while the menu is open (they sit
        above the menu). MISC > "Reset HUD positions" puts them back. Positions are saved.
      * "Keybind list" checkbox: MISC > Miscellaneous (next to Watermark) - same setting as VISUALS > Hotkey list.
      * Both lists show example rows while the menu is open.
      * Stat overrides: gs.stats.ping / kdr / tick / map / enemies / ip / user / duck = value
]]

local GS = {}
GS.VERSION = "1.0.0"

local CFG = {
    TOGGLE_KEY    = "Insert", -- initial "Menu key" (Enum.KeyCode name). Change it ingame in MISC > Settings.
    FONT          = 1,        -- Drawing.Fonts: 0 UI, 1 System, 2 Plex, 3 Monospace
    SMALL_FONT    = 2,        -- font for the hotkey "[KEY]" labels
    TEXT_SIZE     = 11,       -- Drawing text size matching Verdana 9px (scaled by DPI)
    SMALL_SIZE    = 9,        -- hotkey label size
    TEXT_DX       = 0,        -- fine tune glyph origin (px)
    TEXT_DY       = 0,
    FAKE_BOLD     = true,     -- bold = text drawn twice, 1px apart
    BG            = 17,       -- body colour (the original is a 4x4 0x0c/0x14 dither; flat average here)
    GRAD_OPACITY  = true,     -- Gradient.Transparency1/2 : 1 = opaque. false -> Roblox style (0 = opaque)
    GRAD_ANGLE_V  = 90,
    GRAD_ANGLE_H  = 0,
    Z_BASE        = 30000,
    SAVE_KEY      = "gamesense_menu",
    START_OPEN    = true,
    -- optional: rbxassetid strings of the 8 tab icons (see tab_icons/*.png). If nil the icons are
    -- drawn from baked rectangles.
    ICON_DETAIL   = "max",   -- tab icons: "max" (pixel accurate, retained objects) | "low" (chunky fallback)
    ICON_DETAIL_OLD = "low",   -- baked tab icons: "high" (~660 squares), "medium" (~350) or "low" (~235). Fewer objects = less lag
    FADE_STEPS    = 4,       -- open/close fade is quantized to this many alpha steps (0 = no fade). Every step rewrites all objects
    TAB_ICON_ASSETS = nil,
    -- HUD (watermark / hotkey list / spectator list)
    WM_MARGIN     = 10,      -- watermark distance from the top-right corner
    WM_TEXT_DY    = 0,       -- fine tune watermark text height
    HUD_TEXT_DY   = 0,
    PEN_META      = {},      -- manual overrides for mirrored Penablox elements: [path or flag] = {kind=,min=,max=,step=,unit=,options={},multi=}
    KEYBIND_INCLUDE_MENU = false, -- also list hotkeys of the (decorative) gamesense menu elements
    KEYBIND_LABELS = { hold = "[holding]", toggle = "[on]" },  -- shown after the hotkey name
}
GS.config = CFG

local floor, ceil, abs, min, max = math.floor, math.ceil, math.abs, math.min, math.max
local function now() return os.clock() end
local function trunc(v) if v >= 0 then return floor(v) end return ceil(v) end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function round(v) return floor(v + 0.5) end
local function rint(v) -- lrintf: round half to even
    local f = floor(v)
    local d = v - f
    if d > 0.5 then return f + 1 elseif d < 0.5 then return f end
    return (f % 2 == 0) and f or f + 1
end

-------------------------------------------------------------------------------
-- ARGB int colours (0xAARRGGBB)
-------------------------------------------------------------------------------
local function CA(c) return floor(c / 16777216) % 256 end
local function CR(c) return floor(c / 65536) % 256 end
local function CG(c) return floor(c / 256) % 256 end
local function CB(c) return c % 256 end
local function argb(a, r, g, b) return ((a * 256 + r) * 256 + g) * 256 + b end
local function rgb(r, g, b, a) return argb(a or 255, r, g, b) end
local function gray(v, a) return argb(a or 255, v, v, v) end
local function with_a(c, a) return argb(a, CR(c), CG(c), CB(c)) end
local function colSub(a, b) -- per channel saturating
    return argb(max(CA(a) - CA(b), 0), max(CR(a) - CR(b), 0), max(CG(a) - CG(b), 0), max(CB(a) - CB(b), 0))
end
local function colAdd(a, b)
    return argb(min(CA(a) + CA(b), 255), min(CR(a) + CR(b), 255), min(CG(a) + CG(b), 255), min(CB(a) + CB(b), 255))
end
local accent = { r = 158, g = 202, b = 42 }
local function menuColor() return rgb(accent.r, accent.g, accent.b) end

-------------------------------------------------------------------------------
-- DPI (table 0x434745cc)
-------------------------------------------------------------------------------
local DPI_TABLE = { 1, 1.25, 1.5, 1.75, 2 }
local dpi, dpiStep = 1, 0
local function S(v) return rint(v * dpi) end
local WW, WH = 669, 564

-------------------------------------------------------------------------------
-- CANVAS (pooled Drawing objects; pixel coordinates, no scaling)
-------------------------------------------------------------------------------
local function make_canvas(zbase)
local Canvas = {}
do
    local St = { alpha = 1, clip = nil, clips = {}, seq = 0 }
    local P = { sq = {}, gr = {}, tx = {}, cl = {}, ci = {}, im = {} }
    local K = { sq = 0, gr = 0, tx = 0, cl = 0, ci = 0, im = 0 }
    Canvas.state = St

    local function show(it, v) if it.vis ~= v then it.vis = v; it.d.Visible = v end end
    local function take(kind, ctor)
        local n = K[kind] + 1
        K[kind] = n
        local it = P[kind][n]
        if not it then it = ctor(); P[kind][n] = it end
        return it
    end
    local function mk_square()
        local d = Drawing.new("Square")
        pcall(function() d.Filled = true end)
        d.Visible = false
        return { d = d, vis = false }
    end
    local function mk_text(parent)
        local d = Drawing.new("Text")
        pcall(function() d.Center = false; d.Outline = false end)
        if parent then pcall(function() d.Parent = parent end) end
        d.Visible = false
        return { d = d, vis = false }
    end
    local function mk_clip()
        local sq = mk_square()
        pcall(function() sq.d.ClipsDescendants = true end)
        sq.t = mk_text(sq.d)
        return sq
    end
    local function mk_image() local d = Drawing.new("Image"); d.Visible = false; return { d = d, vis = false } end
    local function setpos(it, X, Y) if it.X ~= X or it.Y ~= Y then it.X = X; it.Y = Y; it.d.Position = Vector2.new(X, Y) end end
    local function setsize(it, W, H) if it.W ~= W or it.H ~= H then it.W = W; it.H = H; it.d.Size = Vector2.new(W, H) end end
    local function setcol(it, r, g, b) if it.r ~= r or it.g ~= g or it.b ~= b then it.r = r; it.g = g; it.b = b; it.d.Color = Color3.fromRGB(r, g, b) end end
    local function setalpha(it, ta) if it.ta ~= ta then it.ta = ta; it.d.Transparency = ta end end
    local function setz(it, z) if it.z ~= z then it.z = z; it.d.ZIndex = z end end
    local function nextz() St.seq = St.seq + 1; return zbase + St.seq end
    local function ta_of(a) return round(clamp(a * St.alpha, 0, 255)) / 255 end

    function Canvas.begin_frame(alpha)
        St.alpha = alpha; St.clip = nil; St.clips = {}; St.seq = 0
        for k in pairs(K) do K[k] = 0 end
    end
    function Canvas.end_frame()
        for kind, pool in pairs(P) do
            for i = K[kind] + 1, #pool do
                local it = pool[i]
                if it.vis then show(it, false); if it.t then show(it.t, false) end end
            end
        end
    end
    function Canvas.clear() for k in pairs(K) do K[k] = 0 end; Canvas.end_frame() end
    function Canvas.destroy()
        for _, pool in pairs(P) do
            for _, it in ipairs(pool) do pcall(function() if it.t then it.t.d:Remove() end; it.d:Remove() end) end
        end
        P = { sq = {}, gr = {}, tx = {}, cl = {}, ci = {}, im = {} }
        for k in pairs(K) do K[k] = 0 end
    end

    -- scissor: absolute px rect l,t,r,b (exclusive right/bottom)
    function Canvas.scissor_push(l, t, r, b)
        St.clips[#St.clips + 1] = St.clip or false
        St.clip = { l = l, t = t, r = r, b = b }
    end
    function Canvas.scissor_pop() local c = table.remove(St.clips); St.clip = c or nil end

    function Canvas.rect(x, y, w, h, c)
        local a = CA(c) * St.alpha
        if a < 0.5 or w <= 0 or h <= 0 then return end
        local l, t, r, b = x, y, x + w, y + h
        local cl = St.clip
        if cl then
            if l < cl.l then l = cl.l end
            if t < cl.t then t = cl.t end
            if r > cl.r then r = cl.r end
            if b > cl.b then b = cl.b end
        end
        if r <= l or b <= t then return end
        local it = take("sq", mk_square)
        setpos(it, l, t); setsize(it, r - l, b - t)
        setcol(it, CR(c), CG(c), CB(c)); setalpha(it, ta_of(CA(c))); setz(it, nextz())
        show(it, true)
    end
    function Canvas.outline(x, y, w, h, c)
        Canvas.rect(x, y, w, 1, c); Canvas.rect(x, y + h - 1, w, 1, c)
        Canvas.rect(x, y + 1, 1, h - 2, c); Canvas.rect(x + w - 1, y + 1, 1, h - 2, c)
    end
    local function lerp_c(c1, c2, t)
        return argb(round(CA(c1) + (CA(c2) - CA(c1)) * t), round(CR(c1) + (CR(c2) - CR(c1)) * t),
            round(CG(c1) + (CG(c2) - CG(c1)) * t), round(CB(c1) + (CB(c2) - CB(c1)) * t))
    end
    local function gradient(x, y, w, h, c1, c2, vertical)
        if w <= 0 or h <= 0 then return end
        if CA(c1) * St.alpha < 0.5 and CA(c2) * St.alpha < 0.5 then return end
        local l, t, r, b = x, y, x + w, y + h
        local cl = St.clip
        if cl then
            if l < cl.l then l = cl.l end
            if t < cl.t then t = cl.t end
            if r > cl.r then r = cl.r end
            if b > cl.b then b = cl.b end
        end
        if r <= l or b <= t then return end
        local ca, cb = c1, c2
        if vertical then ca, cb = lerp_c(c1, c2, (t - y) / h), lerp_c(c1, c2, (b - y) / h)
        else ca, cb = lerp_c(c1, c2, (l - x) / w), lerp_c(c1, c2, (r - x) / w) end
        local it = take("gr", mk_square)
        setpos(it, l, t); setsize(it, r - l, b - t)
        setcol(it, 255, 255, 255); setalpha(it, 1); setz(it, nextz())
        local o1, o2 = round(clamp(CA(ca) * St.alpha, 0, 255)), round(clamp(CA(cb) * St.alpha, 0, 255))
        local ang = vertical and CFG.GRAD_ANGLE_V or CFG.GRAD_ANGLE_H
        local v = it.gv
        if not v or v[1] ~= ca or v[2] ~= cb or v[3] ~= o1 or v[4] ~= o2 or v[5] ~= ang then
            it.gv = { ca, cb, o1, o2, ang }
            local op1, op2 = o1 / 255, o2 / 255
            if not CFG.GRAD_OPACITY then op1, op2 = 1 - op1, 1 - op2 end
            it.d.Gradient = { Color1 = Color3.fromRGB(CR(ca), CG(ca), CB(ca)), Color2 = Color3.fromRGB(CR(cb), CG(cb), CB(cb)),
                Angle = ang, Transparency1 = op1, Transparency2 = op2 }
        end
        show(it, true)
    end
    function Canvas.gradV(x, y, w, h, top, bottom) gradient(x, y, w, h, top, bottom, true) end
    function Canvas.gradH(x, y, w, h, left, right) gradient(x, y, w, h, left, right, false) end

    -- text ---------------------------------------------------------------------
    local mcache = {}
    function Canvas.measure(str, size, face)
        if str == "" then return 0 end
        local key = face .. "|" .. size .. "|" .. str
        local w = mcache[key]
        if w then return w end
        local ok, v = pcall(function() return render.measure_text(str, size, face) end)
        if ok and v then w = v.X or v.x or v[1] end
        if type(w) ~= "number" then w = #str * size * 0.52 end
        w = round(w)
        mcache[key] = w
        return w
    end
    local function put(str, x, y, c, size, face)
        local a = CA(c) * St.alpha
        if a < 0.5 then return end
        local w = Canvas.measure(str, size, face)
        local h = size
        local cl = St.clip
        local it, d
        if cl then
            if x >= cl.r or x + w <= cl.l or y >= cl.b or y + h <= cl.t then return end
            if x < cl.l or x + w > cl.r or y < cl.t or y + h > cl.b then
                local X1, Y1, X2, Y2 = cl.l, cl.t, cl.r, cl.b
                it = take("cl", mk_clip)
                setpos(it, X1, Y1); setsize(it, X2 - X1, Y2 - Y1)
                setcol(it, 0, 0, 0); setalpha(it, 0.01); setz(it, nextz())
                show(it, true)
                local tt = it.t
                d = tt.d
                if tt.str ~= str then tt.str = str; d.Text = str end
                if tt.size ~= size then tt.size = size; d.Size = size end
                if tt.face ~= face then tt.face = face; pcall(function() d.Font = face end) end
                setpos(tt, x - X1, y - Y1); setcol(tt, CR(c), CG(c), CB(c)); setalpha(tt, ta_of(CA(c))); setz(tt, it.z)
                show(tt, true)
                return
            end
        end
        it = take("tx", mk_text)
        d = it.d
        if it.str ~= str then it.str = str; d.Text = str end
        if it.size ~= size then it.size = size; d.Size = size end
        if it.face ~= face then it.face = face; pcall(function() d.Font = face end) end
        setpos(it, x, y); setcol(it, CR(c), CG(c), CB(c)); setalpha(it, ta_of(CA(c))); setz(it, nextz())
        show(it, true)
    end
    Canvas.put = put

    -- baked rect icon (flat list x,y,w,h,level ...) in cells of `cell*scale` px, tinted
    function Canvas.baked(list, ox, oy, cell, levels, r, g, b, alpha, scale)
        local k = cell * (scale or 1)
        for i = 1, #list, 5 do
            local lv = list[i + 4]
            local a = (lv >= levels) and 255 or floor(lv * 255 / levels)
            local x1, y1 = floor(ox + list[i] * k + 0.5), floor(oy + list[i + 1] * k + 0.5)
            local x2, y2 = floor(ox + (list[i] + list[i + 2]) * k + 0.5), floor(oy + (list[i + 1] + list[i + 3]) * k + 0.5)
            Canvas.rect(x1, y1, x2 - x1, y2 - y1, argb(floor(a * alpha / 255), r, g, b))
        end
    end
    function Canvas.image(id, x, y, w, h, tint, a)
        local it = take("im", mk_image)
        if it.id ~= id then it.id = id; pcall(function() it.d.Data = id end); pcall(function() it.d.Image = id end) end
        setpos(it, x, y); setsize(it, w, h)
        pcall(function() it.d.ImageColor = Color3.fromRGB(CR(tint), CG(tint), CB(tint)) end)
        setalpha(it, ta_of(a)); setz(it, nextz())
        show(it, true)
    end
end
return Canvas
end
local Canvas = make_canvas(CFG.Z_BASE)
local HudCanvas = make_canvas(CFG.Z_BASE + 12000)
local C = Canvas
local rect, outline, gradV, gradH = C.rect, C.outline, C.gradV, C.gradH

-------------------------------------------------------------------------------
-- FONTS (Verdana 9 / 9 bold / hotkey font / slider value font)
-------------------------------------------------------------------------------
local Font = {}
Font.__index = Font
local function new_font(kind) return setmetatable({ kind = kind }, Font) end
local fNormal, fBold, fSmall, fValue = new_font("n"), new_font("b"), new_font("s"), new_font("v")
local function init_fonts()
    local base = max(8, rint(CFG.TEXT_SIZE * dpi))
    fNormal.size, fNormal.face, fNormal.bold, fNormal.height = base, CFG.FONT, false, rint(11 * dpi)
    fBold.size, fBold.face, fBold.bold, fBold.height = base, CFG.FONT, true, rint(11 * dpi)
    fValue.size, fValue.face, fValue.bold, fValue.height = base, CFG.FONT, true, rint(11 * dpi)
    fSmall.size, fSmall.face, fSmall.bold, fSmall.height = max(7, rint(CFG.SMALL_SIZE * dpi)), CFG.SMALL_FONT, false, rint(8 * dpi)
    fSmall.fx = "outline"
end
function Font:width(str)
    local w = C.measure(str, self.size, self.face)
    if self.bold and CFG.FAKE_BOLD then w = w + 1 end
    return w
end
-- fit a string into `limit` (px from x); mimics the per-glyph clipping of Font::draw
function Font:fit(str, maxw)
    if self:width(str) <= maxw then return str end
    local lo, hi = 0, #str
    while lo < hi do
        local mid = floor((lo + hi + 1) / 2)
        if self:width(str:sub(1, mid)) <= maxw then lo = mid else hi = mid - 1 end
    end
    return str:sub(1, lo)
end
function Font:draw(x, y, str, col, limit)
    if str == nil or str == "" then return end
    if limit then str = self:fit(str, limit - x); if str == "" then return end end
    local px, py = x + CFG.TEXT_DX, y + CFG.TEXT_DY
    if self.fx == "outline" then
        local oc = argb(min(CA(col), 0xDC), 0, 0, 0)
        C.put(str, px + 1, py + 1, oc, self.size, self.face)
        C.put(str, px - 1, py - 1, oc, self.size, self.face)
        C.put(str, px - 1, py + 1, oc, self.size, self.face)
        C.put(str, px + 1, py - 1, oc, self.size, self.face)
    end
    C.put(str, px, py, col, self.size, self.face)
    if self.bold and CFG.FAKE_BOLD then C.put(str, px + 1, py, col, self.size, self.face) end
end

-- backend text 0x4334173d: flags 0x10 centre, 0x80 right, 0x08 shadow, 0x20 outline
local function drawText(f, x, y, str, col, flags, maxlen)
    local lim
    local function has(m) return floor(flags / m) % 2 == 1 end
    if has(0x10) or has(0x80) then
        local w, h = f:width(str), f.height
        if maxlen and maxlen < w then w = maxlen end
        if has(0x10) then x = x - floor(w / 2); y = y - floor(h / 2) else x = x - w end
    end
    if maxlen then lim = x + maxlen end
    local a = CA(col)
    if has(0x08) then
        local sa = a > 0x80 and 0x80 or a
        f:draw(x + 1, y + 1, str, argb(sa, 1, 1, 1), lim and lim + 1 or nil)
    elseif has(0x20) then
        local o = { { 1, 1 }, { -1, -1 }, { -1, 1 }, { 1, -1 } }
        for _, d in ipairs(o) do f:draw(x + d[1], y + d[2], str, argb(a, 12, 12, 12), lim and lim + d[1] or nil) end
    end
    f:draw(x, y, str, col, lim)
end

-------------------------------------------------------------------------------
-- keys: Roblox KeyCode name <-> Windows VK, key names (table 0x43472de0)
-------------------------------------------------------------------------------
local VK_OF, NAME_OF_VK = {}, {}
do
    local function m(name, vk) VK_OF[name] = vk end
    for i = 0, 25 do m(string.char(65 + i), 65 + i) end
    local digits = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
    for i, n in ipairs(digits) do m(n, 47 + i); m("Keypad" .. n, 95 + i) end
    for i = 1, 12 do m("F" .. i, 111 + i) end
    m("Backspace", 8); m("Tab", 9); m("Clear", 12); m("Return", 13); m("KeypadEnter", 13); m("Pause", 19); m("CapsLock", 20)
    m("Escape", 27); m("Space", 32); m("PageUp", 33); m("PageDown", 34); m("End", 35); m("Home", 36)
    m("Left", 37); m("Up", 38); m("Right", 39); m("Down", 40); m("Insert", 45); m("Delete", 46)
    m("LeftShift", 16); m("RightShift", 16); m("LeftControl", 17); m("RightControl", 17)
    m("LeftAlt", 18); m("RightAlt", 18); m("LeftSuper", 0x5b); m("RightSuper", 0x5c); m("LeftMeta", 0x5b); m("RightMeta", 0x5c)
    m("NumLock", 0x90); m("ScrollLock", 0x91)
    m("KeypadMultiply", 0x6a); m("KeypadPlus", 0x6b); m("KeypadMinus", 0x6d); m("KeypadPeriod", 0x6e); m("KeypadDivide", 0x6f)
    m("Semicolon", 0xba); m("Equals", 0xbb); m("Comma", 0xbc); m("Minus", 0xbd); m("Period", 0xbe); m("Slash", 0xbf)
    m("Backquote", 0xc0); m("LeftBracket", 0xdb); m("BackSlash", 0xdc); m("RightBracket", 0xdd); m("Quote", 0xde)
    for n, vk in pairs(VK_OF) do if not NAME_OF_VK[vk] then NAME_OF_VK[vk] = n end end
    NAME_OF_VK[16] = "LeftShift"; NAME_OF_VK[17] = "LeftControl"; NAME_OF_VK[18] = "LeftAlt"
    NAME_OF_VK[13] = "Return"; NAME_OF_VK[0x5b] = "LeftSuper"
end
local KEYNAMES = { [1] = "M1", [2] = "M2", [3] = "CAN", [4] = "M3", [5] = "M4", [6] = "M5", [8] = "BCK", [9] = "TAB", [12] = "CLR", [13] = "ENT",
    [16] = "SHF", [17] = "CTR", [18] = "ALT", [19] = "PAU", [20] = "CAP", [27] = "ESC", [32] = "SPC", [33] = "PGU", [34] = "PGD",
    [35] = "END", [36] = "HOM", [37] = "LEF", [38] = "UP", [39] = "RIG", [40] = "DOW", [41] = "SEL", [42] = "PRI", [43] = "EXE",
    [44] = "PS", [45] = "INS", [46] = "DEL", [47] = "HLP" }
local KEYMORE = { [0x5b] = "WIN", [0x5c] = "WIN", [0x90] = "NUM", [0x91] = "SCR", [0xa0] = "SHF", [0xa1] = "SHF", [0xa2] = "CTR", [0xa3] = "CTR",
    [0xa4] = "ALT", [0xa5] = "ALT", [0xba] = ";:", [0xbb] = "+", [0xbc] = ",", [0xbd] = "-", [0xbe] = ".", [0xbf] = "/?",
    [0xc0] = "`~", [0xdb] = "[{", [0xdc] = "\\|", [0xdd] = "]}", [0xde] = "'\"" }
local KP = { [0x6a] = "KP*", [0x6b] = "KP+", [0x6c] = "KPS", [0x6d] = "KP-", [0x6e] = "KP.", [0x6f] = "KP/" }
local function keyName(vk)
    if vk == 0 or vk == 27 then return "-" end
    if vk < 0x30 and KEYNAMES[vk] then return KEYNAMES[vk] end
    if (vk >= 0x30 and vk <= 0x39) or (vk >= 0x41 and vk <= 0x5a) then return string.char(vk) end
    if vk >= 0x60 and vk <= 0x69 then return "KP" .. (vk - 0x60) end
    if KP[vk] then return KP[vk] end
    if vk >= 0x70 and vk <= 0x87 then return "F" .. (vk - 0x6f) end
    return KEYMORE[vk] or tostring(vk)
end

-------------------------------------------------------------------------------
-- INPUT queues (UserInputService) + hidden TextBox sink (typing)
-------------------------------------------------------------------------------
local Input = { keys = {}, wheel = 0 }
local UIS
pcall(function() UIS = game:GetService("UserInputService") end)
local function ctrl_down()
    if UIS then
        local ok, v = pcall(function() return UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl) end)
        if ok then return v end
    end
    return false
end
local function shift_down()
    if UIS then
        local ok, v = pcall(function() return UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift) end)
        if ok then return v end
    end
    return false
end
local MOUSE_TYPES = { MouseButton1 = 1, MouseButton2 = 2, MouseButton3 = 4 }
local conns_installed = false
local function install_input()
    if conns_installed or not UIS then return end
    conns_installed = true
    pcall(function()
        UIS.InputBegan:Connect(function(io, gpe)
            local ut = io.UserInputType
            if ut == Enum.UserInputType.Keyboard then
                local name = io.KeyCode and io.KeyCode.Name
                if name then Input.keys[#Input.keys + 1] = { name = name, vk = VK_OF[name], down = true, gpe = gpe } end
            else
                local vk = MOUSE_TYPES[ut and ut.Name or ""]
                if vk then Input.keys[#Input.keys + 1] = { mouse = vk, down = true, gpe = gpe } end
            end
        end)
        UIS.InputChanged:Connect(function(io)
            if io.UserInputType == Enum.UserInputType.MouseWheel then
                Input.wheel = Input.wheel + (io.Position and io.Position.Z or 0)
            end
        end)
    end)
end

local Sink = { owner = nil, box = nil, ok = false, last = "", text = "", cur = 0, fallback = false, refocus = 0 }
local FALLBACK_CHARS = { Space = " ", Period = ".", Comma = ",", Minus = "-", Underscore = "_", Slash = "/", Zero = "0", One = "1", Two = "2",
    Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9" }
function Sink.init()
    if Sink.box or Sink.fallback then return end
    local ok = pcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "GsInputSink"; gui.ResetOnSpawn = false
        gui.Parent = game:GetService("CoreGui")
        local tb = Instance.new("TextBox")
        tb.Size = UDim2.new(0, 10, 0, 10); tb.Position = UDim2.new(0, -300, 0, -300)
        tb.BackgroundTransparency = 1; tb.TextTransparency = 1; tb.ClearTextOnFocus = false; tb.Text = ""
        tb.Parent = gui
        Sink.gui, Sink.box = gui, tb
    end)
    Sink.ok = ok and Sink.box ~= nil
    Sink.fallback = not Sink.ok
end
function Sink.active(owner) return Sink.owner == owner end
function Sink.begin(owner, text, opts)
    Sink.init()
    Sink.owner, Sink.opts = owner, opts or {}
    Sink.text, Sink.last, Sink.cur = text or "", text or "", #(text or "")
    if Sink.box then pcall(function() Sink.box.Text = Sink.text; Sink.box:CaptureFocus(); Sink.box.CursorPosition = #Sink.text + 1 end) end
end
function Sink.finish(owner)
    if owner ~= nil and Sink.owner ~= owner then return end
    Sink.owner, Sink.opts = nil, nil
    if Sink.box then pcall(function() Sink.box:ReleaseFocus(false) end) end
end
function Sink.get() return Sink.text end
function Sink.set(text) Sink.text, Sink.last, Sink.cur = text, text, #text; if Sink.box then pcall(function() Sink.box.Text = text end) end end
function Sink.update()
    if not Sink.owner then return end
    if Sink.box then
        local ok, txt, cp, focused = pcall(function() return Sink.box.Text, Sink.box.CursorPosition, Sink.box:IsFocused() end)
        if ok then
            if txt ~= Sink.last then
                local f = Sink.opts and Sink.opts.filter
                if f then local nt = f(txt); if nt ~= txt then txt = nt; pcall(function() Sink.box.Text = nt end) end end
                Sink.last, Sink.text = txt, txt
                if Sink.opts and Sink.opts.on_change then Sink.opts.on_change(txt) end
            end
            if type(cp) == "number" then Sink.cur = (cp < 1) and #Sink.text or clamp(cp - 1, 0, #Sink.text) end
            if not focused then
                Sink.refocus = Sink.refocus + 1
                if Sink.refocus > 1 then Sink.refocus = 0; pcall(function() Sink.box:CaptureFocus() end) end
            else Sink.refocus = 0 end
        end
    end
end
function Sink.key(name)
    if not Sink.owner or not Sink.fallback then return end
    local t, c, changed = Sink.text, Sink.cur, false
    if name == "Backspace" then
        if ctrl_down() then t = ""; c = 0; changed = true
        elseif c > 0 then t = t:sub(1, c - 1) .. t:sub(c + 1); c = c - 1; changed = true end
    else
        local ch = FALLBACK_CHARS[name]
        if not ch and #name == 1 and name:match("%a") then ch = shift_down() and name:upper() or name:lower() end
        if ch then t = t:sub(1, c) .. ch .. t:sub(c + 1); c = c + 1; changed = true end
    end
    local f = Sink.opts and Sink.opts.filter
    if f and changed then local nt = f(t); if nt ~= t then t = nt; c = min(c, #t) end end
    Sink.text, Sink.cur, Sink.last = t, c, t
    if changed and Sink.opts and Sink.opts.on_change then Sink.opts.on_change(t) end
end

-------------------------------------------------------------------------------
-- WIDGETS  (port of ui.h; coordinates are menu-relative, messages are tables)
--   msg.t: mm move | ld lu left | rd ru right | md middle | xd x-button | wheel | key | char
-------------------------------------------------------------------------------
local focused = nil
local layoutLocked = false
local overlays = {}
local weaponIcons = nil -- filled from baked data
local function setFocus(el)
    if focused == el then return end
    local old = focused
    focused = el
    if old and old.onBlur then old:onBlur() end
    if el and el.onFocus then el:onFocus() end
end

local function class(base)
    local c = {}
    c.__index = c
    if base then setmetatable(c, { __index = base }) end
    return c
end

local Element = class()
function Element:init()
    self.x, self.y, self.w, self.h = 0, 0, 0, 0
    self.visible, self.hovered, self.editable = true, false, true
    self.parent = nil
    self.lp, self.same, self.kind = 20, false, 0
    self.color = 0xc8ffffff
    self.calls = {}
    self.w0, self.h0, self.lp0 = -1, -1, 0
end
function Element:fire() for _, f in ipairs(self.calls) do f(self) end end
function Element:setVisible(v)
    if self.visible == v then return end
    self.visible = v
    if self.parent then self.parent:layout() end
end
function Element:textColor()
    local c = self.color
    if c == 0xc8ffffff then c = gray(0xcd) end
    if self.editable then return c end
    return with_a(c, 0x46)
end
function Element:IsHovered(px, py) return px >= self.x and px <= self.x + self.w and py >= self.y and py <= self.y + self.h end
function Element:HandleMouse() return false end
function Element:HandleInput() return false end
function Element:Render() end
function Element:ResetInputState() end
function Element:HandleResize() end
function Element:WantsFocus() return false end
function Element:fills() return false end
function Element:HandleDPI()
    if self.w0 < 0 then self.w0, self.h0, self.lp0 = self.w, self.h, self.lp end
    self.w, self.h = S(self.w0), S(self.h0)
    if self.lp0 == 0 then self.lp = 0
    elseif self.same and (self.kind == 9 or self.kind == 12) then self.lp = self.lp0
    else self.lp = S(self.lp0) end
end
local function std_width(cw) local w = cw - S(100); if w < S(40) then w = S(40) end; if w > S(200) then w = S(200) end; return w end

-- Checkbox ---------------------------------------------------------------------
local Checkbox = class(Element)
local function new_checkbox(label, store, idx)
    local o = setmetatable({}, Checkbox)
    Element.init(o)
    o.label, o.store, o.idx, o.latched, o.deps = label, store, idx, false, {}
    o.w, o.h, o.lp, o.kind = 150, 13, 0, 3
    return o
end
function Checkbox:get() return self.store[self.idx] == true end
function Checkbox:applyDeps() for _, d in ipairs(self.deps) do d:setVisible(self:get()) end end
function Checkbox:set(v) self.store[self.idx] = v and true or false; self:applyDeps(); self:fire() end
function Checkbox:HandleMouse(m, px, py)
    if m.t == "mm" then self.hovered = self:IsHovered(px, py)
    elseif m.t == "ld" then if self:IsHovered(px, py) then self.latched = true; return true end
    elseif m.t == "lu" and self.latched then
        self.latched = false
        if self:IsHovered(px, py) then self:set(not self:get()) end
        return true
    end
    return false
end
function Checkbox:ResetInputState() self.latched = false end
local UNCHECKED = { 77, 72, 67, 63, 57, 52 }
function Checkbox.drawBox(bx, by, on, hov)
    local n = S(8)
    local inn = n - 2
    outline(bx, by, n, n, gray(0x0c))
    if on then
        local top = menuColor()
        local bot = colSub(top, 0x00282828)
        if hov then top = colAdd(top, 0x000a0a0a); bot = colAdd(bot, 0x000a0a0a) end
        gradV(bx + 1, by + 1, inn, inn, top, bot)
    else
        gradV(bx + 1, by + 1, inn, inn, gray(77 + (hov and 10 or 0)), gray(52 + (hov and 10 or 0)))
    end
end
function Checkbox:Render(ox, oy)
    Checkbox.drawBox(ox + self.x, oy + self.y + 3, self:get(), self.hovered)
    fNormal:draw(ox + self.x + S(20), oy + self.y, self.label, self:textColor())
end

-- Slider -----------------------------------------------------------------------------
local Slider = class(Element)
local function new_slider(label, lo, hi, store, idx, unit, step, opts)
    local o = setmetatable({}, Slider)
    Element.init(o)
    o.label, o.mn, o.mx, o.store, o.idx, o.unit, o.step = label, lo, hi, store, idx, unit or "", step or 1
    o.tips = (opts and opts.tips) or {}
    o.hpAbove = (opts and opts.hpAbove) or 0
    o.dragging = false
    o.w = 160
    o.h = (label == "") and 10 or 25
    o.barY = (label == "") and 2 or 16
    o.bh = 6
    return o
end
function Slider:get() return self.store[self.idx] or 0 end
function Slider:text()
    local v = self:get()
    if self.tips[v] then return self.tips[v] end
    local s
    if self.hpAbove ~= 0 and v > self.hpAbove then s = "HP+" .. (v - self.hpAbove)
    elseif self.step ~= 1 and self.step <= 1 then
        s = string.format(self.step == 0.001 and "%.3f" or "%.2f", v * self.step)
        while #s > 1 and s:sub(-2, -2) ~= "." and s:sub(-1) == "0" do s = s:sub(1, -2) end
    elseif self.step ~= 1 then s = tostring(trunc(v * self.step))
    else s = tostring(v) end
    return s .. self.unit
end
function Slider:HandleResize(cw) self.w = std_width(cw) end
function Slider:HandleDPI()
    Element.HandleDPI(self)
    self.bh = S(6)
    self.barY = (self.label == "") and 2 or (S(14) + 2)
end
function Slider:set(v)
    if v < self.mn then v = self.mn end
    if v > self.mx then v = self.mx end
    if self.store[self.idx] ~= v then self.store[self.idx] = v; self:fire() end
end
function Slider:fromMouse(px)
    local v = trunc(((self.mx - self.mn) / self.w) * (px - self.x) + self.mn)
    return clamp(v, self.mn, self.mx)
end
function Slider:fillWidth()
    return trunc((1 / ((self.mx - self.mn) / self.w)) * (self:get() - self.mn))
end
function Slider:IsHovered(px, py)
    return px >= self.x - 8 and px <= self.x + self.w + 8 and py >= self.y + self.barY - 2 and py <= self.y + self.barY + 9
end
function Slider:HandleMouse(m, px, py)
    if m.t == "mm" then
        self.hovered = self:IsHovered(px, py)
        if not self.dragging then return false end
        self:set(self:fromMouse(px)); return true
    end
    if m.t == "lu" then self.dragging = false; return false end
    if m.t == "wheel" then
        if self:IsHovered(px, py) and m.ctrl then self:set(self:get() + (m.delta < 0 and -1 or 1)); return true end
        return false
    end
    if m.t ~= "ld" or not self:IsHovered(px, py) then return false end
    setFocus(self)
    if px < self.x then self:set(self:get() - 1)
    elseif px > self.x + self.w then self:set(self:get() + 1)
    else self.dragging = true; self:set(self:fromMouse(px)) end
    return true
end
function Slider:HandleInput(m)
    if m.t ~= "key" then return false end
    local step = shift_down() and 5 or 1
    if m.vk == 37 then self:set(self:get() - step); return true end
    if m.vk == 39 then self:set(self:get() + step); return true end
    return false
end
function Slider:WantsFocus() return true end
function Slider:ResetInputState() self.dragging = false end
function Slider:Render(ox, oy)
    local bx, by, v = ox + self.x, oy + self.y + self.barY, self:get()
    if self.label ~= "" then fNormal:draw(bx, oy + self.y, self.label, self:textColor()) end
    if self.w < abs(self.mx - self.mn) and self.hovered then
        if v ~= self.mn then rect(bx - 5, by + 3, 3, 1, 0xff646464) end
        if v ~= self.mx then rect(bx + self.w + 2, by + 3, 3, 1, 0xff646464); rect(bx + self.w + 3, by + 2, 1, 3, 0xff646464) end
    end
    outline(bx, by, self.w, self.bh + 1, gray(0x0c))
    local t1, t2 = 0xff141414, 0xff282828
    if self.editable then
        t1 = self.hovered and 0xff3c3c3c or 0xff323232
        t2 = self.hovered and 0xff505050 or 0xff464646
    end
    gradV(bx + 1, by + 1, self.w - 2, self.bh - 1, t1, t2)
    local fill = self:fillWidth()
    local a = menuColor()
    if not self.editable then a = with_a(a, floor(CA(a) / 3)) end
    gradV(bx + 1, by + 1, fill, self.bh - 1, a, colSub(a, 0x003c3c3c))
    local col = argb(self.editable and 0xbb or 0x50, 255, 255, 255)
    drawText(fValue, bx + fill, by + self.bh, self:text(), col, 0x31)
end

-- Label / Button -----------------------------------------------------------------------------
local Label = class(Element)
local function new_label(text)
    local o = setmetatable({}, Label); Element.init(o); o.text = text; o.h = 12; o.kind = 8; return o
end
function Label:Render(ox, oy) fNormal:draw(ox + self.x, oy + self.y, self.text, self:textColor()) end

local Button = class(Element)
local function new_button(text, isReset)
    local o = setmetatable({}, Button); Element.init(o)
    o.text, o.pressed, o.isReset = text, false, isReset
    o.w, o.h, o.kind = 160, 28, 2
    return o
end
function Button:HandleMouse(m, px, py)
    if m.t == "mm" then self.hovered = self:IsHovered(px, py); if not self.hovered then self.pressed = false end; return false end
    if m.t == "ld" then if not self:IsHovered(px, py) then return false end; self.pressed = true; return true end
    if m.t == "lu" and self.pressed then
        self.pressed = false
        if self:IsHovered(px, py) then
            if self.isReset and GS._resetLayout then GS._resetLayout() end
            if self.onClick then self.onClick(self) end
        end
        return true
    end
    return false
end
function Button:ResetInputState() self.pressed = false end
function Button:HandleResize(cw) self.w = std_width(cw) end
function Button:Render(ox, oy)
    local bx, by, bh = ox + self.x, oy + self.y, self.h - 3
    outline(bx, by, self.w, bh, gray(0x0c))
    outline(bx + 1, by + 1, self.w - 2, bh - 2, gray(0x32))
    local t, b
    if self.pressed then t, b = 0xff1e1e1e, 0xff141414
    elseif self.hovered then t, b = 0xff272727, 0xff232323
    else t, b = 0xff222222, 0xff1e1e1e end
    gradV(bx + 2, by + 2, self.w - 4, bh - 4, t, b)
    drawText(fNormal, bx + floor(self.w / 2), by + floor(bh / 2), self.text, self.editable and 0xc8ffffff or 0xff3c3c3c, 0x18, self.w - 10)
end

-- popup scrollbar ---------------------------------------------------------------------------------
local function popupScrollbar(x, y, w, listH, contentH, scroll)
    if contentH <= listH then return end
    local tx, ty, th = x + w - 8, y + 1, listH - 2
    rect(tx, ty, 7, th, 0xff282828)
    local len = floor(listH * listH / contentH)
    local travel, maxScroll = th - 2 - len, contentH - listH
    local off = maxScroll > 0 and floor(travel * scroll / maxScroll) or 0
    rect(tx + 1, ty + 1 + off, 5, len, 0xff414141)
end

-- Combo / Multiselect --------------------------------------------------------------------------------
local Combo = class(Element)
local function new_combo(label, opts, store, idx, vals, multi)
    local o = setmetatable({}, Combo); Element.init(o)
    o.label, o.opts, o.store, o.idx, o.vals, o.multi = label, opts, store, idx, vals or {}, multi
    o.open, o.pressed, o.hoverItem, o.scroll = false, false, -1, 0
    o.itemH, o.labelH = 20, (label == "") and 0 or 15
    o.w, o.h, o.kind = 160, (label == "") and 20 or 35, 4
    return o
end
function Combo:value() return self.store[self.idx] or 0 end
function Combo:valOf(i) -- i is 0-based
    local v = self.vals[i + 1]
    if v ~= nil then return v end
    return self.multi and 2 ^ i or i
end
function Combo:isSel(i)
    if self.multi then return bit32.band(self:value(), self:valOf(i)) ~= 0 end
    return self:value() == self:valOf(i)
end
function Combo:shownText()
    if not self.multi then
        for i = 0, #self.opts - 1 do if self:isSel(i) then return self.opts[i + 1] end end
        return ""
    end
    local parts = {}
    for i = 0, #self.opts - 1 do if self:isSel(i) then parts[#parts + 1] = self.opts[i + 1] end end
    return #parts == 0 and "-" or table.concat(parts, ", ")
end
function Combo:HandleDPI()
    Element.HandleDPI(self)
    self.itemH = S(20)
    self.labelH = (self.label == "") and 0 or S(15)
end
function Combo:shown() return min(#self.opts, 8) end
function Combo:boxY() return self.y + self.labelH end
function Combo:IsHovered(px, py)
    local hh = self.h - self.labelH + (self.open and (1 + self:shown() * self.itemH) or 0)
    return px >= self.x and px <= self.x + self.w and py >= self:boxY() and py <= self:boxY() + hh
end
function Combo:popupPriority() return self.open and 2 or 0 end
function Combo:setValue(v) self.store[self.idx] = v; self:fire() end
function Combo:trackItem(m, px, py)
    local ry = py - (self.h - self.labelH) - self:boxY()
    if ry < 0 then self.hoverItem = -1
    else
        local i = floor((self.scroll - self.scroll % self.itemH + ry) / self.itemH)
        if i < #self.opts then
            self.hoverItem = floor(ry / self.itemH)
            if self.multi then
                if m.t == "lu" then
                    local v = self:valOf(i)
                    if self:isSel(i) then self:setValue(bit32.band(self:value(), bit32.bnot(v)))
                    else self:setValue(bit32.bor(self:value(), v)) end
                end
            elseif self.pressed and self:value() ~= self:valOf(i) then self:setValue(self:valOf(i)) end
        end
    end
    if m.t == "lu" then
        if not self.multi or ry < 0 then self.open = false end
        self.pressed = false
    end
end
function Combo:HandleMouse(m, px, py)
    if not self.editable then return false end
    if m.t == "mm" then
        if not self:IsHovered(px, py) then self.hoverItem = -1; self.hovered = false; self.pressed = false; return false end
        self.hovered = true
        if self.open then self:trackItem(m, px, py) end
        return true
    end
    if m.t == "ld" then
        if not self:IsHovered(px, py) then self.open = false; return false end
        self.pressed = true; return true
    end
    if m.t == "lu" then
        if not self.pressed then return false end
        if not self:IsHovered(px, py) then self.pressed = false; return false end
        if not self.open then self.open = true; self.pressed = false; return true end
        self:trackItem(m, px, py); return true
    end
    if m.t == "rd" or m.t == "ru" then return self:IsHovered(px, py) end
    if m.t == "wheel" and self.open and #self.opts > 8 and self:IsHovered(px, py) then
        self.scroll = self.scroll + (m.delta > 0 and -self.itemH * 4 or self.itemH * 4)
        local mx = (#self.opts - 8) * self.itemH
        self.scroll = clamp(self.scroll, 0, mx)
        return true
    end
    return false
end
function Combo:ResetInputState() self.open, self.pressed, self.hoverItem = false, false, -1 end
function Combo:HandleResize(cw) self.w = std_width(cw) end
local function drawArrow(ax, ay, vc)
    rect(ax, ay - 1, 5, 1, 0xff000000); rect(ax, ay, 5, 1, vc); rect(ax + 1, ay + 1, 3, 1, vc); rect(ax + 2, ay + 2, 1, 1, vc)
end
function Combo:Render(ox, oy)
    local bx, ly = ox + self.x, oy + self.y
    local by = oy + self.y + (self.label == "" and 0 or (self.labelH - 1))
    if self.label ~= "" then fNormal:draw(bx, ly, self.label, self:textColor()) end
    local t, b
    if self.hovered or self.open then t, b = 0xff292929, 0xff2e2e2e
    elseif self.editable then t, b = 0xff1f1f1f, 0xff242424
    else t, b = 0x501f1f1f, 0x50242424 end
    gradV(bx + 1, by + 1, self.w - 2, self.itemH - 2, t, b)
    outline(bx, by, self.w, self.itemH, gray(0x0c))
    local vc = argb(self.editable and 0x88 or 0x32, 255, 255, 255)
    fNormal:draw(bx + S(7), by + floor((self.itemH - fNormal.height) / 2), self:shownText(), vc, bx + self.w - S(20))
    drawArrow(bx + self.w - S(12), by + floor((self.itemH - 2 - 1) / 2), vc)
    if self.open and self.editable then
        local lx, lyy, n = bx, by + self.itemH + 1, self:shown()
        local w, itemH, scroll, hoverItem = self.w, self.itemH, self.scroll, self.hoverItem
        local me = self
        overlays[#overlays + 1] = function()
            rect(lx + 1, lyy + 1, w - 2, itemH * n - 2, 0xff232323); outline(lx, lyy, w, itemH * n, 0xff0c0c0c)
            local first = floor(scroll / itemH)
            for r = 0, n - 1 do
                local i = first + r
                if i >= #me.opts then break end
                if r == hoverItem then rect(lx + 1, lyy + itemH * r + 1, w - 2, itemH - 2, 0xff191919) end
                if me:isSel(i) then
                    fBold:draw(lx + S(7), lyy + itemH * r + floor((itemH - fBold.height) / 2), me.opts[i + 1], menuColor())
                else
                    fNormal:draw(lx + S(7), lyy + itemH * r + floor((itemH - fNormal.height) / 2), me.opts[i + 1], 0xc8ffffff)
                end
            end
            popupScrollbar(lx, lyy, w, itemH * n, #me.opts * itemH, scroll)
        end
    end
end

-- Hotkey -------------------------------------------------------------------------------------------
local HOTKEY_MODES = { "Always on", "On hotkey", "Toggle", "Off hotkey" }
local Hotkey = class(Element)
local function new_hotkey(vk, mode)
    local o = setmetatable({}, Hotkey); Element.init(o)
    o.vk, o.mode, o.name = vk, mode, keyName(vk)
    o.waiting, o.latched, o.popOpen, o.popLatched, o.popHover = false, false, false, false, -1
    o.popW, o.rowH, o.toggled, o.prevDown = 100, 20, false, false
    o.same, o.kind, o.w, o.h = true, 9, 0x11, 0xb
    return o
end
function Hotkey:HandleDPI() Element.HandleDPI(self); self.popW, self.rowH = S(100), S(20) end
function Hotkey:popPos() return self.x + self.w - self.popW, self.y + 12 end
function Hotkey:popHovered(px, py)
    local qx, qy = self:popPos()
    return self.popOpen and px >= qx and px <= qx + self.popW and py >= qy and py <= qy + self.rowH * 4
end
function Hotkey:IsHovered(px, py)
    return self:popHovered(px, py) or (px >= self.x - self.w and px <= self.x + 0x19 and py >= self.y and py <= self.y + self.h)
end
function Hotkey:rectHovered(px, py) return px >= self.x and px <= self.x + self.w and py >= self.y and py <= self.y + self.h end
function Hotkey:popupPriority() return self.popOpen and 2 or 0 end
function Hotkey:setKey(k, silent) self.vk = (k == 27) and 0 or k; self.name = keyName(k); if not silent then self:fire() end end
function Hotkey:popMouse(m, px, py)
    if not self.popOpen then return false end
    local qx, qy = self:popPos()
    if m.t == "mm" then
        if self:popHovered(px, py) then self.popHover = floor((py - qy) / self.rowH); return true end
        self.popHover = -1
    elseif m.t == "ld" then
        if self:popHovered(px, py) then self.popLatched = true; return true end
    elseif m.t == "lu" and self.popLatched then
        if self:popHovered(px, py) then
            local i = floor((py - qy) / self.rowH)
            if i >= 0 and i < 4 then self.mode = i; self:fire() end
            self.popOpen, self.popLatched = false, false
            return true
        end
        self.popLatched = false
    end
    return false
end
function Hotkey:HandleMouse(m, px, py)
    if self:popMouse(m, px, py) then return true end
    if self.popOpen then return false end
    if m.t == "mm" then self.hovered = self:IsHovered(px, py); return false
    elseif m.t == "ld" then if not self:IsHovered(px, py) then return false end; self.latched = true; return true
    elseif m.t == "lu" then
        if not self.latched then return false end
        local hv = self:IsHovered(px, py); self.latched = false
        if not hv then return false end
        self.waiting = true; setFocus(self); return true
    elseif m.t == "rd" then if not self:rectHovered(px, py) then return false end; self.latched = true; return true
    elseif m.t == "ru" then
        if not self.latched then return false end
        self.latched = false
        if not self:rectHovered(px, py) then return false end
        self.popOpen, self.popHover = true, -1
        return true
    end
    return false
end
function Hotkey:HandleInput(m)
    if not self.waiting then return false end
    local k
    if m.t == "key" then k = m.vk
    elseif m.t == "ld" then k = 1 elseif m.t == "rd" then k = 2 elseif m.t == "md" then k = 4
    elseif m.t == "xd" then k = m.vk or 5
    else return false end
    if not k then return false end
    self:setKey(k)
    self.waiting = false
    return true
end
function Hotkey:WantsFocus() return self.waiting end
function Hotkey:ResetInputState() self.hovered, self.popOpen, self.popLatched, self.popHover = false, false, false, -1 end
function Hotkey:Render(ox, oy)
    local c = self.waiting and 0xffff0000 or (self.hovered and 0x82ffffff or 0x64ffffff)
    local s = "[" .. self.name .. "]"
    local bitmap = dpi == 1
    fSmall:draw(ox + self.x + self.w - fSmall:width(s) + (bitmap and 1 or -1), oy + self.y + (bitmap and 2 or 0), s, c)
    if self.popOpen then
        local qx, qy = self:popPos()
        local px, py, cur, hv, popW, rowH = ox + qx, oy + qy, self.mode, self.popHover, self.popW, self.rowH
        overlays[#overlays + 1] = function()
            rect(px + 1, py + 1, popW - 2, rowH * 4 - 2, 0xff232323); outline(px, py, popW, rowH * 4, 0xff0c0c0c)
            for i = 0, 3 do
                if i == hv then rect(px + 1, py + rowH * i + 1, popW - 2, rowH - 2, 0xff191919) end
                local f = (i == cur) and fBold or fNormal
                f:draw(px + S(10), py + rowH * i + floor((rowH - f.height) / 2), HOTKEY_MODES[i + 1], i == cur and menuColor() or 0xc8ffffff)
            end
        end
    end
end
-- state: Always on / On hotkey / Toggle / Off hotkey
local function vk_down(vk)
    if vk == 0 then return false end
    if vk == 1 or vk == 2 or vk == 4 then
        local ok, v = pcall(function() return input.is_mouse_down(vk == 1 and 1 or vk == 2 and 2 or 3) end)
        return ok and v or false
    end
    local name = NAME_OF_VK[vk]
    if UIS and name and Enum.KeyCode[name] then
        local ok, v = pcall(function() return UIS:IsKeyDown(Enum.KeyCode[name]) end)
        if ok then return v end
    end
    return false
end
function Hotkey:poll()
    local down = vk_down(self.vk)
    if down and not self.prevDown and self.mode == 2 then self.toggled = not self.toggled end
    self.prevDown = down
    self.isDown = down
end
function Hotkey:active()
    if self.mode == 0 then return true end
    if self.vk == 0 then return false end
    if self.mode == 1 then return self.isDown or false end
    if self.mode == 2 then return self.toggled end
    return not (self.isDown or false)
end

-- ColorPicker -----------------------------------------------------------------------------------------
local ColorPicker = class(Element)
local function new_picker(store, idx, menuColour)
    local o = setmetatable({}, ColorPicker); Element.init(o)
    o.store, o.idx, o.menuColour = store, idx, menuColour
    o.latched, o.open, o.ctxOpen, o.region, o.ctxHover, o.ctxLatched = false, false, false, 0, -1, false
    o.hue, o.sat, o.val = 0, 0, 0
    o.PX, o.PY, o.PW, o.PH, o.SVX, o.SVY, o.SVS, o.HX, o.HY, o.HW, o.HH, o.AX, o.AY, o.AW, o.AH =
        0, 11, 180, 175, 5, 16, 150, 160, 16, 15, 150, 5, 171, 150, 10
    o.same, o.kind, o.w, o.h = true, 12, 0x11, 0xb
    o:fromColour()
    return o
end
function ColorPicker:value() return self.store[self.idx] end
function ColorPicker:HandleDPI()
    Element.HandleDPI(self)
    self.SVS, self.HW, self.HH, self.AW, self.AH = S(150), S(15), S(150), S(150), S(10)
    self.SVX, self.SVY, self.HX, self.HY, self.AX, self.AY = 5, self.h + 5, self.SVS + 10, self.h + 5, 5, self.h + self.SVS + 10
    self.PY, self.PW = self.h, self.HX + self.HW + 5
    self.PH = self.AY + self.AH + 5 - self.PY
end
function ColorPicker:fromColour()
    local c = self:value()
    local r, g, b = CR(c) / 255, CG(c) / 255, CB(c) / 255
    local mx, mn = max(r, g, b), min(r, g, b)
    local d = mx - mn
    self.val = mx
    self.sat = mx > 0 and d / mx or 0
    if d <= 0 then return end
    local hh
    if mx == r then hh = (g - b) / d elseif mx == g then hh = 2 + (b - r) / d else hh = 4 + (r - g) / d end
    self.hue = hh * 60
    if self.hue < 0 then self.hue = self.hue + 360 end
end
local function hsv(h, s, v, a)
    local c = v * s
    local hp = (h % 360) / 60
    local x = c * (1 - abs(hp % 2 - 1))
    local m = v - c
    local r, g, b = 0, 0, 0
    if hp < 1 then r, g = c, x elseif hp < 2 then r, g = x, c elseif hp < 3 then g, b = c, x
    elseif hp < 4 then g, b = x, c elseif hp < 5 then r, b = x, c else r, b = c, x end
    local function q(f) return floor((f + m) * 255 + 0.5) end
    return argb(a, q(r), q(g), q(b))
end
function ColorPicker:apply()
    if self.menuColour then local c = self:value(); accent.r, accent.g, accent.b = CR(c), CG(c), CB(c) end
end
function ColorPicker:set(c) self.store[self.idx] = c; self:fromColour(); self:apply(); self:fire() end
function ColorPicker:swatchHit(px, py) return px >= self.x and px <= self.x + self.w and py >= self.y and py <= self.y + self.h end
function ColorPicker:panelHit(px, py)
    return self.open and px >= self.x + self.PX and px <= self.x + self.PX + self.PW and py >= self.y + self.PY and py <= self.y + self.PY + self.PH
end
function ColorPicker:ctxHit(px, py)
    return self.ctxOpen and px >= self.x + self.w - S(100) and px <= self.x + self.w and py >= self.y + 12 and py <= self.y + 12 + S(40)
end
function ColorPicker:IsHovered(px, py) return self:swatchHit(px, py) or self:panelHit(px, py) or self:ctxHit(px, py) end
function ColorPicker:popupPriority() return (self.open or self.ctxOpen) and 2 or 0 end
function ColorPicker:regionAt(px, py)
    if self:swatchHit(px, py) then return 1 end
    local lx, ly = px - self.x, py - self.y
    if lx >= self.SVX and lx <= self.SVX + self.SVS and ly >= self.SVY and ly <= self.SVY + self.SVS then return 2 end
    if lx >= self.HX and lx <= self.HX + self.HW and ly >= self.HY and ly <= self.HY + self.HH then return 3 end
    if lx >= self.AX and lx <= self.AX + self.AW and ly >= self.AY and ly <= self.AY + self.AH then return 4 end
    return 0
end
function ColorPicker:drag(px, py, r)
    local al = CA(self:value())
    local function cl(f) return f < 0 and 0 or f > 1 and 1 or f end
    if r == 2 then
        self.sat = cl((px - self.SVX - self.x) / self.SVS)
        self.val = 1 - cl((py - self.SVY - self.y) / self.SVS)
    elseif r == 3 then self.hue = 360 - cl((py - self.HY - self.y) / self.HH) * 360
    elseif r == 4 then
        local v = trunc((px - self.AX - self.x) / self.AW * 255 + 0.5)
        al = v < 0 and 0 or (v >= 0xfb and 0xff or v)
    end
    self.store[self.idx] = hsv(self.hue, self.sat, self.val, al)
    self:apply(); self:fire()
end
local function hex_rrggbbaa(c) return string.format("%02X%02X%02X%02X", CR(c), CG(c), CB(c), CA(c)) end
local function parse_rrggbbaa(t)
    t = t:gsub("[%s#]", "")
    if #t ~= 8 or t:find("[^%x]") then return nil end
    return argb(tonumber(t:sub(7, 8), 16), tonumber(t:sub(1, 2), 16), tonumber(t:sub(3, 4), 16), tonumber(t:sub(5, 6), 16))
end
function ColorPicker:ctxMouse(m, px, py)
    if not self.ctxOpen then return false end
    local top = self.y + 12
    if m.t == "mm" then
        if self:ctxHit(px, py) then self.ctxHover = floor((py - top) / S(20)); return true end
        self.ctxHover = -1
    elseif m.t == "ld" and self:ctxHit(px, py) then self.ctxLatched = true; return true
    elseif m.t == "lu" and self.ctxLatched then
        self.ctxLatched = false
        if not self:ctxHit(px, py) then return false end
        local i = floor((py - top) / S(20))
        self.ctxOpen = false
        if i == 0 then
            local hex = hex_rrggbbaa(self:value())
            local ok = pcall(function() setclipboard(hex) end)
            if not ok then pcall(function() notify("Color", hex, 4, false) end) end
        elseif i == 1 then
            local me = self
            Sink.begin(me, "", { on_change = function(t)
                local c = parse_rrggbbaa(t)
                if c then me:set(c); Sink.finish(me) end
            end })
            GS._pasting = me
        end
        return true
    end
    return false
end
function ColorPicker:HandleMouse(m, px, py)
    if self:ctxMouse(m, px, py) then return true end
    if self.ctxOpen then return false end
    if m.t == "mm" then
        if (self:IsHovered(px, py) or self.latched) and self.open then
            if self.latched and self.region > 1 then self:drag(px, py, self.region) end
            return true
        end
        return false
    elseif m.t == "ld" then
        if not self:IsHovered(px, py) then self.open = false; return false end
        self.latched = true; self.region = self:regionAt(px, py)
        if self.open and self.region >= 2 then self:drag(px, py, self.region) end
        return true
    elseif m.t == "lu" then
        if not self.latched then return false end
        self.latched = false
        if not self:IsHovered(px, py) then return false end
        if self.region == 1 then
            self.open = not self.open
            if self.open then self:fromColour() else self.region = 0 end
        end
        return true
    elseif m.t == "rd" then
        if self:swatchHit(px, py) then self.latched = true; return true end
        return false
    elseif m.t == "ru" then
        if not self.latched then return false end
        local hv = self:swatchHit(px, py)
        self.latched = false
        if hv then self.ctxOpen, self.open, self.ctxHover = true, false, -1; return true end
        return false
    end
    return false
end
function ColorPicker:ResetInputState() self.open, self.ctxOpen, self.latched, self.ctxLatched = false, false, false, false end
local HUE_STOPS = { 0xffdc1e1e, 0xffdc1edc, 0xff1e1edc, 0xff1edcdc, 0xff1edc1e, 0xffdcbe1e, 0xffdc1e1e }
function ColorPicker:Render(ox, oy)
    local c = self:value()
    local sx, sy = ox + self.x + 1, oy + self.y + 1
    outline(sx, sy, self.w, self.h - 2, gray(0x0c))
    gradV(sx + 1, sy + 1, self.w - 2, self.h - 4, colAdd(c, 0x00141414) % 16777216 + 0xff000000, colSub(c, 0x00141414) % 16777216 + 0xff000000)
    local bx, by = ox + self.x, oy + self.y
    if self.open then
        local hh, ss, vv, al = self.hue, self.sat, self.val, CA(c)
        local me = self
        overlays[#overlays + 1] = function()
            local px, py = bx + me.PX, by + me.PY
            outline(px, py, me.PW, me.PH, 0xff0c0c0c); outline(px + 1, py + 1, me.PW - 2, me.PH - 2, 0xff282828)
            rect(px + 2, py + 2, me.PW - 4, me.PH - 4, 0xff171717)
            local qx, qy = bx + me.SVX, by + me.SVY
            local SVS = me.SVS
            outline(qx - 1, qy - 1, SVS + 2, SVS + 2, 0xff0c0c0c)
            rect(qx, qy, SVS, SVS, hsv(hh, 1, 1, 255))
            gradH(qx, qy, SVS, SVS, 0xffffffff, 0x00ffffff)
            gradV(qx, qy, SVS, SVS, 0x00000000, 0xff000000)
            local cx, cy = qx + trunc(ss * SVS), qy + trunc((1 - vv) * SVS)
            rect(cx - 1, cy - 1, 2, 2, 0x78ffffff); outline(cx - 2, cy - 2, 4, 4, 0xff0c0c0c)
            local hx, hy = bx + me.HX, by + me.HY
            outline(hx - 1, hy - 1, me.HW + 2, me.HH + 2, 0xff0c0c0c)
            for i = 0, 5 do
                local y1 = hy + floor(me.HH * i / 6)
                local y2 = hy + floor(me.HH * (i + 1) / 6)
                gradV(hx, y1, me.HW, y2 - y1, HUE_STOPS[i + 1], HUE_STOPS[i + 2])
            end
            local hc = hy + trunc((360 - hh) / 360 * me.HH)
            rect(hx - 1, hc - 1, me.HW + 2, 2, 0x78ffffff); outline(hx - 2, hc - 2, me.HW + 4, 4, 0x96000000)
            local ax, ay = bx + me.AX, by + me.AY
            outline(ax - 1, ay - 1, me.AW + 2, me.AH + 2, 0xff0c0c0c)
            rect(ax, ay, me.AW, me.AH, 0xff282828); rect(ax, ay, me.AW, me.AH, hsv(hh, ss, vv, al))
            local ac = ax + trunc(al / 255 * me.AW)
            rect(ac - 1, ay - 1, 2, me.AH + 2, 0x78ffffff); outline(ac - 2, ay - 2, 4, me.AH + 4, 0x96000000)
        end
    end
    if self.ctxOpen then
        local px, py, hv, pw, rh = bx + self.w - S(100), by + 12, self.ctxHover, S(100), S(20)
        overlays[#overlays + 1] = function()
            rect(px + 1, py + 1, pw - 2, rh * 2 - 2, 0xff232323); outline(px, py, pw, rh * 2, 0xff0c0c0c)
            local items = { "Copy", "Paste" }
            for i = 0, 1 do
                if i == hv then rect(px + 1, py + rh * i + 1, pw - 2, rh - 2, 0xff191919) end
                fNormal:draw(px + S(10), py + rh * i + floor((rh - fNormal.height) / 2), items[i + 1], 0xc8ffffff)
            end
        end
    end
end

-- Listbox / Textbox -------------------------------------------------------------------------------------
local function inputFrame(x, y, w, h, a)
    outline(x, y, w, h, a + 0x323232); outline(x + 1, y + 1, w - 2, h - 2, a + 0x101010); rect(x + 2, y + 2, w - 4, h - 4, a + 0x191919)
end
local Listbox = class(Element)
local function new_listbox(W, H, store, idx, search)
    local o = setmetatable({}, Listbox); Element.init(o)
    o.store, o.idx, o.search, o.items, o.ids, o.sel, o.scroll, o.rowH, o.query = store, idx, search, {}, {}, -1, 0, 0x12, ""
    o.w, o.h, o.kind = W, H, 6
    return o
end
function Listbox:HandleDPI() Element.HandleDPI(self); self.rowH = S(0x12) end
function Listbox:HandleResize(cw) self.w = std_width(cw) end
function Listbox:rows() return floor((self.h - (self.search and (self.rowH + 1) or 0)) / self.rowH) end
function Listbox:set_items(list, ids) self.items, self.ids, self.sel, self.scroll = list, ids or {}, -1, 0 end
function Listbox:view()
    local q = (Sink.active(self) and Sink.get()) or self.query or ""
    local v, ql = {}, q:lower()
    for i = 1, #self.items do
        if ql == "" or tostring(self.items[i]):lower():find(ql, 1, true) then v[#v + 1] = i end
    end
    return v
end
function Listbox:select_id(id)
    for i = 1, #self.items do
        if (self.ids[i] or (i - 1)) == id then self.sel = i - 1; self.store[self.idx] = id; return true end
    end
    return false
end
function Listbox:HandleMouse(m, px, py)
    local sy = self.search and (self.rowH + 1) or 0
    if m.t == "ld" and self.search and self:IsHovered(px, py) and (py - self.y) < sy then setFocus(self); return true end
    local view = self:view()
    if #view == 0 then return false end
    local ly = py - self.y - sy
    if m.t == "ld" and self:IsHovered(px, py) and ly >= 0 then
        local i = floor((ly + self.scroll) / self.rowH)
        if i >= #view then return false end
        local real = view[i + 1]
        self.sel = real - 1
        self.store[self.idx] = self.ids[real] ~= nil and self.ids[real] or (real - 1)
        self:fire(); return true
    end
    if m.t == "wheel" and self:IsHovered(px, py) then
        local mx = max((#view - self:rows()) * self.rowH, 0)
        self.scroll = clamp(self.scroll + (m.delta > 0 and -self.rowH * 4 or self.rowH * 4), 0, mx)
        return true
    end
    return false
end
function Listbox:onFocus() local me = self; Sink.begin(me, me.query, { on_change = function(t) me.query = t; me.scroll = 0 end, filter = function(t) return t:sub(1, 63) end }) end
function Listbox:onBlur() Sink.finish(self) end
function Listbox:HandleInput(m)
    if not self.search or focused ~= self then return false end
    if m.t == "key" then
        if m.vk == 27 then setFocus(nil); return true end
        if Sink.fallback then Sink.key(m.name or "") end
        return true
    end
    return false
end
function Listbox:WantsFocus() return self.search and focused == self end
function Listbox:Render(ox, oy)
    local bx, by = ox + self.x, oy + self.y
    rect(bx + 1, by + 1, self.w - 2, self.h - 2, self.editable and 0xff232323 or 0x50232323); outline(bx, by, self.w, self.h, 0xff0c0c0c)
    if self.search then
        local a = self.editable and 0xff000000 or 0x50000000
        inputFrame(bx + 1, by + 1, self.w - 2, self.rowH, a)
        local tc = focused == self and menuColor() or 0xc8ffffff
        if not self.editable then tc = with_a(tc, 0x50) end
        fNormal:draw(bx + 6, by + 1 + floor((self.rowH - fNormal.height) / 2), (Sink.active(self) and Sink.get() or self.query) .. "_", tc, bx + self.w - 5)
        by = by + self.rowH + 1
    end
    local view = self:view()
    local first, n = floor(self.scroll / self.rowH), self:rows()
    for r = 0, n - 1 do
        local vi = first + r + 1
        if vi > #view then break end
        local real = view[vi]
        local ry = by + self.rowH * r
        if real - 1 == self.sel then rect(bx + 1, ry + 1, self.w - 2, self.rowH - 2, 0xff1a1a1a) end
        local cur = self.ids[real] ~= nil and self.ids[real] == self.store[self.idx]
        local c = cur and menuColor() or 0xc8ffffff
        if not self.editable then c = with_a(c, 0x50) end
        fNormal:draw(bx + 10, ry + floor((self.rowH - fNormal.height) / 2), tostring(self.items[real]), c, bx + self.w - 10)
    end
end

local Textbox = class(Element)
local function new_textbox()
    local o = setmetatable({}, Textbox); Element.init(o)
    o.text = ""; o.w, o.h, o.kind = 0x9e, 0x14, 10
    return o
end
function Textbox:HandleResize(cw) local w = cw - S(100); if w > S(200) then w = S(200) end; if w < S(40) then w = S(40) end; self.w = w end
function Textbox:HandleMouse(m, px, py)
    if not self.visible or m.t ~= "ld" or not self:IsHovered(px, py) then return false end
    setFocus(self); return true
end
function Textbox:onFocus() local me = self; Sink.begin(me, me.text, { on_change = function(t) me.text = t end, filter = function(t) return t:sub(1, 63) end }) end
function Textbox:onBlur() Sink.finish(self); if self.onCommit then self.onCommit(self.text) end end
function Textbox:HandleInput(m)
    if m.t == "key" then
        if m.vk == 27 or m.vk == 13 then setFocus(nil)
        elseif Sink.fallback then Sink.key(m.name or "") end
        return true
    end
    return false
end
function Textbox:WantsFocus() return focused == self end
function Textbox:Render(ox, oy)
    local bx, by = ox + self.x, oy + self.y
    rect(bx + 1, by + 1, self.w - 2, self.h - 2, self.editable and 0xff232323 or 0x50232323); outline(bx, by, self.w, self.h, 0xff0c0c0c)
    if not self.editable then return end
    inputFrame(bx + 1, by + 1, self.w - 2, self.h - 2, 0xff000000)
    local c = focused == self and menuColor() or 0xc8ffffff
    fNormal:draw(bx + 6, by + floor((self.h - fNormal.height) / 2), self.text .. "_", c, bx + self.w - 10)
end

-- Rage "Weapon type" selector (Combo subclass drawing icon + enable checkbox) --------------------------------
local WeaponSelect = class(Element)
GS.weaponEnabled = { [8] = true, [9] = true, [11] = true }
local function new_weaponselect(opts, vals, store, idx)
    local o = setmetatable({}, WeaponSelect); Element.init(o)
    o.opts, o.vals, o.store, o.idx = opts, vals, store, idx
    o.enabled = GS.weaponEnabled
    o.open, o.pressed, o.hoverItem, o.scroll, o.rowH = false, false, -1, 0, 0x1e
    o.ctxOpen, o.ctxLatched, o.rLatched, o.ctxHover, o.ctxTarget, o.ctxX, o.ctxY = false, false, false, -1, -1, 0, 0
    o.kind, o.lp = 4, 0
    return o
end
function WeaponSelect:HandleDPI() self.rowH = S(0x1e) end
function WeaponSelect:fills() return true end
function WeaponSelect:HandleResize(cw) self.w = cw end
function WeaponSelect:value() return self.store[self.idx] or 0 end
function WeaponSelect:sel() for i = 1, #self.opts do if self.vals[i] == self:value() then return i - 1 end end return 0 end
function WeaponSelect:shown() return min(#self.opts, 8) end
function WeaponSelect:popupPriority() return (self.open or self.ctxOpen) and 2 or 0 end
function WeaponSelect:boxHit(px, py) return px >= self.x and px <= self.x + self.w and py >= self.y and py <= self.y + self.h end
function WeaponSelect:listHit(px, py)
    return self.open and px >= self.x and px <= self.x + self.w and py > self.y + self.h and py <= self.y + self.h + 1 + self:shown() * self.rowH
end
function WeaponSelect:ctxW() return S(100) end
function WeaponSelect:ctxRow() return S(20) end
function WeaponSelect:ctxHit(px, py)
    return self.ctxOpen and px >= self.ctxX and px <= self.ctxX + self:ctxW() and py >= self.ctxY and py <= self.ctxY + self:ctxRow() * 2
end
function WeaponSelect:IsHovered(px, py) return self:boxHit(px, py) or self:listHit(px, py) or self:ctxHit(px, py) end
function WeaponSelect:HandleMouse(m, px, py)
    local row = floor((py - (self.y + self.h + 1)) / self.rowH)
    local i = floor(self.scroll / self.rowH) + row
    if self.ctxOpen then
        if m.t == "mm" then self.ctxHover = self:ctxHit(px, py) and floor((py - self.ctxY) / self:ctxRow()) or -1; return self:ctxHit(px, py) end
        if m.t == "ld" then if self:ctxHit(px, py) then self.ctxLatched = true; return true end; self.ctxOpen = false; return false end
        if m.t == "lu" and self.ctxLatched then
            self.ctxLatched = false
            if not self:ctxHit(px, py) then return false end
            local item = floor((py - self.ctxY) / self:ctxRow())
            self.ctxOpen = false
            if GS._weaponContext and self.ctxTarget >= 0 and self.ctxTarget < 12 and item >= 0 and item < 2 then GS._weaponContext(self.ctxTarget, item) end
            return true
        end
        if m.t == "rd" or m.t == "ru" then if not self:ctxHit(px, py) then self.ctxOpen = false else return true end end
    end
    if m.t == "rd" then if self:boxHit(px, py) or self:listHit(px, py) then self.rLatched = true; return true end; return false end
    if m.t == "ru" then
        if not self.rLatched then return false end
        self.rLatched = false
        if self:listHit(px, py) and i < #self.opts then self.ctxTarget = self.vals[i + 1]
        elseif self:boxHit(px, py) then self.ctxTarget = self:value()
        else return false end
        self.ctxX, self.ctxY, self.ctxOpen, self.ctxHover = px, py, true, -1
        return true
    end
    if m.t == "mm" then self.hovered = self:boxHit(px, py); self.hoverItem = self:listHit(px, py) and row or -1; return self.open and self:listHit(px, py) end
    if m.t == "ld" then if not self:IsHovered(px, py) then self.open = false; return false end; self.pressed = true; return true end
    if m.t == "lu" then
        if not self.pressed then return false end
        self.pressed = false
        if self:listHit(px, py) and i < #self.opts then
            if px - self.x < S(7) + S(13) + S(8) + 4 then self.enabled[self.vals[i + 1]] = not self.enabled[self.vals[i + 1]]; return true end
            if self:value() ~= self.vals[i + 1] then self.store[self.idx] = self.vals[i + 1]; self:fire() end
            self.open = false; return true
        end
        if self:boxHit(px, py) then self.open = not self.open; return true end
        return false
    end
    if m.t == "wheel" and self.open and self:listHit(px, py) then
        local mx = (#self.opts - 8) * self.rowH
        self.scroll = clamp(self.scroll + (m.delta > 0 and -self.rowH * 4 or self.rowH * 4), 0, mx)
        return true
    end
    return false
end
function WeaponSelect:ResetInputState() self.open, self.pressed, self.hoverItem, self.ctxOpen, self.ctxLatched, self.rLatched = false, false, -1, false, false, false end
function WeaponSelect:drawRow(ox, oy, rh, i, bold, lit)
    local t = self.vals[i + 1]
    local ic = weaponIcons and weaponIcons[t]
    if ic then
        local iw, ih = ic.w * dpi, ic.h * dpi
        local ix = ox + self.w - rint(iw) - S(40)
        local iy = oy + (ih < rh and floor((rh - ih) / 2) or 0)
        local a = (lit or i == self:sel()) and 0xc8 or 0x50
        C.baked(ic.d, ix, iy, ic.cell, 4, 255, 255, 255, a, dpi)
    end
    Checkbox.drawBox(ox + S(13), oy + floor((rh - S(8)) / 2), self.enabled[t] == true, false)
    local f = bold and fBold or fNormal
    f:draw(ox + S(13) + S(20), oy - 1 + floor((rh - f.height) / 2), self.opts[i + 1], 0xc8ffffff)
end
function WeaponSelect:renderContext(ox, oy)
    if not self.ctxOpen then return end
    local px, py, pw, rh, hv = ox + self.ctxX, oy + self.ctxY, self:ctxW(), self:ctxRow(), self.ctxHover
    overlays[#overlays + 1] = function()
        rect(px + 1, py + 1, pw - 2, rh * 2 - 2, 0xff232323); outline(px, py, pw, rh * 2, 0xff0c0c0c)
        local items = { "Copy", "Paste" }
        for k = 0, 1 do
            if k == hv then rect(px + 1, py + rh * k + 1, pw - 2, rh - 2, 0xff191919) end
            fNormal:draw(px + S(10), py + rh * k + floor((rh - fNormal.height) / 2), items[k + 1], 0xc8ffffff)
        end
    end
end
function WeaponSelect:Render(ox, oy)
    local bx, by = ox + self.x, oy + self.y
    self:drawRow(bx + S(7), by, self.h, self:sel(), true, true)
    drawArrow(bx + self.w - S(12), by + floor((self.h - 2 - 1) / 2), 0x88ffffff)
    if not self.open then self:renderContext(ox, oy); return end
    local ly, n, first, cur, hv = by + self.h + 1, self:shown(), floor(self.scroll / self.rowH), self:sel(), self.hoverItem
    local me = self
    overlays[#overlays + 1] = function()
        rect(bx + 1, ly + 1, me.w - 2, me.rowH * n - 2, 0xff232323); outline(bx, ly, me.w, me.rowH * n, 0xff0c0c0c)
        for r = 0, n - 1 do
            if first + r >= #me.opts then break end
            if r == hv then rect(bx + 1, ly + me.rowH * r + 1, me.w - 2, me.rowH - 2, 0xff191919) end
            me:drawRow(bx + S(7), ly + me.rowH * r, me.rowH, first + r, first + r == cur, r == hv)
        end
        popupScrollbar(bx, ly, me.w, me.rowH * n, #me.opts * me.rowH, me.scroll)
    end
    self:renderContext(ox, oy)
end

-------------------------------------------------------------------------------
-- Child (groupbox), Tab, Menu
-------------------------------------------------------------------------------
local menu -- forward
local Child = class(Element)
local function new_child(title, BX, BW, BY, BH)
    local o = setmetatable({}, Child); Element.init(o)
    o.title, o.items = title, {}
    o.bx, o.bw, o.by, o.bh = BX, BW, BY, BH
    o.padX, o.padY, o.movable, o.scrollable = 20, 10, true, false
    o.scroll, o.content, o.status, o.sbDrag, o.sbGrab = 0, 0, 0, false, 0
    o.anchorX, o.anchorY = 0, 0
    o.autoH, o.autoH0 = 0, 0
    o.d0 = { BX, BW, BY, BH }
    o.kind = 7
    return o
end
function Child:HandleDPI()
    self.padX, self.padY = S(20), S(10)
    if self.autoH0 == 0 then self.autoH0 = self.autoH end
    self.autoH = S(self.autoH0)
    for _, e in ipairs(self.items) do e:HandleDPI() end
end
function Child:resetLayout()
    self.bx, self.bw, self.by, self.bh = self.d0[1], self.d0[2], self.d0[3], self.d0[4]
    self.scroll, self.status = 0, 0
end
function Child:add(e) e.parent = self; self.items[#self.items + 1] = e; return e end
function Child:layout()
    local cur, row = self.padX, self.padX
    for _, e in ipairs(self.items) do
        if e.visible then
            if e:fills() then
                e.x, e.y = e.lp, 0
                e:HandleResize(self.w)
                e.h = self.h
            else
                if not e.same then
                    e.y = cur; e.x = e.lp + self.padX
                    if e.h > 0 then row = cur; cur = cur + 5 + e.h end
                elseif e.kind == 12 or e.kind == 9 then
                    e.x = e.lp - e.w + self.w - self.padX * 2; e.y = row + 1; row = row + 5 + e.h
                else
                    e.x = e.lp + self.padX; e.y = row
                end
                e:HandleResize(self.w)
            end
        end
    end
    self.scrollable = #self.items >= 2 and cur > self.h - 5
    self.content = self.scrollable and (self.padX + cur) or 0
    if not self.scrollable then self.scroll = 0 end
    self:scrollBy(0)
end
function Child:maxScroll() return self.content > self.h and (self.content - self.h) or 0 end
function Child:scrollBy(d) self.scroll = clamp(self.scroll + d, 0, self:maxScroll()) end
function Child:thumbLen()
    local track = self.h - 2
    return self.content ~= 0 and (floor(track * self.h / self.content + 0.5) + 1) or track
end
function Child:thumbTop()
    local tl = self:thumbLen()
    return self:maxScroll() ~= 0 and floor((self.h - 2 - tl) * self.scroll / self:maxScroll()) or 0
end
function Child:ResetInputState() for _, e in ipairs(self.items) do e:ResetInputState() end end
function Child:scrollbarMouse(m, lx, ly)
    local tl = self:thumbLen()
    local tt = 2 + self:thumbTop()
    local view = self.h - 2
    if m.t == "mm" and self.sbDrag then
        local d = ly - self.sbGrab
        if d < 1 then self.scroll = 0
        elseif view < tl + 1 + d then self.scroll = self:maxScroll()
        elseif tl < view then self.scroll = floor(self:maxScroll() * (d - 1) / (view - tl)) end
        return true
    end
    if m.t == "ld" then
        if lx < self.w - 7 or lx > self.w - 1 or ly < 1 or ly > view then return false end
        if ly >= tt and ly <= tt + tl then self.sbDrag = true; self.sbGrab = ly - tt
        else self:scrollBy(ly < tt and (1 - view) or (view - 1)) end
        return true
    end
    return false
end
local function hasPopup(e) return e.popupPriority and e:popupPriority() ~= 0 end
function Child:HandleMouse(m, px, py)
    local lx, ly0 = px - self.x, py - self.y
    local ly, outside = ly0, false
    if self.scrollable then outside = lx < 5 or lx > self.w - 10 or ly0 < 20 or ly0 > self.h - 10; ly = ly + self.scroll end
    if m.t == "lu" then self.status = 0; if self.sbDrag then self.sbDrag = false; return true end end
    if self.scrollable and self:scrollbarMouse(m, lx, ly0) then
        for _, e in ipairs(self.items) do e:ResetInputState() end
        return true
    end
    for _, e in ipairs(self.items) do
        if e.editable and e.visible and (not outside or hasPopup(e)) and e:HandleMouse(m, lx, ly) then return true end
    end
    if m.t == "ld" and self:IsHovered(px, py) then
        self.anchorX, self.anchorY = px, py
        if not layoutLocked and self.movable then
            local g = S(15)
            if self.w - g < lx and self.h - g < ly0 then self.status = 2; return true end
            if ly0 < g then self.status = 1; return true end
        end
    elseif m.t == "mm" and not layoutLocked and self.movable and self.status ~= 0 then
        local tx, ty = floor((menu.sw - 0x69) / 24), floor((menu.sh - 0x23) / 24)
        local dx, dy = px - self.anchorX, py - self.anchorY
        local nbx, nby, nbw, nbh = self.bx, self.by, self.bw, self.bh
        if self.status == 1 then
            if abs(dx) >= tx then nbx = max(0, min(24 - self.bw, self.bx + (dx < 1 and -1 or 1))) end
            if abs(dy) >= ty then nby = max(0, min(24 - self.bh, self.by + (dy < 1 and -1 or 1))) end
        else
            if abs(dx) >= tx then nbw = max(1, min(24 - self.bx, self.bw + (dx < 1 and -1 or 1))) end
            if abs(dy) >= ty then nbh = max(1, min(24 - self.by, self.bh + (dy < 1 and -1 or 1))) end
        end
        if nbx ~= self.bx or nby ~= self.by or nbw ~= self.bw or nbh ~= self.bh then
            local t = menu.tabs[menu.cur]
            local hit
            if self.status == 1 then
                for _, o in ipairs(t.children) do
                    if o ~= self and nbx < o.bx + o.bw and o.bx < nbx + self.bw and nby < o.by + o.bh and o.by < nby + self.bh then hit = o; break end
                end
            end
            if hit then
                self.bx, hit.bx = hit.bx, self.bx; self.bw, hit.bw = hit.bw, self.bw
                self.by, hit.by = hit.by, self.by; self.bh, hit.bh = hit.bh, self.bh
            else self.bx, self.by, self.bw, self.bh = nbx, nby, nbw, nbh end
            self.anchorX, self.anchorY = px, py
            t:placeChildren()
        end
        return true
    end
    if not self.scrollable then return false end
    if m.t == "wheel" and self:IsHovered(px, py) then
        local step = S(20)
        self:scrollBy(m.delta > 0 and -step or step)
        for _, e in ipairs(self.items) do e:ResetInputState() end
        return true
    end
    return false
end
function Child:Render(ox, oy)
    local X, Y, W, H = ox + self.x, oy + self.y, self.w + 1, self.h + 1
    local edge = self.status == 2 and menuColor() or gray(0x28)
    outline(X, Y, W, H, gray(0x0c)); outline(X + 1, Y + 1, W - 2, H - 2, edge); rect(X + 2, Y + 2, W - 4, H - 4, gray(0x17))
    local tw = fBold:width(self.title)
    rect(X + 11, Y, tw + 6, 2, gray(CFG.BG))
    fBold:draw(X + 15, Y - 5, self.title, gray(0, 120))
    fBold:draw(X + 14, Y - 6, self.title, self.status == 1 and with_a(menuColor(), 253) or gray(0xcd, 253))
    C.scissor_push(X + 2, self.scrollable and (Y + 7) or (Y + 2), X + W - 2, Y + H - 2)
    local ioX, ioY = X, Y - self.scroll
    for _, e in ipairs(self.items) do if e.visible then e:Render(ioX, ioY) end end
    C.scissor_pop()
    if not self.scrollable and self.movable and not layoutLocked then
        local rx, by2 = X + W - 2, Y + H - 2
        for k = 0, 4 do
            rect(rx - k, by2 - 5 + k, k + 1, 1, edge)
            rect(rx - k - 1, by2 - 5 + k, 1, 1, with_a(edge, 0xb3))
        end
    end
    if self.scrollable then
        if self.scroll > 0 then
            gradV(X + 2, Y + 7, self.w - 9, 20, 0xff171717, 0x00171717)
            local ax, ay = X + self.w - S(17), Y + 1 + S(9)
            rect(ax + 2, ay, 1, 1, 0xc8ffffff); rect(ax + 1, ay + 1, 3, 1, 0xc8ffffff); rect(ax, ay + 2, 5, 1, 0xc8ffffff); rect(ax, ay + 3, 5, 1, 0xff000000)
        end
        if self.scroll < self:maxScroll() then
            gradV(X + 2, Y + self.h - 21, self.w - 9, 20, 0x00171717, 0xff171717)
            local ax, ay = X + self.w - S(17), Y + self.h - 1 - S(9)
            rect(ax, ay, 5, 1, 0xff000000); rect(ax, ay + 1, 5, 1, 0xc8ffffff); rect(ax + 1, ay + 2, 3, 1, 0xc8ffffff); rect(ax + 2, ay + 3, 1, 1, 0xc8ffffff)
        end
        local track, tl, ty = self.h - 2, self:thumbLen(), self:thumbTop()
        rect(X + self.w - 7, Y + 2, 6, track, gray(0x28))
        rect(X + self.w - 6, Y + 2 + ty, 5, tl, gray(0x41))
    end
end

-------------------------------------------------------------------------------
-- TAB ICONS: retained, pixel-accurate (1px squares parented to one root per icon).
-- Built once; afterwards only the root's position / opacity changes.
-------------------------------------------------------------------------------
local TabIcons = { roots = {}, ok = nil, placed = {}, shown = {} }
function TabIcons.build()
    if TabIcons.ok ~= nil then return TabIcons.ok end
    local data = GS._tabIconsMax
    if not data then TabIcons.ok = false; return false end
    local ok, err = pcall(function()
        for k = 1, 8 do
            local ic = data[k]
            local root = Drawing.new("Square")
            pcall(function() root.Filled = true end)
            root.Color = Color3.fromRGB(0, 0, 0); root.Transparency = 0.01
            root.Size = Vector2.new(48, 48); root.Position = Vector2.new(-100, -100)
            root.ZIndex = CFG.Z_BASE + 9000 + k * 2
            root.Visible = false
            local kids = {}
            local d, cell, lv = ic.d, ic.cell, ic.lv
            for n = 1, #d, 5 do
                local c = Drawing.new("Square")
                pcall(function() c.Filled = true end)
                c.Parent = root
                c.Position = Vector2.new(d[n] * cell, d[n + 1] * cell)
                c.Size = Vector2.new(d[n + 2] * cell, d[n + 3] * cell)
                c.Color = Color3.fromRGB(210, 210, 210)
                local a = (d[n + 4] >= lv) and 1 or (d[n + 4] / lv)
                c.Transparency = a
                c.ZIndex = root.ZIndex + 1
                c.Visible = false
                kids[#kids + 1] = { d = c, a = a }
            end
            TabIcons.roots[k] = { root = root, kids = kids, alpha = -1, X = -100, Y = -100, vis = false }
        end
    end)
    TabIcons.ok = ok
    if not ok then warn("[gamesense] retained tab icons unavailable (" .. tostring(err) .. "), using chunky fallback") end
    return ok
end
local function ti_setvis(ic, v)
    if ic.vis == v then return end
    ic.vis = v
    ic.root.Visible = v
    for _, kd in ipairs(ic.kids) do kd.d.Visible = v end
    ic.alpha = -1
end
function TabIcons.begin() TabIcons.placed = {} end
function TabIcons.place(k, x, y, a)
    local ic = TabIcons.roots[k]
    if not ic then return end
    TabIcons.placed[k] = true
    ti_setvis(ic, true)
    if ic.X ~= x or ic.Y ~= y then ic.X, ic.Y = x, y; ic.root.Position = Vector2.new(x, y) end
    a = floor(clamp(a, 0, 255))
    if ic.alpha ~= a then
        ic.alpha = a
        local f = a / 255
        for _, kd in ipairs(ic.kids) do kd.d.Transparency = kd.a * f end
    end
end
function TabIcons.finish()
    for k, ic in pairs(TabIcons.roots) do if not TabIcons.placed[k] then ti_setvis(ic, false) end end
end
function TabIcons.hide_all() for _, ic in pairs(TabIcons.roots) do ti_setvis(ic, false) end end
function TabIcons.destroy()
    for _, ic in pairs(TabIcons.roots) do
        pcall(function() for _, kd in ipairs(ic.kids) do kd.d:Remove() end; ic.root:Remove() end)
    end
    TabIcons.roots = {}
end

-- Tab -------------------------------------------------------------------------------------------------
local ICON_OF_TAB = { 0, 6, 1, 2, 3, 4, 5, 7 } -- tab index (1..8) -> icon strip index
local TAB_NAMES = { "RAGE", "AA", "LEGIT", "VISUALS", "MISC", "SKINS", "PLAYERS", "CONFIG" }
local Tab = class(Element)
local function new_tab(i, X, Y)
    local o = setmetatable({}, Tab); Element.init(o)
    o.index, o.children, o.name = i, {}, TAB_NAMES[i]
    o.x, o.y, o.w, o.h, o.lp = X, Y, 0x4b, 0x40, 0
    return o
end
function Tab:HandleDPI() Element.HandleDPI(self); for _, c in ipairs(self.children) do c:HandleDPI() end end
function Tab:ResetInputState() for _, c in ipairs(self.children) do c:ResetInputState() end end
function Tab:HandleMouse(m, px, py)
    if m.t == "ld" or m.t == "mm" then
        if self:IsHovered(px, py) then
            if m.t == "ld" then menu:switchTab(self.index); return true end
            self.hovered = true; return false
        end
        self.hovered = false
    end
    if menu.cur == self.index then
        for _, c in ipairs(self.children) do if c.visible and c:HandleMouse(m, px, py) then return true end end
    end
    return false
end
function Tab:placeChildren()
    local B = 24
    local pad = S(10)
    local x0 = self.w + pad + menu.tabStartX
    local x1 = menu.sw - (menu.tabEndX + pad)
    local y0 = menu.tabStartY + pad
    local y1 = menu.sh - (menu.tabEndY + pad)
    local col = {}
    for i = 0, 23 do col[i] = 0 end
    for _, c in ipairs(self.children) do
        c.menu = menu
        if c.visible then
            local top = col[c.bx < 24 and c.bx or 23] + y0
            local p = c.padY
            c.w = trunc(c.bw / B * (x1 - x0))
            local nx = trunc(c.bx * ((x1 - x0) / B) + x0)
            local ny
            if c.autoH ~= 0 then
                local hh = c.autoH + p * 2
                for i = c.bx, min(c.bw, 24) - 1 do col[i] = hh end
                c.h = hh
                ny = trunc(((y1 - top) / B) * c.by + top)
            else
                c.h = trunc(c.bh / B * (y1 - top))
                ny = trunc(c.by * ((y1 - top) / B) + top)
            end
            c.x, c.y = nx + p, ny + p
            c.w, c.h = c.w - 2 * p, c.h - 2 * p
            if c.bx + c.bw > 23 and c.x + c.w ~= x1 - p then c.w = (x1 - p) - c.x end
            if c.autoH == 0 and c.by + c.bh > 23 and c.y + c.h ~= y1 - p then c.h = (y1 - p) - c.y end
            c:layout()
        end
    end
end
function Tab:Render(ox, oy)
    local active = menu.cur == self.index
    local a = active and 255 or (self.hovered and 0xc8 or 0x64)
    local ix, iy = ox + self.x + floor((self.w - 48) / 2), oy + self.y + floor((self.h - 48) / 2)
    local k = ICON_OF_TAB[self.index]
    local ids = CFG.TAB_ICON_ASSETS
    if ids and ids[k + 1] then C.image(ids[k + 1], ix, iy, 48, 48, 0xffd2d2d2, a)
    elseif CFG.ICON_DETAIL ~= "low" and TabIcons.build() then
        TabIcons.place(k + 1, ix, iy, a * C.state.alpha)
    elseif GS._tabIconsLow and GS._tabIconsLow[k + 1] then
        local ic = GS._tabIconsLow[k + 1]
        C.baked(ic.d, ix, iy, ic.cell, ic.lv, 210, 210, 210, a, 1)
    end
    if active then for _, c in ipairs(self.children) do if c.visible then c:Render(ox, oy) end end end
end

-- Menu ----------------------------------------------------------------------------------------------------
local Menu = {}
Menu.__index = Menu
local function new_menu()
    local o = setmetatable({}, Menu)
    o.px, o.py, o.sw, o.sh = 0, 0, WW, WH
    o.minW, o.minH = WW, WH
    o.isOpen, o.dragging, o.resizing = true, false, false
    o.lbtn, o.rbtn = false, false
    o.mx, o.my, o.ax, o.ay = 0, 0, 0, 0
    o.tabs, o.cur = {}, 5
    o.fade, o.fadeTick, o.alpha = 0, 0, 1
    o.tabStartX, o.tabStartY, o.tabEndX, o.tabEndY = 7, 10, 7, 6
    return o
end
function Menu:relayout() for _, t in ipairs(self.tabs) do t:placeChildren() end end
function Menu:gripSize() return S(15) end
function Menu:forward(m)
    self.mx, self.my = m.x, m.y
    local rx, ry = m.x - self.px, m.y - self.py
    local r = false
    for i = #self.tabs, 1, -1 do
        if self.tabs[i].visible and self.tabs[i]:HandleMouse(m, rx, ry) then r = true end
    end
    return r
end
function Menu:inside() return self.mx >= self.px and self.mx <= self.px + self.sw and self.my >= self.py and self.my <= self.py + self.sh end
function Menu:onLButtonDown(m)
    self.lbtn = true
    if self:forward(m) then return true end
    if not self:inside() then setFocus(nil); return false end
    for _, t in ipairs(self.tabs) do t:ResetInputState() end
    setFocus(nil)
    if self.sw - self:gripSize() < self.mx - self.px and self.sh - self:gripSize() < self.my - self.py then self.resizing = true else self.dragging = true end
    self.ax, self.ay = self.mx, self.my
    return true
end
function Menu:onLButtonUp(m)
    self.dragging, self.resizing, self.lbtn = false, false, false
    local r = self:forward(m)
    self.dragging, self.resizing, self.lbtn = false, false, false
    if focused and focused.dragging ~= nil then focused.dragging = false end
    return r
end
function Menu:onMouseMove(m)
    local r = self:forward(m)
    if self.dragging then
        local nx, ny = self.px - self.ax + self.mx, self.py - self.ay + self.my
        local cw, ch = render.screen_size()
        nx = max(-floor(self.sw / 3), min(nx, cw - floor(self.sw / 3)))
        ny = max(-floor(self.sh / 3), min(ny, ch - floor(self.sh / 3)))
        if nx ~= self.px or ny ~= self.py then self.ax, self.ay = self.mx, self.my; self.px, self.py = nx, ny end
    elseif self.resizing and (self.mx ~= self.ax or self.my ~= self.ay) then
        local nw, nh = self.sw + self.mx - self.ax, self.sh + self.my - self.ay
        local ow, oh = self.sw, self.sh
        if self.minW <= nw then self.sw = nw; self.ax = self.mx end
        if self.minH <= nh then self.sh = nh; self.ay = self.my end
        if ow ~= self.sw or oh ~= self.sh then self:relayout() end
    end
    return r or self:inside()
end
function Menu:handle(m)
    if not self.isOpen or self.fade ~= 0 then return false end
    if focused and focused:WantsFocus() and focused:HandleInput(m) then return true end
    local t = m.t
    if t == "mm" then return self:onMouseMove(m)
    elseif t == "ld" then return self:onLButtonDown(m)
    elseif t == "lu" then return self:onLButtonUp(m)
    elseif t == "rd" then self.rbtn = true; local r = self:forward(m); return r or self:inside()
    elseif t == "ru" then self.rbtn = false; return self:forward(m)
    elseif t == "wheel" then return self:forward(m) end
    return false
end
function Menu:switchTab(i)
    if i == self.cur or i > #self.tabs then return end
    self.tabs[self.cur]:ResetInputState()
    self.cur = i
end
function Menu:toggle()
    self.fadeTick = now()
    if self.isOpen then self.fade = 1 else self.isOpen = true; self.fade = 2 end
    pcall(function() input.set_cursor_unlocked(self.fade == 2) end)
end
function Menu:updateFade()
    local t = (now() - self.fadeTick) / 0.150
    local n = CFG.FADE_STEPS or 0
    if n <= 0 then t = 2 end
    local qt = (n > 0) and (floor(clamp(t, 0, 1) * n) / n) or 1
    if self.fade == 2 then
        self.alpha = qt
        if t > 1 then self.fade = 0; self.alpha = 1 end
    elseif self.fade == 1 then
        if t > 1 then
            self.isOpen, self.fade, self.alpha = false, 0, 1
            self.dragging, self.resizing = false, false
            for _, tb in ipairs(self.tabs) do tb:ResetInputState() end
            setFocus(nil)
        else self.alpha = 1 - qt end
    else self.alpha = 1 end
end
function Menu:renderFrame()
    local x, y, w, h = self.px, self.py, self.sw, self.sh
    outline(x, y, w, h, gray(0x0c))
    outline(x + 1, y + 1, w - 2, h - 2, gray(0x3c))
    rect(x + 2, y + 2, w - 4, h - 4, gray(0x28))
    outline(x + 5, y + 5, w - 10, h - 10, gray(0x3c))
    rect(x + 6, y + 6, w - 12, h - 12, gray(0x0c))
    rect(x + 6, y + 10, w - 12, h - 16, gray(CFG.BG))
    local sx, top, bot = x + 6, y + 10, y + h - 6
    local at = self.tabs[self.cur]
    local ay = y + at.y
    local tw, th = at.w, at.h
    rect(sx, top, tw - 2, ay - 2 - top, gray(0x0c)); rect(sx + tw - 2, top, 1, ay - 1 - top, gray(0)); rect(sx + tw - 1, top, 1, ay - top, gray(0x28))
    rect(sx, ay - 2, tw - 1, 1, gray(0)); rect(sx, ay - 1, tw, 1, gray(0x28))
    rect(sx, ay + th, tw, 1, gray(0x28)); rect(sx, ay + th + 1, tw - 1, 1, gray(0))
    rect(sx, ay + th + 2, tw - 2, bot - ay - th - 2, gray(0x0c)); rect(sx + tw - 2, ay + th + 1, 1, bot - ay - th - 1, gray(0)); rect(sx + tw - 1, ay + th, 1, bot - ay - th, gray(0x28))
    local bw = w - 14
    local half = floor(bw / 2)
    gradH(x + 7, y + 7, half, 2, rgb(55, 177, 218), rgb(204, 70, 205))
    gradH(x + 7 + half, y + 7, bw - half, 2, rgb(204, 70, 205), rgb(204, 227, 53))
    rect(x + 7, y + 8, bw, 2, 0x77000000)
end
function Menu:render()
    self:updateFade()
    if not self.isOpen and self.fade == 0 then return end
    C.state.alpha = self.alpha
    self:renderFrame()
    for _, t in ipairs(self.tabs) do if t.visible then t:Render(self.px, self.py) end end
    for _, f in ipairs(overlays) do f() end
    overlays = {}
    C.state.alpha = 1
end

-- baked icons
-- baked icon data (generated)
GS._tabIconsMax = {
  {cell=1,lv=4,d={10,6,2,1,1,12,6,1,1,2,13,6,2,1,3,15,6,2,1,2,17,6,1,1,1,8,7,1,1,1,9,7,1,1,2,10,7,9,1,4,19,7,1,1,2,36,7,1,1,1,7,8,1,1,1,8,8,13,1,4,21,8,1,1,1,35,8,1,2,1,36,8,1,1,4,37,8,2,1,1,39,8,1,1,3,6,9,1,1,1,7,9,6,1,4,13,9,1,1,3,14,9,8,1,4,22,9,1,1,2,36,9,1,1,3,37,9,3,1,4,40,9,1,2,3,5,10,1,1,1,6,10,5,1,4,11,10,1,1,2,12,10,1,1,1,14,10,1,1,1,15,10,1,1,2,16,10,7,1,4,23,10,1,1,3,24,10,10,1,2,34,10,1,1,1,36,10,1,2,1,37,10,1,1,4,38,10,1,1,3,39,10,1,1,4,5,11,1,1,3,6,11,3,1,4,9,11,2,1,2,16,11,1,1,2,17,11,18,1,4,35,11,1,1,3,38,11,1,1,4,39,11,1,1,3,40,11,2,1,2,4,12,1,1,1,5,12,4,1,4,9,12,1,1,2,17,12,1,1,3,18,12,18,1,4,36,12,1,1,3,37,12,1,1,1,38,12,1,1,3,39,12,3,1,4,42,12,1,1,2,4,13,1,2,2,5,13,3,1,4,8,13,1,1,3,9,13,1,1,1,16,13,1,2,1,17,13,20,1,4,37,13,2,1,2,39,13,1,1,3,40,13,3,1,4,5,14,4,1,4,9,14,1,1,2,17,14,1,1,3,18,14,9,1,4,27,14,8,1,3,35,14,1,1,2,36,14,1,1,1,37,14,1,1,3,38,14,1,1,4,39,14,1,1,2,4,15,1,2,3,5,15,5,1,4,10,15,1,1,1,15,15,1,1,1,16,15,11,1,4,27,15,1,1,1,36,15,1,1,4,37,15,2,1,3,39,15,1,1,4,40,15,1,1,2,5,16,6,1,4,11,16,1,1,2,12,16,1,1,1,14,16,1,1,3,15,16,12,1,4,27,16,1,1,2,36,16,1,1,2,37,16,1,1,4,38,16,2,1,3,40,16,1,1,4,41,16,1,1,2,4,17,1,2,2,5,17,8,1,4,13,17,1,1,3,14,17,13,1,4,27,17,1,1,3,37,17,1,1,2,38,17,1,1,3,40,17,1,1,2,41,17,1,1,1,5,18,13,1,4,18,18,1,1,3,19,18,1,1,2,20,18,1,1,3,21,18,7,1,4,4,19,1,1,1,5,19,12,2,4,17,19,1,1,2,21,19,1,1,3,22,19,4,1,4,26,19,1,1,3,27,19,1,1,2,17,20,1,1,1,19,20,1,1,1,20,20,1,1,2,21,20,4,1,4,25,20,3,1,1,5,21,1,1,3,6,21,19,1,4,25,21,1,1,2,26,21,2,1,1,5,22,1,1,2,6,22,20,1,4,26,22,1,1,3,27,22,1,1,1,5,23,1,2,1,6,23,21,2,4,27,23,1,4,2,6,25,1,3,3,7,25,20,3,4,5,28,1,2,1,6,28,14,2,4,20,28,1,1,3,21,28,1,1,2,22,28,2,1,1,24,28,1,2,2,25,28,2,1,3,20,29,1,1,2,25,29,2,1,1,5,30,1,1,2,6,30,16,1,4,22,30,1,1,3,23,30,1,1,4,24,30,1,1,3,25,30,1,1,2,26,30,1,1,1,5,31,1,1,3,6,31,19,2,4,25,31,1,1,3,5,32,1,1,1,25,32,1,1,1,6,33,1,1,2,7,33,17,1,4,24,33,1,1,3,7,34,1,1,2,8,34,16,1,4,24,34,1,1,1,8,35,1,1,2,9,35,14,1,4,23,35,1,1,1,9,36,1,1,2,10,36,12,1,4,22,36,1,1,3,10,37,1,1,1,11,37,12,1,4,23,37,1,2,1,12,38,1,1,3,13,38,10,1,4,13,39,1,1,1,14,39,1,1,3,15,39,6,1,4,21,39,1,1,3,22,39,1,1,1,15,40,1,1,1,16,40,4,1,2,20,40,1,1,1}},
  {cell=1,lv=4,d={22,2,1,2,1,23,2,1,1,4,23,3,1,1,3,24,3,1,1,4,17,4,2,1,1,19,4,1,2,2,20,4,3,2,3,23,4,2,2,4,25,4,1,1,3,26,4,1,1,2,27,4,1,1,1,15,5,1,1,1,16,5,3,1,3,25,5,5,1,3,30,5,1,1,1,13,6,1,1,1,14,6,2,1,3,16,6,1,1,2,17,6,2,1,3,19,6,2,1,2,21,6,2,1,1,23,6,1,1,4,24,6,1,1,3,25,6,2,1,1,27,6,1,1,2,28,6,2,1,3,30,6,1,1,4,31,6,1,2,3,32,6,1,1,1,11,7,1,1,1,12,7,2,1,3,14,7,1,1,2,15,7,2,1,3,17,7,2,1,1,22,7,1,1,1,23,7,2,1,3,29,7,1,1,1,30,7,1,1,2,32,7,1,1,4,33,7,1,1,3,34,7,1,1,1,10,8,1,1,1,11,8,4,1,3,15,8,1,1,1,23,8,1,1,1,24,8,1,1,2,32,8,1,1,2,33,8,2,1,4,35,8,1,1,1,9,9,1,1,1,10,9,1,1,4,11,9,1,1,2,12,9,1,1,3,13,9,1,1,2,34,9,1,1,3,35,9,1,1,4,36,9,1,1,1,8,10,1,1,1,9,10,1,1,4,10,10,1,1,2,11,10,1,1,4,12,10,1,1,2,35,10,1,1,3,36,10,1,1,4,37,10,1,1,1,7,11,1,1,1,8,11,1,1,3,9,11,1,1,2,10,11,1,1,4,11,11,1,1,1,36,11,1,1,3,37,11,1,1,4,38,11,1,1,1,7,12,1,1,2,8,12,2,1,3,10,12,1,1,2,37,12,1,1,3,38,12,1,2,4,39,12,1,1,1,6,13,1,1,1,7,13,2,1,3,9,13,1,1,2,39,13,1,1,3,6,14,1,1,3,7,14,1,1,2,8,14,1,1,3,38,14,1,1,2,39,14,1,1,4,40,14,1,1,1,5,15,1,1,1,6,15,2,1,3,8,15,1,1,1,39,15,2,1,3,5,16,1,1,3,6,16,1,1,2,7,16,1,1,3,39,16,1,1,2,40,16,1,2,4,41,16,1,1,1,4,17,1,2,1,5,17,2,2,3,7,17,1,2,1,39,17,1,2,1,41,17,1,1,2,40,18,2,1,3,4,19,3,1,2,40,19,1,2,2,41,19,1,3,3,42,19,1,1,1,4,20,2,3,3,6,20,1,1,2,22,20,1,2,1,23,20,1,1,2,42,20,1,2,2,6,21,1,1,1,23,21,1,1,4,24,21,1,1,2,40,21,1,1,1,2,22,2,1,1,6,22,2,1,1,20,22,3,1,1,23,22,1,1,3,24,22,1,1,4,25,22,2,1,1,38,22,2,1,1,40,22,1,1,2,41,22,2,1,3,43,22,1,1,1,2,23,2,1,3,4,23,2,2,4,6,23,2,2,3,8,23,1,1,1,20,23,1,1,2,21,23,2,1,3,23,23,2,2,4,25,23,1,1,3,26,23,1,1,2,27,23,1,1,1,38,23,2,1,3,40,23,3,1,4,43,23,1,1,3,44,23,1,1,1,3,24,1,1,3,8,24,1,1,2,21,24,1,1,2,22,24,1,1,3,25,24,2,1,3,27,24,1,1,2,39,24,2,1,3,41,24,2,1,4,43,24,2,1,3,4,25,2,1,3,6,25,1,2,1,22,25,1,2,1,23,25,1,1,4,24,25,1,1,3,40,25,1,2,2,41,25,2,1,3,4,26,1,1,2,5,26,1,2,3,23,26,1,1,2,24,26,1,1,4,41,26,1,1,3,42,26,1,1,2,4,27,1,1,1,6,27,1,1,2,23,27,1,1,1,24,27,1,1,2,39,27,1,2,1,40,27,1,1,3,41,27,2,1,2,5,28,2,2,3,40,28,2,2,3,42,28,1,1,1,7,29,1,1,1,39,29,1,1,2,5,30,1,1,1,6,30,1,1,4,7,30,1,1,2,39,30,1,1,3,40,30,2,1,2,6,31,2,1,3,38,31,1,1,2,39,31,2,1,3,41,31,1,1,1,6,32,1,1,1,7,32,1,1,4,8,32,1,1,2,37,32,1,1,1,38,32,1,1,3,39,32,2,1,2,7,33,1,1,3,8,33,1,2,4,37,33,1,1,3,38,33,1,1,2,39,33,1,1,3,40,33,1,1,1,7,34,1,1,1,9,34,1,1,3,36,34,1,1,2,37,34,2,1,3,39,34,1,1,2,8,35,1,1,1,9,35,1,1,4,10,35,1,1,3,35,35,1,1,2,36,35,1,1,3,37,35,1,1,2,38,35,1,1,3,9,36,1,1,1,10,36,1,1,4,11,36,1,1,3,34,36,1,1,2,35,36,1,1,3,36,36,1,1,2,37,36,1,1,3,38,36,1,1,1,10,37,1,1,1,11,37,1,1,4,12,37,1,1,3,13,37,1,1,1,32,37,1,1,1,33,37,4,1,3,37,37,1,1,1,11,38,1,1,1,12,38,2,1,4,14,38,1,1,2,22,38,1,2,1,23,38,1,1,3,30,38,1,1,1,31,38,1,1,2,32,38,1,1,3,33,38,1,1,2,34,38,2,1,3,36,38,1,1,1,12,39,1,1,1,13,39,1,1,3,14,39,1,1,4,15,39,1,2,3,16,39,1,1,2,17,39,2,1,1,23,39,2,1,3,27,39,2,1,1,29,39,1,1,2,30,39,2,1,3,32,39,1,2,2,33,39,1,1,3,34,39,1,1,2,14,40,1,1,1,16,40,2,1,4,18,40,1,1,3,19,40,2,1,2,21,40,1,1,1,22,40,1,1,2,23,40,2,3,4,25,40,2,1,2,27,40,3,1,3,30,40,1,2,2,31,40,1,1,3,33,40,1,1,1,16,41,1,1,1,17,41,1,1,2,18,41,5,1,3,25,41,2,1,3,27,41,1,1,2,28,41,2,1,3,31,41,1,1,1,19,42,1,1,1,20,42,2,1,2,22,42,1,1,3,25,42,1,1,3,26,42,2,1,2,28,42,1,1,1,22,43,1,1,1,23,43,1,1,4,24,43,1,1,3,23,44,1,1,1,24,44,1,1,4}},
  {cell=1,lv=4,d={22,0,1,1,1,23,0,1,1,3,24,0,1,1,1,22,1,1,6,2,23,1,1,1,4,24,1,1,1,3,25,1,1,1,1,23,2,2,5,4,25,2,1,6,2,7,6,1,1,1,39,6,1,1,1,6,7,1,1,1,7,7,1,1,4,8,7,1,1,3,9,7,1,1,1,23,7,1,1,2,24,7,1,1,4,38,7,1,1,3,39,7,1,1,4,40,7,1,1,1,7,8,1,1,3,8,8,2,1,4,10,8,1,1,1,24,8,1,1,1,37,8,1,1,3,38,8,3,1,4,41,8,1,2,1,7,9,1,1,1,8,9,3,1,4,11,9,1,1,1,18,9,1,1,1,19,9,1,1,2,20,9,2,1,3,22,9,4,1,4,26,9,1,1,3,27,9,1,1,2,28,9,1,1,1,36,9,1,1,3,37,9,3,1,4,40,9,1,1,3,8,10,1,1,1,9,10,3,1,4,12,10,1,1,1,16,10,1,1,1,17,10,1,1,3,18,10,11,1,4,29,10,1,1,3,30,10,1,1,1,34,10,1,2,1,35,10,1,1,3,36,10,3,1,4,39,10,1,1,3,40,10,1,1,1,9,11,1,1,1,10,11,2,1,4,12,11,1,1,3,13,11,1,2,1,15,11,1,1,2,16,11,9,1,4,25,11,1,1,3,26,11,5,1,4,31,11,1,1,3,32,11,1,1,1,35,11,3,1,4,38,11,1,1,3,10,12,1,1,1,11,12,1,1,3,12,12,1,1,4,14,12,1,1,3,15,12,9,1,4,24,12,1,24,2,26,12,2,1,1,28,12,1,1,2,29,12,4,1,4,33,12,1,1,1,35,12,1,1,2,36,12,1,1,4,37,12,1,1,3,12,13,1,1,1,13,13,1,1,3,14,13,10,1,4,30,13,1,1,2,31,13,3,1,4,34,13,1,1,1,36,13,2,1,1,12,14,1,1,3,13,14,11,1,4,31,14,1,1,1,32,14,1,1,3,33,14,2,1,4,35,14,1,1,1,11,15,1,1,2,12,15,12,1,4,33,15,1,1,3,34,15,2,2,4,36,15,1,1,1,10,16,1,1,1,11,16,13,2,4,36,16,1,1,3,10,17,1,1,3,34,17,1,1,1,35,17,2,1,4,37,17,1,1,1,9,18,1,1,1,10,18,14,4,4,35,18,1,1,3,36,18,1,1,4,37,18,1,1,3,9,19,1,1,2,35,19,1,1,2,36,19,2,3,4,38,19,1,1,1,9,20,1,2,3,35,20,1,2,1,38,20,1,1,2,38,21,1,1,3,0,22,1,1,1,1,22,6,1,2,9,22,15,2,4,36,22,1,3,3,37,22,2,3,4,40,22,6,1,2,46,22,1,1,1,0,23,1,1,3,1,23,6,1,4,7,23,1,1,2,39,23,1,1,1,40,23,7,1,4,47,23,1,1,1,0,24,1,1,1,1,24,1,1,3,2,24,6,1,4,8,24,1,1,1,9,24,1,3,3,10,24,14,5,4,40,24,1,1,2,41,24,6,1,4,47,24,1,1,3,1,25,1,1,1,2,25,6,1,2,35,25,1,2,1,36,25,3,2,4,39,25,1,1,1,41,25,6,1,2,47,25,1,1,1,9,27,1,1,2,35,27,1,1,2,36,27,2,2,4,38,27,1,1,3,9,28,1,1,1,35,28,1,1,3,38,28,1,1,2,10,29,1,1,3,11,29,13,2,4,34,29,1,1,1,35,29,3,1,4,38,29,1,1,1,10,30,1,1,1,34,30,3,2,4,37,30,1,1,3,11,31,1,1,3,12,31,12,2,4,33,31,1,1,3,37,31,1,1,1,32,32,1,1,2,33,32,3,1,4,36,32,1,1,3,12,33,1,1,1,13,33,11,1,4,30,33,1,1,1,31,33,1,1,2,32,33,3,1,4,35,33,1,1,3,36,33,1,1,1,11,34,1,1,1,13,34,1,1,1,14,34,10,1,4,29,34,1,1,1,30,34,4,1,4,34,34,1,1,3,35,34,2,1,1,10,35,1,1,3,11,35,1,1,4,12,35,1,1,2,14,35,1,1,1,15,35,9,1,4,25,35,2,1,1,27,35,1,1,2,28,35,1,1,3,29,35,4,1,4,33,35,1,1,3,34,35,1,1,1,35,35,1,1,4,36,35,1,1,3,37,35,1,1,1,9,36,1,1,3,10,36,3,1,4,13,36,1,2,1,16,36,1,1,3,17,36,15,1,4,32,36,1,1,3,33,36,2,1,1,35,36,1,1,3,36,36,2,1,4,38,36,1,1,1,8,37,1,1,3,9,37,3,1,4,12,37,1,1,3,17,37,1,1,1,18,37,1,1,3,19,37,11,1,4,30,37,1,1,3,31,37,1,1,1,35,37,1,1,1,36,37,3,1,4,39,37,1,1,1,7,38,1,1,3,8,38,3,1,4,11,38,1,1,3,19,38,1,1,1,20,38,1,1,2,21,38,2,1,3,23,38,3,1,4,26,38,2,1,3,28,38,1,1,2,29,38,1,1,1,37,38,3,1,4,40,38,1,1,1,6,39,1,1,1,7,39,3,1,4,10,39,1,1,3,23,39,1,1,1,37,39,1,1,1,38,39,2,1,4,40,39,1,1,3,41,39,1,2,1,7,40,1,1,1,8,40,1,1,4,9,40,1,1,3,10,40,1,1,1,22,40,1,6,2,23,40,1,1,4,24,40,1,1,2,38,40,1,1,1,39,40,1,1,3,40,40,1,1,4,8,41,1,1,1,23,41,2,5,4,25,41,1,6,2,40,41,1,1,1,22,46,1,1,1,23,46,1,1,3,24,46,1,1,4,23,47,1,1,1,24,47,1,1,3,25,47,1,1,1}},
  {cell=1,lv=4,d={31,4,1,1,1,32,4,1,1,3,33,4,1,1,2,38,4,1,1,3,39,4,1,1,2,30,5,1,1,2,31,5,3,1,4,34,5,1,1,2,37,5,1,1,3,38,5,2,1,4,40,5,1,1,3,41,5,1,1,1,30,6,1,1,3,31,6,4,1,4,35,6,1,1,2,36,6,1,1,3,37,6,4,1,4,41,6,1,1,3,42,6,1,2,1,30,7,1,1,1,31,7,11,1,4,31,8,1,1,3,32,8,9,1,4,41,8,1,1,3,13,9,1,1,1,14,9,4,1,3,18,9,1,1,2,30,9,1,1,1,31,9,10,1,4,41,9,1,1,1,13,10,1,1,3,14,10,5,1,4,19,10,1,1,2,27,10,1,1,1,28,10,1,1,3,29,10,6,1,4,35,10,1,1,2,36,10,1,1,1,37,10,1,1,2,38,10,4,1,4,42,10,2,1,3,8,11,1,1,1,13,11,7,3,4,23,11,1,1,1,27,11,1,2,3,28,11,6,3,4,34,11,1,1,2,38,11,1,2,2,39,11,5,1,4,44,11,1,1,3,7,12,1,1,3,8,12,1,1,4,9,12,1,1,2,22,12,1,1,1,23,12,2,1,4,25,12,1,1,1,39,12,6,2,4,6,13,1,1,3,7,13,3,1,4,10,13,1,1,3,11,13,1,1,1,12,13,1,1,3,20,13,2,1,2,22,13,4,1,4,26,13,2,1,1,38,13,1,1,3,4,14,1,2,1,5,14,1,1,3,6,14,21,1,4,27,14,2,1,1,29,14,5,1,4,34,14,1,1,2,35,14,2,1,1,37,14,1,1,3,38,14,6,1,4,44,14,1,1,3,5,15,23,1,4,28,15,1,1,1,30,15,1,2,1,31,15,10,3,4,41,15,1,1,3,42,15,2,1,1,5,16,1,1,3,6,16,22,2,4,28,16,1,1,2,41,16,1,1,1,5,17,1,1,1,28,17,1,1,1,30,17,1,2,3,41,17,1,1,2,6,18,1,1,1,7,18,8,1,4,15,18,2,1,3,17,18,1,1,2,18,18,1,1,3,19,18,8,1,4,27,18,1,1,1,31,18,5,1,4,36,18,1,1,2,37,18,5,1,4,42,18,1,2,1,6,19,1,1,3,7,19,7,1,4,14,19,1,1,1,19,19,1,1,1,20,19,6,1,4,26,19,1,1,2,31,19,1,1,3,32,19,3,1,4,35,19,1,1,1,37,19,1,1,1,38,19,4,1,4,2,20,1,1,1,3,20,1,1,2,4,20,2,1,3,6,20,7,1,4,21,20,6,1,4,27,20,1,1,3,28,20,1,1,2,29,20,1,1,1,32,20,1,1,1,33,20,1,1,4,34,20,1,1,2,38,20,1,1,1,39,20,1,1,4,40,20,1,1,2,2,21,10,1,4,12,21,1,1,1,21,21,1,1,2,22,21,8,1,4,30,21,1,1,2,2,22,9,3,4,11,22,1,1,3,21,22,1,3,1,22,22,9,4,4,31,22,1,4,1,11,23,1,3,2,2,25,1,1,3,3,25,8,1,4,21,25,1,1,3,3,26,1,1,3,4,26,8,1,4,20,26,1,1,1,21,26,10,1,4,31,26,3,1,1,38,26,1,1,1,4,27,2,1,1,6,27,1,1,3,7,27,5,1,4,12,27,1,1,3,19,27,1,1,1,20,27,7,1,4,27,27,2,1,2,29,27,2,1,1,31,27,1,1,3,32,27,2,1,4,34,27,1,1,1,37,27,1,1,2,38,27,2,1,4,40,27,1,1,1,6,28,1,1,2,7,28,6,1,4,13,28,1,1,3,14,28,2,1,1,17,28,1,1,1,18,28,1,1,2,19,28,7,1,4,26,28,1,2,3,30,28,1,1,3,31,28,4,1,4,36,28,1,1,1,37,28,4,1,4,41,28,1,1,2,5,29,1,1,1,6,29,20,1,4,30,29,1,1,2,31,29,11,2,4,42,29,1,1,1,4,30,1,2,1,5,30,22,1,4,27,30,1,1,3,5,31,23,1,4,28,31,1,1,1,31,31,1,1,3,32,31,9,1,4,41,31,1,1,1,5,32,1,1,2,6,32,22,1,4,28,32,1,1,3,29,32,1,1,2,30,32,1,1,3,31,32,5,1,4,36,32,1,1,3,37,32,4,1,4,41,32,2,1,2,43,32,1,1,1,6,33,1,1,3,7,33,20,1,4,27,33,1,1,3,28,33,6,3,4,34,33,1,1,3,35,33,1,1,1,38,33,1,1,3,39,33,5,1,4,44,33,1,1,1,7,34,1,1,3,8,34,3,1,4,11,34,1,1,1,13,34,7,1,4,20,34,1,1,2,22,34,1,1,1,23,34,3,1,4,26,34,2,1,3,34,34,1,1,1,38,34,1,2,2,39,34,6,2,4,8,35,1,1,2,9,35,1,1,3,10,35,1,1,1,13,35,1,2,3,14,35,6,2,4,24,35,2,1,3,27,35,1,1,3,20,36,1,1,1,27,36,1,1,1,28,36,1,1,3,29,36,5,1,4,37,36,1,1,1,38,36,7,1,4,13,37,1,1,1,14,37,1,1,3,15,37,4,1,4,19,37,1,1,3,28,37,1,1,1,29,37,2,1,2,31,37,4,1,4,35,37,1,1,2,36,37,1,1,3,37,37,5,1,4,42,37,1,1,3,43,37,1,1,2,44,37,1,1,1,14,38,1,1,1,15,38,4,1,2,19,38,1,1,1,31,38,1,1,3,32,38,9,1,4,41,38,1,2,1,30,39,1,1,2,31,39,10,1,4,30,40,1,1,3,31,40,11,1,4,30,41,1,1,1,31,41,4,1,4,35,41,1,1,3,36,41,1,1,1,37,41,1,1,3,38,41,4,1,4,42,41,1,1,1,31,42,1,1,1,32,42,1,1,3,33,42,1,1,4,34,42,1,1,3,38,42,1,1,2,39,42,2,1,4,41,42,1,1,2}},
  {cell=1,lv=4,d={5,5,1,1,1,4,6,1,1,1,5,6,1,1,3,6,6,1,1,1,4,7,1,1,2,5,7,1,1,4,6,7,1,1,3,4,8,1,1,3,5,8,2,1,4,4,9,3,5,4,3,10,1,1,1,3,11,1,2,2,7,11,1,2,1,3,13,1,5,3,7,13,1,1,2,4,14,4,3,4,8,15,1,1,1,8,16,1,1,3,4,17,5,2,4,3,18,1,1,2,9,18,1,1,3,3,19,1,1,1,4,19,6,1,4,10,19,1,1,1,4,20,7,1,4,11,20,1,1,1,4,21,1,1,2,5,21,7,1,4,12,21,1,1,1,4,22,1,1,1,5,22,8,1,4,13,22,1,1,2,5,23,1,1,3,6,23,8,1,4,14,23,1,1,3,15,23,1,1,1,6,24,10,1,4,16,24,1,1,3,17,24,2,1,2,6,25,1,1,2,7,25,12,1,4,19,25,1,1,2,7,26,1,1,3,8,26,12,1,4,8,27,11,1,4,19,27,1,1,3,9,28,10,1,4,19,28,1,1,2,10,29,10,1,4,10,30,1,1,1,11,30,9,1,4,20,30,1,1,3,21,30,1,1,1,22,30,2,1,2,11,31,1,1,1,12,31,12,1,4,24,31,1,1,3,35,31,4,1,1,12,32,1,1,1,13,32,1,1,2,14,32,1,1,3,15,32,11,1,4,26,32,3,1,3,29,32,1,1,1,33,32,1,1,1,34,32,1,1,3,35,32,4,1,4,39,32,1,1,3,15,33,1,1,1,16,33,14,1,4,30,33,1,1,3,31,33,2,1,2,33,33,7,1,4,40,33,1,1,3,17,34,1,1,3,18,34,18,1,4,36,34,1,1,2,37,34,1,1,1,38,34,1,1,2,39,34,2,1,4,41,34,1,1,2,18,35,1,1,3,19,35,16,1,4,35,35,1,1,2,39,35,1,2,3,40,35,2,2,4,42,35,1,2,1,19,36,1,1,3,20,36,15,1,4,20,37,1,1,1,21,37,1,1,2,22,37,13,1,4,35,37,1,1,1,38,37,1,1,2,39,37,3,1,4,42,37,1,1,3,23,38,1,1,1,24,38,1,1,3,25,38,11,1,4,36,38,1,1,3,37,38,6,1,4,43,38,1,1,1,26,39,1,1,1,27,39,1,1,3,28,39,13,1,4,41,39,1,1,3,42,39,2,1,1,29,40,1,1,1,30,40,1,1,2,31,40,1,1,3,32,40,7,1,4,39,40,1,1,3,40,40,1,1,1,33,41,2,1,1,35,41,1,1,2,36,41,1,1,3,37,41,1,1,2,38,41,1,1,1}},
  {cell=1,lv=4,d={20,5,1,1,1,21,5,4,1,2,25,5,1,1,1,18,6,1,1,1,19,6,1,1,3,20,6,6,1,4,26,6,1,1,3,27,6,1,1,1,17,7,1,1,2,18,7,10,1,4,28,7,1,1,3,16,8,1,1,2,17,8,12,1,4,29,8,1,1,3,15,9,1,1,1,16,9,14,1,4,30,9,1,1,3,15,10,16,1,4,31,10,1,1,1,14,11,1,1,1,15,11,17,7,4,14,12,1,1,2,32,12,1,1,1,14,13,1,3,3,32,13,1,1,2,32,14,1,3,3,14,16,1,1,2,14,17,1,1,1,32,17,1,1,2,15,18,1,1,3,16,18,16,1,4,32,18,1,1,1,16,19,15,1,4,31,19,1,1,3,16,20,1,1,1,17,20,14,1,4,17,21,1,1,1,18,21,12,1,4,30,21,1,1,1,16,22,1,1,1,17,22,1,1,3,18,22,11,1,4,29,22,1,1,2,14,23,1,1,1,15,23,1,1,3,16,23,14,1,4,30,23,1,1,3,31,23,1,1,1,13,24,1,1,2,14,24,18,1,4,32,24,1,1,3,12,25,1,1,3,13,25,20,1,4,33,25,1,1,3,11,26,1,1,3,12,26,23,1,4,10,27,1,1,2,11,27,24,1,4,35,27,1,1,3,9,28,1,1,1,10,28,26,1,4,36,28,1,1,2,9,29,1,1,3,10,29,27,1,4,37,29,1,1,1,8,30,1,1,1,9,30,29,2,4,8,31,1,1,3,38,31,1,1,1,7,32,1,2,1,8,32,30,1,4,38,32,1,1,3,8,33,31,6,4,39,33,1,2,1,7,34,1,1,2,7,35,1,1,3,39,35,1,3,2,7,36,1,1,2,7,37,1,1,3,7,38,1,1,1,39,38,1,1,3,8,39,1,1,3,9,39,30,1,4,39,39,1,1,1,9,40,1,1,3,10,40,28,1,4,38,40,1,1,2,10,41,1,1,1,11,41,26,1,2,37,41,1,1,1}},
  {cell=1,lv=4,d={17,5,2,1,1,19,5,1,1,2,20,5,2,1,3,22,5,2,1,4,24,5,2,1,3,26,5,1,1,2,27,5,2,1,1,15,6,1,1,1,16,6,1,1,3,17,6,1,1,4,18,6,9,1,3,27,6,2,1,4,29,6,1,1,3,30,6,1,1,2,13,7,1,1,2,14,7,2,1,3,16,7,2,1,2,18,7,1,1,3,19,7,2,1,2,21,7,6,1,1,27,7,1,1,2,28,7,2,1,3,30,7,2,1,4,32,7,1,1,2,11,8,1,1,1,12,8,1,3,3,13,8,1,1,4,14,8,1,1,2,15,8,1,1,3,16,8,1,1,2,17,8,2,1,1,29,8,2,1,1,31,8,1,1,3,32,8,1,1,4,33,8,1,2,3,34,8,1,1,1,10,9,1,1,1,11,9,1,1,4,13,9,1,2,2,14,9,1,1,3,15,9,1,1,1,32,9,1,1,1,34,9,1,1,4,35,9,1,1,2,9,10,1,1,1,10,10,1,1,4,11,10,1,1,2,34,10,1,1,3,35,10,1,1,4,36,10,1,1,2,8,11,1,1,1,9,11,2,1,4,11,11,1,1,3,12,11,1,1,2,35,11,1,1,2,36,11,1,1,4,37,11,1,1,2,7,12,1,1,1,8,12,1,1,4,9,12,1,1,2,10,12,1,1,3,11,12,1,1,4,12,12,1,1,3,13,12,1,1,1,36,12,1,1,2,37,12,1,1,4,38,12,1,1,1,7,13,3,1,3,10,13,1,1,2,11,13,1,1,3,12,13,1,1,4,13,13,1,1,3,14,13,1,1,1,37,13,1,1,3,38,13,1,2,4,39,13,1,1,1,6,14,1,1,1,7,14,1,1,4,8,14,2,1,2,11,14,1,1,1,12,14,1,1,3,13,14,1,1,4,14,14,1,1,3,15,14,1,1,1,39,14,1,1,3,6,15,1,1,3,7,15,1,1,2,8,15,1,1,3,12,15,1,1,1,13,15,1,1,3,14,15,1,1,4,15,15,1,1,3,16,15,1,1,1,17,15,1,1,2,18,15,3,1,3,21,15,1,1,2,22,15,1,1,1,38,15,1,1,1,39,15,1,1,4,40,15,1,1,1,5,16,1,1,1,6,16,2,1,3,8,16,1,1,1,13,16,1,1,1,14,16,1,1,3,15,16,8,1,4,23,16,1,1,3,32,16,1,1,1,33,16,1,1,2,34,16,2,1,1,39,16,2,1,3,5,17,1,1,3,6,17,1,2,2,7,17,1,1,3,14,17,1,1,2,15,17,10,1,4,25,17,7,1,1,33,17,1,1,3,34,17,1,1,4,35,17,1,1,2,36,17,1,1,1,39,17,1,1,1,40,17,1,2,4,41,17,1,1,1,4,18,1,2,1,5,18,1,1,4,7,18,1,2,1,14,18,4,1,4,18,18,1,1,3,19,18,2,1,1,21,18,11,1,4,32,18,1,1,3,33,18,1,1,1,34,18,1,1,3,35,18,1,1,4,36,18,1,1,2,41,18,1,1,3,5,19,2,1,3,13,19,1,1,1,14,19,3,3,4,17,19,1,1,3,18,19,1,1,4,19,19,1,1,3,20,19,1,1,1,21,19,1,1,2,22,19,11,1,4,33,19,1,2,3,34,19,1,1,2,35,19,2,1,3,37,19,1,1,2,40,19,2,1,3,42,19,1,2,1,4,20,1,1,2,5,20,1,1,3,6,20,1,2,2,13,20,1,3,2,17,20,1,1,1,18,20,1,1,3,19,20,1,1,4,20,20,1,1,3,21,20,12,1,4,34,20,1,1,4,35,20,3,1,2,40,20,1,1,2,41,20,1,1,3,4,21,2,2,3,17,21,1,1,3,18,21,1,1,2,19,21,9,1,4,33,21,1,1,2,34,21,1,1,3,35,21,1,1,4,36,21,1,1,1,40,21,1,6,1,41,21,1,5,4,42,21,1,2,2,6,22,1,6,1,14,22,14,1,4,28,22,1,2,2,34,22,3,1,2,4,23,1,2,4,5,23,1,2,3,13,23,1,2,1,14,23,9,1,4,23,23,1,1,3,24,23,4,1,4,42,23,1,3,3,14,24,12,1,4,26,24,1,1,3,28,24,1,1,1,4,25,2,2,3,14,25,1,1,3,15,25,12,1,4,27,25,1,1,2,14,26,1,1,2,15,26,13,3,4,28,26,1,1,1,41,26,2,1,3,4,27,1,2,2,5,27,1,1,3,14,27,1,1,1,28,27,1,1,2,40,27,1,1,2,41,27,1,1,3,42,27,1,2,2,5,28,1,2,4,6,28,1,1,2,14,28,1,1,2,28,28,1,1,3,29,28,1,1,1,40,28,2,1,3,4,29,1,1,1,6,29,1,1,3,14,29,1,1,3,15,29,8,1,4,23,29,1,1,3,24,29,2,1,1,26,29,1,1,3,27,29,2,1,4,29,29,1,1,3,30,29,1,1,1,40,29,1,1,4,41,29,1,1,3,42,29,1,2,1,5,30,2,1,3,14,30,12,1,4,26,30,1,1,1,27,30,1,1,2,28,30,1,1,3,29,30,1,1,4,30,30,1,1,3,31,30,1,1,1,39,30,1,1,1,40,30,2,1,3,5,31,1,1,2,6,31,1,2,4,7,31,1,1,1,14,31,1,1,3,15,31,12,1,4,28,31,1,1,1,29,31,1,1,3,30,31,1,1,4,31,31,1,1,3,32,31,1,1,1,39,31,1,1,3,40,31,1,2,2,41,31,1,1,3,7,32,1,1,3,15,32,11,1,4,26,32,1,1,2,29,32,1,1,1,30,32,1,1,3,31,32,1,1,4,32,32,1,1,3,33,32,1,1,1,38,32,1,1,1,39,32,1,1,4,41,32,1,1,1,6,33,1,1,2,7,33,1,1,4,8,33,1,1,1,16,33,9,1,4,25,33,1,1,2,30,33,1,1,1,31,33,1,1,3,32,33,1,1,4,33,33,1,1,3,34,33,1,1,1,38,33,1,1,3,39,33,1,1,2,40,33,1,1,3,7,34,2,1,3,17,34,1,1,3,18,34,7,1,4,25,34,1,1,1,31,34,1,1,1,32,34,1,1,3,33,34,1,1,4,34,34,1,1,3,35,34,1,1,1,37,34,1,1,2,38,34,2,1,3,40,34,1,1,1,7,35,1,1,1,8,35,1,1,4,9,35,1,1,3,18,35,1,1,2,19,35,6,1,4,25,35,1,1,2,32,35,1,1,1,33,35,1,1,3,34,35,1,1,4,35,35,1,1,3,36,35,1,1,2,37,35,1,1,4,38,35,1,1,2,39,35,1,1,3,8,36,1,1,2,9,36,1,1,4,10,36,1,1,2,19,36,1,1,1,20,36,1,1,2,21,36,3,1,3,24,36,1,1,1,33,36,1,1,1,34,36,1,1,3,35,36,2,1,4,37,36,1,1,2,38,36,1,1,3,39,36,1,1,1,9,37,1,1,2,10,37,1,1,4,11,37,1,1,2,34,37,1,1,2,35,37,1,1,4,36,37,2,1,3,38,37,1,1,1,10,38,1,1,2,11,38,1,1,4,12,38,1,1,3,33,38,1,1,2,34,38,1,1,4,35,38,1,1,2,36,38,1,1,3,37,38,1,1,1,11,39,1,1,2,12,39,2,1,4,14,39,1,1,1,31,39,1,1,1,32,39,2,1,3,34,39,1,1,2,35,39,1,1,3,36,39,1,1,1,12,40,1,1,1,13,40,1,1,3,14,40,1,1,4,15,40,1,2,3,16,40,1,1,2,17,40,1,1,1,29,40,1,1,1,30,40,1,1,3,31,40,1,1,4,32,40,2,1,2,34,40,1,1,3,35,40,1,1,1,14,41,1,1,2,16,41,2,1,4,18,41,1,1,3,19,41,1,1,2,20,41,6,1,1,26,41,1,1,2,27,41,3,1,3,30,41,2,1,2,32,41,1,1,3,33,41,1,1,1,16,42,1,1,1,17,42,3,1,3,20,42,5,1,4,25,42,5,1,3,30,42,1,1,2,31,42,1,1,1,18,43,2,1,1,20,43,2,1,2,22,43,4,1,3,26,43,2,1,2,28,43,2,1,1}},
  {cell=1,lv=4,d={7,7,1,1,1,8,7,1,1,3,9,7,25,1,4,34,7,1,1,2,6,8,1,1,1,7,8,29,1,4,36,8,1,1,1,6,9,1,1,3,7,9,7,1,4,14,9,1,1,2,15,9,18,1,1,33,9,4,1,4,37,9,1,1,1,6,10,7,10,4,13,10,1,10,3,33,10,5,1,4,38,10,1,1,1,26,11,1,7,3,27,11,3,1,4,30,11,1,1,1,33,11,6,1,4,39,11,1,1,1,27,12,4,6,4,31,12,1,7,1,33,12,7,1,4,40,12,1,1,1,33,13,8,2,4,41,14,1,1,2,33,15,9,6,4,27,18,1,1,3,28,18,3,1,4,6,20,8,1,4,14,20,18,1,1,32,20,1,1,2,6,21,36,4,4,6,25,5,14,4,11,25,1,1,2,12,25,25,1,1,37,25,5,15,4,6,39,1,1,3,7,39,4,2,4,6,40,1,1,1,11,40,25,1,1,36,40,1,1,2,37,40,4,1,4,41,40,1,1,3,7,41,1,1,1,8,41,33,1,4,41,41,1,1,1,8,42,1,1,1,9,42,1,1,3,10,42,29,1,4,39,42,1,1,3,40,42,1,1,1}},
}
GS._tabIconsLow = {
  {cell=4,lv=3,d={2,1,3,1,1,1,2,1,1,1,2,2,1,1,3,3,2,1,1,2,4,2,1,1,3,5,2,1,1,2,6,2,3,1,1,9,2,1,1,2,10,2,1,2,1,1,3,1,1,3,2,3,1,1,1,4,3,1,3,2,5,3,2,2,3,7,3,3,1,2,1,4,3,1,3,9,4,2,1,1,1,5,1,1,2,2,5,2,1,3,5,5,1,1,3,6,5,1,1,2,1,6,1,1,1,2,6,5,1,3,1,7,1,1,2,2,7,3,1,3,5,7,1,1,2,6,7,1,2,1,1,8,1,1,1,2,8,4,1,3,2,9,1,1,1,3,9,2,1,3,5,9,1,1,2,4,10,1,1,1}},
  {cell=4,lv=3,d={5,0,1,1,1,3,1,2,1,1,5,1,2,1,2,7,1,2,1,1,2,2,1,1,2,3,2,1,1,1,8,2,2,1,1,1,3,2,1,1,9,3,1,1,1,1,4,1,1,1,10,4,1,1,1,0,5,1,1,1,1,5,1,2,2,5,5,2,2,1,9,5,1,1,1,10,5,1,2,2,1,7,1,1,1,9,7,2,1,1,1,8,2,1,1,9,8,1,1,2,2,9,2,1,1,5,9,1,1,1,7,9,1,2,1,8,9,1,1,2,9,9,1,1,1,4,10,1,1,1,5,10,2,1,2}},
  {cell=4,lv=3,d={5,0,2,2,1,9,1,1,1,1,2,2,1,1,2,3,2,2,1,1,5,2,2,1,2,7,2,2,1,1,9,2,1,1,2,10,2,1,1,1,2,3,1,2,1,3,3,3,5,3,6,3,2,1,1,8,3,1,1,2,9,3,1,1,1,6,4,1,4,1,8,4,2,1,1,0,5,2,2,1,2,5,1,2,2,9,5,1,2,2,10,5,2,2,1,2,7,1,2,1,8,7,2,1,1,3,8,1,1,2,4,8,2,1,3,6,8,2,1,1,8,8,1,1,3,9,8,1,1,1,1,9,1,1,1,2,9,1,1,2,3,9,2,1,1,5,9,2,1,2,7,9,2,1,1,9,9,1,1,2,2,10,1,1,1,5,10,2,2,1}},
  {cell=4,lv=3,d={7,1,1,1,1,8,1,2,1,2,10,1,1,1,1,3,2,1,1,1,4,2,1,1,2,7,2,1,1,2,8,2,1,1,3,9,2,2,1,2,1,3,2,1,2,3,3,2,1,3,5,3,5,1,2,10,3,1,1,3,11,3,1,1,1,1,4,1,1,2,2,4,2,1,3,4,4,1,1,2,5,4,2,1,3,7,4,1,1,1,8,4,2,1,3,10,4,1,1,1,0,5,1,2,1,1,5,2,2,3,5,5,1,2,2,6,5,1,2,3,7,5,1,2,2,8,5,1,1,1,8,6,2,1,1,1,7,1,1,2,2,7,4,1,3,6,7,1,1,2,7,7,1,1,1,8,7,2,1,3,10,7,1,1,1,1,8,1,1,1,2,8,1,1,2,3,8,2,1,3,5,8,2,1,2,7,8,1,1,3,8,8,2,1,2,10,8,1,1,3,11,8,1,2,1,3,9,1,1,1,4,9,1,1,2,7,9,1,1,2,8,9,2,1,3,10,9,1,1,2,7,10,1,1,1,8,10,2,1,2,10,10,1,1,1}},
  {cell=4,lv=3,d={1,1,1,1,1,1,2,1,1,2,0,3,1,2,1,1,3,1,2,3,2,4,1,1,1,1,5,2,1,3,3,5,1,1,1,1,6,1,1,1,2,6,2,1,3,4,6,1,1,2,2,7,1,1,1,3,7,2,1,3,5,7,1,1,1,3,8,1,1,1,4,8,1,1,2,5,8,2,1,3,7,8,3,1,2,10,8,1,1,1,5,9,1,1,1,6,9,1,1,2,7,9,2,1,3,9,9,2,1,2,7,10,3,1,1}},
  {cell=4,lv=3,d={4,1,1,1,1,5,1,1,1,2,6,1,1,1,1,3,2,1,3,1,4,2,3,1,3,7,2,1,1,2,4,3,4,2,3,8,3,1,2,1,4,5,1,1,2,5,5,2,1,3,7,5,1,1,2,2,6,1,1,1,3,6,5,1,3,8,6,1,1,2,2,7,1,1,2,3,7,6,1,3,9,7,1,1,1,1,8,1,2,1,2,8,7,1,3,9,8,1,1,2,2,9,8,1,3,2,10,8,1,1}},
  {cell=4,lv=3,d={3,1,5,1,1,2,2,2,1,1,8,2,2,1,1,1,3,1,5,1,2,3,2,1,2,4,3,1,1,1,9,3,1,1,1,3,4,1,1,1,4,4,2,1,3,6,4,3,1,2,9,4,2,1,1,3,5,1,1,2,4,5,3,2,3,7,5,4,1,1,3,6,1,2,1,10,6,1,2,1,4,7,2,1,3,6,7,2,1,2,1,8,2,1,1,4,8,1,1,2,5,8,1,1,3,6,8,2,1,1,8,8,1,2,2,9,8,2,1,1,2,9,2,1,1,5,9,1,1,1,9,9,1,1,1,3,10,6,1,1}},
  {cell=4,lv=3,d={2,1,7,1,1,1,2,1,9,1,2,2,1,3,3,3,2,1,1,2,4,2,4,1,1,8,2,1,1,2,9,2,1,1,1,3,3,1,2,1,6,3,1,2,1,7,3,2,2,2,9,3,1,2,3,10,3,1,8,1,2,5,2,1,3,4,5,4,1,2,8,5,2,1,3,2,6,1,1,3,3,6,6,1,1,9,6,1,4,2,2,7,1,3,2,2,10,8,1,2}},
}
weaponIcons = {
  [8]={w=62,h=20,cell=1,d={23,2,1,1,1,24,2,1,1,2,17,3,1,1,1,18,3,1,1,3,19,3,1,1,1,23,3,1,1,3,24,3,1,1,4,31,3,1,1,1,32,3,3,1,2,35,3,1,3,1,15,4,1,1,1,16,4,2,1,3,18,4,1,1,4,19,4,4,1,3,23,4,2,1,4,25,4,6,1,3,31,4,4,1,4,15,5,1,1,2,16,5,19,1,4,15,6,1,1,1,16,6,2,1,2,18,6,2,1,3,20,6,15,1,4,35,6,1,1,2,36,6,26,1,1,4,7,7,1,3,11,7,1,1,2,16,7,1,1,1,17,7,1,1,3,18,7,43,1,4,61,7,1,1,3,0,8,4,1,2,4,8,7,1,4,11,8,1,1,3,14,8,1,1,1,15,8,1,1,2,16,8,30,1,4,46,8,1,1,2,47,8,15,1,1,0,9,29,1,4,29,9,15,1,3,44,9,2,2,4,46,9,1,3,1,0,10,13,2,4,13,10,2,1,3,15,10,4,1,4,19,10,2,1,3,21,10,7,1,4,28,10,1,1,2,43,10,1,1,1,13,11,1,1,1,15,11,1,1,3,16,11,2,1,4,18,11,3,1,3,21,11,6,1,4,27,11,1,1,3,44,11,1,1,3,45,11,1,1,4,0,12,5,1,4,5,12,1,1,3,6,12,1,1,1,7,12,1,2,3,8,12,2,1,4,10,12,1,1,2,14,12,1,1,1,15,12,3,1,4,18,12,9,1,2,27,12,1,1,1,43,12,1,3,1,44,12,2,1,4,0,13,7,1,4,8,13,1,1,1,14,13,1,1,3,15,13,2,1,4,17,13,1,1,2,44,13,1,1,3,45,13,1,1,4,0,14,4,2,4,4,14,1,2,3,5,14,1,1,2,6,14,1,1,1,14,14,3,2,4,17,14,1,2,1,44,14,2,1,4,46,14,1,1,1,13,15,1,1,1,45,15,1,1,2,46,15,1,1,3,3,16,1,1,2,4,16,1,1,1,15,16,2,1,1,45,16,1,2,1,46,16,1,2,4,47,16,1,1,1,47,17,1,1,2,46,18,1,1,1}},
  [9]={w=31,h=20,cell=1,d={5,1,1,1,3,6,1,1,1,1,8,1,5,1,1,29,1,1,1,2,4,2,1,1,3,5,2,11,1,4,16,2,4,1,3,20,2,6,1,4,26,2,3,1,3,29,2,1,1,4,30,2,1,1,3,2,3,2,1,3,4,3,27,1,4,2,4,1,1,3,3,4,27,2,4,30,4,1,1,3,2,5,1,1,2,30,5,1,1,2,0,6,1,1,1,1,6,1,1,2,2,6,28,1,4,30,6,1,1,1,0,7,1,1,2,1,7,2,1,3,3,7,8,1,4,11,7,1,3,3,12,7,3,1,2,15,7,1,2,4,16,7,1,1,3,17,7,1,1,1,3,8,1,1,1,4,8,7,1,4,14,8,1,2,1,16,8,1,1,1,4,9,1,1,3,5,9,6,1,4,15,9,1,1,3,4,10,8,1,4,12,10,2,1,2,14,10,2,1,3,3,11,1,1,2,4,11,6,1,4,10,11,1,1,3,11,11,2,1,2,13,11,2,1,1,3,12,7,3,4,10,12,1,2,1,2,13,1,1,1,2,14,1,1,2,2,15,7,3,4,9,15,1,1,3,1,16,1,2,1,9,16,1,2,2,2,18,2,1,2,4,18,2,1,3,6,18,3,1,2,9,18,1,1,1}},
  [11]={w=25,h=20,cell=1,d={1,1,1,1,1,2,1,1,1,3,3,1,1,1,2,4,1,1,1,1,15,1,2,1,3,17,1,2,1,1,1,2,7,1,4,8,2,6,1,3,14,2,7,1,4,21,2,1,1,2,22,2,1,1,1,1,3,23,3,4,24,3,1,1,2,24,4,1,1,3,24,5,1,2,2,1,6,1,1,2,2,6,22,1,4,2,7,1,2,3,3,7,6,2,4,9,7,2,1,2,11,7,1,1,3,12,7,12,1,4,24,7,1,1,1,9,8,1,1,1,11,8,1,1,2,12,8,6,1,4,18,8,2,1,3,20,8,2,1,2,22,8,1,1,1,1,9,1,2,1,2,9,7,2,4,9,9,2,1,3,11,9,7,1,4,9,10,3,1,3,12,10,6,1,2,1,11,1,1,2,2,11,6,2,4,8,11,1,1,2,1,12,1,1,3,0,13,1,2,1,1,13,6,5,4,7,13,1,1,3,7,14,1,1,2,0,15,1,1,2,7,15,1,1,1,0,16,1,1,3,0,17,1,1,2,1,18,1,1,1,2,18,1,1,2,3,18,1,1,3,4,18,3,1,4}},
}
-------------------------------------------------------------------------------
-- MENU DATA (generated from menu_data.h by gen.py) + rules (menu_rules.h)
-------------------------------------------------------------------------------
local E, bv, iv, cv = {}, {}, {}, {}
local hud
local Pen = {}

-------------------------------------------------------------------------------
-- PENABLOX BRIDGE: every element ui.list() reports is mirrored into the SKINS (knife) tab.
-- Widgets read / write the live element through ref:get() / ref:set(), so the menu and the
-- Penablox UI never diverge.  Element metadata (type, range, options) is probed at runtime;
-- override anything it gets wrong with CFG.PEN_META (see GS.penablox_dump()).
-------------------------------------------------------------------------------
local function tname(v)
    local ok, r = pcall(function() if typeof then return typeof(v) end return type(v) end)
    return ok and r or type(v)
end
local function probe(obj, names)
    local t = type(obj)
    if t ~= "table" and t ~= "userdata" then return nil end
    for _, n in ipairs(names) do
        local ok, v = pcall(function() return obj[n] end)
        if ok and v ~= nil then
            if type(v) == "function" then
                local ok2, r = pcall(v, obj)
                if ok2 and r ~= nil then return r end
            else
                return v
            end
        end
    end
    return nil
end
local function trim(x) return (tostring(x):gsub("^%s+", ""):gsub("%s+$", "")) end
local OPT_NAMES = { "Options", "options", "Values", "values", "Items", "items", "List", "list", "Choices", "choices", "Entries", "entries", "GetOptions", "get_options" }
local TYPE_NAMES = { "Type", "type", "Kind", "kind", "ElementType", "element_type", "ClassName", "Class", "class" }
local KNOWN_RANGES = {
    { "fake pitch angle", -20, 20 }, { "fake pitch", -70, 70 }, { "pitch", -89, 89 }, { "extended", -100, 100 },
    { "yaw offset", -180, 180 }, { "yaw", -180, 180 }, { "offset", -180, 180 }, { "desync", 0, 86 }, { "body yaw", 0, 86 },
    { "fake lag limit", 0, 14 }, { "limit", 0, 14 }, { "variab", 0, 100 }, { "miss limit", 1, 5 }, { "baim", 0, 5 },
    { "hit chance", 0, 100 }, { "hitchance", 0, 100 }, { "min damage", 0, 126 }, { "damage", 0, 126 }, { "fov", 0, 180 },
    { "opacity", 0, 100 }, { "transparency", 0, 100 }, { "percent", 0, 100 }, { "%", 0, 100 },
}
local function norm_options(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for _, o in ipairs(t) do
        if type(o) == "string" then out[#out + 1] = o
        elseif type(o) == "number" then out[#out + 1] = tostring(o)
        elseif type(o) == "table" then out[#out + 1] = tostring(o.Name or o.name or o.Text or o.text or o.Label or o.label or o.Value or o.value or "?") end
    end
    return #out > 0 and out or nil
end
local function color_to_argb(v)
    local tv = tname(v)
    if tv == "Color3" then return argb(255, floor(v.R * 255 + 0.5), floor(v.G * 255 + 0.5), floor(v.B * 255 + 0.5)) end
    if type(v) == "table" then
        local r, g, b, a = v.r or v.R or v[1], v.g or v.G or v[2], v.b or v.B or v[3], v.a or v.A or v[4]
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            local sc = (r <= 1 and g <= 1 and b <= 1) and 255 or 1
            local al = (type(a) == "number") and ((a <= 1 and sc == 255) and a * 255 or a) or 255
            return argb(floor(clamp(al, 0, 255)), floor(clamp(r * sc, 0, 255)), floor(clamp(g * sc, 0, 255)), floor(clamp(b * sc, 0, 255)))
        end
    end
    return 0xffffffff
end

local function refget(e)
    local ok, v = pcall(e.ref.get, e.ref)
    if ok then return v end
    ok, v = pcall(function() return ui.get(e.ref) end)
    if ok then return v end
    return nil
end
local function refset(e, v)
    local ok = pcall(e.ref.set, e.ref, v)
    if not ok then pcall(function() ui.set(e.ref, v) end) end
end
local function proxy(getter, setter)
    return setmetatable({}, { __index = function() return getter() end, __newindex = function(_, _, v) setter(v) end })
end

local OPTION_KEY_HINT = { "option", "value", "item", "choice", "list", "entr", "select" }
local KNOWN_OPTIONS = {
    { "target selection", { "Highest damage", "Near crosshair", "Best hitchance", "Cycle" } },
    { "resolver mode", { "Brute-force", "Adaptive", "Freestanding" } },
}
local function is_pure_array(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n > 0 and n == #t
end
local function key_hinted(k)
    local kn = type(k) == "string" and k:lower() or ""
    for _, h in ipairs(OPTION_KEY_HINT) do if kn:find(h, 1, true) then return true end end
    return false
end
-- walk the element's fields looking for an array of strings that looks like the dropdown's choices
local function scan_options(obj, cur, depth, seen, out)
    if type(obj) ~= "table" or depth > 2 or seen[obj] or out.budget <= 0 then return end
    seen[obj] = true
    out.budget = out.budget - 1
    pcall(function()
        for k, v in pairs(obj) do
            if type(v) == "table" and not seen[v] then
                if is_pure_array(v) and #v >= 2 and #v <= 300 then
                    local opts = norm_options(v)
                    if opts then
                        local hint, has = key_hinted(k), false
                        local probe_val = type(cur) == "table" and cur[1] or cur
                        if type(probe_val) == "string" then
                            for _, o in ipairs(opts) do if o == probe_val then has = true; break end end
                        end
                        local ok
                        if type(cur) == "string" then ok = has
                        elseif type(cur) == "table" then ok = has or hint
                        else ok = hint end
                        if ok then out[#out + 1] = { opts = opts, score = (hint and 2 or 0) + (has and 4 or 0) } end
                    end
                end
                scan_options(v, cur, depth + 1, seen, out)
            end
        end
    end)
end
local function find_options(e, cur)
    local out, seen = { budget = 500 }, {}
    scan_options(e.raw, cur, 0, seen, out)
    scan_options(e.ref, cur, 0, seen, out)
    for _, key in ipairs({ "Element", "element", "_element", "_el", "Raw", "raw", "Data", "data", "Config", "config", "Object", "object" }) do
        local sub
        pcall(function() sub = e.ref[key] end)
        if type(sub) == "table" then scan_options(sub, cur, 0, seen, out) end
    end
    table.sort(out, function(x, y) return x.score > y.score end)
    return out[1] and out[1].opts
end
local function describe_fields(obj)
    if type(obj) ~= "table" then return "(" .. type(obj) .. ")" end
    local keys = {}
    pcall(function()
        for k, v in pairs(obj) do keys[#keys + 1] = tostring(k) .. ":" .. type(v) end
    end)
    table.sort(keys)
    if #keys > 40 then keys = { table.unpack(keys, 1, 40) } end
    return table.concat(keys, " ")
end

function Pen.classify(e)
    local meta = CFG.PEN_META[e.flag or ""] or CFG.PEN_META[e.base] or {}
    local ts = probe(e.raw, TYPE_NAMES) or probe(e.ref, TYPE_NAMES)
    ts = ts and tostring(ts):lower() or ""
    local v = refget(e)
    local vt = (v == nil) and "nil" or tname(v)
    local lname = e.name:lower()
    local spec = { vt = vt, ts = ts }
    local modeProbe = probe(e.raw, { "Mode", "mode", "KeyMode", "BindMode" })
    modeProbe = type(modeProbe) == "string" and modeProbe:lower() or ""
    local bindWord = lname:find("keybind", 1, true) or lname:find("hotkey", 1, true) or lname:find("%f[%a]key%f[%A]") or lname:find("%f[%a]bind%f[%A]")
    local kind = meta.kind
    if not kind then
        if ts:find("multi") then kind = "multi"
        elseif ts:find("toggle") or ts:find("check") or ts:find("switch") or ts:find("bool") then kind = "bool"
        elseif ts:find("slider") or ts:find("number") or ts:find("range") or ts:find("integer") or ts:find("float") then kind = "slider"
        elseif ts:find("combo") or ts:find("drop") or ts:find("select") then kind = "combo"
        elseif ts:find("key") or ts:find("bind") or ts:find("hotkey") then kind = "keybind"
        elseif ts:find("color") then kind = "color"
        elseif ts:find("text") or ts:find("input") then kind = "text"
        elseif ts:find("button") then kind = "button"
        elseif ts:find("label") then kind = "label"
        elseif modeProbe == "toggle" or modeProbe == "hold" or modeProbe == "always" then kind = "keybind"
        elseif e.bind then kind = (vt == "boolean") and "bool" or "keybind"
        elseif bindWord and (vt == "boolean" or vt == "table" or vt == "string" or vt == "nil") then kind = "keybind"
        elseif vt == "boolean" then kind = "bool"
        elseif vt == "number" then kind = "slider"
        elseif vt == "Color3" then kind = "color"
        elseif vt == "string" then kind = "combo"
        elseif vt == "table" then
            if type(v) == "table" and (v.r or v.R or v[3]) and type(v[1] or v.r or v.R) == "number" then kind = "color"
            else kind = "multi" end
        elseif vt == "nil" then kind = "button"
        else kind = "label" end
    end

    -- dropdown detection: options from known fields, then by scanning the element's internals
    local explicitSlider = ts:find("slider") or ts:find("range") or ts:find("number")
    local function num(x) return tonumber(x) end
    local mn = num(meta.min or probe(e.raw, { "Min", "min", "Minimum", "minimum", "MinValue", "min_value", "Lower" }) or probe(e.ref, { "Min", "min", "Minimum" }))
    local mx = num(meta.max or probe(e.raw, { "Max", "max", "Maximum", "maximum", "MaxValue", "max_value", "Upper" }) or probe(e.ref, { "Max", "max", "Maximum" }))
    if kind == "combo" or kind == "multi" or kind == "text" or (kind == "slider" and not explicitSlider and not (mn and mx)) then
        local opts = norm_options(meta.options) or norm_options(probe(e.raw, OPT_NAMES)) or norm_options(probe(e.ref, OPT_NAMES)) or find_options(e, v)
        if not opts then
            for _, ko in ipairs(KNOWN_OPTIONS) do if lname:find(ko[1], 1, true) then opts = ko[2]; break end end
        end
        if opts then
            spec.options = opts
            if kind == "slider" then kind = "combo"; spec.valueIsIndex = true
            elseif kind == "text" and vt == "string" then kind = "combo"
            elseif kind == "text" then kind = "multi" end
            if kind == "combo" and vt == "number" then spec.valueIsIndex = true end
        else
            if kind == "combo" then kind = "text" end
            if kind == "multi" then kind = "label" end
            local isText = ts:find("text") or ts:find("input")
            if not isText and (vt == "string" or vt == "table") then Pen.unresolved[#Pen.unresolved + 1] = e end
        end
    end
    spec.kind = kind

    if kind == "slider" then
        local st = num(meta.step or probe(e.raw, { "Increment", "increment", "Step", "step", "Interval" }))
        local dec = num(probe(e.raw, { "Decimals", "decimals", "Precision", "precision", "Rounding" }))
        spec.unit = meta.unit or probe(e.raw, { "Suffix", "suffix", "Unit", "unit" }) or ""
        if type(spec.unit) ~= "string" then spec.unit = "" end
        local cur = type(v) == "number" and v or 0
        if not mn or not mx or mn >= mx then
            for _, kr in ipairs(KNOWN_RANGES) do
                if lname:find(kr[1], 1, true) then mn, mx = kr[2], kr[3]; break end
            end
        end
        if not mn or not mx or mn >= mx then
            if cur >= 0 and cur <= 1 and cur ~= floor(cur) then mn, mx = 0, 1
            elseif cur >= 0 and cur <= 100 then mn, mx = 0, 100
            elseif cur < 0 and cur >= -100 then mn, mx = -100, 100
            else mn, mx = min(0, cur * 2), max(200, ceil(abs(cur) * 2)) end
        end
        if cur < mn then mn = cur end
        if cur > mx then mx = cur end
        if not st or st <= 0 then
            if dec and dec > 0 then st = 10 ^ -dec
            elseif cur ~= floor(cur) then st = ((mx - mn) <= 5) and 0.01 or 0.1
            else st = 1 end
        end
        spec.min, spec.max, spec.step = mn, mx, st
    end
    return spec
end

function Pen.discover()
    Pen.entries, Pen.cats, Pen.catNames, Pen.secs, Pen.err = {}, {}, {}, {}, nil
    Pen.binds, Pen.unresolved = {}, {}
    local ok, lst = pcall(function() return ui.list() end)
    if not ok or type(lst) ~= "table" then Pen.err = "ui.list() is not available"; return end
    for i = 1, #lst do
        local p = lst[i]
        if type(p) ~= "string" then p = tostring(probe(p, { "path", "Path", "name", "Name" }) or p) end
        local base, flag = p:match("^(.-)%s*%[([^%]]+)%]%s*$")
        base = base or p
        local raw = (lst.paths and lst.paths[base]) or (flag and lst.flags and lst.flags[flag]) or (lst.elements and lst.elements[i])
        local ref, bindRef
        local function try_ref(key)
            local ok2, r1, r2 = pcall(function() return ui.reference(key) end)
            if ok2 and r1 then ref, bindRef = r1, r2; return true end
        end
        if not (flag and try_ref(flag)) then try_ref(base) end
        if not ref and type(raw) ~= "nil" and probe(raw, { "get" }) ~= nil then ref = raw end
        if ref then
            local parts = {}
            for seg in base:gmatch("[^>]+") do parts[#parts + 1] = trim(seg) end
            local tab, sec, name
            if #parts >= 3 then tab, sec, name = parts[1], parts[2], table.concat(parts, " > ", 3)
            elseif #parts == 2 then tab, sec, name = parts[1], "General", parts[2]
            else tab, sec, name = "Misc", "General", parts[1] or base end
            local e = { path = p, base = base, flag = flag, tab = tab, sec = sec, name = name, ref = ref, raw = raw, bind = bindRef }
            e.spec = Pen.classify(e)
            Pen.entries[#Pen.entries + 1] = e
            if e.bind or e.spec.kind == "keybind" then Pen.binds[#Pen.binds + 1] = e end
            local cat = Pen.cats[tab]
            if not cat then cat = { name = tab, secs = {}, byName = {} }; Pen.cats[tab] = cat; Pen.catNames[#Pen.catNames + 1] = tab end
            local sc = cat.byName[sec]
            if not sc then
                sc = { id = #Pen.secs, tab = tab, name = sec, entries = {} }
                Pen.secs[#Pen.secs + 1] = sc
                cat.byName[sec] = sc; cat.secs[#cat.secs + 1] = sc
            end
            sc.entries[#sc.entries + 1] = e
        end
    end
    if #Pen.entries == 0 then Pen.err = "no Penablox menu elements were found" end
end

-- parse / write keybind state ---------------------------------------------------------------------------------
local MODE_FROM = { toggle = 2, hold = 1, always = 0, ["always on"] = 0, ["on hotkey"] = 1, ["off hotkey"] = 3 }
local MODE_NAME = { [0] = "Always", [1] = "Hold", [2] = "Toggle", [3] = "Hold" }
local function bind_ref(e) return e.bind or e.ref end
-- returns active, vk, mode.  Handles gamesense-style hotkeys (get() -> active, mode, vk), tables and strings.
local function bind_info(e)
    local r = bind_ref(e)
    local ok, a, b, c = pcall(r.get, r)
    if ok and type(a) == "boolean" and b == nil then
        local ok2, a2, b2, c2 = pcall(function() return ui.get(r) end)
        if ok2 and type(a2) == "boolean" and b2 ~= nil then a, b, c = a2, b2, c2 end
    end
    if not ok then return false, 0, 2 end
    local active, vk, mode = false, 0, nil
    local function as_mode(m)
        if type(m) == "number" then return m end
        if type(m) == "string" then return MODE_FROM[m:lower()] end
    end
    local function as_key(k)
        if tname(k) == "EnumItem" then k = k.Name end
        if type(k) == "number" then return k end
        if type(k) == "string" then return VK_OF[k] or VK_OF[k:upper()] or 0 end
        return 0
    end
    if type(a) == "boolean" then
        active, mode, vk = a, as_mode(b), as_key(c)
    elseif type(a) == "table" then
        local act = a.active
        if act == nil then act = a.Active end
        if act == nil then act = a.state end
        if act == nil then act = a.State end
        if act == nil then act = a.toggled end
        if act == nil then act = a.enabled end
        active = act == true
        vk = as_key(a.key or a.Key or a.keycode or a.KeyCode or a[1])
        mode = as_mode(a.mode or a.Mode or a[2])
    elseif a ~= nil then
        vk = as_key(a)
    end
    if mode == nil then mode = as_mode(probe(e.raw, { "Mode", "mode", "KeyMode", "BindMode" })) end
    return active, vk, mode or 2
end
local function bind_write(e, vk, mode)
    local r = bind_ref(e)
    local key = NAME_OF_VK[vk] or "None"
    local mname = MODE_NAME[mode] or "Toggle"
    local done = false
    for _, m in ipairs({ "set_key", "SetKey", "setKey" }) do
        local ok, f = pcall(function() return r[m] end)
        if ok and type(f) == "function" and pcall(f, r, key) then done = true end
    end
    for _, m in ipairs({ "set_mode", "SetMode", "setMode" }) do
        local ok, f = pcall(function() return r[m] end)
        if ok and type(f) == "function" and pcall(f, r, mname) then done = true end
    end
    if done then return end
    if not pcall(function() r:set({ key = key, mode = mname }) end) then
        if not pcall(function() r:set({ Key = key, Mode = mname }) end) then pcall(function() r:set(key) end) end
    end
end
-- rows for the keybind HUD: every Penablox keybind that is currently active (and not "Always on")
function Pen.keybind_rows()
    local rows = {}
    for _, e in ipairs(Pen.binds or {}) do
        local active, _, mode = bind_info(e)
        if active and mode ~= 0 then
            local enabled = true
            if e.bind and e.spec.kind == "bool" then enabled = (refget(e) == true) end
            if enabled then
                local name = e.name:gsub("%s+[Kk]ey[Bb]ind$", ""):gsub("%s+[Hh]otkey$", ""):gsub("%s+[Kk]ey$", "")
                rows[#rows + 1] = name .. " " .. (mode == 2 and CFG.KEYBIND_LABELS.toggle or CFG.KEYBIND_LABELS.hold)
            end
        end
    end
    return rows
end
local function press_button(e)
    local r = e.ref
    for _, m in ipairs({ "click", "Click", "press", "Press", "invoke", "Invoke", "fire", "Fire", "trigger", "Trigger" }) do
        local ok, f = pcall(function() return r[m] end)
        if ok and type(f) == "function" and pcall(f, r) then return end
    end
    local ok, cb = pcall(function() return e.raw and (e.raw.Callback or e.raw.callback) end)
    if ok and type(cb) == "function" and pcall(cb) then return end
    refset(e, true)
end

local function pen_hotkey(e, same)
    local _, vk, md = bind_info(e)
    local hk = new_hotkey(vk, md)
    hk.same = same
    hk.active = function() return (bind_info(e)) end
    hk.poll = function() end
    hk.calls[#hk.calls + 1] = function(self) bind_write(e, self.vk, self.mode) end
    return hk
end

function Pen.buildWidgets(sec)
    local items = {}
    local function add(w) items[#items + 1] = w; return w end
    for _, e in ipairs(sec.entries) do
        local sp, name = e.spec, e.name
        if sp.kind == "bool" then
            local cb = add(new_checkbox(name, proxy(function() return refget(e) == true end, function(v) refset(e, v and true or false) end), 1))
            if e.bind then add(pen_hotkey(e, true)) end
        elseif sp.kind == "slider" then
            local step = sp.step
            local imin, imax = round(sp.min / step), round(sp.max / step)
            local function snap(iv_) local val = iv_ * step; if step < 1 then val = round(val / 1e-6) * 1e-6 end; return val end
            add(new_slider(name, imin, imax, proxy(
                function() local v = refget(e); return type(v) == "number" and round(v / step) or imin end,
                function(v) refset(e, snap(v)) end), 1, sp.unit or "", step, {}))
        elseif sp.kind == "combo" then
            local opts = sp.options
            add(new_combo(name, opts, proxy(function()
                local v = refget(e)
                if type(v) == "number" then local i = sp.valueIsIndex and (v - 1) or v; return clamp(i, 0, #opts - 1) end
                for i, o in ipairs(opts) do if o == tostring(v) then return i - 1 end end
                return 0
            end, function(i)
                local o = opts[i + 1]
                if sp.valueIsIndex then refset(e, i + 1) else refset(e, o) end
            end), 1, nil, false))
        elseif sp.kind == "multi" then
            local opts = sp.options
            local vals = {}
            for i = 1, #opts do vals[i] = 2 ^ (i - 1) end
            add(new_combo(name, opts, proxy(function()
                local v, mask = refget(e), 0
                if type(v) == "table" then
                    for k, x in pairs(v) do
                        local nm = (type(k) == "string" and x == true) and k or (type(x) == "string" and x) or nil
                        if nm then for i, o in ipairs(opts) do if o == nm then mask = mask + 2 ^ (i - 1) end end end
                    end
                end
                return mask
            end, function(mask)
                local list = {}
                for i, o in ipairs(opts) do if bit32.band(mask, 2 ^ (i - 1)) ~= 0 then list[#list + 1] = o end end
                refset(e, list)
            end), 1, vals, true))
        elseif sp.kind == "color" then
            add(new_label(name))
            local isTbl = (sp.vt == "table")
            local pk = add(new_picker(proxy(function() return color_to_argb(refget(e)) end, function(c)
                if isTbl then refset(e, { r = CR(c), g = CG(c), b = CB(c), a = CA(c) })
                else refset(e, Color3.fromRGB(CR(c), CG(c), CB(c))) end
            end), 1, false))
            pk.same = true
        elseif sp.kind == "keybind" then
            add(new_label(name))
            add(pen_hotkey(e, true))
        elseif sp.kind == "text" then
            add(new_label(name))
            local tb = add(new_textbox())
            local v = refget(e)
            tb.text = (v ~= nil) and tostring(v) or ""
            tb.onCommit = function(t) refset(e, t) end
        elseif sp.kind == "button" then
            local b = add(new_button(name, false))
            b.onClick = function() press_button(e) end
        else
            add(new_label(name))
        end
    end
    if #items == 0 then items[1] = new_label("(empty)") end
    return items
end

function Pen.showSection(id)
    local sec = Pen.secs[(id or 0) + 1]
    local ch = Pen.right
    if not sec then
        ch.title = "Features"
        ch.items = { new_label(Pen.err or "Select a section") }
    else
        ch.title = sec.tab .. " - " .. sec.name
        if not sec.items then sec.items = Pen.buildWidgets(sec) end
        ch.items = sec.items
    end
    for _, e in ipairs(ch.items) do e.parent = ch; e.visible = true; e:HandleDPI() end
    ch.scroll = 0
    if menu.tabs[6] then menu.tabs[6]:placeChildren() end
end

function Pen.fillSections()
    local name = Pen.catNames[iv[600] + 1]
    local cat = name and Pen.cats[name]
    local names, ids = {}, {}
    if cat then for _, sc in ipairs(cat.secs) do names[#names + 1] = sc.name; ids[#ids + 1] = sc.id end end
    Pen.secList:set_items(names, ids)
    if ids[1] then Pen.secList:select_id(ids[1]); Pen.showSection(ids[1]) else Pen.showSection(nil) end
end

function Pen.populate()
    for _, sc in ipairs(Pen.secs) do sc.items = nil end
    Pen.catCombo.opts = (#Pen.catNames > 0) and Pen.catNames or { "-" }
    iv[600] = clamp(iv[600] or 0, 0, max(#Pen.catNames - 1, 0))
    Pen.fillSections()
end

function Pen.build()
    local tab = menu.tabs[6]
    tab.children = {}
    local left = new_child("Penablox", 0, 10, 0, 24); left.movable = false
    local right = new_child("Features", 10, 14, 0, 24); right.movable = false
    tab.children[1], tab.children[2] = left, right
    Pen.left, Pen.right = left, right
    iv[600], iv[601] = 0, 0
    local function fit(el) el.HandleResize = function(self, cw) self.w = max(S(60), cw - S(45)) end; return el end
    Pen.catCombo = fit(left:add(new_combo("Category", { "-" }, iv, 600, nil, false)))
    Pen.secList = fit(left:add(new_listbox(160, 270, iv, 601, true)))
    Pen.refreshBtn = fit(left:add(new_button("Refresh features", false)))
    Pen.status = {}
    Pen.catCombo.calls[#Pen.catCombo.calls + 1] = function() Pen.fillSections() end
    Pen.secList.calls[#Pen.secList.calls + 1] = function() Pen.showSection(iv[601]) end
    Pen.refreshBtn.onClick = function() Pen.discover(); Pen.populate() end
    Pen.discover()
    Pen.populate()
    Pen.t0 = now()
    if #Pen.unresolved > 0 then
        local names = {}
        for i = 1, min(#Pen.unresolved, 4) do names[i] = Pen.unresolved[i].name end
        warn(string.format("[gamesense] penablox: no dropdown options found for %d elements (e.g. %s). Run GS.penablox_dump() and send me the output.", #Pen.unresolved, table.concat(names, ", ")))
    end
    if Pen.err then warn("[gamesense] penablox: " .. Pen.err)
    else print(string.format("[gamesense] penablox: mirrored %d elements in %d sections (GS.penablox_dump() lists how each was detected)", #Pen.entries, #Pen.secs)) end
end
-- pick up elements other scripts register a moment after we load
function Pen.tick()
    if Pen.late or not Pen.t0 or now() - Pen.t0 < 3 then return end
    Pen.late = true
    local before = #Pen.entries
    local ok = pcall(function() local l = ui.list(); Pen.lateCount = #l end)
    if ok and Pen.lateCount and Pen.lateCount ~= before then Pen.discover(); Pen.populate() end
end
function GS.penablox_dump_fields()
    for i, e in ipairs(Pen.unresolved or {}) do
        print(string.format("[unresolved %d] %s  value=%s(%s)", i, e.path, tostring(refget(e)), tname(refget(e))))
        print("   raw fields: " .. describe_fields(e.raw))
        print("   ref fields: " .. describe_fields(e.ref))
    end
end
function GS.penablox_dump()
    print(string.format("[gamesense] penablox: %d entries", #Pen.entries))
    for i, e in ipairs(Pen.entries) do
        local sp = e.spec
        print(string.format("%3d  %-58s kind=%-7s value=%-8s type=%s min=%s max=%s step=%s opts=%s", i, e.path, sp.kind, sp.vt, sp.ts ~= "" and sp.ts or "?",
            tostring(sp.min), tostring(sp.max), tostring(sp.step), sp.options and #sp.options or "-"))
    end
    GS.penablox_dump_fields()
end

local WM_OPTS = { "Fps", "Ping", "Kdr", "Time", "Map name", "Tickrate", "Duck amount", "Enemies", "Server ip", "Username", "Time + seconds" }
local WM_VALS = { 1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024 }
local function buildExtras()
    -- Watermark settings (end of the MISC "Miscellaneous" groupbox, after "Dump MM wins")
    local misc = E[300]
    bv[500] = true
    bv[501] = true
    E[440] = misc:add(new_checkbox("Watermark", bv, 500))
    cv[500] = 0xffffffff
    E[441] = misc:add(new_picker(cv, 500, false)); E[441].same = true
    iv[500] = 1 + 2 + 4 + 32 + 1024 -- Fps, Ping, Kdr, Tickrate, Time + seconds
    E[442] = misc:add(new_combo("Watermark Elements", WM_OPTS, iv, 500, WM_VALS, true))
    E[444] = misc:add(new_checkbox("Keybind list", bv, 501))  -- same variable as VISUALS > Hotkey list
    E[446] = misc:add(new_checkbox("Spectator list", bv, 83))  -- same variable as VISUALS > Spectators
    do
        local rb = new_button("Reset HUD positions", false)
        rb.onClick = function() if GS.reset_hud then GS.reset_hud() end end
        E[445] = misc:add(rb)
    end
    -- Hotkey list checkbox, right below "Spectators" in VISUALS > Other ESP
    local esp = E[227].parent
    bv[501] = true
    local cb = new_checkbox("Hotkey list", bv, 501)
    cb.parent = esp
    for i, e in ipairs(esp.items) do
        if e == E[227] then
            local at = i + 1
            while esp.items[at] and esp.items[at].same do at = at + 1 end
            table.insert(esp.items, at, cb)
            break
        end
    end
    E[443] = cb
end
local yawOffset, bodyYawOffset = {}, {}
local function buildMenuData()
    local tabs = menu.tabs
    local T, C
    local function child(T_, title, bx, bw, by, bh)
        local c = new_child(title, bx, bw, by, bh)
        T_.children[#T_.children + 1] = c
        return c
    end
    local Checkbox, Hotkey, Combo, Slider, Label = new_checkbox, new_hotkey, new_combo, new_slider, new_label
    local ColorPicker, Button, Listbox, Textbox, WeaponSelect = new_picker, new_button, new_listbox, new_textbox, new_weaponselect
    T = tabs[1]
    C = child(T, "Weapon type", 0, 12, 0, 1); E[3] = C
    C.autoH = 50
    C.movable = false
    iv[0] = 8
    E[4] = C:add(WeaponSelect({"SSG 08", "Desert Eagle", "Zeus"}, {8, 9, 11}, iv, 0))
    C = child(T, "Aimbot", 0, 12, 0, 24); E[5] = C
    C.movable = false
    bv[0] = false
    E[6] = C:add(Checkbox("Enabled", bv, 0))
    E[7] = C:add(Hotkey(0x0, 1)); E[7].same = true
    iv[1] = 0
    E[8] = C:add(Combo("Target selection", {"Highest damage", "Cycle", "Cycle (2x)", "Near crosshair", "Best hit chance"}, iv, 1, {2, 0, 3, 1, 6}, false))
    iv[2] = 0
    E[9] = C:add(Combo("Target hitbox", {"Head", "Chest", "Stomach", "Arms", "Legs", "Feet"}, iv, 2, {2, 4, 8, 48, 192, 512}, true))
    iv[3] = 0
    E[10] = C:add(Combo("Multi-point", {"Head", "Chest", "Stomach", "Arms", "Legs", "Feet"}, iv, 3, {2, 4, 8, 48, 192, 512}, true))
    E[11] = C:add(Hotkey(0x0, 1)); E[11].same = true
    iv[4] = 90
    E[12] = C:add(Slider("Multi-point scale", 24, 100, iv, 4, "%", 1.0, {tips = {[24] = "Auto"}}))
    iv[5] = 50
    E[13] = C:add(Slider("Minimum hit chance", 0, 100, iv, 5, "%", 1.0, {tips = {[0] = "Off"}}))
    iv[6] = 10
    E[14] = C:add(Slider("Minimum damage", 0, 126, iv, 6, "", 1.0, {tips = {[0] = "Auto"}, hpAbove = 100}))
    bv[1] = false
    E[15] = C:add(Checkbox("Minimum damage override", bv, 1))
    E[16] = C:add(Hotkey(0x1b, 1)); E[16].same = true
    iv[7] = 10
    E[17] = C:add(Slider("", 0, 126, iv, 7, "", 1.0, {tips = {[0] = "Auto"}, hpAbove = 100}))
    bv[2] = false
    E[18] = C:add(Checkbox("Prefer safe point", bv, 2))
    E[19] = C:add(Label("Force safe point"))
    E[20] = C:add(Hotkey(0x0, 0)); E[20].same = true
    iv[8] = 0
    E[21] = C:add(Combo("Avoid unsafe hitboxes", {"Head", "Chest", "Stomach", "Arms", "Legs", "Feet"}, iv, 8, {2, 4, 8, 48, 192, 512}, true))
    bv[3] = false
    E[22] = C:add(Checkbox("Prefer body aim", bv, 3))
    iv[9] = 0
    E[23] = C:add(Combo("Prefer body aim disablers", {"Low inaccuracy", "Target shot fired", "Target resolved", "Safe point headshot"}, iv, 9, {1, 2, 4, 8}, true))
    E[24] = C:add(Label("Force body aim"))
    E[25] = C:add(Hotkey(0x0, 1)); E[25].same = true
    bv[4] = false
    E[26] = C:add(Checkbox("Force body aim on peek", bv, 4))
    bv[5] = false
    E[27] = C:add(Checkbox("Quick stop", bv, 5))
    E[28] = C:add(Hotkey(0x0, 0)); E[28].same = true
    iv[10] = 0
    E[29] = C:add(Combo("", {"Early", "Slow motion", "Duck", "Fake duck", "Move between shots", "Ignore molotov", "Taser", "Jump scout"}, iv, 10, {1, 4, 2, 32, 8, 16, 64, 128}, true))
    bv[6] = false
    E[30] = C:add(Checkbox("Double tap", bv, 6)); E[30].color = 0xbbf0f082
    E[31] = C:add(Hotkey(0x1b, 1)); E[31].same = true
    iv[11] = 0
    E[32] = C:add(Combo("", {"Offensive", "Defensive"}, iv, 11, {0, 1}, false))
    iv[12] = 50
    E[33] = C:add(Slider("Double tap hit chance", 0, 100, iv, 12, "%", 1.0, {}))
    iv[13] = 2
    E[34] = C:add(Slider("Double tap fake lag limit", 1, 10, iv, 13, "", 1.0, {}))
    iv[14] = 0
    E[35] = C:add(Combo("Double tap quick stop", {"Slow motion", "Duck", "Move between shots"}, iv, 14, {4, 2, 8}, true))
    bv[7] = false
    E[36] = C:add(Checkbox("Automatic scope", bv, 7))
    C = child(T, "Other", 12, 12, 0, 24); E[37] = C
    C.movable = false
    iv[15] = 1
    E[38] = C:add(Combo("Accuracy boost", {"Low", "Medium", "High", "Maximum"}, iv, 15, {1, 3, 2, 4}, false))
    bv[8] = false
    E[39] = C:add(Checkbox("Anti-aim correction", bv, 8))
    bv[9] = false
    E[40] = C:add(Checkbox("Automatic fire", bv, 9))
    bv[10] = false
    E[41] = C:add(Checkbox("Automatic penetration", bv, 10))
    bv[11] = false
    E[42] = C:add(Checkbox("Silent aim", bv, 11))
    bv[12] = false
    E[43] = C:add(Checkbox("Remove recoil", bv, 12))
    bv[13] = false
    E[44] = C:add(Checkbox("Delay shot", bv, 13))
    bv[14] = false
    E[45] = C:add(Checkbox("Quick peek assist", bv, 14))
    E[46] = C:add(Hotkey(0x1b, 1)); E[46].same = true
    iv[16] = 3
    E[47] = C:add(Combo("Quick peek assist mode", {"Retreat on shot", "Retreat on key release"}, iv, 16, {1, 2}, true))
    cv[0] = 0x4dff0000
    E[48] = C:add(ColorPicker(cv, 0, false)); E[48].same = true
    iv[17] = 201
    E[49] = C:add(Slider("Quick peek assist distance", 16, 201, iv, 17, "in", 1.0, {tips = {}}))
    E[50] = C:add(Label("Duck peek assist"))
    E[51] = C:add(Hotkey(0x0, 1)); E[51].same = true
    bv[15] = false
    E[52] = C:add(Checkbox("Reduce aim step", bv, 15))
    iv[18] = 15
    E[53] = C:add(Slider("Reduce aim step limit", 2, 29, iv, 18, "°", 1.0, {}))
    iv[19] = 180
    E[54] = C:add(Slider("Maximum FOV", 1, 180, iv, 19, "°", 1.0, {}))
    bv[16] = true
    E[55] = C:add(Checkbox("Log misses due to spread", bv, 16))
    iv[20] = 0
    E[56] = C:add(Combo("Low FPS mitigations", {"Force low accuracy boost", "Disable multipoint: feet", "Disable multipoint: arms", "Disable multipoint: legs", "Disable hitbox: feet", "Lower hit chance precision", "Limit targets per tick"}, iv, 20, {1, 2, 4, 8, 16, 64, 128}, true))
    T = tabs[2]
    C = child(T, "Anti-aimbot angles", 0, 12, 0, 24); E[58] = C
    bv[17] = false
    E[59] = C:add(Checkbox("Enabled", bv, 17))
    iv[21] = 0
    E[60] = C:add(Combo("Pitch", {"Off", "Default", "Up", "Down", "Minimal", "Random", "Custom"}, iv, 21, {0, 1, 5, 2, 3, 4, 6}, false))
    iv[22] = 0
    E[61] = C:add(Slider("", -89, 89, iv, 22, "°", 1.0, {}))
    iv[23] = 0
    E[62] = C:add(Combo("Yaw base", {"Local view", "At targets"}, iv, 23, {0, 1}, false))
    iv[24] = 0
    E[63] = C:add(Combo("Yaw", {"Off", "180", "Spin", "Static", "180 Z", "Crosshair"}, iv, 24, {0, 1, 3, 5, 2, 4}, false))
    iv[25] = 0
    E[64] = C:add(Slider("", -180, 180, iv, 25, "°", 1.0, {}))
    iv[26] = 0
    E[65] = C:add(Combo("Yaw jitter", {"Off", "Offset", "Center", "Random", "Skitter"}, iv, 26, {0, 1, 2, 3, 4}, false))
    iv[27] = 0
    E[66] = C:add(Slider("", -180, 180, iv, 27, "°", 1.0, {}))
    iv[28] = 0
    E[67] = C:add(Combo("Body yaw", {"Off", "Opposite", "Jitter", "Static"}, iv, 28, {0, 1, 2, 3}, false))
    iv[29] = 0
    E[68] = C:add(Slider("", -180, 180, iv, 29, "°", 1.0, {}))
    bv[18] = false
    E[69] = C:add(Checkbox("Freestanding body yaw", bv, 18))
    bv[19] = false
    E[70] = C:add(Checkbox("Edge yaw", bv, 19))
    bv[20] = false
    E[71] = C:add(Checkbox("Freestanding", bv, 20))
    E[72] = C:add(Hotkey(0x1b, 0)); E[72].same = true
    iv[30] = 0
    E[73] = C:add(Slider("Roll", -45, 45, iv, 30, "°", 1.0, {}))
    C = child(T, "Fake lag", 12, 12, 0, 12); E[74] = C
    bv[21] = false
    E[75] = C:add(Checkbox("Enabled", bv, 21))
    E[76] = C:add(Hotkey(0x0, 1)); E[76].same = true
    iv[31] = 0
    E[77] = C:add(Combo("Amount", {"Dynamic", "Maximum", "Fluctuate"}, iv, 31, {0, 2, 3}, false))
    iv[32] = 0
    E[78] = C:add(Slider("Variance", 0, 100, iv, 32, "%", 1.0, {}))
    iv[33] = 13
    E[79] = C:add(Slider("Limit", 1, 15, iv, 33, "", 1.0, {}))
    C = child(T, "Other", 12, 12, 12, 12); E[80] = C
    bv[22] = false
    E[81] = C:add(Checkbox("Slow motion", bv, 22))
    E[82] = C:add(Hotkey(0x0, 1)); E[82].same = true
    iv[34] = 0
    E[83] = C:add(Combo("Leg movement", {"Off", "Always slide", "Never slide"}, iv, 34, {0, 1, 2}, false))
    bv[23] = false
    E[84] = C:add(Checkbox("On shot anti-aim", bv, 23)); E[84].color = 0xbbf0f082
    E[85] = C:add(Hotkey(0x1b, 0)); E[85].same = true
    bv[24] = false
    E[86] = C:add(Checkbox("Fake peek", bv, 24)); E[86].color = 0xbbf0f082
    E[87] = C:add(Hotkey(0x58, 1)); E[87].same = true
    T = tabs[3]
    C = child(T, "Weapon type", 0, 24, 0, 1); E[89] = C
    C.autoH = 60
    C.movable = false
    iv[35] = 1
    E[90] = C:add(Combo("", {"Pistol", "SMG", "Rifle", "Shotgun", "Machine gun", "Sniper"}, iv, 35, {1, 2, 3, 4, 6, 5}, false))
    C = child(T, "Aimbot", 0, 12, 0, 24); E[91] = C
    bv[25] = false
    E[92] = C:add(Checkbox("Enabled", bv, 25))
    E[93] = C:add(Hotkey(0x0, 1)); E[93].same = true
    iv[36] = 65
    E[94] = C:add(Slider("Speed", 0, 700, iv, 36, "", 0.01, {}))
    iv[37] = 65
    E[95] = C:add(Slider("Speed (in attack)", 0, 700, iv, 37, "", 0.01, {}))
    iv[38] = 100
    E[96] = C:add(Slider("Speed scale - FOV", 1, 100, iv, 38, "%", 1.0, {}))
    iv[39] = 1001
    E[97] = C:add(Slider("Maximum lock-on time", 1, 1001, iv, 39, "ms", 1.0, {tips = {}}))
    iv[40] = 100
    E[98] = C:add(Slider("Reaction time", 0, 200, iv, 40, "ms", 1.0, {}))
    iv[41] = 100
    E[99] = C:add(Slider("Maximum FOV", 1, 900, iv, 41, "°", 0.1, {}))
    E[100] = C:add(Label("Recoil compensation (P/Y)"))
    iv[42] = 100
    E[101] = C:add(Slider("", 0, 125, iv, 42, "%", 1.0, {}))
    iv[43] = 75
    E[102] = C:add(Slider("", 0, 100, iv, 43, "%", 1.0, {}))
    bv[26] = false
    E[103] = C:add(Checkbox("Quick stop", bv, 26))
    bv[27] = false
    E[104] = C:add(Checkbox("Aim through smoke", bv, 27))
    bv[28] = false
    E[105] = C:add(Checkbox("Aim while blind", bv, 28))
    bv[29] = true
    E[106] = C:add(Checkbox("Head", bv, 29))
    bv[30] = true
    E[107] = C:add(Checkbox("Chest", bv, 30))
    bv[31] = true
    E[108] = C:add(Checkbox("Stomach", bv, 31))
    iv[44] = 0
    E[109] = C:add(Slider("First shot delay range", 0, 64, iv, 44, "in", 1.0, {tips = {[0] = "Off"}}))
    C = child(T, "Triggerbot", 12, 12, 0, 16); E[110] = C
    bv[32] = false
    E[111] = C:add(Checkbox("Enabled", bv, 32))
    E[112] = C:add(Hotkey(0x0, 1)); E[112].same = true
    iv[45] = 75
    E[113] = C:add(Slider("Minimum hit chance", 0, 100, iv, 45, "%", 1.0, {}))
    iv[46] = 0
    E[114] = C:add(Slider("Reaction time", 0, 200, iv, 46, "ms", 1.0, {}))
    bv[33] = false
    E[115] = C:add(Checkbox("Burst fire", bv, 33))
    iv[47] = 250
    E[116] = C:add(Slider("", 1, 500, iv, 47, "ms", 1.0, {}))
    iv[48] = 1
    E[117] = C:add(Slider("Minimum damage", 1, 100, iv, 48, "", 1.0, {}))
    bv[34] = false
    E[118] = C:add(Checkbox("Automatic penetration", bv, 34))
    bv[35] = false
    E[119] = C:add(Checkbox("Shoot through smoke", bv, 35))
    bv[36] = false
    E[120] = C:add(Checkbox("Shoot while blind", bv, 36))
    bv[37] = true
    E[121] = C:add(Checkbox("Head", bv, 37))
    bv[38] = true
    E[122] = C:add(Checkbox("Chest", bv, 38))
    bv[39] = true
    E[123] = C:add(Checkbox("Stomach", bv, 39))
    C = child(T, "Other", 12, 12, 16, 8); E[124] = C
    iv[49] = 0
    E[125] = C:add(Combo("Accuracy boost", {"Off", "Low", "High"}, iv, 49, {0, 1, 2}, false))
    iv[50] = 32
    E[126] = C:add(Slider("Accuracy boost range", 1, 64, iv, 50, "in", 1.0, {tips = {}}))
    bv[40] = false
    E[127] = C:add(Checkbox("Standalone recoil compensation", bv, 40))
    T = tabs[4]
    C = child(T, "Player ESP", 0, 12, 0, 13); E[129] = C
    E[130] = C:add(Label("Activation type"))
    E[131] = C:add(Hotkey(0x10, 0)); E[131].same = true
    bv[41] = false
    E[132] = C:add(Checkbox("Teammates", bv, 41))
    bv[42] = false
    E[133] = C:add(Checkbox("Dormant", bv, 42))
    bv[43] = false
    E[134] = C:add(Checkbox("Bounding box", bv, 43))
    cv[1] = 0x82ffffff
    E[135] = C:add(ColorPicker(cv, 1, false)); E[135].same = true
    bv[44] = false
    E[136] = C:add(Checkbox("Health bar", bv, 44))
    bv[45] = false
    E[137] = C:add(Checkbox("Name", bv, 45))
    cv[2] = 0xc8ffffff
    E[138] = C:add(ColorPicker(cv, 2, false)); E[138].same = true
    bv[46] = false
    E[139] = C:add(Checkbox("Flags", bv, 46))
    bv[47] = false
    E[140] = C:add(Checkbox("Weapon text", bv, 47))
    bv[48] = false
    E[141] = C:add(Checkbox("Weapon icon", bv, 48))
    cv[3] = 0xc8ffffff
    E[142] = C:add(ColorPicker(cv, 3, false)); E[142].same = true
    bv[49] = false
    E[143] = C:add(Checkbox("Ammo", bv, 49))
    cv[4] = 0xe6508cc8
    E[144] = C:add(ColorPicker(cv, 4, false)); E[144].same = true
    bv[50] = false
    E[145] = C:add(Checkbox("Distance", bv, 50))
    bv[51] = false
    E[146] = C:add(Checkbox("Glow", bv, 51))
    cv[5] = 0x99b43c78
    E[147] = C:add(ColorPicker(cv, 5, false)); E[147].same = true
    bv[52] = false
    E[148] = C:add(Checkbox("Hit marker", bv, 52))
    bv[53] = false
    E[149] = C:add(Checkbox("Hit marker sound", bv, 53))
    bv[54] = false
    E[150] = C:add(Checkbox("Visualize aimbot", bv, 54))
    cv[6] = 0xce0052e5
    E[151] = C:add(ColorPicker(cv, 6, false)); E[151].same = true
    bv[55] = false
    E[152] = C:add(Checkbox("Visualize aimbot (safe point)", bv, 55))
    cv[7] = 0x92ff0000
    E[153] = C:add(ColorPicker(cv, 7, false)); E[153].same = true
    bv[56] = false
    E[154] = C:add(Checkbox("Visualize sounds", bv, 56))
    cv[8] = 0xfffa3f3f
    E[155] = C:add(ColorPicker(cv, 8, false)); E[155].same = true
    bv[57] = false
    E[156] = C:add(Checkbox("Line of sight", bv, 57))
    cv[9] = 0xffff0000
    E[157] = C:add(ColorPicker(cv, 9, false)); E[157].same = true
    bv[58] = false
    E[158] = C:add(Checkbox("Money", bv, 58))
    bv[59] = false
    E[159] = C:add(Checkbox("Skeleton", bv, 59))
    cv[10] = 0xffffffaa
    E[160] = C:add(ColorPicker(cv, 10, false)); E[160].same = true
    bv[60] = false
    E[161] = C:add(Checkbox("Out of FOV arrow", bv, 60))
    cv[11] = 0xffffffff
    E[162] = C:add(ColorPicker(cv, 11, false)); E[162].same = true
    iv[51] = 12
    E[163] = C:add(Slider("", 1, 30, iv, 51, "px", 1.0, {}))
    iv[52] = 100
    E[164] = C:add(Slider("", 1, 100, iv, 52, "%", 1.0, {}))
    C = child(T, "Colored models", 0, 12, 13, 11); E[165] = C
    bv[61] = false
    E[166] = C:add(Checkbox("Player", bv, 61))
    cv[12] = 0xff96c83c
    E[167] = C:add(ColorPicker(cv, 12, false)); E[167].same = true
    bv[62] = false
    E[168] = C:add(Checkbox("Player behind wall", bv, 62))
    cv[13] = 0xb23c78b4
    E[169] = C:add(ColorPicker(cv, 13, false)); E[169].same = true
    iv[53] = 0
    E[170] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 53, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[14] = 0xffffb200
    E[171] = C:add(ColorPicker(cv, 14, false)); E[171].same = true
    bv[63] = false
    E[172] = C:add(Checkbox("Teammate", bv, 63))
    cv[15] = 0xff323232
    E[173] = C:add(ColorPicker(cv, 15, false)); E[173].same = true
    bv[64] = false
    E[174] = C:add(Checkbox("Teammate behind wall", bv, 64))
    cv[16] = 0xb2ffffff
    E[175] = C:add(ColorPicker(cv, 16, false)); E[175].same = true
    iv[54] = 4
    E[176] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 54, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[17] = 0xff092d3b
    E[177] = C:add(ColorPicker(cv, 17, false)); E[177].same = true
    bv[65] = false
    E[178] = C:add(Checkbox("Local player", bv, 65))
    cv[18] = 0xff323232
    E[179] = C:add(ColorPicker(cv, 18, false)); E[179].same = true
    iv[55] = 4
    E[180] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 55, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[19] = 0xff092d3b
    E[181] = C:add(ColorPicker(cv, 19, false)); E[181].same = true
    iv[56] = 0
    E[182] = C:add(Combo("Local player transparency", {"Grenade", "Scoped"}, iv, 56, {1, 2}, true))
    bv[66] = false
    E[183] = C:add(Checkbox("Local player fake", bv, 66))
    cv[20] = 0x78000000
    E[184] = C:add(ColorPicker(cv, 20, false)); E[184].same = true
    iv[57] = 1
    E[185] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 57, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[21] = 0xffffb200
    E[186] = C:add(ColorPicker(cv, 21, false)); E[186].same = true
    bv[67] = false
    E[187] = C:add(Checkbox("On shot", bv, 67))
    cv[22] = 0xff323232
    E[188] = C:add(ColorPicker(cv, 22, false)); E[188].same = true
    iv[58] = 5
    E[189] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 58, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[23] = 0xffffffff
    E[190] = C:add(ColorPicker(cv, 23, false)); E[190].same = true
    iv[59] = 20
    E[191] = C:add(Slider("", 2, 100, iv, 59, "s", 0.1, {}))
    bv[68] = false
    E[192] = C:add(Checkbox("Ragdolls", bv, 68))
    bv[69] = false
    E[193] = C:add(Checkbox("Hands", bv, 69))
    cv[24] = 0xffffffff
    E[194] = C:add(ColorPicker(cv, 24, false)); E[194].same = true
    iv[60] = 5
    E[195] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 60, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[25] = 0xff549ea4
    E[196] = C:add(ColorPicker(cv, 25, false)); E[196].same = true
    bv[70] = false
    E[197] = C:add(Checkbox("Weapon viewmodel", bv, 70))
    cv[26] = 0xff32106e
    E[198] = C:add(ColorPicker(cv, 26, false)); E[198].same = true
    iv[61] = 3
    E[199] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 61, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[27] = 0xff549ea4
    E[200] = C:add(ColorPicker(cv, 27, false)); E[200].same = true
    bv[71] = false
    E[201] = C:add(Checkbox("Weapons", bv, 71))
    cv[28] = 0xff32106e
    E[202] = C:add(ColorPicker(cv, 28, false)); E[202].same = true
    iv[62] = 3
    E[203] = C:add(Combo("", {"Default", "Solid", "Shaded", "Metallic", "Glow", "Bubble", "Original"}, iv, 62, {0, 1, 2, 3, 4, 5, 6}, false))
    cv[29] = 0xff549ea4
    E[204] = C:add(ColorPicker(cv, 29, false)); E[204].same = true
    bv[72] = false
    E[205] = C:add(Checkbox("Disable model occlusion", bv, 72))
    bv[73] = false
    E[206] = C:add(Checkbox("Shadow", bv, 73))
    cv[30] = 0x78000000
    E[207] = C:add(ColorPicker(cv, 30, false)); E[207].same = true
    bv[74] = false
    E[208] = C:add(Checkbox("Props", bv, 74))
    cv[31] = 0xffffffff
    E[209] = C:add(ColorPicker(cv, 31, false)); E[209].same = true
    C = child(T, "Other ESP", 12, 12, 0, 12); E[210] = C
    bv[75] = false
    E[211] = C:add(Checkbox("Radar", bv, 75))
    iv[63] = 0
    E[212] = C:add(Combo("Dropped weapons", {"Icon", "Text", "Glow", "Ammo", "Distance"}, iv, 63, {1, 2, 4, 8, 16}, true))
    cv[32] = 0xc8ffffff
    E[213] = C:add(ColorPicker(cv, 32, false)); E[213].same = true
    bv[76] = false
    E[214] = C:add(Checkbox("Grenades", bv, 76))
    cv[33] = 0xffff4700
    E[215] = C:add(ColorPicker(cv, 33, false)); E[215].same = true
    bv[77] = false
    E[216] = C:add(Checkbox("Inaccuracy overlay", bv, 77))
    cv[34] = 0x3c1e1e1e
    E[217] = C:add(ColorPicker(cv, 34, false)); E[217].same = true
    bv[78] = false
    E[218] = C:add(Checkbox("Recoil overlay", bv, 78))
    bv[79] = false
    E[219] = C:add(Checkbox("Crosshair", bv, 79))
    bv[80] = false
    E[220] = C:add(Checkbox("Bomb", bv, 80))
    cv[35] = 0xff96c83c
    E[221] = C:add(ColorPicker(cv, 35, false)); E[221].same = true
    bv[81] = false
    E[222] = C:add(Checkbox("Grenade trajectory", bv, 81))
    cv[36] = 0xb3ff3232
    E[223] = C:add(ColorPicker(cv, 36, false)); E[223].same = true
    E[224] = C:add(Label("Grenade trajectory (hit)"))
    cv[37] = 0xff96c83b
    E[225] = C:add(ColorPicker(cv, 37, false)); E[225].same = true
    bv[82] = false
    E[226] = C:add(Checkbox("Grenade proximity warning", bv, 82))
    bv[83] = false
    E[227] = C:add(Checkbox("Spectators", bv, 83))
    bv[84] = false
    E[228] = C:add(Checkbox("Penetration reticle", bv, 84))
    bv[85] = false
    E[229] = C:add(Checkbox("Hostages", bv, 85))
    cv[38] = 0xc8389ffc
    E[230] = C:add(ColorPicker(cv, 38, false)); E[230].same = true
    iv[64] = 0
    E[231] = C:add(Combo("Feature indicators", {"Force safe point", "Force body aim", "Ping spike", "Double tap", "Duck peek assist", "Freestanding", "On shot anti-aim", "Minimum damage override"}, iv, 64, {1, 2, 4, 8, 16, 32, 64, 256}, true))
    bv[86] = false
    E[232] = C:add(Checkbox("Shared ESP", bv, 86))
    E[233] = C:add(Hotkey(0x1b, 0)); E[233].same = true
    bv[87] = false
    E[234] = C:add(Checkbox("Shared ESP with other team", bv, 87))
    bv[88] = false
    E[235] = C:add(Checkbox("Restrict shared ESP updates", bv, 88))
    bv[89] = false
    E[236] = C:add(Checkbox("Upgrade tablet", bv, 89))
    bv[90] = false
    E[237] = C:add(Checkbox("Danger Zone items", bv, 90))
    bv[91] = false
    E[238] = C:add(Checkbox("Drone gun", bv, 91))
    cv[39] = 0xff96c83c
    E[239] = C:add(ColorPicker(cv, 39, false)); E[239].same = true
    bv[92] = false
    E[240] = C:add(Checkbox("Blackhawk", bv, 92))
    cv[40] = 0xffffe000
    E[241] = C:add(ColorPicker(cv, 40, false)); E[241].same = true
    bv[93] = false
    E[242] = C:add(Checkbox("Drone", bv, 93))
    cv[41] = 0xff96c83c
    E[243] = C:add(ColorPicker(cv, 41, false)); E[243].same = true
    bv[94] = false
    E[244] = C:add(Checkbox("Random case", bv, 94))
    cv[42] = 0xff8f13f0
    E[245] = C:add(ColorPicker(cv, 42, false)); E[245].same = true
    bv[95] = false
    E[246] = C:add(Checkbox("Tool case", bv, 95))
    cv[43] = 0xff00dcff
    E[247] = C:add(ColorPicker(cv, 43, false)); E[247].same = true
    bv[96] = false
    E[248] = C:add(Checkbox("Pistol case", bv, 96))
    cv[44] = 0xff505050
    E[249] = C:add(ColorPicker(cv, 44, false)); E[249].same = true
    bv[97] = false
    E[250] = C:add(Checkbox("Explosive case", bv, 97))
    cv[45] = 0xffff8200
    E[251] = C:add(ColorPicker(cv, 45, false)); E[251].same = true
    bv[98] = false
    E[252] = C:add(Checkbox("Heavy weapon case", bv, 98))
    cv[46] = 0xffff0000
    E[253] = C:add(ColorPicker(cv, 46, false)); E[253].same = true
    bv[99] = false
    E[254] = C:add(Checkbox("Light weapon case", bv, 99))
    cv[47] = 0xff96c83c
    E[255] = C:add(ColorPicker(cv, 47, false)); E[255].same = true
    bv[100] = false
    E[256] = C:add(Checkbox("Dufflebag", bv, 100))
    cv[48] = 0xffc87f3b
    E[257] = C:add(ColorPicker(cv, 48, false)); E[257].same = true
    bv[101] = false
    E[258] = C:add(Checkbox("Jammer", bv, 101))
    cv[49] = 0xff6e0000
    E[259] = C:add(ColorPicker(cv, 49, false)); E[259].same = true
    bv[102] = false
    E[260] = C:add(Checkbox("Ammobox", bv, 102))
    cv[50] = 0xffc87f3b
    E[261] = C:add(ColorPicker(cv, 50, false)); E[261].same = true
    bv[103] = false
    E[262] = C:add(Checkbox("Armor", bv, 103))
    cv[51] = 0xff3b84c8
    E[263] = C:add(ColorPicker(cv, 51, false)); E[263].same = true
    bv[104] = false
    E[264] = C:add(Checkbox("Parachute pack", bv, 104))
    cv[52] = 0xff00dcff
    E[265] = C:add(ColorPicker(cv, 52, false)); E[265].same = true
    bv[105] = false
    E[266] = C:add(Checkbox("Briefcase", bv, 105))
    cv[53] = 0xffc87f3b
    E[267] = C:add(ColorPicker(cv, 53, false)); E[267].same = true
    bv[106] = false
    E[268] = C:add(Checkbox("Tablet upgrade zone", bv, 106))
    cv[54] = 0xffaaf0ff
    E[269] = C:add(ColorPicker(cv, 54, false)); E[269].same = true
    bv[107] = false
    E[270] = C:add(Checkbox("Tablet upgrade drone", bv, 107))
    cv[55] = 0xffaaf0ff
    E[271] = C:add(ColorPicker(cv, 55, false)); E[271].same = true
    bv[108] = false
    E[272] = C:add(Checkbox("Cash stack", bv, 108))
    cv[56] = 0xff00ff00
    E[273] = C:add(ColorPicker(cv, 56, false)); E[273].same = true
    C = child(T, "Effects", 12, 12, 12, 12); E[274] = C
    bv[109] = false
    E[275] = C:add(Checkbox("Remove flashbang effects", bv, 109))
    bv[110] = false
    E[276] = C:add(Checkbox("Remove smoke grenades", bv, 110))
    bv[111] = false
    E[277] = C:add(Checkbox("Remove fog", bv, 111))
    bv[112] = false
    E[278] = C:add(Checkbox("Remove skybox", bv, 112))
    iv[65] = 0
    E[279] = C:add(Combo("Visual recoil adjustment", {"Off", "Remove shake", "Remove all"}, iv, 65, {0, 1, 2}, false))
    iv[66] = 100
    E[280] = C:add(Slider("Transparent walls", 1, 100, iv, 66, "%", 1.0, {}))
    iv[67] = 100
    E[281] = C:add(Slider("Transparent props", 1, 100, iv, 67, "%", 1.0, {}))
    iv[68] = 0
    E[282] = C:add(Combo("Brightness adjustment", {"Off", "Fullbright", "Night mode"}, iv, 68, {0, 1, 2}, false))
    cv[57] = 0xff2b292e
    E[283] = C:add(ColorPicker(cv, 57, false)); E[283].same = true
    bv[113] = false
    E[284] = C:add(Checkbox("Remove scope overlay", bv, 113))
    bv[114] = false
    E[285] = C:add(Checkbox("Instant scope", bv, 114))
    bv[115] = false
    E[286] = C:add(Checkbox("Disable post processing", bv, 115))
    bv[116] = false
    E[287] = C:add(Checkbox("Force third person (alive)", bv, 116))
    E[288] = C:add(Hotkey(0x0, 1)); E[288].same = true
    bv[117] = false
    E[289] = C:add(Checkbox("Force third person (dead)", bv, 117))
    bv[118] = false
    E[290] = C:add(Checkbox("Disable rendering of teammates", bv, 118))
    bv[119] = false
    E[291] = C:add(Checkbox("Disable rendering of ragdolls", bv, 119))
    bv[120] = false
    E[292] = C:add(Checkbox("Bullet tracers", bv, 120))
    cv[58] = 0xff9682ff
    E[293] = C:add(ColorPicker(cv, 58, false)); E[293].same = true
    bv[121] = false
    E[294] = C:add(Checkbox("Bullet impacts", bv, 121))
    iv[69] = 4
    E[295] = C:add(Slider("", 1, 20, iv, 69, "s", 1.0, {}))
    bv[122] = false
    E[296] = C:add(Checkbox("Modulate harmless molotovs", bv, 122))
    cv[59] = 0xff0058ff
    E[297] = C:add(ColorPicker(cv, 59, false)); E[297].same = true
    iv[70] = 65
    E[298] = C:add(Slider("", 0, 100, iv, 70, "%", 1.0, {}))
    T = tabs[5]
    C = child(T, "Miscellaneous", 0, 12, 0, 24); E[300] = C
    iv[71] = 90
    E[301] = C:add(Slider("Override FOV", 1, 135, iv, 71, "°", 1.0, {}))
    iv[72] = 100
    E[302] = C:add(Slider("Override zoom FOV", 0, 100, iv, 72, "%", 1.0, {}))
    bv[123] = false
    E[303] = C:add(Checkbox("Knifebot", bv, 123))
    iv[73] = 3
    E[304] = C:add(Combo("", {"Swing", "Full stab"}, iv, 73, {1, 2}, true))
    bv[124] = false
    E[305] = C:add(Checkbox("Zeusbot", bv, 124))
    bv[125] = false
    E[306] = C:add(Checkbox("Automatic weapons", bv, 125))
    iv[74] = 0
    E[307] = C:add(Slider("", 0, 200, iv, 74, "ms", 1.0, {}))
    bv[126] = false
    E[308] = C:add(Checkbox("Quick switch", bv, 126))
    bv[127] = false
    E[309] = C:add(Checkbox("Reveal competitive ranks", bv, 127))
    bv[128] = false
    E[310] = C:add(Checkbox("Reveal Overwatch players", bv, 128))
    bv[129] = true
    E[311] = C:add(Checkbox("Auto-accept matchmaking", bv, 129))
    bv[130] = false
    E[312] = C:add(Checkbox("Clan tag spammer", bv, 130))
    bv[131] = false
    E[313] = C:add(Checkbox("Log weapon purchases", bv, 131))
    bv[132] = false
    E[314] = C:add(Checkbox("Log damage dealt", bv, 132))
    bv[133] = false
    E[315] = C:add(Checkbox("Automatic grenade release", bv, 133))
    E[316] = C:add(Hotkey(0x1b, 0)); E[316].same = true
    iv[75] = 50
    E[317] = C:add(Slider("Minimum grenade damage", 1, 50, iv, 75, "", 1.0, {}))
    bv[134] = false
    E[318] = C:add(Checkbox("Super toss", bv, 134))
    bv[135] = false
    E[319] = C:add(Checkbox("Ping spike", bv, 135))
    E[320] = C:add(Hotkey(0x0, 1)); E[320].same = true
    iv[76] = 100
    E[321] = C:add(Slider("", 1, 200, iv, 76, "ms", 1.0, {}))
    E[322] = C:add(Label("Free look"))
    E[323] = C:add(Hotkey(0x0, 0)); E[323].same = true
    bv[136] = false
    E[324] = C:add(Checkbox("Persistent kill feed", bv, 136))
    E[325] = C:add(Label("Last second defuse"))
    E[326] = C:add(Hotkey(0x52, 1)); E[326].same = true
    bv[137] = false
    E[327] = C:add(Checkbox("Disable sv_pure", bv, 137))
    bv[138] = false
    E[328] = C:add(Checkbox("Rebuy fix", bv, 138))
    bv[139] = false
    E[329] = C:add(Checkbox("Draw console output", bv, 139))
    E[330] = C:add(Button("Steal player name", false))
    E[331] = C:add(Button("Dump MM wins", false))
    C = child(T, "Movement", 12, 12, 0, 12); E[332] = C
    bv[140] = false
    E[333] = C:add(Checkbox("Standalone quick stop", bv, 140))
    bv[141] = false
    E[334] = C:add(Checkbox("Infinite duck", bv, 141)); E[334].color = 0xbbf0f082
    bv[142] = false
    E[335] = C:add(Checkbox("Easy strafe", bv, 142))
    bv[143] = false
    E[336] = C:add(Checkbox("Bunny hop", bv, 143))
    bv[144] = false
    E[337] = C:add(Checkbox("Air strafe", bv, 144))
    iv[77] = 1
    E[338] = C:add(Combo("Air strafe direction", {"View angles", "Movement keys"}, iv, 77, {1, 2}, true))
    iv[78] = 70
    E[339] = C:add(Slider("Air strafe smoothing", 0, 100, iv, 78, "%", 1.0, {}))
    bv[145] = false
    E[340] = C:add(Checkbox("Avoid collisions", bv, 145))
    bv[146] = false
    E[341] = C:add(Checkbox("Z-Hop", bv, 146))
    E[342] = C:add(Hotkey(0x54, 1)); E[342].same = true
    iv[79] = 175
    E[343] = C:add(Slider("", 100, 300, iv, 79, "", 0.1, {}))
    iv[80] = 200
    E[344] = C:add(Slider("", 100, 500, iv, 80, "", 0.1, {}))
    bv[147] = false
    E[345] = C:add(Checkbox("Pre-speed", bv, 147))
    E[346] = C:add(Hotkey(0x46, 1)); E[346].same = true
    bv[148] = false
    E[347] = C:add(Checkbox("No fall damage", bv, 148))
    cv[60] = 0x8eff
    E[348] = C:add(ColorPicker(cv, 60, false)); E[348].same = true
    iv[81] = 0
    E[349] = C:add(Combo("Air duck", {"Off", "On", "Spam", "Fake", "On land"}, iv, 81, {0, 1, 3, 2, 4}, false))
    bv[149] = false
    E[350] = C:add(Checkbox("Blockbot", bv, 149))
    E[351] = C:add(Hotkey(0x1b, 1)); E[351].same = true
    bv[150] = false
    E[352] = C:add(Checkbox("Jump at edge", bv, 150))
    E[353] = C:add(Hotkey(0x0, 0)); E[353].same = true
    bv[151] = false
    E[354] = C:add(Checkbox("Fast walk", bv, 151))
    C = child(T, "Settings", 12, 12, 12, 12); E[355] = C
    E[356] = C:add(Label("Menu key"))
    E[357] = C:add(Hotkey(0x2d, 2)); E[357].same = true
    E[358] = C:add(Label("Menu color"))
    cv[61] = 0xff9eca2a
    E[359] = C:add(ColorPicker(cv, 61, true)); E[359].same = true
    iv[82] = 0
    E[360] = C:add(Combo("DPI scale", {"100%", "125%", "150%", "175%", "200%"}, iv, 82, {0, 1, 2, 3, 4}, false))
    bv[152] = true
    E[361] = C:add(Checkbox("Anti-untrusted", bv, 152))
    bv[153] = true
    E[362] = C:add(Checkbox("Allow custom game events", bv, 153)); E[362].color = 0xbbf0f082
    bv[154] = false
    E[364] = C:add(Checkbox("Hide from OBS", bv, 154))
    bv[155] = false
    E[365] = C:add(Checkbox("Low FPS warning", bv, 155))
    bv[156] = false
    E[366] = C:add(Checkbox("Lock menu layout", bv, 156))
    bv[157] = false
    E[367] = C:add(Checkbox("Multithreading", bv, 157))
    E[368] = C:add(Button("Reset menu layout", true))
    E[369] = C:add(Button("Unload", false))
    iv[83] = 200
    E[370] = C:add(Slider("sv_maxunlag2", 200, 1000, iv, 83, "ms", 1.0, {}))
    iv[84] = 16
    E[371] = C:add(Slider("sv_maxusrcmdprocessticks2", 4, 62, iv, 84, "", 1.0, {}))
    iv[85] = 30
    E[372] = C:add(Slider("sv_clockcorrection_msecs2", 0, 1000, iv, 85, "ms", 1.0, {}))
    bv[158] = true
    E[373] = C:add(Checkbox("sv_maxusrcmdprocessticks_holdaim", bv, 158))
    bv[159] = true
    E[374] = C:add(Checkbox("Fix viewmodel lag", bv, 159))
    bv[160] = true
    E[375] = C:add(Checkbox("Fix networking", bv, 160))
    bv[161] = true
    E[376] = C:add(Checkbox("Fix animations", bv, 161))
    bv[162] = true
    E[377] = C:add(Checkbox("Faster grenade toss", bv, 162))
    T = tabs[6]
    C = child(T, "Model options", 0, 12, 0, 24); E[379] = C
    C.movable = false
    iv[86] = 2
    E[380] = C:add(Slider("Team", 2, 3, iv, 86, "", 1.0, {}))
    bv[163] = false
    E[381] = C:add(Checkbox("Knife changer", bv, 163))
    iv[87] = 0
    E[382] = C:add(Combo("", {"Bayonet", "Flip", "Gut", "Karambit", "M9 Bayonet", "Tactical", "Butterfly", "Falchion", "Shadow dagger", "Survival bowie", "Ursus", "Navaja", "Stiletto", "Talon", "Classic knife", "Paracord", "Survival", "Nomad", "Skeleton"}, iv, 87, {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18}, false))
    bv[164] = false
    E[383] = C:add(Checkbox("Glove changer", bv, 164))
    iv[88] = 5027
    E[384] = C:add(Combo("", {}, iv, 88, {}, false))
    iv[89] = 0
    E[385] = C:add(Combo("", {}, iv, 89, {}, false))
    bv[165] = false
    E[386] = C:add(Checkbox("Mask changer", bv, 165))
    iv[90] = 0
    E[387] = C:add(Combo("", {"Hoxton", "Doll", "Samurai", "Clown", "Wolf", "Sheep", "Gold bunny", "Anaglyph", "Japanese", "Dallas", "Pumpkin", "Bloody sheep", "Devil", "Boar", "Chains", "Tiki", "Bunny", "Gold sheep", "Zombie", "Chicken", "Gold skull"}, iv, 90, {0, 1, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21}, false))
    bv[166] = false
    E[388] = C:add(Checkbox("Agent changer", bv, 166))
    iv[91] = 0
    E[389] = C:add(Combo("", {}, iv, 91, {}, false))
    iv[92] = 0
    E[390] = C:add(Combo("", {}, iv, 92, {}, false))
    C = child(T, "Weapon skin", 12, 12, 0, 24); E[391] = C
    C.movable = false
    iv[93] = 0
    E[392] = C:add(Slider("Weapon", 0, 1000, iv, 93, "", 1.0, {}))
    bv[167] = false
    E[393] = C:add(Checkbox("Enabled", bv, 167))
    bv[168] = false
    E[394] = C:add(Checkbox("StatTrak", bv, 168))
    iv[94] = 0
    E[395] = C:add(Slider("Quality", 0, 100, iv, 94, "%", 1.0, {}))
    iv[95] = 0
    E[396] = C:add(Slider("Seed", 0, 1000, iv, 95, "", 1.0, {}))
    bv[169] = false
    E[397] = C:add(Checkbox("Filter by weapon", bv, 169))
    iv[96] = 0
    E[398] = C:add(Listbox(158, 322, iv, 96, true))
    T = tabs[7]
    C = child(T, "Players", 0, 12, 0, 24); E[400] = C
    iv[97] = 0
    E[401] = C:add(Listbox(158, 425, iv, 97, false))
    E[402] = C:add(Button("Reset all", false))
    C = child(T, "Adjustments", 12, 12, 0, 24); E[403] = C
    bv[170] = false
    E[404] = C:add(Checkbox("Add to whitelist", bv, 170))
    bv[171] = false
    E[405] = C:add(Checkbox("Allow shared ESP updates", bv, 171))
    bv[172] = false
    E[406] = C:add(Checkbox("Disable visuals", bv, 172))
    bv[173] = false
    E[407] = C:add(Checkbox("High priority", bv, 173))
    bv[174] = false
    E[408] = C:add(Checkbox("Force pitch", bv, 174))
    iv[98] = 0
    E[409] = C:add(Slider("Force pitch value", -90, 90, iv, 98, "°", 1.0, {}))
    bv[175] = false
    E[410] = C:add(Checkbox("Force body yaw", bv, 175))
    iv[99] = 0
    E[411] = C:add(Slider("Force body yaw value", -60, 60, iv, 99, "°", 1.0, {}))
    bv[176] = false
    E[412] = C:add(Checkbox("Correction active", bv, 176))
    iv[100] = 0
    E[413] = C:add(Combo("Override prefer body aim", {"-", "Off", "On", "Force"}, iv, 100, {0, 1, 2, 3}, false))
    iv[101] = 0
    E[414] = C:add(Combo("Override safe point", {"-", "Off", "On"}, iv, 101, {0, 1, 2}, false))
    E[415] = C:add(Button("Apply to all", false))
    T = tabs[8]
    C = child(T, "Presets", 0, 12, 0, 24); E[417] = C
    iv[102] = 0
    E[418] = C:add(Listbox(158, 126, iv, 102, false))
    E[419] = C:add(Hotkey(0x0, 1)); E[419].same = true
    E[420] = C:add(Textbox())
    E[421] = C:add(Button("Load", false))
    E[422] = C:add(Button("Save", false))
    E[423] = C:add(Button("Delete", false))
    E[424] = C:add(Button("Reset", false))
    E[425] = C:add(Button("Import from clipboard", false))
    E[426] = C:add(Button("Export to clipboard", false))
    C = child(T, "Lua", 12, 12, 0, 24); E[427] = C
    bv[177] = true
    E[428] = C:add(Checkbox("Enabled", bv, 177))
    bv[178] = false
    E[429] = C:add(Checkbox("Allow unsafe scripts", bv, 178))
    E[430] = C:add(Button("Reload active scripts", false))
    iv[103] = 0
    E[431] = C:add(Listbox(158, 126, iv, 103, true))
    E[432] = C:add(Label(" "))
    bv[179] = false
    E[433] = C:add(Checkbox("Load on startup", bv, 179))
    E[434] = C:add(Button("Load script", false))
    E[435] = C:add(Button("Unload script", false))
    E[15].deps = {E[17]}
    E[22].deps = {E[23]}
    E[27].deps = {E[29]}
    E[30].deps = {E[32], E[33], E[34], E[35]}
    E[45].deps = {E[47], E[48], E[49]}
    E[115].deps = {E[116]}
    E[222].deps = {E[224], E[225]}
    E[232].deps = {E[234], E[235]}
    E[294].deps = {E[295]}
    E[296].deps = {E[298]}
    E[303].deps = {E[304]}
    E[306].deps = {E[307]}
    E[315].deps = {E[317]}
    E[319].deps = {E[321]}
    E[381].deps = {E[382]}
    E[383].deps = {E[384], E[385]}
    E[386].deps = {E[387]}
    E[408].deps = {E[409]}
    E[410].deps = {E[411]}
    E[12].visible = false
    E[17].visible = false
    E[22].visible = false
    E[23].visible = false
    E[29].visible = false
    E[32].visible = false
    E[33].visible = false
    E[34].visible = false
    E[35].visible = false
    E[47].visible = false
    E[48].visible = false
    E[49].visible = false
    E[53].visible = false
    E[61].visible = false
    E[64].visible = false
    E[65].visible = false
    E[66].visible = false
    E[68].visible = false
    E[69].visible = false
    E[109].visible = false
    E[116].visible = false
    E[126].visible = false
    E[163].visible = false
    E[164].visible = false
    E[224].visible = false
    E[225].visible = false
    E[234].visible = false
    E[235].visible = false
    E[283].visible = false
    E[295].visible = false
    E[298].visible = false
    E[304].visible = false
    E[307].visible = false
    E[317].visible = false
    E[321].visible = false
    E[338].visible = false
    E[339].visible = false
    E[340].visible = false
    E[341].visible = false
    E[342].visible = false
    E[343].visible = false
    E[344].visible = false
    E[345].visible = false
    E[346].visible = false
    E[362].visible = false
    E[367].visible = false
    E[370].visible = false
    E[371].visible = false
    E[372].visible = false
    E[373].visible = false
    E[374].visible = false
    E[375].visible = false
    E[376].visible = false
    E[377].visible = false
    E[380].visible = false
    E[382].visible = false
    E[384].visible = false
    E[385].visible = false
    E[387].visible = false
    E[389].visible = false
    E[390].visible = false
    E[392].visible = false
    E[409].visible = false
    E[411].visible = false
    E[419].visible = false
    E[434].visible = false
    E[435].visible = false
end

-- rules ---------------------------------------------------------------------------------------------------------
local function cbv(i) return E[i]:get() end
local function cov(i) return E[i]:value() end
local function vis(i, v) E[i]:setVisible(v) end
local function on(i, f) local c = E[i].calls; c[#c + 1] = function() f() end end

local weaponBlob, curWeapon = {}, 0
local function weaponVars()
    local r = {}
    for _, e in ipairs(E[5].items) do
        local mt = getmetatable(e)
        if mt == Checkbox or mt == Combo or mt == Slider or mt == Hotkey or mt == ColorPicker then r[#r + 1] = e end
    end
    return r
end
local function saveWeaponGroup()
    local b = {}
    for i, e in ipairs(weaponVars()) do
        if e.store then b[i] = e.store[e.idx] else b[i] = { e.vk, e.mode } end
    end
    return b
end
local function loadWeaponGroup(b)
    if type(b) ~= "table" then return false end
    for i, e in ipairs(weaponVars()) do
        local v = b[i] or b[tostring(i)]
        if v ~= nil then
            if e.store then e.store[e.idx] = v; if e.fromColour then e:fromColour() end
            elseif type(v) == "table" then e:setKey(v[1]); e.mode = v[2] end
        end
    end
    for _, e in ipairs(E[5].items) do
        if getmetatable(e) == Checkbox then e:applyDeps() end
        e:fire()
    end
    return true
end
local function weaponContext(weapon, item)
    if item == 0 then
        local b = (weapon == curWeapon) and saveWeaponGroup() or weaponBlob[weapon]
        if not b then return end
        local ok, str = pcall(function() return json.stringify({ gsweapon = 1, vars = b }) end)
        if ok then
            local ok2 = pcall(function() setclipboard(str) end)
            if not ok2 then pcall(function() notify("Weapon config", str, 6, false) end) end
        end
    else
        Sink.begin(GS, "", { on_change = function(t)
            local ok, d = pcall(function() return json.parse(t) end)
            if ok and type(d) == "table" and d.gsweapon then
                weaponBlob[weapon] = d.vars
                if weapon == curWeapon then loadWeaponGroup(d.vars) end
                Sink.finish(GS)
            end
        end })
    end
end

local function applyRules()
    do
        local ws = E[4]
        curWeapon = ws:value()
        ws.calls[#ws.calls + 1] = function()
            local nw = ws:value()
            if nw == curWeapon or nw < 0 or nw >= 12 then return end
            weaponBlob[curWeapon] = saveWeaponGroup()
            if weaponBlob[nw] then loadWeaponGroup(weaponBlob[nw]) end
            curWeapon = nw
        end
        GS._weaponContext = weaponContext
    end
    local init = {}
    local function rule(src, f) for _, s in ipairs(src) do on(s, f) end; init[#init + 1] = f end
    local function material2(i) local v = cov(i); return v == 2 or v == 3 or v == 4 or v == 5 end
    -- RAGE
    rule({ 9 }, function()
        local v = cov(9)
        local b = (bit32.band(v, 2) ~= 0) and (bit32.band(v, 0xe) ~= 2)
        if not b then E[22]:set(false) end
        vis(22, b)
    end)
    rule({ 10 }, function() vis(12, cov(10) ~= 0) end)
    -- ANTI-AIM
    rule({ 60 }, function() local v = cov(60); if v <= 6 then vis(61, v == 6) end end)
    rule({ 63 }, function()
        local v = cov(63)
        if v >= 6 then return end
        if v == 0 then vis(64, false) else E[64].store, E[64].idx = yawOffset, v; vis(64, true) end
        vis(65, v ~= 0)
        vis(66, v ~= 0 and cov(65) ~= 0)
    end)
    rule({ 65 }, function() local v = cov(65); if v < 5 then vis(66, v ~= 0 and cov(63) ~= 0) end end)
    rule({ 67 }, function()
        local v = cov(67)
        if v >= 4 then return end
        vis(69, v ~= 0)
        if v ~= 0 and v ~= 1 then E[68].store, E[68].idx = bodyYawOffset, v; vis(68, true) else vis(68, false) end
    end)
    -- LEGIT
    rule({ 125 }, function() vis(126, cov(125) ~= 0) end)
    rule({ 114 }, function()
        local v = E[114]:get()
        if v ~= 0 then E[118]:set(false) end
        E[118].editable = v == 0
    end)
    -- VISUALS
    rule({ 161 }, function() vis(163, cbv(161)); vis(164, cbv(161)) end)
    local function model(cbs, combo, col, extra)
        rule(cbs, function()
            local any = false
            for _, c in ipairs(cbs) do any = any or cbv(c) end
            vis(combo, any); vis(col, any and material2(combo)); if extra >= 0 then vis(extra, any) end
        end)
        on(combo, function()
            local any = false
            for _, c in ipairs(cbs) do any = any or cbv(c) end
            vis(col, any and material2(combo))
        end)
    end
    model({ 166, 168 }, 170, 171, -1); model({ 172, 174 }, 176, 177, -1); model({ 178 }, 180, 181, -1); model({ 183 }, 185, 186, -1)
    model({ 187 }, 189, 190, 191); model({ 193 }, 195, 196, -1); model({ 197 }, 199, 200, -1); model({ 201 }, 203, 204, -1)
    rule({ 237 }, function() for i = 238, 273 do vis(i, cbv(237)) end end)
    rule({ 282 }, function() vis(283, cov(282) == 2) end)
    -- MISC
    local function zhop() local b = E[341].visible and cbv(341); vis(343, b); vis(344, b) end
    rule({ 337 }, function()
        local v = cbv(337)
        for _, i in ipairs({ 338, 339, 341, 342, 345, 346 }) do vis(i, v) end
        zhop(); vis(340, v)
    end)
    on(341, zhop)
    rule({ 366 }, function() layoutLocked = cbv(366) end)
    -- PLAYERS (no game: empty player list -> everything disabled)
    for _, c in ipairs({ 400, 403 }) do for _, e in ipairs(E[c].items) do e.editable = #E[401].items > 0 end end
    for _, e in pairs(E) do if getmetatable(e) == Checkbox then e:applyDeps() end end
    for _, f in ipairs(init) do f() end
end

-------------------------------------------------------------------------------
-- build / DPI / layout reset
-------------------------------------------------------------------------------
local function applyDpi(step)
    if step < 0 or step > 4 then step = 0 end
    dpiStep, dpi = step, DPI_TABLE[step + 1]
    init_fonts()
    menu.minW, menu.sw = S(WW), S(WW)
    menu.minH, menu.sh = S(WH), S(WH)
    local ty = 20
    for _, t in ipairs(menu.tabs) do t:HandleDPI(); t.x = t.lp + 6; t.y = ty; ty = ty + t.h end
    menu:relayout()
end
local hotkeys = {}
local function buildMenu()
    menu = new_menu()
    for i = 1, 8 do menu.tabs[i] = new_tab(i, 6, 20 + 64 * (i - 1)) end
    init_fonts()
    buildMenuData()
    buildExtras()
    Pen.build()
    applyRules()
    E[376].visible = true -- "Fix animations": hidden by the builder, shown in the real menu
    GS._resetLayout = function()
        for _, t in ipairs(menu.tabs) do for _, c in ipairs(t.children) do c:resetLayout() end end
        menu:relayout()
    end
    applyDpi(0)
    on(360, function() applyDpi(cov(360)) end)
    if cov(360) ~= 0 then applyDpi(cov(360)) end
    for _, e in pairs(E) do if getmetatable(e) == Hotkey then hotkeys[#hotkeys + 1] = e end end
    E[357]:setKey(VK_OF[CFG.TOGGLE_KEY] or 45)
    GS.menu, GS.E = menu, E
end

-------------------------------------------------------------------------------
-- public API
-------------------------------------------------------------------------------
local function find_child(tab, group)
    for ti, t in ipairs(menu.tabs) do
        if t.name:lower() == tostring(tab):lower() then
            for _, c in ipairs(t.children) do if c.title:lower() == tostring(group):lower() then return c end end
        end
    end
end
-- find element by tab / groupbox / label. Elements without a label (hotkeys, colour pickers) follow
-- the element they belong to: use `nth` (1 = the labelled element itself, 2 = the next same-line item ...)
function GS.find(tab, group, label, nth)
    local c = find_child(tab, group)
    if not c then return nil end
    for i, e in ipairs(c.items) do
        local text = e.label or e.text
        if text == label then return c.items[i + ((nth or 1) - 1)] end
    end
end
function GS.get(tab, group, label, nth)
    local e = GS.find(tab, group, label, nth)
    if not e then return nil end
    local mt = getmetatable(e)
    if mt == Checkbox then return e:get() end
    if mt == Combo then return e:value() end
    if mt == Slider then local v = e:get(); return e.step ~= 1 and v * e.step or v end
    if mt == Hotkey then return e:active() end
    if mt == ColorPicker then local c = e:value(); return CR(c), CG(c), CB(c), CA(c) end
    if mt == Textbox then return e.text end
    return nil
end
function GS.set(tab, group, label, value, nth)
    local e = GS.find(tab, group, label, nth)
    if not e then return false end
    local mt = getmetatable(e)
    if mt == Checkbox then e:set(value) elseif mt == Combo or mt == Slider then e.store[e.idx] = value; e:fire()
    elseif mt == ColorPicker then e:set(value) end
    return true
end
function GS.on(tab, group, label, fn, nth)
    local e = GS.find(tab, group, label, nth)
    if e then e.calls[#e.calls + 1] = fn end
    return e
end
function GS.hotkey_active(el) return el and el:active() or false end
function GS.open() if not menu.isOpen or menu.fade == 1 then menu:toggle() end end
function GS.close() if menu.isOpen and menu.fade ~= 1 then menu:toggle() end end
function GS.toggle() menu:toggle() end
function GS.is_open() return menu.isOpen end

function GS.save()
    if not (database and json) then return end
    local out = { v = {}, hk = {}, we = {}, x = menu.px, y = menu.py, hud = { kb = hud.kb, sp = hud.sp, wm = { x = hud.wm.x, y = hud.wm.y } } }
    for i, e in pairs(E) do
        local mt = getmetatable(e)
        if e.store and (mt == Checkbox or mt == Combo or mt == Slider or mt == ColorPicker) then out.v[tostring(i)] = e.store[e.idx]
        elseif mt == Hotkey then out.hk[tostring(i)] = { e.vk, e.mode } end
    end
    for t, v in pairs(GS.weaponEnabled) do out.we[tostring(t)] = v end
    pcall(function() database.write(CFG.SAVE_KEY, json.stringify(out)); database.flush() end)
end
function GS.load()
    if not (database and json) then return end
    local ok, raw = pcall(function() return database.read(CFG.SAVE_KEY) end)
    if not ok or not raw then return end
    local ok2, d = pcall(function() return type(raw) == "string" and json.parse(raw) or raw end)
    if not ok2 or type(d) ~= "table" then return end
    for k, v in pairs(d.v or {}) do
        local e = E[tonumber(k)]
        if e and e.store then
            e.store[e.idx] = v
            if e.fromColour then e:fromColour(); e:apply() end
        end
    end
    for k, v in pairs(d.hk or {}) do
        local e = E[tonumber(k)]
        if e and e.setKey then e:setKey(v[1]); e.mode = v[2] end
    end
    for k, v in pairs(d.we or {}) do GS.weaponEnabled[tonumber(k)] = v end
    do local v = iv[0]; if v ~= 8 and v ~= 9 and v ~= 11 then iv[0] = 8 end end
    for _, e in pairs(E) do if getmetatable(e) == Checkbox then e:applyDeps() end end
    for _, e in pairs(E) do if e.store then e:fire() end end
    if d.x then menu.px, menu.py = d.x, d.y end
    if d.hud then
        if d.hud.kb then hud.kb.x, hud.kb.y = d.hud.kb.x, d.hud.kb.y end
        if d.hud.sp then hud.sp.x, hud.sp.y = d.hud.sp.x, d.hud.sp.y end
        if d.hud.wm then hud.wm.x, hud.wm.y = d.hud.wm.x, d.hud.wm.y end
    end
end


-------------------------------------------------------------------------------
-- HUD: watermark, hotkey list, spectator list (own drawing layer, redrawn only on change)
-------------------------------------------------------------------------------
hud = { kb = { x = 12, y = 300 }, sp = { x = 12, y = 380 }, wm = {}, captured = false, drag = nil, sig = "", prevL = false,
    frames = 0, t0 = now(), fps = 60, statT = -10, st = {}, rect = {}, anyDrawn = false }
GS.hud = hud
GS.spectators = nil   -- list of names, or a function returning one
GS.stats = {}         -- optional overrides: ping, kdr, tickrate, map, enemies, ip, user, duck
function GS.set_spectators(list) GS.spectators = list end

local function refresh_stats()
    local t = now()
    hud.frames = hud.frames + 1
    if t - hud.t0 >= 0.5 then hud.fps = floor(hud.frames / (t - hud.t0) + 0.5); hud.frames = 0; hud.t0 = t end
    if t - hud.statT < 1 then return end
    hud.statT = t
    local st = hud.st
    pcall(function()
        local Players = game:GetService("Players")
        local lp = Players.LocalPlayer
        st.user = lp and lp.Name or "unknown"
        st.enemies = max(#Players:GetPlayers() - 1, 0)
        st.ip = (game.JobId ~= "" and game.JobId:sub(1, 8)) or "local"
        local ls = lp and lp:FindFirstChild("leaderstats")
        local k, d = ls and ls:FindFirstChild("Kills"), ls and ls:FindFirstChild("Deaths")
        local kills, deaths = k and k.Value or 0, d and d.Value or 0
        st.kdr = deaths > 0 and (kills / deaths) or kills
    end)
    pcall(function() st.ping = floor(game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5) end)
    pcall(function() st.tick = floor(workspace:GetRealPhysicsFPS() + 0.5) end)
    pcall(function() st.map = game.Name end)
    pcall(function() local en = entity.get_enemies(); if en then st.enemies = #en end end)
    pcall(function() local lp = entity.get_local_player(); local an = lp and entity.get_anim_state(lp); if an and an.duck_amount then st.duck = an.duck_amount end end)
end
local function stat(name, default)
    local v = GS.stats[name]
    if v == nil then v = hud.st[name] end
    if v == nil then v = default end
    return v
end
local function fmt_kdr(v) local r = floor(v * 10 + 0.5) / 10; return (r == floor(r)) and tostring(floor(r)) or string.format("%.1f", r) end

-- clock string that works even when os.date doesn't exist in the sandbox
local function time_str(with_seconds)
    -- optional override: gs.stats.time = function(with_seconds) return "16:16:30" end
    if type(GS.stats.time) == "function" then
        local ok0, v0 = pcall(GS.stats.time, with_seconds)
        if ok0 and type(v0) == "string" then return v0 end
    end
    local ok, v = pcall(function() return os.date(with_seconds and "%H:%M:%S" or "%H:%M") end)
    if ok and type(v) == "string" then return v end
    ok, v = pcall(function() return DateTime.now():FormatLocalTime(with_seconds and "HH:mm:ss" or "HH:mm", "en-us") end)
    if ok and type(v) == "string" then return v end
    local t = 0
    pcall(function() t = (os.time and os.time()) or (tick and tick()) or 0 end)
    t = floor(t)
    local h, m, sec = floor(t / 3600) % 24, floor(t / 60) % 60, t % 60
    if with_seconds then return string.format("%02d:%02d:%02d", h, m, sec) end
    return string.format("%02d:%02d", h, m)
end

local function watermark_text()
    local mask = E[442]:value()
    local function has(b) return bit32.band(mask, b) ~= 0 end
    local p = { "gamesense" }
    if has(1) then p[#p + 1] = hud.fps .. " fps" end
    if has(2) then p[#p + 1] = stat("ping", 0) .. "ms" end
    if has(4) then p[#p + 1] = fmt_kdr(stat("kdr", 0)) .. " kdr" end
    if has(8) and not has(1024) then p[#p + 1] = time_str(false) end
    if has(16) then p[#p + 1] = tostring(stat("map", "unknown")) end
    if has(32) then p[#p + 1] = "delay: " .. stat("tick", 64) end
    if has(64) then p[#p + 1] = "duck: " .. string.format("%.2f", stat("duck", 0)) end
    if has(128) then p[#p + 1] = stat("enemies", 0) .. " enemies" end
    if has(256) then p[#p + 1] = tostring(stat("ip", "local")) end
    if has(512) then p[#p + 1] = tostring(stat("user", "unknown")) end
    if has(1024) then p[#p + 1] = time_str(true) end
    return table.concat(p, " | ")
end

-- every bound, active, non-"always on" hotkey in the menu, named after the feature it belongs to
local function keybind_rows()
    local rows = {}
    local lists = {}
    for _, t in ipairs(menu.tabs) do
        for _, c in ipairs(t.children) do if c ~= Pen.right then lists[#lists + 1] = c.items end end
    end
    for _, sc in ipairs(Pen.secs or {}) do if sc.items then lists[#lists + 1] = sc.items end end
    for _, items in ipairs(lists) do
        local owner
        for _, e in ipairs(items) do
            if not e.same then owner = e end
            if getmetatable(e) == Hotkey and e ~= E[357] and e.same and owner and e.vk ~= 0 and e.mode ~= 0 then
                local name = owner.label or owner.text
                local ok = name and name ~= "" and e.visible
                if ok and getmetatable(owner) == Checkbox and not owner:get() then ok = false end
                if ok and e:active() then
                    rows[#rows + 1] = name .. " " .. (e.mode == 2 and CFG.KEYBIND_LABELS.toggle or CFG.KEYBIND_LABELS.hold)
                end
            end
        end
    end
    return rows
end
-- best-effort spectator detection (Penablox has no API for it): players carrying an attribute / value object whose
-- name mentions spectating and whose value points at the local player. Override with gs.set_spectators(...)
local function scan_spectators()
    local list = {}
    pcall(function()
        local Players = game:GetService("Players")
        local lp = Players.LocalPlayer
        if not lp then return end
        local function refers(v)
            local tv = tname(v)
            if tv == "Instance" then return v == lp or v == lp.Character end
            if tv == "string" then return v == lp.Name or v == lp.DisplayName or v == tostring(lp.UserId) end
            if tv == "number" then return v == lp.UserId end
            return false
        end
        local function hinted(n) n = tostring(n):lower(); return n:find("spect", 1, true) or n:find("observ", 1, true) or n:find("watch", 1, true) end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= lp then
                local hit = false
                for _, holder in ipairs({ p, p.Character }) do
                    if holder then
                        pcall(function()
                            for k, v in pairs(holder:GetAttributes()) do if hinted(k) and refers(v) then hit = true end end
                        end)
                        pcall(function()
                            for _, ch in ipairs(holder:GetChildren()) do
                                if hinted(ch.Name) then
                                    local okv, val = pcall(function() return ch.Value end)
                                    if okv and refers(val) then hit = true end
                                end
                            end
                        end)
                    end
                end
                if hit then list[#list + 1] = (p.DisplayName ~= "" and p.DisplayName) or p.Name end
            end
        end
    end)
    return list
end
local function spectator_rows()
    local l = GS.spectators
    if type(l) == "function" then local ok, r = pcall(l); l = ok and r or nil end
    if type(l) == "table" then return l end
    local t = now()
    if t - (hud.specT or -10) >= 1 then hud.specT = t; hud.specList = scan_spectators() end
    return hud.specList or {}
end

local function hudText(x, y, str, col)
    HudCanvas.put(str, x, y + CFG.HUD_TEXT_DY, col, fNormal.size, fNormal.face)
end
local function hudRainbow(x, y, w)
    local half = floor(w / 2)
    HudCanvas.gradH(x, y, half, 2, rgb(55, 177, 218), rgb(204, 70, 205))
    HudCanvas.gradH(x + half, y, w - half, 2, rgb(204, 70, 205), rgb(204, 227, 53))
    HudCanvas.rect(x, y + 1, w, 1, 0x77000000)
end
-- small list window (hotkey list / spectators): thin frame, black header with rainbow line, dark rows
local function window_layout(title, rows)
    local tw = fNormal:width(title)
    for _, r in ipairs(rows) do tw = max(tw, fNormal:width(r)) end
    local rowH, hdr = fNormal.height, fNormal.height + 2
    local w = tw + 16 + 6
    local h = 3 + hdr + (#rows > 0 and (#rows * rowH + 2) or 0) + 3
    return w, h, hdr, rowH
end
local function draw_window(x, y, w, h, hdr, rowH, title, rows)
    local cv = HudCanvas
    cv.outline(x, y, w, h, 0xff000000); cv.outline(x + 1, y + 1, w - 2, h - 2, gray(0x3c)); cv.outline(x + 2, y + 2, w - 4, h - 4, gray(0x28))
    cv.rect(x + 3, y + 3, w - 6, hdr, 0xff000000)
    hudRainbow(x + 4, y + 3, w - 8)
    hudText(x + floor((w - fNormal:width(title)) / 2), y + 3 + 2, title, gray(0xcd))
    if #rows > 0 then
        cv.rect(x + 3, y + 3 + hdr, w - 6, #rows * rowH + 2, gray(0x1b))
        for i, r in ipairs(rows) do
            hudText(x + floor((w - fNormal:width(r)) / 2), y + 3 + hdr + 1 + (i - 1) * rowH, r, gray(0xcd))
        end
    end
end
local function wm_layout(text, sw)
    local tw = fNormal:width(text)
    local w, h = tw + 20, 29
    return hud.wm.x or (sw - w - CFG.WM_MARGIN), hud.wm.y or CFG.WM_MARGIN, w, h
end
local function draw_watermark(x, y, w, h, text, col)
    local cv = HudCanvas
    cv.outline(x, y, w, h, 0xff000000); cv.outline(x + 1, y + 1, w - 2, h - 2, gray(0x3c))
    cv.rect(x + 2, y + 2, w - 4, h - 4, gray(0x28)); cv.outline(x + 4, y + 4, w - 8, h - 8, gray(0x3c))
    cv.rect(x + 5, y + 5, w - 10, h - 10, 0xff000000)
    hudRainbow(x + 6, y + 6, w - 12)
    hudText(x + 10, y + 9 + CFG.WM_TEXT_DY, text, col)
end
function GS.reset_hud()
    hud.kb.x, hud.kb.y, hud.sp.x, hud.sp.y = 12, 300, 12, 380
    hud.wm.x, hud.wm.y = nil, nil
    hud.sig = ""
end

local function hud_step(mx, my, l)
    refresh_stats()
    local sw, sh = render.screen_size()
    local open = menu.isOpen
    local wm_on = E[440]:get()
    local kb_on, sp_on = E[443]:get(), E[227]:get()
    local kb_rows = kb_on and Pen.keybind_rows() or {}
    if kb_on and CFG.KEYBIND_INCLUDE_MENU then for _, r in ipairs(keybind_rows()) do kb_rows[#kb_rows + 1] = r end end
    local sp_rows = sp_on and spectator_rows() or {}

    -- windows, bottom to top: watermark, keybinds, spectators
    local wins = {}
    local wm_text = wm_on and watermark_text() or ""
    if wm_on then
        local x, y, w, h = wm_layout(wm_text, sw)
        wins[#wins + 1] = { id = "wm", x = x, y = y, w = w, h = h, store = hud.wm }
    end
    if kb_on and (#kb_rows > 0 or open) then
        local w, h, hdr, rh = window_layout("keybinds", kb_rows)
        wins[#wins + 1] = { id = "kb", x = hud.kb.x, y = hud.kb.y, w = w, h = h, hdr = hdr, rh = rh, title = "keybinds", rows = kb_rows, store = hud.kb }
    end
    if sp_on and (#sp_rows > 0 or open) then
        local w, h, hdr, rh = window_layout("spectators", sp_rows)
        wins[#wins + 1] = { id = "sp", x = hud.sp.x, y = hud.sp.y, w = w, h = h, hdr = hdr, rh = rh, title = "spectators", rows = sp_rows, store = hud.sp }
    end

    -- dragging: grab any HUD window while the menu is open (they sit above the menu)
    hud.captured = false
    if l and not hud.prevL and open then
        for i = #wins, 1, -1 do
            local w = wins[i]
            if mx >= w.x and mx <= w.x + w.w and my >= w.y and my <= w.y + w.h then
                hud.drag = { id = w.id, dx = mx - w.x, dy = my - w.y }
                hud.captured = true
                break
            end
        end
    end
    if not l then hud.drag = nil end
    if hud.drag then
        for _, w in ipairs(wins) do
            if w.id == hud.drag.id then
                w.x = clamp(mx - hud.drag.dx, 0, max(sw - w.w, 0))
                w.y = clamp(my - hud.drag.dy, 0, max(sh - w.h, 0))
                w.store.x, w.store.y = w.x, w.y
            end
        end
    end
    hud.prevL = l

    local parts = { wm_text, E[441]:value(), sw, sh, accent.r, accent.g, accent.b }
    for _, w in ipairs(wins) do
        parts[#parts + 1] = w.id .. w.x .. "," .. w.y .. "," .. w.w .. (w.rows and table.concat(w.rows, "\1") or "")
    end
    local sig = table.concat(parts, "|")
    if sig == hud.sig then return end
    hud.sig = sig
    HudCanvas.begin_frame(1)
    for _, w in ipairs(wins) do
        if w.id == "wm" then draw_watermark(w.x, w.y, w.w, w.h, wm_text, E[441]:value())
        else draw_window(w.x, w.y, w.w, w.h, w.hdr, w.rh, w.title, w.rows) end
    end
    HudCanvas.end_frame()
end

-------------------------------------------------------------------------------
-- main loop
-------------------------------------------------------------------------------
local prevBtn = { false, false, false }
local polledDown = false
local started = false
local lastMX, lastMY = -1, -1
local settle = 0   -- extra frames to render after the last change
local hiddenDrawn = true
local function frame()
    Sink.update()
    local keys, wheel = Input.keys, Input.wheel
    Input.keys, Input.wheel = {}, 0
    local mkey = E[357]
    local dirty = (#keys > 0) or wheel ~= 0
    -- polling fallback for the menu key
    do
        local name = NAME_OF_VK[mkey.vk]
        if name and mkey.vk ~= 0 and not mkey.waiting then
            local down = vk_down(mkey.vk)
            if down and not polledDown then
                local queued = false
                for _, ev in ipairs(keys) do if ev.down and ev.vk == mkey.vk then queued = true end end
                if not queued then keys[#keys + 1] = { name = name, vk = mkey.vk, down = true }; dirty = true end
            end
            polledDown = down
        end
    end
    for _, ev in ipairs(keys) do
        if ev.down then
            if ev.name then
                local typing = Sink.owner ~= nil or (focused ~= nil and focused:WantsFocus() and not focused.dragging and getmetatable(focused) ~= Slider)
                if ev.vk and mkey.vk ~= 0 and ev.vk == mkey.vk and not typing then menu:toggle()
                elseif menu.isOpen then menu:handle({ t = "key", vk = ev.vk, name = ev.name }) end
            elseif ev.mouse == 4 and menu.isOpen then menu:handle({ t = "md" })
            end
        end
    end
    for _, h in ipairs(hotkeys) do if h.vk ~= 0 and h.mode ~= 0 then h:poll() end end
    Pen.tick()
    do
        local hmx, hmy = input.get_mouse_position()
        hud.captured = false
        local ok, err = pcall(hud_step, hmx, hmy, input.is_mouse_down(1) and true or false)
        if not ok and not GS._hudErr then
            GS._hudErr = true
            warn("[gamesense] HUD error (menu unaffected): " .. tostring(err))
        end
    end

    local active = menu.isOpen or menu.fade ~= 0
    if not active then
        prevBtn[1] = input.is_mouse_down(1) and true or false
        prevBtn[2] = input.is_mouse_down(2) and true or false
        if not hiddenDrawn then Canvas.clear(); TabIcons.hide_all(); hiddenDrawn = true end
        return
    end

    local mx, my = input.get_mouse_position()
    local moved = mx ~= lastMX or my ~= lastMY
    lastMX, lastMY = mx, my
    if moved then dirty = true; menu:handle({ t = "mm", x = mx, y = my }) end
    local l, r = input.is_mouse_down(1) and true or false, input.is_mouse_down(2) and true or false
    if l and not prevBtn[1] then if not hud.captured then menu:handle({ t = "ld", x = mx, y = my }) end; dirty = true
    elseif not l and prevBtn[1] then menu:handle({ t = "lu", x = mx, y = my }); dirty = true end
    if r and not prevBtn[2] then menu:handle({ t = "rd", x = mx, y = my }); dirty = true
    elseif not r and prevBtn[2] then menu:handle({ t = "ru", x = mx, y = my }); dirty = true end
    prevBtn[1], prevBtn[2] = l, r
    if wheel ~= 0 then menu:handle({ t = "wheel", x = mx, y = my, delta = wheel, ctrl = ctrl_down() }) end

    -- nothing changed -> leave the existing drawings untouched (this is what keeps it smooth)
    if dirty or menu.fade ~= 0 or Sink.owner ~= nil then settle = 2
    elseif settle > 0 then settle = settle - 1
    else return end
    Canvas.begin_frame(1)
    TabIcons.begin()
    menu:render()
    Canvas.end_frame()
    TabIcons.finish()
    hiddenDrawn = false
end

function GS.start()
    if started then return GS end
    started = true
    assert(Drawing and Drawing.new, "gamesense menu needs the Drawing API")
    GS._tabIcons = GS._tabIcons
    install_input()
    Sink.init()
    buildMenu()
    local sw, sh = render.screen_size()
    menu.px, menu.py = max(0, floor((sw - menu.sw) / 2)), max(0, floor((sh - menu.sh) / 2))
    GS.load()
    if not CFG.START_OPEN then menu.isOpen = false end
    if menu.isOpen then pcall(function() input.set_cursor_unlocked(true) end) end
    client.set_event_callback("paint", function(dt)
        local ok, err = pcall(frame)
        if not ok then warn("[gamesense] frame error: " .. tostring(err)) end
    end)
    client.set_event_callback("shutdown", function() GS.unload() end)
    return GS
end
function GS.unload()
    pcall(GS.save)
    Sink.finish()
    pcall(function() if Sink.gui then Sink.gui:Destroy() end end)
    pcall(function() input.set_cursor_unlocked(false) end)
    Canvas.destroy()
    HudCanvas.destroy()
    TabIcons.destroy()
end

if not GS_NO_AUTOSTART then
    GS.start()
    print("[gamesense] menu ready - press " .. CFG.TOGGLE_KEY .. " (rebind in MISC > Settings > Menu key)")
end

return GS
