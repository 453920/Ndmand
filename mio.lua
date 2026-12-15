--[[
    ZIO ClickGUI  --  Lua port for the penablox Lua API
    ---------------------------------------------------------------------------
    1:1 port of the Open-Zio (Mio recreation) Fabric client ClickGUI:
      * category panels (drag by header, right-click header to collapse, scroll)
      * module rows (left click = toggle, right click = open settings, bind row)
      * Boolean / Number (slider + right-click typed input) / Enum (cycle +
        expandable list) / Color (HSB picker, alpha, rainbow, sync) / String /
        Sound selector / Set selector setting components
      * Ctrl+F search with auto-complete, Tab complete, Enter to jump + flash
      * tooltips, hover/click sounds, open/close fade, scroll fades, snow
      * the "UI" module with every original setting (Style, AnimSpeed, Scale,
        Descriptions, Elements, Sounds, Text, Colors ...)

    This is a CUSTOM gui: everything is drawn with Drawing.new() primitives
    (no menu.new_tab / ui.* usage).  Text input uses a hidden TextBox when
    available and a key-mapping fallback otherwise.

    Quick start (see the DEMO section at the bottom of this file):

        local m = ZIO.module("Combat", "Example", "Does a thing.")
        m:bool("Enabled thing", true)
        m:number("Range", 4.5, 1, 8, { unit = "m" })
        m:enum("Mode", { "Smooth", "Snap" }, "Smooth")
        m:color("Tint", { r = 255, g = 80, b = 80, a = 255 })
        m:string("Label", "hello")
        m.onEnable = function() print("on") end
        ZIO.start()      -- builds the gui + loads config; toggle with RightShift
]]

local ZIO = {}
ZIO.VERSION = "1.0.0"

-------------------------------------------------------------------------------
-- CONFIG (tweak these, not the code)
-------------------------------------------------------------------------------
local CFG = {
    TOGGLE_KEY      = "P",          -- default key of the UI module (Enum.KeyCode name, e.g. "P", "Insert", "RightShift")
    MAX_AUTO_UNIT   = 2,            -- px per "gui unit" is auto-fit, capped here
    FONT            = 2,            -- Drawing.Fonts.Plex (pixel-ish, closest to MC font)
    FONT_K          = 1.0,          -- text size multiplier (9 gui units * unit * K)
    Z_BASE          = 20000,        -- ZIndex base for every drawing we create
    TOOLTIP_ALPHA   = 140,          -- original is 80 over a blurred backdrop; no blur here
    SNOW            = "auto",       -- "auto" (Dec-Feb like the original) | true | false
    GRAD_OPACITY    = true,         -- Gradient.Transparency1/2 use 1 = opaque (Drawing convention).
                                    -- set false if your build treats them like Roblox (0 = opaque)
    GRAD_ANGLE_V    = 90,           -- Gradient.Angle for top->bottom
    GRAD_ANGLE_H    = 0,            -- Gradient.Angle for left->right
    SAVE_KEY        = "zio_clickgui",
    -- BuiltinSound name -> sounds.play() id / preset name. Replace with real asset ids if you like.
    SOUND_MAP = {
        hover = "bip", click = "click", rclick = "pop", blip = "bip", blip2 = "ding",
        pickup = "retro", pickup2 = "ding", kaban = "bell", neverlose = "neverlose",
        css = "hit", cod = "crack", quake = "arcade", toolbox = "punch", warning = "zap",
        steam = "glass", whatsapp = "bubble", vk = "coin", icq = "sparkle",
        stalker = "metallic", bodysplat = "bonk", hl2 = "laser", horror = "bite",
    },
}
ZIO.config = CFG

-------------------------------------------------------------------------------
-- small helpers
-------------------------------------------------------------------------------
local floor, ceil, abs, min, max = math.floor, math.ceil, math.abs, math.min, math.max

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end
local function round(v) return floor(v + 0.5) end
local function now() return os.clock() end
local function trunc(v) if v >= 0 then return floor(v) else return ceil(v) end end

local function rgba(r, g, b, a) return { r = r, g = g, b = b, a = a or 255 } end
local function with_alpha(c, a) return { r = c.r, g = c.g, b = c.b, a = clamp(floor(a), 0, 255) } end
-- ColorUtils.toArgb(color, alphaFloat)
local function alpha_f(c, f) return { r = c.r, g = c.g, b = c.b, a = clamp(floor(f * 255), 0, 255) } end
local function mul_alpha(c, f) return { r = c.r, g = c.g, b = c.b, a = clamp(floor(c.a * f), 0, 255) } end
local WHITE = rgba(255, 255, 255, 255)
local BLACK = rgba(0, 0, 0, 255)

local function lerp(a, b, t) return a + (b - a) * t end
local function lerp_color(c1, c2, t)
    return { r = floor(lerp(c1.r, c2.r, t) + 0.5), g = floor(lerp(c1.g, c2.g, t) + 0.5),
             b = floor(lerp(c1.b, c2.b, t) + 0.5), a = floor(lerp(c1.a, c2.a, t) + 0.5) }
end
-- ColorUtils.blend(first, second, firstWeight)
local function blend(c1, c2, w)
    return { r = floor(c1.r * w + c2.r * (1 - w)), g = floor(c1.g * w + c2.g * (1 - w)),
             b = floor(c1.b * w + c2.b * (1 - w)), a = floor(c1.a * w + c2.a * (1 - w)) }
end
local function pulse(c1, c2, period, offset)
    local ms = now() * 1000
    local phase = ((ms + offset) % period) / period
    if phase > 0.5 then return blend(c2, c1, (phase - 0.5) * 2) end
    return blend(c1, c2, phase * 2)
end
local function colors_equal(a, b)
    return a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a
end

-- java.awt.Color.HSBtoRGB / RGBtoHSB
local function hsb_to_rgb(h, s, v)
    local r, g, b
    if s == 0 then
        r = floor(v * 255 + 0.5); return r, r, r
    end
    local h6 = (h - floor(h)) * 6
    local f = h6 - floor(h6)
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    local i = floor(h6)
    if i == 0 then r, g, b = v, t, p
    elseif i == 1 then r, g, b = q, v, p
    elseif i == 2 then r, g, b = p, v, t
    elseif i == 3 then r, g, b = p, q, v
    elseif i == 4 then r, g, b = t, p, v
    else r, g, b = v, p, q end
    return floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5)
end
local function rgb_to_hsb(r, g, b)
    local cmax, cmin = max(r, g, b), min(r, g, b)
    local bri = cmax / 255
    local sat = cmax ~= 0 and (cmax - cmin) / cmax or 0
    local hue = 0
    if sat ~= 0 then
        local d = cmax - cmin
        local rc, gc, bc = (cmax - r) / d, (cmax - g) / d, (cmax - b) / d
        if r == cmax then hue = bc - gc
        elseif g == cmax then hue = 2 + rc - bc
        else hue = 4 + gc - rc end
        hue = hue / 6
        if hue < 0 then hue = hue + 1 end
    end
    return hue, sat, bri
end
local function hsb_color(h, s, v, a)
    local r, g, b = hsb_to_rgb(h, s, v)
    return rgba(r, g, b, a or 255)
end

local function hex_of(c) -- ColorUtils.toHex(color, true) -> #AARRGGBB
    return string.format("#%02X%02X%02X%02X", c.a, c.r, c.g, c.b)
end
local function parse_hex(text) -- ColorUtils.parseHexColor
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text:sub(1, 1) == "#" then text = text:sub(2) end
    if #text == 3 then text = text:gsub(".", function(ch) return ch .. ch end) end
    if (#text ~= 6 and #text ~= 8) or text:find("[^%x]") then return nil end
    if #text == 6 then
        return rgba(tonumber(text:sub(1, 2), 16), tonumber(text:sub(3, 4), 16), tonumber(text:sub(5, 6), 16), 255)
    end
    return rgba(tonumber(text:sub(3, 4), 16), tonumber(text:sub(5, 6), 16), tonumber(text:sub(7, 8), 16), tonumber(text:sub(1, 2), 16))
end

local function fmt_num(v) -- NumberFormat: 1..4 fraction digits, no grouping
    local s = string.format("%.4f", v)
    s = s:gsub("0+$", "")
    if s:sub(-1) == "." then s = s .. "0" end
    if s == "-0.0" then s = "0.0" end
    return s
end

local function contains_ignore_case(hay, needle)
    return hay:lower():find(needle:lower(), 1, true) ~= nil
end

-- TextUtils.normalizeKeyboardLayout (Cyrillic ЙЦУКЕН -> QWERTY)
local CYR = {}
do
    local ru = "йцукенгшщзхъфывапролджэячсмитьбю"
    local en = "qwertyuiop[]asdfghjkl;'zxcvbnm,."
    local i = 1
    -- utf8 aware pairing
    local ok = pcall(function()
        local ei = 1
        for _, cp in utf8.codes(ru) do
            CYR[utf8.char(cp)] = en:sub(ei, ei); ei = ei + 1
        end
    end)
    if not ok then CYR = {} end
end
local function normalize_layout(text)
    if text == nil or next(CYR) == nil then return text end
    local ok, res = pcall(function()
        local out = {}
        for _, cp in utf8.codes(text) do
            local ch = utf8.char(cp)
            out[#out + 1] = CYR[ch] or ch
        end
        return table.concat(out)
    end)
    return ok and res or text
end

local function capitalize(s) return s:sub(1, 1):upper() .. s:sub(2) end

-------------------------------------------------------------------------------
-- frame clock + animation primitives (FrameTiming / FloatAnimation / InterpolatedFloat)
-------------------------------------------------------------------------------
local Frame = { dt = 1 / 60, fps = 60, last = now() }
function Frame.tick()
    local t = now()
    local d = clamp(t - Frame.last, 0.0005, 0.25)
    Frame.last = t
    Frame.dt = d
    Frame.fps = Frame.fps * 0.9 + (1 / d) * 0.1
end
-- FrameTiming.getFrameFactor(rate) = clamp(1 / (fps * rate), 0, 1)
function Frame.factor(rate) return clamp(Frame.dt / rate, 0, 1) end

local FloatAnimation = {}
FloatAnimation.__index = FloatAnimation
function FloatAnimation.new()
    return setmetatable({ start = 0, target = 0, endT = 0, dur = 0 }, FloatAnimation)
end
function FloatAnimation:get()
    local t = now()
    if t > self.endT then return self.target end
    local remaining = (self.endT - t) / max(self.dur, 0.001)
    local progress = 1 - clamp(remaining, 0, 1)
    return progress * (self.target - self.start) + self.start
end
function FloatAnimation:setTarget(v, ms)
    if type(v) == "boolean" then v = v and 1 or 0 end
    if self.target ~= v then
        self.start = self:get()
        self.target = v
        self.dur = (ms or 0) / 1000
        self.endT = now() + self.dur
    end
end
function FloatAnimation:set(v) self:setTarget(v, 0) end

local Interp = {}
Interp.__index = Interp
-- clamped=true -> ClampedInterpolatedFloat (value clamped to 0..1, snap 0.01); else snap 0.5
function Interp.new(speed, easing, clamped)
    return setmetatable({ cur = 0, prev = 0, target = 0, speed = speed, easing = easing, clamped = clamped }, Interp)
end
function Interp:setTarget(v)
    if type(v) == "boolean" then v = v and 1 or 0 end
    if self.cur ~= v then self.prev = self.cur; self.cur = v; self.target = v end
end
function Interp:set(v)
    if type(v) == "boolean" then v = v and 1 or 0 end
    if self.cur ~= v then self.prev = v; self.cur = v; self.target = v end
end
function Interp:reset() self:setTarget(0) end
function Interp:value()
    if self.clamped then return clamp(self.cur, 0, 1) end
    return self.cur
end
function Interp:update()
    local sp = type(self.speed) == "function" and self.speed() or self.speed
    local f = Frame.factor(0.5) * sp
    if self.easing then
        local o = f - 1
        f = 1 - o * o * o * o
    end
    self.cur = self.prev + (self.cur - self.prev) * f
    local snap = self.cur == self.target or abs(self.target - self.cur) < (self.clamped and 0.01 or 0.5)
    if snap then self:set(self.target) end
    if Frame.fps <= 15 then self.cur = self.target end
    return self:value()
end

-------------------------------------------------------------------------------
-- CANVAS: immediate-mode drawing on top of a retained pool of Drawing objects.
-- Everything is expressed in "gui units" (like the Java client) and converted
-- to pixels with the current scale.  Supports translate, scissor (rect clip),
-- global alpha, gradients and drop-shadow text.
-------------------------------------------------------------------------------
local Canvas = {}
do
    local St = { scale = 1, alpha = 1, tx = 0, ty = 0, clip = nil, clips = {}, tstack = {}, seq = 0 }
    local P = { sq = {}, gr = {}, tx = {}, cl = {}, ci = {} }
    local K = { sq = 0, gr = 0, tx = 0, cl = 0, ci = 0 }
    Canvas.state = St

    local function show(it, v)
        if it.vis ~= v then it.vis = v; it.d.Visible = v end
    end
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
        pcall(function() d.Font = CFG.FONT; d.Center = false; d.Outline = false end)
        if parent then pcall(function() d.Parent = parent end) end
        d.Visible = false
        return { d = d, vis = false }
    end
    local function mk_circle()
        local d = Drawing.new("Circle")
        pcall(function() d.Filled = true; d.NumSides = 12 end)
        d.Visible = false
        return { d = d, vis = false }
    end
    local function mk_clip()
        local sq = mk_square()
        pcall(function() sq.d.ClipsDescendants = true end)
        sq.t = mk_text(sq.d)
        return sq
    end

    local function setpos(it, X, Y)
        if it.X ~= X or it.Y ~= Y then it.X = X; it.Y = Y; it.d.Position = Vector2.new(X, Y) end
    end
    local function setsize(it, W, H)
        if it.W ~= W or it.H ~= H then it.W = W; it.H = H; it.d.Size = Vector2.new(W, H) end
    end
    local function setcol(it, r, g, b)
        if it.r ~= r or it.g ~= g or it.b ~= b then it.r = r; it.g = g; it.b = b; it.d.Color = Color3.fromRGB(r, g, b) end
    end
    local function setalpha(it, ta)
        if it.ta ~= ta then it.ta = ta; it.d.Transparency = ta end
    end
    local function setz(it, z)
        if it.z ~= z then it.z = z; it.d.ZIndex = z end
    end

    local function px(u) return floor(u * St.scale + 0.5) end
    local function nextz() St.seq = St.seq + 1; return CFG.Z_BASE + St.seq end

    function Canvas.begin_frame(scale, alpha)
        St.scale = scale; St.alpha = alpha; St.tx = 0; St.ty = 0
        St.clip = nil; St.clips = {}; St.tstack = {}; St.seq = 0
        for k in pairs(K) do K[k] = 0 end
    end
    function Canvas.end_frame()
        for kind, pool in pairs(P) do
            for i = K[kind] + 1, #pool do
                local it = pool[i]
                if it.vis then
                    show(it, false)
                    if it.t then show(it.t, false) end
                end
            end
        end
    end
    function Canvas.clear()
        for k in pairs(K) do K[k] = 0 end
        Canvas.end_frame()
    end
    function Canvas.destroy()
        for _, pool in pairs(P) do
            for _, it in ipairs(pool) do
                pcall(function() if it.t then it.t.d:Remove() end; it.d:Remove() end)
            end
        end
        P = { sq = {}, gr = {}, tx = {}, cl = {}, ci = {} }
        for k in pairs(K) do K[k] = 0 end
    end
    function Canvas.scale() return St.scale end

    -- translate -------------------------------------------------------------
    function Canvas.push() St.tstack[#St.tstack + 1] = { St.tx, St.ty } end
    function Canvas.pop()
        local t = table.remove(St.tstack)
        if t then St.tx, St.ty = t[1], t[2] end
    end
    function Canvas.translate(dx, dy) St.tx = St.tx + dx; St.ty = St.ty + (dy or 0) end

    -- scissor (units, absolute) ---------------------------------------------
    function Canvas.scissor_push(x, y, w, h)
        St.clips[#St.clips + 1] = St.clip or false
        St.clip = { x1 = x, y1 = y, x2 = x + w, y2 = y + h }
    end
    function Canvas.scissor_push_intersect(x, y, w, h)
        local c = St.clip
        St.clips[#St.clips + 1] = c or false
        if c then
            St.clip = { x1 = max(c.x1, x), y1 = max(c.y1, y), x2 = min(c.x2, x + w), y2 = min(c.y2, y + h) }
        else
            St.clip = { x1 = x, y1 = y, x2 = x + w, y2 = y + h }
        end
    end
    function Canvas.scissor_pop()
        local c = table.remove(St.clips)
        St.clip = c or nil
    end

    -- measuring --------------------------------------------------------------
    local mcache = {}
    local function font_px(k) return max(8, round(9 * St.scale * CFG.FONT_K * (k or 1))) end
    local function measure_px(text, size)
        local key = size .. "|" .. text
        local w = mcache[key]
        if w then return w end
        local ok, v = pcall(function() return render.measure_text(text, size, CFG.FONT) end)
        if ok and v then w = v.X or v.x or v[1] end
        if type(w) ~= "number" then w = #text * size * 0.55 end
        mcache[key] = w
        return w
    end
    function Canvas.text_width(text, k)
        if text == "" then return 0 end
        return measure_px(text, font_px(k)) / St.scale
    end
    function Canvas.font_height() return 9 end

    -- primitives -------------------------------------------------------------
    local function ta_of(a) return round(clamp(a * St.alpha, 0, 255)) / 255 end

    -- filled rect: l,t,r,b in units
    function Canvas.rect(l, t, r, b, c)
        local a = c.a * St.alpha
        if a < 0.5 then return end
        l, r, t, b = l + St.tx, r + St.tx, t + St.ty, b + St.ty
        local cl = St.clip
        if cl then
            if l < cl.x1 then l = cl.x1 end
            if t < cl.y1 then t = cl.y1 end
            if r > cl.x2 then r = cl.x2 end
            if b > cl.y2 then b = cl.y2 end
        end
        if r <= l or b <= t then return end
        local X1, Y1, X2, Y2 = px(l), px(t), px(r), px(b)
        if X2 <= X1 then X2 = X1 + 1 end
        if Y2 <= Y1 then Y2 = Y1 + 1 end
        local it = take("sq", mk_square)
        setpos(it, X1, Y1); setsize(it, X2 - X1, Y2 - Y1)
        setcol(it, c.r, c.g, c.b); setalpha(it, ta_of(c.a)); setz(it, nextz())
        show(it, true)
    end

    function Canvas.outline(l, t, r, b, c)
        Canvas.rect(l, t, r + 1, t + 1, c)
        Canvas.rect(r, t, r + 1, b + 1, c)
        Canvas.rect(l, b, r + 1, b + 1, c)
        Canvas.rect(l, t, l + 1, b + 1, c)
    end

    -- two-colour gradient. vertical: c1 top -> c2 bottom, else c1 left -> c2 right
    local function gradient(x, y, w, h, c1, c2, vertical)
        if w <= 0 or h <= 0 then return end
        if c1.a * St.alpha < 0.5 and c2.a * St.alpha < 0.5 then return end
        local l, t, r, b = x + St.tx, y + St.ty, x + w + St.tx, y + h + St.ty
        local ol, ot, orr, ob = l, t, r, b
        local cl = St.clip
        if cl then
            if l < cl.x1 then l = cl.x1 end
            if t < cl.y1 then t = cl.y1 end
            if r > cl.x2 then r = cl.x2 end
            if b > cl.y2 then b = cl.y2 end
        end
        if r <= l or b <= t then return end
        local ca, cb = c1, c2
        if vertical then
            local t1, t2 = (t - ot) / (ob - ot), (b - ot) / (ob - ot)
            ca, cb = lerp_color(c1, c2, t1), lerp_color(c1, c2, t2)
        else
            local t1, t2 = (l - ol) / (orr - ol), (r - ol) / (orr - ol)
            ca, cb = lerp_color(c1, c2, t1), lerp_color(c1, c2, t2)
        end
        local X1, Y1, X2, Y2 = px(l), px(t), px(r), px(b)
        if X2 <= X1 then X2 = X1 + 1 end
        if Y2 <= Y1 then Y2 = Y1 + 1 end
        local it = take("gr", mk_square)
        setpos(it, X1, Y1); setsize(it, X2 - X1, Y2 - Y1)
        setcol(it, 255, 255, 255); setalpha(it, 1); setz(it, nextz())
        local v = it.gv
        local o1, o2 = round(clamp(ca.a * St.alpha, 0, 255)), round(clamp(cb.a * St.alpha, 0, 255))
        local ang = vertical and CFG.GRAD_ANGLE_V or CFG.GRAD_ANGLE_H
        if not v or v[1] ~= ca.r or v[2] ~= ca.g or v[3] ~= ca.b or v[4] ~= o1
            or v[5] ~= cb.r or v[6] ~= cb.g or v[7] ~= cb.b or v[8] ~= o2 or v[9] ~= ang then
            it.gv = { ca.r, ca.g, ca.b, o1, cb.r, cb.g, cb.b, o2, ang }
            local op1, op2 = o1 / 255, o2 / 255
            if not CFG.GRAD_OPACITY then op1, op2 = 1 - op1, 1 - op2 end
            it.d.Gradient = {
                Color1 = Color3.fromRGB(ca.r, ca.g, ca.b), Color2 = Color3.fromRGB(cb.r, cb.g, cb.b),
                Angle = ang, Transparency1 = op1, Transparency2 = op2,
            }
        end
        show(it, true)
    end
    function Canvas.vgrad(x, y, w, h, top, bottom) gradient(x, y, w, h, top, bottom, true) end
    function Canvas.hgrad(x, y, w, h, left, right) gradient(x, y, w, h, left, right, false) end
    -- evenly spaced multi-stop horizontal gradient (hue bar)
    function Canvas.hgrad_stops(x, y, w, h, stops)
        local seg = w / (#stops - 1)
        for i = 1, #stops - 1 do
            gradient(x + seg * (i - 1), y, seg + (i == #stops - 1 and 0 or 0.0), h, stops[i], stops[i + 1], false)
        end
    end

    function Canvas.circle(cx, cy, radius, c)
        local a = c.a * St.alpha
        if a < 0.5 then return end
        cx, cy = cx + St.tx, cy + St.ty
        local it = take("ci", mk_circle)
        local X, Y = px(cx), px(cy)
        if it.X ~= X or it.Y ~= Y then it.X = X; it.Y = Y; it.d.Position = Vector2.new(X, Y) end
        local R = max(1, round(radius * St.scale))
        if it.R ~= R then it.R = R; it.d.Radius = R end
        setcol(it, c.r, c.g, c.b); setalpha(it, ta_of(c.a)); setz(it, nextz())
        show(it, true)
    end

    local function put_text(str, x, y, c, k, shadow)
        -- x,y already include translate; clip handled by caller
        local size = font_px(k)
        local a = c.a * St.alpha
        if a < 0.5 then return end
        local it = take("tx", mk_text)
        local d = it.d
        if it.str ~= str then it.str = str; d.Text = str end
        if it.size ~= size then it.size = size; d.Size = size end
        setpos(it, px(x), px(y)); setcol(it, c.r, c.g, c.b); setalpha(it, ta_of(c.a)); setz(it, nextz())
        show(it, true)
    end
    local function put_clipped(str, x, y, c, k, cl)
        local size = font_px(k)
        local a = c.a * St.alpha
        if a < 0.5 then return end
        local X1, Y1, X2, Y2 = px(cl.x1), px(cl.y1), px(cl.x2), px(cl.y2)
        if X2 <= X1 or Y2 <= Y1 then return end
        local it = take("cl", mk_clip)
        setpos(it, X1, Y1); setsize(it, X2 - X1, Y2 - Y1)
        setcol(it, 0, 0, 0); setalpha(it, 0.01); setz(it, nextz())
        show(it, true)
        local tt = it.t
        local d = tt.d
        if tt.str ~= str then tt.str = str; d.Text = str end
        if tt.size ~= size then tt.size = size; d.Size = size end
        setpos(tt, px(x) - X1, px(y) - Y1); setcol(tt, c.r, c.g, c.b); setalpha(tt, ta_of(c.a)); setz(tt, it.z)
        show(tt, true)
    end

    -- Minecraft-style text with drop shadow. k = scale factor (default 1)
    function Canvas.text(str, x, y, c, k, no_shadow)
        if str == nil or str == "" then return end
        k = k or 1
        x, y = x + St.tx, y + St.ty
        local w = Canvas.text_width(str, k)
        local h = 9 * k
        local cl = St.clip
        local clipped = false
        if cl then
            if x >= cl.x2 or x + w + k <= cl.x1 or y >= cl.y2 or y + h + k <= cl.y1 then return end
            if x < cl.x1 or x + w + k > cl.x2 or y < cl.y1 or y + h + k > cl.y2 then clipped = true end
        end
        if not no_shadow then
            local sc = { r = floor(c.r / 4), g = floor(c.g / 4), b = floor(c.b / 4), a = c.a }
            if clipped then put_clipped(str, x + k, y + k, sc, k, cl) else put_text(str, x + k, y + k, sc, k) end
        end
        if clipped then put_clipped(str, x, y, c, k, cl) else put_text(str, x, y, c, k) end
    end
end

-------------------------------------------------------------------------------
-- SETTINGS / MODULES model (replacement for the Java Module + Setting classes)
-------------------------------------------------------------------------------
local Setting = {}
Setting.__index = Setting

local function new_setting(kind, name, default, opts)
    opts = opts or {}
    local s = setmetatable({
        kind = kind, name = name, default = default, value = default,
        config = opts.config or name, description = opts.description,
        expanded = false, visDep = false, group = false, opaque = false,
        preds = {}, callbacks = {},
    }, Setting)
    if opts.visible then s.preds[#s.preds + 1] = opts.visible end
    if opts.group then s.group = true; s.visDep = true end
    if opts.dependency then s.visDep = true end
    return s
end

function Setting:isVisible()
    for _, p in ipairs(self.preds) do
        if not p(self.value) then return false end
    end
    return true
end
function Setting:isExpanded() return self.expanded end
function Setting:visibleWhen(fn) self.preds[#self.preds + 1] = fn; return self end
function Setting:desc(text) self.description = text; return self end
function Setting:onChange(fn) self.callbacks[#self.callbacks + 1] = fn; return self end
function Setting:asGroup() self.group = true; self.visDep = true; return self end
function Setting:asDependency() self.visDep = true; return self end
function Setting:forceOpaque() self.opaque = true; return self end
-- Setting.dependsOn(...)
function Setting:dependsOn(...)
    local deps = { ... }
    self.preds[#self.preds + 1] = function()
        for _, d in ipairs(deps) do
            if d.group or d.visDep then
                if not d.expanded then return false end
                if not d:isVisible() then return false end
            else
                if not d.value then return false end
            end
        end
        return true
    end
    return self
end

function Setting:get()
    if self.kind == "color" then
        if self.synced and ZIO.theme and ZIO.theme ~= self then
            return with_alpha(ZIO.theme:get(), self.value.a)
        elseif self.rainbow then
            local period = 360 * ((ZIO.rainbow_period and ZIO.rainbow_period:get()) or 1)
            local phase = ceil((now() * 1000) / 20) % period
            local r, g, b = hsb_to_rgb(phase / period, select(2, rgb_to_hsb(self.value.r, self.value.g, self.value.b)),
                select(3, rgb_to_hsb(self.value.r, self.value.g, self.value.b)))
            return rgba(r, g, b, self.value.a)
        end
    end
    return self.value
end
function Setting:isRainbow()
    if self.kind ~= "color" then return false end
    if ZIO.theme == self then return self.rainbow or false end
    if self.rainbow then return true end
    if self.synced and ZIO.theme and ZIO.theme.rainbow then return true end
    return false
end
function Setting:isTheme() return ZIO.theme == self end

function Setting:set(v, silent)
    local old = self.value
    if self.kind == "number" then
        v = tonumber(v) or old
        if self.min then v = clamp(v, self.min, self.max) end
        if self.int then v = round(v) end
    elseif self.kind == "color" then
        if self.opaque then v = { r = v.r, g = v.g, b = v.b, a = 255 } end
    elseif self.kind == "enum" then
        local found = false
        for _, o in ipairs(self.options) do if o == v then found = true end end
        if not found then return end
    end
    self.value = v
    local changed = v ~= old
    if self.kind == "color" then changed = not colors_equal(v, old) end
    if self.kind == "set" then changed = true end
    if changed and not silent then
        for _, cb in ipairs(self.callbacks) do pcall(cb, v, self) end
    end
end
function Setting:reset() self:set(self.default) end
function Setting:ordinal()
    for i, o in ipairs(self.options) do if o == self.value then return i end end
    return 1
end

-- Module ---------------------------------------------------------------------
local Module = {}
Module.__index = Module

ZIO.categories = { "Combat", "Misc", "Render", "Movement", "Player", "Exploit", "Client" }
ZIO.modules = {}

function ZIO.add_category(name, index)
    for _, c in ipairs(ZIO.categories) do if c == name then return end end
    if index then table.insert(ZIO.categories, index, name) else ZIO.categories[#ZIO.categories + 1] = name end
end
local function category_ordinal(name)
    for i, c in ipairs(ZIO.categories) do if c == name then return i end end
    return 100
end

-- ZIO.module(category, name, description, opts)  opts: aliases, wip, permanent, bind, mode
function ZIO.module(category, name, description, opts)
    opts = opts or {}
    ZIO.add_category(category)
    local m = setmetatable({
        category = category, name = name, description = description or "",
        aliases = opts.aliases or {}, wip = opts.wip or false, permanent = opts.permanent or false,
        hud = opts.hud or false, settings = {}, enabled = false,
        keybind = { code = opts.bind, mode = opts.mode or "Toggle", mouse = opts.mouse or false },
        config = opts.config or name,
    }, Module)
    ZIO.modules[#ZIO.modules + 1] = m
    return m
end

function Module:getAliases()
    local list = { self.name }
    for _, a in ipairs(self.aliases) do list[#list + 1] = a end
    return list
end
function Module:isToggled() return self.enabled end
function Module:setEnabled(v, silent)
    v = v and true or false
    if self.enabled == v then return end
    self.enabled = v
    if not silent then
        local cb = v and self.onEnable or self.onDisable
        if cb then local ok, e = pcall(cb, self); if not ok then warn("[zio] " .. self.name .. ": " .. tostring(e)) end end
        if self.onToggle then pcall(self.onToggle, self, v) end
    end
end
function Module:enable() self:setEnabled(true) end
function Module:disable() self:setEnabled(false) end
function Module:toggle() self:setEnabled(not self.enabled) end

local function add_setting(m, s) m.settings[#m.settings + 1] = s; return s end
function Module:bool(name, default, opts)
    return add_setting(self, new_setting("bool", name, default and true or false, opts))
end
function Module:number(name, default, min, max, opts)
    opts = opts or {}
    local s = new_setting("number", name, default, opts)
    s.min, s.max, s.unit, s.int = min, max, opts.unit or "", opts.int or false
    s.boundaryLabel, s.boundaryAt = opts.boundary_label, opts.boundary_at
    return add_setting(self, s)
end
function Module:enum(name, options, default, opts)
    local s = new_setting("enum", name, default or options[1], opts)
    s.options = options
    return add_setting(self, s)
end
function Module:color(name, default, opts)
    local s = new_setting("color", name, default, opts)
    s.rainbow, s.synced = false, false
    return add_setting(self, s)
end
function Module:string(name, default, opts)
    return add_setting(self, new_setting("string", name, default or "", opts))
end
-- sound selector: value is a sound name from ZIO.sounds (or "none")
function Module:sound(name, default, opts)
    return add_setting(self, new_setting("sound", name, default or "none", opts))
end
-- set selector: items = list of strings, default = list of selected strings
function Module:set(name, items, default, opts)
    local sel = {}
    for _, v in ipairs(default or {}) do sel[v] = true end
    local s = new_setting("set", name, sel, opts)
    s.items = items
    return add_setting(self, s)
end
function Module:getSetting(name)
    for _, s in ipairs(self.settings) do if s.name == name then return s end end
end
function Module:setBind(code, mouse, mode)
    self.keybind.code = code; self.keybind.mouse = mouse or false
    if mode then self.keybind.mode = mode end
end

-- keybind helpers --------------------------------------------------------------
local KEY_ALIAS = {
    Return = "ENTER", One = "1", Two = "2", Three = "3", Four = "4", Five = "5",
    Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0", Backspace = "BACKSPACE",
}
local function key_display(kb)
    if kb.code == nil then return "NONE" end
    if kb.mouse then return "MOUSE" .. tostring(kb.code) end
    local n = KEY_ALIAS[kb.code] or kb.code
    return (tostring(n):gsub("(%l)(%u)", "%1_%2")):upper()
end
local KEY_MODES = { "Toggle", "Hold", "ReverseHold" }

-- Sounds -----------------------------------------------------------------------
-- (name, category). "none" disables.
ZIO.sounds = {
    { "none", "" },
    { "hover", "ui" }, { "click", "ui" }, { "rclick", "ui" }, { "blip", "ui" }, { "blip2", "ui" },
    { "pickup", "ui" }, { "pickup2", "ui" },
    { "warning", "alert" }, { "quake", "alert" }, { "toolbox", "alert" }, { "hl2", "alert" },
    { "icq", "messenger" }, { "vk", "messenger" }, { "whatsapp", "messenger" },
    { "steam", "messenger" }, { "kaban", "messenger" },
    { "neverlose", "game" }, { "css", "game" }, { "cod", "game" }, { "stalker", "game" },
    { "bodysplat", "game" },
}
local function play_sound(name, volume)
    if not name or name == "none" then return end
    local id = CFG.SOUND_MAP[name] or name
    pcall(function() sounds.play(id, volume or 0.5) end)
end
ZIO.play_sound = play_sound

-------------------------------------------------------------------------------
-- INPUT: mouse polling, wheel + key events from UserInputService, text sink
-------------------------------------------------------------------------------
local Input = { mx = 0, my = 0, down = { false, false, false }, keys = {}, wheel = 0, held = {} }

local UIS
pcall(function() UIS = game:GetService("UserInputService") end)

local function ctrl_down()
    if UIS then
        local ok, v = pcall(function()
            return UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl)
        end)
        if ok then return v end
    end
    local ok, v = pcall(function() return input.is_key_down("LeftControl") or input.is_key_down("RightControl") end)
    return ok and v or false
end
local function shift_down()
    if UIS then
        local ok, v = pcall(function()
            return UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift)
        end)
        if ok then return v end
    end
    return false
end

local MOUSE_TYPES = { MouseButton1 = 0, MouseButton2 = 1, MouseButton3 = 2 }
local conns_installed = false
local function install_input()
    if conns_installed or not UIS then return end
    conns_installed = true
    pcall(function()
        UIS.InputBegan:Connect(function(io, gpe)
            local ut = io.UserInputType
            if ut == Enum.UserInputType.Keyboard then
                local name = io.KeyCode and io.KeyCode.Name
                if name then
                    Input.keys[#Input.keys + 1] = { name = name, down = true, gpe = gpe }
                end
            else
                local mb = MOUSE_TYPES[ut and ut.Name or ""]
                if mb ~= nil then Input.keys[#Input.keys + 1] = { mouse = mb, down = true, gpe = gpe } end
            end
        end)
        UIS.InputEnded:Connect(function(io, gpe)
            local ut = io.UserInputType
            if ut == Enum.UserInputType.Keyboard then
                local name = io.KeyCode and io.KeyCode.Name
                if name then Input.keys[#Input.keys + 1] = { name = name, down = false, gpe = gpe } end
            else
                local mb = MOUSE_TYPES[ut and ut.Name or ""]
                if mb ~= nil then Input.keys[#Input.keys + 1] = { mouse = mb, down = false, gpe = gpe } end
            end
        end)
        UIS.InputChanged:Connect(function(io)
            if io.UserInputType == Enum.UserInputType.MouseWheel then
                Input.wheel = Input.wheel + (io.Position and io.Position.Z or 0)
            end
        end)
    end)
end

-- Text sink -------------------------------------------------------------------
-- A hidden TextBox receives typing (so IME / paste / arrows / backspace work
-- natively).  If no TextBox can be created we edit a string from raw key events.
local Sink = { owner = nil, box = nil, ok = false, last = "", text = "", cur = 0, fallback = false, refocus = 0 }
local FALLBACK_CHARS = {
    Space = " ", Period = ".", Comma = ",", Minus = "-", Underscore = "_", Slash = "/",
    Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6",
    Seven = "7", Eight = "8", Nine = "9",
}

function Sink.init()
    if Sink.box or Sink.fallback then return end
    local ok = pcall(function()
        local gui = Instance.new("ScreenGui")
        gui.Name = "ZioInputSink"
        gui.ResetOnSpawn = false
        gui.Parent = game:GetService("CoreGui")
        local tb = Instance.new("TextBox")
        tb.Name = "Sink"
        tb.Size = UDim2.new(0, 10, 0, 10)
        tb.Position = UDim2.new(0, -300, 0, -300)
        tb.BackgroundTransparency = 1
        tb.TextTransparency = 1
        tb.ClearTextOnFocus = false
        tb.Text = ""
        tb.Parent = gui
        Sink.gui, Sink.box = gui, tb
    end)
    Sink.ok = ok and Sink.box ~= nil
    Sink.fallback = not Sink.ok
end

function Sink.active(owner) return Sink.owner == owner end

-- begin editing for `owner`. opts: filter(text)->text, on_change(text), cursor
function Sink.begin(owner, text, opts)
    Sink.init()
    Sink.owner = owner
    Sink.opts = opts or {}
    Sink.text = text or ""
    Sink.last = Sink.text
    Sink.cur = #Sink.text
    if Sink.box then
        pcall(function()
            Sink.box.Text = Sink.text
            Sink.box:CaptureFocus()
            Sink.box.CursorPosition = #Sink.text + 1
        end)
    end
end
function Sink.finish(owner)
    if owner ~= nil and Sink.owner ~= owner then return end
    Sink.owner = nil
    Sink.opts = nil
    if Sink.box then pcall(function() Sink.box:ReleaseFocus(false) end) end
end
function Sink.get() return Sink.text end
function Sink.cursor() return Sink.cur end
function Sink.set(text, cursor)
    Sink.text = text; Sink.last = text; Sink.cur = cursor or #text
    if Sink.box then pcall(function() Sink.box.Text = text; Sink.box.CursorPosition = Sink.cur + 1 end) end
end

local function sink_changed()
    if Sink.opts and Sink.opts.on_change then Sink.opts.on_change(Sink.text) end
end

-- call every frame
function Sink.update()
    if not Sink.owner then return end
    if Sink.box then
        local ok, txt, cp, focused = pcall(function()
            return Sink.box.Text, Sink.box.CursorPosition, Sink.box:IsFocused()
        end)
        if ok then
            if txt ~= Sink.last then
                local f = Sink.opts and Sink.opts.filter
                if f then
                    local nt = f(txt)
                    if nt ~= txt then txt = nt; pcall(function() Sink.box.Text = nt end) end
                end
                Sink.last = txt; Sink.text = txt
                sink_changed()
            end
            if type(cp) == "number" then Sink.cur = (cp < 1) and #Sink.text or clamp(cp - 1, 0, #Sink.text) end
            if not focused then
                Sink.refocus = Sink.refocus + 1
                if Sink.refocus > 1 then
                    Sink.refocus = 0
                    pcall(function() Sink.box:CaptureFocus() end)
                end
            else
                Sink.refocus = 0
            end
        end
    end
end

-- fallback key feed (only when there is no TextBox)
function Sink.key(name)
    if not Sink.owner or not Sink.fallback then return end
    local t, c = Sink.text, Sink.cur
    local changed = false
    if name == "Backspace" then
        if c > 0 then t = t:sub(1, c - 1) .. t:sub(c + 1); c = c - 1; changed = true end
    elseif name == "Delete" then
        if c < #t then t = t:sub(1, c) .. t:sub(c + 2); changed = true end
    elseif name == "Left" then c = max(0, c - 1)
    elseif name == "Right" then c = min(#t, c + 1)
    else
        local ch = FALLBACK_CHARS[name]
        if not ch and #name == 1 and name:match("%a") then ch = shift_down() and name:upper() or name:lower() end
        if ch then t = t:sub(1, c) .. ch .. t:sub(c + 1); c = c + 1; changed = true end
    end
    local f = Sink.opts and Sink.opts.filter
    if f and changed then local nt = f(t); if nt ~= t then t = nt; c = min(c, #t) end end
    Sink.text, Sink.cur, Sink.last = t, c, t
    if changed then sink_changed() end
end

-------------------------------------------------------------------------------
-- GUI components (port of dev.zio.client.gui.*)
-------------------------------------------------------------------------------
local C = Canvas
local UI = {}          -- filled with the settings of the "UI" module (see ZIO.init)
ZIO.ui = UI
local function G() return ZIO.clickgui end

local function class(base)
    local c = {}
    c.__index = c
    if base then setmetatable(c, { __index = base }) end
    return c
end

local function base_height() return (UI.style.value == "Slim" and 3 or 4) + 9 end
local function header_height() return UI.style.value == "Slim" and 12 or 14 end
local function width_padding() return UI.style.value == "Slim" and 4 or 7 end
local function anim_speed() return UI.animSpeed.value end
local ALWAYS_OPEN = { isClosed = function() return false end }
local function is_open(cs) return not cs:isClosed() end

-- Component (AbstractComponent) ------------------------------------------------
local Component = class()
function Component:construct(panel, yOffset)
    self.panel = panel
    self.yOffset = yOffset or 0
    self.flags = {}
    self.hovered = false
    self.hoverAnim = FloatAnimation.new()
end
function Component:padding() return self.flags.PADDING_SHIFT and 2 or 1 end
function Component:getHeight() return base_height() end
function Component:getYOffset() return self.yOffset end
function Component:setYOffset(y) self.yOffset = y end
function Component:textY() return (base_height() - 9 + 1) / 2 end
function Component:hoverValue() return self.hoverAnim:get() end
function Component:clampY(y)
    local p = self.panel
    return clamp(y, p.y + p:headerHeight() - 2, p.y + p.height)
end
function Component:leftClickEligible() return true end
function Component:isMouseOver(mx, my)
    local p = self.panel
    return mx > p.x and mx < p.x + p:width()
        and my > self:clampY(p.y + self.yOffset)
        and my < self:clampY(p.y + self:getHeight() + self.yOffset)
end
function Component:init() end
function Component:update() end
function Component:keyPressed() end
function Component:mouseReleased() end
function Component:mouseScrolled() end
function Component:render(mx, my)
    local over = self:isMouseOver(mx, my)
    if over then
        if not self.hovered and UI.hover.value and not self.flags.SILENT and not self.flags.SILENT_HOVER then
            play_sound(UI.hoverSound.value, UI.hoverVolume.value)
        end
        self.hovered = true
        G():markHovered()
    else
        self.hovered = false
    end
    self.hoverAnim:setTarget(over, 65)
end
function Component:mouseClicked(mx, my, button)
    if self:isMouseOver(mx, my) and not self.flags.SILENT then
        if button == 0 and self:leftClickEligible() then
            if UI.leftClick.value then play_sound(UI.leftClickSound.value, UI.leftClickVolume.value) end
        elseif button == 1 and UI.rightClick.value then
            play_sound(UI.rightClickSound.value, UI.rightClickVolume.value)
        end
    end
end

local THEME_TEXT = function() return UI.textColor:get() end

-- SettingComponent ------------------------------------------------------------------
local SettingComponent = class(Component)
function SettingComponent:construct(panel, parentClose, setting)
    Component.construct(self, panel, 0)
    self.parentClose = parentClose or ALWAYS_OPEN
    self.setting = setting
    self.editing = false
    self.textScroll = FloatAnimation.new()
    self.wasHoveredScroll = false
    self.scrollHoverStart = 0
end
function SettingComponent:getHeight()
    return self.setting:isVisible() and base_height() or 0
end
function SettingComponent:isUnavailable()
    local un = (not self.setting:isVisible()) or self.parentClose:isClosed()
    if un then self.setting.expanded = false end
    return un
end
function SettingComponent:updateTextScroll(textWidth)
    local avail = self.panel:width() - 4
    if textWidth <= avail then
        self.textScroll:set(0)
    else
        if self.hovered then
            if not self.wasHoveredScroll then self.scrollHoverStart = now() end
            if now() > self.scrollHoverStart + 0.75 then
                self.textScroll:setTarget(textWidth - avail, 500)
            end
        else
            self.textScroll:setTarget(0, 500)
        end
        self.wasHoveredScroll = self.hovered
    end
end
function SettingComponent:renderWithTextScroll(text, fn)
    C.push()
    self:updateTextScroll(C.text_width(text))
    local off = -self.textScroll:get()
    local scissor = off ~= 0 and self.kind_ ~= "enum"
    if scissor then
        local pm = self.parentClose
        local pad = self:padding()
        C.scissor_push_intersect(self.panel.x + pad, self.panel.y + (pm.yOffset or 0), self.panel:width() - pad, pm.getHeight and pm:getHeight() or base_height())
    end
    C.translate(off, 0)
    fn()
    if scissor then C.scissor_pop() end
    C.pop()
end
local function strip_tags(s) return (s:gsub("<%a+>", "")) end
function SettingComponent:render(mx, my)
    if UI.descriptions.value and UI.settingsDesc.value and self:isMouseOver(mx, my)
        and self.parentClose.module and self.setting.description then
        G():setTooltipText(strip_tags(self.setting.description))
    end
    Component.render(self, mx, my)
end
function SettingComponent:mouseClicked(mx, my, button)
    if not self:isUnavailable() then Component.mouseClicked(self, mx, my, button) end
end
function SettingComponent:drawLabel(text, xoff, color)
    local p = self.panel
    C.text(text, p.x + (xoff or 4), p.y + self:textY() - self:hoverValue() + self.yOffset, color or UI.textColor:get())
end
function SettingComponent:fillBar(color)
    local p = self.panel
    C.rect(p.x + self:padding(), p.y + self.yOffset + 0.5, p.x + p:width() - 1, p.y + self.yOffset + self:getHeight() - 0.5, color or UI.color:get())
end

-- Boolean ---------------------------------------------------------------------------
local BooleanComponent = class(SettingComponent)
function BooleanComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, BooleanComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    o.enabledAnim = Interp.new(function() return 2 * anim_speed() end, true, true)
    return o
end
function BooleanComponent:render(mx, my)
    if self:isUnavailable() then self.enabledAnim:reset(); return end
    local s = self.setting
    self.enabledAnim:setTarget(s.value)
    local prog = self.enabledAnim:update()
    SettingComponent.render(self, mx, my)
    local p = self.panel
    if (s.value or prog > 0.01) and not s.group then
        C.rect(p.x + self:padding(), p.y + self.yOffset + 0.5,
            p.x + max(p:width() * prog - 1, 2), p.y + self.yOffset + self:getHeight() - 0.5, UI.color:get())
    end
    if s.name ~= "" then
        self:renderWithTextScroll(s.name, function() self:drawLabel(s.name) end)
    end
    local function right_text(t)
        C.text(t, p.x + p:width() - 4 - C.text_width(t),
            p.y + self:textY() - self:hoverValue() + self.yOffset, UI.textColor:get())
    end
    if s.visDep and not s.group then right_text(s.expanded and "-" or "+") end
    if s.group then right_text("...") end
end
function BooleanComponent:mouseClicked(mx, my, button)
    if self:isUnavailable() then return end
    local s = self.setting
    if s.group and button == 0 then return end
    SettingComponent.mouseClicked(self, mx, my, button)
    if self:isMouseOver(mx, my) then
        if button == 0 then s:set(not s.value) end
        if button == 1 and s.visDep then s.expanded = not s.expanded end
    end
end

-- Number ----------------------------------------------------------------------------
local NumberComponent = class(SettingComponent)
function NumberComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, NumberComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    o.fill = Interp.new(6, false)
    o.sliderX, o.sliderY, o.dragging = 0, 0, false
    o.blinkT, o.cursorVisible, o.inputText = now(), false, ""
    return o
end
local function number_filter(text)
    text = text:gsub(",", ".")
    local out, dot = {}, false
    for ch in text:gmatch(".") do
        if ch:match("[%d%-]") then out[#out + 1] = ch
        elseif ch == "." and not dot then out[#out + 1] = ch; dot = true end
    end
    return table.concat(out)
end
function NumberComponent:blinkCursor()
    if now() - self.blinkT >= 0.5 then self.cursorVisible = not self.cursorVisible; self.blinkT = now() end
    return (self.cursorVisible and self.editing) and "_" or ""
end
function NumberComponent:commit()
    self.editing = false
    local txt = Sink.active(self) and Sink.get() or self.inputText
    Sink.finish(self)
    if txt:match("^%s*$") then return end
    local v = tonumber(txt)
    if v then self.setting:set(v) end
end
function NumberComponent:keyPressed(key)
    if self:isUnavailable() or not self.editing or not is_open(self.parentClose) then return end
    if key == "Escape" then
        self.editing = false; Sink.finish(self); G():suppressEscapeClose()
    elseif key == "Return" or key == "KeypadEnter" then
        self:commit()
    else
        if Sink.fallback then Sink.key(key) end
    end
end
function NumberComponent:isMouseOver(mx, my)
    return Component.isMouseOver(self, mx, my) or self.dragging
end
function NumberComponent:update(mx, my)
    if self:isUnavailable() then self.fill:set(0) end
    local s, p = self.setting, self.panel
    self.sliderY = p.y + self.yOffset
    self.sliderX = p.x
    local sw = p:width() - 2
    local off = min(sw, max(0, mx - self.sliderX))
    local mn, mxv = s.min, s.max
    local step = s.int and 1 or 0.1
    local val = s.int and floor(s.value) or s.value
    self.sliderFillWidth = sw * (val - mn) / (mxv - mn)
    if self.dragging then
        if off == 0 then
            s:set(mn)
        else
            local mapped = off / sw * (mxv - mn) + mn
            local clampedv = max(mn, min(mxv, mapped))
            if step == 0.1 then
                s:set(round(round(clampedv * 10) / 10 * 10000) / 10000)
            else
                s:set(round(clampedv * 10000) / 10000)
            end
        end
    end
    if s.value >= mxv then self.sliderFillWidth = p:width() - 2 end
    self.fill:setTarget(self.sliderFillWidth)
end
function NumberComponent:render(mx, my)
    local g = G()
    if self:isUnavailable() then
        if self.editing and g.editingSetting == self then g.editingSetting = nil end
        if self.editing then Sink.finish(self) end
        self.editing = false
        return
    end
    SettingComponent.render(self, mx, my)
    local s, p = self.setting, self.panel
    C.rect(self.sliderX + self:padding(), self.sliderY + 0.5,
        trunc(self.sliderX + clamp(self.fill:update(), 0, p:width() - 3) + 2),
        self.sliderY + self:getHeight() - 0.5, UI.color:get())
    local valueText = fmt_num(s.value) .. (s.unit or "")
    if s.boundaryLabel and s.boundaryAt ~= nil and s.value == s.boundaryAt then valueText = s.boundaryLabel end
    local display
    if self.editing then
        self.inputText = Sink.active(self) and Sink.get() or self.inputText
        display = self.inputText
    else
        display = s.name .. ": " .. valueText
    end
    local measure = display .. (self.editing and "_" or "")
    self:renderWithTextScroll(measure, function()
        self:drawLabel(display .. self:blinkCursor())
    end)
end
function NumberComponent:mouseClicked(mx, my, button)
    if self:isUnavailable() then self.editing = false; return end
    SettingComponent.mouseClicked(self, mx, my, button)
    local over = self:isMouseOver(mx, my)
    if over and button == 0 and is_open(self.parentClose) then
        if self.editing then self:commit() else self.dragging = true end
    end
    if over and button == 1 and is_open(self.parentClose) then
        local g = G()
        self.editing = not self.editing
        if self.editing then
            if g.editingSetting and g.editingSetting ~= self then
                local e = g.editingSetting
                e.editing = false
                Sink.finish(e)
            end
            g.editingSetting = self
            local s = self.setting
            self.inputText = s.int and tostring(floor(s.value)) or fmt_num(s.value)
            Sink.begin(self, self.inputText, { filter = number_filter })
        elseif g.editingSetting == self then
            self:commit()
            g.editingSetting = nil
        end
    end
end
function NumberComponent:mouseReleased() self.dragging = false end

-- Enum --------------------------------------------------------------------------------
local EnumRow = class(Component)
function EnumRow.new(owner, label, yOffset, index)
    local o = setmetatable({}, EnumRow)
    Component.construct(o, owner.panel, yOffset)
    o.owner, o.label, o.index = owner, label, index
    return o
end
function EnumRow:getHeight() return self.owner:isUnavailable() and 0 or base_height() end
function EnumRow:isMouseOver(mx, my)
    local o = self.owner
    return mx > o.cachedX and mx < o.cachedX + o.panel:width()
        and my > o.cachedY + self.yOffset and my < o.cachedY + base_height() + self.yOffset
end
function EnumRow:render(mx, my)
    Component.render(self, mx, my)
    local p = self.panel
    C.text(self.label, p.x + p:width() / 2 - C.text_width(self.label) / 2,
        self.owner.cachedY + self.yOffset + self:textY() - 1 - self:hoverValue(), UI.textColor:get())
end
function EnumRow:mouseClicked(mx, my, button)
    local o = self.owner
    if o:isUnavailable() or not self:isMouseOver(mx, my) or not o.expanded then return end
    Component.mouseClicked(self, mx, my, button)
    if is_open(o.parentClose) and button == 0 then
        o.setting:set(self.label)
        o.selectedIndex = self.index
    end
end

local EnumComponent = class(SettingComponent)
function EnumComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, EnumComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    o.kind_ = "enum"
    o.rows = {}
    o.selOffset = Interp.new(function() return 2 * anim_speed() end, true)
    o.fillAnim = Interp.new(function() return 2 * anim_speed() end, true, true)
    o.expanded = false
    o.componentY, o.cachedX, o.cachedY, o.selectedIndex = 0, 0, 0, 0
    local y = base_height()
    for i, opt in ipairs(setting.options) do
        o.rows[i] = EnumRow.new(o, opt, y, i - 1)
        y = y + base_height()
    end
    o.count = #setting.options
    return o
end
function EnumComponent:setYOffset(y) self.componentY = y end
function EnumComponent:getHeight()
    if self:isUnavailable() then
        self.selOffset:set(-base_height())
        return 0
    end
    if self.expanded then return base_height() + self.count * base_height() + 1 end
    return SettingComponent.getHeight(self)
end
function EnumComponent:init() self.selectedIndex = self.setting:ordinal() - 1 end
function EnumComponent:isMouseOver(mx, my)
    return mx > self.cachedX and mx < self.cachedX + self.panel:width()
        and my > self:clampY(self.cachedY) and my < self:clampY(self.cachedY + 11)
end
function EnumComponent:update()
    if self:isUnavailable() then return end
    self.cachedY = self.panel.y + self.componentY
    self.cachedX = self.panel.x
end
function EnumComponent:render(mx, my)
    if self:isUnavailable() then self.fillAnim:reset(); return end
    SettingComponent.render(self, mx, my)
    local p, bh = self.panel, base_height()
    self.fillAnim:setTarget(true)
    if self.expanded then
        self.selOffset:setTarget(self.selectedIndex * bh)
        local so = self.selOffset:update()
        local firstRowY = p.y + self.componentY + bh - 0.5
        C.rect(p.x + self:padding() + 1, max(so + firstRowY, firstRowY), p.x + p:width() - 2,
            p.y + self.componentY + bh * 2 + so - 0.5, UI.color:get())
    else
        self.selOffset:setTarget(-bh)
    end
    local inset = self.expanded and 1 or 0
    local fillW = max(p:width() * self.fillAnim:update() - 1, 2)
    C.rect(p.x + self:padding() + inset, p.y + self.componentY + 0.5 + inset, p.x + fillW - inset,
        p.y + self.componentY + bh - 0.5, UI.color:get())
    if self.expanded then
        for _, r in ipairs(self.rows) do r:render(mx, my) end
        if UI.line.value then
            C.outline(p.x + self:padding(), p.y + self.componentY + 0.5, p.x + p:width() - 2,
                p.y + self.componentY + self:getHeight() - 1.5, UI.color:get())
        end
    end
    local label = self.setting.name .. ": " .. tostring(self.setting.value)
    self:renderWithTextScroll(label, function()
        C.text(label, p.x + 4, p.y + self:textY() - self:hoverValue() + self.componentY, UI.textColor:get())
    end)
    local ry = bh
    for _, r in ipairs(self.rows) do r.yOffset = ry; ry = ry + bh end
end
function EnumComponent:mouseClicked(mx, my, button)
    if self:isUnavailable() then return end
    SettingComponent.mouseClicked(self, mx, my, button)
    for _, r in ipairs(self.rows) do r:mouseClicked(mx, my, button) end
    if self:isMouseOver(mx, my) then
        if button == 0 then
            local nxt = self.setting:ordinal() % self.count + 1
            self.setting:set(self.setting.options[nxt])
            self.selectedIndex = (self.selectedIndex + 1) % self.count
        end
        if button == 1 then
            self.selectedIndex = self.setting:ordinal() - 1
            self.expanded = not self.expanded
            self.panel:updateLayout()
        end
    end
end

-- String ------------------------------------------------------------------------------
local StringComponent = class(SettingComponent)
function StringComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, StringComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    o.blinkT, o.cursorVisible, o.editingText = now(), false, nil
    return o
end
function StringComponent:cursorMarker()
    if now() - self.blinkT >= 0.5 then self.cursorVisible = not self.cursorVisible; self.blinkT = now() end
    return self.cursorVisible and "_" or ""
end
function StringComponent:beginEditing()
    if not self.editing then
        self.editing = true
        self.editingText = self.setting.value
        Sink.begin(self, self.editingText)
    end
end
function StringComponent:keyPressed(key)
    if self:isUnavailable() or not self.editing then return end
    G():suppressEscapeClose()
    if key == "Escape" then
        self.editing = false; Sink.finish(self)
    elseif key == "Return" or key == "KeypadEnter" then
        self.editing = false
        self.setting:set(Sink.get())
        Sink.finish(self)
    elseif Sink.fallback then
        Sink.key(key)
    end
end
function StringComponent:getText() return self.editing and self.editingText or self.setting.value end
function StringComponent:render(mx, my)
    local g = G()
    if self:isUnavailable() then
        if self.editing and g.editingSetting == self then g.editingSetting = nil end
        if self.editing then Sink.finish(self) end
        self.editing = false
        return
    end
    SettingComponent.render(self, mx, my)
    self:fillBar()
    local p = self.panel
    if self.editing then
        self.editingText = Sink.active(self) and Sink.get() or self.editingText or ""
        local cursor = clamp(Sink.cursor(), 0, #self.editingText)
        C.push()
        local marker = self:cursorMarker()
        local caretW = C.text_width(self.editingText:sub(1, cursor) .. "_")
        if caretW > p:width() - self:padding() * 2 then
            C.translate(p:width() - self:padding() * 2 - caretW, 0)
        end
        if self.editingText ~= "" then self:drawLabel(self.editingText) end
        if marker ~= "" then
            C.text(marker, p.x + 4 + C.text_width(self.editingText:sub(1, cursor)),
                p.y + self:textY() - self:hoverValue() + self.yOffset, UI.textColor:get())
        end
        C.pop()
    else
        local label = self.setting.name .. ": " .. tostring(self.setting.value)
        self:renderWithTextScroll(label, function() self:drawLabel(label) end)
    end
end
function StringComponent:mouseClicked(mx, my, button)
    local g = G()
    if self:isUnavailable() then self.editing = false; return end
    SettingComponent.mouseClicked(self, mx, my, button)
    if self:isMouseOver(mx, my) and button == 0 then
        self.editing = not self.editing
        if self.editing then
            if g.editingSetting and g.editingSetting ~= self then
                local e = g.editingSetting
                e.editing = false
                Sink.finish(e)
            end
            g.editingSetting = self
            self.editingText = self.setting.value
            Sink.begin(self, self.editingText)
        else
            if g.editingSetting == self then g.editingSetting = nil end
            Sink.finish(self)
            self.editingText = self.setting.value
        end
    end
end

-- Sound / Set selectors (open sub screens, see below) --------------------------------------
local SoundComponent = class(SettingComponent)
function SoundComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, SoundComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    return o
end
function SoundComponent:render(mx, my)
    if self:isUnavailable() then return end
    SettingComponent.render(self, mx, my)
    self:fillBar()
    local label = self.setting.name .. ": " .. tostring(self.setting.value)
    self:renderWithTextScroll(label, function() self:drawLabel(label) end)
end
function SoundComponent:mouseClicked(mx, my, button)
    if not self:isUnavailable() and self:isMouseOver(mx, my) and button == 0 then
        ZIO.open_sound_screen(self.setting)
    end
end

local SetComponent = class(SettingComponent)
function SetComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, SetComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    return o
end
function SetComponent:render(mx, my)
    if self:isUnavailable() then return end
    SettingComponent.render(self, mx, my)
    self:fillBar()
    local count = 0
    for _ in pairs(self.setting.value) do count = count + 1 end
    local ct = string.format("[%d]", count)
    local p = self.panel
    local ty = p.y + self:textY() - self:hoverValue() + self.yOffset
    C.text(self.setting.name, p.x + 4, ty, UI.textColor:get())
    C.text(ct, p.x + p:width() - C.text_width(ct) - 2.5, ty, UI.textColor:get())
end
function SetComponent:mouseClicked(mx, my, button)
    if self:isUnavailable() then return end
    SettingComponent.mouseClicked(self, mx, my, button)
    if self:isMouseOver(mx, my) and (button == 0 or button == 1) then ZIO.open_set_screen(self.setting) end
end

-- Color ---------------------------------------------------------------------------------
local ActionButton = class(Component)
function ActionButton.new(yOffset, editor, label, action, labelX, nameFn)
    local o = setmetatable({}, ActionButton)
    Component.construct(o, editor.panel, yOffset)
    o.editor, o.label, o.action, o.labelX, o.nameFn = editor, label, action, labelX, nameFn
    return o
end
function ActionButton:getName() return self.nameFn and self.nameFn(self) or self.label end
function ActionButton:isMouseOver(mx, my)
    local p = self.panel
    local lx = p.x + self:labelOffsetX()
    return mx > lx and mx < lx + C.text_width(self:getName())
        and my > p.y + self.yOffset and my < p.y + self.yOffset + 9 + self:textY() * 2
end
function ActionButton:labelOffsetX() return self.labelX(self) end
function ActionButton:render(mx, my)
    if self.editor:isUnavailable() then return end
    local p = self.panel
    local right = self.side == "right"
    local l = right and (p.x + p:width() / 2) or p.x
    local r = right and (p.x + p:width()) or (p.x + p:width() / 2)
    C.rect(l, p.y + self.yOffset, r, p.y + self.yOffset + self:getHeight(), UI.color:get())
    Component.render(self, mx, my)
    C.text(self:getName(), p.x + self:labelOffsetX(), p.y + self.yOffset + self:textY() - self:hoverValue(), UI.textColor:get())
end
function ActionButton:mouseClicked(mx, my, button)
    if self.editor:isUnavailable() then return end
    Component.mouseClicked(self, mx, my, button)
    if self:isMouseOver(mx, my) and button == 0 then self.action() end
end

local ColorComponent = class(SettingComponent)
local SLIDER_H, GAP = 6, 5
function ColorComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, ColorComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    o.expanded = false
    o.hsb = { 0, 0, 0 }
    o.dragSV, o.dragHue, o.dragAlpha = false, false, false
    local function ip(sp) return Interp.new(sp, true) end
    o.satX, o.briY, o.hueX, o.alphaX = ip(0.35), ip(0.35), ip(0.35), ip(0.35)
    o.markerContrast = Interp.new(0.35, false, true)
    o.markerExpansion = Interp.new(0.35, true, true)
    o.copyT, o.pasteT, o.invalidT = -10, -10, -10
    o.controls = {}
    local cy = base_height() + 3 + o:pickerSize() + o:controlSectionOffset()
    local function mk_bool(label, getter, setter)
        local bs = new_setting("bool", "", getter())
        bs:onChange(function(v) setter(v) end)
        local b = BooleanComponent.new(panel, o, bs)
        b.flags.PADDING_SHIFT = true
        local orig_render, orig_init = b.render, nil
        b.render = function(self, mx, my)
            orig_render(self, mx, my)
            if not self:isUnavailable() then
                local text = label
                C.text(text, self.panel.x + self.panel:width() / 2 - C.text_width(text) / 2,
                    self.panel.y + self:textY() - self:hoverValue() + self.yOffset, UI.textColor:get())
            end
        end
        b.init = function(self) self.setting.value = getter() end
        return b
    end
    local copy = ActionButton.new(cy, o, "Copy", function()
        local hex = hex_of(o:selectedColor())
        local ok = pcall(function() setclipboard(hex) end)
        if not ok then pcall(function() notify("Color", hex, 4, false) end) end
        o.copyT = now()
    end, function(b) return b.panel:width() * 0.25 - C.text_width(b:getName()) / 2 end, function(b)
        return (now() - o.copyT > 1) and b.label or "Copied"
    end)
    copy.side = "left"
    local paste = ActionButton.new(cy, o, "Paste", function()
        -- no clipboard read in the API: focus the sink so the user can Ctrl+V a hex code
        Sink.begin(o, "", { on_change = function(t)
            local c = parse_hex(t)
            if c then
                o:updateHsb(c); setting:set(c); o.pasteT = now(); Sink.finish(o)
            end
        end })
        o.pasting = true
    end, function(b) return b.panel:width() * 0.75 - C.text_width(b:getName()) / 2 end, function(b)
        if now() - o.invalidT <= 1 then return "Invalid" end
        return (now() - o.pasteT > 1) and b.label or "Pasted"
    end)
    paste.side = "right"
    o.controls[#o.controls + 1] = copy
    o.controls[#o.controls + 1] = paste
    if not setting:isTheme() then
        o.controls[#o.controls + 1] = mk_bool("Sync", function() return setting.synced or false end,
            function(v) setting.synced = v end)
    end
    o.controls[#o.controls + 1] = mk_bool("Rainbow", function() return setting.rainbow or false end,
        function(v) setting.rainbow = v end)
    return o
end
function ColorComponent:isClosed() return self.parentClose:isClosed() or not self.expanded end
function ColorComponent:pickerSize() return max(0, self.panel:width() - 10) end
function ColorComponent:controlSectionOffset()
    local hue = GAP + SLIDER_H
    local alpha = self.setting.opaque and 0 or (GAP + SLIDER_H)
    return hue + alpha + GAP
end
function ColorComponent:init()
    self:updateHsb(self.setting.value)
    for _, c in ipairs(self.controls) do c:init() end
end
function ColorComponent:updateHsb(c)
    self.hsb[1], self.hsb[2], self.hsb[3] = rgb_to_hsb(c.r, c.g, c.b)
end
function ColorComponent:selectedColor()
    return hsb_color(self.hsb[1], self.hsb[2], self.hsb[3], self.setting.value.a)
end
function ColorComponent:getHeight()
    if not self.expanded or self:isUnavailable() then return SettingComponent.getHeight(self) end
    local bh = base_height()
    local toggleRows = #self.controls - 2
    local controlsH = bh + toggleRows * (bh + 3)
    return bh + 3 + self:pickerSize() + self:controlSectionOffset() + controlsH
end
function ColorComponent:keyPressed(key)
    if self:isUnavailable() then return end
    if self.pasting and Sink.active(self) then
        if key == "Escape" then Sink.finish(self); self.pasting = false; G():suppressEscapeClose()
        elseif key == "Return" then
            if not parse_hex(Sink.get()) then self.invalidT = now() end
            Sink.finish(self); self.pasting = false
        elseif Sink.fallback then Sink.key(key) end
    end
end
local function sq_y(self) return floor(self.panel.y + self.yOffset) + base_height() + 3 end
function ColorComponent:hueY() return sq_y(self) + self:pickerSize() + GAP end
function ColorComponent:alphaY() return self:hueY() + SLIDER_H + GAP end
function ColorComponent:controlsY()
    local last = self.setting.opaque and (self:hueY() + SLIDER_H) or (self:alphaY() + SLIDER_H)
    return last + GAP
end
function ColorComponent:accent() return with_alpha(UI.color:get(), 255) end
function ColorComponent:updateControls(mx, my)
    local cy = self:controlsY()
    for _, c in ipairs(self.controls) do
        c:setYOffset(cy - self.panel.y)
        c:update(mx, my)
        if getmetatable(c) ~= ActionButton then cy = cy + base_height() + 3 end
    end
end
local function checker(x, y, w, h, cell, light, dark)
    for left = 0, w - 1, cell do
        for top = 0, h - 1, cell do
            local col = (((left // cell) + (top // cell)) % 2 == 0) and light or dark
            C.rect(x + left, y + top, min(x + w, x + left + cell), min(y + h, y + top + cell), col)
        end
    end
end
function ColorComponent:render(mx, my)
    SettingComponent.render(self, mx, my)
    if self:isUnavailable() or not self.expanded then
        self.satX:set(0); self.briY:set(0); self.hueX:set(0); self.alphaX:set(0)
    end
    if self:isUnavailable() then return end
    local s, p = self.setting, self.panel
    self:renderWithTextScroll(s.name, function() self:drawLabel(s.name) end)
    local px_, py_ = p.x + p:width() - 11, p.y + self.yOffset + 2
    if not s.opaque then
        for r = 0, 1 do for c = 0, 1 do
            local col = ((r + c) % 2 == 0) and rgba(255, 255, 255, 255) or rgba(170, 170, 170, 255)
            C.rect(floor(px_) + c * 4, floor(py_) + r * 4, floor(px_) + c * 4 + 4, floor(py_) + r * 4 + 4, col)
        end end
    end
    C.rect(px_, py_, px_ + 8, py_ + 8, s:get())
    if not self.expanded then return end

    local size = self:pickerSize()
    local sqx, sqy = floor(p.x) + 5, sq_y(self)
    local alpha = s.value.a
    local hsb = self.hsb
    if self.dragSV then
        hsb[2] = clamp((mx - sqx) / max(size - 1, 1), 0, 1)
        hsb[3] = 1 - clamp((my - sqy) / max(size - 1, 1), 0, 1)
    elseif self.dragHue then
        hsb[1] = clamp((mx - sqx) / max(size - 1, 1), 0, 1)
    elseif self.dragAlpha and not s.opaque then
        alpha = round((1 - clamp((mx - sqx) / max(size - 1, 1), 0, 1)) * 255)
    end
    local hr, hg, hb = hsb_to_rgb(hsb[1], 1, 1)
    local hueColor = rgba(hr, hg, hb, 255)
    C.rect(sqx, sqy, sqx + size, sqy + size, hueColor)
    C.hgrad(sqx, sqy, size, size, rgba(255, 255, 255, 255), rgba(255, 255, 255, 0))
    C.vgrad(sqx, sqy, size, size, rgba(0, 0, 0, 0), rgba(0, 0, 0, 255))

    local hy = self:hueY()
    C.hgrad_stops(sqx, hy, size, SLIDER_H, {
        rgba(255, 0, 0, 255), rgba(255, 255, 0, 255), rgba(0, 255, 0, 255), rgba(0, 255, 255, 255),
        rgba(0, 0, 255, 255), rgba(255, 0, 255, 255), rgba(255, 0, 0, 255) })
    self.hueX:setTarget(hsb[1] * max(size - 1, 0))
    local hm = sqx + self.hueX:update()
    local houtline = self.dragHue and WHITE or self:accent()
    C.rect(hm - 1, hy - 1, hm + 2, hy + SLIDER_H + 1, houtline)
    C.rect(hm, hy, hm + 1, hy + SLIDER_H, WHITE)

    local sr, sg, sb = hsb_to_rgb(hsb[1], hsb[2], hsb[3])
    local selected = rgba(sr, sg, sb, 255)
    if not s.opaque then
        local ay = self:alphaY()
        checker(sqx, ay, size, SLIDER_H, 4, rgba(255, 255, 255, 255), rgba(153, 153, 153, 255))
        C.hgrad(sqx, ay, size, SLIDER_H, rgba(sr, sg, sb, 255), rgba(sr, sg, sb, 0))
        self.alphaX:setTarget((size - 1) * (1 - alpha / 255))
        local am = sqx + self.alphaX:update()
        local ao = self.dragAlpha and WHITE or self:accent()
        C.rect(am - 1, ay - 1, am + 2, ay + SLIDER_H + 1, ao)
        C.rect(am, ay, am + 1, ay + SLIDER_H, WHITE)
    end

    self.satX:setTarget(hsb[2] * max(size - 1, 0))
    self.briY:setTarget((1 - hsb[3]) * max(size - 1, 0))
    local mkx, mky = sqx + self.satX:update(), sqy + self.briY:update()
    self.markerExpansion:setTarget(self.dragSV and 1 or 0)
    local msz = 3 + self.markerExpansion:update()
    local lum = (0.2126 * sr + 0.7152 * sg + 0.0722 * sb) / 255
    self.markerContrast:setTarget(lum > 0.5 and 1 or 0)
    local mo = self.markerContrast:update() > 0.5 and BLACK or WHITE
    C.rect(mkx - msz, mky - msz, mkx + msz + 1, mky + msz + 1, mo)
    C.rect(mkx - msz + 1, mky - msz + 1, mkx + msz, mky + msz, rgba(floor(sr * 0.7), floor(sg * 0.7), floor(sb * 0.7), 255))

    self:updateControls(mx, my)
    for _, c in ipairs(self.controls) do c:render(mx, my) end
    s.value = rgba(sr, sg, sb, s.opaque and 255 or alpha)
    if s:isRainbow() then
        local d = s:get()
        self.hsb[1] = rgb_to_hsb(d.r, d.g, d.b)
    end
end
function ColorComponent:isMouseOver(mx, my)
    return SettingComponent.isMouseOver(self, mx, my) or self.dragHue or self.dragSV or self.dragAlpha
end
function ColorComponent:isHeaderHovered(mx, my)
    local p = self.panel
    return mx > p.x and mx < p.x + p:width() and my > p.y + self.yOffset and my < p.y + self.yOffset + base_height()
end
local function inside(x, y, l, t, w, h) return x >= l and x < l + w and y >= t and y < t + h end
function ColorComponent:mouseClicked(mx, my, button)
    if self:isUnavailable() then return end
    if button == 1 and self:isHeaderHovered(mx, my) then self.expanded = not self.expanded end
    if not self.expanded then SettingComponent.mouseClicked(self, mx, my, button); return end
    for _, c in ipairs(self.controls) do c:mouseClicked(mx, my, button) end
    if button == 0 then
        local left, top, size = floor(self.panel.x) + 5, sq_y(self), self:pickerSize()
        if inside(mx, my, left, top, size, size) then self.dragSV = true
        elseif inside(mx, my, left, self:hueY(), size, SLIDER_H) then self.dragHue = true
        elseif not self.setting.opaque and inside(mx, my, left, self:alphaY(), size, SLIDER_H) then self.dragAlpha = true end
    end
    SettingComponent.mouseClicked(self, mx, my, button)
end
function ColorComponent:mouseReleased(mx, my, button)
    if self:isUnavailable() then return end
    for _, c in ipairs(self.controls) do c:mouseReleased(mx, my, button) end
    self.dragSV, self.dragHue, self.dragAlpha = false, false, false
end

local function create_setting_component(panel, parent, s)
    local k = s.kind
    if k == "bool" then return BooleanComponent.new(panel, parent, s)
    elseif k == "number" then return NumberComponent.new(panel, parent, s)
    elseif k == "color" then return ColorComponent.new(panel, parent, s)
    elseif k == "string" then return StringComponent.new(panel, parent, s)
    elseif k == "enum" then return EnumComponent.new(panel, parent, s)
    elseif k == "sound" then return SoundComponent.new(panel, parent, s)
    elseif k == "set" then return SetComponent.new(panel, parent, s) end
end

-- Keybind row ------------------------------------------------------------------------------
local KeybindComponent = class(Component)
function KeybindComponent.new(index, moduleRow)
    local o = setmetatable({}, KeybindComponent)
    Component.construct(o, moduleRow.panel, index)
    o.moduleRow, o.listening = moduleRow, false
    return o
end
function KeybindComponent:keyPressed(key)
    if not self.listening then return end
    local kb = self.moduleRow.module.keybind
    if key == "Delete" or key == "Escape" then kb.code = nil; kb.mouse = false
    else kb.code = key; kb.mouse = false end
    self.listening = false
    G():suppressEscapeClose()
end
function KeybindComponent:render(mx, my)
    Component.render(self, mx, my)
    local kb = self.moduleRow.module.keybind
    local modeLabel = "Key"
    if self.hovered or kb.mode ~= "Toggle" then modeLabel = kb.mode end
    local keyLabel = self.listening and "..." or key_display(kb)
    local p = self.panel
    C.text(modeLabel .. " " .. keyLabel, p.x + 4, p.y + self:textY() - self:hoverValue() + self.yOffset, UI.textColor:get())
end
function KeybindComponent:mouseClicked(mx, my, button)
    if not self.moduleRow.requestedOpen then return end
    Component.mouseClicked(self, mx, my, button)
    if self:isMouseOver(mx, my) and self.moduleRow.requestedOpen then
        local kb = self.moduleRow.module.keybind
        if button == 0 then self.listening = not self.listening; return end
        if self.listening then
            kb.code = button; kb.mouse = true
            self.listening = false
            return
        end
        if button == 1 then
            local idx = 1
            for i, m in ipairs(KEY_MODES) do if m == kb.mode then idx = i end end
            kb.mode = KEY_MODES[idx % #KEY_MODES + 1]
        end
    end
end

-- Module row ------------------------------------------------------------------------------------
local ModuleComponent = class(Component)
function ModuleComponent.new(module, panel, yOffset)
    local o = setmetatable({}, ModuleComponent)
    Component.construct(o, panel, yOffset)
    o.module = module
    o.children = {}
    o.heightAnim = Interp.new(function() return anim_speed() * 2 end, true)
    o.enabledAnim = Interp.new(function() return 2 * anim_speed() end, true, true)
    o.highlightAnim = FloatAnimation.new()
    o.highlightCycle, o.requestedOpen, o.animatedHeight, o.copyHovered = 0, false, 0, false
    local childY = o.yOffset + base_height()
    for _, s in ipairs(module.settings) do
        local c = create_setting_component(panel, o, s)
        if c then
            c:setYOffset(childY)
            c.flags.PADDING_SHIFT = true
            o.children[#o.children + 1] = c
        end
        childY = childY + 11
    end
    if not module.hud and not module.permanent then
        o.children[#o.children + 1] = KeybindComponent.new(childY, o)
    end
    o.heightAnim:set(o:calcTargetHeight())
    return o
end
function ModuleComponent:leftClickEligible() return not self.module.permanent end
function ModuleComponent:getHeight() return trunc(self.animatedHeight) end
function ModuleComponent:setYOffset(y)
    self.yOffset = y
    local cy = y + base_height()
    if self.requestedOpen then
        for _, c in ipairs(self.children) do c:setYOffset(cy); cy = cy + c:getHeight() end
    end
end
function ModuleComponent:setOpen(v) self.requestedOpen = v end
function ModuleComponent:isOpen() return self.requestedOpen end
function ModuleComponent:isClosed() return not (self.animatedHeight > base_height() + 1) and not self.requestedOpen end
function ModuleComponent:startSearchHighlight()
    self.highlightAnim:set(0)
    self.highlightAnim:setTarget(1, 150)
    self.highlightCycle = 1
end
function ModuleComponent:calcTargetHeight()
    local h = base_height()
    if self.requestedOpen then for _, c in ipairs(self.children) do h = h + c:getHeight() end end
    return h
end
function ModuleComponent:toggleOpen()
    self:setOpen(not self.requestedOpen)
    local g = G()
    if self.requestedOpen then
        local found = false
        for _, c in ipairs(g.openModuleComponents) do if c == self then found = true end end
        if not found then g.openModuleComponents[#g.openModuleComponents + 1] = self end
    end
    self.panel:updateLayout()
end
function ModuleComponent:init() for _, c in ipairs(self.children) do c:init() end end
function ModuleComponent:keyPressed(key)
    if self.copyHovered and ctrl_down() and key == "C" then
        local data = {}
        for _, s in ipairs(self.module.settings) do data[s.config] = s.value end
        local ok, str = pcall(function() return json.stringify({ module = self.module.name, settings = data }) end)
        if ok then pcall(function() setclipboard(str) end) end
    end
    for _, c in ipairs(self.children) do c:keyPressed(key) end
end
function ModuleComponent:update(mx, my)
    self.heightAnim:setTarget(self:calcTargetHeight())
    self.animatedHeight = self.heightAnim:update()
    self.copyHovered = Component.isMouseOver(self, mx, my)
    if self.requestedOpen then for _, c in ipairs(self.children) do c:update(mx, my) end end
end
function ModuleComponent:renderButtonBackground(progress)
    local p, bh = self.panel, base_height()
    local bc = UI.button:get()
    if UI.gradient.value then
        bc = mul_alpha(bc, 0.1)
        C.vgrad(p.x + 1, p.y + self.yOffset + 0.5, (p:width() - 2) * progress, bh - 0.5, bc, alpha_f(bc, 0))
    else
        local right = p.x + p:width() - 1
        C.rect(min(p.x + 1 + p:width() * progress, right), p.y + self.yOffset + 0.5, right,
            p.y + self.yOffset + bh - 0.5, UI.button:get())
    end
end
function ModuleComponent:render(mx, my)
    Component.render(self, mx, my)
    local m, p, bh = self.module, self.panel, base_height()
    self.enabledAnim:setTarget(m.enabled)
    if m == UI.module then self.enabledAnim:set(1) end
    local progress = self.enabledAnim:update()
    local hv = self:hoverValue()
    if m.enabled or progress > 0.01 then
        C.rect(p.x + 1, p.y + self.yOffset + 0.5, p.x + (p:width() - 1) * progress,
            p.y + self.yOffset + bh - 0.5, UI.enabledBg:get())
    end
    if UI.gradient.value then self:renderButtonBackground(1)
    elseif progress < 1 then self:renderButtonBackground(progress) end

    if self.highlightCycle > 0 then
        local hp = self.highlightAnim:get()
        C.rect(p.x + 1, p.y + self.yOffset + 0.5, p.x + p:width() - 1, p.y + self.yOffset + bh - 0.5,
            rgba(255, 0, 0, floor(hp * 255)))
        if hp == 1 or hp == 0 then self.highlightAnim:setTarget((hp + 1) % 2, 150) end
        if hp == 0 then self.highlightCycle = (self.highlightCycle + 1) % 4 end
    end

    C.text(m.name, p.x + 3, p.y + self:textY() - hv + self.yOffset,
        m.enabled and UI.enabledColor:get() or UI.textColor:get())
    if UI.gear.value and #self.children > 0 then
        local ind = self.requestedOpen and "-" or "+"
        C.text(ind, p.x + p:width() - 4 - C.text_width(ind), p.y + self:textY() + self.yOffset, UI.textColor:get())
    end
    local status = ""
    if m.wip then status = status .. "beta " end
    if UI.binds.value and m.keybind.code ~= nil then status = status .. "[" .. key_display(m.keybind) .. "]" end
    if status ~= "" then
        C.text(status, p.x + C.text_width(m.name) + 3, p.y + self:textY() - hv + self.yOffset + 1, UI.textColor:get(), 0.5)
    end

    if self.animatedHeight > bh or self.requestedOpen then
        C.scissor_push_intersect(p.x, p.y + self.yOffset + bh, p:width() - 1, trunc(self.animatedHeight) - bh)
        for _, c in ipairs(self.children) do c:render(mx, my) end
        C.scissor_pop()
    end
    if UI.descriptions.value and self:isMouseOver(mx, my) then
        G():setTooltipText(strip_tags(m.description or ""))
    end
end
function ModuleComponent:isMouseOver(mx, my)
    local p = self.panel
    return mx > p.x and mx < p.x + p:width()
        and my > self:clampY(p.y + self.yOffset)
        and my < self:clampY(p.y + base_height() + self.yOffset)
end
function ModuleComponent:mouseClicked(mx, my, button)
    Component.mouseClicked(self, mx, my, button)
    local over = self:isMouseOver(mx, my)
    if over and G().searchText ~= "" then self:startSearchHighlight() end
    if over and button == 0 and self:leftClickEligible() then self.module:toggle() end
    if over and button == 1 then self:toggleOpen() end
    for _, c in ipairs(self.children) do c:mouseClicked(mx, my, button) end
end
function ModuleComponent:mouseScrolled(mx, my, a) for _, c in ipairs(self.children) do c:mouseScrolled(mx, my, a) end end
function ModuleComponent:mouseReleased(mx, my, b) for _, c in ipairs(self.children) do c:mouseReleased(mx, my, b) end end

-- plain button (sound / registry screens) -----------------------------------------------------------
local ButtonComponent = class(Component)
function ButtonComponent.new(panel, label)
    local o = setmetatable({}, ButtonComponent)
    Component.construct(o, panel, 0)
    o.labelFn = type(label) == "function" and label or function() return label end
    return o
end
function ButtonComponent:getLabel() return self.labelFn() end
function ButtonComponent:getHeight()
    local _, n = self:getLabel():gsub("\n", "")
    return base_height() + 9 * n + 1
end
function ButtonComponent:renderButtonBackground()
    local p = self.panel
    local bc = mul_alpha(UI.button:get(), 0.1)
    if UI.gradient.value then
        C.vgrad(p.x + 1, p.y + self.yOffset + 0.5, p:width() - 1, self:getHeight() - 0.5, bc, alpha_f(bc, 0))
    else
        C.rect(p.x + 1, p.y + self.yOffset + 0.5, p.x + p:width() - 1, p.y + self.yOffset + self:getHeight() - 0.5, UI.button:get())
    end
end
function ButtonComponent:render(mx, my)
    local i = 0
    for line in (self:getLabel() .. "\n"):gmatch("(.-)\n") do
        C.text(line, self.panel.x + 3, self.panel.y + self.yOffset + self:textY() + i * 9 + 1, WHITE)
        i = i + 1
    end
    Component.render(self, mx, my)
end

-------------------------------------------------------------------------------
-- Panel / ModuleCategoryPanel
-------------------------------------------------------------------------------
local Panel = class()
function Panel.new(name)
    local o = setmetatable({}, Panel)
    Panel.construct(o, name)
    return o
end
function Panel:construct(name)
    self.name, self.children = name, {}
    self.baseWidth = 92
    self.x, self.y, self.dragOffsetX, self.dragOffsetY = 5, 5, 0, 0
    self.expanded, self.dragging = true, false
    self.height, self.contentHeight, self.scrollOffset, self.scrollRecovery = 0, 0, 0, 0
    self.heightLimitDisabled = false
    self.expansion = Interp.new(2, true, true); self.expansion:set(1)
    self.scrollAnim = Interp.new(function() return anim_speed() * 2 end, true)
    self.topFade, self.bottomFade, self.headerAlpha = FloatAnimation.new(), FloatAnimation.new(), FloatAnimation.new()
    self.headerAlpha:set(1)
end
function Panel:width() return self.baseWidth + width_padding() end
function Panel:headerHeight() return header_height() end
function Panel:isChildVisible() return true end
function Panel:getHeightLimit()
    local gs = G() and G().guiScale or 1
    local S = Canvas.state
    local _, sh = render.screen_size()
    local U = S.scale / gs
    return trunc((sh / U - 50) / gs)
end
function Panel:updateLayout()
    local animScroll = trunc(self.scrollAnim.cur)
    local nextY = self:headerHeight() + 1 + animScroll
    for _, c in ipairs(self.children) do
        if not self:isChildVisible(c) then
            c:setYOffset(0)
        else
            c:setYOffset(nextY)
            nextY = nextY + c:getHeight()
        end
    end
    local limit = self:getHeightLimit()
    self.contentHeight = (self.expansion.cur == 0) and (self:headerHeight() + 1) or (nextY - animScroll)
    if self.heightLimitDisabled then self.height = self.contentHeight
    else self.height = min(self.contentHeight, limit) end
end
function Panel:recoverScrollOffset()
    if self.heightLimitDisabled then return end
    local minOff = min(-self.contentHeight + self.height, 0)
    local fps = Frame.fps
    local div = fps / 200 * 20
    if fps <= 40 then div = div / 2 end
    div = max(div, 0.01)
    if self.scrollOffset < minOff then
        self.scrollOffset = self.scrollOffset + trunc(min(self.scrollRecovery / div, minOff - self.scrollOffset))
        self.scrollRecovery = self.scrollRecovery + 1
    elseif self.scrollOffset > 0 then
        self.scrollOffset = self.scrollOffset - trunc(min(self.scrollRecovery / div, self.scrollOffset))
        self.scrollRecovery = self.scrollRecovery + 1
    else
        self.scrollRecovery = 0
    end
    self.scrollOffset = clamp(self.scrollOffset, minOff - 40, 40)
end
function Panel:setDragging(req)
    local g = G()
    if req and not g.panelDragging then
        g.panelDragging = true
        self.dragging = true
    else
        if g.panelDragging then g.panelDragging = false end
        self.dragging = false
    end
end
function Panel:updateDragPosition(mx, my)
    if self.dragging then
        local sw = Canvas.state.sw or 9999
        local sh = Canvas.state.sh or 9999
        self.x = trunc(clamp(mx - self.dragOffsetX, 0, sw - self:width()))
        self.y = trunc(clamp(my - self.dragOffsetY, 0, sh - self.height))
    end
end
function Panel:isMouseOver(mx, my)
    return mx >= self.x and mx <= self.x + self:width() and my >= self.y and my <= self.y + self.height
end
function Panel:isMouseOverHeader(mx, my)
    return mx >= self.x and mx <= self.x + self:width() and my >= self.y and my <= self.y + self:headerHeight()
end
function Panel:init()
    if self.expanded then for _, c in ipairs(self.children) do c:init() end end
end
function Panel:applyHeaderAlpha(c)
    local f = self.headerAlpha:get() * 0.5 + 0.5
    return { r = c.r, g = c.g, b = c.b, a = clamp(floor(c.a * f), 0, 255) }
end
function Panel:renderScrollFade(amount, top)
    local ev = self.expansion:value()
    if ev < 1 then amount = amount * ev end
    local ui = UI.color:get()
    local startC, endC = alpha_f(ui, 0), alpha_f(ui, 0.3 * amount)
    if top then startC, endC = endC, alpha_f(ui, 0) end
    if amount ~= 0 then
        C.vgrad(self.x, top and (self.y + self:headerHeight()) or (self.y + self.height * ev - 10),
            self:width(), 10.5, startC, endC)
    end
end
function Panel:render(mx, my)
    local ui = UI.color:get()
    self.expansion:setTarget(self.expanded and 1 or 0)
    local ev = self.expansion:update()
    self.scrollAnim:setTarget(self.scrollOffset)
    self.scrollAnim:update()
    self.headerAlpha:setTarget(ev > 0.25 or self:isMouseOverHeader(mx, my), 200)
    local hh = self:headerHeight()
    local hv = UI.line.value and 0 or 0.5
    C.rect(self.x, self.y, self.x + self:width(), self.y + hh + hv, self:applyHeaderAlpha(ui))
    C.text(self.name, self.x + 2, self.y + hh / 2 - 9 / 2 + hv, self:applyHeaderAlpha(WHITE))
    if ev ~= 0 then
        C.scissor_push(self.x - 1, self.y + hh, self:width() + 1, trunc(self.height * ev) + 1 - hh)
    end
    if ev > 0 and #self.children > 0 then
        C.rect(self.x, self.y + hh, self.x + self:width(), self.y + self.height + 0.5, UI.background:get())
        for _, c in ipairs(self.children) do
            if self:isChildVisible(c) then
                c:update(mx, my)
                local off = c:getYOffset()
                if off <= self.height and off + c:getHeight() >= 0 then c:render(mx, my) end
            end
        end
    end
    if ev ~= 0 then C.scissor_pop() end

    self.bottomFade:setTarget(self.scrollOffset > min(-self.contentHeight + self.height, 0), 200)
    self.topFade:setTarget(self.scrollOffset < 0, 200)
    self:renderScrollFade(self.bottomFade:get(), false)
    self:renderScrollFade(self.topFade:get(), true)
    if UI.line.value then
        local oh = trunc(self.height * ev) + 0.5
        if oh <= hh + 2 then oh = hh end
        C.outline(self.x - 1, self.y - 1, self.x + self:width(), self.y + oh, self:applyHeaderAlpha(ui))
    end
    self:recoverScrollOffset()
    self:updateLayout()
end
function Panel:mouseClicked(mx, my, button)
    if self:isMouseOverHeader(mx, my) and button == 1 then self.expanded = not self.expanded end
    if self.expanded then for _, c in ipairs(self.children) do c:mouseClicked(mx, my, button) end end
end
function Panel:mouseReleased(mx, my, button)
    if self.expanded then for _, c in ipairs(self.children) do c:mouseReleased(mx, my, button) end end
end
function Panel:mouseScrolled(mx, my, amount)
    if self.expanded then
        if self:isMouseOver(mx, my) and not self.heightLimitDisabled then
            self.scrollOffset = self.scrollOffset + trunc(amount * 20)
        end
        for _, c in ipairs(self.children) do c:mouseScrolled(mx, my, amount) end
    end
end
function Panel:keyPressed(key)
    if self.expanded then for _, c in ipairs(self.children) do c:keyPressed(key) end end
end

local CategoryPanel = class(Panel)
function CategoryPanel.new(category)
    local o = setmetatable({}, CategoryPanel)
    Panel.construct(o, capitalize(category))
    o.category = category
    local list = {}
    for _, m in ipairs(ZIO.modules) do
        if m.category == category and not m.hud then list[#list + 1] = m end
    end
    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
    for _, m in ipairs(list) do o.children[#o.children + 1] = ModuleComponent.new(m, o, 0) end
    return o
end
function CategoryPanel:init() self:updateLayout(); Panel.init(self) end
function CategoryPanel:isChildVisible(child)
    local g = G()
    if not g or g.searchText == nil then return true end
    if child.module and g.searchText ~= "" then
        local needle = normalize_layout(g.searchText)
        for _, a in ipairs(child.module:getAliases()) do
            if contains_ignore_case(a, needle) then return true end
        end
        return false
    end
    return true
end

-------------------------------------------------------------------------------
-- SCREENS (ClientScreen / ClickGuiScreen / SoundSelectionScreen / RegistrySetScreen)
-------------------------------------------------------------------------------
ZIO.screen = nil
local TRANSITION = 0.150

local function is_winter()
    if CFG.SNOW == true then return true elseif CFG.SNOW == false then return false end
    local ok, m = pcall(function() return os.date("*t").month end)
    return ok and (m == 12 or m == 1 or m == 2)
end

-- SnowflakeParticle
local Snow = {}
Snow.__index = Snow
function Snow.new()
    local o = setmetatable({}, Snow)
    o.fall = clamp(math.random(), 0.07, 0.18)
    o.scale = 0.5 + math.random() * 0.65
    o.x0 = math.random()
    o.drift = -0.033 + math.random() * 0.066
    o.ry = -0.45 + math.random() * 0.45
    return o
end
function Snow:expired() return self.ry >= 1 end
function Snow:render(sw, sh)
    local rx = self.x0 + self.ry * self.drift
    local sx = rx * sw
    local sy = self.ry * sh * 0.5 - 9 - 1
    self.ry = min(self.ry + Frame.factor(0.5) * self.fall, 1)
    if UI.snow and UI.snow.value and self.ry >= 0 then
        local op = ceil(max(255 * (1 - self.ry), 4))
        C.circle(sx + 2 * self.scale, sy + 4 * self.scale, 1.6 * self.scale, rgba(255, 255, 255, op))
    end
end

local ClientScreen = class()
function ClientScreen:construct()
    self.panels = {}
    self.particles = {}
    self.hoverX, self.hoverY = Interp.new(2.5, true), Interp.new(2.5, true)
    self.panelDragging, self.closing = false, false
    self.tooltipText, self.lastHover = "", 0
    self.transitionStart = 0
    self.parent, self.escapeCloseAllowed, self.skipOpening = nil, false, false
    self.guiScale = 1
    self:resetParticles()
end
function ClientScreen:resetParticles()
    self.particles = {}
    for i = 1, 25 do self.particles[i] = Snow.new() end
end
function ClientScreen:markHovered() self.lastHover = now() end
function ClientScreen:suppressEscapeClose() self.escapeCloseAllowed = false end
function ClientScreen:setTooltipText(t) self.tooltipText = t end
function ClientScreen:transitionOpacity()
    local o = (now() - self.transitionStart) / TRANSITION
    if self.closing then o = 1 - o end
    return clamp(o, 0, 1)
end
function ClientScreen:init()
    self.panelDragging = false
    for _, p in ipairs(self.panels) do p.dragging = false end
    self.guiScale = UI.scale.value
    self.closing = false
    for _, p in ipairs(self.panels) do p:init() end
    if self.skipOpening then
        self.transitionStart = now() - TRANSITION
        self.skipOpening = false
    else
        self.transitionStart = now()
    end
    local sw = Canvas.state.sw or 400
    local sh = Canvas.state.sh or 300
    self.hoverX:set(sw / 2); self.hoverY:set(sh / 2)
end
function ClientScreen:reset() self.lastHover = 0 end
function ClientScreen:onMouseClick() end
function ClientScreen:onMouseRelease() end
function ClientScreen:renderContents() end
function ClientScreen:onClose() end

function ClientScreen:open()
    local prev = ZIO.screen
    if prev and prev ~= self then
        if prev.parent ~= nil or true then
            self.parent = prev.parent
            prev.parent = nil
            self.skipOpening = true
        end
    else
        self.parent = nil
    end
    ZIO.set_screen(self)
end
function ClientScreen:closeWithTransition()
    if not self.closing then
        self.panelDragging = false
        self.transitionStart = now()
        if UI.module and UI.module.enabled then
            self.closing = true
            UI.module:toggle()
        end
    else
        self:finishClose()
    end
    self.closing = true
end
function ClientScreen:finishClose()
    if self.parent then
        local p = self.parent
        self.parent = nil
        p:open()
    else
        ZIO.set_screen(nil)
    end
end
function ClientScreen:tick()
    if self.closing and now() - self.transitionStart >= TRANSITION then
        for _, p in ipairs(self.panels) do p.dragging = false end
        self.panelDragging = false
        self:finishClose()
    end
end
function ClientScreen:mouseClicked(x, y, button)
    if self.closing then return end
    local dragged
    for i = #self.panels, 1, -1 do
        local p = self.panels[i]
        if p:isMouseOverHeader(x, y) and button == 0 and not dragged then
            dragged = p
            p:setDragging(true)
            p.dragOffsetX = trunc(x - p.x)
            p.dragOffsetY = trunc(y - p.y)
        end
        p:mouseClicked(x, y, button)
    end
    if dragged then
        for i, p in ipairs(self.panels) do if p == dragged then table.remove(self.panels, i) break end end
        self.panels[#self.panels + 1] = dragged
    end
    self:reset()
    self:onMouseClick(x, y, button)
end
function ClientScreen:mouseReleased(x, y, button)
    for i = #self.panels, 1, -1 do
        local p = self.panels[i]
        p:setDragging(false)
        p:mouseReleased(x, y, button)
    end
    self:onMouseRelease(x, y, button)
end
function ClientScreen:mouseScrolled(x, y, amount)
    if amount ~= 0 then
        for _, p in ipairs(self.panels) do
            if not p.dragging then p:mouseScrolled(x, y, amount) end
        end
    end
end
function ClientScreen:keyPressed(key)
    self.escapeCloseAllowed = true
    for i = #self.panels, 1, -1 do self.panels[i]:keyPressed(key) end
    if key == "Escape" and self.escapeCloseAllowed then self:closeWithTransition() end
end
function ClientScreen:resetPanelPositions()
    self:resetParticles()
    table.sort(self.panels, function(a, b)
        local oa = a.category and category_ordinal(a.category) or 100
        local ob = b.category and category_ordinal(b.category) or 100
        return oa < ob
    end)
    local x = 10
    for _, p in ipairs(self.panels) do
        p.x = x; p.y = 5
        x = x + p:width() + 3
    end
end
function ClientScreen:renderBackgroundOverlay(sw, sh)
    C.rect(0, 0, sw, sh, UI.tint:get())
    local g = UI.gradColor:get()
    C.vgrad(0, 0, sw, sh, alpha_f(g, 0), g)
end
function ClientScreen:render(mx, my)
    local sw, sh = Canvas.state.sw, Canvas.state.sh
    self.hoverX:setTarget(mx); self.hoverY:setTarget(my)
    local hx, hy = self.hoverX:update(), self.hoverY:update()
    self.tooltipText = ""
    self:renderBackgroundOverlay(sw, sh)
    if is_winter() then
        for i = #self.particles, 1, -1 do if self.particles[i]:expired() then table.remove(self.particles, i) end end
        if #self.particles < 25 then self.particles[#self.particles + 1] = Snow.new() end
        for _, s in ipairs(self.particles) do s:render(sw, sh) end
    end
    for _, p in ipairs(self.panels) do
        p:updateDragPosition(mx, my)
        p:render(mx, my)
    end
    if self.tooltipText:match("%S") then
        local lines = {}
        for l in (self.tooltipText .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
        local tw = 0
        for _, l in ipairs(lines) do tw = max(tw, C.text_width(l)) end
        local left, right = hx + 9, hx + tw + 10
        if right > sw then left, right = hx - tw - 2, hx - 1 end
        local bottom = hy - 1 + 10 * #lines
        C.rect(left, hy - 1, right, bottom, rgba(10, 10, 10, CFG.TOOLTIP_ALPHA))
        for i, l in ipairs(lines) do C.text(l, left + 1, hy + 10 * (i - 1), WHITE) end
        self.lastHover = now()
    elseif self.lastHover ~= 0 and now() > self.lastHover + 0.75 then
        self.lastHover = 0
    end
    self:renderContents(mx, my)
end

-- ClickGuiScreen ------------------------------------------------------------------------------------
local ClickGuiScreen = class(ClientScreen)
function ClickGuiScreen.new()
    local o = setmetatable({}, ClickGuiScreen)
    ClientScreen.construct(o)
    o.openModuleComponents = {}
    o.editingSetting = nil
    o.searchText, o.searchCompletion, o.searchFocused = "", "", false
    o.searchFocusAnim = FloatAnimation.new()
    o.cursorT, o.cursorVisible = now(), false
    o:buildPanels()
    return o
end
function ClickGuiScreen:buildPanels()
    self.panels = {}
    local x = 10
    for _, cat in ipairs(ZIO.categories) do
        local has = false
        for _, m in ipairs(ZIO.modules) do if m.category == cat and not m.hud then has = true end end
        if has then
            local p = CategoryPanel.new(cat)
            p.x = x
            self.panels[#self.panels + 1] = p
            x = x + p:width() + 3
        end
    end
end
function ClickGuiScreen:init()
    ClientScreen.init(self)
    self.searchText, self.searchCompletion, self.searchFocused = "", "", false
    self.openModuleComponents = self.openModuleComponents or {}
end
function ClickGuiScreen:reset()
    ClientScreen.reset(self)
    if self.searchFocused then Sink.finish(self) end
    self.searchFocused = false
    self.searchText, self.searchCompletion = "", ""
end
function ClickGuiScreen:setSearchFocus()
    self.searchFocused = true
    Sink.begin(self, self.searchText, {
        on_change = function(t) self:onSearchChanged(t) end,
        filter = function(t) return t:sub(1, 64) end,
    })
end
function ClickGuiScreen:onSearchChanged(text)
    self.searchText = text
    if text ~= "" then
        local ns = normalize_layout(text:lower())
        for _, m in ipairs(ZIO.modules) do
            if not m.hud and m.name:lower():sub(1, #ns) == ns then
                self.searchCompletion = m.name:sub(#text + 1)
                return
            end
        end
    end
    self.searchCompletion = ""
end
function ClickGuiScreen:handleSearchKey(key)
    if key == "F" then
        if ctrl_down() then
            if self.searchFocused then self:reset() else self:setSearchFocus() end
            -- the TextBox may have swallowed an 'f'; resync
            if self.searchFocused then Sink.set(self.searchText) end
        end
    elseif key == "Return" or key == "KeypadEnter" then
        local found = false
        for _, panel in ipairs(self.panels) do
            for _, el in ipairs(panel.children) do
                if el.module then
                    local completed = normalize_layout(self.searchText .. self.searchCompletion)
                    if el.module.name:lower() == completed:lower() then
                        el:setOpen(true)
                        el:startSearchHighlight()
                        found = true
                        break
                    end
                end
            end
            if found then break end
        end
        self:reset()
    elseif key == "Tab" then
        if self.searchFocused then
            Sink.set(normalize_layout(self.searchText .. self.searchCompletion))
            self:onSearchChanged(Sink.get())
        end
    elseif key == "Backspace" and ctrl_down() and self.searchFocused then
        Sink.set(""); self:onSearchChanged("")
    elseif self.searchFocused and Sink.fallback then
        Sink.key(key)
    end
end
function ClickGuiScreen:keyPressed(key)
    ClientScreen.keyPressed(self, key)
    local kb = UI.module.keybind
    if kb.code ~= nil and tostring(kb.code):lower() == key:lower() and not kb.mouse and self.escapeCloseAllowed and not self.searchFocused then
        self:closeWithTransition()
        return
    end
    self:handleSearchKey(key)
end
function ClickGuiScreen:renderContents()
    local sw, sh = Canvas.state.sw, Canvas.state.sh
    self.searchFocusAnim:setTarget(self.searchFocused, 300)
    C.rect(0, 0, sw, sh, alpha_f(BLACK, self.searchFocusAnim:get() * 0.2))
    if #self.openModuleComponents >= 3 then self.openModuleComponents[1]:setOpen(false) end
    for i = #self.openModuleComponents, 1, -1 do
        if self.openModuleComponents[i]:isClosed() then table.remove(self.openModuleComponents, i) end
    end
    if self.searchFocused then
        local t, comp = self.searchText, self.searchCompletion
        if now() - self.cursorT >= 0.5 then self.cursorVisible = not self.cursorVisible; self.cursorT = now() end
        local total = C.text_width(t .. comp .. "_")
        local x, y = sw / 2 - total / 2, sh / 2 - 9 / 2
        C.text(t, x, y, WHITE)
        local tw = C.text_width(t)
        C.text(comp, x + tw, y, rgba(170, 170, 170, 255))
        if self.cursorVisible then C.text("_", x + tw + C.text_width(comp), y, WHITE) end
    else
        local hint = "Ctrl + F to activate search"
        local col = pulse(rgba(128, 128, 128, 255), WHITE, 2000, 250)
        C.text(hint, sw - C.text_width(hint), sh - 9 - 1 - 1, col)
    end
end

-- Sound selection screen -----------------------------------------------------------------------------
local SoundSelectionScreen = class(ClientScreen)
function SoundSelectionScreen.new(setting, parentScreen)
    local o = setmetatable({}, SoundSelectionScreen)
    ClientScreen.construct(o)
    o.setting, o.parentScreen = setting, parentScreen
    local cats, order = {}, {}
    for _, s in ipairs(ZIO.sounds) do
        if s[2] ~= "" and s[1] ~= "horror" then
            if not cats[s[2]] then cats[s[2]] = {}; order[#order + 1] = s[2] end
            table.insert(cats[s[2]], s[1])
        end
    end
    -- the "none" entry lives in its own first panel like an uncategorised sound
    local idx = 0
    for _, cat in ipairs(order) do
        local panel = Panel.new(capitalize(cat))
        panel.x = panel.x + (panel:width() + 3) * idx
        idx = idx + 1
        table.sort(cats[cat])
        for _, name in ipairs(cats[cat]) do
            local b = ButtonComponent.new(panel, name)
            local base_render = b.render
            b.render = function(self, mx, my)
                if setting.value == name then
                    local p = self.panel
                    C.rect(p.x + 1, p.y + self.yOffset + 0.5, p.x + p:width() - 1, p.y + self.yOffset + self:getHeight() - 0.5, UI.color:get())
                else
                    self:renderButtonBackground()
                end
                base_render(self, mx, my)
            end
            b.mouseClicked = function(self, mx, my, button)
                if self.hovered then
                    if button == 0 then setting:set(name); o:closeWithTransition()
                    elseif button == 1 then play_sound(name, 1.0) end
                end
            end
            panel.children[#panel.children + 1] = b
        end
        o.panels[#o.panels + 1] = panel
    end
    -- "none" button
    local p0 = Panel.new("None")
    p0.x = p0.x + (p0:width() + 3) * idx
    local nb = ButtonComponent.new(p0, "none")
    nb.mouseClicked = function(self, mx, my, button)
        if self.hovered and button == 0 then setting:set("none"); o:closeWithTransition() end
    end
    p0.children[1] = nb
    o.panels[#o.panels + 1] = p0
    return o
end
function SoundSelectionScreen:closeWithTransition() self.parentScreen:open() end

-- Set selection screen (generic RegistrySetScreen) ----------------------------------------------------
local SetScreen = class(ClientScreen)
function SetScreen.new(setting, parentScreen)
    local o = setmetatable({}, SetScreen)
    ClientScreen.construct(o)
    o.setting, o.parentScreen = setting, parentScreen
    local searchSetting = new_setting("string", "Search", "")
    local available, added, extra = Panel.new("Available"), Panel.new("Added"), Panel.new("Extra")
    local function filter_ok(item)
        local q = searchSetting.value
        return q == "" or contains_ignore_case(item, q)
    end
    for _, panel in ipairs({ available, added }) do
        local adding = panel == available
        panel.isChildVisible = function(self, child)
            local sel = setting.value[child.item] and true or false
            return (sel == (not adding)) and filter_ok(child.item)
        end
        for _, item in ipairs(setting.items) do
            local b = ButtonComponent.new(panel, item)
            b.item = item
            local br = b.render
            b.render = function(self, mx, my) self:renderButtonBackground(); br(self, mx, my) end
            b.mouseClicked = function(self, mx, my, button)
                if self.hovered and button == 0 then
                    if adding then setting.value[item] = true else setting.value[item] = nil end
                    setting:set(setting.value)
                end
            end
            panel.children[#panel.children + 1] = b
        end
    end
    o.search = StringComponent.new(extra, ALWAYS_OPEN, searchSetting)
    extra.children[1] = o.search
    available.x = 10; added.x = 10 + available:width() + 3; extra.x = 10 + (available:width() + 3) * 2
    o.panels = { available, added, extra }
    return o
end
function SetScreen:keyPressed(key)
    if ctrl_down() and key == "F" then self.search:beginEditing() end
    ClientScreen.keyPressed(self, key)
end
function SetScreen:closeWithTransition() self.parentScreen:open() end

function ZIO.open_sound_screen(setting) SoundSelectionScreen.new(setting, ZIO.clickgui):open() end
function ZIO.open_set_screen(setting) SetScreen.new(setting, ZIO.clickgui):open() end

-------------------------------------------------------------------------------
-- UI module + Colors module (all original UIModule settings except Language/Games)
-------------------------------------------------------------------------------
local function build_ui_module()
    local colors = ZIO.module("Client", "Colors", "Client-wide theme colour.", { hud = false })
    ZIO.theme = colors:color("Theme", rgba(199, 148, 244, 255)):forceOpaque()
    ZIO.rainbow_period = colors:number("RainbowPeriod", 1.0, 0.1, 10.0)
    colors.enabled = true

    local m = ZIO.module("Client", "UI", "Displays the client's click gui.", { bind = CFG.TOGGLE_KEY })
    UI.module = m
    local function color(a, b, c, d) return rgba(a, b, c, d) end

    UI.reset = m:bool("Reset", true)
    UI.style = m:enum("Style", { "Plain", "Slim" }, "Plain")
    UI.animSpeed = m:number("AnimSpeed", 1.0, 0.5, 2.5)
    UI.scale = m:number("Scale", 1.0, 0.1, 2.0)
    if is_winter() then UI.snow = m:bool("Snow", true) end
    UI.descriptions = m:bool("Descriptions", true):asDependency()
    UI.settingsDesc = m:bool("Settings", true):dependsOn(UI.descriptions)
    UI.elements = m:bool("Elements", true):asGroup()
    UI.aero = m:bool("Aero", true):dependsOn(UI.elements)
    UI.gradient = m:bool("Gradient", true, { config = "ElementGradient" }):dependsOn(UI.elements)
    local el = function() return UI.elements.expanded end
    UI.line = m:bool("Line", true, { visible = el })
    UI.binds = m:bool("Binds", false, { visible = el })
    UI.gear = m:bool("Gear", true, { visible = el })

    UI.sounds = m:bool("Sounds", true):asGroup()
    local sx = function() return UI.sounds.expanded end
    UI.hover = m:bool("Hover", true, { visible = sx, dependency = true })
    UI.hoverSound = m:sound("Sound", "hover", { config = "HoverSound" }):dependsOn(UI.sounds, UI.hover)
    UI.hoverVolume = m:number("Volume", 0.5, 0, 1, { config = "HoverVolume" }):dependsOn(UI.sounds, UI.hover)
    UI.leftClick = m:bool("LeftClick", true, { visible = sx, dependency = true })
    UI.leftClickSound = m:sound("Sound", "click", { config = "LeftClickSound" }):dependsOn(UI.sounds, UI.leftClick)
    UI.leftClickVolume = m:number("Volume", 0.5, 0, 1, { config = "LeftClickVolume" }):dependsOn(UI.sounds, UI.leftClick)
    UI.rightClick = m:bool("RightClick", true, { visible = sx, dependency = true })
    UI.rightClickSound = m:sound("Sound", "rclick", { config = "RightClickSound" }):dependsOn(UI.sounds, UI.rightClick)
    UI.rightClickVolume = m:number("Volume", 0.5, 0, 1, { config = "RightClickVolume" }):dependsOn(UI.sounds, UI.rightClick)

    UI.text = m:bool("Text", false):asGroup()
    UI.textColor = m:color("TextColor", color(225, 225, 225, 255)):dependsOn(UI.text)
    UI.enabledColor = m:color("EnabledColor", color(255, 255, 255, 255)):dependsOn(UI.text)

    UI.colors = m:bool("Colors", false):asGroup()
    local cx = function() return UI.colors.expanded end
    UI.color = m:color("Color", color(199, 148, 244, 130), { visible = cx })
    UI.background = m:color("Background", color(199, 148, 244, 30), { visible = cx, config = "BgColor" })
    UI.button = m:color("Button", color(199, 148, 244, 115), { visible = cx, config = "BgButton" })
    UI.enabledBg = m:color("Enabled", color(199, 148, 244, 90), { visible = cx, config = "BgEnabled" })
    UI.tint = m:color("Tint", color(32, 13, 48, 100), { visible = cx })
    UI.gradColor = m:color("Gradient", color(199, 148, 244, 15), { visible = cx, config = "GradientColor" })

    UI.descriptions.description = nil
    m.onEnable = function() if not ZIO.opening then ZIO.open() end end
    m.onDisable = function()
        if ZIO.screen == ZIO.clickgui and ZIO.clickgui and not ZIO.clickgui.closing then
            ZIO.clickgui:closeWithTransition()
        end
    end
    UI.reset:onChange(function(v)
        if not v then UI.reset.value = true; if ZIO.clickgui then ZIO.clickgui:resetPanelPositions() end end
    end)
    UI.style:onChange(function() ZIO.pendingReset = true end)
    return m
end

-------------------------------------------------------------------------------
-- config persistence (database + json)
-------------------------------------------------------------------------------
function ZIO.save()
    if not (database and json) then return end
    local out = { modules = {}, panels = {} }
    for _, m in ipairs(ZIO.modules) do
        local e = { enabled = m.enabled, default_bind = (m == UI.module) and CFG.TOGGLE_KEY or nil, bind = { code = m.keybind.code, mode = m.keybind.mode, mouse = m.keybind.mouse }, settings = {} }
        for _, s in ipairs(m.settings) do
            local v = s.value
            if s.kind == "color" then v = { r = v.r, g = v.g, b = v.b, a = v.a, rainbow = s.rainbow, sync = s.synced }
            elseif s.kind == "set" then v = {}; for k in pairs(s.value) do v[#v + 1] = k end end
            e.settings[s.config] = v
        end
        out.modules[m.config] = e
    end
    if ZIO.clickgui then
        for _, p in ipairs(ZIO.clickgui.panels) do out.panels[p.name] = { x = p.x, y = p.y, expanded = p.expanded } end
    end
    pcall(function() database.write(CFG.SAVE_KEY, json.stringify(out)); database.flush() end)
end
function ZIO.load()
    if not (database and json) then return end
    local ok, raw = pcall(function() return database.read(CFG.SAVE_KEY) end)
    if not ok or not raw then return end
    local ok2, data = pcall(function() return type(raw) == "string" and json.parse(raw) or raw end)
    if not ok2 or type(data) ~= "table" then return end
    for _, m in ipairs(ZIO.modules) do
        local e = data.modules and data.modules[m.config]
        if e then
            if e.bind and (m ~= UI.module or e.default_bind == CFG.TOGGLE_KEY) then m.keybind.code, m.keybind.mode, m.keybind.mouse = e.bind.code, e.bind.mode or "Toggle", e.bind.mouse or false end
            for _, s in ipairs(m.settings) do
                local v = e.settings and e.settings[s.config]
                if v ~= nil then
                    if s.kind == "color" and type(v) == "table" then
                        s.rainbow, s.synced = v.rainbow or false, v.sync or false
                        s:set(rgba(v.r, v.g, v.b, v.a), true)
                    elseif s.kind == "set" and type(v) == "table" then
                        local sel = {}; for _, k in ipairs(v) do sel[k] = true end
                        s.value = sel
                    else
                        s:set(v, true)
                    end
                end
            end
            if e.enabled and m ~= UI.module then m:setEnabled(true) end
        end
    end
    ZIO.savedPanels = data.panels
end

-------------------------------------------------------------------------------
-- MAIN LOOP
-------------------------------------------------------------------------------
local prev_down = { false, false, false }

function ZIO.set_screen(s)
    local old = ZIO.screen
    ZIO.screen = s
    if s then
        local U = ZIO.unit()
        Canvas.state.sw = nil
        s:init()
        pcall(function() input.set_cursor_unlocked(true) end)
    else
        if old then old:onClose() end
        Canvas.clear()
        Sink.finish()
        pcall(function() input.set_cursor_unlocked(false) end)
        if UI.module and UI.module.enabled then UI.module:setEnabled(false, true) end
        ZIO.save()
    end
end

function ZIO.unit()
    local sw = render.screen_size()
    local need = 20
    for _, cat in ipairs(ZIO.categories) do need = need + 92 + width_padding() + 3 end
    return clamp(floor(sw / need * 2) / 2, 1, CFG.MAX_AUTO_UNIT)
end

function ZIO.open()
    if not ZIO.clickgui then return end
    ZIO.opening = true
    if not UI.module.enabled then UI.module:setEnabled(true, true) end
    ZIO.opening = false
    if ZIO.screen ~= ZIO.clickgui then ZIO.clickgui:open() end
end
function ZIO.close() if ZIO.screen then ZIO.screen:closeWithTransition() end end
function ZIO.toggle() if ZIO.screen then ZIO.close() else ZIO.open() end end

local function handle_bind(ev)
    for _, m in ipairs(ZIO.modules) do
        local kb = m.keybind
        if m ~= UI.module and kb.code ~= nil then
            local match
            if ev.mouse ~= nil then match = kb.mouse and kb.code == ev.mouse
            else match = (not kb.mouse) and kb.code == ev.name end
            if match then
                if ev.down then
                    if kb.mode == "Toggle" then m:toggle()
                    elseif kb.mode == "Hold" then m:setEnabled(true)
                    else m:setEnabled(false) end
                else
                    if kb.mode == "Hold" then m:setEnabled(false)
                    elseif kb.mode == "ReverseHold" then m:setEnabled(true) end
                end
            end
        end
    end
end

local function frame(dt)
    Frame.tick()
    local sw_px, sh_px = render.screen_size()
    -- drain input queues first
    local keys, wheel = Input.keys, Input.wheel
    Input.keys, Input.wheel = {}, 0
    -- polling fallback for the toggle key (in case key events never reach us)
    do
        local code = UI.module.keybind.code
        if code and not UI.module.keybind.mouse then
            local ok, down = pcall(function() return input.is_key_down(code) end)
            down = ok and down and true or false
            if down and not ZIO.polledDown then
                local queued = false
                for _, ev in ipairs(keys) do
                    if ev.down and ev.name and ev.name:lower() == tostring(code):lower() then queued = true end
                end
                if not queued then keys[#keys + 1] = { name = code, down = true, gpe = false } end
            end
            ZIO.polledDown = down
        end
    end
    local pending = {}
    for _, ev in ipairs(keys) do
        if ZIO.screen then
            pending[#pending + 1] = ev
        else
            local kb = UI.module.keybind
            local is_toggle = ev.down and ev.name ~= nil and kb.code ~= nil and not kb.mouse
                and ev.name:lower() == tostring(kb.code):lower()
            if is_toggle then
                local typing = false
                pcall(function() typing = input.is_typing() end)
                if not typing then ZIO.open() end
            elseif not ev.gpe then
                handle_bind(ev)
            end
        end
    end
    keys = pending
    if UI.module.enabled and not ZIO.screen and not ZIO.opening then UI.module:setEnabled(false, true) end
    if ZIO.pendingReset and ZIO.clickgui and not input.is_mouse_down(1) then
        ZIO.pendingReset = false
        ZIO.clickgui:resetPanelPositions()
        UI.reset.value = true
    end

    local scr = ZIO.screen
    if not scr then return end
    Sink.update()

    local U = ZIO.unit()
    local S = U * scr.guiScale
    local St = Canvas.state
    St.sw, St.sh = sw_px / S, sh_px / S
    local mxp, myp = input.get_mouse_position()
    local mx, my = mxp / S, myp / S

    scr:tick()
    if ZIO.screen ~= scr then return end

    for _, ev in ipairs(keys) do
        if ev.down and ev.name then
            if ev.name == "Return" or ev.name == "KeypadEnter" then ev.name = "Return" end
            scr:keyPressed(ev.name)
        elseif ev.down and ev.mouse ~= nil then
            -- mouse bind while a bind row is listening is handled by the click itself
        end
        if ZIO.screen ~= scr then return end
    end

    for b = 1, 3 do
        local down = input.is_mouse_down(b) and true or false
        if down and not prev_down[b] then scr:mouseClicked(mx, my, b - 1)
        elseif not down and prev_down[b] then scr:mouseReleased(mx, my, b - 1) end
        prev_down[b] = down
        if ZIO.screen ~= scr then return end
    end
    if wheel ~= 0 then scr:mouseScrolled(mx, my, wheel) end

    Canvas.begin_frame(S, scr:transitionOpacity())
    scr:render(trunc(mx), trunc(my))
    Canvas.end_frame()
end

function ZIO.start()
    if ZIO.started then return ZIO end
    ZIO.started = true
    assert(Drawing and Drawing.new, "ZIO ClickGUI needs the Drawing API")
    install_input()
    Sink.init()
    ZIO.clickgui = ClickGuiScreen.new()
    ZIO.load()
    if ZIO.savedPanels then
        for _, p in ipairs(ZIO.clickgui.panels) do
            local s = ZIO.savedPanels[p.name]
            if s then p.x, p.y, p.expanded = s.x or p.x, s.y or p.y, s.expanded ~= false end
        end
    end
    client.set_event_callback("paint", function(dt)
        local ok, err = pcall(frame, dt)
        if not ok then warn("[zio] frame error: " .. tostring(err)) end
    end)
    client.set_event_callback("shutdown", function() ZIO.unload() end)
    return ZIO
end

function ZIO.unload()
    pcall(ZIO.save)
    Sink.finish()
    pcall(function() if Sink.gui then Sink.gui:Destroy() end end)
    pcall(function() input.lock_cursor() end)
    Canvas.destroy()
end

-- Rebuild panels after registering more modules at runtime
function ZIO.rebuild()
    if ZIO.clickgui then ZIO.clickgui:buildPanels() end
end

build_ui_module()

-------------------------------------------------------------------------------
-- DEMO MODULES  (delete this block and register your own with ZIO.module)
-- Set ZIO_NO_DEMO = true before loading to skip.
-------------------------------------------------------------------------------
if not ZIO_NO_DEMO then
    local function log(m) return function() print("[zio] " .. m.name .. (m.enabled and " enabled" or " disabled")) end end

    local a = ZIO.module("Combat", "Example", "A module with one of every setting type.\nHover tooltips support new lines.")
    a:bool("Toggle", true):desc("A plain boolean setting.")
    a:number("Range", 4.5, 1, 8, { unit = "m" }):desc("Right-click a slider to type a value.")
    a:number("Count", 3, 1, 10, { int = true })
    a:enum("Mode", { "Smooth", "Snap", "Silent" }, "Smooth"):desc("Left-click cycles, right-click expands.")
    a:color("Tint", rgba(255, 90, 90, 200)):desc("Right-click to open the picker.")
    a:string("Label", "hello")
    a:sound("Sound", "hover")
    a:set("Targets", { "Players", "NPCs", "Pets", "Vehicles" }, { "Players" })
    a.onToggle = function(m) log(m)() end

    local grp = ZIO.module("Combat", "Grouped", "Shows boolean groups with dependent settings.")
    local g = grp:bool("Advanced", false):asDependency()
    grp:number("Delay", 50, 0, 500, { int = true, unit = "ms" }):dependsOn(g)
    grp:bool("Randomize", true):dependsOn(g)

    ZIO.module("Combat", "Another", "Placeholder.").onToggle = function(m) log(m)() end
    ZIO.module("Misc", "Notifier", "Placeholder.", { aliases = { "toast" } }):bool("Sound", true)
    ZIO.module("Render", "Watermark", "Placeholder.", { wip = true }):string("Text", "zio")
    ZIO.module("Render", "Crosshair", "Placeholder."):number("Size", 6, 1, 20, { int = true })
    ZIO.module("Movement", "Speedometer", "Placeholder."):enum("Unit", { "Studs/s", "Km/h" }, "Studs/s")
    ZIO.module("Player", "Reminders", "Placeholder."):bool("Chat", false)
    ZIO.module("Exploit", "Sandbox", "Placeholder.")

    ZIO.start()
    print("[zio] ClickGUI ready - press " .. CFG.TOGGLE_KEY)
end

return ZIO
