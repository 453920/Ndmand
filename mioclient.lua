local ZIO = (function()

local ZIO = {}
ZIO.VERSION = "1.0.0"

local CFG = {
    TOGGLE_KEY      = "P",
    MAX_AUTO_UNIT   = 2,
    FONT            = 2,
    FONT_K          = 1.0,
    Z_BASE          = 20000,
    TOOLTIP_ALPHA   = 140,
    SNOW            = "auto",
    GRAD_OPACITY    = true,
    GRAD_ANGLE_V    = 90,
    GRAD_ANGLE_H    = 0,
    SAVE_KEY        = "mioclient_clickgui",
    SOUND_MAP = {
        hover = "bip", click = "click", rclick = "pop", blip = "bip", blip2 = "ding",
        pickup = "retro", pickup2 = "ding", kaban = "bell", neverlose = "neverlose",
        css = "hit", cod = "crack", quake = "arcade", toolbox = "punch", warning = "zap",
        steam = "glass", whatsapp = "bubble", vk = "coin", icq = "sparkle",
        stalker = "metallic", bodysplat = "bonk", hl2 = "laser", horror = "bite",
    },
}
ZIO.config = CFG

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
local function alpha_f(c, f) return { r = c.r, g = c.g, b = c.b, a = clamp(floor(f * 255), 0, 255) } end
local function mul_alpha(c, f) return { r = c.r, g = c.g, b = c.b, a = clamp(floor(c.a * f), 0, 255) } end
local WHITE = rgba(255, 255, 255, 255)
local BLACK = rgba(0, 0, 0, 255)

local function lerp(a, b, t) return a + (b - a) * t end
local function lerp_color(c1, c2, t)
    return { r = floor(lerp(c1.r, c2.r, t) + 0.5), g = floor(lerp(c1.g, c2.g, t) + 0.5),
             b = floor(lerp(c1.b, c2.b, t) + 0.5), a = floor(lerp(c1.a, c2.a, t) + 0.5) }
end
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

local function hex_of(c)
    return string.format("#%02X%02X%02X%02X", c.a, c.r, c.g, c.b)
end
local function parse_hex(text)
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text:sub(1, 1) == "#" then text = text:sub(2) end
    if #text == 3 then text = text:gsub(".", function(ch) return ch .. ch end) end
    if (#text ~= 6 and #text ~= 8) or text:find("[^%x]") then return nil end
    if #text == 6 then
        return rgba(tonumber(text:sub(1, 2), 16), tonumber(text:sub(3, 4), 16), tonumber(text:sub(5, 6), 16), 255)
    end
    return rgba(tonumber(text:sub(3, 4), 16), tonumber(text:sub(5, 6), 16), tonumber(text:sub(7, 8), 16), tonumber(text:sub(1, 2), 16))
end

local function fmt_num(v)
    local s = string.format("%.4f", v)
    s = s:gsub("0+$", "")
    if s:sub(-1) == "." then s = s .. "0" end
    if s == "-0.0" then s = "0.0" end
    return s
end

local function contains_ignore_case(hay, needle)
    return hay:lower():find(needle:lower(), 1, true) ~= nil
end

local CYR = {}
do
    local ru = "йцукенгшщзхъфывапролджэячсмитьбю"
    local en = "qwertyuiop[]asdfghjkl;'zxcvbnm,."
    local i = 1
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

local Frame = { dt = 1 / 60, fps = 60, last = now() }
function Frame.tick()
    local t = now()
    local d = clamp(t - Frame.last, 0.0005, 0.25)
    Frame.last = t
    Frame.dt = d
    Frame.fps = Frame.fps * 0.9 + (1 / d) * 0.1
end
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

    function Canvas.push() St.tstack[#St.tstack + 1] = { St.tx, St.ty } end
    function Canvas.pop()
        local t = table.remove(St.tstack)
        if t then St.tx, St.ty = t[1], t[2] end
    end
    function Canvas.translate(dx, dy) St.tx = St.tx + dx; St.ty = St.ty + (dy or 0) end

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

    local function ta_of(a) return round(clamp(a * St.alpha, 0, 255)) / 255 end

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
    if self.hidden then return false end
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

function ZIO.module(category, name, description, opts)
    opts = opts or {}
    ZIO.add_category(category)
    local m = setmetatable({
        category = category, name = name, description = description or "",
        aliases = opts.aliases or {}, wip = opts.wip or false, permanent = opts.permanent or false,
        hud = opts.hud or false, adapter = opts.adapter or false, settings = {}, enabled = false,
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
function Module:sound(name, default, opts)
    return add_setting(self, new_setting("sound", name, default or "none", opts))
end
function Module:set(name, items, default, opts)
    local sel = {}
    for _, v in ipairs(default or {}) do sel[v] = true end
    local s = new_setting("set", name, sel, opts)
    s.items = items
    return add_setting(self, s)
end
function Module:key(name, default, opts)
    return add_setting(self, new_setting("key", name, default or "None", opts))
end
function Module:button(name, action, opts)
    local s = new_setting("button", name, nil, opts)
    s.action = action
    return add_setting(self, s)
end
function Module:getSetting(name)
    for _, s in ipairs(self.settings) do if s.name == name then return s end end
end
function Module:setBind(code, mouse, mode)
    self.keybind.code = code; self.keybind.mouse = mouse or false
    if mode then self.keybind.mode = mode end
end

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

local C = Canvas
local UI = {}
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
    o.optsVersion = setting.optsVersion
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
function EnumComponent:rebuildRows()
    self.rows = {}
    local y = base_height()
    for i, opt in ipairs(self.setting.options) do
        self.rows[i] = EnumRow.new(self, opt, y, i - 1)
        y = y + base_height()
    end
    self.count = #self.setting.options
    self.optsVersion = self.setting.optsVersion
    self.selectedIndex = self.setting:ordinal() - 1
    self.expanded = false
end
function EnumComponent:isMouseOver(mx, my)
    return mx > self.cachedX and mx < self.cachedX + self.panel:width()
        and my > self:clampY(self.cachedY) and my < self:clampY(self.cachedY + 11)
end
function EnumComponent:update()
    if self:isUnavailable() then return end
    if self.optsVersion ~= self.setting.optsVersion then self:rebuildRows() end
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

local KeySettingComponent = class(SettingComponent)
function KeySettingComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, KeySettingComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    o.listening = false
    return o
end
function KeySettingComponent:keyPressed(key)
    if self:isUnavailable() or not self.listening then return end
    G():suppressEscapeClose()
    self.listening = false
    if key == "Delete" or key == "Escape" or key == "Backspace" then
        self.setting:set("None")
    else
        self.setting:set(key)
    end
end
function KeySettingComponent:render(mx, my)
    if self:isUnavailable() then self.listening = false; return end
    SettingComponent.render(self, mx, my)
    self:fillBar()
    local v = tostring(self.setting.value or "None")
    local shown = self.listening and "..." or ((v == "None") and "NONE" or (v:gsub("(%l)(%u)", "%1_%2")):upper())
    local label = self.setting.name .. ": " .. shown
    self:renderWithTextScroll(label, function() self:drawLabel(label) end)
end
function KeySettingComponent:mouseClicked(mx, my, button)
    if self:isUnavailable() then self.listening = false; return end
    SettingComponent.mouseClicked(self, mx, my, button)
    if self:isMouseOver(mx, my) then
        if button == 0 then
            self.listening = not self.listening
        elseif button == 1 then
            self.listening = false
            self.setting:set("None")
        end
    elseif self.listening and button == 0 then
        self.listening = false
    end
end

local ButtonSettingComponent = class(SettingComponent)
function ButtonSettingComponent.new(panel, parentClose, setting)
    local o = setmetatable({}, ButtonSettingComponent)
    SettingComponent.construct(o, panel, parentClose, setting)
    o.pressAnim = FloatAnimation.new()
    return o
end
function ButtonSettingComponent:render(mx, my)
    if self:isUnavailable() then return end
    SettingComponent.render(self, mx, my)
    self:fillBar()
    local p = self.panel
    local name = self.setting.name
    C.text(name, p.x + p:width() / 2 - C.text_width(name) / 2,
        p.y + self:textY() - self:hoverValue() + self.yOffset, UI.textColor:get())
end
function ButtonSettingComponent:mouseClicked(mx, my, button)
    if self:isUnavailable() then return end
    SettingComponent.mouseClicked(self, mx, my, button)
    if self:isMouseOver(mx, my) and button == 0 then
        local fn = self.setting.action
        if fn then
            local ok, err = pcall(fn)
            if not ok then warn("[zio] " .. tostring(self.setting.name) .. ": " .. tostring(err)) end
        end
    end
end

local function create_setting_component(panel, parent, s)
    local k = s.kind
    if k == "key" then return KeySettingComponent.new(panel, parent, s)
    elseif k == "button" then return ButtonSettingComponent.new(panel, parent, s) end
    if k == "bool" then return BooleanComponent.new(panel, parent, s)
    elseif k == "number" then return NumberComponent.new(panel, parent, s)
    elseif k == "color" then return ColorComponent.new(panel, parent, s)
    elseif k == "string" then return StringComponent.new(panel, parent, s)
    elseif k == "enum" then return EnumComponent.new(panel, parent, s)
    elseif k == "sound" then return SoundComponent.new(panel, parent, s)
    elseif k == "set" then return SetComponent.new(panel, parent, s) end
end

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
    if over and button == 0 then
        if self:leftClickEligible() then self.module:toggle() else self:toggleOpen() end
    end
    if over and button == 1 then self:toggleOpen() end
    for _, c in ipairs(self.children) do c:mouseClicked(mx, my, button) end
end
function ModuleComponent:mouseScrolled(mx, my, a) for _, c in ipairs(self.children) do c:mouseScrolled(mx, my, a) end end
function ModuleComponent:mouseReleased(mx, my, b) for _, c in ipairs(self.children) do c:mouseReleased(mx, my, b) end end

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

ZIO.screen = nil
local TRANSITION = 0.150

local function is_winter()
    if CFG.SNOW == true then return true elseif CFG.SNOW == false then return false end
    local ok, m = pcall(function() return os.date("*t").month end)
    return ok and (m == 12 or m == 1 or m == 2)
end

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

function ZIO.save()
    if not (database and json) then return end
    local out = { modules = {}, panels = {} }
    for _, m in ipairs(ZIO.modules) do
        local e = { enabled = (not m.adapter) and m.enabled or nil, default_bind = (m == UI.module) and CFG.TOGGLE_KEY or nil, bind = { code = m.keybind.code, mode = m.keybind.mode, mouse = m.keybind.mouse }, settings = {} }
        for _, s in ipairs(m.settings) do
            local v = s.value
            if m.adapter or s.kind == "button" then
            elseif s.kind == "color" then v = { r = v.r, g = v.g, b = v.b, a = v.a, rainbow = s.rainbow, sync = s.synced }
            elseif s.kind == "set" then v = {}; for k in pairs(s.value) do v[#v + 1] = k end end
            if not (m.adapter or s.kind == "button") then e.settings[s.config] = v end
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
                local v = (not m.adapter) and e.settings and e.settings[s.config] or nil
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
            if e.enabled and m ~= UI.module and not m.adapter then m:setEnabled(true) end
        end
    end
    ZIO.savedPanels = data.panels
end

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
        if ZIO.onClose then pcall(ZIO.onClose) end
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
    local keys, wheel = Input.keys, Input.wheel
    Input.keys, Input.wheel = {}, 0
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

function ZIO.pointOverGui(px, py)
    local scr = ZIO.screen
    if not scr or not scr.panels then return false end
    local S = ZIO.unit() * (scr.guiScale or 1)
    for _, p in ipairs(scr.panels) do
        local x0, y0 = p.x * S, p.y * S
        local w, h = p:width() * S, (p.height or 0) * S
        if px >= x0 and px <= x0 + w and py >= y0 and py <= y0 + h then return true end
    end
    return false
end
function ZIO.isCapturingKey()
    local scr = ZIO.screen
    if not scr or not scr.panels then return false end
    for _, p in ipairs(scr.panels) do
        for _, mc in ipairs(p.children or {}) do
            for _, c in ipairs(mc.children or {}) do
                if c.listening then return true end
            end
        end
    end
    return scr.editingSetting ~= nil or scr.searchFocused == true
end
function ZIO.rebuild()
    if ZIO.clickgui then ZIO.clickgui:buildPanels() end
end

build_ui_module()

return ZIO
end)()
local ZioBridge = {}
do
    local syncs = {}
    local probeGui, probeFrame = nil, nil
    local ACRONYMS = {
        HC = true,
        AA = true,
        DT = true,
        HUD = true,
        ESP = true,
        FOV = true,
        UI = true,
        DMG = true,
        TP = true,
        FPS = true,
        HP = true,
    }
    local function capWord(w)
        local up = w:upper()
        if ACRONYMS[up] then
            return up
        end
        return w:sub(1, 1):upper() .. w:sub(2):lower()
    end
    local function titleCase(s)
        local words = {}
        for w in tostring(s or ""):gmatch("%S+") do
            local parts = {}
            for p in (w .. "-"):gmatch("([^%-]*)%-") do
                parts[# parts + 1] = capWord(p)
            end
            words[# words + 1] = table.concat(parts, "-")
        end
        return table.concat(words, " ")
    end
    local function toRgba(c3, a)
        return {
            r = math.floor(c3.R * 255 + 0.5),
            g = math.floor(c3.G * 255 + 0.5),
            b = math.floor(c3.B * 255 + 0.5),
            a = a or 255
        }
    end
    local function settingHandle(s)
        return {
            set = function(v, silent)
                s:set(v, silent == true)
            end,
            get = function()
                return s.value
            end,
            setVisible = function(v)
                s.hidden = (v == false)
            end,
            setOptions = function(list, newVal)
                local opts = (type(list) == "table" and # list > 0) and list or {
                    "-"
                }
                s.options = opts
                s.optsVersion = (s.optsVersion or 0) + 1
                if newVal ~= nil then
                    s.value = newVal
                end
                local found = false
                for _, o in ipairs(opts) do
                    if o == s.value then
                        found = true
                    end
                end
                if not found then
                    s.value = opts[1]
                end
            end,
        }
    end
    local function addCog(m, cog)
        if type(cog) ~= "table" then
            return
        end
        for _, entry in ipairs(cog) do
            local s = nil
            local kind = entry.kind
            if kind == "toggle" then
                s = m:bool(entry.label, entry.get() == true)
                s:onChange(function(v)
                    entry.set(v)
                end)
            elseif kind == "slider" then
                local step = tonumber(entry.step) or 1
                local cur = tonumber(entry.get()) or entry.min
                s = m:number(entry.label, cur, entry.min, entry.max, {
                    unit = entry.suffix or "",
                    int = (step >= 1 and math.floor(step) == step)
                })
                s:onChange(function(v)
                    entry.set(v)
                end)
            elseif kind == "choice" then
                s = m:enum(entry.label, entry.options, entry.get())
                s:onChange(function(v)
                    entry.set(v)
                end)
            end
            if s then
                syncs[# syncs + 1] = function()
                    local ok, v = pcall(entry.get)
                    if ok and v ~= nil then
                        s:set(v, true)
                    end
                end
            end
        end
    end
    local function newSection(tab, title)
        local sec = {
            tab = tab,
            title = tostring(title or ""),
            module = nil,
            enableMode = false,
        }
        local api = {}
        local function ensure(kind, label)
            if sec.module then
                return sec.module, false
            end
            local enableLike = false
            if kind == "toggle" then
                local l, t = tostring(label or ""):lower(), sec.title:lower()
                if l:find("enable", 1, true) or l == t or (t ~= "" and l:find(t, 1, true)) or (l ~= "" and t:find(l, 1, true)) then
                    enableLike = true
                end
            end
            sec.module = ZIO.module(tab.label, titleCase(sec.title), "", {
                permanent = not enableLike,
                adapter = true
            })
            sec.enableMode = enableLike
            return sec.module, true
        end
        function api:newToggle(label, value, cb, opts)
            local m, first = ensure("toggle", label)
            local handle
            if first and sec.enableMode then
                m:setEnabled(value == true, true)
                m.onToggle = function(_, v)
                    if cb then
                        pcall(cb, v)
                    end
                end
                handle = {
                    set = function(v, silent)
                        m:setEnabled(v == true, silent == true)
                    end,
                    get = function()
                        return m.enabled
                    end,
                    setVisible = function()
                    end,
                }
            else
                local s = m:bool(label, value == true)
                s:onChange(function(v)
                    if cb then
                        pcall(cb, v)
                    end
                end)
                handle = settingHandle(s)
            end
            addCog(m, opts and opts.cog)
            return handle
        end
        function api:newDropdown(label, options, value, cb, opts)
            local m = ensure("dropdown", label)
            local handle
            if opts and opts.multi then
                local sel = {}
                if type(value) == "table" then
                    for _, it in ipairs(options) do
                        if value[it] == true then
                            sel[# sel + 1] = it
                        end
                    end
                end
                local s = m:set(label, options, sel)
                local function fullMap(v)
                    local picked = {}
                    for _, it in ipairs(options) do
                        picked[it] = (type(v) == "table" and v[it] == true)
                    end
                    return picked
                end
                s:onChange(function(v)
                    if cb then
                        pcall(cb, fullMap(v))
                    end
                end)
                handle = {
                    set = function(v, silent)
                        local chosen = {}
                        if type(v) == "table" then
                            for _, it in ipairs(options) do
                                if v[it] == true then
                                    chosen[it] = true
                                end
                            end
                        end
                        s:set(chosen, silent == true)
                    end,
                    get = function()
                        return fullMap(s.value)
                    end,
                    setVisible = function(v)
                        s.hidden = (v == false)
                    end,
                }
            else
                local s = m:enum(label, options, value)
                s:onChange(function(v)
                    if cb then
                        pcall(cb, v)
                    end
                end)
                handle = settingHandle(s)
            end
            addCog(m, opts and opts.cog)
            return handle
        end
        function api:newSlider(label, minV, maxV, value, suffix, cb, opts)
            local m = ensure("slider", label)
            local isInt = (math.floor(minV) == minV and math.floor(maxV) == maxV and math.floor(value or minV) == (value or minV))
            local s = m:number(label, value or minV, minV, maxV, {
                unit = tostring(suffix or ""),
                int = isInt
            })
            s:onChange(function(v)
                if cb then
                    pcall(cb, v)
                end
            end)
            local handle = settingHandle(s)
            addCog(m, opts and opts.cog)
            return handle
        end
        function api:newTextbox(label, placeholder, value, cb)
            local m = ensure("textbox", label)
            local s = m:string(label, tostring(value or ""))
            s:onChange(function(v)
                if cb then
                    pcall(cb, v)
                end
            end)
            return settingHandle(s)
        end
        function api:newKeybind(label, value, cb, opts)
            local m = ensure("keybind", label)
            local s = m:key(label, tostring(value or "None"))
            s:onChange(function(v)
                if cb then
                    pcall(cb, v)
                end
            end)
            return settingHandle(s)
        end
        function api:newButton(label, cb)
            local m = ensure("button", label)
            m:button(label, cb)
            return {
                set = function()
                end,
                setVisible = function()
                end,
            }
        end
        function api:newLabel(text)
            return {
                set = function()
                end,
                setVisible = function()
                end,
            }
        end
        return api
    end
    function ZioBridge.new()
        local ui = {}
        function ui:addTab(label)
            ZIO.add_category(label)
            local tab = {
                label = label
            }
            function tab:newSection(title, side)
                return newSection(tab, title)
            end
            return tab
        end
        return ui
    end
    function ZioBridge.sync()
        for i = 1, # syncs do
            pcall(syncs[i])
        end
    end
    function ZioBridge.isOpen()
        return ZIO.screen ~= nil
    end
    function ZioBridge.isCapturing()
        local ok, v = pcall(ZIO.isCapturingKey)
        return ok and v == true
    end
    function ZioBridge.close()
        pcall(ZIO.close)
    end
    function ZioBridge.pointOver(px, py)
        local ok, v = pcall(ZIO.pointOverGui, px, py)
        return ok and v == true
    end
    function ZioBridge.getInset()
        local pg = nil
        pcall(function()
            local lp = game:GetService("Players").LocalPlayer
            pg = lp and lp:FindFirstChildOfClass("PlayerGui")
        end)
        if pg and (not probeGui or not probeGui.Parent) then
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_Probe")
                if old then
                    old:Destroy()
                end
                probeGui = Instance.new("ScreenGui")
                probeGui.Name = "Mioclient_Probe"
                probeGui.ResetOnSpawn = false
                probeGui.IgnoreGuiInset = true
                probeGui.Parent = pg
                probeFrame = Instance.new("Frame")
                probeFrame.BackgroundTransparency = 1
                probeFrame.Size = UDim2.new(0, 0, 0, 0)
                probeFrame.Parent = probeGui
            end)
        end
        if probeFrame then
            local ok, p = pcall(function()
                return probeFrame.AbsolutePosition
            end)
            if ok and p and p.X >= 0 and p.X <= 120 and p.Y >= 0 and p.Y <= 120 then
                return p.X, p.Y
            end
        end
        local gi = nil
        pcall(function()
            gi = game:GetService("GuiService"):GetGuiInset()
        end)
        if gi then
            return gi.X, gi.Y
        end
        return 0, 0
    end
    function ZioBridge.setToggleKey(k)
        local m = ZIO.ui and ZIO.ui.module
        if m and type(k) == "string" and k ~= "" and k ~= "None" then
            m:setBind(k, false)
        end
    end
    function ZioBridge.applyTheme(c3)
        if typeof(c3) ~= "Color3" or not ZIO.theme then
            return
        end
        ZIO.theme:set(toRgba(c3, 255), true)
        local ui = ZIO.ui
        for _, key in ipairs({
            "color",
            "background",
            "button",
            "enabledBg",
            "gradColor"
        }) do
            if ui[key] then
                ui[key].synced = true
            end
        end
        if ui.tint then
            ui.tint.value = {
                r = 8,
                g = 12,
                b = 20,
                a = 110
            }
        end
    end
    function ZioBridge.finish(toggleKey, accent, onClose)
        ZIO.categories = {
            "Rage",
            "Anti-Aim",
            "Visuals",
            "Misc",
            "Configs",
            "Client"
        }
        ZIO.onClose = onClose
        local ok, err = pcall(ZIO.start)
        if not ok then
            warn("[mioclient.me] gui failed to start: " .. tostring(err))
            return false
        end
        ZioBridge.setToggleKey(toggleKey)
        ZioBridge.applyTheme(accent)
        return true
    end
end

local SCRIPT_NAME = "mioclient.me"
local BUILD = "v1.2"
local BUILD_LABEL = "1.2"
local localPlayer = game:GetService("Players").LocalPlayer
local function finite(n)
    return type(n) == "number" and n == n and math.abs(n) < math.huge
end
local function roundInt(n)
    return n >= 0 and math.floor(n + 0.5) or math.ceil(n - 0.5)
end
local function trimStr(s)
    return type(s) == "string" and (s:match("^%s*(.-)%s*$") or "") or ""
end
local function isRbxFocused()
    if type(isrbxactive) == "function" then
        local ok, v = pcall(isrbxactive)
        if ok then
            return v == true
        end
    end
    return true
end
local function nowSafe()
    if type(globals) == "table" and type(globals.realtime) == "function" then
        local ok, t = pcall(globals.realtime)
        if ok and finite(t) then
            return t
        end
    end
    return os.clock and os.clock() or 0
end
local function safeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, v = pcall(fn, ...)
    if ok then
        return v
    end
    return nil
end
local function anyToVec3(a, b, c)
    if typeof(a) == "Vector3" then
        return a
    end
    if type(a) == "table" then
        a, b, c = a.X or a.x or a[1], a.Y or a.y or a[2], a.Z or a.z or a[3]
    end
    if finite(a) and finite(b) and finite(c) then
        return Vector3.new(a, b, c)
    end
    return nil
end
local function getEyePos()
    if type(client) == "table" and type(client.eye_position) == "function" then
        local ok, a, b, c = pcall(client.eye_position)
        local v = ok and anyToVec3(a, b, c) or nil
        if v then
            return v
        end
    end
    if type(entity) == "table" and type(entity.get_player_hitbox_position) == "function" then
        local ok, a, b, c = pcall(entity.get_player_hitbox_position, localPlayer, "head")
        local v = ok and anyToVec3(a, b, c) or nil
        if v then
            return v
        end
    end
    local ok, v = pcall(function()
        return workspace.CurrentCamera.CFrame.Position
    end)
    return ok and anyToVec3(v) or nil
end
local function isHoldingGrenade()
    local wep = (type(weapon) == "table") and safeCall(weapon.get_active) or nil
    if not wep and type(client) == "table" then
        wep = safeCall(client.get_weapon)
    end
    if type(wep) ~= "table" then
        return false
    end
    local s = string.lower(tostring(wep.id or "") .. " " .. tostring(wep.name or "") .. " " .. tostring(wep["type"] or "") .. " " .. tostring(wep.category or ""))
    return (s:find("grenade", 1, true) or s:find("molotov", 1, true) or s:find("incendiary", 1, true) or s:find("smoke", 1, true) or s:find("flash", 1, true) or s:find("decoy", 1, true) or s:find("utility", 1, true)) ~= nil
end
local NeverloseUI = {}
do
    local players = game:GetService("Players")
    local uis = nil
    pcall(function()
        uis = game:GetService("UserInputService")
    end)
    local ICONS = {
        crosshair = "rbxassetid://10709818534",
        aa = "rbxassetid://10734940376",
        mouse = "rbxassetid://10734898592",
        players = "rbxassetid://10747373176",
        world = "rbxassetid://10723404337",
        brush = "rbxassetid://10734910187",
        code = "rbxassetid://10709807111",
        settings = "rbxassetid://10734950309",
        configs = "rbxassetid://10723387563",
        save = "rbxassetid://10734941499",
        search = "rbxassetid://10734943674",
        chevron = "rbxassetid://10709790948",
        check = "rbxassetid://10709790644",
        sliders = "rbxassetid://10734963191",
    }
    local C = {
        WIN_RIGHT = Color3.fromRGB(8, 8, 8),
        SIDEBAR_BG = Color3.fromRGB(14, 14, 14),
        CARD_BG = Color3.fromRGB(12, 12, 12),
        CTRL_DARK = Color3.fromRGB(9, 9, 9),
        BORDER = Color3.fromRGB(28, 28, 28),
        BORDER_HOV = Color3.fromRGB(52, 52, 52),
        SAVE_BG = Color3.fromRGB(14, 14, 14),
        SAVE_HOV = Color3.fromRGB(24, 24, 24),
        BTN_ROW_BG = Color3.fromRGB(16, 16, 16),
        BTN_HOV = Color3.fromRGB(28, 28, 28),
        PILL_ACT = Color3.fromRGB(30, 30, 30),
        PILL_HOV = Color3.fromRGB(21, 21, 21),
        TRACK_OFF = Color3.fromRGB(16, 16, 16),
        TOGGLE_EDGE = Color3.fromRGB(42, 42, 42),
        SLIDER_BG = Color3.fromRGB(28, 28, 28),
        TRACK_ON = Color3.fromRGB(86, 86, 86),
        KNOB_OFF = Color3.fromRGB(115, 115, 115),
        KNOB_ON = Color3.fromRGB(255, 255, 255),
        TEXT_WHITE = Color3.fromRGB(242, 242, 242),
        TEXT_SOFT = Color3.fromRGB(206, 206, 206),
        TEXT_MUTED = Color3.fromRGB(144, 144, 144),
        TEXT_DARK = Color3.fromRGB(82, 82, 82),
        ICON_IDLE = Color3.fromRGB(130, 130, 130),
        ICON_COG = Color3.fromRGB(135, 135, 135),
        POPUP_BG = Color3.fromRGB(13, 13, 13),
        DIVIDER = Color3.fromRGB(24, 24, 24),
        WHITE = Color3.fromRGB(255, 255, 255),
        BLACK = Color3.fromRGB(0, 0, 0),
    }
    local THEMES = {
        ["Arctic Blue"] = {
            accent = Color3.fromRGB(115, 205, 255),
            trackOn = Color3.fromRGB(62, 148, 205),
            sliderFill = Color3.fromRGB(115, 205, 255),
            tabIconAct = Color3.fromRGB(145, 220, 255),
            logoEdge = Color3.fromRGB(115, 205, 255),
            logoEdgeTransp = 0.25,
        },
        ["Recurrence Mono"] = {
            accent = Color3.fromRGB(255, 255, 255),
            trackOn = Color3.fromRGB(86, 86, 86),
            sliderFill = Color3.fromRGB(110, 110, 110),
            tabIconAct = Color3.fromRGB(235, 235, 235),
            logoEdge = Color3.fromRGB(145, 152, 165),
            logoEdgeTransp = 0.42,
        },
        ["Neverlose Blue"] = {
            accent = Color3.fromRGB(0, 149, 255),
            trackOn = Color3.fromRGB(0, 120, 215),
            sliderFill = Color3.fromRGB(0, 149, 255),
            tabIconAct = Color3.fromRGB(0, 175, 255),
            logoEdge = Color3.fromRGB(0, 149, 255),
            logoEdgeTransp = 0.28,
        },
        ["Crimson"] = {
            accent = Color3.fromRGB(235, 72, 85),
            trackOn = Color3.fromRGB(190, 52, 65),
            sliderFill = Color3.fromRGB(235, 72, 85),
            tabIconAct = Color3.fromRGB(240, 88, 98),
            logoEdge = Color3.fromRGB(235, 72, 85),
            logoEdgeTransp = 0.28,
        },
        ["Mint"] = {
            accent = Color3.fromRGB(92, 224, 165),
            trackOn = Color3.fromRGB(58, 165, 118),
            sliderFill = Color3.fromRGB(92, 224, 165),
            tabIconAct = Color3.fromRGB(110, 232, 178),
            logoEdge = Color3.fromRGB(92, 224, 165),
            logoEdgeTransp = 0.28,
        },
        ["Amethyst"] = {
            accent = Color3.fromRGB(172, 118, 255),
            trackOn = Color3.fromRGB(124, 78, 205),
            sliderFill = Color3.fromRGB(172, 118, 255),
            tabIconAct = Color3.fromRGB(190, 145, 255),
            logoEdge = Color3.fromRGB(172, 118, 255),
            logoEdgeTransp = 0.26,
        },
        ["Amber Gold"] = {
            accent = Color3.fromRGB(245, 192, 72),
            trackOn = Color3.fromRGB(195, 145, 42),
            sliderFill = Color3.fromRGB(245, 192, 72),
            tabIconAct = Color3.fromRGB(255, 210, 102),
            logoEdge = Color3.fromRGB(245, 192, 72),
            logoEdgeTransp = 0.26,
        },
        ["Rose"] = {
            accent = Color3.fromRGB(244, 114, 182),
            trackOn = Color3.fromRGB(190, 74, 136),
            sliderFill = Color3.fromRGB(244, 114, 182),
            tabIconAct = Color3.fromRGB(252, 142, 200),
            logoEdge = Color3.fromRGB(244, 114, 182),
            logoEdgeTransp = 0.26,
        },
    }
    NeverloseUI.THEMES = THEMES
    local CAPTURE_KEYS = {
        "RightShift",
        "LeftShift",
        "Insert",
        "Delete",
        "Home",
        "End",
        "PageUp",
        "PageDown",
        "F1",
        "F2",
        "F3",
        "F4",
        "F5",
        "F6",
        "F7",
        "F8",
        "F9",
        "F10",
        "F11",
        "F12",
        "Q",
        "W",
        "E",
        "R",
        "T",
        "Y",
        "U",
        "I",
        "O",
        "P",
        "A",
        "S",
        "D",
        "F",
        "G",
        "H",
        "J",
        "K",
        "L",
        "Z",
        "X",
        "C",
        "V",
        "B",
        "N",
        "M",
        "Zero",
        "One",
        "Two",
        "Three",
        "Four",
        "Five",
        "Six",
        "Seven",
        "Eight",
        "Nine",
        "LeftControl",
        "RightControl",
        "LeftAlt",
        "RightAlt",
        "Tab",
        "CapsLock",
        "Backquote",
        "Minus",
        "Equals",
        "LeftBracket",
        "RightBracket",
        "Semicolon",
        "Quote",
        "Comma",
        "Period",
        "Slash",
        "Backspace",
        "Escape",
    }
    local function inRect(mx, my, x, y, w, h)
        return mx >= x and mx <= x + w and my >= y and my <= y + h
    end
    local function getScreen()
        local okC, cam = pcall(function()
            return workspace.CurrentCamera
        end)
        if okC and cam and cam.ViewportSize and finite(cam.ViewportSize.X) and finite(cam.ViewportSize.Y) and cam.ViewportSize.X > 1 and cam.ViewportSize.Y > 1 then
            return cam.ViewportSize.X, cam.ViewportSize.Y
        end
        if type(render) == "table" and type(render.screen_size) == "function" then
            local ok, w, h = pcall(render.screen_size)
            if ok and finite(w) and finite(h) and w > 0 and h > 0 then
                return w, h
            end
        end
        return 1280, 720
    end
    local function scaleInputToGui(mx, my)
        if type(render) == "table" and type(render.screen_size) == "function" then
            local okR, rw, rh = pcall(render.screen_size)
            local vw, vh = getScreen()
            if okR and finite(rw) and finite(rh) and rw > 1 and rh > 1 and vw > 1 and vh > 1 then
                if math.abs(vw - rw) > 2 or math.abs(vh - rh) > 2 then
                    return mx * (vw / rw), my * (vh / rh)
                end
            end
        end
        return mx, my
    end
    local function pollDown()
        if type(input) == "table" then
            if type(input.is_mouse_down) == "function" then
                local ok, v = pcall(input.is_mouse_down, 1)
                if ok and v == true then
                    return true
                end
            end
            if type(input.is_pointer_down) == "function" then
                local ok, v = pcall(input.is_pointer_down, 1)
                if ok and v == true then
                    return true
                end
            end
            if type(input.is_held) == "function" then
                local ok, v = pcall(input.is_held, 1)
                if ok and v == true then
                    return true
                end
            end
        end
        if uis then
            local okU, v = pcall(function()
                return uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
            end)
            if okU and v == true then
                return true
            end
        end
        return false
    end
    local function isKeyDownSafe(k)
        if type(k) ~= "string" or # k == 0 or k == "None" then
            return false
        end
        if type(input) == "table" and type(input.is_key_down) == "function" then
            local ok, v = pcall(input.is_key_down, k)
            if ok and v == true then
                return true
            end
        end
        if uis then
            local okK, kc = pcall(function()
                return Enum.KeyCode[k]
            end)
            if okK and kc then
                local ok2, v2 = pcall(function()
                    return uis:IsKeyDown(kc)
                end)
                if ok2 and v2 == true then
                    return true
                end
            end
        end
        return false
    end
    NeverloseUI.isKeyDownSafe = isKeyDownSafe
    local function isTyping()
        if uis then
            local okF, focused = pcall(function()
                return uis:GetFocusedTextBox()
            end)
            if okF and focused ~= nil then
                return true
            end
        end
        if type(input) == "table" and type(input.is_typing) == "function" then
            local ok, v = pcall(input.is_typing)
            if ok and v == true then
                return true
            end
        end
        return false
    end
    local function releaseFocusedTextBox()
        if not uis then
            return
        end
        local okF, focused = pcall(function()
            return uis:GetFocusedTextBox()
        end)
        if okF and focused then
            pcall(function()
                focused:ReleaseFocus()
            end)
        end
    end
    local function setCursor(open)
        if type(input) == "table" then
            if type(input.set_cursor_unlocked) == "function" then
                pcall(input.set_cursor_unlocked, open == true)
            elseif open and type(input.unlock_cursor) == "function" then
                pcall(input.unlock_cursor)
            elseif (not open) and type(input.lock_cursor) == "function" then
                pcall(input.lock_cursor)
            end
        end
    end
    local function getGuiParent()
        local lp = players.LocalPlayer or localPlayer
        if lp then
            local ok, pg = pcall(function()
                return lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui") or lp:WaitForChild("PlayerGui", 3)
            end)
            if ok and pg then
                return pg
            end
        end
        local okCg, cg = pcall(function()
            return game:GetService("CoreGui")
        end)
        return (okCg and cg) or nil
    end
    local function cleanupOldGuis(pg)
        if not pg then
            return
        end
        for _, name in ipairs({
            "Mioclient_UI",
            "Mioclient_EspHUD"
        }) do
            pcall(function()
                local old = pg:FindFirstChild(name)
                if old then
                    old:Destroy()
                end
            end)
        end
    end
    local function newObj(cls, props)
        local obj = Instance.new(cls)
        local par = props.Parent
        for k, v in pairs(props) do
            if k ~= "Parent" then
                pcall(function()
                    obj[k] = v
                end)
            end
        end
        if par ~= nil then
            obj.Parent = par
        end
        return obj
    end
    local function addCorner(parent, px)
        return newObj("UICorner", {
            CornerRadius = UDim.new(0, px),
            Parent = parent
        })
    end
    local function addStroke(parent, color, thickness, transp)
        return newObj("UIStroke", {
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
            Color = color or C.BORDER,
            Thickness = thickness or 1,
            Transparency = transp or 0,
            Parent = parent,
        })
    end
    local function makeIcon(parent, kind, x, y, size, color, z)
        local img = newObj("ImageLabel", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, x, 0, y),
            Size = UDim2.new(0, size, 0, size),
            Image = ICONS[kind] or ICONS.settings,
            ImageColor3 = color or C.ICON_IDLE,
            ScaleType = Enum.ScaleType.Fit,
            ZIndex = z or 5,
            Parent = parent,
        })
        return {
            img = img,
            setColor = function(col)
                img.ImageColor3 = col
            end,
        }
    end
    function NeverloseUI.create(opts)
        opts = opts or {}
        local winW, winH = 709, 584
        local sideW, topH = 162, 60
        local contentW, contentH = winW - sideW, winH - topH
        local sw, sh = getScreen()
        local winX = opts.posX or math.max(12, math.floor((sw - winW) * 0.5))
        local winY = opts.posY or math.max(12, math.floor((sh - winH) * 0.5))
        winX = math.clamp(winX, 4, math.max(4, sw - winW))
        winY = math.clamp(winY, 4, math.max(4, sh - winH))
        local uiAlive = true
        local themeName = THEMES[opts.theme] and opts.theme or "Arctic Blue"
        local theme = THEMES[themeName]
        local themeUpdaters = {}
        local connections = {}
        local activePopup = nil
        local activeSlider = nil
        local activeScrollDrag = false
        local dragWin = nil
        local capturingKey = nil
        local ignoreToggleUntil = 0
        local nextCursorCheck = 0
        local nextHoverAt = 0
        local prevMx, prevMy = - 999, - 999
        local curDotX, curDotY = - 999, - 999
        local prevDown = false
        local prevToggleDown = false
        local uisMouseHeld = false
        local uisDownAt = 0
        local uisClickQueued = false
        local cursorPref = true
        local lastClickAt = - 10
        local uisWheelAccum = 0
        local hoveredTabIdx = nil
        local hoveredWidget = nil
        local hoveredPopIdx = nil
        local hoveredTopBtn = nil
        local searchOpen = false
        local searchQuery = ""
        local uisActive = false
        local uisInitX, uisInitY = nil, nil
        local win = nil
        local rootFrame = nil
        local modalBtn = nil
        local function track(conn)
            if conn ~= nil then
                connections[# connections + 1] = conn
            end
            return conn
        end
        local function closePopup()
            if activePopup then
                releaseFocusedTextBox()
                local pop = activePopup
                activePopup = nil
                hoveredPopIdx = nil
                if pop.closeFn then
                    pcall(pop.closeFn)
                else
                    pcall(function()
                        pop.frame:Destroy()
                    end)
                end
            end
        end
        local guiParent = getGuiParent()
        cleanupOldGuis(guiParent)
        local screenGui = newObj("ScreenGui", {
            Name = "Mioclient_UI",
            ResetOnSpawn = false,
            IgnoreGuiInset = true,
            DisplayOrder = 50000,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
            Parent = guiParent,
        })
        rootFrame = newObj("Frame", {
            Active = false,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, winX, 0, winY),
            Size = UDim2.new(0, winW, 0, winH),
            ZIndex = 1,
            Parent = screenGui,
        })
        modalBtn = newObj("TextButton", {
            AutoButtonColor = false,
            Active = false,
            Modal = true,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(0, 1, 0, 1),
            Text = "",
            ZIndex = 0,
            Parent = rootFrame,
        })
        local shadowFrame = newObj("Frame", {
            Active = false,
            BackgroundColor3 = C.BLACK,
            BackgroundTransparency = 0.78,
            BorderSizePixel = 0,
            Position = UDim2.new(0, - 2, 0, - 1),
            Size = UDim2.new(1, 4, 1, 5),
            ZIndex = 0,
            Parent = rootFrame,
        })
        addCorner(shadowFrame, 9)
        local sidebar = newObj("Frame", {
            Active = false,
            BackgroundColor3 = C.SIDEBAR_BG,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(0, sideW, 0, winH),
            ZIndex = 2,
            Parent = rootFrame,
        })
        addCorner(sidebar, 7)
        newObj("Frame", {
            BackgroundColor3 = C.SIDEBAR_BG,
            BorderSizePixel = 0,
            Position = UDim2.new(1, - 8, 0, 0),
            Size = UDim2.new(0, 8, 1, 0),
            ZIndex = 2,
            Parent = sidebar,
        })
        local rightArea = newObj("Frame", {
            BackgroundColor3 = C.WIN_RIGHT,
            BorderSizePixel = 0,
            Position = UDim2.new(0, sideW, 0, 0),
            Size = UDim2.new(0, contentW, 0, winH),
            ZIndex = 2,
            Parent = rootFrame,
        })
        addCorner(rightArea, 7)
        newObj("Frame", {
            BackgroundColor3 = C.WIN_RIGHT,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(0, 8, 1, 0),
            ZIndex = 2,
            Parent = rightArea,
        })
        newObj("Frame", {
            BackgroundColor3 = C.BORDER,
            BorderSizePixel = 0,
            Position = UDim2.new(0, sideW, 0, 1),
            Size = UDim2.new(0, 1, 1, - 2),
            ZIndex = 8,
            Parent = rootFrame,
        })
        local borderOverlay = newObj("Frame", {
            Active = false,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 1, 0),
            ZIndex = 12,
            Parent = rootFrame,
        })
        addCorner(borderOverlay, 7)
        addStroke(borderOverlay, C.BORDER, 1)
        local brandText = tostring(opts.brand or "MIOCLIENT.ME")
        local brandWrap = newObj("Frame", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 8, 0, 0),
            Size = UDim2.new(0, sideW - 16, 0, topH),
            ZIndex = 4,
            Parent = sidebar,
        })
        local brandShadow = newObj("TextLabel", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 1),
            Size = UDim2.new(1, 0, 1, 0),
            Font = Enum.Font.ArialBold,
            Text = brandText,
            TextColor3 = C.BLACK,
            TextTransparency = 0.55,
            TextSize = 16,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
            ZIndex = 4,
            Parent = brandWrap,
        })
        local brandLbl = newObj("TextLabel", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(1, 0, 1, 0),
            Font = Enum.Font.ArialBold,
            Text = brandText,
            TextColor3 = C.WHITE,
            TextSize = 16,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
            ZIndex = 5,
            Parent = brandWrap,
        })
        pcall(function()
            local ff = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold, Enum.FontStyle.Normal)
            brandShadow.FontFace = ff
            brandLbl.FontFace = ff
        end)
        local brandEdge = newObj("UIStroke", {
            ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
            LineJoinMode = Enum.LineJoinMode.Round,
            Color = theme.logoEdge or theme.accent,
            Thickness = 1,
            Transparency = theme.logoEdgeTransp or 0.4,
            Parent = brandLbl,
        })
        themeUpdaters[# themeUpdaters + 1] = function(nextT)
            brandEdge.Color = nextT.logoEdge or nextT.accent
            brandEdge.Transparency = nextT.logoEdgeTransp or 0.4
        end
        local sidebarList = newObj("Frame", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 56),
            Size = UDim2.new(1, 0, 0, 474),
            ZIndex = 3,
            Parent = sidebar,
        })
        local lp = players.LocalPlayer or localPlayer
        local lpId = lp and lp.UserId or 1
        local lpName = lp and lp.Name or "User"
        local avatarFrame = newObj("Frame", {
            BackgroundColor3 = C.CTRL_DARK,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Position = UDim2.new(0, 10, 0, 542),
            Size = UDim2.new(0, 32, 0, 32),
            ZIndex = 4,
            Parent = sidebar,
        })
        newObj("UICorner", {
            CornerRadius = UDim.new(1, 0),
            Parent = avatarFrame
        })
        addStroke(avatarFrame, C.BORDER, 1)
        local avatarImg = newObj("ImageLabel", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(1, 0, 1, 0),
            Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(lpId) .. "&w=100&h=100",
            ScaleType = Enum.ScaleType.Crop,
            ZIndex = 5,
            Parent = avatarFrame,
        })
        newObj("UICorner", {
            CornerRadius = UDim.new(1, 0),
            Parent = avatarImg
        })
        newObj("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.new(0, 50, 0, 542),
            Size = UDim2.new(0, 104, 0, 15),
            Font = Enum.Font.GothamMedium,
            Text = lpName,
            TextColor3 = C.TEXT_WHITE,
            TextSize = 12,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 4,
            Parent = sidebar,
        })
        local function formatBuildRoleRich(buildStr, roleStr)
            local b = tostring(buildStr or opts.build or opts.till or "1.2")
            local r = string.lower(tostring(roleStr or opts.role or "beta"))
            if r == "free" or r == "" then
                r = "beta"
            elseif r == "vip" then
                r = "tester"
            end
            local col = "#78C8FF"
            if r == "dev" then
                col = "#FFCC48"
            elseif r == "staff" then
                col = "#73E6AF"
            elseif r == "tester" then
                col = "#C4B5FD"
            end
            return "<font color=\"#4C4A49\">Build:</font> <font color=\"#EAEAEA\">" .. b .. "</font> <font color=\"#4C4A49\">\194\183</font> <font color=\"" .. col .. "\">" .. string.upper(r) .. "</font>"
        end
        local buildRoleLbl = newObj("TextLabel", {
            BackgroundTransparency = 1,
            RichText = true,
            Position = UDim2.new(0, 50, 0, 558),
            Size = UDim2.new(0, 104, 0, 15),
            Font = Enum.Font.Gotham,
            Text = formatBuildRoleRich(opts.build or opts.till, opts.role),
            TextColor3 = C.TEXT_WHITE,
            TextSize = 10,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 4,
            Parent = sidebar,
        })
        local topbar = newObj("Frame", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 0, 0),
            Size = UDim2.new(1, 0, 0, topH),
            ZIndex = 4,
            Parent = rightArea,
        })
        newObj("Frame", {
            BackgroundColor3 = C.BORDER,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 0, 1, - 1),
            Size = UDim2.new(1, 0, 0, 1),
            ZIndex = 4,
            Parent = topbar,
        })
        local saveBtn = newObj("Frame", {
            BackgroundColor3 = C.SAVE_BG,
            BorderSizePixel = 0,
            Position = UDim2.new(0, 18, 0, 18),
            Size = UDim2.new(0, 85, 0, 24),
            ZIndex = 5,
            Parent = topbar,
        })
        addCorner(saveBtn, 5)
        local saveStroke = addStroke(saveBtn, C.BORDER, 1)
        makeIcon(saveBtn, "save", 13, 5, 14, C.TEXT_SOFT, 6)
        newObj("TextLabel", {
            BackgroundTransparency = 1,
            Position = UDim2.new(0, 34, 0, 0),
            Size = UDim2.new(0, 44, 1, 0),
            Font = Enum.Font.GothamMedium,
            Text = "Save",
            TextColor3 = C.TEXT_SOFT,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 6,
            Parent = saveBtn,
        })
        local searchWrap = newObj("Frame", {
            Visible = false,
            BackgroundColor3 = C.CTRL_DARK,
            BorderSizePixel = 0,
            Position = UDim2.new(1, - 242, 0, 18),
            Size = UDim2.new(0, 174, 0, 24),
            ZIndex = 6,
            Parent = topbar,
        })
        addCorner(searchWrap, 5)
        addStroke(searchWrap, C.BORDER, 1)
        local searchBox = newObj("TextBox", {
            BackgroundTransparency = 1,
            ClearTextOnFocus = false,
            Position = UDim2.new(0, 8, 0, 0),
            Size = UDim2.new(1, - 16, 1, 0),
            Font = Enum.Font.Gotham,
            PlaceholderText = "Search settings...",
            PlaceholderColor3 = C.TEXT_DARK,
            Text = "",
            TextColor3 = C.TEXT_WHITE,
            TextSize = 11,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 7,
            Parent = searchWrap,
        })
        local topGearIco = makeIcon(topbar, "settings", contentW - 60, 22, 16, C.ICON_IDLE, 6)
        local topSearchIco = makeIcon(topbar, "search", contentW - 34, 22, 16, C.ICON_IDLE, 6)
        local contentViewport = newObj("Frame", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            Position = UDim2.new(0, 0, 0, topH),
            Size = UDim2.new(1, 0, 1, - topH),
            ZIndex = 3,
            Parent = rightArea,
        })
        local popupLayer = newObj("Frame", {
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 1, 0),
            ZIndex = 60,
            Parent = screenGui,
        })
        local curDot = newObj("Frame", {
            Active = false,
            AnchorPoint = Vector2.new(0.5, 0.5),
            BackgroundColor3 = C.WHITE,
            BorderSizePixel = 0,
            Position = UDim2.new(0, - 50, 0, - 50),
            Size = UDim2.new(0, 6, 0, 6),
            ZIndex = 200,
            Parent = screenGui,
        })
        addCorner(curDot, 6)
        addStroke(curDot, C.BLACK, 1)
        win = {
            tabs = {},
            activeTab = 1,
            isOpen = true,
            themeName = themeName,
            toggleKey = opts.toggleKey or "RightShift",
            settingsTabIndex = opts.settingsTabIndex,
            onSave = opts.onSave,
            onPositionSaved = opts.onPositionSaved,
            onTabChanged = opts.onTabChanged,
            onThemeChanged = opts.onThemeChanged,
            sidebarCursorY = 0,
        }
        function win:getAccentColor()
            return (theme and (theme.logoEdge or theme.accent)) or Color3.fromRGB(235, 235, 235)
        end
        function win:getRect()
            if not rootFrame then
                return nil
            end
            local p, s = rootFrame.Position, rootFrame.Size
            return p.X.Offset, p.Y.Offset, s.X.Offset, s.Y.Offset
        end
        function win:isCapturingKey()
            return capturingKey ~= nil
        end
        function win:setTheme(name)
            local nextT = THEMES[name]
            if not nextT then
                return
            end
            themeName, theme = name, nextT
            win.themeName = name
            for i = 1, # themeUpdaters do
                pcall(themeUpdaters[i], theme)
            end
            win:setActiveTab(win.activeTab)
            if win.onThemeChanged then
                pcall(win.onThemeChanged, theme)
            end
        end
        function win:setToggleKey(k)
            if type(k) == "string" and # k > 0 then
                win.toggleKey = k
            end
        end
        function win:setBuildRole(buildStr, roleStr)
            if buildRoleLbl then
                pcall(function()
                    buildRoleLbl.Text = formatBuildRoleRich(buildStr, roleStr)
                end)
            end
        end
        function win:setCursorVisible(v)
            cursorPref = (v ~= false)
            curDot.Visible = win.isOpen and cursorPref
        end
        function win:setSettingsTab(tabOrIdx)
            if type(tabOrIdx) == "table" and tabOrIdx.idx then
                win.settingsTabIndex = tabOrIdx.idx
            elseif finite(tabOrIdx) then
                win.settingsTabIndex = tabOrIdx
            end
        end
        function win:setOpen(v)
            local nextOpen = (v == true)
            if win.isOpen == nextOpen then
                return
            end
            win.isOpen = nextOpen
            rootFrame.Visible = nextOpen
            curDot.Visible = nextOpen and cursorPref
            if modalBtn then
                modalBtn.Visible = nextOpen
                pcall(function()
                    modalBtn.Modal = nextOpen
                end)
            end
            if not nextOpen then
                closePopup()
                activeSlider = nil
                activeScrollDrag = false
                dragWin = nil
                uisMouseHeld = false
                uisClickQueued = false
                uisActive = false
                uisInitX, uisInitY = nil, nil
                if capturingKey then
                    pcall(capturingKey.cancel)
                    capturingKey = nil
                end
                releaseFocusedTextBox()
            else
                uisActive = false
                uisInitX, uisInitY = nil, nil
                nextCursorCheck = 0
            end
            setCursor(nextOpen)
        end
        function win:toggle()
            win:setOpen(not win.isOpen)
        end
        local function openDropdownPopup(sx, sy, swBox, optionsList, curVal, multi, onPick)
            closePopup()
            local rowH = 22
            local count = # optionsList
            local visRows = math.min(count, 8)
            local popH = visRows * rowH + 8
            local scrW, scrH = getScreen()
            local pw = math.max(swBox + 14, 122)
            local px = math.clamp(sx - 4, 6, math.max(6, scrW - pw - 6))
            local py = sy + 20
            if py + popH > scrH - 8 then
                py = math.max(8, sy - popH - 4)
            end
            local popFrame = newObj("Frame", {
                Active = true,
                BackgroundColor3 = C.POPUP_BG,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                Position = UDim2.new(0, px, 0, py),
                Size = UDim2.new(0, pw, 0, popH),
                ZIndex = 70,
                Parent = popupLayer,
            })
            addCorner(popFrame, 6)
            addStroke(popFrame, C.BORDER_HOV, 1)
            local scroll = newObj("ScrollingFrame", {
                Active = false,
                ScrollingEnabled = false,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                Position = UDim2.new(0, 4, 0, 4),
                Size = UDim2.new(1, - 8, 1, - 8),
                CanvasSize = UDim2.new(0, 0, 0, count * rowH),
                ScrollBarThickness = count > visRows and 2 or 0,
                ScrollBarImageColor3 = C.TRACK_ON,
                ZIndex = 71,
                Parent = popFrame,
            })
            local rows = {}
            local rowLabels = {}
            local checks = {}
            local function syncRowStyles()
                for i = 1, count do
                    local opt = optionsList[i]
                    local active = multi and (type(curVal) == "table" and curVal[opt] == true) or (curVal == opt)
                    rows[i].BackgroundColor3 = active and C.PILL_ACT or C.POPUP_BG
                    rowLabels[i].TextColor3 = active and C.TEXT_WHITE or C.TEXT_MUTED
                    if checks[i] then
                        checks[i].Visible = active
                        checks[i].ImageColor3 = theme.accent
                    end
                end
            end
            for i = 1, count do
                local opt = optionsList[i]
                local row = newObj("Frame", {
                    BackgroundColor3 = C.POPUP_BG,
                    BorderSizePixel = 0,
                    Position = UDim2.new(0, 0, 0, (i - 1) * rowH),
                    Size = UDim2.new(1, 0, 0, rowH),
                    ZIndex = 72,
                    Parent = scroll,
                })
                addCorner(row, 4)
                local lbl = newObj("TextLabel", {
                    BackgroundTransparency = 1,
                    Position = UDim2.new(0, 7, 0, 0),
                    Size = UDim2.new(1, multi and - 24 or - 12, 1, 0),
                    Font = Enum.Font.Gotham,
                    Text = tostring(opt),
                    TextColor3 = C.TEXT_MUTED,
                    TextSize = 11,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ZIndex = 73,
                    Parent = row,
                })
                if multi then
                    local chk = newObj("ImageLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(1, - 17, 0.5, - 5),
                        Size = UDim2.new(0, 10, 0, 10),
                        Image = ICONS.check,
                        ImageColor3 = theme.accent,
                        ScaleType = Enum.ScaleType.Fit,
                        Visible = false,
                        ZIndex = 73,
                        Parent = row,
                    })
                    checks[i] = chk
                end
                rows[i], rowLabels[i] = row, lbl
            end
            syncRowStyles()
            activePopup = {
                kind = "dropdown",
                frame = popFrame,
                scroll = scroll,
                rows = rows,
                multi = multi,
                x = px,
                y = py,
                w = pw,
                h = popH,
                rowH = rowH,
                count = count,
                scrollY = 0,
                maxScroll = math.max(0, count * rowH - visRows * rowH),
                openedAt = nowSafe(),
                armed = false,
                syncStyles = syncRowStyles,
                pickFn = function(idx)
                    local opt = optionsList[idx]
                    if not opt then
                        return
                    end
                    if multi then
                        curVal[opt] = not curVal[opt]
                        syncRowStyles()
                        onPick(curVal)
                    else
                        curVal = opt
                        closePopup()
                        onPick(curVal)
                    end
                end,
            }
        end
        local function openCogPopup(sx, sy, titleText, itemsSpec)
            closePopup()
            if type(itemsSpec) ~= "table" or # itemsSpec == 0 then
                return
            end
            local pw = 224
            local totalH = 27
            for i = 1, # itemsSpec do
                totalH = totalH + ((itemsSpec[i].kind == "slider") and 34 or 26)
            end
            local popH = totalH + 8
            local scrW, scrH = getScreen()
            local px = math.clamp(sx - pw + 18, 8, math.max(8, scrW - pw - 8))
            local py = sy + 20
            if py + popH > scrH - 8 then
                py = math.max(8, sy - popH - 6)
            end
            local popFrame = newObj("Frame", {
                Active = true,
                BackgroundColor3 = C.POPUP_BG,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                Position = UDim2.new(0, px, 0, py),
                Size = UDim2.new(0, pw, 0, popH),
                ZIndex = 70,
                Parent = popupLayer,
            })
            addCorner(popFrame, 7)
            addStroke(popFrame, C.BORDER_HOV, 1)
            newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 10, 0, 5),
                Size = UDim2.new(1, - 20, 0, 16),
                Font = Enum.Font.GothamMedium,
                Text = tostring(titleText or "Settings"),
                TextColor3 = C.TEXT_DARK,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 72,
                Parent = popFrame,
            })
            newObj("Frame", {
                BackgroundColor3 = C.DIVIDER,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 10, 0, 23),
                Size = UDim2.new(1, - 20, 0, 1),
                ZIndex = 72,
                Parent = popFrame,
            })
            local rows = {}
            local curY = 27
            for i = 1, # itemsSpec do
                local it = itemsSpec[i]
                local isSlider = (it.kind == "slider")
                local rowH = isSlider and 34 or 26
                local ry = curY
                curY = curY + rowH
                local rowBg = newObj("Frame", {
                    BackgroundTransparency = 1,
                    BorderSizePixel = 0,
                    Position = UDim2.new(0, 6, 0, ry),
                    Size = UDim2.new(1, - 12, 0, rowH),
                    ZIndex = 72,
                    Parent = popFrame,
                })
                if isSlider then
                    local minV = tonumber(it.min) or 0
                    local maxV = tonumber(it.max) or 100
                    local stepV = tonumber(it.step) or 1
                    if stepV <= 0 then
                        stepV = 1
                    end
                    local allowNeg = (minV < 0)
                    local allowDec = (stepV ~= math.floor(stepV))
                    newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 4, 0, 1),
                        Size = UDim2.new(1, - 62, 0, 15),
                        Font = Enum.Font.Gotham,
                        Text = tostring(it.label or ""),
                        TextColor3 = C.TEXT_WHITE,
                        TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        ZIndex = 73,
                        Parent = rowBg,
                    })
                    local valPill = newObj("Frame", {
                        BackgroundColor3 = C.CTRL_DARK,
                        BorderSizePixel = 0,
                        Position = UDim2.new(1, - 56, 0, 1),
                        Size = UDim2.new(0, 52, 0, 15),
                        ZIndex = 73,
                        Parent = rowBg,
                    })
                    addCorner(valPill, 4)
                    local valPillSt = addStroke(valPill, C.BORDER, 1)
                    local valTb = newObj("TextBox", {
                        BackgroundTransparency = 1,
                        ClearTextOnFocus = false,
                        Size = UDim2.new(1, - 4, 1, 0),
                        Position = UDim2.new(0, 2, 0, 0),
                        Font = Enum.Font.GothamMedium,
                        Text = "",
                        TextColor3 = C.TEXT_WHITE,
                        TextSize = 10,
                        TextXAlignment = Enum.TextXAlignment.Center,
                        ZIndex = 74,
                        Parent = valPill,
                    })
                    local trackPad = 4
                    local trackW = (pw - 12) - trackPad * 2
                    local track = newObj("Frame", {
                        BackgroundColor3 = C.SLIDER_BG,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, trackPad, 0, 21),
                        Size = UDim2.new(0, trackW, 0, 4),
                        ZIndex = 73,
                        Parent = rowBg,
                    })
                    addCorner(track, 2)
                    local fill = newObj("Frame", {
                        BackgroundColor3 = theme.sliderFill or theme.accent,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 0, 0, 0),
                        Size = UDim2.new(0, 0, 1, 0),
                        ZIndex = 74,
                        Parent = track,
                    })
                    addCorner(fill, 2)
                    local knob = newObj("Frame", {
                        AnchorPoint = Vector2.new(0.5, 0.5),
                        BackgroundColor3 = C.WHITE,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 0, 0.5, 0),
                        Size = UDim2.new(0, 10, 0, 10),
                        ZIndex = 75,
                        Parent = track,
                    })
                    addCorner(knob, 5)
                    local editingCogVal = false
                    local filteringCogVal = false
                    local function sanitizeNumText(txt)
                        local out = {}
                        local hasDot = false
                        for idx = 1, # txt do
                            local ch = txt:sub(idx, idx)
                            if ch >= "0" and ch <= "9" then
                                out[# out + 1] = ch
                            elseif allowNeg and ch == "-" and # out == 0 then
                                out[# out + 1] = ch
                            elseif allowDec and (ch == "." or ch == ",") and not hasDot then
                                hasDot = true
                                out[# out + 1] = "."
                            end
                        end
                        return table.concat(out)
                    end
                    local function refreshSlider()
                        local cur = math.clamp(tonumber(it.get()) or minV, minV, maxV)
                        local alpha = (maxV > minV) and math.clamp((cur - minV) / (maxV - minV), 0, 1) or 0
                        local fillPx = math.floor(alpha * trackW + 0.5)
                        fill.Size = UDim2.new(0, fillPx, 1, 0)
                        knob.Position = UDim2.new(0, fillPx, 0.5, 0)
                        if not editingCogVal then
                            filteringCogVal = true
                            valTb.Text = tostring(cur) .. tostring(it.suffix or "")
                            filteringCogVal = false
                        end
                    end
                    refreshSlider()
                    valTb.Focused:Connect(function()
                        editingCogVal = true
                        valPillSt.Color = theme.accent
                        filteringCogVal = true
                        valTb.Text = tostring(tonumber(it.get()) or minV)
                        filteringCogVal = false
                    end)
                    valTb:GetPropertyChangedSignal("Text"):Connect(function()
                        if not editingCogVal or filteringCogVal then
                            return
                        end
                        local clean = sanitizeNumText(valTb.Text or "")
                        if clean ~= valTb.Text then
                            filteringCogVal = true
                            valTb.Text = clean
                            filteringCogVal = false
                        end
                    end)
                    valTb.FocusLost:Connect(function()
                        if not editingCogVal then
                            return
                        end
                        editingCogVal = false
                        valPillSt.Color = C.BORDER
                        local num = tonumber(valTb.Text)
                        if num and finite(num) then
                            local snapped = minV + math.floor((num - minV) / stepV + 0.5) * stepV
                            if allowDec then
                                snapped = math.floor(snapped * 100 + 0.5) / 100
                            end
                            snapped = math.clamp(snapped, minV, maxV)
                            if snapped ~= tonumber(it.get()) then
                                it.set(snapped)
                            end
                        end
                        refreshSlider()
                    end)
                    local trackScreenX = px + 6 + trackPad
                    local function applyX(mx)
                        local alpha = math.clamp((mx - trackScreenX) / math.max(1, trackW), 0, 1)
                        local raw = minV + alpha * (maxV - minV)
                        local snapped = minV + math.floor((raw - minV) / stepV + 0.5) * stepV
                        if allowDec then
                            snapped = math.floor(snapped * 100 + 0.5) / 100
                        end
                        snapped = math.clamp(snapped, minV, maxV)
                        if snapped ~= tonumber(it.get()) then
                            it.set(snapped)
                        end
                        refreshSlider()
                    end
                    rows[i] = {
                        kind = "slider",
                        y = py + ry,
                        h = rowH,
                        valX = px + pw - 62,
                        valTb = valTb,
                        applyX = applyX,
                        onClick = function(mx)
                            applyX(mx)
                        end,
                    }
                else
                    newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 4, 0, 0),
                        Size = UDim2.new(0, 128, 1, 0),
                        Font = Enum.Font.Gotham,
                        Text = tostring(it.label or ""),
                        TextColor3 = C.TEXT_WHITE,
                        TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        ZIndex = 73,
                        Parent = rowBg,
                    })
                    local pill = newObj("Frame", {
                        BackgroundColor3 = C.CTRL_DARK,
                        BorderSizePixel = 0,
                        Position = UDim2.new(1, - 76, 0.5, - 8),
                        Size = UDim2.new(0, 72, 0, 16),
                        ZIndex = 73,
                        Parent = rowBg,
                    })
                    addCorner(pill, 4)
                    addStroke(pill, C.BORDER, 1)
                    local pillTxt = newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 1, 0),
                        Font = Enum.Font.Gotham,
                        Text = "",
                        TextColor3 = C.TEXT_SOFT,
                        TextSize = 10,
                        ZIndex = 74,
                        Parent = pill,
                    })
                    local function refreshItem()
                        if it.kind == "toggle" then
                            local on = it.get() == true
                            pill.BackgroundColor3 = on and theme.trackOn or C.CTRL_DARK
                            pillTxt.Text = on and "ON" or "OFF"
                            pillTxt.TextColor3 = on and C.TEXT_WHITE or C.TEXT_MUTED
                        elseif it.kind == "choice" then
                            pillTxt.Text = tostring(it.get() or "")
                        end
                    end
                    refreshItem()
                    rows[i] = {
                        kind = it.kind,
                        y = py + ry,
                        h = rowH,
                        onClick = function()
                            if it.kind == "toggle" then
                                it.set(not (it.get() == true))
                            elseif it.kind == "choice" and type(it.options) == "table" and # it.options > 0 then
                                local cur = it.get()
                                local nextI = 1
                                for k = 1, # it.options do
                                    if it.options[k] == cur then
                                        nextI = (k % # it.options) + 1;
                                        break
                                    end
                                end
                                it.set(it.options[nextI])
                            end
                            refreshItem()
                        end,
                    }
                end
            end
            activePopup = {
                kind = "cog",
                frame = popFrame,
                rows = rows,
                x = px,
                y = py,
                w = pw,
                h = popH,
                openedAt = nowSafe(),
                armed = false,
            }
        end
        function win:setActiveTab(idx)
            if not win.tabs[idx] then
                return
            end
            closePopup()
            activeSlider = nil
            activeScrollDrag = false
            win.activeTab = idx
            hoveredTabIdx = nil
            for i = 1, # win.tabs do
                local t = win.tabs[i]
                local act = (i == idx)
                t.page.Visible = act
                t.pill.BackgroundColor3 = C.PILL_ACT
                t.pill.BackgroundTransparency = act and 0 or 1
                t.textLbl.TextColor3 = act and C.TEXT_WHITE or C.TEXT_MUTED
                if t.icon then
                    t.icon.setColor(act and theme.tabIconAct or C.ICON_IDLE)
                end
            end
            if win.onTabChanged then
                pcall(win.onTabChanged, idx)
            end
        end
        function win:addCategory(catTitle)
            local cy = win.sidebarCursorY
            if cy > 0 then
                cy = cy + 10
            end
            newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 16, 0, cy),
                Size = UDim2.new(0, 132, 0, 14),
                Font = Enum.Font.Gotham,
                Text = tostring(catTitle or ""),
                TextColor3 = C.TEXT_DARK,
                TextSize = 11,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 4,
                Parent = sidebarList,
            })
            win.sidebarCursorY = cy + 20
        end
        function win:addTab(labelText, iconKind)
            local idx = # win.tabs + 1
            local slotY = win.sidebarCursorY
            win.sidebarCursorY = slotY + 29
            local pill = newObj("Frame", {
                BackgroundColor3 = C.PILL_ACT,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 9, 0, slotY),
                Size = UDim2.new(0, 143, 0, 26),
                ZIndex = 4,
                Parent = sidebarList,
            })
            addCorner(pill, 8)
            local ico = makeIcon(pill, iconKind or "crosshair", 10, 6, 14, C.ICON_IDLE, 5)
            local txt = newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 32, 0, 0),
                Size = UDim2.new(0, 104, 1, 0),
                Font = Enum.Font.GothamMedium,
                Text = tostring(labelText or "Tab"),
                TextColor3 = C.TEXT_MUTED,
                TextSize = 12,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 5,
                Parent = pill,
            })
            local page = newObj("ScrollingFrame", {
                Active = false,
                ScrollingEnabled = false,
                Visible = false,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ClipsDescendants = true,
                Position = UDim2.new(0, 0, 0, 0),
                Size = UDim2.new(1, 0, 1, 0),
                CanvasSize = UDim2.new(0, 0, 0, 0),
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = C.TRACK_ON,
                ZIndex = 3,
                Parent = contentViewport,
            })
            local tabObj
            tabObj = {
                idx = idx,
                label = labelText,
                slotY = 56 + slotY,
                pill = pill,
                icon = ico,
                textLbl = txt,
                page = page,
                sections = {},
                scrollY = 0,
                lastNativeY = 0,
                maxScroll = 0,
                setLabel = function(s)
                    txt.Text = tostring(s or "")
                    tabObj.label = txt.Text
                end,
            }
            local function relayoutTab()
                local colY = {
                    left = 14,
                    right = 14
                }
                for s = 1, # tabObj.sections do
                    local sec = tabObj.sections[s]
                    if sec.visible then
                        local side = sec.side
                        local yTop = colY[side]
                        local relX = (side == "right") and 282 or 18
                        local headerY = yTop
                        local cardY = headerY + 19
                        local totalH = 3
                        local visCount = 0
                        for k = 1, # sec.widgets do
                            local w = sec.widgets[k]
                            if w.visible then
                                visCount = visCount + 1
                                if visCount > 1 then
                                    totalH = totalH + 1
                                end
                                w._relY = totalH
                                w.wrap.Position = UDim2.new(0, 0, 0, totalH)
                                w.wrap.Visible = true
                                if w.divider then
                                    w.divider.Visible = (visCount > 1)
                                end
                                totalH = totalH + w._h
                            else
                                w.wrap.Visible = false
                                if w.divider then
                                    w.divider.Visible = false
                                end
                            end
                        end
                        local cardH = math.max(36, totalH + 3)
                        if searchQuery ~= "" and visCount == 0 then
                            sec._rendered = false
                            sec.headerLbl.Visible = false
                            sec.card.Visible = false
                        else
                            sec._rendered = true
                            sec.relX, sec.cardY, sec.w, sec.h = relX, cardY, 246, cardH
                            sec.headerLbl.Position = UDim2.new(0, relX + 13, 0, headerY + 2)
                            sec.headerLbl.Visible = true
                            sec.card.Position = UDim2.new(0, relX, 0, cardY)
                            sec.card.Size = UDim2.new(0, 246, 0, cardH)
                            sec.card.Visible = true
                            colY[side] = cardY + cardH + 14
                        end
                    else
                        sec._rendered = false
                        sec.headerLbl.Visible = false
                        sec.card.Visible = false
                    end
                end
                local needH = math.max(colY.left, colY.right) + 6
                tabObj.maxScroll = math.max(0, needH - contentH)
                page.CanvasSize = UDim2.new(0, 0, 0, needH)
                if tabObj.scrollY > tabObj.maxScroll then
                    tabObj.scrollY = tabObj.maxScroll
                    tabObj.lastNativeY = tabObj.maxScroll
                    pcall(function()
                        page.CanvasPosition = Vector2.new(0, tabObj.scrollY)
                    end)
                end
            end
            tabObj.relayout = relayoutTab
            function tabObj:newSection(secTitle, side)
                local sideKey = (type(side) == "string" and string.lower(side) == "right") and "right" or "left"
                local relX = (sideKey == "right") and 282 or 18
                local headerLbl = newObj("TextLabel", {
                    BackgroundTransparency = 1,
                    Position = UDim2.new(0, relX + 13, 0, 16),
                    Size = UDim2.new(0, 220, 0, 14),
                    Font = Enum.Font.GothamMedium,
                    Text = string.upper(tostring(secTitle or "SECTION")),
                    TextColor3 = C.TEXT_DARK,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ZIndex = 4,
                    Parent = page,
                })
                local card = newObj("Frame", {
                    BackgroundColor3 = C.CARD_BG,
                    BorderSizePixel = 0,
                    Position = UDim2.new(0, relX, 0, 34),
                    Size = UDim2.new(0, 246, 0, 36),
                    ZIndex = 4,
                    Parent = page,
                })
                addCorner(card, 8)
                addStroke(card, C.BORDER, 1)
                local secObj
                secObj = {
                    side = sideKey,
                    visible = true,
                    _rendered = true,
                    headerLbl = headerLbl,
                    card = card,
                    relX = relX,
                    cardY = 34,
                    w = 246,
                    h = 36,
                    widgets = {},
                    setTitle = function(s)
                        headerLbl.Text = string.upper(tostring(s or ""))
                    end,
                    setVisible = function(v)
                        secObj.visible = (v == true);
                        relayoutTab()
                    end,
                }
                local function registerWidget(w)
                    w._userVis = (w.visible ~= false)
                    w._matchVis = true
                    w.visible = w._userVis
                    secObj.widgets[# secObj.widgets + 1] = w
                    relayoutTab()
                    w.setVisible = function(v)
                        local nv = (v == true)
                        if w._userVis ~= nv then
                            w._userVis = nv
                            w.visible = w._userVis and w._matchVis
                            relayoutTab()
                        end
                    end
                    return w
                end
                local function makeRowContainer(labelStr, rowH, rightLimitX)
                    local wrap = newObj("Frame", {
                        BackgroundTransparency = 1,
                        BorderSizePixel = 0,
                        ClipsDescendants = false,
                        Position = UDim2.new(0, 0, 0, 0),
                        Size = UDim2.new(1, 0, 0, rowH),
                        ZIndex = 5,
                        Parent = card,
                    })
                    local div = newObj("Frame", {
                        BackgroundColor3 = C.DIVIDER,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 13, 0, - 1),
                        Size = UDim2.new(0, 220, 0, 1),
                        Visible = false,
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    local lbl = newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 13, 0, 0),
                        Size = UDim2.new(0, (rightLimitX or 116) - 13, 1, 0),
                        Font = Enum.Font.Gotham,
                        Text = tostring(labelStr or ""),
                        TextColor3 = C.TEXT_WHITE,
                        TextSize = 13,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    return wrap, div, lbl
                end
                function secObj:newToggle(name, def, cb, wOpts)
                    wOpts = wOpts or {}
                    local hasCog = type(wOpts.cog) == "table" and # wOpts.cog > 0
                    local val = (def == true)
                    local hovered = false
                    local wrap, div, lbl = makeRowContainer(name, 30, hasCog and 180 or 200)
                    local cogIco = nil
                    if hasCog then
                        cogIco = makeIcon(wrap, "settings", 185, 9, 12, C.ICON_COG, 6)
                    end
                    local track = newObj("Frame", {
                        BackgroundColor3 = C.TRACK_OFF,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 208, 0, 8),
                        Size = UDim2.new(0, 25, 0, 14),
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    addCorner(track, 14)
                    local trackSt = addStroke(track, C.TOGGLE_EDGE, 1)
                    local knob = newObj("Frame", {
                        BackgroundColor3 = C.KNOB_OFF,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 2, 0, 2),
                        Size = UDim2.new(0, 10, 0, 10),
                        ZIndex = 7,
                        Parent = track,
                    })
                    addCorner(knob, 10)
                    local function render()
                        if val then
                            track.BackgroundColor3 = theme.trackOn
                            trackSt.Transparency = 1
                            knob.BackgroundColor3 = C.KNOB_ON
                            knob.Position = UDim2.new(0, 13, 0, 2)
                        else
                            track.BackgroundColor3 = hovered and C.BTN_HOV or C.TRACK_OFF
                            trackSt.Transparency = 0
                            trackSt.Color = hovered and C.BORDER_HOV or C.TOGGLE_EDGE
                            knob.BackgroundColor3 = hovered and C.TEXT_SOFT or C.KNOB_OFF
                            knob.Position = UDim2.new(0, 2, 0, 2)
                        end
                        if cogIco then
                            cogIco.setColor(hovered and C.TEXT_SOFT or C.ICON_COG)
                        end
                    end
                    render()
                    themeUpdaters[# themeUpdaters + 1] = render
                    local function setVal(v, silent)
                        val = (v == true)
                        render()
                        if not silent and cb then
                            pcall(cb, val)
                        end
                    end
                    local w
                    w = {
                        kind = "toggle",
                        label = tostring(name or ""),
                        visible = true,
                        wrap = wrap,
                        divider = div,
                        _h = 30,
                        hasCog = hasCog,
                        cogX = 181,
                        cogW = 19,
                        openCog = function(sx, sy)
                            openCogPopup(sx, sy, name, wOpts.cog)
                        end,
                        setHover = function(h)
                            hovered = h;
                            render()
                        end,
                        get = function()
                            return val
                        end,
                        set = setVal,
                        setText = function(s)
                            lbl.Text = tostring(s or "");
                            w.label = lbl.Text
                        end,
                        onClick = function()
                            setVal(not val, false)
                        end,
                    }
                    return registerWidget(w)
                end
                function secObj:newSlider(name, minV, maxV, def, suffix, cb, wOpts)
                    wOpts = wOpts or {}
                    local hasCog = type(wOpts.cog) == "table" and # wOpts.cog > 0
                    local sMin, sMax = tonumber(minV) or 0, tonumber(maxV) or 100
                    local val = math.clamp(roundInt(tonumber(def) or sMin), sMin, sMax)
                    local suf = tostring(suffix or "")
                    local hovered = false
                    local labelEndX = hasCog and 107 or 118
                    local trackX = hasCog and 131 or 124
                    local trackW = 191 - trackX
                    local wrap, div, lbl = makeRowContainer(name, 30, labelEndX)
                    local cogIco = nil
                    if hasCog then
                        cogIco = makeIcon(wrap, "settings", 112, 9, 12, C.ICON_COG, 6)
                    end
                    local barBg = newObj("Frame", {
                        BackgroundColor3 = C.SLIDER_BG,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, trackX, 0, 14),
                        Size = UDim2.new(0, trackW, 0, 3),
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    addCorner(barBg, 4)
                    local barFill = newObj("Frame", {
                        BackgroundColor3 = theme.sliderFill,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 0, 0, 0),
                        Size = UDim2.new(0, 0, 1, 0),
                        ZIndex = 7,
                        Parent = barBg,
                    })
                    addCorner(barFill, 4)
                    local dot = newObj("Frame", {
                        BackgroundColor3 = C.KNOB_ON,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 0, 0.5, - 4),
                        Size = UDim2.new(0, 9, 0, 9),
                        ZIndex = 8,
                        Parent = barBg,
                    })
                    addCorner(dot, 9)
                    local valBox = newObj("Frame", {
                        BackgroundColor3 = C.CTRL_DARK,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 197, 0, 6),
                        Size = UDim2.new(0, 36, 0, 17),
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    addCorner(valBox, 4)
                    local valSt = addStroke(valBox, C.BORDER, 1)
                    local valTb = newObj("TextBox", {
                        BackgroundTransparency = 1,
                        ClearTextOnFocus = false,
                        Position = UDim2.new(0, 2, 0, 0),
                        Size = UDim2.new(1, - 4, 1, 0),
                        Font = Enum.Font.Gotham,
                        Text = "",
                        TextColor3 = C.TEXT_WHITE,
                        TextSize = 11,
                        TextXAlignment = Enum.TextXAlignment.Center,
                        ZIndex = 7,
                        Parent = valBox,
                    })
                    local editingVal = false
                    local filteringVal = false
                    local allowNeg = (sMin < 0)
                    local function render()
                        local span = math.max(1, sMax - sMin)
                        local pct = math.clamp((val - sMin) / span, 0, 1)
                        local fw = math.floor(trackW * pct + 0.5)
                        barFill.BackgroundColor3 = theme.sliderFill
                        barFill.Size = UDim2.new(0, fw, 1, 0)
                        dot.Position = UDim2.new(0, math.clamp(fw - 4, - 2, trackW - 7), 0.5, - 4)
                        if not editingVal then
                            filteringVal = true
                            valTb.Text = tostring(val) .. suf
                            filteringVal = false
                        end
                        valSt.Color = editingVal and theme.accent or (hovered and C.BORDER_HOV or C.BORDER)
                        if cogIco then
                            cogIco.setColor(hovered and C.TEXT_SOFT or C.ICON_COG)
                        end
                    end
                    render()
                    themeUpdaters[# themeUpdaters + 1] = render
                    track(valTb.Focused:Connect(function()
                        editingVal = true
                        valSt.Color = theme.accent
                        filteringVal = true
                        valTb.Text = tostring(val)
                        filteringVal = false
                    end))
                    track(valTb:GetPropertyChangedSignal("Text"):Connect(function()
                        if not editingVal or filteringVal then
                            return
                        end
                        local raw = valTb.Text or ""
                        local out = {}
                        for idx = 1, # raw do
                            local ch = raw:sub(idx, idx)
                            if ch >= "0" and ch <= "9" then
                                out[# out + 1] = ch
                            elseif allowNeg and ch == "-" and # out == 0 then
                                out[# out + 1] = ch
                            end
                        end
                        local clean = table.concat(out)
                        if clean ~= raw then
                            filteringVal = true
                            valTb.Text = clean
                            filteringVal = false
                        end
                    end))
                    track(valTb.FocusLost:Connect(function()
                        if not editingVal then
                            return
                        end
                        editingVal = false
                        local num = tonumber(valTb.Text)
                        if num and finite(num) then
                            local nextV = math.clamp(roundInt(num), sMin, sMax)
                            if nextV ~= val then
                                val = nextV
                                render()
                                if cb then
                                    pcall(cb, val)
                                end
                                return
                            end
                        end
                        render()
                    end))
                    local function applyScreenX(mx, secScreenX)
                        local bx = secScreenX + trackX
                        local pct = math.clamp((mx - bx) / math.max(1, trackW), 0, 1)
                        local nextV = math.clamp(roundInt(sMin + (sMax - sMin) * pct), sMin, sMax)
                        if nextV ~= val then
                            val = nextV
                            render()
                            if cb then
                                pcall(cb, val)
                            end
                        end
                    end
                    local w
                    w = {
                        kind = "slider",
                        label = tostring(name or ""),
                        visible = true,
                        wrap = wrap,
                        divider = div,
                        _h = 30,
                        trackX = trackX,
                        trackW = trackW,
                        valTb = valTb,
                        hasCog = hasCog,
                        cogX = 108,
                        cogW = 17,
                        openCog = function(sx, sy)
                            openCogPopup(sx, sy, name, wOpts.cog)
                        end,
                        applyX = applyScreenX,
                        setHover = function(h)
                            hovered = h;
                            render()
                        end,
                        get = function()
                            return val
                        end,
                        set = function(v, silent)
                            local num = tonumber(v)
                            if not num or not finite(num) then
                                return
                            end
                            val = math.clamp(roundInt(num), sMin, sMax)
                            render()
                            if not silent and cb then
                                pcall(cb, val)
                            end
                        end,
                        setText = function(s)
                            lbl.Text = tostring(s or "");
                            w.label = lbl.Text
                        end,
                    }
                    return registerWidget(w)
                end
                function secObj:newDropdown(name, optionsList, def, cb, wOpts)
                    wOpts = wOpts or {}
                    local hasCog = type(wOpts.cog) == "table" and # wOpts.cog > 0
                    local multi = (wOpts.multi == true)
                    local list = type(optionsList) == "table" and # optionsList > 0 and optionsList or {
                        "-"
                    }
                    local val
                    if multi then
                        val = {}
                        if type(def) == "table" then
                            for k, v in pairs(def) do
                                if v == true then
                                    val[k] = true
                                end
                            end
                        end
                    else
                        val = def or list[1]
                    end
                    local hovered = false
                    local wrap, div, lbl = makeRowContainer(name, 30, hasCog and 118 or 136)
                    local cogIco = nil
                    if hasCog then
                        cogIco = makeIcon(wrap, "settings", 123, 9, 12, C.ICON_COG, 6)
                    end
                    local box = newObj("Frame", {
                        BackgroundColor3 = C.CTRL_DARK,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 141, 0, 6),
                        Size = UDim2.new(0, 92, 0, 18),
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    addCorner(box, 4)
                    local boxSt = addStroke(box, C.BORDER, 1)
                    local valLbl = newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 6, 0, 0),
                        Size = UDim2.new(1, - 20, 1, 0),
                        Font = Enum.Font.Gotham,
                        Text = "",
                        TextColor3 = C.TEXT_SOFT,
                        TextSize = 11,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        ZIndex = 7,
                        Parent = box,
                    })
                    makeIcon(box, "chevron", 77, 4, 10, C.ICON_COG, 7)
                    local function formatSummary()
                        if not multi then
                            return tostring(val or list[1] or "")
                        end
                        local out = {}
                        for i = 1, # list do
                            if val[list[i]] then
                                out[# out + 1] = tostring(list[i])
                            end
                        end
                        return # out > 0 and table.concat(out, ", ") or "None"
                    end
                    local function render()
                        valLbl.Text = formatSummary()
                        boxSt.Color = hovered and C.BORDER_HOV or C.BORDER
                        if cogIco then
                            cogIco.setColor(hovered and C.TEXT_SOFT or C.ICON_COG)
                        end
                    end
                    render()
                    local w
                    w = {
                        kind = "dropdown",
                        label = tostring(name or ""),
                        visible = true,
                        wrap = wrap,
                        divider = div,
                        _h = 30,
                        boxX = 141,
                        boxW = 92,
                        hasCog = hasCog,
                        cogX = 119,
                        cogW = 19,
                        openCog = function(sx, sy)
                            openCogPopup(sx, sy, name, wOpts.cog)
                        end,
                        setHover = function(h)
                            hovered = h;
                            render()
                        end,
                        get = function()
                            return val
                        end,
                        set = function(v, silent)
                            if multi then
                                val = type(v) == "table" and v or {}
                            else
                                val = tostring(v or list[1] or "")
                            end
                            render()
                            if not silent and cb then
                                pcall(cb, val)
                            end
                        end,
                        setOptions = function(newList, newVal)
                            list = (type(newList) == "table" and # newList > 0) and newList or {
                                "-"
                            }
                            if newVal ~= nil then
                                val = newVal
                            end
                            render()
                        end,
                        setText = function(s)
                            lbl.Text = tostring(s or "");
                            w.label = lbl.Text
                        end,
                        openAt = function(sx, sy)
                            openDropdownPopup(sx, sy, 92, list, val, multi, function(pickedVal)
                                val = pickedVal
                                render()
                                if cb then
                                    pcall(cb, val)
                                end
                            end)
                        end,
                    }
                    return registerWidget(w)
                end
                function secObj:newButton(name, cb)
                    local wrap = newObj("Frame", {
                        BackgroundTransparency = 1,
                        BorderSizePixel = 0,
                        ClipsDescendants = false,
                        Position = UDim2.new(0, 0, 0, 0),
                        Size = UDim2.new(1, 0, 0, 30),
                        ZIndex = 5,
                        Parent = card,
                    })
                    local div = newObj("Frame", {
                        BackgroundColor3 = C.DIVIDER,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 13, 0, - 1),
                        Size = UDim2.new(0, 220, 0, 1),
                        Visible = false,
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    local btn = newObj("Frame", {
                        BackgroundColor3 = C.BTN_ROW_BG,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 13, 0, 5),
                        Size = UDim2.new(0, 220, 0, 20),
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    addCorner(btn, 5)
                    local st = addStroke(btn, C.BORDER, 1)
                    local lbl = newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 1, 0),
                        Font = Enum.Font.GothamMedium,
                        Text = tostring(name or "Button"),
                        TextColor3 = C.TEXT_SOFT,
                        TextSize = 11,
                        ZIndex = 7,
                        Parent = btn,
                    })
                    local w
                    w = {
                        kind = "button",
                        label = tostring(name or ""),
                        visible = true,
                        wrap = wrap,
                        divider = div,
                        _h = 30,
                        setHover = function(h)
                            btn.BackgroundColor3 = h and C.BTN_HOV or C.BTN_ROW_BG
                            st.Color = h and C.BORDER_HOV or C.BORDER
                            lbl.TextColor3 = h and C.TEXT_WHITE or C.TEXT_SOFT
                        end,
                        setText = function(s)
                            lbl.Text = tostring(s or "");
                            w.label = lbl.Text
                        end,
                        onClick = function()
                            if cb then
                                pcall(cb)
                            end
                        end,
                    }
                    return registerWidget(w)
                end
                function secObj:newTextbox(name, placeholder, def, cb, readOnly)
                    local val = tostring(def or "")
                    local wrap, div, lbl = makeRowContainer(name, 30, 120)
                    local box = newObj("Frame", {
                        BackgroundColor3 = C.CTRL_DARK,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 125, 0, 6),
                        Size = UDim2.new(0, 108, 0, 17),
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    addCorner(box, 4)
                    local boxSt = addStroke(box, C.BORDER, 1)
                    local tb = newObj("TextBox", {
                        BackgroundTransparency = 1,
                        ClearTextOnFocus = false,
                        TextEditable = not readOnly,
                        Position = UDim2.new(0, 6, 0, 0),
                        Size = UDim2.new(1, - 12, 1, 0),
                        Font = Enum.Font.Gotham,
                        PlaceholderText = tostring(placeholder or ""),
                        PlaceholderColor3 = C.TEXT_DARK,
                        Text = val,
                        TextColor3 = C.TEXT_WHITE,
                        TextSize = 11,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        ZIndex = 7,
                        Parent = box,
                    })
                    local silentFlag = false
                    track(tb.FocusLost:Connect(function()
                        if silentFlag or readOnly then
                            return
                        end
                        val = tb.Text or ""
                        if cb then
                            pcall(cb, val)
                        end
                    end))
                    local w
                    w = {
                        kind = "textbox",
                        label = tostring(name or ""),
                        visible = true,
                        wrap = wrap,
                        divider = div,
                        tb = tb,
                        readOnly = readOnly == true,
                        _h = 30,
                        setHover = function(h)
                            boxSt.Color = h and C.BORDER_HOV or C.BORDER
                        end,
                        get = function()
                            return readOnly and val or (tb.Text or "")
                        end,
                        set = function(v, silent)
                            val = tostring(v or "")
                            silentFlag = true
                            tb.Text = val
                            silentFlag = false
                            if not silent and cb then
                                pcall(cb, val)
                            end
                        end,
                        setText = function(s)
                            lbl.Text = tostring(s or "");
                            w.label = lbl.Text
                        end,
                    }
                    return registerWidget(w)
                end
                function secObj:newKeybind(name, defKey, cb, kbOpts)
                    local allowClear = kbOpts and kbOpts.allowClear == true
                    local defFallback = allowClear and "None" or "RightShift"
                    local val = tostring((defKey ~= nil and # tostring(defKey) > 0) and defKey or defFallback)
                    local wrap, div, lbl = makeRowContainer(name, 30, 150)
                    local pill = newObj("Frame", {
                        BackgroundColor3 = C.CTRL_DARK,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 161, 0, 6),
                        Size = UDim2.new(0, 72, 0, 17),
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    addCorner(pill, 4)
                    local pillSt = addStroke(pill, C.BORDER, 1)
                    local kLbl = newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Size = UDim2.new(1, 0, 1, 0),
                        Font = Enum.Font.Gotham,
                        Text = "[" .. val .. "]",
                        TextColor3 = (val == "None") and C.TEXT_MUTED or C.TEXT_SOFT,
                        TextSize = 11,
                        ZIndex = 7,
                        Parent = pill,
                    })
                    local w
                    w = {
                        kind = "keybind",
                        label = tostring(name or ""),
                        visible = true,
                        wrap = wrap,
                        divider = div,
                        _h = 30,
                        setHover = function(h)
                            pillSt.Color = h and C.BORDER_HOV or C.BORDER
                        end,
                        get = function()
                            return val
                        end,
                        set = function(v, silent)
                            val = tostring((v ~= nil and # tostring(v) > 0) and v or defFallback)
                            kLbl.Text = "[" .. val .. "]"
                            kLbl.TextColor3 = (val == "None") and C.TEXT_MUTED or C.TEXT_SOFT
                            if not silent and cb then
                                pcall(cb, val)
                            end
                        end,
                        setText = function(s)
                            lbl.Text = tostring(s or "");
                            w.label = lbl.Text
                        end,
                        onClick = function()
                            kLbl.Text = "[ ... ]"
                            kLbl.TextColor3 = theme.accent
                            capturingKey = {
                                waitRelease = true,
                                allowClear = allowClear,
                                apply = function(newKey)
                                    w.set(newKey, false)
                                end,
                                cancel = function()
                                    kLbl.Text = "[" .. val .. "]"
                                    kLbl.TextColor3 = (val == "None") and C.TEXT_MUTED or C.TEXT_SOFT
                                end,
                            }
                        end,
                    }
                    return registerWidget(w)
                end
                function secObj:newLabel(textStr)
                    local wrap = newObj("Frame", {
                        BackgroundTransparency = 1,
                        BorderSizePixel = 0,
                        ClipsDescendants = false,
                        Position = UDim2.new(0, 0, 0, 0),
                        Size = UDim2.new(1, 0, 0, 26),
                        ZIndex = 5,
                        Parent = card,
                    })
                    local div = newObj("Frame", {
                        BackgroundColor3 = C.DIVIDER,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0, 13, 0, - 1),
                        Size = UDim2.new(0, 220, 0, 1),
                        Visible = false,
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    local lbl = newObj("TextLabel", {
                        BackgroundTransparency = 1,
                        Position = UDim2.new(0, 13, 0, 0),
                        Size = UDim2.new(0, 220, 1, 0),
                        Font = Enum.Font.Gotham,
                        Text = tostring(textStr or ""),
                        TextColor3 = C.TEXT_MUTED,
                        TextSize = 11,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        ZIndex = 6,
                        Parent = wrap,
                    })
                    local w
                    w = {
                        kind = "label",
                        label = tostring(textStr or ""),
                        visible = true,
                        wrap = wrap,
                        divider = div,
                        _h = 26,
                        set = function(s)
                            local str = tostring(s or "")
                            if lbl then
                                lbl.Text = str
                            end
                            w.label = str
                        end,
                        setText = function(s)
                            local str = tostring(s or "")
                            if lbl then
                                lbl.Text = str
                            end
                            w.label = str
                        end,
                    }
                    return registerWidget(w)
                end
                tabObj.sections[# tabObj.sections + 1] = secObj
                relayoutTab()
                return secObj
            end
            win.tabs[idx] = tabObj
            if idx == 1 then
                win:setActiveTab(1)
            end
            return tabObj
        end
        local function applySearchFilter(q)
            searchQuery = string.lower(trimStr(q or ""))
            for ti = 1, # win.tabs do
                local t = win.tabs[ti]
                for s = 1, # t.sections do
                    local sec = t.sections[s]
                    for k = 1, # sec.widgets do
                        local w = sec.widgets[k]
                        if w._userVis == nil then
                            w._userVis = w.visible
                        end
                        if searchQuery == "" then
                            w._matchVis = true
                        else
                            w._matchVis = (string.lower(w.label or ""):find(searchQuery, 1, true) ~= nil)
                        end
                        w.visible = w._userVis and w._matchVis
                    end
                end
                t.relayout()
            end
        end
        win.refreshSearch = applySearchFilter
        track(searchBox:GetPropertyChangedSignal("Text"):Connect(function()
            applySearchFilter(searchBox.Text)
        end))
        if uis then
            track(uis.InputChanged:Connect(function(inp)
                if uiAlive and win.isOpen and inp and inp.UserInputType == Enum.UserInputType.MouseWheel then
                    uisWheelAccum = uisWheelAccum + (inp.Position and inp.Position.Z or 0)
                end
            end))
            track(uis.InputBegan:Connect(function(inp)
                if not uiAlive or not inp or not isRbxFocused() then
                    return
                end
                local ut = inp.UserInputType
                if ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.Touch then
                    if win.isOpen then
                        uisMouseHeld = true
                        uisDownAt = nowSafe()
                        uisClickQueued = true
                    end
                elseif ut == Enum.UserInputType.Keyboard then
                    if capturingKey then
                        local kName = tostring(inp.KeyCode):gsub("^Enum%.KeyCode%.", "")
                        local target = capturingKey
                        capturingKey = nil
                        ignoreToggleUntil = nowSafe() + 0.30
                        if kName == "Escape" then
                            target.cancel()
                        elseif kName == "Backspace" then
                            if target.allowClear then
                                target.apply("None")
                            else
                                target.cancel()
                            end
                        elseif kName ~= "Unknown" and kName ~= "" then
                            target.apply(kName)
                        else
                            target.cancel()
                        end
                    end
                end
            end))
            track(uis.InputEnded:Connect(function(inp)
                if not inp then
                    return
                end
                local ut = inp.UserInputType
                if ut == Enum.UserInputType.MouseButton1 or ut == Enum.UserInputType.Touch then
                    uisMouseHeld = false
                end
            end))
            track(uis.WindowFocusReleased:Connect(function()
                uisMouseHeld = false
                uisClickQueued = false
                activeSlider = nil
                activeScrollDrag = false
                if dragWin then
                    dragWin = nil
                    if win.onPositionSaved then
                        pcall(win.onPositionSaved, winX, winY)
                    end
                end
            end))
        end
        local function setTabScroll(at, ny)
            local clamped = math.clamp(ny, 0, at.maxScroll)
            if math.abs(clamped - at.scrollY) < 0.5 then
                return
            end
            at.scrollY = clamped
            at.lastNativeY = clamped
            pcall(function()
                at.page.CanvasPosition = Vector2.new(0, clamped)
            end)
            closePopup()
        end
        local function syncTabScroll(at)
            local okN, ny = pcall(function()
                return at.page.CanvasPosition.Y
            end)
            if okN and finite(ny) and math.abs(ny - at.lastNativeY) >= 1 then
                at.scrollY = math.clamp(ny, 0, at.maxScroll)
                at.lastNativeY = at.scrollY
                closePopup()
            end
        end
        local function stepKeyCapture(now)
            if not capturingKey then
                return
            end
            local anyDown, picked = false, nil
            for i = 1, # CAPTURE_KEYS do
                local k = CAPTURE_KEYS[i]
                if isKeyDownSafe(k) then
                    anyDown = true
                    if not picked then
                        picked = k
                    end
                end
            end
            if capturingKey.waitRelease then
                if not anyDown then
                    capturingKey.waitRelease = false
                end
            elseif picked then
                local target = capturingKey
                capturingKey = nil
                ignoreToggleUntil = now + 0.30
                if picked == "Escape" then
                    target.cancel()
                elseif picked == "Backspace" and target.allowClear then
                    target.apply("None")
                elseif picked ~= "Backspace" then
                    target.apply(picked)
                else
                    target.cancel()
                end
            end
        end
        local function updateHover(mx, my)
            if activePopup then
                local pop = activePopup
                if pop.kind == "dropdown" then
                    local newPop = nil
                    if inRect(mx, my, pop.x + 4, pop.y + 4, pop.w - 8, pop.h - 8) then
                        local okN, ny = pcall(function()
                            return pop.scroll.CanvasPosition.Y
                        end)
                        if okN and finite(ny) then
                            pop.scrollY = ny
                        end
                        local idx = math.floor((my - (pop.y + 4) + pop.scrollY) / pop.rowH) + 1
                        if idx >= 1 and idx <= pop.count then
                            newPop = idx
                        end
                    end
                    if newPop ~= hoveredPopIdx then
                        hoveredPopIdx = newPop
                        if pop.syncStyles then
                            pop.syncStyles()
                        end
                        if newPop and pop.rows[newPop] then
                            pop.rows[newPop].BackgroundColor3 = C.PILL_HOV
                        end
                    end
                end
                return
            end
            local newTab = nil
            for i = 1, # win.tabs do
                local t = win.tabs[i]
                if win.activeTab ~= i and inRect(mx, my, winX + 9, winY + t.slotY, 143, 26) then
                    newTab = i;
                    break
                end
            end
            if newTab ~= hoveredTabIdx then
                if hoveredTabIdx and win.tabs[hoveredTabIdx] and win.activeTab ~= hoveredTabIdx then
                    local oldT = win.tabs[hoveredTabIdx]
                    oldT.pill.BackgroundTransparency = 1
                    oldT.textLbl.TextColor3 = C.TEXT_MUTED
                    oldT.icon.setColor(C.ICON_IDLE)
                end
                hoveredTabIdx = newTab
                if newTab and win.tabs[newTab] then
                    local nt = win.tabs[newTab]
                    nt.pill.BackgroundColor3 = C.PILL_HOV
                    nt.pill.BackgroundTransparency = 0
                    nt.textLbl.TextColor3 = C.TEXT_SOFT
                    nt.icon.setColor(C.TEXT_SOFT)
                end
            end
            local topX, topY = winX + sideW, winY
            local newTop = nil
            if inRect(mx, my, topX + 18, topY + 18, 85, 24) then
                newTop = "save"
            elseif inRect(mx, my, topX + contentW - 64, topY + 18, 24, 24) then
                newTop = "gear"
            elseif inRect(mx, my, topX + contentW - 38, topY + 18, 24, 24) then
                newTop = "search"
            end
            if newTop ~= hoveredTopBtn then
                hoveredTopBtn = newTop
                saveBtn.BackgroundColor3 = (newTop == "save") and C.SAVE_HOV or C.SAVE_BG
                saveStroke.Color = (newTop == "save") and C.BORDER_HOV or C.BORDER
                topGearIco.setColor((newTop == "gear") and C.TEXT_WHITE or C.ICON_IDLE)
                topSearchIco.setColor((newTop == "search" or searchOpen) and C.TEXT_WHITE or C.ICON_IDLE)
            end
            local newW = nil
            local at = win.tabs[win.activeTab]
            local viewX, viewY = winX + sideW, winY + topH
            if at and inRect(mx, my, viewX, viewY, contentW, contentH) then
                local contentMy = (my - viewY) + at.scrollY
                for s = 1, # at.sections do
                    local sec = at.sections[s]
                    local sx = viewX + sec.relX
                    if sec.visible and sec._rendered ~= false and mx >= sx and mx <= sx + sec.w and contentMy >= sec.cardY and contentMy <= sec.cardY + sec.h then
                        local localY = contentMy - sec.cardY
                        for k = 1, # sec.widgets do
                            local w = sec.widgets[k]
                            if w.visible and w.setHover and localY >= w._relY and localY <= w._relY + w._h then
                                newW = w;
                                break
                            end
                        end
                        break
                    end
                end
            end
            if newW ~= hoveredWidget then
                if hoveredWidget and hoveredWidget.setHover then
                    hoveredWidget.setHover(false)
                end
                hoveredWidget = newW
                if newW and newW.setHover then
                    newW.setHover(true)
                end
            end
        end
        local function getGuiInsetOffset()
            local okP, pAbs = pcall(function()
                return popupLayer and popupLayer.AbsolutePosition
            end)
            if okP and pAbs and finite(pAbs.X) and finite(pAbs.Y) then
                local ix = (pAbs.X >= 0 and pAbs.X <= 120) and pAbs.X or 0
                local iy = (pAbs.Y >= 0 and pAbs.Y <= 120) and pAbs.Y or 0
                return ix, iy
            end
            return 0, 0
        end
        function win:getInset()
            return getGuiInsetOffset()
        end
        local function getPointerXY()
            local insetX, insetY = getGuiInsetOffset()
            local okU, ux, uy = false, 0, 0
            local lockedCenter = false
            if uis then
                pcall(function()
                    lockedCenter = (uis.MouseBehavior == Enum.MouseBehavior.LockCenter)
                end)
                local okG, pos = pcall(function()
                    return uis:GetMouseLocation()
                end)
                if okG and pos and finite(pos.X) and finite(pos.Y) then
                    okU = true
                    ux, uy = pos.X - insetX, pos.Y - insetY
                    if not lockedCenter then
                        uisActive = false
                    elseif uisInitX == nil then
                        uisInitX, uisInitY = ux, uy
                    elseif math.abs(ux - uisInitX) + math.abs(uy - uisInitY) > 6 then
                        uisActive = true
                    end
                end
            end
            if okU and not lockedCenter then
                return ux, uy
            end
            if type(input) == "table" then
                local okP, rawX, rawY = false, nil, nil
                if type(input.get_pointer_position) == "function" then
                    okP, rawX, rawY = pcall(input.get_pointer_position)
                elseif type(input.get_mouse_position) == "function" then
                    okP, rawX, rawY = pcall(input.get_mouse_position)
                end
                if okP and finite(rawX) and finite(rawY) then
                    local sx, sy = scaleInputToGui(rawX, rawY)
                    return sx - insetX, sy - insetY
                end
            end
            if okU then
                return ux, uy
            end
            return 0, 0
        end
        function win:step()
            if not uiAlive then
                return
            end
            local now = nowSafe()
            local focused = isRbxFocused()
            if win.isOpen and focused then
                stepKeyCapture(now)
            end
            local tkDown = focused and isKeyDownSafe(win.toggleKey)
            if tkDown and not prevToggleDown then
                if not capturingKey and not isTyping() and now >= ignoreToggleUntil then
                    ignoreToggleUntil = now + 0.25
                    win:toggle()
                end
            end
            prevToggleDown = tkDown
            if not win.isOpen or not focused then
                prevDown = false
                uisMouseHeld = false
                uisClickQueued = false
                uisWheelAccum = 0
                activeSlider = nil
                activeScrollDrag = false
                if dragWin then
                    dragWin = nil
                    if win.onPositionSaved then
                        pcall(win.onPositionSaved, winX, winY)
                    end
                end
                return
            end
            if now >= nextCursorCheck then
                nextCursorCheck = now + 0.25
                if modalBtn then
                    pcall(function()
                        modalBtn.Modal = true
                    end)
                end
                if type(input) == "table" and type(input.is_cursor_unlocked) == "function" and type(input.set_cursor_unlocked) == "function" then
                    local okC, unl = pcall(input.is_cursor_unlocked)
                    if okC and unl == false then
                        pcall(input.set_cursor_unlocked, true)
                    end
                end
            end
            local mx, my = getPointerXY()
            local cx, cy = roundInt(mx), roundInt(my)
            if cx ~= curDotX or cy ~= curDotY then
                curDotX, curDotY = cx, cy
                if curDot then
                    curDot.Position = UDim2.new(0, cx, 0, cy)
                end
            end
            if uisMouseHeld then
                local uisStill = nil
                if uis then
                    local okMb, vMb = pcall(function()
                        return uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
                    end)
                    if okMb then
                        uisStill = vMb
                    end
                end
                if (uisStill == false or not uis) and not pollDown() and (now - uisDownAt) > 0.06 then
                    uisMouseHeld = false
                end
            end
            local downNow = uisMouseHeld or pollDown()
            local apiJust = false
            if type(input) == "table" and type(input.is_just_pressed) == "function" then
                local okJ, vJ = pcall(input.is_just_pressed, 1)
                if okJ and vJ == true then
                    apiJust = true
                end
            end
            local justPressed = uisClickQueued or (downNow and not prevDown) or (apiJust and not prevDown)
            uisClickQueued = false
            prevDown = downNow
            local wheel = 0
            if type(input) == "table" and type(input.get_mouse_wheel_delta) == "function" then
                local okW, wd = pcall(input.get_mouse_wheel_delta)
                if okW and finite(wd) and wd ~= 0 then
                    wheel = wd
                end
            end
            if wheel == 0 and uisWheelAccum ~= 0 then
                wheel = uisWheelAccum
            end
            uisWheelAccum = 0
            if not downNow then
                activeSlider = nil
                activeScrollDrag = false
                if dragWin then
                    dragWin = nil
                    if win.onPositionSaved then
                        pcall(win.onPositionSaved, winX, winY)
                    end
                end
                if activePopup and not activePopup.armed and (now - activePopup.openedAt) >= 0.05 then
                    activePopup.armed = true
                end
            end
            local at = win.tabs[win.activeTab]
            local viewX, viewY = winX + sideW, winY + topH
            if activeSlider and downNow then
                activeSlider.applyX(mx, activeSlider.secScreenX)
                return
            elseif activeScrollDrag and downNow and at then
                local f = math.clamp((my - viewY) / math.max(1, contentH), 0, 1)
                setTabScroll(at, f * at.maxScroll)
                return
            elseif dragWin and downNow then
                local curW, curH = getScreen()
                local nx = math.clamp(dragWin.wx + (mx - dragWin.sx), 0, math.max(0, curW - winW))
                local ny = math.clamp(dragWin.wy + (my - dragWin.sy), 0, math.max(0, curH - winH))
                if nx ~= winX or ny ~= winY then
                    winX, winY = nx, ny
                    rootFrame.Position = UDim2.new(0, winX, 0, winY)
                end
                return
            end
            if activePopup and activePopup.kind == "dropdown" then
                if wheel ~= 0 and activePopup.maxScroll > 0 and inRect(mx, my, activePopup.x, activePopup.y, activePopup.w, activePopup.h) then
                    activePopup.scrollY = math.clamp(activePopup.scrollY - wheel * 30, 0, activePopup.maxScroll)
                    pcall(function()
                        activePopup.scroll.CanvasPosition = Vector2.new(0, activePopup.scrollY)
                    end)
                end
            elseif at then
                if at.maxScroll > 0 then
                    syncTabScroll(at)
                    if inRect(mx, my, viewX, viewY, contentW, contentH) then
                        if wheel ~= 0 then
                            setTabScroll(at, at.scrollY - wheel * 36)
                        end
                        if isKeyDownSafe("Down") then
                            setTabScroll(at, at.scrollY + 8)
                        end
                        if isKeyDownSafe("Up") then
                            setTabScroll(at, at.scrollY - 8)
                        end
                    end
                end
            end
            if (mx ~= prevMx or my ~= prevMy) and now >= nextHoverAt then
                prevMx, prevMy = mx, my
                nextHoverAt = now + 0.04
                updateHover(mx, my)
            end
            if not justPressed or (now - lastClickAt) < 0.11 then
                return
            end
            if activePopup then
                if activePopup.armed then
                    local pop = activePopup
                    if pop.kind == "dropdown" and inRect(mx, my, pop.x + 4, pop.y + 4, pop.w - 8, pop.h - 8) then
                        local okN, ny = pcall(function()
                            return pop.scroll.CanvasPosition.Y
                        end)
                        if okN and finite(ny) then
                            pop.scrollY = ny
                        end
                        local idx = math.floor((my - (pop.y + 4) + pop.scrollY) / pop.rowH) + 1
                        if idx >= 1 and idx <= pop.count then
                            lastClickAt = now
                            pop.pickFn(idx)
                            return
                        end
                    elseif pop.kind == "cog" and inRect(mx, my, pop.x, pop.y, pop.w, pop.h) then
                        for i = 1, # pop.rows do
                            local rr = pop.rows[i]
                            if my >= rr.y and my <= rr.y + rr.h then
                                lastClickAt = now
                                if rr.kind == "slider" and rr.applyX then
                                    if rr.valTb and mx >= rr.valX and my <= rr.y + 18 then
                                        local okF, curF = pcall(function()
                                            return uis and uis:GetFocusedTextBox()
                                        end)
                                        if not (okF and curF == rr.valTb) then
                                            pcall(function()
                                                rr.valTb:CaptureFocus()
                                            end)
                                        end
                                    else
                                        releaseFocusedTextBox()
                                        rr.applyX(mx)
                                        activeSlider = {
                                            applyX = rr.applyX,
                                            secScreenX = 0
                                        }
                                    end
                                else
                                    releaseFocusedTextBox()
                                    rr.onClick(mx)
                                end
                                return
                            end
                        end
                        lastClickAt = now
                        return
                    end
                    closePopup()
                    lastClickAt = now
                end
                return
            end
            for i = 1, # win.tabs do
                local t = win.tabs[i]
                if inRect(mx, my, winX + 9, winY + t.slotY, 143, 26) then
                    lastClickAt = now
                    if win.activeTab ~= i then
                        win:setActiveTab(i)
                        if searchOpen then
                            applySearchFilter(searchBox.Text)
                        end
                    end
                    return
                end
            end
            local topX, topY = winX + sideW, winY
            if inRect(mx, my, topX, topY, contentW, topH) then
                if inRect(mx, my, topX + 18, topY + 18, 85, 24) then
                    lastClickAt = now
                    releaseFocusedTextBox()
                    if win.onSave then
                        pcall(win.onSave)
                    end
                    return
                elseif inRect(mx, my, topX + contentW - 64, topY + 18, 24, 24) then
                    lastClickAt = now
                    releaseFocusedTextBox()
                    local stIdx = win.settingsTabIndex
                    if stIdx and win.tabs[stIdx] then
                        win:setActiveTab(stIdx)
                    end
                    return
                elseif inRect(mx, my, topX + contentW - 38, topY + 18, 24, 24) then
                    lastClickAt = now
                    searchOpen = not searchOpen
                    searchWrap.Visible = searchOpen
                    topSearchIco.setColor(searchOpen and C.TEXT_WHITE or C.ICON_IDLE)
                    if searchOpen then
                        pcall(function()
                            searchBox:CaptureFocus()
                        end)
                    else
                        searchBox.Text = ""
                        applySearchFilter("")
                        releaseFocusedTextBox()
                    end
                    return
                elseif searchOpen and inRect(mx, my, topX + contentW - 242, topY + 18, 174, 24) then
                    lastClickAt = now
                    pcall(function()
                        searchBox:CaptureFocus()
                    end)
                    return
                else
                    releaseFocusedTextBox()
                    dragWin = {
                        sx = mx,
                        sy = my,
                        wx = winX,
                        wy = winY
                    }
                    lastClickAt = now
                    return
                end
            end
            if at and inRect(mx, my, viewX, viewY, contentW, contentH) then
                if at.maxScroll > 0 and mx >= winX + winW - 12 then
                    activeScrollDrag = true
                    local f = math.clamp((my - viewY) / math.max(1, contentH), 0, 1)
                    setTabScroll(at, f * at.maxScroll)
                    lastClickAt = now
                    return
                end
                local contentMy = (my - viewY) + at.scrollY
                for s = 1, # at.sections do
                    local sec = at.sections[s]
                    local secScreenX = viewX + sec.relX
                    if sec.visible and sec._rendered ~= false and mx >= secScreenX and mx <= secScreenX + sec.w and contentMy >= sec.cardY and contentMy <= sec.cardY + sec.h then
                        local localX = mx - secScreenX
                        local localY = contentMy - sec.cardY
                        for k = 1, # sec.widgets do
                            local w = sec.widgets[k]
                            if w.visible and localY >= w._relY and localY <= w._relY + w._h then
                                if w.hasCog and localX >= w.cogX and localX <= w.cogX + w.cogW then
                                    releaseFocusedTextBox()
                                    lastClickAt = now
                                    w.openCog(mx, my)
                                    return
                                end
                                if w.kind == "textbox" then
                                    if localX >= 120 then
                                        lastClickAt = now
                                        if w.readOnly and type(setclipboard) == "function" and # (w.tb.Text or "") > 0 then
                                            pcall(setclipboard, w.tb.Text)
                                        end
                                        local okF, curF = pcall(function()
                                            return uis and uis:GetFocusedTextBox()
                                        end)
                                        if not (okF and curF == w.tb) then
                                            pcall(function()
                                                w.tb:CaptureFocus()
                                            end)
                                        end
                                        return
                                    end
                                elseif w.kind == "slider" then
                                    if w.valTb and localX >= 196 and localX <= 235 then
                                        lastClickAt = now
                                        local okF, curF = pcall(function()
                                            return uis and uis:GetFocusedTextBox()
                                        end)
                                        if not (okF and curF == w.valTb) then
                                            pcall(function()
                                                w.valTb:CaptureFocus()
                                            end)
                                        end
                                        return
                                    elseif localX >= w.trackX - 6 and localX <= w.trackX + w.trackW + 6 then
                                        releaseFocusedTextBox()
                                        activeSlider = {
                                            applyX = w.applyX,
                                            secScreenX = secScreenX
                                        }
                                        w.applyX(mx, secScreenX)
                                        lastClickAt = now
                                        return
                                    end
                                elseif w.kind == "dropdown" then
                                    if localX >= (w.hasCog and (w.cogX + w.cogW + 2) or 8) then
                                        releaseFocusedTextBox()
                                        local boxScreenX = secScreenX + w.boxX
                                        local boxScreenY = viewY + (sec.cardY + w._relY - at.scrollY) + 4
                                        w.openAt(boxScreenX, boxScreenY)
                                        lastClickAt = now
                                        return
                                    end
                                elseif w.onClick then
                                    releaseFocusedTextBox()
                                    lastClickAt = now
                                    w.onClick()
                                    return
                                end
                            end
                        end
                        releaseFocusedTextBox()
                        return
                    end
                end
            end
            if inRect(mx, my, winX, winY, winW, winH) then
                releaseFocusedTextBox()
                dragWin = {
                    sx = mx,
                    sy = my,
                    wx = winX,
                    wy = winY
                }
                lastClickAt = now
            end
        end
        function win:createHudOverlay(px, py)
            local hud = newObj("Frame", {
                Visible = false,
                Active = false,
                BackgroundColor3 = C.CARD_BG,
                BorderSizePixel = 0,
                Position = UDim2.new(0, px or 18, 0, py or 66),
                Size = UDim2.new(0, 290, 0, 44),
                ZIndex = 10,
                Parent = screenGui,
            })
            addCorner(hud, 6)
            addStroke(hud, C.BORDER, 1)
            local accentBar = newObj("Frame", {
                BackgroundColor3 = theme.accent,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 6),
                Size = UDim2.new(0, 2, 1, - 12),
                ZIndex = 11,
                Parent = hud,
            })
            addCorner(accentBar, 2)
            local l1 = newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 10, 0, 5),
                Size = UDim2.new(1, - 16, 0, 16),
                Font = Enum.Font.GothamMedium,
                Text = "",
                TextColor3 = C.TEXT_WHITE,
                TextSize = 11,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 11,
                Parent = hud,
            })
            local l2 = newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 10, 0, 22),
                Size = UDim2.new(1, - 16, 0, 16),
                Font = Enum.Font.Gotham,
                Text = "",
                TextColor3 = C.TEXT_MUTED,
                TextSize = 11,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 11,
                Parent = hud,
            })
            themeUpdaters[# themeUpdaters + 1] = function(nextT)
                if accentBar then
                    accentBar.BackgroundColor3 = nextT.logoEdge or nextT.accent
                end
            end
            local prevVis, prev1, prev2 = false, "", ""
            return {
                setVisible = function(v)
                    local b = (v == true)
                    if b ~= prevVis then
                        prevVis = b
                        if hud then
                            hud.Visible = b
                        end
                    end
                end,
                setLines = function(s1, s2)
                    if s1 ~= prev1 then
                        prev1 = s1;
                        if l1 then
                            l1.Text = s1
                        end
                    end
                    if s2 ~= prev2 then
                        prev2 = s2;
                        if l2 then
                            l2.Text = s2
                        end
                    end
                end,
                getAccent = function()
                    return theme.logoEdge or theme.accent
                end,
            }
        end
        function win:createCrosshairHud()
            local wrap = newObj("Frame", {
                Visible = false,
                Active = false,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                AnchorPoint = Vector2.new(0.5, 0),
                Position = UDim2.new(0.5, 0, 0.5, 18),
                Size = UDim2.new(0, 176, 0, 124),
                ZIndex = 12,
                Parent = screenGui,
            })
            local function addTextOutline(lbl, transp)
                if not lbl then
                    return nil
                end
                return newObj("UIStroke", {
                    ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
                    LineJoinMode = Enum.LineJoinMode.Round,
                    Color = C.BLACK,
                    Thickness = 1,
                    Transparency = transp or 0.08,
                    Parent = lbl,
                })
            end
            local okFe, ffExtra = pcall(function()
                return Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold, Enum.FontStyle.Normal)
            end)
            local okFb, ffBold = pcall(function()
                return Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
            end)
            local brandLbl = newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 0, 0, 0),
                Size = UDim2.new(1, 0, 0, 15),
                Font = Enum.Font.ArialBold,
                Text = "mioclient.me",
                TextColor3 = C.WHITE,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Center,
                ZIndex = 12,
                Parent = wrap,
            })
            if okFe and ffExtra and brandLbl then
                pcall(function()
                    brandLbl.FontFace = ffExtra
                end)
            end
            addTextOutline(brandLbl, 0.06)
            local brandGrad = brandLbl and newObj("UIGradient", {
                Parent = brandLbl
            }) or nil
            local barFrame = newObj("Frame", {
                Active = false,
                AnchorPoint = Vector2.new(0.5, 0),
                BackgroundColor3 = C.WHITE,
                BorderSizePixel = 0,
                Position = UDim2.new(0.5, 0, 0, 16),
                Size = UDim2.new(0, 84, 0, 2),
                ZIndex = 12,
                Parent = wrap,
            })
            if barFrame then
                addCorner(barFrame, 2)
                newObj("UIStroke", {
                    ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
                    Color = Color3.fromRGB(8, 8, 8),
                    Thickness = 1,
                    Transparency = 0.3,
                    Parent = barFrame,
                })
            end
            local barGrad = barFrame and newObj("UIGradient", {
                Parent = barFrame
            }) or nil
            local function makeHudRow(initY)
                local lbl = newObj("TextLabel", {
                    Visible = false,
                    BackgroundTransparency = 1,
                    Position = UDim2.new(0, 0, 0, initY),
                    Size = UDim2.new(1, 0, 0, 14),
                    Font = Enum.Font.GothamBold,
                    Text = "",
                    TextColor3 = C.TEXT_WHITE,
                    TextSize = 11,
                    TextXAlignment = Enum.TextXAlignment.Center,
                    ZIndex = 12,
                    Parent = wrap,
                })
                if okFb and ffBold and lbl then
                    pcall(function()
                        lbl.FontFace = ffBold
                    end)
                end
                addTextOutline(lbl, 0.08)
                return {
                    lbl = lbl,
                    vis = false,
                    y = - 1,
                    text = "",
                    col = nil
                }
            end
            local row1 = makeHudRow(20)
            local row2 = makeHudRow(34)
            local row3 = makeHudRow(48)
            local row4 = makeHudRow(62)
            local row5 = makeHudRow(76)
            local row6 = makeHudRow(90)
            local rows = {
                row1,
                row2,
                row3,
                row4,
                row5,
                row6
            }
            local function syncHudRow(r, show, curY, txt, col)
                if not r or not r.lbl then
                    return curY
                end
                if show then
                    if not r.vis then
                        r.vis = true;
                        r.lbl.Visible = true
                    end
                    if curY ~= r.y then
                        r.y = curY
                        r.lbl.Position = UDim2.new(0, 0, 0, curY)
                    end
                    if txt ~= r.text then
                        r.text = txt
                        r.lbl.Text = txt
                    end
                    local cUse = col or C.TEXT_WHITE
                    if cUse ~= r.col then
                        r.col = cUse
                        r.lbl.TextColor3 = cUse
                    end
                    return curY + 14
                elseif r.vis then
                    r.vis = false
                    r.lbl.Visible = false
                end
                return curY
            end
            local pal = {
                accent = C.TEXT_WHITE,
                edge = C.TEXT_SOFT,
                white = C.TEXT_WHITE,
                soft = C.TEXT_SOFT,
                muted = C.TEXT_MUTED
            }
            local function syncTheme(t)
                local cEdge = t.logoEdge or t.accent
                local cAct = t.tabIconAct or t.accent
                pal.accent = cAct
                pal.edge = cEdge
                if brandGrad then
                    pcall(function()
                        brandGrad.Color = ColorSequence.new({
                            ColorSequenceKeypoint.new(0, C.WHITE),
                            ColorSequenceKeypoint.new(0.5, C.TEXT_WHITE),
                            ColorSequenceKeypoint.new(1, cEdge),
                        })
                    end)
                elseif brandLbl then
                    brandLbl.TextColor3 = cAct
                end
                if barGrad then
                    pcall(function()
                        barGrad.Color = ColorSequence.new({
                            ColorSequenceKeypoint.new(0, cEdge),
                            ColorSequenceKeypoint.new(0.5, C.WHITE),
                            ColorSequenceKeypoint.new(1, cAct),
                        })
                    end)
                elseif barFrame then
                    barFrame.BackgroundColor3 = cAct
                end
            end
            syncTheme(theme)
            themeUpdaters[# themeUpdaters + 1] = syncTheme
            local prevVis, prevPosKey = false, nil
            local function applyPos(dragPos)
                local key = dragPos and (tostring(dragPos[1]) .. "," .. tostring(dragPos[2])) or "default"
                if key == prevPosKey then
                    return
                end
                prevPosKey = key
                if dragPos then
                    local gs = screenGui.AbsoluteSize
                    local sw = gs.X > 1 and gs.X or 1280
                    local sh = gs.Y > 1 and gs.Y or 720
                    wrap.AnchorPoint = Vector2.new(0, 0)
                    wrap.Position = UDim2.new(0, math.floor(dragPos[1] * sw + 0.5), 0, math.floor(dragPos[2] * sh + 0.5))
                else
                    wrap.AnchorPoint = Vector2.new(0.5, 0)
                    wrap.Position = UDim2.new(0.5, 0, 0.5, 18)
                end
            end
            local prevBrand, prevBar, prevBarY = true, true, 16
            return {
                getPalette = function()
                    return pal
                end,
                getFrame = function()
                    return wrap
                end,
                getGui = function()
                    return screenGui
                end,
                setDrag = function(fx, fy)
                    applyPos({
                        fx,
                        fy
                    })
                end,
                update = function(visible, dragPos, showBrand, showBar, items)
                    if not wrap then
                        return
                    end
                    local b = (visible == true)
                    if b ~= prevVis then
                        prevVis = b
                        wrap.Visible = b
                    end
                    if not b then
                        return
                    end
                    applyPos(dragPos)
                    local sBrand = (showBrand == true)
                    local sBar = (showBar == true)
                    local curY = 0
                    if sBrand ~= prevBrand then
                        prevBrand = sBrand
                        if brandLbl then
                            brandLbl.Visible = sBrand
                        end
                    end
                    if sBrand then
                        curY = 15
                    end
                    if sBar then
                        if sBrand then
                            curY = curY + 1
                        end
                        if not prevBar then
                            prevBar = true
                            if barFrame then
                                barFrame.Visible = true
                            end
                        end
                        if curY ~= prevBarY then
                            prevBarY = curY
                            if barFrame then
                                barFrame.Position = UDim2.new(0.5, 0, 0, curY)
                            end
                        end
                        curY = curY + 5
                    else
                        if prevBar then
                            prevBar = false
                            if barFrame then
                                barFrame.Visible = false
                            end
                        end
                        if sBrand then
                            curY = curY + 2
                        end
                    end
                    items = items or {}
                    for i = 1, # rows do
                        local it = items[i]
                        curY = syncHudRow(rows[i], it ~= nil, curY, it and it[1], it and it[2])
                    end
                end,
            }
        end
        function win:createSkeetIndicators()
            local MAX_ROWS = 10
            local RING_SEGS = 16
            local wrap = newObj("Frame", {
                Visible = false,
                Active = false,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 14, 0, 0),
                Size = UDim2.new(0, 220, 1, 0),
                ZIndex = 11,
                Parent = screenGui,
            })
            local bgSeq = ColorSequence.new(C.BLACK)
            local alphaSeq = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.10, 0.42),
                NumberSequenceKeypoint.new(0.55, 0.48),
                NumberSequenceKeypoint.new(1, 1),
            })
            local ringAngles = {}
            for s = 1, RING_SEGS do
                local th = - math.pi * 0.5 + (s - 0.5) * (2 * math.pi / RING_SEGS)
                ringAngles[s] = {
                    px = math.cos(th) * 5.2,
                    py = math.sin(th) * 5.2,
                    rot = math.deg(th) + 90,
                }
            end
            local rows = {}
            for i = 1, MAX_ROWS do
                local holder = newObj("Frame", {
                    Visible = false,
                    Active = false,
                    AnchorPoint = Vector2.new(0, 0.5),
                    BackgroundColor3 = C.BLACK,
                    BackgroundTransparency = 0,
                    BorderSizePixel = 0,
                    Position = UDim2.new(0, 0, 0.68, - (i - 1) * 31),
                    Size = UDim2.new(0, 96, 0, 28),
                    ZIndex = 11,
                    Parent = wrap,
                })
                newObj("UIGradient", {
                    Color = bgSeq,
                    Transparency = alphaSeq,
                    Parent = holder,
                })
                local shadowLbl = newObj("TextLabel", {
                    BackgroundTransparency = 1,
                    Position = UDim2.new(0, 11, 0, 0),
                    Size = UDim2.new(1, - 16, 1, 0),
                    Font = Enum.Font.SourceSansBold,
                    Text = "",
                    TextColor3 = C.BLACK,
                    TextTransparency = 0.22,
                    TextSize = 23,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ZIndex = 12,
                    Parent = holder,
                })
                local lbl = newObj("TextLabel", {
                    BackgroundTransparency = 1,
                    Position = UDim2.new(0, 10, 0, - 1),
                    Size = UDim2.new(1, - 16, 1, 0),
                    Font = Enum.Font.SourceSansBold,
                    Text = "",
                    TextColor3 = C.WHITE,
                    TextSize = 23,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    ZIndex = 13,
                    Parent = holder,
                })
                local ringBox = newObj("Frame", {
                    Visible = false,
                    Active = false,
                    AnchorPoint = Vector2.new(0, 0.5),
                    BackgroundTransparency = 1,
                    BorderSizePixel = 0,
                    Position = UDim2.new(0, 62, 0.5, 0),
                    Size = UDim2.new(0, 14, 0, 14),
                    ZIndex = 13,
                    Parent = holder,
                })
                local fgSegs = {}
                for s = 1, RING_SEGS do
                    local a = ringAngles[s]
                    newObj("Frame", {
                        Active = false,
                        AnchorPoint = Vector2.new(0.5, 0.5),
                        BackgroundColor3 = C.BLACK,
                        BackgroundTransparency = 0.42,
                        BorderSizePixel = 0,
                        Position = UDim2.new(0.5, a.px, 0.5, a.py),
                        Rotation = a.rot,
                        Size = UDim2.new(0, 3, 0, 2),
                        ZIndex = 13,
                        Parent = ringBox,
                    })
                    local fg = newObj("Frame", {
                        Visible = false,
                        Active = false,
                        AnchorPoint = Vector2.new(0.5, 0.5),
                        BackgroundColor3 = Color3.fromRGB(150, 200, 60),
                        BorderSizePixel = 0,
                        Position = UDim2.new(0.5, a.px, 0.5, a.py),
                        Rotation = a.rot,
                        Size = UDim2.new(0, 3, 0, 2),
                        ZIndex = 14,
                        Parent = ringBox,
                    })
                    addCorner(fg, 1)
                    fgSegs[s] = fg
                end
                rows[i] = {
                    holder = holder,
                    shadowLbl = shadowLbl,
                    lbl = lbl,
                    ringBox = ringBox,
                    fgSegs = fgSegs,
                    vis = false,
                    slotIdx = - 1,
                    oy = - 999,
                    text = "",
                    col = nil,
                    ringVis = false,
                    activeSegs = - 1,
                    pillW = - 1,
                    ringX = - 1,
                }
            end
            local prevVis = false
            return {
                update = function(visible, offsetY, items)
                    if not wrap then
                        return
                    end
                    local show = (visible == true) and type(items) == "table" and # items > 0
                    if show ~= prevVis then
                        prevVis = show
                        wrap.Visible = show
                    end
                    if not show then
                        return
                    end
                    local oy = offsetY or 0
                    local count = math.min(# items, MAX_ROWS)
                    for i = 1, MAX_ROWS do
                        local r = rows[i]
                        if i <= count then
                            local it = items[i]
                            if not r.vis then
                                r.vis = true
                                r.holder.Visible = true
                            end
                            if r.slotIdx ~= i or r.oy ~= oy then
                                r.slotIdx = i
                                r.oy = oy
                                r.holder.Position = UDim2.new(0, 0, 0.68, - (i - 1) * 31 - oy)
                            end
                            local txt = tostring(it.text or "")
                            if txt ~= r.text then
                                r.text = txt
                                r.lbl.Text = txt
                                r.shadowLbl.Text = txt
                            end
                            local hasPct = (type(it.pct) == "number")
                            local okB, bx = pcall(function()
                                return r.lbl.TextBounds and r.lbl.TextBounds.X or 0
                            end)
                            local txtW = (okB and bx and bx > 4) and bx or (# txt * 11)
                            local wantW = math.clamp(math.floor(txtW + (hasPct and 44 or 28)), 64, 196)
                            if wantW ~= r.pillW then
                                r.pillW = wantW
                                r.holder.Size = UDim2.new(0, wantW, 0, 28)
                            end
                            local wantRingX = math.floor(txtW + 17)
                            if hasPct and wantRingX ~= r.ringX then
                                r.ringX = wantRingX
                                r.ringBox.Position = UDim2.new(0, wantRingX, 0.5, 0)
                            end
                            local col = it.col or C.WHITE
                            local colChanged = (col ~= r.col)
                            if colChanged then
                                r.col = col
                                r.lbl.TextColor3 = col
                            end
                            if hasPct ~= r.ringVis then
                                r.ringVis = hasPct
                                r.ringBox.Visible = hasPct
                            end
                            if hasPct then
                                local segs = math.clamp(math.floor(math.clamp(it.pct, 0, 1) * RING_SEGS + 0.5), 0, RING_SEGS)
                                if segs ~= r.activeSegs or colChanged then
                                    r.activeSegs = segs
                                    for s = 1, RING_SEGS do
                                        local fg = r.fgSegs[s]
                                        fg.Visible = (s <= segs)
                                        if colChanged then
                                            fg.BackgroundColor3 = col
                                        end
                                    end
                                end
                            end
                        elseif r.vis then
                            r.vis = false
                            r.holder.Visible = false
                        end
                    end
                end,
            }
        end
        local toastWrap = newObj("Frame", {
            Active = false,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.new(1, - 18, 1, - 18),
            Size = UDim2.new(0, 260, 0, 220),
            ZIndex = 90,
            Parent = screenGui,
        })
        newObj("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            VerticalAlignment = Enum.VerticalAlignment.Bottom,
            Padding = UDim.new(0, 6),
            Parent = toastWrap,
        })
        function win:toast(titleStr, msgStr, durSec)
            if not uiAlive or not toastWrap then
                return
            end
            local card = newObj("Frame", {
                Active = false,
                BackgroundColor3 = C.CARD_BG,
                BorderSizePixel = 0,
                Size = UDim2.new(0, 246, 0, 44),
                ZIndex = 91,
                Parent = toastWrap,
            })
            addCorner(card, 6)
            addStroke(card, C.BORDER_HOV, 1)
            newObj("Frame", {
                Active = false,
                BackgroundColor3 = theme.logoEdge or theme.accent,
                BorderSizePixel = 0,
                Position = UDim2.new(0, 0, 0, 6),
                Size = UDim2.new(0, 2, 1, - 12),
                ZIndex = 92,
                Parent = card,
            })
            newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 10, 0, 5),
                Size = UDim2.new(1, - 16, 0, 15),
                Font = Enum.Font.GothamMedium,
                Text = tostring(titleStr or "mioclient.me"),
                TextColor3 = C.TEXT_WHITE,
                TextSize = 11,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 92,
                Parent = card,
            })
            newObj("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.new(0, 10, 0, 22),
                Size = UDim2.new(1, - 16, 0, 15),
                Font = Enum.Font.Gotham,
                Text = tostring(msgStr or ""),
                TextColor3 = C.TEXT_SOFT,
                TextSize = 11,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment.Left,
                ZIndex = 92,
                Parent = card,
            })
            task.delay(tonumber(durSec) or 2.2, function()
                pcall(function()
                    if card then
                        card:Destroy()
                    end
                end)
            end)
        end
        function win:destroy()
            uiAlive = false
            closePopup()
            activeSlider = nil
            activeScrollDrag = false
            dragWin = nil
            capturingKey = nil
            releaseFocusedTextBox()
            setCursor(false)
            for i = 1, # connections do
                pcall(function()
                    connections[i]:Disconnect()
                end)
            end
            connections = {}
            pcall(function()
                screenGui:Destroy()
            end)
        end
        setCursor(true)
        return win
    end
end
local function startMioclient()
    local mFloor, mAbs, mClamp, mMin, mMax = math.floor, math.abs, math.clamp, math.min, math.max
    local mSin, mCos, mSqrt, mRandom, mPi = math.sin, math.cos, math.sqrt, math.random, math.pi
    local alive = true
    local win = nil
    local tickConn = nil
    local function getLocalSafe()
        if not localPlayer then
            pcall(function()
                localPlayer = game:GetService("Players").LocalPlayer
            end)
        end
        return localPlayer
    end
    local THEME_LIST = {
        "Arctic Blue",
        "Recurrence Mono",
        "Neverlose Blue",
        "Crimson",
        "Mint",
        "Amethyst",
        "Amber Gold",
        "Rose",
    }
    local function getUserIdStr()
        local lp = getLocalSafe()
        if lp then
            local okU, uid = pcall(function()
                return lp.UserId
            end)
            if okU and uid ~= nil then
                return tostring(uid)
            end
        end
        return "0"
    end
    local function encodeJsonRaw(tbl)
        if type(json) == "table" and type(json.stringify) == "function" then
            local okJ, res = pcall(json.stringify, tbl)
            if okJ and type(res) == "string" and # res > 1 then
                return res
            end
        end
        local okH, hs = pcall(function()
            return game:GetService("HttpService")
        end)
        if okH and hs then
            local okE, res = pcall(function()
                return hs:JSONEncode(tbl)
            end)
            if okE and type(res) == "string" and # res > 1 then
                return res
            end
        end
        return nil
    end
    local function decodeJsonRaw(raw)
        if type(raw) == "table" then
            return raw
        end
        if type(raw) ~= "string" or # raw < 2 then
            return nil
        end
        if type(json) == "table" and type(json.parse) == "function" then
            local okJ, tbl = pcall(json.parse, raw)
            if okJ and type(tbl) == "table" then
                return tbl
            end
        end
        local okH, hs = pcall(function()
            return game:GetService("HttpService")
        end)
        if okH and hs then
            local okD, tbl = pcall(function()
                return hs:JSONDecode(raw)
            end)
            if okD and type(tbl) == "table" then
                return tbl
            end
        end
        return nil
    end
    local PersistStore = {}
    do
        local function keyToAttr(key)
            return "AT_S_" .. tostring(key):gsub("[^%w_]", "_")
        end
        local function keyToFile(key)
            return "mioclient/" .. tostring(key):gsub("[^%w_%-%.]", "_") .. ".json"
        end
        local function getGlobalBucket(root)
            if type(root) ~= "table" then
                return nil
            end
            local okG, b = pcall(function()
                if type(root.__mioclientPersist) ~= "table" then
                    root.__mioclientPersist = {}
                end
                return root.__mioclientPersist
            end)
            return (okG and type(b) == "table") and b or nil
        end
        function PersistStore.write(key, tbl)
            if type(tbl) ~= "table" then
                return false
            end
            local serialized = encodeJsonRaw(tbl)
            local savedAny = false
            if type(database) == "table" and type(database.write) == "function" then
                local okW = pcall(database.write, key, serialized or tbl)
                if type(database.flush) == "function" then
                    pcall(database.flush)
                end
                if okW then
                    savedAny = true
                end
            end
            local lp = getLocalSafe()
            if lp and serialized then
                local okA = pcall(function()
                    lp:SetAttribute(keyToAttr(key), serialized)
                end)
                if okA then
                    savedAny = true
                end
            end
            if serialized and type(writefile) == "function" then
                pcall(function()
                    if type(isfolder) == "function" and type(makefolder) == "function" then
                        if not isfolder("mioclient") then
                            makefolder("mioclient")
                        end
                    elseif type(makefolder) == "function" then
                        pcall(makefolder, "mioclient")
                    end
                    writefile(keyToFile(key), serialized)
                    savedAny = true
                end)
            end
            if serialized then
                local bG = getGlobalBucket(_G)
                if bG then
                    bG[key] = serialized;
                    savedAny = true
                end
                local bS = getGlobalBucket(shared)
                if bS then
                    bS[key] = serialized;
                    savedAny = true
                end
            end
            return savedAny
        end
        function PersistStore.read(key)
            if type(database) == "table" and type(database.read) == "function" then
                local okR, raw = pcall(database.read, key)
                if okR and raw ~= nil then
                    local parsed = decodeJsonRaw(raw)
                    if type(parsed) == "table" then
                        return parsed
                    end
                end
            end
            local lp = getLocalSafe()
            if lp then
                local okA, raw = pcall(function()
                    return lp:GetAttribute(keyToAttr(key))
                end)
                if okA and type(raw) == "string" and # raw > 1 then
                    local parsed = decodeJsonRaw(raw)
                    if type(parsed) == "table" then
                        return parsed
                    end
                end
            end
            if type(readfile) == "function" then
                local okF, raw = pcall(function()
                    local fp = keyToFile(key)
                    if type(isfile) == "function" and not isfile(fp) then
                        return nil
                    end
                    return readfile(fp)
                end)
                if okF and type(raw) == "string" and # raw > 1 then
                    local parsed = decodeJsonRaw(raw)
                    if type(parsed) == "table" then
                        return parsed
                    end
                end
            end
            local bG = getGlobalBucket(_G)
            if bG and bG[key] ~= nil then
                local parsed = decodeJsonRaw(bG[key])
                if type(parsed) == "table" then
                    return parsed
                end
            end
            local bS = getGlobalBucket(shared)
            if bS and bS[key] ~= nil then
                local parsed = decodeJsonRaw(bS[key])
                if type(parsed) == "table" then
                    return parsed
                end
            end
            return nil
        end
    end
    local uidStr = getUserIdStr()
    local cfgKey = "mioclient.cfg.v1." .. uidStr
    local flushConfigsOnShutdown = nil
    local AA_STATES = {
        "Global",
        "Standing",
        "Moving",
        "Slowwalk",
        "Crouching",
        "Air",
        "Air + Duck"
    }
    local AA_PRESETS = {
        "Mioclient Meta",
        "Jitter",
        "Defensive Tank",
        "Roll Breaker"
    }
    local function makeDefaultAAProfile(isGlobal)
        return {
            enabled = isGlobal == true,
            pitch = "Down",
            yawBase = "At Targets",
            yawOffset = 0,
            yawJitter = "Center",
            jitterRange = 26,
            jitterSpeed = 2,
            desyncMode = "Jitter",
            desyncLeft = 86,
            desyncRight = 86,
            rollMode = "Follow Side",
            rollAmount = 80,
            fakePitch = "Down",
        }
    end
    local function buildDefaultAAProfiles()
        local out = {}
        for i = 1, # AA_STATES do
            local st = AA_STATES[i]
            out[st] = makeDefaultAAProfile(st == "Global")
        end
        return out
    end
    local function deepCopyTbl(src)
        if type(src) ~= "table" then
            return src
        end
        local dst = {}
        for k, v in pairs(src) do
            dst[k] = (type(v) == "table") and deepCopyTbl(v) or v
        end
        return dst
    end
    local function mergeAAProfiles(savedProfs)
        local merged = buildDefaultAAProfiles()
        if type(savedProfs) ~= "table" then
            return merged
        end
        for i = 1, # AA_STATES do
            local st = AA_STATES[i]
            local sp = savedProfs[st]
            local dp = merged[st]
            if type(sp) == "table" then
                for k, dv in pairs(dp) do
                    if sp[k] ~= nil and type(sp[k]) == type(dv) then
                        dp[k] = sp[k]
                    end
                end
            end
        end
        merged["Global"].enabled = true
        return merged
    end
    local cfg = {
theme = "Arctic Blue",
toggleKey = "P",
showCursor = true,
posX = nil,
posY = nil,
resEnabled = true,
resMode = "Adaptive",
maxDesync = 86,
missLimit = 2,
resHitMemory = true,
resFreestand = true,
resJitterDamper = true,
resFakePitch = true,
resSafeJitter = true,
resAntiExploit = true,
baimEnabled = true,
baimLethalHp = 52,
baimAfterMisses = 2,
baimInAir = true,
baimDefensive = true,
baimForceHitboxes = false,
autoHc = true,
autoHcStrict = "Strict",
autoHcSpreadFb = true,
autoHcDtBoost = true,
autoHcLethalBoost = true,
jsEnabled = true,
jsHitchance = 58,
jsApexOnly = false,
jsPreferHead = true,
knifeDtEnabled = false,
knifeDtTicks = 14,
knifeDtMode = "Both",
aaEnabled = false,
aaPreset = "Mioclient Meta",
aaRespectManual = true,
aaShowFake = false,
aaFreestand = true,
aaAntiBrute = true,
aaDefensive = true,
aaFakeLag = false,
aaLagLimit = 6,
aaLagVar = 15,
aaProfiles = buildDefaultAAProfiles(),
xhairHud = true,
xhairHc = true,
xhairMinDmg = true,
xhairDmgMode = "Auto",
xhairManual = true,
xhairBrand = true,
xhairBar = true,
xhairOffsetY = 18,
partEnabled = true,
partOnHit = true,
partOnKill = true,
partAsh = true,
partLines = true,
partAmount = 100,
partAlwaysOnTop = true,
nadeHelper = true,
nadeThroughWalls = true,
nadeThrowType = "Stand",
nadeSpotName = "",
hbEnabled = true,
hbLive = true,
hbOnShot = true,
hbAimPoint = true,
hbThroughWalls = true,
hbShotTime = 1.2,
hatEnabled = false,
hatStyle = "Filled",
hatColor = "Theme",
hatOpacity = 55,
hatRadius = 15,
hatHeight = 7,
hatThroughWalls = false,
dmgPopEnabled = true,
dmgPopDuration = 10,
velGraph = false,
velGraphY = 120,
keystrokes = false,
ksPos = "Bottom Left",
oofEnabled = false,
oofRadius = 110,
oofSize = 11,
oofOpacity = 85,
oofPulse = true,
oofOnlyOffscreen = true,
penXhair = false,
penXhairSize = 3,
penXhairOnlyWall = false,
tracerEnabled = false,
tracerStyle = "Neon Glow",
tracerDuration = 15,
tracerThickness = 2,
tracerImpact = true,
tracerThroughWalls = true,
tracerOnlyHit = false,
hsEnabled = false,
hsPreset = "Skeet",
hsCustomId = "",
hsVolume = 100,
hsPitch = 100,
ksEnabled = false,
ksPreset = "Neverlose",
ksCustomId = "",
ksVolume = 100,
ksPitch = 100,
clantagEnabled = false,
clantagPreset = "mioclient.me",
clantagCustom = "mioclient.me",
clantagSpeed = 300,
ttEnabled = false,
ttPreset = "Polite",
ttCustom = "sit, folded, wrong angle, mioclient diff, back to lobby",
ttCooldown = 2,
ttHeadOnly = false,
dsEnabled = false,
dsPreset = "Lag",
dsCustom = "ping diff, w pingplay, ur lower ping then me",
dsCooldown = 3,
nsEnabled = true,
nsAutoStop = true,
nsJumpscout = true,
ksDragX = -1,
ksDragY = -1,
velGraphDragX = -1,
velGraphDragY = -1,
xhairRes = false,
xhairCfd = false,
xhairHits = false,
xhairDragX = -1,
xhairDragY = -1,
clantagStyle = "Typewriter",
dsResend = true,
hsSafeLow = true,
hsSafeBelow = 32,
posOneWayKey = "None",
wbLearn = true,
posHelper = true,
posThroughWalls = true,
posType = "Hold",
posName = "",
posSaveKey = "None",
posDeleteKey = "None",
pkEnabled = false,
pkKey = "None",
pkHold = 6,
pkDragX = -1,
pkDragY = -1,
debugLogs = false,}
    local rawPrint = print
    local function print(...)
        if cfg.debugLogs then
            rawPrint(...)
        end
    end
    local DEFAULT_CFG = deepCopyTbl(cfg)
    do
        local saved = PersistStore.read(cfgKey)
        if type(saved) ~= "table" and uidStr ~= "0" then
            saved = PersistStore.read("mioclient.cfg.v1.0")
        end
        if type(saved) == "table" then
            for k, v in pairs(saved) do
                if k == "aaProfiles" and type(v) == "table" then
                    cfg.aaProfiles = mergeAAProfiles(v)
                elseif cfg[k] ~= nil and type(cfg[k]) == type(v) then
                    cfg[k] = v
                end
            end
            if finite(saved.posX) and finite(saved.posY) then
                cfg.posX, cfg.posY = saved.posX, saved.posY
            end
        end
    end
    local function saveConfig(showToast)
        PersistStore.write(cfgKey, deepCopyTbl(cfg))
        if showToast then
            if type(notify) == "function" then
                pcall(notify, SCRIPT_NAME, "Settings saved", 2.0, false)
            elseif win and win.toast then
                win:toast(SCRIPT_NAME, "Settings saved", 2.0)
            end
        end
    end
    local function normDeg(deg)
        if not finite(deg) then
            return 0
        end
        return ((deg + 180) % 360) - 180
    end
    local function angDiff(a, b)
        return (((a or 0) - (b or 0) + 180) % 360) - 180
    end
    local hudState = {
        hcDisplay = nil,
        hcAct = false,
        minDmg = nil,
        dmgAct = false,
        manualDir = "",
        xhairHcStr = "HC: -",
        xhairDmgStr = "DMG: -",
        xhairDmgAct = false,
        xhairManStr = "MAN: AUTO",
        xhairManAct = false,
    }
    local ahc = {
        hasValue = false,
        currentHC = 0,
        headHC = 0,
        bodyHC = 0,
        bias = 0,
        lastSpreadAt = 0,
        lastDecayAt = 0,
        lastTickAt = 0,
        weaponLabel = "",
        reason = "OFF",
        manualYield = false,
        lastAppliedHC = nil,
        lastHeadHC = nil,
        lastBodyHC = nil,
        nextPenTick = 0,
        penTarg = nil,
        penPart = "",
        cachedDmg = 0,
        cachedWb = false,
        cachedWalls = 0,
        settleTarg = nil,
        settlePart = "",
        settleSince = 0,
        prevLiveHC = nil,
    }
    local AutoHC = {}
    local Jumpscout = {}
    local AABuilder = {}
    local jsState = {
        active = false,
        currentHC = 0,
        lastHC = nil,
        didPrio = false,
    }
    local hudRefs = {
        scannedAt = - 10,
        tries = 0,
        scanning = false,
        ready = false,
        logged = false,
        dmgOvBinds = {},
        dmgOvVals = {},
        dmgOvModes = {},
        dmgBaseVals = {},
        hcOvBinds = {},
        hcOvVals = {},
        hcBaseVals = {},
        manLeft = {},
        manRight = {},
        manBack = {},
        manSel = {},
        fakeDuck = {},
        freestand = {},
        forceBaim = {},
        safePoint = {},
    }
    local function readUiValTableSafe(el)
        if el == nil then
            return nil
        end
        local t = type(el)
        if t == "boolean" or t == "number" or t == "string" then
            return el
        end
        if t == "table" or t == "userdata" then
            if type(ui) == "table" and type(ui.get) == "function" then
                local okU, vu, v2 = pcall(ui.get, el)
                if okU and vu ~= nil then
                    return vu, v2
                end
            end
            local okG, gFn = pcall(function()
                return el.get or el.Get or el.GetValue
            end)
            if okG and type(gFn) == "function" then
                local ok, v, v2 = pcall(gFn, el)
                if ok and v ~= nil then
                    return v, v2
                end
            end
            local okV, v = pcall(function()
                return el.Value or el.value
            end)
            if okV and v ~= nil then
                return v
            end
        end
        return nil
    end
    local bindToggleMem = {}
    local bindUis = nil
    pcall(function()
        bindUis = game:GetService("UserInputService")
    end)
    local function isBindKeyPressed(rawKey)
        if rawKey == nil then
            return false
        end
        local kStr = nil
        if type(rawKey) == "string" then
            kStr = trimStr(rawKey)
        else
            local okN, nm = pcall(function()
                return rawKey.Name
            end)
            if okN and type(nm) == "string" then
                kStr = nm
            end
        end
        if not kStr or kStr == "" then
            return false
        end
        local low = string.lower(kStr)
        if low == "none" or low == "off" or low == "unbound" or low == "-" then
            return false
        end
        if low == "always" or low == "always on" or low == "on" then
            return true
        end
        kStr = kStr:gsub("^Enum%.KeyCode%.", ""):gsub("^Enum%.UserInputType%.", "")
        low = string.lower(kStr)
        local mouseBtn = nil
        if low == "mousebutton1" or low == "mb1" or low == "m1" or low == "mouse1" then
            mouseBtn = 1
        elseif low == "mousebutton2" or low == "mb2" or low == "m2" or low == "mouse2" then
            mouseBtn = 2
        elseif low == "mousebutton3" or low == "mb3" or low == "m3" or low == "mouse3" then
            mouseBtn = 3
        end
        if mouseBtn then
            if type(input) == "table" and type(input.is_mouse_down) == "function" then
                local ok, v = pcall(input.is_mouse_down, mouseBtn)
                if ok and v == true then
                    return true
                end
            end
            if bindUis then
                local uit = (mouseBtn == 1 and Enum.UserInputType.MouseButton1) or (mouseBtn == 2 and Enum.UserInputType.MouseButton2) or Enum.UserInputType.MouseButton3
                local okU, vU = pcall(function()
                    return bindUis:IsMouseButtonPressed(uit)
                end)
                if okU and vU == true then
                    return true
                end
            end
            return false
        end
        if NeverloseUI.isKeyDownSafe and NeverloseUI.isKeyDownSafe(kStr) then
            return true
        end
        return false
    end
    local function readUiBindActive(el, forcedMode, modeRefs)
        if el == nil then
            return false
        end
        local te = type(el)
        if te == "table" or te == "userdata" then
            local okM, mFn = pcall(function()
                return el.is_active or el.IsActive or el.get_state or el.GetState or el.get_active or el.GetActive or el.is_down or el.IsDown
            end)
            if okM and type(mFn) == "function" then
                local okA, act = pcall(mFn, el)
                if okA and type(act) == "boolean" then
                    return act
                end
            end
            for _, prop in ipairs({
                "Active",
                "active",
                "State",
                "state",
                "Toggled",
                "toggled",
                "Down",
                "down"
            }) do
                local okP, pv = pcall(function()
                    return el[prop]
                end)
                if okP and type(pv) == "boolean" then
                    return pv
                end
            end
        end
        local v1, v2 = readUiValTableSafe(el)
        if type(v2) == "boolean" then
            return v2
        end
        if type(v1) == "boolean" then
            return v1
        end
        local keyCandidate = nil
        local modeStr = nil
        if type(v1) == "table" then
            if v1.active ~= nil then
                return v1.active == true
            end
            if v1.Active ~= nil then
                return v1.Active == true
            end
            if v1.state ~= nil then
                return v1.state == true
            end
            if v1.State ~= nil then
                return v1.State == true
            end
            if v1.enabled ~= nil then
                return v1.enabled == true
            end
            if v1.Enabled ~= nil then
                return v1.Enabled == true
            end
            if v1.toggled ~= nil then
                return v1.toggled == true
            end
            if v1.Toggled ~= nil then
                return v1.Toggled == true
            end
            keyCandidate = v1.key or v1.Key or v1.keycode or v1.KeyCode
            modeStr = v1.mode or v1.Mode
        elseif type(v1) == "string" or type(v1) == "userdata" then
            keyCandidate = v1
        end
        if forcedMode == "Toggle" or forcedMode == "Hold" then
            modeStr = forcedMode
        else
            if modeStr == nil and (te == "table" or te == "userdata") then
                local okGM, gmFn = pcall(function()
                    return el.get_mode or el.GetMode
                end)
                if okGM and type(gmFn) == "function" then
                    local okMv, mv = pcall(gmFn, el)
                    if okMv and type(mv) == "string" then
                        modeStr = mv
                    end
                end
                if modeStr == nil then
                    for _, mp in ipairs({
                        "Mode",
                        "mode",
                        "BindMode",
                        "bind_mode",
                        "KeyMode",
                        "key_mode"
                    }) do
                        local okMd, md = pcall(function()
                            return el[mp]
                        end)
                        if okMd and type(md) == "string" and # md > 0 then
                            modeStr = md;
                            break
                        end
                    end
                end
            end
            if modeStr == nil and type(modeRefs) == "table" then
                for i = 1, # modeRefs do
                    local mv = readUiValTableSafe(modeRefs[i].el)
                    if type(mv) == "string" and # mv > 0 then
                        modeStr = mv;
                        break
                    end
                end
            end
            if modeStr == nil and forcedMode == "Auto" then
                modeStr = "Toggle"
            end
        end
        if keyCandidate ~= nil then
            local mLow = type(modeStr) == "string" and string.lower(modeStr) or ""
            if mLow == "always" or mLow == "always on" then
                return true
            end
            local typing = false
            if bindUis then
                local okF, foc = pcall(function()
                    return bindUis:GetFocusedTextBox()
                end)
                if okF and foc ~= nil then
                    typing = true
                end
            end
            if not typing and type(input) == "table" and type(input.is_typing) == "function" then
                local okT, it = pcall(input.is_typing)
                if okT and it == true then
                    typing = true
                end
            end
            local blocked = typing or not isRbxFocused() or ZioBridge.isCapturing()
            local down = (not blocked) and isBindKeyPressed(keyCandidate)
            if mLow == "toggle" then
                local st = bindToggleMem[el]
                if not st then
                    st = {
                        toggled = false,
                        prevDown = false
                    }
                    bindToggleMem[el] = st
                end
                if down and not st.prevDown then
                    st.toggled = not st.toggled
                end
                st.prevDown = down
                return st.toggled
            end
            return down
        end
        return false
    end
    local function normManualStr(raw)
        if type(raw) ~= "string" or # raw == 0 then
            return nil
        end
        local low = string.lower(raw)
        if low:find("left", 1, true) or low == "l" then
            return "LEFT"
        end
        if low:find("right", 1, true) or low == "r" then
            return "RIGHT"
        end
        if low:find("back", 1, true) or low == "b" or low:find("rear", 1, true) then
            return "BACK"
        end
        return nil
    end
    local function addUniqueRef(list, seen, key, el)
        if not el or seen[el] then
            return
        end
        seen[el] = true
        list[# list + 1] = {
            key = key,
            el = el
        }
    end
    local function isInterestingHudKey(lk)
        local n = lk:gsub("[%-%_%.]", " ")
        return n:find("damage", 1, true) or n:find("dmg", 1, true) or n:find("hitchance", 1, true) or n:find("hit chance", 1, true) or n:find("manual", 1, true) or ((n:find("aa", 1, true) or n:find("yaw", 1, true)) and (n:find("left", 1, true) or n:find("right", 1, true) or n:find("back", 1, true))) or n:find("freestand", 1, true) or n:find("fake duck", 1, true) or n:find("fakeduck", 1, true) or n:find("fake crouch", 1, true) or n:find("fakecrouch", 1, true) or n:find("baim", 1, true) or n:find("body aim", 1, true) or n:find("bodyaim", 1, true) or n:find("force body", 1, true) or n:find("safe point", 1, true) or n:find("safepoint", 1, true)
    end
    local function runProbeHudRefs()
        if type(ui) ~= "table" or type(ui.list) ~= "function" then
            return false
        end
        local okL, listed = pcall(ui.list)
        if not okL or type(listed) ~= "table" then
            return false
        end
        local dmgOvBinds, dmgOvVals, dmgOvModes, dmgBaseVals = {}, {}, {}, {}
        local hcOvBinds, hcOvVals, hcBaseVals = {}, {}, {}
        local manLeft, manRight, manBack, manSel = {}, {}, {}, {}
        local fakeDuck, freestand, forceBaim, safePoint = {}, {}, {}, {}
        local seenOvB, seenOvV, seenOvM, seenBase = {}, {}, {}, {}
        local seenHcB, seenHcV, seenHcBase = {}, {}, {}
        local seenML, seenMR, seenMB, seenMS = {}, {}, {}, {}
        local seenFD, seenFS, seenFB, seenSP = {}, {}, {}, {}
        local ignoredToggleEls = {}
        local totalItems = 0
        local function hasBindApi(h)
            if type(h) ~= "table" and type(h) ~= "userdata" then
                return false
            end
            local ok, fn = pcall(function()
                return h.is_active or h.IsActive or h.get_state or h.GetState or h.get_active or h.GetActive
            end)
            if ok and type(fn) == "function" then
                return true
            end
            local v, v2 = readUiValTableSafe(h)
            return type(v2) == "boolean" or (type(v) == "table" and (v.active ~= nil or v.Active ~= nil or v.state ~= nil))
        end
        local function isConfigNoiseKey(n)
            return n:find("enable", 1, true) ~= nil or n:find("allow", 1, true) ~= nil or n:find("prefer", 1, true) ~= nil or n:find("mode", 1, true) ~= nil or n:find("style", 1, true) ~= nil
        end
        local function isFeatureNoiseKey(n)
            return isConfigNoiseKey(n) or n:find("after", 1, true) ~= nil or n:find("disable", 1, true) ~= nil
        end
        local function classifyEntry(rawKey, el1, el2)
            local lk = string.lower(tostring(rawKey or ""))
            if lk == "" or lk:find("mioclient", 1, true) or lk:find("crosshair hud", 1, true) or lk:find("skeet", 1, true) then
                return
            end
            totalItems = totalItems + 1
            if not isInterestingHudKey(lk) then
                return
            end
            local n = lk:gsub("[%-%_%.]", " ")
            local hasDmg = (n:find("damage", 1, true) ~= nil) or (n:find("dmg", 1, true) ~= nil)
            local hasHc = (n:find("hitchance", 1, true) ~= nil) or (n:find("hit chance", 1, true) ~= nil)
            local hasOv = (n:find("override", 1, true) ~= nil) or (n:find("ovrd", 1, true) ~= nil) or (n:find("ovr", 1, true) ~= nil)
            local isMetaNoise = (n:find("scale", 1, true) ~= nil) or (n:find("indicator", 1, true) ~= nil) or (n:find("delay", 1, true) ~= nil)
            local hasKeyHint = (n:find("key", 1, true) ~= nil) or (n:find("bind", 1, true) ~= nil)
            local cfgNoise = isConfigNoiseKey(n)
            local featNoise = isFeatureNoiseKey(n)
            if el1 ~= nil and el2 ~= nil then
                local v1 = readUiValTableSafe(el1)
                if type(v1) == "boolean" then
                    ignoredToggleEls[el1] = true
                end
            end
            local function inspectHandle(h, isSecondary)
                if not h or ignoredToggleEls[h] then
                    return
                end
                local v, v2 = readUiValTableSafe(h)
                local tv = type(v)
                local bindCapable = isSecondary or hasKeyHint or hasBindApi(h) or (type(v2) == "boolean")
                if hasDmg and not isMetaNoise then
                    if hasOv then
                        if tv == "number" and finite(v) and not isSecondary then
                            addUniqueRef(dmgOvVals, seenOvV, lk, h)
                        elseif n:find("mode", 1, true) and tv == "string" and not isSecondary then
                            addUniqueRef(dmgOvModes, seenOvM, lk, h)
                        elseif (not cfgNoise) and (bindCapable or (tv == "boolean" and el2 == nil)) then
                            addUniqueRef(dmgOvBinds, seenOvB, lk, h)
                        end
                    elseif not hasKeyHint then
                        if tv == "number" and finite(v) and not isSecondary then
                            addUniqueRef(dmgBaseVals, seenBase, lk, h)
                        elseif isSecondary then
                            addUniqueRef(dmgOvBinds, seenOvB, lk, h)
                        end
                    end
                elseif hasHc and not isMetaNoise then
                    if hasOv then
                        if tv == "number" and finite(v) and not isSecondary then
                            addUniqueRef(hcOvVals, seenHcV, lk, h)
                        elseif (not cfgNoise) and (bindCapable or (tv == "boolean" and el2 == nil)) then
                            addUniqueRef(hcOvBinds, seenHcB, lk, h)
                        end
                    elseif not hasKeyHint then
                        if tv == "number" and finite(v) and not isSecondary then
                            addUniqueRef(hcBaseVals, seenHcBase, lk, h)
                        elseif isSecondary then
                            addUniqueRef(hcOvBinds, seenHcB, lk, h)
                        end
                    end
                elseif (n:find("manual", 1, true) or ((n:find("aa", 1, true) or n:find("yaw", 1, true)) and not (n:find("desync", 1, true) or n:find("limit", 1, true) or n:find("invert", 1, true) or n:find("jitter", 1, true)))) and not n:find("respect", 1, true) then
                    if n:find("left", 1, true) and not cfgNoise then
                        if bindCapable or tv == "boolean" then
                            addUniqueRef(manLeft, seenML, lk, h)
                        end
                    elseif n:find("right", 1, true) and not cfgNoise then
                        if bindCapable or tv == "boolean" then
                            addUniqueRef(manRight, seenMR, lk, h)
                        end
                    elseif (n:find("back", 1, true) or n:find("rear", 1, true)) and not cfgNoise then
                        if bindCapable or tv == "boolean" then
                            addUniqueRef(manBack, seenMB, lk, h)
                        end
                    elseif tv == "string" and (not isSecondary) and (not hasKeyHint) then
                        addUniqueRef(manSel, seenMS, lk, h)
                    end
                elseif (n:find("fake duck", 1, true) or n:find("fakeduck", 1, true) or n:find("fake crouch", 1, true) or n:find("fakecrouch", 1, true)) and not isMetaNoise and not featNoise then
                    if bindCapable or (tv == "boolean" and el2 == nil) then
                        addUniqueRef(fakeDuck, seenFD, lk, h)
                    end
                elseif n:find("freestand", 1, true) and not isMetaNoise and not featNoise then
                    if bindCapable or (tv == "boolean" and el2 == nil) then
                        addUniqueRef(freestand, seenFS, lk, h)
                    end
                elseif (n:find("baim", 1, true) or n:find("body aim", 1, true) or n:find("bodyaim", 1, true) or n:find("force body", 1, true)) and not isMetaNoise and not featNoise then
                    if bindCapable or (tv == "boolean" and el2 == nil) then
                        addUniqueRef(forceBaim, seenFB, lk, h)
                    end
                elseif (n:find("safe point", 1, true) or n:find("safepoint", 1, true)) and not isMetaNoise and not featNoise then
                    if bindCapable or (tv == "boolean" and el2 == nil) then
                        addUniqueRef(safePoint, seenSP, lk, h)
                    end
                end
            end
            inspectHandle(el1, false)
            inspectHandle(el2, true)
        end
        if type(listed.paths) == "table" then
            for pathKey, el in pairs(listed.paths) do
                local lk = string.lower(tostring(pathKey or ""))
                if isInterestingHudKey(lk) then
                    local r1, r2 = nil, nil
                    if type(ui.reference) == "function" then
                        local okR, a, b = pcall(ui.reference, pathKey)
                        if okR then
                            r1, r2 = a, b
                        end
                    end
                    classifyEntry(pathKey, r1 or el, r2)
                elseif lk ~= "" then
                    totalItems = totalItems + 1
                end
            end
        end
        for i = 1, # listed do
            local pStr = listed[i]
            if type(pStr) == "string" then
                local lk = string.lower(pStr)
                if isInterestingHudKey(lk) then
                    local cleanPath = trimStr(pStr:gsub("%s*%[[^%]]+%]%s*$", ""))
                    local r1, r2 = nil, nil
                    if type(ui.reference) == "function" and # cleanPath > 0 then
                        local okR, a, b = pcall(ui.reference, cleanPath)
                        if okR then
                            r1, r2 = a, b
                        end
                    end
                    classifyEntry(pStr, r1, r2)
                else
                    totalItems = totalItems + 1
                end
            end
        end
        if type(listed.flags) == "table" then
            for flagKey, el in pairs(listed.flags) do
                classifyEntry(flagKey, el, nil)
            end
        end
        local function pruneIgnored(list)
            local j = 1
            for i = 1, # list do
                if not ignoredToggleEls[list[i].el] then
                    list[j] = list[i]
                    j = j + 1
                end
            end
            for i = j, # list do
                list[i] = nil
            end
        end
        pruneIgnored(dmgOvBinds)
        pruneIgnored(hcOvBinds)
        pruneIgnored(fakeDuck)
        pruneIgnored(freestand)
        pruneIgnored(forceBaim)
        pruneIgnored(safePoint)
        pruneIgnored(manLeft)
        pruneIgnored(manRight)
        pruneIgnored(manBack)
        local function filterStrictBinds(list)
            local strict = {}
            for i = 1, # list do
                local it = list[i]
                if hasBindApi(it.el) or it.key:find("key", 1, true) or it.key:find("bind", 1, true) then
                    strict[# strict + 1] = it
                end
            end
            return # strict > 0 and strict or list
        end
        dmgOvBinds = filterStrictBinds(dmgOvBinds)
        hcOvBinds = filterStrictBinds(hcOvBinds)
        forceBaim = filterStrictBinds(forceBaim)
        fakeDuck = filterStrictBinds(fakeDuck)
        freestand = filterStrictBinds(freestand)
        safePoint = filterStrictBinds(safePoint)
        hudRefs.dmgOvBinds = dmgOvBinds
        hudRefs.dmgOvVals = dmgOvVals
        hudRefs.dmgOvModes = dmgOvModes
        hudRefs.dmgBaseVals = dmgBaseVals
        hudRefs.hcOvBinds = hcOvBinds
        hudRefs.hcOvVals = hcOvVals
        hudRefs.hcBaseVals = hcBaseVals
        hudRefs.manLeft = manLeft
        hudRefs.manRight = manRight
        hudRefs.manBack = manBack
        hudRefs.manSel = manSel
        hudRefs.fakeDuck = fakeDuck
        hudRefs.freestand = freestand
        hudRefs.forceBaim = forceBaim
        hudRefs.safePoint = safePoint
        local hasRefs = (totalItems > 0) and (# dmgOvBinds > 0 or # dmgBaseVals > 0 or # hcBaseVals > 0 or # manLeft > 0 or # manSel > 0)
        if hasRefs and not hudRefs.logged then
            hudRefs.logged = true
            local ovDiag = "-"
            if dmgOvBinds[1] then
                local bEl = dmgOvBinds[1].el
                local bv1, bv2 = readUiValTableSafe(bEl)
                ovDiag = string.format("%s [v1=%s:%s v2=%s]", tostring(dmgOvBinds[1].key), type(bv1), tostring(bv1), tostring(bv2))
            end
            local ovValDiag = dmgOvVals[1] and (tostring(dmgOvVals[1].key) .. "=" .. tostring(readUiValTableSafe(dmgOvVals[1].el))) or "-"
            print(string.format("[%s HUD] refs: dmg=%d/%d ov=%d(%s) ovVal=(%s) hc=%d man=%d/%d", SCRIPT_NAME, # dmgBaseVals, # dmgOvVals, # dmgOvBinds, ovDiag, ovValDiag, # hcBaseVals, # manLeft + # manRight + # manBack, # manSel))
        end
        return hasRefs
    end
    local function scheduleHudProbe(nowT)
        if hudRefs.ready or hudRefs.scanning or hudRefs.tries >= 40 then
            return
        end
        local cooldown = (hudRefs.tries < 10) and 0.25 or 2.5
        if (nowT - hudRefs.scannedAt) < cooldown then
            return
        end
        hudRefs.scannedAt = nowT
        hudRefs.tries = hudRefs.tries + 1
        hudRefs.scanning = true
        local fn = function()
            local okP, okFound = pcall(runProbeHudRefs)
            if okP and okFound then
                hudRefs.ready = true
            end
            hudRefs.scanning = false
        end
        if type(task) == "table" and type(task.spawn) == "function" then
            pcall(task.spawn, fn)
        else
            fn()
        end
    end
    local function classifyWeaponAlias(wName)
        if wName:find("awp", 1, true) then
            return "awp"
        end
        if wName:find("ssg", 1, true) or wName:find("scout", 1, true) then
            return "scout"
        end
        if wName:find("scar", 1, true) or wName:find("g3sg1", 1, true) or wName:find("auto", 1, true) then
            return "auto"
        end
        if wName:find("deagle", 1, true) or wName:find("revolver", 1, true) or wName:find("r8", 1, true) then
            return "heavy"
        end
        if wName:find("sniper", 1, true) then
            return "sniper"
        end
        if wName:find("ak", 1, true) or wName:find("m4", 1, true) or wName:find("aug", 1, true) or wName:find("sg", 1, true) or wName:find("famas", 1, true) or wName:find("galil", 1, true) or wName:find("rifle", 1, true) then
            return "rifle"
        end
        if wName:find("mp", 1, true) or wName:find("mac", 1, true) or wName:find("p90", 1, true) or wName:find("ump", 1, true) then
            return "smg"
        end
        if wName:find("usp", 1, true) or wName:find("glock", 1, true) or wName:find("p250", 1, true) or wName:find("tec", 1, true) or wName:find("five", 1, true) or wName:find("dual", 1, true) then
            return "pistol"
        end
        return ""
    end
    local function getActiveWeaponName()
        if type(weapon) == "table" and type(weapon.get_active) == "function" then
            local okW, wObj = pcall(weapon.get_active)
            if okW and type(wObj) == "table" then
                return string.lower(tostring(wObj.name or wObj["type"] or ""))
            end
        end
        if type(client) == "table" and type(client.get_weapon) == "function" then
            local okCW, wObj = pcall(client.get_weapon)
            if okCW and type(wObj) == "table" then
                return string.lower(tostring(wObj.name or wObj["type"] or ""))
            end
        end
        return ""
    end
    local function keyMatchesWep(k, wepLow, wepAlias)
        if wepLow ~= "" and k:find(wepLow, 1, true) then
            return true
        end
        if wepAlias ~= "" and k:find(wepAlias, 1, true) then
            return true
        end
        if wepAlias == "heavy" and (k:find("deagle", 1, true) or k:find("revolver", 1, true) or k:find("pistol", 1, true)) then
            return true
        end
        if wepLow ~= "" and (wepLow:find("glock", 1, true) or wepLow:find("usp", 1, true) or wepLow:find("p250", 1, true) or wepLow:find("tec", 1, true) or wepLow:find("five", 1, true) or wepLow:find("cz", 1, true) or wepLow:find("dual", 1, true)) and k:find("pistol", 1, true) then
            return true
        end
        return false
    end
    local function readSliderFromRefs(refs, wepLow, wepAlias, preferKeySub)
        local fallbackVal, genVal, prefVal = nil, nil, nil
        for i = 1, # refs do
            local item = refs[i]
            local v = readUiValTableSafe(item.el)
            if finite(v) then
                local iv = roundInt(v)
                if fallbackVal == nil then
                    fallbackVal = iv
                end
                if keyMatchesWep(item.key, wepLow, wepAlias) then
                    if not preferKeySub or item.key:find(preferKeySub, 1, true) then
                        return iv
                    end
                    prefVal = prefVal or iv
                elseif item.key:find("general", 1, true) or item.key:find("global", 1, true) or item.key:find("other", 1, true) then
                    if not preferKeySub or item.key:find(preferKeySub, 1, true) then
                        genVal = genVal or iv
                    end
                elseif preferKeySub and item.key:find(preferKeySub, 1, true) and prefVal == nil then
                    prefVal = iv
                end
            end
        end
        return genVal or prefVal or fallbackVal
    end
    local function anyBindActive(refs, forcedMode, modeRefs)
        for i = 1, # refs do
            if readUiBindActive(refs[i].el, forcedMode, modeRefs) then
                return true, refs[i].key
            end
        end
        return false, nil
    end
    local function readHudMinDamage(wepLow, wepAlias)
        local ovActive, activeKey = anyBindActive(hudRefs.dmgOvBinds, cfg.xhairDmgMode, hudRefs.dmgOvModes)
        local ovVal = nil
        if # hudRefs.dmgOvVals > 0 then
            for i = 1, # hudRefs.dmgOvVals do
                local item = hudRefs.dmgOvVals[i]
                local v = readUiValTableSafe(item.el)
                if finite(v) then
                    if ovVal == nil then
                        ovVal = roundInt(v)
                    end
                    if keyMatchesWep(item.key, wepLow, wepAlias) or (activeKey and item.key == activeKey) then
                        ovVal = roundInt(v)
                        break
                    end
                end
            end
        end
        if ovActive and ovVal ~= nil then
            return ovVal, true
        end
        local baseVal = readSliderFromRefs(hudRefs.dmgBaseVals, wepLow, wepAlias, "min")
        local okDmg, dVal = false, nil
        if type(rage) == "table" and type(rage.get_min_damage) == "function" then
            okDmg, dVal = pcall(rage.get_min_damage)
        end
        local liveVal = (okDmg and finite(dVal) and dVal >= 0) and roundInt(dVal) or nil
        if not ovActive and liveVal ~= nil and baseVal ~= nil and liveVal ~= baseVal then
            if ovVal == nil or liveVal == ovVal then
                ovActive = true
            end
        end
        if ovActive then
            return liveVal or ovVal or baseVal, true
        end
        if liveVal ~= nil and liveVal > 0 then
            return liveVal, false
        end
        if baseVal ~= nil then
            return baseVal, false
        end
        if liveVal ~= nil then
            return liveVal, false
        end
        return nil, false
    end
    local function readHudHitchance(wepLow, wepAlias)
        local ovActive, activeKey = anyBindActive(hudRefs.hcOvBinds)
        if ovActive and # hudRefs.hcOvVals > 0 then
            local chosenVal = nil
            for i = 1, # hudRefs.hcOvVals do
                local item = hudRefs.hcOvVals[i]
                local v = readUiValTableSafe(item.el)
                if finite(v) then
                    if chosenVal == nil then
                        chosenVal = roundInt(v)
                    end
                    if keyMatchesWep(item.key, wepLow, wepAlias) or (activeKey and item.key == activeKey) then
                        chosenVal = roundInt(v)
                        break
                    end
                end
            end
            if chosenVal ~= nil then
                return mClamp(chosenVal, 0, 100), true
            end
        end
        if jsState.active and finite(jsState.currentHC) then
            return mClamp(roundInt(jsState.currentHC), 0, 100), true
        end
        if cfg.autoHc and not ahc.manualYield then
            if ahc.hasValue and finite(ahc.currentHC) then
                return mClamp(roundInt(ahc.currentHC), 0, 100), true
            end
            if type(AutoHC.classifyWeapon) == "function" then
                local headB, bodyB = AutoHC.classifyWeapon(wepLow ~= "" and wepLow or wepAlias)
                local est = bodyB or headB
                if finite(est) then
                    return mClamp(roundInt(est), 0, 100), true
                end
            end
        end
        local okHc, hVal = false, nil
        if type(rage) == "table" and type(rage.get_hitchance) == "function" then
            okHc, hVal = pcall(rage.get_hitchance)
            if okHc and finite(hVal) and hVal > 0 then
                return mClamp(roundInt(hVal), 0, 100), ovActive
            end
        end
        local baseVal = readSliderFromRefs(hudRefs.hcBaseVals, wepLow, wepAlias, nil)
        if baseVal ~= nil then
            return mClamp(baseVal, 0, 100), ovActive
        end
        if okHc and finite(hVal) and hVal >= 0 then
            return mClamp(roundInt(hVal), 0, 100), ovActive
        end
        return nil, false
    end
    local function readHudManualDir()
        if type(aa) == "table" and type(aa.get_manual) == "function" then
            local okMan, dirVal = pcall(aa.get_manual)
            if okMan then
                local parsed = normManualStr(dirVal)
                if parsed then
                    return parsed
                end
            end
        end
        if anyBindActive(hudRefs.manLeft) then
            return "LEFT"
        end
        if anyBindActive(hudRefs.manRight) then
            return "RIGHT"
        end
        if anyBindActive(hudRefs.manBack) then
            return "BACK"
        end
        for i = 1, # hudRefs.manSel do
            local parsed = normManualStr(readUiValTableSafe(hudRefs.manSel[i].el))
            if parsed then
                return parsed
            end
        end
        if type(aa) == "table" and type(aa.is_manual) == "function" then
            if safeCall(aa.is_manual) == true then
                local yOff = safeCall(aa.get_yaw_offset)
                local sOff = safeCall(aa.get_slider_yaw_offset)
                if finite(yOff) then
                    local yNorm = normDeg(yOff)
                    if mAbs(yNorm + 90) <= 28 then
                        return "LEFT"
                    elseif mAbs(yNorm - 90) <= 28 then
                        return "RIGHT"
                    elseif mAbs(yNorm) >= 150 then
                        return "BACK"
                    end
                    if finite(sOff) then
                        local d = angDiff(yOff, sOff)
                        if mAbs(d + 90) <= 25 then
                            return "LEFT"
                        elseif mAbs(d - 90) <= 25 then
                            return "RIGHT"
                        elseif mAbs(d) >= 150 then
                            return "BACK"
                        end
                    end
                end
                return "ACTIVE"
            end
        end
        return "AUTO"
    end
    local xhairHud = nil
    local readHudResolverFn = nil
    local function refreshCrosshairHud(now)
        scheduleHudProbe(now)
        if not xhairHud then
            return
        end
        if not cfg.xhairHud then
            xhairHud.update(false)
            return
        end
        local wepLow = getActiveWeaponName()
        local wepAlias = wepLow ~= "" and classifyWeaponAlias(wepLow) or ""
        local nextHc, hcAct = readHudHitchance(wepLow, wepAlias)
        local nextHcStr = nextHc ~= nil and ("HC: " .. tostring(nextHc) .. "%") or "HC: -"
        if nextHcStr ~= hudState.xhairHcStr or hcAct ~= hudState.hcAct then
            hudState.hcDisplay = nextHc
            hudState.hcAct = (hcAct == true)
            hudState.xhairHcStr = nextHcStr
        end
        local nextDmg, dmgAct = readHudMinDamage(wepLow, wepAlias)
        local nextDmgStr = nextDmg ~= nil and ("DMG: " .. ((nextDmg > 100) and ("HP+" .. tostring(nextDmg - 100)) or tostring(nextDmg))) or "DMG: -"
        if nextDmgStr ~= hudState.xhairDmgStr or dmgAct ~= hudState.xhairDmgAct then
            hudState.minDmg = nextDmg
            hudState.dmgAct = (dmgAct == true)
            hudState.xhairDmgStr = nextDmgStr
            hudState.xhairDmgAct = (dmgAct == true)
        end
        local nextMan = readHudManualDir()
        if nextMan ~= hudState.manualDir then
            hudState.manualDir = nextMan
            if nextMan == "LEFT" then
                hudState.xhairManStr = "MAN: < LEFT"
                hudState.xhairManAct = true
            elseif nextMan == "RIGHT" then
                hudState.xhairManStr = "MAN: RIGHT >"
                hudState.xhairManAct = true
            elseif nextMan == "BACK" then
                hudState.xhairManStr = "MAN: v BACK"
                hudState.xhairManAct = true
            elseif nextMan == "ACTIVE" then
                hudState.xhairManStr = "MAN: ACTIVE"
                hudState.xhairManAct = true
            else
                hudState.xhairManStr = "MAN: AUTO"
                hudState.xhairManAct = false
            end
        end
        local showXhair = cfg.xhairBrand or cfg.xhairBar or cfg.xhairHc or cfg.xhairMinDmg or cfg.xhairManual or cfg.xhairRes or cfg.xhairCfd or cfg.xhairHits
        if showXhair then
            local pal = xhairHud.getPalette()
            local items = {}
            if cfg.xhairHc then
                items[# items + 1] = {
                    hudState.xhairHcStr,
                    hudState.hcAct and pal.accent or pal.soft
                }
            end
            if cfg.xhairMinDmg then
                items[# items + 1] = {
                    hudState.xhairDmgStr,
                    hudState.xhairDmgAct and pal.accent or pal.white
                }
            end
            if cfg.xhairManual then
                items[# items + 1] = {
                    hudState.xhairManStr,
                    hudState.xhairManAct and pal.accent or pal.muted
                }
            end
            if (cfg.xhairRes or cfg.xhairCfd or cfg.xhairHits) and readHudResolverFn then
                local resStr, cfdStr, hitStr, resAct = readHudResolverFn()
                local rc = resAct and pal.accent or pal.muted
                if cfg.xhairRes then
                    items[# items + 1] = {
                        resStr,
                        rc
                    }
                end
                if cfg.xhairCfd then
                    items[# items + 1] = {
                        cfdStr,
                        rc
                    }
                end
                if cfg.xhairHits then
                    items[# items + 1] = {
                        hitStr,
                        rc
                    }
                end
            end
            local dragPos = nil
            if (cfg.xhairDragX or - 1) >= 0 and (cfg.xhairDragY or - 1) >= 0 then
                dragPos = {
                    cfg.xhairDragX,
                    cfg.xhairDragY
                }
            end
            xhairHud.update(true, dragPos, cfg.xhairBrand, cfg.xhairBar, items)
        else
            xhairHud.update(false)
        end
    end
    local CLANTAG_STYLES = {
        "Typewriter",
        "Cursor",
        "Scroll",
        "Reverse Scroll",
        "Bounce",
        "Wave",
        "Blink",
        "Glitch",
        "Center Reveal",
        "Rotate"
    }
    local CLANTAG_PRESETS = {
        "mioclient.me",
        "mioclient.me Scroll",
        "Neverlose",
        "Gamesense",
        "Primordial",
        "Custom"
    }
    local Clantag = {}
    do
        local function buildPrimordialFrames(text)
            local orig = text
            local list = {}
            local padded = string.rep(" ", # text * 2) .. text .. string.rep(" ", # text * 2)
            for i = 1, mFloor(# padded / 1.5) do
                local sub = padded:sub(i, (i + mFloor(# orig * 2) % # padded))
                list[# list + 1] = sub
            end
            return list
        end
        local function buildTypewriterFrames(text)
            text = trimStr(text):sub(1, 32)
            if text == "" then
                text = "mioclient.me"
            end
            local f = {}
            for i = 1, # text do
                f[# f + 1] = text:sub(1, i)
            end
            f[# f + 1] = text;
            f[# f + 1] = text;
            f[# f + 1] = text;
            f[# f + 1] = text
            for i = # text - 1, 1, - 1 do
                f[# f + 1] = text:sub(1, i)
            end
            f[# f + 1] = " "
            return f
        end
        local function buildScrollFrames(text)
            local n = # text
            local pad = string.rep(" ", n)
            local full = pad .. text .. pad
            local f = {}
            for i = 1, n * 2 do
                f[# f + 1] = full:sub(i, i + n - 1)
            end
            return f
        end
        local function buildStyledFrames(text, style)
            text = trimStr(text):sub(1, 32)
            if text == "" then
                text = "mioclient.me"
            end
            local n = # text
            local f = {}
            if style == "Scroll" then
                return buildScrollFrames(text)
            elseif style == "Reverse Scroll" then
                local base = buildScrollFrames(text)
                for i = # base, 1, - 1 do
                    f[# f + 1] = base[i]
                end
            elseif style == "Cursor" then
                for i = 1, n do
                    f[# f + 1] = text:sub(1, i) .. "_"
                end
                for _ = 1, 3 do
                    f[# f + 1] = text .. "_"
                    f[# f + 1] = text
                end
                for i = n - 1, 1, - 1 do
                    f[# f + 1] = text:sub(1, i) .. "_"
                end
                f[# f + 1] = "_"
            elseif style == "Bounce" then
                local travel = 8
                for i = 0, travel do
                    f[# f + 1] = string.rep(" ", i) .. text
                end
                for i = travel - 1, 1, - 1 do
                    f[# f + 1] = string.rep(" ", i) .. text
                end
            elseif style == "Wave" then
                local lower, upper = text:lower(), text:upper()
                for i = 1, n do
                    if text:sub(i, i):match("%a") then
                        f[# f + 1] = lower:sub(1, i - 1) .. upper:sub(i, i) .. lower:sub(i + 1)
                    end
                end
                f[# f + 1] = lower
                f[# f + 1] = lower
            elseif style == "Blink" then
                for _ = 1, 3 do
                    f[# f + 1] = text
                    f[# f + 1] = text
                    f[# f + 1] = " "
                end
            elseif style == "Glitch" then
                local glyphs = "#$%&@!?*+/<>"
                local seed = 7
                local function rnd(m)
                    seed = (seed * 75 + 74) % 65537
                    return (seed % m) + 1
                end
                for frame = 1, 10 do
                    local chars = {}
                    for i = 1, n do
                        local c = text:sub(i, i)
                        if c ~= " " and (rnd(100) / 100) > (frame / 10) then
                            local g = rnd(# glyphs)
                            c = glyphs:sub(g, g)
                        end
                        chars[i] = c
                    end
                    f[# f + 1] = table.concat(chars)
                end
                for _ = 1, 5 do
                    f[# f + 1] = text
                end
            elseif style == "Center Reveal" then
                local mid = math.ceil(n / 2)
                local function frameAt(r)
                    local lo = math.max(1, mid - r)
                    local hi = math.min(n, mid + r)
                    return string.rep(" ", lo - 1) .. text:sub(lo, hi)
                end
                for r = 0, mid do
                    f[# f + 1] = frameAt(r)
                end
                for _ = 1, 4 do
                    f[# f + 1] = text
                end
                for r = mid, 0, - 1 do
                    f[# f + 1] = frameAt(r)
                end
            elseif style == "Rotate" then
                local padded = text .. " "
                for i = 0, # padded - 1 do
                    f[# f + 1] = padded:sub(i + 1) .. padded:sub(1, i)
                end
            else
                return buildTypewriterFrames(text)
            end
            return f
        end
        local PRESET_FRAMES = {
                ["mioclient.me"] = {
                "m",
                "mi",
                "mio",
                "mioc",
                "miocl",
                "miocli",
                "mioclie",
                "mioclien",
                "mioclient",
                "mioclient.",
                "mioclient.m",
                "mioclient.me",
                "mioclient.me",
                "mioclient.me",
                "mioclient.me",
                "mioclient.m",
                "mioclient.",
                "mioclient",
                "mioclien",
                "mioclie",
                "miocli",
                "miocl",
                "mioc",
                "mio",
                "mi",
                "m",
                "",
            },
            ["mioclient.me Scroll"] = buildScrollFrames("mioclient.me"),
            Neverlose = {
                " | ",
                " |\\ ",
                " |\\| ",
                " N ",
                " N3 ",
                " Ne ",
                " Ne\\ ",
                " Ne\\/ ",
                " Nev ",
                " Nev3 ",
                " Neve ",
                " Neve| ",
                " Neve|2 ",
                " Never|_ ",
                " Neverl ",
                " Neverl0 ",
                " Neverlo ",
                " Neverlo5 ",
                " Neverlos ",
                " Neverlos3 ",
                " Neverlose ",
                " Neverlose ",
                " Neverlose ",
                " Neverlose ",
                " Neverlos3 ",
                " Neverlos ",
                " Neverlo5 ",
                " Neverlo ",
                " Neverl0 ",
                " Neverl ",
                " Never|_ ",
                " Never|2 ",
                " Neve|2 ",
                " Neve| ",
                " Neve ",
                " Nev3 ",
                " Nev ",
                " Ne\\/ ",
                " Ne ",
                " N3 ",
                " N ",
                " |\\| ",
                " |\\ ",
                " |\\| ",
                " |\\ ",
                " | ",
            },
            Gamesense = {
                "                  ",
                "                 g",
                "                ga",
                "               gam",
                "              game",
                "             games",
                "            gamese",
                "           gamesen",
                "          gamesens",
                "         gamesense",
                "        gamesense ",
                "       gamesense  ",
                "      gamesense   ",
                "     gamesense    ",
                "    gamesense     ",
                "   gamesense      ",
                "  gamesense       ",
                " gamesense        ",
                "gamesense         ",
                "amesense          ",
                "mesense           ",
                "esense            ",
                "sense             ",
                "sens              ",
                "sen               ",
                "se                ",
                "s                 ",
            },
            Primordial = buildPrimordialFrames("primordial"),
        }
        local lastSig, wasOn, usedNative, usedAttr = nil, false, false, false
        local activeFrames, frameIdx, stepSec, nextFrameAt = nil, 1, 0.3, 0
        function Clantag.stop()
            if wasOn and usedNative and type(clantag) == "table" and type(clantag.reset) == "function" then
                pcall(clantag.reset)
            end
            if usedAttr then
                local lp = getLocalSafe()
                if lp then
                    pcall(function()
                        lp:SetAttribute("Clantag", "")
                    end)
                end
            end
            lastSig, wasOn, usedNative, usedAttr = nil, false, false, false
            activeFrames, frameIdx, nextFrameAt = nil, 1, 0
        end
        function Clantag.apply(force)
            if not cfg.clantagEnabled then
                if wasOn then
                    Clantag.stop()
                end
                return
            end
            local preset = cfg.clantagPreset or "mioclient.me"
            local custom = trimStr(cfg.clantagCustom or "mioclient.me"):sub(1, 32)
            if custom == "" then
                custom = "mioclient.me"
            end
            local sp = mClamp((tonumber(cfg.clantagSpeed) or 300) / 1000, 0.08, 2.0)
            local hasNative = (type(clantag) == "table" and type(clantag.set_frames) == "function")
            local sig = preset .. "|" .. (preset == "Custom" and (custom .. "|" .. tostring(cfg.clantagStyle)) or "") .. "|" .. tostring(sp) .. "|" .. (hasNative and "pb" or "attr")
            if not force and sig == lastSig then
                return
            end
            lastSig, wasOn = sig, true
            local frames = preset == "Custom" and buildStyledFrames(custom, cfg.clantagStyle) or (PRESET_FRAMES[preset] or PRESET_FRAMES["mioclient.me"])
            if hasNative then
                usedNative = true
                activeFrames = nil
                pcall(clantag.set_frames, frames, sp)
            else
                usedNative = false
                activeFrames = frames
                frameIdx = 1
                stepSec = sp
                nextFrameAt = 0
            end
        end
        function Clantag.tick(now)
            if not alive or not cfg.clantagEnabled or not activeFrames or # activeFrames == 0 then
                return
            end
            if now < nextFrameAt then
                return
            end
            nextFrameAt = now + stepSec
            local frameStr = activeFrames[frameIdx] or ""
            frameIdx = (frameIdx % # activeFrames) + 1
            local lp = getLocalSafe()
            if lp then
                usedAttr = true
                pcall(function()
                    lp:SetAttribute("Clantag", frameStr)
                end)
            end
        end
    end
    local function getCurTick()
        if type(globals) == "table" and type(globals.tickcount) == "function" then
            local ok, t = pcall(globals.tickcount)
            if ok and finite(t) then
                return t
            end
        end
        return mFloor(nowSafe() * 64)
    end
    local function atLog(r, g, b, msg)
        if not cfg.debugLogs then
            return
        end
        if type(client) == "table" and type(client.color_log) == "function" then
            if pcall(client.color_log, r, g, b, msg) then
                return
            end
        end
        if type(client) == "table" and type(client.log) == "function" then
            if pcall(client.log, msg) then
                return
            end
        end
        print(msg)
    end
    local SOUND_PRESET_IDS = {}
    local SOUND_PRESETS = {}
    do
        local function builtinResolves(key)
            if type(sounds) ~= "table" then
                return false
            end
            if type(sounds.presets) == "table" then
                local raw = sounds.presets[key] or sounds.presets[string.lower(key)]
                if type(raw) == "string" and # raw > 0 then
                    return true
                end
            end
            if type(sounds.resolve_id) == "function" then
                local ok, resolved = pcall(sounds.resolve_id, key)
                if ok and type(resolved) == "string" and (resolved:find("^rbxassetid://%d+") or resolved:find("^rbxasset://")) then
                    return true
                end
            end
            if type(sounds.get_hitsound_names) == "function" then
                local ok, list = pcall(sounds.get_hitsound_names)
                if ok and type(list) == "table" then
                    for i = 1, # list do
                        if string.lower(tostring(list[i])) == string.lower(key) then
                            return true
                        end
                    end
                end
            end
            return false
        end
        local function addSoundPreset(label, targetId)
            if SOUND_PRESET_IDS[label] ~= nil then
                return
            end
            SOUND_PRESET_IDS[label] = targetId
            SOUND_PRESETS[# SOUND_PRESETS + 1] = label
        end
        local curatedBuiltins = {
            {
                "Skeet",
                "skeet"
            },
            {
                "Neverlose",
                "neverlose"
            },
            {
                "Fatality",
                "fatality"
            },
            {
                "Bell",
                "bell"
            },
            {
                "Bubble",
                "bubble"
            },
            {
                "Metallic",
                "metallic"
            },
        }
        for i = 1, # curatedBuiltins do
            local label, key = curatedBuiltins[i][1], curatedBuiltins[i][2]
            if builtinResolves(key) then
                addSoundPreset(label, key)
            end
        end
        addSoundPreset("Rust Headshot", "rbxassetid://4764109000")
        addSoundPreset("Neverlose Alt", "rbxassetid://110168723447153")
        addSoundPreset("Fatality MK", "rbxassetid://7347423703")
        addSoundPreset("Custom", "__custom__")
    end
    local function normalizeSoundPreset(val, fallback)
        if type(val) == "string" then
            if SOUND_PRESET_IDS[val] ~= nil then
                return val
            end
            local low = string.lower(val)
            for i = 1, # SOUND_PRESETS do
                if string.lower(SOUND_PRESETS[i]) == low then
                    return SOUND_PRESETS[i]
                end
            end
        end
        return SOUND_PRESET_IDS[fallback] ~= nil and fallback or SOUND_PRESETS[1]
    end
    cfg.hsPreset = normalizeSoundPreset(cfg.hsPreset, "Skeet")
    cfg.ksPreset = normalizeSoundPreset(cfg.ksPreset, "Neverlose")
    local Sounds = {}
    do
        local hsApplied, ksApplied = false, false
        local function resolveId(preset, customId)
            if preset == "Custom" then
                local clean = trimStr(customId or "")
                if clean == "" then
                    return nil
                end
                if clean:match("^%d+$") then
                    return "rbxassetid://" .. clean
                end
                return clean
            end
            return SOUND_PRESET_IDS[preset] or preset
        end
        function Sounds.apply()
            if type(sounds) ~= "table" then
                return
            end
            if cfg.hsEnabled then
                local id = resolveId(cfg.hsPreset, cfg.hsCustomId)
                if id and type(sounds.override_hitsound) == "function" then
                    hsApplied = pcall(sounds.override_hitsound, id, mClamp((cfg.hsVolume or 100) / 100, 0.05, 3.0), mClamp((cfg.hsPitch or 100) / 100, 0.25, 3.0))
                elseif hsApplied and type(sounds.reset_hitsound) == "function" then
                    pcall(sounds.reset_hitsound)
                    hsApplied = false
                end
            elseif hsApplied then
                if type(sounds.reset_hitsound) == "function" then
                    pcall(sounds.reset_hitsound)
                end
                hsApplied = false
            end
            if cfg.ksEnabled then
                local id = resolveId(cfg.ksPreset, cfg.ksCustomId)
                if id and type(sounds.override_killsound) == "function" then
                    ksApplied = pcall(sounds.override_killsound, id, mClamp((cfg.ksVolume or 100) / 100, 0.05, 3.0), mClamp((cfg.ksPitch or 100) / 100, 0.25, 3.0))
                elseif ksApplied and type(sounds.reset_killsound) == "function" then
                    pcall(sounds.reset_killsound)
                    ksApplied = false
                end
            elseif ksApplied then
                if type(sounds.reset_killsound) == "function" then
                    pcall(sounds.reset_killsound)
                end
                ksApplied = false
            end
        end
        function Sounds.testHit()
            if type(sounds) ~= "table" then
                return
            end
            local id = resolveId(cfg.hsPreset, cfg.hsCustomId)
            if not id then
                return
            end
            local vol = mClamp((cfg.hsVolume or 100) / 100, 0.05, 3.0)
            local pit = mClamp((cfg.hsPitch or 100) / 100, 0.25, 3.0)
            if type(sounds.play_hitsound) == "function" then
                pcall(sounds.play_hitsound, id, vol, pit)
            elseif type(sounds.play) == "function" then
                pcall(sounds.play, id, vol, pit)
            end
        end
        function Sounds.testKill()
            if type(sounds) ~= "table" then
                return
            end
            local id = resolveId(cfg.ksPreset, cfg.ksCustomId)
            if not id then
                return
            end
            local vol = mClamp((cfg.ksVolume or 100) / 100, 0.05, 3.0)
            local pit = mClamp((cfg.ksPitch or 100) / 100, 0.25, 3.0)
            if type(sounds.play_killsound) == "function" then
                pcall(sounds.play_killsound, id, vol, pit)
            elseif type(sounds.play) == "function" then
                pcall(sounds.play, id, vol, pit)
            end
        end
        function Sounds.stop()
            if type(sounds) ~= "table" then
                return
            end
            if hsApplied and type(sounds.reset_hitsound) == "function" then
                pcall(sounds.reset_hitsound)
            end
            if ksApplied and type(sounds.reset_killsound) == "function" then
                pcall(sounds.reset_killsound)
            end
            hsApplied, ksApplied = false, false
        end
    end
    local Particles = {}
    do
        local MAX_PARTICLES = 110
        local list = {}
        local lastKillAt, recentOrigins = {}, {}
        local hadDraw = false
        local warned = {}
        function Particles.reportFailure(kind, err)
            if warned[kind] then
                return
            end
            warned[kind] = true
            local message = "[mioclient particles] " .. kind .. ": " .. tostring(err)
            print(message)
        end
        local function getRenderer()
            if type(render3d) == "table" then
                return render3d
            end
            if type(Drawing3D) == "table" then
                return Drawing3D
            end
            return nil
        end
        local function getThemeAccent()
            if win and win.getAccentColor then
                local ok, c = pcall(win.getAccentColor, win)
                if ok and c then
                    return c
                end
            end
            local t = NeverloseUI.THEMES and NeverloseUI.THEMES[cfg.theme]
            return (t and (t.logoEdge or t.accent)) or Color3.fromRGB(115, 205, 255)
        end
        local function mixColor(c1, c2, alpha)
            local a = mClamp(alpha, 0, 1)
            return Color3.new(
c1.R + (c2.R - c1.R) * a, c1.G + (c2.G - c1.G) * a, c1.B + (c2.B - c1.B) * a)
        end
        local function randRange(lo, hi)
            return lo + mRandom() * (hi - lo)
        end
        local function pushParticle(p)
            if # list >= MAX_PARTICLES then
                table.remove(list, 1)
            end
            list[# list + 1] = p
        end
        function Particles.spawnBurst(origin, isKill)
            if not cfg.partEnabled or not origin then
                return
            end
            if isKill and not cfg.partOnKill then
                return
            end
            if (not isKill) and not cfg.partOnHit then
                return
            end
            if not getRenderer() then
                return
            end
            local scale = mClamp((cfg.partAmount or 100) / 100, 0.3, 2.5)
            local ashCount = cfg.partAsh and mMax(1, roundInt((isKill and 22 or 8) * scale)) or 0
            local lineCount = cfg.partLines and mMax(1, roundInt((isKill and 16 or 6) * scale)) or 0
            local baseCol = getThemeAccent()
            local whiteCol = Color3.fromRGB(245, 250, 255)
            local darkCol = Color3.fromRGB(28, 30, 36)
            pushParticle({
                kind = "ring",
                px = origin.X,
                py = origin.Y,
                pz = origin.Z,
                age = 0,
                life = isKill and 0.65 or 0.42,
                maxRad = isKill and 4.2 or 2.2,
                col = isKill and mixColor(baseCol, whiteCol, 0.25) or baseCol,
            })
            for i = 1, ashCount do
                local ang = mRandom() * mPi * 2
                local spd = isKill and randRange(2.2, 6.8) or randRange(1.4, 4.4)
                local vy = isKill and randRange(2.2, 7.2) or randRange(1.0, 4.2)
                local tone = mRandom()
                local col = (tone < 0.28) and mixColor(baseCol, darkCol, randRange(0.20, 0.45)) or ((tone > 0.72) and mixColor(baseCol, whiteCol, randRange(0.25, 0.60)) or baseCol)
                local sz = isKill and randRange(0.18, 0.34) or randRange(0.14, 0.26)
                pushParticle({
                    kind = "ash",
                    px = origin.X + randRange(- 0.45, 0.45),
                    py = origin.Y + randRange(- 0.55, 0.55),
                    pz = origin.Z + randRange(- 0.45, 0.45),
                    vx = mCos(ang) * spd,
                    vy = vy,
                    vz = mSin(ang) * spd,
                    age = 0,
                    life = isKill and randRange(1.35, 2.35) or randRange(0.95, 1.65),
                    size = sz,
                    col = col,
                    phase = mRandom() * mPi * 2,
                    freq = randRange(2.4, 5.2),
                    rx = mRandom() * mPi,
                    ry = mRandom() * mPi,
                    rz = mRandom() * mPi,
                    vrx = randRange(- 3.2, 3.2),
                    vry = randRange(- 3.2, 3.2),
                })
            end
            for i = 1, lineCount do
                local ang = mRandom() * mPi * 2
                local spd = isKill and randRange(3.2, 8.8) or randRange(2.2, 5.8)
                local vy = isKill and randRange(5.0, 12.2) or randRange(3.0, 7.5)
                local col = mixColor(baseCol, whiteCol, randRange(0.15, 0.50))
                pushParticle({
                    kind = "streak",
                    px = origin.X + randRange(- 0.35, 0.35),
                    py = origin.Y + randRange(- 0.35, 0.45),
                    pz = origin.Z + randRange(- 0.35, 0.35),
                    vx = mCos(ang) * spd,
                    vy = vy,
                    vz = mSin(ang) * spd,
                    age = 0,
                    life = isKill and randRange(0.95, 1.55) or randRange(0.65, 1.10),
                    thick = isKill and randRange(0.11, 0.16) or randRange(0.08, 0.13),
                    tailSec = isKill and randRange(0.08, 0.14) or randRange(0.06, 0.10),
                    col = col,
                })
            end
        end
        function Particles.rememberOrigin(slot, origin)
            if not cfg.partEnabled or not cfg.partOnKill or slot == nil or typeof(origin) ~= "Vector3" then
                return
            end
            recentOrigins[slot] = {
                position = origin,
                time = nowSafe()
            }
        end
        function Particles.onKillDedup(slot, origin)
            if not cfg.partEnabled or not cfg.partOnKill then
                return
            end
            local now = nowSafe()
            if slot ~= nil then
                if lastKillAt[slot] and now - lastKillAt[slot] < 0.75 then
                    return
                end
                local recent = recentOrigins[slot]
                if typeof(origin) ~= "Vector3" and recent and now - recent.time <= 3 then
                    origin = recent.position
                end
            end
            if typeof(origin) ~= "Vector3" then
                return
            end
            if slot ~= nil then
                lastKillAt[slot] = now
                recentOrigins[slot] = nil
            end
            Particles.spawnBurst(origin, true)
        end
        function Particles.test()
            local cam = workspace and workspace.CurrentCamera
            if cam and cam.CFrame then
                local pos = cam.CFrame.Position + cam.CFrame.LookVector * 10
                Particles.spawnBurst(pos, true)
                return
            end
            local lp = getLocalSafe()
            if lp and type(entity) == "table" and type(entity.get_player_position) == "function" then
                local pos = safeCall(entity.get_player_position, lp)
                if pos then
                    Particles.spawnBurst(pos + Vector3.new(0, 3, 0), true)
                end
            end
        end
        function Particles.resetVictim(slot)
            if slot == nil then
                return
            end
            lastKillAt[slot], recentOrigins[slot] = nil, nil
        end
        function Particles.resetKills()
            lastKillAt, recentOrigins = {}, {}
        end
        function Particles.clear()
            list = {}
            Particles.resetKills()
            local renderer = getRenderer()
            if hadDraw and renderer and type(renderer.clear) == "function" then
                pcall(renderer.clear)
            end
            hadDraw = false
        end
        function Particles.hasActive()
            return # list > 0
        end
        function Particles.step(dt, skipClear)
            local renderer = getRenderer()
            if not renderer then
                return false
            end
            if # list == 0 then
                if (not skipClear) and hadDraw and type(renderer.clear) == "function" then
                    pcall(renderer.clear)
                    hadDraw = false
                end
                return false
            end
            dt = mClamp(dt, 0.001, 0.05)
            if (not skipClear) and type(renderer.clear) == "function" then
                pcall(renderer.clear)
            end
            local alwaysOnTop = cfg.partAlwaysOnTop == true
            local cam = workspace and workspace.CurrentCamera
            local camPos = nil
            if cam then
                local okCp, cf = pcall(function()
                    return cam.CFrame
                end)
                if okCp and cf then
                    camPos = cf.Position
                end
            end
            local drawn = 0
            local i = 1
            while i <= # list do
                local p = list[i]
                p.age = p.age + dt
                if p.age >= p.life then
                    list[i] = list[# list]
                    list[# list] = nil
                else
                    local t = p.age / p.life
                    local dScale = 1.0
                    if camPos then
                        local dx, dy, dz = p.px - camPos.X, p.py - camPos.Y, p.pz - camPos.Z
                        dScale = mClamp(mSqrt(dx * dx + dy * dy + dz * dz) / 30, 0.9, 2.6)
                    end
                    if p.kind == "ring" then
                        local rad = 0.4 + (p.maxRad or 2.5) * (1 - (1 - t) * (1 - t))
                        local transp = mClamp(0.12 + t * 0.86, 0.12, 0.98)
                        if type(renderer.ring) == "function" then
                            pcall(renderer.ring, Vector3.new(p.px, p.py, p.pz), rad, 0.14 * dScale, p.col, transp, alwaysOnTop, 7)
                            drawn = drawn + 1
                        end
                    elseif p.kind == "ash" then
                        local drag = math.exp(- 2.8 * dt)
                        p.vx = p.vx * drag
                        p.vz = p.vz * drag
                        p.vy = p.vy * math.exp(- 1.4 * dt) - 3.6 * dt
                        local flutter = mSin(p.age * p.freq + p.phase) * 1.35
                        local flutterZ = mCos(p.age * p.freq * 0.8 + p.phase) * 1.15
                        p.px = p.px + (p.vx + flutter) * dt
                        p.py = p.py + p.vy * dt
                        p.pz = p.pz + (p.vz + flutterZ) * dt
                        p.rx = p.rx + p.vrx * dt
                        p.ry = p.ry + p.vry * dt
                        local transp = mClamp(0.08 + (t * t) * 0.90, 0.08, 0.98)
                        local sz = p.size * dScale * (1 - 0.35 * t)
                        if type(renderer.box) == "function" then
                            local cf = CFrame.new(p.px, p.py, p.pz) * CFrame.Angles(p.rx, p.ry, p.rz)
                            pcall(renderer.box, cf, Vector3.new(sz, sz * 0.55, sz * 0.95), p.col, transp, alwaysOnTop, 6)
                            drawn = drawn + 1
                        end
                    else
                        local drag = math.exp(- 0.45 * dt)
                        p.vx = p.vx * drag
                        p.vz = p.vz * drag
                        p.vy = p.vy - 28.0 * dt
                        p.px = p.px + p.vx * dt
                        p.py = p.py + p.vy * dt
                        p.pz = p.pz + p.vz * dt
                        local head = Vector3.new(p.px, p.py, p.pz)
                        local vVec = Vector3.new(p.vx, p.vy, p.vz)
                        local vMag = vVec.Magnitude
                        local len = mClamp(vMag * (p.tailSec or 0.09), 0.45, 1.85) * dScale
                        local w = (p.thick or 0.11) * dScale * (1 - 0.30 * t)
                        local transp = mClamp(0.05 + (t * t) * 0.93, 0.05, 0.98)
                        if type(renderer.box) == "function" then
                            local dir = (vMag > 0.05) and (vVec / vMag) or Vector3.new(0, - 1, 0)
                            local mid = head - dir * (len * 0.5)
                            local upVec = (mAbs(dir.Y) > 0.98) and Vector3.new(0, 0, 1) or Vector3.new(0, 1, 0)
                            local okCf, cf = pcall(CFrame.lookAt, mid, head, upVec)
                            pcall(renderer.box, (okCf and cf) or CFrame.new(mid), Vector3.new(w, w, len), p.col, transp, alwaysOnTop, 7)
                            drawn = drawn + 1
                        end
                    end
                    i = i + 1
                end
            end
            hadDraw = (drawn > 0)
            return hadDraw
        end
    end
    local Grenades = {}
    do
        local nadeDbKey = "mioclient.nades.v1." .. tostring(localPlayer and localPlayer.UserId or 0)
        local lineupsByMap = {}
        local nadeGui = nil
        local nadeTagPool = {}
        local MAX_NADE_TAGS = 10
        local guideLines = {}
        local MAX_GUIDE_LINES = 16
        local guideLineCount = 0
        local NADE_INFO = {
            HE = {
                col = Color3.fromRGB(255, 85, 85)
            },
            MOLOTOV = {
                col = Color3.fromRGB(255, 145, 50)
            },
            SMOKE = {
                col = Color3.fromRGB(115, 205, 255)
            },
            FLASH = {
                col = Color3.fromRGB(255, 240, 145)
            },
            DECOY = {
                col = Color3.fromRGB(185, 185, 195)
            },
        }
        if type(database) == "table" and type(database.read) == "function" then
            local okL, saved = pcall(database.read, nadeDbKey)
            if okL and type(saved) == "table" then
                lineupsByMap = saved
            end
        end
        local function saveLineupsDb()
            if type(database) == "table" and type(database.write) == "function" then
                pcall(database.write, nadeDbKey, lineupsByMap)
                if type(database.flush) == "function" then
                    pcall(database.flush)
                end
            end
        end
        local function getCurrentMapName()
            if type(client) == "table" and type(client.get_server_info) == "function" then
                local srv = safeCall(client.get_server_info)
                if type(srv) == "table" and type(srv.map) == "string" and # srv.map > 0 then
                    return string.lower(trimStr(srv.map))
                end
            end
            return "default"
        end
        local function getHeldGrenade()
            local wep = (type(weapon) == "table") and safeCall(weapon.get_active) or nil
            if not wep and type(client) == "table" then
                wep = safeCall(client.get_weapon)
            end
            if type(wep) == "table" then
                local nm = string.lower(tostring(wep.name or wep.id or ""))
                local tp = string.lower(tostring(wep["type"] or wep.category or ""))
                if nm:find("molotov", 1, true) or nm:find("inc", 1, true) or nm:find("molly", 1, true) or nm:find("fire", 1, true) then
                    return "MOLOTOV"
                elseif nm:find("smoke", 1, true) then
                    return "SMOKE"
                elseif nm:find("flash", 1, true) then
                    return "FLASH"
                elseif nm:find("decoy", 1, true) then
                    return "DECOY"
                elseif nm:find("he", 1, true) or nm:find("frag", 1, true) or nm:find("grenade", 1, true) or tp:find("grenade", 1, true) or tp:find("utility", 1, true) or wep.slot == 4 then
                    return "HE"
                end
            end
            return nil
        end
        local function getRenderer()
            if type(render3d) == "table" then
                return render3d
            end
            if type(Drawing3D) == "table" then
                return Drawing3D
            end
            return nil
        end
        local function ensureNadeTags()
            if nadeGui then
                return
            end
            local lp = getLocalSafe()
            local pg = lp and (lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui"))
            if not pg then
                pcall(function()
                    pg = game:GetService("CoreGui")
                end)
            end
            if not pg then
                return
            end
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_NadeHUD")
                if old then
                    old:Destroy()
                end
            end)
            nadeGui = Instance.new("ScreenGui")
            nadeGui.Name = "Mioclient_NadeHUD"
            nadeGui.ResetOnSpawn = false
            nadeGui.IgnoreGuiInset = true
            nadeGui.DisplayOrder = 41
            nadeGui.Parent = pg
            for i = 1, MAX_NADE_TAGS do
                local lbl = Instance.new("TextLabel")
                lbl.Visible = false
                lbl.AnchorPoint = Vector2.new(0.5, 0.5)
                lbl.BackgroundTransparency = 1
                lbl.Size = UDim2.new(0, 150, 0, 16)
                lbl.Font = Enum.Font.GothamBold
                lbl.TextSize = 11
                lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
                lbl.Text = ""
                lbl.Parent = nadeGui
                local stroke = Instance.new("UIStroke")
                stroke.Color = Color3.fromRGB(0, 0, 0)
                stroke.Thickness = 1
                stroke.Transparency = 0.15
                stroke.Parent = lbl
                nadeTagPool[i] = {
                    lbl = lbl,
                    vis = false,
                    text = "",
                    col = nil
                }
            end
        end
        local function hideNadeTags()
            for i = 1, # nadeTagPool do
                local t = nadeTagPool[i]
                if t.vis then
                    t.vis = false
                    t.lbl.Visible = false
                end
            end
        end
        function Grenades.saveCurrentSpot()
            local cam = workspace and workspace.CurrentCamera
            if not cam or not cam.CFrame then
                return
            end
            local lp = getLocalSafe()
            local feetPos = (lp and type(entity) == "table" and type(entity.get_player_position) == "function") and safeCall(entity.get_player_position, lp) or nil
            if typeof(feetPos) ~= "Vector3" then
                feetPos = cam.CFrame.Position - Vector3.new(0, 4.2, 0)
            end
            local look = cam.CFrame.LookVector
            local mapName = getCurrentMapName()
            local list = lineupsByMap[mapName]
            if type(list) ~= "table" then
                list = {}
                lineupsByMap[mapName] = list
            end
            local kind = getHeldGrenade() or "SMOKE"
            local label = trimStr(cfg.nadeSpotName or "")
            if label == "" then
                label = kind .. " #" .. tostring(# list + 1)
            end
            list[# list + 1] = {
                name = label,
                nade = kind,
                throwType = cfg.nadeThrowType or "Stand",
                px = feetPos.X,
                py = feetPos.Y,
                pz = feetPos.Z,
                lx = look.X,
                ly = look.Y,
                lz = look.Z,
            }
            saveLineupsDb()
            local msg = string.format("Saved '%s' (%s) on %s", label, kind, mapName)
            atLog(120, 225, 255, "[mioclient NADE] " .. msg)
            if type(notify) == "function" then
                pcall(notify, "Grenade Helper", msg, 2.5, false)
            elseif win and win.toast then
                win:toast("Grenade Helper", msg, 2.5)
            end
        end
        function Grenades.deleteNearestSpot()
            local mapName = getCurrentMapName()
            local list = lineupsByMap[mapName]
            if type(list) ~= "table" or # list == 0 then
                return
            end
            local cam = workspace and workspace.CurrentCamera
            local lp = getLocalSafe()
            local curPos = (lp and type(entity) == "table" and type(entity.get_player_position) == "function") and safeCall(entity.get_player_position, lp) or (cam and cam.CFrame.Position)
            if typeof(curPos) ~= "Vector3" then
                return
            end
            local bestIdx, bestDist = nil, 25
            for i = 1, # list do
                local s = list[i]
                local d = (Vector3.new(s.px, s.py, s.pz) - curPos).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestIdx = i
                end
            end
            if bestIdx then
                local removed = table.remove(list, bestIdx)
                saveLineupsDb()
                local msg = "Deleted '" .. tostring(removed.name) .. "'"
                atLog(255, 165, 110, "[mioclient NADE] " .. msg)
                if type(notify) == "function" then
                    pcall(notify, "Grenade Helper", msg, 2.0, false)
                elseif win and win.toast then
                    win:toast("Grenade Helper", msg, 2.0)
                end
            end
        end
        function Grenades.hasActive()
            if cfg.nadeHelper then
                local list = lineupsByMap[getCurrentMapName()]
                if type(list) == "table" and # list > 0 then
                    return true
                end
            end
            return false
        end
        local function hideGuideLines()
            for i = 1, guideLineCount do
                if guideLines[i] then
                    pcall(function()
                        guideLines[i].Visible = false
                    end)
                end
            end
            guideLineCount = 0
        end
        local function push2dLine(p1, p2, col, thick)
            if guideLineCount >= MAX_GUIDE_LINES then
                return false
            end
            if type(render) ~= "table" or type(render.world_to_screen) ~= "function" then
                return false
            end
            if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then
                return false
            end
            local ok1, x1, y1, on1 = pcall(render.world_to_screen, p1)
            local ok2, x2, y2, on2 = pcall(render.world_to_screen, p2)
            if not (ok1 and ok2 and on1 and on2 and finite(x1) and finite(y1) and finite(x2) and finite(y2)) then
                return false
            end
            guideLineCount = guideLineCount + 1
            local ln = guideLines[guideLineCount]
            if not ln then
                local okN, created = pcall(Drawing.new, "Line")
                if not (okN and created) then
                    guideLineCount = guideLineCount - 1
                    return false
                end
                created.Transparency = 0.90
                created.ZIndex = 6
                guideLines[guideLineCount] = created
                ln = created
            end
            ln.Color = col
            ln.Thickness = thick or 1.6
            if type(ln.SetCoords) == "function" then
                ln:SetCoords(x1, y1, x2, y2, true)
            else
                ln.From = Vector2.new(x1, y1)
                ln.To = Vector2.new(x2, y2)
                ln.Visible = true
            end
            return true
        end
        function Grenades.clear()
            hideGuideLines()
            hideNadeTags()
            if nadeGui then
                pcall(function()
                    nadeGui:Destroy()
                end)
                nadeGui = nil
                nadeTagPool = {}
            end
        end
        function Grenades.shutdown()
            Grenades.clear()
            for i = 1, # guideLines do
                if guideLines[i] then
                    pcall(function()
                        guideLines[i]:Destroy()
                    end)
                end
            end
            guideLines = {}
        end
        function Grenades.draw()
            local renderer = getRenderer()
            if not renderer then
                hideGuideLines()
                hideNadeTags()
                return false
            end
            local alwaysOnTop = cfg.nadeThroughWalls == true
            local drawn = 0
            local tagIdx = 0
            local prevLineCount = guideLineCount
            guideLineCount = 0
            if cfg.nadeHelper then
                local mapName = getCurrentMapName()
                local list = lineupsByMap[mapName]
                local cam = workspace and workspace.CurrentCamera
                if type(list) == "table" and # list > 0 and cam and cam.CFrame then
                    local heldKind = getHeldGrenade()
                    local lp = getLocalSafe()
                    local eyePos = getEyePos() or cam.CFrame.Position
                    if typeof(eyePos) ~= "Vector3" then
                        eyePos = cam.CFrame.Position
                    end
                    local feetPos = (lp and type(entity) == "table" and type(entity.get_player_position) == "function") and safeCall(entity.get_player_position, lp) or (eyePos - Vector3.new(0, 4.2, 0))
                    if typeof(feetPos) ~= "Vector3" then
                        feetPos = eyePos - Vector3.new(0, 4.2, 0)
                    end
                    local look = cam.CFrame.LookVector
                    for i = 1, # list do
                        local s = list[i]
                        if (not heldKind) or heldKind == s.nade then
                            local spotPos = Vector3.new(s.px, s.py, s.pz)
                            local dist = (feetPos - spotPos).Magnitude
                            if dist <= 75 then
                                local sInfo = NADE_INFO[s.nade] or NADE_INFO.SMOKE
                                local nearSpot = dist <= 3.5
                                local ringCol = nearSpot and Color3.fromRGB(75, 255, 130) or sInfo.col
                                if type(renderer.ring) == "function" then
                                    pcall(renderer.ring, spotPos + Vector3.new(0, 0.1, 0), 1.5, 0.12, ringCol, 0.18, alwaysOnTop, 8)
                                    drawn = drawn + 1
                                end
                                local labelPos = spotPos + Vector3.new(0, 1.5, 0)
                                local labelTxt = s.name .. " [" .. tostring(s.throwType or "Stand") .. "]"
                                local labelCol = ringCol
                                if nearSpot then
                                    local aimDir = Vector3.new(s.lx, s.ly, s.lz)
                                    if aimDir.Magnitude > 0.01 then
                                        aimDir = aimDir.Unit
                                        local aimPos = eyePos + aimDir * 24
                                        local dot = mClamp(look:Dot(aimDir), - 1, 1)
                                        local angErrDeg = math.deg(math.acos(dot))
                                        local aligned = angErrDeg <= 1.6
                                        local aimCol = aligned and Color3.fromRGB(75, 255, 130) or Color3.fromRGB(255, 215, 75)
                                        if type(renderer.box) == "function" then
                                            local okCf, cf = pcall(CFrame.lookAt, aimPos, eyePos)
                                            pcall(renderer.box, (okCf and cf) or CFrame.new(aimPos), Vector3.new(0.75, 0.75, 0.08), aimCol, 0.35, true, 10)
                                            drawn = drawn + 1
                                        end
                                        if not aligned then
                                            push2dLine(eyePos + look * 12, aimPos, aimCol, 1.6)
                                        end
                                        labelPos = aimPos + Vector3.new(0, 0.9, 0)
                                        labelTxt = aligned and ("THROW: " .. s.name) or (s.name .. " (" .. tostring(roundInt(angErrDeg)) .. "\194\176)")
                                        labelCol = aimCol
                                    end
                                end
                                if tagIdx < MAX_NADE_TAGS and type(render) == "table" and type(render.world_to_screen) == "function" then
                                    local okW, sx, sy, onScreen = pcall(render.world_to_screen, labelPos)
                                    if okW and onScreen and finite(sx) and finite(sy) then
                                        ensureNadeTags()
                                        tagIdx = tagIdx + 1
                                        local slot = nadeTagPool[tagIdx]
                                        if slot then
                                            if not slot.vis then
                                                slot.vis = true;
                                                slot.lbl.Visible = true
                                            end
                                            slot.lbl.Position = UDim2.new(0, roundInt(sx), 0, roundInt(sy))
                                            if slot.text ~= labelTxt then
                                                slot.text = labelTxt
                                                slot.lbl.Text = labelTxt
                                            end
                                            if slot.col ~= labelCol then
                                                slot.col = labelCol
                                                slot.lbl.TextColor3 = labelCol
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
            for i = guideLineCount + 1, prevLineCount do
                if guideLines[i] then
                    pcall(function()
                        guideLines[i].Visible = false
                    end)
                end
            end
            for i = tagIdx + 1, # nadeTagPool do
                local slot = nadeTagPool[i]
                if slot.vis then
                    slot.vis = false
                    slot.lbl.Visible = false
                end
            end
            return drawn > 0
        end
    end
    local TargetHitbox = {}
    do
        local shotGhosts = {}
        local liveBox = nil
        local MAX_GHOSTS = 12
        local PART_MAP = {
            head = {
                names = {
                    "Head"
                },
                size = Vector3.new(1.25, 1.25, 1.25)
            },
            chest = {
                names = {
                    "UpperTorso",
                    "Torso"
                },
                size = Vector3.new(2.0, 1.6, 1.1)
            },
            uppertorso = {
                names = {
                    "UpperTorso",
                    "Torso"
                },
                size = Vector3.new(2.0, 1.6, 1.1)
            },
            torso = {
                names = {
                    "Torso",
                    "UpperTorso"
                },
                size = Vector3.new(2.0, 2.0, 1.1)
            },
            pelvis = {
                names = {
                    "LowerTorso",
                    "Torso"
                },
                size = Vector3.new(1.9, 1.0, 1.1)
            },
            lowertorso = {
                names = {
                    "LowerTorso",
                    "Torso"
                },
                size = Vector3.new(1.9, 1.0, 1.1)
            },
            right_arm = {
                names = {
                    "RightUpperArm",
                    "Right Arm",
                    "RightLowerArm"
                },
                size = Vector3.new(1.0, 1.9, 1.0)
            },
            rightarm = {
                names = {
                    "RightUpperArm",
                    "Right Arm",
                    "RightLowerArm"
                },
                size = Vector3.new(1.0, 1.9, 1.0)
            },
            left_arm = {
                names = {
                    "LeftUpperArm",
                    "Left Arm",
                    "LeftLowerArm"
                },
                size = Vector3.new(1.0, 1.9, 1.0)
            },
            leftarm = {
                names = {
                    "LeftUpperArm",
                    "Left Arm",
                    "LeftLowerArm"
                },
                size = Vector3.new(1.0, 1.9, 1.0)
            },
            right_leg = {
                names = {
                    "RightUpperLeg",
                    "Right Leg",
                    "RightLowerLeg"
                },
                size = Vector3.new(1.0, 2.0, 1.0)
            },
            rightleg = {
                names = {
                    "RightUpperLeg",
                    "Right Leg",
                    "RightLowerLeg"
                },
                size = Vector3.new(1.0, 2.0, 1.0)
            },
            left_leg = {
                names = {
                    "LeftUpperLeg",
                    "Left Leg",
                    "LeftLowerLeg"
                },
                size = Vector3.new(1.0, 2.0, 1.0)
            },
            leftleg = {
                names = {
                    "LeftUpperLeg",
                    "Left Leg",
                    "LeftLowerLeg"
                },
                size = Vector3.new(1.0, 2.0, 1.0)
            },
        }
        local function getRenderer()
            if type(render3d) == "table" then
                return render3d
            end
            if type(Drawing3D) == "table" then
                return Drawing3D
            end
            return nil
        end
        local function getAccent()
            if win and win.getAccentColor then
                local ok, c = pcall(win.getAccentColor, win)
                if ok and c then
                    return c
                end
            end
            return Color3.fromRGB(115, 205, 255)
        end
        local function resolvePartBox(playerOrSlot, partName, aimPoint)
            local pKey = string.lower(tostring(partName or "chest")):gsub("%s+", "")
            local spec = PART_MAP[pKey]
            if not spec then
                if pKey:find("head", 1, true) then
                    spec = PART_MAP.head
                elseif pKey:find("pelv", 1, true) or pKey:find("lower", 1, true) then
                    spec = PART_MAP.pelvis
                elseif pKey:find("right", 1, true) and pKey:find("arm", 1, true) then
                    spec = PART_MAP.right_arm
                elseif pKey:find("left", 1, true) and pKey:find("arm", 1, true) then
                    spec = PART_MAP.left_arm
                elseif pKey:find("right", 1, true) and pKey:find("leg", 1, true) then
                    spec = PART_MAP.right_leg
                elseif pKey:find("left", 1, true) and pKey:find("leg", 1, true) then
                    spec = PART_MAP.left_leg
                else
                    spec = PART_MAP.chest
                end
            end
            local ent = playerOrSlot
            if type(ent) == "number" and type(entity) == "table" and type(entity.get_player) == "function" then
                ent = safeCall(entity.get_player, ent) or ent
            end
            if ent ~= nil then
                local okP, cf, sz = pcall(function()
                    local char = (ent.IsA and ent:IsA("Player")) and ent.Character or ent
                    if not char then
                        return nil, nil
                    end
                    for i = 1, # spec.names do
                        local part = char:FindFirstChild(spec.names[i])
                        if part and part:IsA("BasePart") then
                            return part.CFrame, part.Size
                        end
                    end
                    return nil, nil
                end)
                if okP and typeof(cf) == "CFrame" and typeof(sz) == "Vector3" then
                    return cf, sz + Vector3.new(0.08, 0.08, 0.08)
                end
            end
            local center = (typeof(aimPoint) == "Vector3") and aimPoint or nil
            if not center and playerOrSlot ~= nil and type(entity) == "table" and type(entity.get_player_hitbox_position) == "function" then
                center = safeCall(entity.get_player_hitbox_position, playerOrSlot, pKey)
            end
            if typeof(center) == "Vector3" then
                return CFrame.new(center), spec.size
            end
            return nil, nil
        end
        function TargetHitbox.onFire(id, playerOrSlot, partName, aimPoint)
            if not cfg.hbEnabled or not cfg.hbOnShot then
                return
            end
            local cf, sz = resolvePartBox(playerOrSlot, partName, aimPoint)
            if not cf then
                return
            end
            if # shotGhosts >= MAX_GHOSTS then
                table.remove(shotGhosts, 1)
            end
            shotGhosts[# shotGhosts + 1] = {
                id = id,
                cf = cf,
                size = sz,
                point = (typeof(aimPoint) == "Vector3") and aimPoint or nil,
                col = getAccent(),
                age = 0,
                life = mClamp(cfg.hbShotTime or 1.2, 0.3, 4.0),
            }
        end
        function TargetHitbox.markShot(id, hit)
            if id == nil then
                return
            end
            local col = hit and Color3.fromRGB(75, 255, 130) or Color3.fromRGB(255, 80, 90)
            for i = # shotGhosts, 1, - 1 do
                if shotGhosts[i].id == id then
                    shotGhosts[i].col = col
                    break
                end
            end
        end
        function TargetHitbox.update(dt)
            liveBox = nil
            if not cfg.hbEnabled then
                shotGhosts = {}
                return
            end
            if cfg.hbLive and type(rage) == "table" and type(rage.get_target) == "function" then
                local t = safeCall(rage.get_target)
                if type(t) == "table" then
                    local ent = t.player or t.slot
                    local partName = t.part_name or "chest"
                    local cf, sz = resolvePartBox(ent, partName, t.aim_point)
                    if cf then
                        local hp = (ent ~= nil and type(entity) == "table" and type(entity.get_player_health) == "function") and safeCall(entity.get_player_health, ent) or 100
                        local isLethal = finite(t.damage) and finite(hp) and hp > 0 and t.damage >= hp
                        local isHead = string.lower(tostring(partName)):find("head", 1, true) ~= nil
                        local col = isLethal and Color3.fromRGB(75, 255, 130) or (isHead and Color3.fromRGB(255, 90, 120) or getAccent())
                        liveBox = {
                            cf = cf,
                            size = sz,
                            point = (typeof(t.aim_point) == "Vector3") and t.aim_point or nil,
                            col = col,
                        }
                    end
                end
            end
            local i = 1
            while i <= # shotGhosts do
                local g = shotGhosts[i]
                g.age = g.age + dt
                if g.age >= g.life then
                    table.remove(shotGhosts, i)
                else
                    i = i + 1
                end
            end
        end
        function TargetHitbox.hasActive()
            return cfg.hbEnabled == true and (liveBox ~= nil or # shotGhosts > 0)
        end
        function TargetHitbox.clear()
            liveBox = nil
            shotGhosts = {}
        end
        function TargetHitbox.draw()
            if not cfg.hbEnabled then
                return false
            end
            local renderer = getRenderer()
            if not renderer then
                return false
            end
            local alwaysOnTop = cfg.hbThroughWalls == true
            local drawn = 0
            if liveBox then
                if type(renderer.box) == "function" then
                    pcall(renderer.box, liveBox.cf, liveBox.size, liveBox.col, 0.58, alwaysOnTop, 10)
                    drawn = drawn + 1
                end
                if type(renderer.wire_box) == "function" then
                    pcall(renderer.wire_box, liveBox.cf, liveBox.size, liveBox.col, 0.08, alwaysOnTop, 11)
                end
                if cfg.hbAimPoint and liveBox.point and type(renderer.sphere) == "function" then
                    pcall(renderer.sphere, liveBox.point, 0.16, Color3.fromRGB(255, 255, 255), 0.10, alwaysOnTop, 12)
                end
            end
            for i = 1, # shotGhosts do
                local g = shotGhosts[i]
                local alpha = mClamp(g.age / g.life, 0, 1)
                local boxTransp = mClamp(0.55 + alpha * 0.43, 0.55, 0.98)
                local wireTransp = mClamp(0.10 + alpha * 0.88, 0.10, 0.98)
                if type(renderer.box) == "function" then
                    pcall(renderer.box, g.cf, g.size, g.col, boxTransp, alwaysOnTop, 8)
                    drawn = drawn + 1
                end
                if type(renderer.wire_box) == "function" then
                    pcall(renderer.wire_box, g.cf, g.size, g.col, wireTransp, alwaysOnTop, 9)
                end
            end
            return drawn > 0
        end
    end
    local ChinaHat = {}
    do
        local SEGMENTS = 16
        local hatPhase = 0
        local segColor, shown = {}, {}
        local nextColorAt = 0
        local tris = {}
        local rimLines = {}
        local spokeLines = {}
        local poolReady = false
        local wasDrawn = false
        local screenPtsX, screenPtsY, screenVis = {}, {}, {}
        local function getRenderer()
            if type(render3d) == "table" then
                return render3d
            end
            if type(Drawing3D) == "table" then
                return Drawing3D
            end
            return nil
        end
        local function getAccent()
            if win and win.getAccentColor then
                local ok, c = pcall(win.getAccentColor, win)
                if ok and c then
                    return c
                end
            end
            return Color3.fromRGB(115, 205, 255)
        end
        local function mixCol(c1, c2, a)
            a = mClamp(a, 0, 1)
            return Color3.new(
c1.R + (c2.R - c1.R) * a, c1.G + (c2.G - c1.G) * a, c1.B + (c2.B - c1.B) * a)
        end
        local function getSegColor(frac, phase, acc)
            local mode = cfg.hatColor or "Theme"
            if mode == "Rainbow" then
                return Color3.fromHSV((frac + phase) % 1, 0.78, 1.0)
            elseif mode == "Theme Pulse" then
                local pulse = 0.5 + 0.5 * mSin((phase * 2 + frac) * mPi * 2)
                return mixCol(acc, Color3.fromRGB(245, 250, 255), pulse * 0.55)
            end
            local shade = 0.5 + 0.5 * mSin((frac + phase * 0.6) * mPi * 2)
            local darkAcc = mixCol(acc, Color3.fromRGB(16, 18, 24), 0.35)
            local lightAcc = mixCol(acc, Color3.fromRGB(245, 250, 255), 0.25)
            return mixCol(darkAcc, lightAcc, shade)
        end
        local function ensurePool()
            if poolReady then
                return true
            end
            if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then
                return false
            end
            for i = 1, SEGMENTS do
                local okT, tr = pcall(Drawing.new, "Triangle")
                if okT and tr then
                    tr.Filled = true
                    tr.Thickness = 1
                    tr.Transparency = 0.55
                    tr.ZIndex = 4
                    tr.Visible = false
                    tris[i] = tr
                end
                local okL, ln = pcall(Drawing.new, "Line")
                if okL and ln then
                    ln.Thickness = 2
                    ln.Transparency = 0.92
                    ln.ZIndex = 5
                    ln.Visible = false
                    rimLines[i] = ln
                end
                local okS, sp = pcall(Drawing.new, "Line")
                if okS and sp then
                    sp.Thickness = 1.5
                    sp.Transparency = 0.80
                    sp.ZIndex = 5
                    sp.Visible = false
                    spokeLines[i] = sp
                end
            end
            poolReady = true
            return true
        end
        local function setVisible(obj, v)
            if shown[obj] ~= v then
                shown[obj] = v
                obj.Visible = v
            end
        end
        local function hidePool()
            if not wasDrawn then
                return
            end
            shown = {}
            wasDrawn = false
            for i = 1, SEGMENTS do
                if tris[i] then
                    pcall(function()
                        tris[i].Visible = false
                    end)
                end
                if rimLines[i] then
                    pcall(function()
                        rimLines[i].Visible = false
                    end)
                end
                if spokeLines[i] then
                    pcall(function()
                        spokeLines[i].Visible = false
                    end)
                end
            end
        end
        function ChinaHat.clear()
            hidePool()
            for i = 1, # tris do
                if tris[i] then
                    pcall(function()
                        tris[i]:Destroy()
                    end)
                end
            end
            for i = 1, # rimLines do
                if rimLines[i] then
                    pcall(function()
                        rimLines[i]:Destroy()
                    end)
                end
            end
            for i = 1, # spokeLines do
                if spokeLines[i] then
                    pcall(function()
                        spokeLines[i]:Destroy()
                    end)
                end
            end
            tris, rimLines, spokeLines, poolReady = {}, {}, {}, false
            segColor, shown, nextColorAt = {}, {}, 0
        end
        local function getLocalHeadPos()
            local lpe = (type(entity) == "table" and type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or nil
            local lp = getLocalSafe()
            local target = lpe or lp
            if target ~= nil and type(entity) == "table" and type(entity.get_player_hitbox_position) == "function" then
                local ep = safeCall(entity.get_player_hitbox_position, target, "head")
                if typeof(ep) == "Vector3" then
                    return ep
                end
            end
            if lp then
                local okH, hPos = pcall(function()
                    local ch = lp.Character
                    local hd = ch and (ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart"))
                    if not hd then
                        return nil
                    end
                    return hd.Name == "Head" and hd.Position or (hd.Position + Vector3.new(0, 1.5, 0))
                end)
                if okH and typeof(hPos) == "Vector3" then
                    return hPos
                end
            end
            if target ~= nil and type(entity) == "table" and type(entity.get_player_position) == "function" then
                local pp = safeCall(entity.get_player_position, target)
                if typeof(pp) == "Vector3" then
                    return pp + Vector3.new(0, 4.4, 0)
                end
            end
            return nil
        end
        local function isVisibleNow()
            if not cfg.hatEnabled then
                return false, nil
            end
            local headPos = getLocalHeadPos()
            if not headPos then
                return false, nil
            end
            local cam = workspace and workspace.CurrentCamera
            if cam and cam.CFrame and (cam.CFrame.Position - headPos).Magnitude < 1.35 then
                return false, nil
            end
            return true, headPos
        end
        function ChinaHat.hasActive()
            if not cfg.hatEnabled then
                return false
            end
            if cfg.hatStyle ~= "Halo" and cfg.hatStyle ~= "Solid 3D" then
                return false
            end
            local ok = isVisibleNow()
            return ok
        end
        function ChinaHat.draw3d(dt)
            if cfg.hatStyle ~= "Halo" and cfg.hatStyle ~= "Solid 3D" then
                return false
            end
            local ok, headPos = isVisibleNow()
            if not ok or not headPos then
                return false
            end
            local renderer = getRenderer()
            if not renderer or type(renderer.ring) ~= "function" then
                return false
            end
            hatPhase = (hatPhase + (dt or 0.016) * 0.24) % 1.0
            local radius = mClamp((cfg.hatRadius or 15) / 10, 0.8, 3.0)
            local height = mClamp((cfg.hatHeight or 7) / 10, 0.3, 1.8)
            local baseCenter = headPos + Vector3.new(0, 0.62, 0)
            local alwaysOnTop = cfg.hatThroughWalls == true
            local acc = getAccent()
            local opacity = mClamp((cfg.hatOpacity or 55) / 100, 0.10, 1.0)
            local ringTransp = mClamp(1.0 - opacity, 0.05, 0.88)
            local drawn = 0
            if cfg.hatStyle == "Halo" then
                local c1 = getSegColor(0.0, hatPhase, acc)
                local c2 = getSegColor(0.5, hatPhase, acc)
                pcall(renderer.ring, baseCenter + Vector3.new(0, 0.35, 0), radius * 0.85, 0.14, c1, ringTransp * 0.5, alwaysOnTop, 9)
                pcall(renderer.ring, baseCenter + Vector3.new(0, 0.35, 0), radius * 0.72, 0.06, c2, mClamp(ringTransp + 0.15, 0.1, 0.9), alwaysOnTop, 8)
                drawn = 2
            else
                local layers = 9
                for li = 0, layers - 1 do
                    local f = li / layers
                    local r = radius * (1 - f * 0.92)
                    local y = height * f
                    local col = getSegColor(f * 0.6, hatPhase, acc)
                    local thick = (li == 0) and 0.2 or 0.19
                    local tr = (li == 0) and mClamp(ringTransp * 0.45, 0.04, 0.75) or ringTransp
                    pcall(renderer.ring, baseCenter + Vector3.new(0, y, 0), r, thick, col, tr, alwaysOnTop, 8)
                    drawn = drawn + 1
                end
            end
            return drawn > 0
        end
        function ChinaHat.draw(dt)
            local style = cfg.hatStyle or "Filled"
            if style == "Halo" or style == "Solid 3D" then
                hidePool()
                return false
            end
            if type(render) ~= "table" or type(render.world_to_screen) ~= "function" then
                hidePool()
                return false
            end
            local ok, headPos = isVisibleNow()
            if not ok or not headPos then
                hidePool()
                return false
            end
            if not ensurePool() then
                return false
            end
            hatPhase = (hatPhase + (dt or 0.016) * 0.24) % 1.0
            local radius = mClamp((cfg.hatRadius or 15) / 10, 0.8, 3.0)
            local height = mClamp((cfg.hatHeight or 7) / 10, 0.3, 1.8)
            local baseCenter = headPos + Vector3.new(0, 0.58, 0)
            local apexWorld = baseCenter + Vector3.new(0, height, 0)
            local okA, ax, ay, aOn = pcall(render.world_to_screen, apexWorld)
            if not (okA and aOn and finite(ax) and finite(ay)) then
                hidePool()
                return false
            end
            local apexV2 = Vector2.new(ax, ay)
            for i = 1, SEGMENTS do
                local ang = ((i - 1) / SEGMENTS) * mPi * 2 + hatPhase * mPi * 2
                local pt = Vector3.new(
baseCenter.X + mCos(ang) * radius, baseCenter.Y, baseCenter.Z + mSin(ang) * radius)
                local okP, sx, sy, onS = pcall(render.world_to_screen, pt)
                if okP and onS and finite(sx) and finite(sy) then
                    screenPtsX[i], screenPtsY[i], screenVis[i] = sx, sy, true
                else
                    screenVis[i] = false
                end
            end
            local opacity = mClamp((cfg.hatOpacity or 55) / 100, 0.10, 1.0)
            local drawFill = (style == "Filled" or style == "Gradient")
            local drawSpokes = (style == "Wireframe")
            local anyShown = false
            local now = nowSafe()
            local recolor = now >= nextColorAt
            local acc = nil
            if recolor then
                nextColorAt = now + 0.1
                acc = getAccent()
            end
            for i = 1, SEGMENTS do
                local nxt = (i % SEGMENTS) + 1
                local vis = screenVis[i] and screenVis[nxt]
                local tr, ln, sp = tris[i], rimLines[i], spokeLines[i]
                if recolor or not segColor[i] then
                    local col = getSegColor((i - 1) / SEGMENTS, hatPhase, acc or getAccent())
                    segColor[i] = col
                    if tr then
                        tr.Color = col
                        tr.Transparency = (style == "Gradient") and mClamp(opacity * (0.55 + 0.45 * ((i % 2 == 0) and 1 or 0.7)), 0.1, 1.0) or opacity
                    end
                    if ln then
                        ln.Color = col
                    end
                    if sp then
                        sp.Color = col
                    end
                end
                if tr then
                    if vis and drawFill then
                        tr.PointA = apexV2
                        tr.PointB = Vector2.new(screenPtsX[i], screenPtsY[i])
                        tr.PointC = Vector2.new(screenPtsX[nxt], screenPtsY[nxt])
                        setVisible(tr, true)
                        anyShown = true
                    else
                        setVisible(tr, false)
                    end
                end
                if ln then
                    if vis then
                        if type(ln.SetCoords) == "function" then
                            ln:SetCoords(screenPtsX[i], screenPtsY[i], screenPtsX[nxt], screenPtsY[nxt], true)
                            shown[ln] = true
                        else
                            ln.From = Vector2.new(screenPtsX[i], screenPtsY[i])
                            ln.To = Vector2.new(screenPtsX[nxt], screenPtsY[nxt])
                            setVisible(ln, true)
                        end
                        anyShown = true
                    else
                        setVisible(ln, false)
                    end
                end
                if sp then
                    if vis and drawSpokes and (i % 2 == 1) then
                        if type(sp.SetCoords) == "function" then
                            sp:SetCoords(ax, ay, screenPtsX[i], screenPtsY[i], true)
                            shown[sp] = true
                        else
                            sp.From = apexV2
                            sp.To = Vector2.new(screenPtsX[i], screenPtsY[i])
                            setVisible(sp, true)
                        end
                        anyShown = true
                    else
                        setVisible(sp, false)
                    end
                end
            end
            wasDrawn = anyShown
            return anyShown
        end
    end
    local DamagePopups = {}
    do
        local MAX_POPS = 14
        local pops = {}
        local popGui = nil
        local popPool = {}
        local function ensureGui()
            if popGui then
                return true
            end
            local lp = getLocalSafe()
            local pg = lp and (lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui"))
            if not pg then
                pcall(function()
                    pg = game:GetService("CoreGui")
                end)
            end
            if not pg then
                return false
            end
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_DmgPopups")
                if old then
                    old:Destroy()
                end
            end)
            popGui = Instance.new("ScreenGui")
            popGui.Name = "Mioclient_DmgPopups"
            popGui.ResetOnSpawn = false
            popGui.IgnoreGuiInset = true
            popGui.DisplayOrder = 45
            popGui.Parent = pg
            local okF, ffExtra = pcall(function()
                return Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold, Enum.FontStyle.Normal)
            end)
            for i = 1, MAX_POPS do
                local lbl = Instance.new("TextLabel")
                lbl.Visible = false
                lbl.AnchorPoint = Vector2.new(0.5, 0.5)
                lbl.BackgroundTransparency = 1
                lbl.Size = UDim2.new(0, 80, 0, 26)
                lbl.Font = Enum.Font.GothamBlack
                if okF and ffExtra then
                    pcall(function()
                        lbl.FontFace = ffExtra
                    end)
                end
                lbl.TextSize = 18
                lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
                lbl.Text = ""
                lbl.Parent = popGui
                local st = Instance.new("UIStroke")
                st.Color = Color3.fromRGB(0, 0, 0)
                st.Thickness = 1.6
                st.Transparency = 0.08
                st.Parent = lbl
                popPool[i] = {
                    lbl = lbl,
                    stroke = st,
                    vis = false
                }
            end
            return true
        end
        function DamagePopups.spawn(worldPos, dmg, isHead, hasArmor, isKill)
            if not cfg.dmgPopEnabled or typeof(worldPos) ~= "Vector3" or not finite(dmg) or dmg <= 0 then
                return
            end
            if # pops >= MAX_POPS then
                table.remove(pops, 1)
            end
            local col
            if isHead then
                col = Color3.fromRGB(255, 222, 65)
            elseif hasArmor then
                col = Color3.fromRGB(85, 198, 255)
            else
                col = Color3.fromRGB(248, 248, 248)
            end
            local rx = (mRandom() - 0.5) * 1.1
            local rz = (mRandom() - 0.5) * 1.1
            pops[# pops + 1] = {
                x = worldPos.X + rx,
                y = worldPos.Y + 0.35,
                z = worldPos.Z + rz,
                vx = (mRandom() - 0.5) * 2.2,
                vy = isHead and 4.4 or 3.6,
                vz = (mRandom() - 0.5) * 2.2,
                text = isKill and (tostring(roundInt(dmg)) .. "!") or tostring(roundInt(dmg)),
                col = col,
                baseSize = isHead and 21 or 16,
                age = 0,
                life = mClamp((cfg.dmgPopDuration or 10) / 10, 0.4, 2.5),
            }
        end
        function DamagePopups.clear()
            pops = {}
            for i = 1, # popPool do
                if popPool[i].vis then
                    popPool[i].vis = false
                    popPool[i].lbl.Visible = false
                end
            end
            if popGui then
                pcall(function()
                    popGui:Destroy()
                end)
                popGui = nil
                popPool = {}
            end
        end
        function DamagePopups.step(dt)
            if not cfg.dmgPopEnabled or # pops == 0 then
                for i = 1, # popPool do
                    if popPool[i].vis then
                        popPool[i].vis = false
                        popPool[i].lbl.Visible = false
                    end
                end
                return
            end
            if type(render) ~= "table" or type(render.world_to_screen) ~= "function" then
                return
            end
            if not ensureGui() then
                return
            end
            local used = 0
            local i = 1
            while i <= # pops do
                local p = pops[i]
                p.age = p.age + dt
                if p.age >= p.life then
                    table.remove(pops, i)
                else
                    p.x = p.x + p.vx * dt
                    p.y = p.y + p.vy * dt
                    p.z = p.z + p.vz * dt
                    p.vy = p.vy * math.exp(- 2.8 * dt)
                    local okW, sx, sy, onS = pcall(render.world_to_screen, Vector3.new(p.x, p.y, p.z))
                    if okW and onS and finite(sx) and finite(sy) and used < MAX_POPS then
                        used = used + 1
                        local slot = popPool[used]
                        local t = p.age / p.life
                        local popBoost = (t < 0.14) and ((1 - t / 0.14) * 5) or 0
                        local fade = (t > 0.60) and ((t - 0.60) / 0.40) or 0
                        if not slot.vis then
                            slot.vis = true;
                            slot.lbl.Visible = true
                        end
                        slot.lbl.Position = UDim2.new(0, roundInt(sx), 0, roundInt(sy))
                        slot.lbl.Text = p.text
                        slot.lbl.TextColor3 = p.col
                        slot.lbl.TextSize = roundInt(p.baseSize + popBoost)
                        slot.lbl.TextTransparency = mClamp(fade, 0, 1)
                        slot.stroke.Transparency = mClamp(0.08 + fade * 0.92, 0.08, 1)
                    end
                    i = i + 1
                end
            end
            for k = used + 1, # popPool do
                if popPool[k].vis then
                    popPool[k].vis = false
                    popPool[k].lbl.Visible = false
                end
            end
        end
    end
    local HudDrag = {}
    do
        local uis = nil
        pcall(function()
            uis = game:GetService("UserInputService")
        end)
        local activeId = nil
        local grabX, grabY = 0, 0
        local prevDown = {}
        local function insideRect(px, py, x, y, w, h)
            return px >= x and px <= x + w and py >= y and py <= y + h
        end
        function HudDrag.release(id)
            if activeId == id then
                activeId = nil
            end
            prevDown[id] = nil
        end
        function HudDrag.update(id, frame, gui, padBottom, onMove, onEnd)
            if not uis or not frame or not gui then
                return false
            end
            local open = ZioBridge.isOpen()
            local down = open and uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) or false
            local was = prevDown[id] == true
            prevDown[id] = down
            if not down and activeId ~= id then
                return false
            end
            local mp = uis:GetMouseLocation()
            local ix, iy = ZioBridge.getInset()
            local mx, my = mp.X - ix, mp.Y - iy
            if activeId == id then
                if not down then
                    activeId = nil
                    if onEnd then
                        onEnd()
                    end
                    return false
                end
                onMove(mx - grabX, my - grabY)
                return true
            end
            if activeId ~= nil or was then
                return false
            end
            local gs = gui.AbsoluteSize
            local pos, anc, sz = frame.Position, frame.AnchorPoint, frame.Size
            local fw, fh = sz.X.Offset, sz.Y.Offset
            local left = pos.X.Scale * gs.X + pos.X.Offset - anc.X * fw
            local top = pos.Y.Scale * gs.Y + pos.Y.Offset - anc.Y * fh
            if not insideRect(mx, my, left, top, fw, fh + (padBottom or 0)) then
                return false
            end
            if ZioBridge.pointOver(mp.X, mp.Y) then
                return false
            end
            activeId = id
            grabX, grabY = mx - left, my - top
            return true
        end
    end
    local InfoHudDrag = {}
    function InfoHudDrag.step()
        if not xhairHud or not cfg.xhairHud or type(xhairHud.getFrame) ~= "function" then
            return
        end
        local frame, gui = xhairHud.getFrame(), xhairHud.getGui()
        if not frame or not gui or not frame.Visible then
            HudDrag.release("infohud")
            return
        end
        local gs = gui.AbsoluteSize
        local sw = gs.X > 1 and gs.X or 1280
        local sh = gs.Y > 1 and gs.Y or 720
        HudDrag.update("infohud", frame, gui, 0, function(x, y)
            local fx = mClamp(x, 0, mMax(0, sw - 176)) / sw
            local fy = mClamp(y, 0, mMax(0, sh - 124)) / sh
            cfg.xhairDragX, cfg.xhairDragY = fx, fy
            xhairHud.setDrag(fx, fy)
        end, function()
            pcall(saveConfig, false)
        end)
    end
    local JumpGraph = {}
    do
        local SAMPLES = 64
        local GRAPH_W, GRAPH_H = 200, 44
        local PAD_X, PAD_Y = 4, 4
        local PLOT_W = GRAPH_W - PAD_X * 2
        local PLOT_H = GRAPH_H - PAD_Y * 2
        local history = {}
        local headIdx = 0
        local smoothSpd = 0
        local graphGui = nil
        local cardFrame = nil
        local speedLbl = nil
        local segFrames = {}
        local wasGrounded = true
        local lastJumpSpd = nil
        local lastJumpDiff = nil
        local jumpFadeUntil = 0
        local nextSampleAt = 0
        local function resetHistory()
            for i = 1, SAMPLES do
                history[i] = 0
            end
            headIdx = 0
            smoothSpd = 0
        end
        resetHistory()
        local function ensureUI()
            if graphGui then
                return true
            end
            local lp = getLocalSafe()
            local pg = lp and (lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui"))
            if not pg then
                pcall(function()
                    pg = game:GetService("CoreGui")
                end)
            end
            if not pg then
                return false
            end
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_JumpGraph")
                if old then
                    old:Destroy()
                end
            end)
            graphGui = Instance.new("ScreenGui")
            graphGui.Name = "Mioclient_JumpGraph"
            graphGui.ResetOnSpawn = false
            graphGui.IgnoreGuiInset = true
            graphGui.DisplayOrder = 42
            graphGui.Parent = pg
            cardFrame = Instance.new("Frame")
            cardFrame.Visible = false
            cardFrame.Active = false
            cardFrame.AnchorPoint = Vector2.new(0.5, 1)
            cardFrame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            cardFrame.BackgroundTransparency = 0.55
            cardFrame.BorderSizePixel = 0
            cardFrame.Size = UDim2.new(0, GRAPH_W, 0, GRAPH_H)
            cardFrame.Parent = graphGui
            local cr = Instance.new("UICorner")
            cr.CornerRadius = UDim.new(0, 2)
            cr.Parent = cardFrame
            local plotWrap = Instance.new("Frame")
            plotWrap.BackgroundTransparency = 1
            plotWrap.BorderSizePixel = 0
            plotWrap.ClipsDescendants = true
            plotWrap.Position = UDim2.new(0, PAD_X, 0, PAD_Y)
            plotWrap.Size = UDim2.new(0, PLOT_W, 0, PLOT_H + 2)
            plotWrap.ZIndex = 2
            plotWrap.Parent = cardFrame
            segFrames = {}
            for i = 1, SAMPLES - 1 do
                local seg = Instance.new("Frame")
                seg.AnchorPoint = Vector2.new(0.5, 0.5)
                seg.BackgroundColor3 = Color3.fromRGB(245, 245, 245)
                seg.BorderSizePixel = 0
                seg.ZIndex = 3
                seg.Parent = plotWrap
                segFrames[i] = seg
            end
            speedLbl = Instance.new("TextLabel")
            speedLbl.BackgroundTransparency = 1
            speedLbl.RichText = true
            speedLbl.AnchorPoint = Vector2.new(0.5, 0)
            speedLbl.Position = UDim2.new(0.5, 0, 1, 3)
            speedLbl.Size = UDim2.new(0, 160, 0, 16)
            speedLbl.Font = Enum.Font.GothamBold
            speedLbl.TextSize = 12
            speedLbl.TextColor3 = Color3.fromRGB(242, 242, 242)
            speedLbl.Text = "0"
            speedLbl.ZIndex = 3
            speedLbl.Parent = cardFrame
            local st = Instance.new("UIStroke")
            st.Color = Color3.fromRGB(0, 0, 0)
            st.Thickness = 1
            st.Transparency = 0.2
            st.Parent = speedLbl
            return true
        end
        function JumpGraph.clear()
            HudDrag.release("jumpgraph")
            if graphGui then
                pcall(function()
                    graphGui:Destroy()
                end)
                graphGui, cardFrame, speedLbl = nil, nil, nil
                segFrames = {}
            end
            resetHistory()
        end
        function JumpGraph.step(now)
            if not cfg.velGraph then
                if cardFrame and cardFrame.Visible then
                    cardFrame.Visible = false
                end
                return
            end
            if not ensureUI() then
                return
            end
            if not cardFrame.Visible then
                cardFrame.Visible = true
            end
            local spd = (type(movement) == "table" and type(movement.get_speed) == "function") and safeCall(movement.get_speed) or nil
            if not finite(spd) then
                local v = (type(movement) == "table" and type(movement.get_velocity) == "function") and safeCall(movement.get_velocity) or nil
                spd = (typeof(v) == "Vector3") and mSqrt(v.X * v.X + v.Z * v.Z) or 0
            end
            local grounded = (type(movement) == "table" and type(movement.is_grounded) == "function") and safeCall(movement.is_grounded)
            if grounded == nil then
                grounded = true
            end
            local sInt = roundInt(spd * 10)
            if wasGrounded and not grounded then
                lastJumpDiff = (lastJumpSpd ~= nil) and (sInt - lastJumpSpd) or nil
                lastJumpSpd = sInt
                jumpFadeUntil = now + 1.4
            end
            wasGrounded = grounded
            local gs = graphGui.AbsoluteSize
            local sw = gs.X > 1 and gs.X or 1280
            local sh = gs.Y > 1 and gs.Y or 720
            HudDrag.update("jumpgraph", cardFrame, graphGui, 22, function(x, y)
                cfg.velGraphDragX = mClamp(x, 0, mMax(0, sw - GRAPH_W)) / sw
                cfg.velGraphDragY = mClamp(y, 0, mMax(0, sh - GRAPH_H - 22)) / sh
            end, function()
                pcall(saveConfig, false)
            end)
            if (cfg.velGraphDragX or - 1) >= 0 and (cfg.velGraphDragY or - 1) >= 0 then
                cardFrame.AnchorPoint = Vector2.new(0, 0)
                cardFrame.Position = UDim2.new(0, math.floor(cfg.velGraphDragX * sw + 0.5), 0, math.floor(cfg.velGraphDragY * sh + 0.5))
            else
                local yOff = mClamp(cfg.velGraphY or 120, 45, 360)
                cardFrame.AnchorPoint = Vector2.new(0.5, 1)
                cardFrame.Position = UDim2.new(0, math.floor(sw * 0.5), 0, sh - yOff)
            end
            if speedLbl then
                if now < jumpFadeUntil and lastJumpDiff ~= nil then
                    local colHex = (lastJumpDiff > 0) and "#52FF94" or ((lastJumpDiff < 0) and "#FF5E5E" or "#D4D4D4")
                    speedLbl.Text = string.format("%d <font color=\"%s\">(%+d)</font>", sInt, colHex, lastJumpDiff)
                else
                    speedLbl.Text = tostring(sInt)
                end
            end
            if now < nextSampleAt then
                return
            end
            nextSampleAt = now + 0.024
            smoothSpd = smoothSpd * 0.35 + spd * 0.65
            headIdx = (headIdx % SAMPLES) + 1
            history[headIdx] = smoothSpd
            local maxSpd = 26
            local stepX = PLOT_W / (SAMPLES - 1)
            for i = 1, SAMPLES - 1 do
                local idx1 = ((headIdx + i - 1) % SAMPLES) + 1
                local idx2 = ((headIdx + i) % SAMPLES) + 1
                local v1 = history[idx1] or 0
                local v2 = history[idx2] or 0
                local x1 = (i - 1) * stepX
                local x2 = i * stepX
                local y1 = PLOT_H - mClamp(v1 / maxSpd, 0, 1) * (PLOT_H - 2)
                local y2 = PLOT_H - mClamp(v2 / maxSpd, 0, 1) * (PLOT_H - 2)
                local dx, dy = x2 - x1, y2 - y1
                local len = mSqrt(dx * dx + dy * dy)
                local seg = segFrames[i]
                if seg then
                    seg.Position = UDim2.new(0, (x1 + x2) * 0.5, 0, (y1 + y2) * 0.5)
                    seg.Size = UDim2.new(0, len + 1.4, 0, 1.5)
                    seg.Rotation = math.deg(math.atan2(dy, dx))
                end
            end
        end
    end
    local Keystrokes = {}
    do
        local ksGui = nil
        local ksRoot = nil
        local keys = {}
        local lastPosMode = nil
        local function getAccent()
            if win and win.getAccentColor then
                local ok, c = pcall(win.getAccentColor, win)
                if ok and c then
                    return c
                end
            end
            return Color3.fromRGB(115, 205, 255)
        end
        local function makeKeyBox(parent, label, x, y, w, h, keyNames)
            local box = Instance.new("Frame")
            box.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
            box.BackgroundTransparency = 0.14
            box.BorderSizePixel = 0
            box.Position = UDim2.new(0, x, 0, y)
            box.Size = UDim2.new(0, w, 0, h)
            box.Parent = parent
            local cr = Instance.new("UICorner")
            cr.CornerRadius = UDim.new(0, 4)
            cr.Parent = box
            local st = Instance.new("UIStroke")
            st.Color = Color3.fromRGB(32, 32, 32)
            st.Thickness = 1
            st.Parent = box
            local lbl = Instance.new("TextLabel")
            lbl.BackgroundTransparency = 1
            lbl.Size = UDim2.new(1, 0, 1, 0)
            lbl.Font = Enum.Font.GothamBold
            lbl.TextSize = 11
            lbl.Text = label
            lbl.TextColor3 = Color3.fromRGB(170, 170, 170)
            lbl.Parent = box
            return {
                box = box,
                stroke = st,
                lbl = lbl,
                names = keyNames,
                down = false
            }
        end
        local function ensureGui()
            if ksGui then
                return true
            end
            local lp = getLocalSafe()
            local pg = lp and (lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui"))
            if not pg then
                pcall(function()
                    pg = game:GetService("CoreGui")
                end)
            end
            if not pg then
                return false
            end
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_Keystrokes")
                if old then
                    old:Destroy()
                end
            end)
            ksGui = Instance.new("ScreenGui")
            ksGui.Name = "Mioclient_Keystrokes"
            ksGui.ResetOnSpawn = false
            ksGui.IgnoreGuiInset = true
            ksGui.DisplayOrder = 43
            ksGui.Parent = pg
            ksRoot = Instance.new("Frame")
            ksRoot.BackgroundTransparency = 1
            ksRoot.Size = UDim2.new(0, 104, 0, 96)
            ksRoot.Parent = ksGui
            keys = {
                makeKeyBox(ksRoot, "W", 36, 0, 32, 30, {
                    "W"
                }),
                makeKeyBox(ksRoot, "A", 0, 34, 32, 30, {
                    "A"
                }),
                makeKeyBox(ksRoot, "S", 36, 34, 32, 30, {
                    "S"
                }),
                makeKeyBox(ksRoot, "D", 72, 34, 32, 30, {
                    "D"
                }),
                makeKeyBox(ksRoot, "SPC", 0, 68, 104, 26, {
                    "Space"
                }),
            }
            lastPosMode = nil
            return true
        end
        function Keystrokes.clear()
            HudDrag.release("keystrokes")
            if ksGui then
                pcall(function()
                    ksGui:Destroy()
                end)
                ksGui, ksRoot, keys, lastPosMode = nil, nil, {}, nil
            end
        end
        function Keystrokes.step()
            if not cfg.keystrokes then
                if ksRoot and ksRoot.Visible then
                    ksRoot.Visible = false
                end
                return
            end
            if not ensureGui() then
                return
            end
            if not ksRoot.Visible then
                ksRoot.Visible = true
            end
            local gs = ksGui.AbsoluteSize
            local sw = gs.X > 1 and gs.X or 1280
            local sh = gs.Y > 1 and gs.Y or 720
            local rs = ksRoot.AbsoluteSize
            HudDrag.update("keystrokes", ksRoot, ksGui, 0, function(x, y)
                cfg.ksDragX = mClamp(x, 0, mMax(0, sw - rs.X)) / sw
                cfg.ksDragY = mClamp(y, 0, mMax(0, sh - rs.Y)) / sh
            end, function()
                pcall(saveConfig, false)
            end)
            if (cfg.ksDragX or - 1) >= 0 and (cfg.ksDragY or - 1) >= 0 then
                ksRoot.AnchorPoint = Vector2.new(0, 0)
                ksRoot.Position = UDim2.new(0, math.floor(cfg.ksDragX * sw + 0.5), 0, math.floor(cfg.ksDragY * sh + 0.5))
                lastPosMode = nil
            else
                local posMode = cfg.ksPos or "Bottom Left"
                if posMode ~= lastPosMode then
                    lastPosMode = posMode
                    if posMode == "Bottom Right" then
                        ksRoot.AnchorPoint = Vector2.new(1, 1)
                        ksRoot.Position = UDim2.new(1, - 18, 1, - 18)
                    elseif posMode == "Top Left" then
                        ksRoot.AnchorPoint = Vector2.new(0, 0)
                        ksRoot.Position = UDim2.new(0, 18, 0, 72)
                    else
                        ksRoot.AnchorPoint = Vector2.new(0, 1)
                        ksRoot.Position = UDim2.new(0, 18, 1, - 18)
                    end
                end
            end
            local acc = getAccent()
            local idleBg = Color3.fromRGB(12, 12, 12)
            local idleStroke = Color3.fromRGB(32, 32, 32)
            local idleTxt = Color3.fromRGB(165, 165, 165)
            local activeTxt = Color3.fromRGB(255, 255, 255)
            for i = 1, # keys do
                local k = keys[i]
                local pressed = false
                for j = 1, # k.names do
                    if NeverloseUI.isKeyDownSafe and NeverloseUI.isKeyDownSafe(k.names[j]) then
                        pressed = true
                        break
                    end
                end
                if pressed ~= k.down then
                    k.down = pressed
                    k.box.BackgroundColor3 = pressed and acc or idleBg
                    k.box.BackgroundTransparency = pressed and 0.22 or 0.14
                    k.stroke.Color = pressed and acc or idleStroke
                    k.lbl.TextColor3 = pressed and activeTxt or idleTxt
                elseif pressed then
                    k.box.BackgroundColor3 = acc
                    k.stroke.Color = acc
                end
            end
        end
    end
    local PositionHelper = {}
    do
        local dbKey = "mioclient.positions.v1." .. tostring(localPlayer and localPlayer.UserId or 0)
        local byMap = {}
        local tagGui = nil
        local tagPool = {}
        local MAX_TAGS = 10
        local prevSave, prevDelete, prevOneWay = false, false, false
        local KIND_COLOR = {
            Hold = Color3.fromRGB(115, 205, 255),
            Peek = Color3.fromRGB(255, 215, 75),
            Sniper = Color3.fromRGB(255, 110, 110),
            Boost = Color3.fromRGB(190, 140, 255),
            ["One-Way"] = Color3.fromRGB(255, 150, 60),
        }
        if type(database) == "table" and type(database.read) == "function" then
            local okL, saved = pcall(database.read, dbKey)
            if okL and type(saved) == "table" then
                byMap = saved
            end
        end
        local function saveDb()
            if type(database) == "table" and type(database.write) == "function" then
                pcall(database.write, dbKey, byMap)
                if type(database.flush) == "function" then
                    pcall(database.flush)
                end
            end
        end
        local function mapName()
            if type(client) == "table" and type(client.get_server_info) == "function" then
                local srv = safeCall(client.get_server_info)
                if type(srv) == "table" and type(srv.map) == "string" and # srv.map > 0 then
                    return string.lower(trimStr(srv.map))
                end
            end
            return "default"
        end
        local function getRenderer()
            if type(render3d) == "table" then
                return render3d
            end
            if type(Drawing3D) == "table" then
                return Drawing3D
            end
            return nil
        end
        local function currentFeet(eyePos)
            local lp = getLocalSafe()
            local lpe = (type(entity) == "table" and type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            local feet = (lpe and type(entity) == "table" and type(entity.get_player_position) == "function") and safeCall(entity.get_player_position, lpe) or nil
            if typeof(feet) ~= "Vector3" then
                feet = eyePos - Vector3.new(0, 4.2, 0)
            end
            return feet
        end
        local function toast(msg)
            if type(notify) == "function" then
                pcall(notify, "Position Helper", msg, 2.5, false)
            elseif win and win.toast then
                win:toast("Position Helper", msg, 2.5)
            end
        end
        local function ensureTags()
            if tagGui then
                return
            end
            local lp = getLocalSafe()
            local pg = lp and (lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui"))
            if not pg then
                pcall(function()
                    pg = game:GetService("CoreGui")
                end)
            end
            if not pg then
                return
            end
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_PosHUD")
                if old then
                    old:Destroy()
                end
            end)
            tagGui = Instance.new("ScreenGui")
            tagGui.Name = "Mioclient_PosHUD"
            tagGui.ResetOnSpawn = false
            tagGui.IgnoreGuiInset = true
            tagGui.DisplayOrder = 41
            tagGui.Parent = pg
            for i = 1, MAX_TAGS do
                local lbl = Instance.new("TextLabel")
                lbl.Visible = false
                lbl.AnchorPoint = Vector2.new(0.5, 0.5)
                lbl.BackgroundTransparency = 1
                lbl.Size = UDim2.new(0, 160, 0, 16)
                lbl.Font = Enum.Font.GothamBold
                lbl.TextSize = 11
                lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
                lbl.Text = ""
                lbl.Parent = tagGui
                local stroke = Instance.new("UIStroke")
                stroke.Color = Color3.fromRGB(0, 0, 0)
                stroke.Thickness = 1
                stroke.Transparency = 0.15
                stroke.Parent = lbl
                tagPool[i] = {
                    lbl = lbl,
                    vis = false,
                    text = "",
                    col = nil
                }
            end
        end
        local function hideTags()
            for i = 1, # tagPool do
                local tg = tagPool[i]
                if tg.vis then
                    tg.vis = false
                    tg.lbl.Visible = false
                end
            end
        end
        function PositionHelper.save()
            local cam = workspace and workspace.CurrentCamera
            if not cam or not cam.CFrame then
                return
            end
            local feet = currentFeet(getEyePos() or cam.CFrame.Position)
            local look = cam.CFrame.LookVector
            local map = mapName()
            local list = byMap[map]
            if type(list) ~= "table" then
                list = {}
                byMap[map] = list
            end
            local kind = cfg.posType or "Hold"
            local label = trimStr(cfg.posName or "")
            if label == "" then
                label = kind .. " #" .. tostring(# list + 1)
            end
            list[# list + 1] = {
                name = label,
                kind = kind,
                px = feet.X,
                py = feet.Y,
                pz = feet.Z,
                lx = look.X,
                ly = look.Y,
                lz = look.Z,
            }
            saveDb()
            toast("Saved '" .. label .. "' (" .. kind .. ") on " .. map)
        end
        function PositionHelper.deleteNearest()
            local list = byMap[mapName()]
            if type(list) ~= "table" or # list == 0 then
                return
            end
            local cam = workspace and workspace.CurrentCamera
            local cur = currentFeet(getEyePos() or (cam and cam.CFrame.Position) or Vector3.new(0, 0, 0))
            local bestIdx, bestDist = nil, 25
            for i = 1, # list do
                local s = list[i]
                local d = (Vector3.new(s.px, s.py, s.pz) - cur).Magnitude
                if d < bestDist then
                    bestDist = d
                    bestIdx = i
                end
            end
            if bestIdx then
                local removed = table.remove(list, bestIdx)
                saveDb()
                toast("Deleted '" .. tostring(removed.name) .. "'")
            end
        end
        function PositionHelper.currentMap()
            return mapName()
        end
        function PositionHelper.getOneWays()
            local out = {}
            local list = byMap[mapName()]
            if type(list) == "table" then
                for i = 1, # list do
                    local s = list[i]
                    if s.kind == "One-Way" then
                        out[# out + 1] = Vector3.new(s.px, s.py, s.pz)
                    end
                end
            end
            return out
        end
        function PositionHelper.markNearestEnemy()
            local lp = getLocalSafe()
            local lpe = (type(entity) == "table" and type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            local cam = workspace and workspace.CurrentCamera
            local eye = getEyePos() or (cam and cam.CFrame.Position)
            if typeof(eye) ~= "Vector3" or type(entity) ~= "table" then
                return
            end
            local feet = currentFeet(eye)
            local enemies = safeCall(entity.get_enemies) or {}
            local bestPos, bestDist = nil, 300
            for i = 1, # enemies do
                local ep = enemies[i]
                if ep and ep ~= lpe and ep ~= lp and safeCall(entity.is_alive, ep) ~= false then
                    local pos = safeCall(entity.get_player_position, ep)
                    if typeof(pos) == "Vector3" then
                        local d = (pos - feet).Magnitude
                        if d < bestDist then
                            bestDist = d
                            bestPos = pos
                        end
                    end
                end
            end
            if not bestPos then
                toast("No enemy to mark")
                return
            end
            local dir = feet - bestPos
            dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, 1)
            local map = mapName()
            local list = byMap[map]
            if type(list) ~= "table" then
                list = {}
                byMap[map] = list
            end
            local count = 1
            for i = 1, # list do
                if list[i].kind == "One-Way" then
                    count = count + 1
                end
            end
            list[# list + 1] = {
                name = "One-Way #" .. tostring(count),
                kind = "One-Way",
                px = bestPos.X,
                py = bestPos.Y,
                pz = bestPos.Z,
                lx = dir.X,
                ly = dir.Y,
                lz = dir.Z,
            }
            saveDb()
            toast("Marked one-way " .. tostring(roundInt(bestDist)) .. " studs away")
        end
        function PositionHelper.hasActive()
            if cfg.posHelper then
                local list = byMap[mapName()]
                return type(list) == "table" and # list > 0
            end
            return false
        end
        function PositionHelper.step(now)
            local menuOpen = ZioBridge.isOpen()
            local typing = (type(input) == "table" and type(input.is_typing) == "function" and safeCall(input.is_typing) == true)
            local function keyDown(name)
                name = tostring(name or "None")
                if menuOpen or typing or not isRbxFocused() or # name == 0 or name == "None" then
                    return false
                end
                if NeverloseUI and type(NeverloseUI.isKeyDownSafe) == "function" then
                    return NeverloseUI.isKeyDownSafe(name) == true
                end
                return false
            end
            local saveDown = keyDown(cfg.posSaveKey)
            local delDown = keyDown(cfg.posDeleteKey)
            local oneWayDown = keyDown(cfg.posOneWayKey)
            if saveDown and not prevSave then
                PositionHelper.save()
            end
            if delDown and not prevDelete then
                PositionHelper.deleteNearest()
            end
            if oneWayDown and not prevOneWay then
                PositionHelper.markNearestEnemy()
            end
            prevSave, prevDelete, prevOneWay = saveDown, delDown, oneWayDown
        end
        function PositionHelper.clear()
            hideTags()
            if tagGui then
                pcall(function()
                    tagGui:Destroy()
                end)
                tagGui = nil
                tagPool = {}
            end
        end
        function PositionHelper.shutdown()
            PositionHelper.clear()
        end
        function PositionHelper.draw()
            local renderer = getRenderer()
            if not cfg.posHelper or not renderer then
                hideTags()
                return false
            end
            local list = byMap[mapName()]
            local cam = workspace and workspace.CurrentCamera
            if type(list) ~= "table" or # list == 0 or not cam or not cam.CFrame then
                hideTags()
                return false
            end
            local eyePos = getEyePos() or cam.CFrame.Position
            if typeof(eyePos) ~= "Vector3" then
                eyePos = cam.CFrame.Position
            end
            local feet = currentFeet(eyePos)
            local look = cam.CFrame.LookVector
            local onTop = cfg.posThroughWalls == true
            local drawn, tagIdx = 0, 0
            for i = 1, # list do
                local s = list[i]
                local spotPos = Vector3.new(s.px, s.py, s.pz)
                local dist = (feet - spotPos).Magnitude
                if dist <= 90 then
                    local col = KIND_COLOR[s.kind] or KIND_COLOR.Hold
                    local near = dist <= 3.5
                    local ringCol = near and Color3.fromRGB(75, 255, 130) or col
                    if type(renderer.ring) == "function" then
                        pcall(renderer.ring, spotPos + Vector3.new(0, 0.1, 0), 1.5, 0.12, ringCol, 0.18, onTop, 8)
                        drawn = drawn + 1
                    end
                    local labelPos = spotPos + Vector3.new(0, 1.5, 0)
                    local labelTxt = tostring(s.name) .. " [" .. tostring(s.kind or "Hold") .. "]"
                    local labelCol = ringCol
                    if near and s.kind ~= "One-Way" then
                        local aim = Vector3.new(s.lx, s.ly, s.lz)
                        if aim.Magnitude > 0.01 then
                            aim = aim.Unit
                            local aimPos = eyePos + aim * 24
                            local err = math.deg(math.acos(mClamp(look:Dot(aim), - 1, 1)))
                            local aligned = err <= 3
                            local aimCol = aligned and Color3.fromRGB(75, 255, 130) or Color3.fromRGB(255, 215, 75)
                            if type(renderer.box) == "function" then
                                local okCf, cf = pcall(CFrame.lookAt, aimPos, eyePos)
                                pcall(renderer.box, (okCf and cf) or CFrame.new(aimPos), Vector3.new(0.75, 0.75, 0.08), aimCol, 0.35, true, 10)
                                drawn = drawn + 1
                            end
                            labelPos = aimPos + Vector3.new(0, 0.9, 0)
                            labelTxt = aligned and ("HOLD: " .. tostring(s.name)) or (tostring(s.name) .. " (" .. tostring(roundInt(err)) .. "\194\176)")
                            labelCol = aimCol
                        end
                    end
                    if tagIdx < MAX_TAGS and type(render) == "table" and type(render.world_to_screen) == "function" then
                        local okW, sx, sy, onScreen = pcall(render.world_to_screen, labelPos)
                        if okW and onScreen and finite(sx) and finite(sy) then
                            ensureTags()
                            tagIdx = tagIdx + 1
                            local slot = tagPool[tagIdx]
                            if slot then
                                if not slot.vis then
                                    slot.vis = true
                                    slot.lbl.Visible = true
                                end
                                slot.lbl.Position = UDim2.new(0, roundInt(sx), 0, roundInt(sy))
                                if slot.text ~= labelTxt then
                                    slot.text = labelTxt
                                    slot.lbl.Text = labelTxt
                                end
                                if slot.col ~= labelCol then
                                    slot.col = labelCol
                                    slot.lbl.TextColor3 = labelCol
                                end
                            end
                        end
                    end
                end
            end
            for i = tagIdx + 1, # tagPool do
                local slot = tagPool[i]
                if slot.vis then
                    slot.vis = false
                    slot.lbl.Visible = false
                end
            end
            return drawn > 0
        end
    end
    local PeekHelper = {}
    do
        local CARD_W = 300
        local MAX_LINES = 5
        local PEEK_REACH = 4.5
        local gui, card, stroke, bar, verdictLbl, subLbl, tagLbl = nil, nil, nil, nil, nil, nil, nil
        local lineLbls = {}
        local result = nil
        local resultId = 0
        local shownId = -1
        local prevKey = false
        local cardH = 70
        local lastAccent = nil
        local VERDICT_COL = {
            go = Color3.fromRGB(75, 255, 130),
            stop = Color3.fromRGB(255, 95, 95),
            wait = Color3.fromRGB(255, 215, 75),
            wb = Color3.fromRGB(130, 175, 255),
        }
        local function accentColor()
            if win and win.getAccentColor then
                local ok, c = pcall(win.getAccentColor, win)
                if ok and typeof(c) == "Color3" then
                    return c
                end
            end
            return Color3.fromRGB(115, 205, 255)
        end
        local function isSniper(n)
            n = string.lower(tostring(n or ""))
            return n:find("awp", 1, true) ~= nil or n:find("scout", 1, true) ~= nil or n:find("ssg", 1, true) ~= nil or n:find("g3sg1", 1, true) ~= nil or n:find("scar", 1, true) ~= nil or n:find("sniper", 1, true) ~= nil
        end
        local function clearLine(from, to)
            local ok, frac = pcall(trace.line, from, to)
            return ok and finite(frac) and frac >= 0.95
        end
        local function enemyLook(ep)
            local ok, v = pcall(function()
                local ch = ep.Character
                local head = ch and (ch:FindFirstChild("Head") or ch:FindFirstChild("HumanoidRootPart"))
                return head and head.CFrame.LookVector or nil
            end)
            if ok and typeof(v) == "Vector3" then
                return v
            end
            return nil
        end
        local function setResult(now, kind, verdict, sub, lines)
            resultId = resultId + 1
            result = {
                id = resultId,
                kind = kind,
                verdict = verdict,
                sub = sub,
                lines = lines,
                at = now
            }
        end
        local HITBOX_FALLBACK = {
            head = Vector3.new(0, 2.5, 0),
            chest = Vector3.new(0, 1.4, 0),
        }
        local weaponInfoCache = {}
        local function weaponInfo(name)
            name = tostring(name or "")
            if name == "" or type(weapon) ~= "table" or type(weapon.get_info) ~= "function" then
                return nil
            end
            local cached = weaponInfoCache[name]
            if cached ~= nil then
                return cached or nil
            end
            local ok, info = pcall(weapon.get_info, name)
            if ok and type(info) == "table" then
                weaponInfoCache[name] = info
                return info
            end
            weaponInfoCache[name] = false
            return nil
        end
        local function simDamage(fromPos, target, hitbox)
            if type(rage) ~= "table" or type(rage.get_damage) ~= "function" then
                return nil
            end
            local ok, dmg, wb, walls = pcall(rage.get_damage, fromPos, target, hitbox)
            if ok and type(dmg) == "number" and finite(dmg) then
                return dmg, wb == true, tonumber(walls) or 0
            end
            return nil
        end
        local function hitboxPos(ep, name)
            if type(entity.get_player_hitbox_position) == "function" then
                local p = safeCall(entity.get_player_hitbox_position, ep, name)
                if typeof(p) == "Vector3" then
                    return p
                end
            end
            return nil
        end
        local function yawDir(deg, mode)
            local r = math.rad(deg)
            local s, c = math.sin(r), math.cos(r)
            if mode == 1 then
                return c, s
            elseif mode == 2 then
                return c, - s
            elseif mode == 3 then
                return s, c
            elseif mode == 4 then
                return s, - c
            elseif mode == 5 then
                return - c, s
            elseif mode == 6 then
                return - c, - s
            elseif mode == 7 then
                return - s, c
            end
            return - s, - c
        end
        local function calibrateYaw(lpe, look)
            if type(entity.get_player_angles_deg) ~= "function" then
                return nil
            end
            local ok, _, yaw = pcall(entity.get_player_angles_deg, lpe)
            if not ok or type(yaw) ~= "number" then
                return nil
            end
            local m = math.sqrt(look.X * look.X + look.Z * look.Z)
            if m < 0.2 then
                return nil
            end
            local lx, lz = look.X / m, look.Z / m
            local bestMode, bestDot = nil, 0.9
            for mode = 1, 8 do
                local x, z = yawDir(yaw, mode)
                local d = x * lx + z * lz
                if d > bestDot then
                    bestDot = d
                    bestMode = mode
                end
            end
            return bestMode
        end
        local function facingOf(ep, mode)
            if mode and type(entity.get_player_angles_deg) == "function" then
                local ok, _, yaw = pcall(entity.get_player_angles_deg, ep)
                if ok and type(yaw) == "number" then
                    return yawDir(yaw, mode)
                end
            end
            local lv = enemyLook(ep)
            if lv then
                local m = math.sqrt(lv.X * lv.X + lv.Z * lv.Z)
                if m > 0.1 then
                    return lv.X / m, lv.Z / m
                end
            end
            return nil
        end
        local function distWeight(d)
            if d < 40 then
                return 1
            elseif d < 100 then
                return 0.8
            elseif d < 200 then
                return 0.55
            end
            return 0.35
        end
        local function shotsToKill(hp, dmg)
            if not dmg or dmg <= 0 then
                return nil
            end
            return math.ceil(hp / dmg)
        end
        local wbDbKey = "mioclient.wallbangs.v1." .. tostring(localPlayer and localPlayer.UserId or 0)
        local learnedByMap = {}
        local lastHp = nil
        local lastEye = nil
        local lastHitAt = 0
        local lastLearnAt = -10
        if type(database) == "table" and type(database.read) == "function" then
            local okL, saved = pcall(database.read, wbDbKey)
            if okL and type(saved) == "table" then
                learnedByMap = saved
            end
        end
        local function saveLearned()
            if type(database) == "table" and type(database.write) == "function" then
                pcall(database.write, wbDbKey, learnedByMap)
                if type(database.flush) == "function" then
                    pcall(database.flush)
                end
            end
        end
        local function learnToast(msg)
            if type(notify) == "function" then
                pcall(notify, "Peek Helper", msg, 2.5, false)
            elseif win and win.toast then
                win:toast("Peek Helper", msg, 2.5)
            end
        end
        local function learnedList()
            local list = learnedByMap[PositionHelper.currentMap()]
            if type(list) == "table" then
                return list
            end
            return nil
        end
        local function learnedThrough(from, to)
            local list = learnedList()
            if not list or # list == 0 then
                return nil
            end
            local ok, frac, _, hitPos = pcall(trace.line, from, to)
            if not ok or typeof(hitPos) ~= "Vector3" or not finite(frac) or frac >= 0.95 then
                return nil
            end
            for i = 1, # list do
                local r = list[i]
                if (Vector3.new(r.hx, r.hy, r.hz) - hitPos).Magnitude <= 4 then
                    return r
                end
            end
            return nil
        end
        local function evaluateHit(now, dmg, attackerEp, eyeOverride)
            local lp = getLocalSafe()
            local lpe = (type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            local eye = eyeOverride or getEyePos()
            local cam = workspace and workspace.CurrentCamera
            if typeof(eye) ~= "Vector3" or not cam or type(trace) ~= "table" or type(trace.line) ~= "function" then
                return
            end
            local yawMode = calibrateYaw(lpe, cam.CFrame.LookVector)
            local enemies = attackerEp and {
                attackerEp
            } or (safeCall(entity.get_enemies) or {})
            local pick, pickHead, pickScore = nil, nil, 0
            local candidates = {}
            for i = 1, # enemies do
                local ep = enemies[i]
                if ep and ep ~= lpe and ep ~= lp and (attackerEp or safeCall(entity.is_alive, ep) ~= false) then
                    local pos = safeCall(entity.get_player_position, ep)
                    local head = hitboxPos(ep, "head") or (typeof(pos) == "Vector3" and (pos + HITBOX_FALLBACK.head) or nil)
                    if typeof(head) == "Vector3" and (head - eye).Magnitude <= 300 then
                        local los = clearLine(head, eye) or clearLine(head, eye - Vector3.new(0, 1.1, 0))
                        if los then
                            return
                        end
                        candidates[# candidates + 1] = {
                            ep = ep,
                            head = head
                        }
                    end
                end
            end
            for i = 1, # candidates do
                local c = candidates[i]
                local score = 0
                if attackerEp then
                    score = 1
                else
                    local fx, fz = facingOf(c.ep, yawMode)
                    if fx then
                        local tx, tz = eye.X - c.head.X, eye.Z - c.head.Z
                        local tm = math.sqrt(tx * tx + tz * tz)
                        if tm > 0.1 then
                            local cosA = (fx * tx + fz * tz) / tm
                            if cosA >= 0.85 then
                                score = cosA * distWeight((c.head - eye).Magnitude)
                            end
                        end
                    end
                end
                if score > pickScore then
                    pick, pickHead, pickScore = c.ep, c.head, score
                end
            end
            if not pick then
                return
            end
            local ok, frac, _, hitPos = pcall(trace.line, pickHead, eye)
            if not ok or typeof(hitPos) ~= "Vector3" or not finite(frac) or frac >= 0.95 then
                return
            end
            local map = PositionHelper.currentMap()
            local list = learnedByMap[map]
            if type(list) ~= "table" then
                list = {}
                learnedByMap[map] = list
            end
            for i = 1, # list do
                local r = list[i]
                if (Vector3.new(r.hx, r.hy, r.hz) - hitPos).Magnitude <= 2.5 and (Vector3.new(r.ax, r.ay, r.az) - pickHead).Magnitude <= 8 then
                    r.n = (r.n or 1) + 1
                    r.dmg = mMax(r.dmg or 0, dmg)
                    saveLearned()
                    lastLearnAt = now
                    return
                end
            end
            list[# list + 1] = {
                ax = pickHead.X,
                ay = pickHead.Y,
                az = pickHead.Z,
                vx = eye.X,
                vy = eye.Y,
                vz = eye.Z,
                hx = hitPos.X,
                hy = hitPos.Y,
                hz = hitPos.Z,
                dmg = dmg,
                n = 1,
            }
            if # list > 80 then
                table.remove(list, 1)
            end
            saveLearned()
            lastLearnAt = now
            learnToast("Learned a wallbang (" .. tostring(roundInt(dmg)) .. " dmg)")
        end
        function PeekHelper.learnStep(now)
            if not cfg.wbLearn or not cfg.pkEnabled or type(entity) ~= "table" then
                lastHp = nil
                return
            end
            local lp = getLocalSafe()
            local lpe = (type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            if not lpe or safeCall(entity.is_alive, lpe) == false then
                lastHp = nil
                return
            end
            local eye = getEyePos()
            if typeof(eye) == "Vector3" then
                lastEye = eye
            end
            local hp = tonumber(safeCall(entity.get_player_health, lpe))
            if not hp then
                return
            end
            if lastHp and hp < lastHp and (lastHp - hp) >= 2 and (now - lastHitAt) > 0.15 then
                lastHitAt = now
                pcall(evaluateHit, now, lastHp - hp, nil)
            end
            lastHp = hp
        end
        function PeekHelper.onDeath(e)
            if not cfg.wbLearn or not cfg.pkEnabled or type(e) ~= "table" or not lastEye then
                return
            end
            local now = nowSafe()
            if now - lastLearnAt < 2 then
                return
            end
            local attacker = e.attacker
            if attacker == nil then
                return
            end
            pcall(evaluateHit, now, mMax(lastHp or 100, 1), attacker, lastEye)
        end
        function PeekHelper.clearLearned()
            learnedByMap = {}
            saveLearned()
            learnToast("Cleared learned wallbangs")
        end
        local function analyze(now)
            local lp = getLocalSafe()
            local eye = getEyePos()
            local cam = workspace and workspace.CurrentCamera
            if not lp or typeof(eye) ~= "Vector3" or not cam or type(entity) ~= "table" or type(trace) ~= "table" or type(trace.line) ~= "function" then
                setResult(now, "wait", "NO DATA", "Analysis unavailable", {
                    {
                        s = 0,
                        t = "Not in a match or API missing"
                    }
                })
                return
            end
            local lpe = (type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            if safeCall(entity.is_alive, lpe) == false then
                setResult(now, "wait", "DEAD", "Analyze again after spawning", {})
                return
            end
            local look = cam.CFrame.LookVector
            local rv = cam.CFrame.RightVector
            local flatRight = Vector3.new(rv.X, 0, rv.Z)
            flatRight = flatRight.Magnitude > 0.05 and flatRight.Unit or Vector3.new(1, 0, 0)
            local hp = tonumber(safeCall(entity.get_player_health, lpe)) or 100
            local armor = tonumber(safeCall(entity.get_player_armor, lpe)) or 0
            local wep = (type(weapon) == "table") and safeCall(weapon.get_active) or nil
            local wname = type(wep) == "table" and tostring(wep.name or wep.id or "") or ""
            local myInfo = weaponInfo(wname)
            local myPen = myInfo and tonumber(myInfo.penetration_power) or nil
            local mySniper = isSniper(wname)
            local ammo = type(wep) == "table" and tonumber(wep.ammo) or nil
            local reloading = type(wep) == "table" and wep.is_reloading == true
            local grounded = not (type(movement) == "table" and safeCall(movement.is_grounded) == false)
            local pingMs = ((type(client) == "table" and tonumber(safeCall(client.latency))) or 0) * 1000
            local yawMode = calibrateYaw(lpe, look)
            local haveSim = type(rage) == "table" and type(rage.get_damage) == "function"
            local enemies = safeCall(entity.get_enemies) or {}
            local foes = {}
            for i = 1, # enemies do
                local ep = enemies[i]
                if ep and ep ~= lpe and ep ~= lp and safeCall(entity.is_alive, ep) ~= false then
                    local pos = safeCall(entity.get_player_position, ep)
                    local head = hitboxPos(ep, "head") or (typeof(pos) == "Vector3" and (pos + HITBOX_FALLBACK.head) or nil)
                    if typeof(head) == "Vector3" then
                        local chest = hitboxPos(ep, "chest") or (head - Vector3.new(0, 1.1, 0))
                        local off = head - eye
                        local dist = off.Magnitude
                        if dist > 0.5 and dist <= 300 then
                            local vel = safeCall(entity.get_player_velocity, ep)
                            if typeof(vel) ~= "Vector3" then
                                vel = Vector3.new(0, 0, 0)
                            end
                            local toMe = (eye - head).Unit
                            local wn = tostring(safeCall(entity.get_player_weapon_name, ep) or "")
                            local fx, fz = facingOf(ep, yawMode)
                            foes[# foes + 1] = {
                                ep = ep,
                                head = head,
                                chest = chest,
                                pos = typeof(pos) == "Vector3" and pos or head,
                                dist = dist,
                                front = look:Dot(off.Unit) > - 0.2,
                                hp = tonumber(safeCall(entity.get_player_health, ep)) or 100,
                                armor = tonumber(safeCall(entity.get_player_armor, ep)) or 0,
                                wep = wn,
                                info = weaponInfo(wn),
                                scoped = safeCall(entity.is_player_scoped, ep) == true,
                                vel = vel,
                                closing = vel:Dot(toMe),
                                fx = fx,
                                fz = fz,
                            }
                        end
                    end
                end
            end
            local lines = {}
            local function add(s, t)
                lines[# lines + 1] = {
                    s = s,
                    t = t
                }
            end
            if # foes == 0 then
                add(3, "No enemies alive or in range")
                setResult(now, "go", "PEEK", "Nothing to worry about", lines)
                return
            end
            local threats = {}
            for i = 1, # foes do
                threats[# threats + 1] = foes[i]
            end
            local oneWays = PositionHelper.getOneWays()
            for i = 1, # oneWays do
                local spot = oneWays[i]
                local spotHead = spot + Vector3.new(0, 2.5, 0)
                local sd = (spotHead - eye).Magnitude
                if sd > 0.5 and sd <= 150 then
                    local covered = false
                    for j = 1, # foes do
                        if (foes[j].pos - spot).Magnitude <= 4 then
                            foes[j].onOneWay = true
                            covered = true
                        end
                    end
                    if not covered then
                        threats[# threats + 1] = {
                            ghost = true,
                            head = spotHead,
                            chest = spotHead - Vector3.new(0, 1.1, 0),
                            pos = spot,
                            dist = sd,
                            front = look:Dot((spotHead - eye).Unit) > - 0.2,
                            hp = 100,
                            wep = "",
                        }
                    end
                end
            end
            for i = 1, # foes do
                local f = foes[i]
                f.seesNow = clearLine(eye, f.head) or clearLine(eye, f.chest)
                f.seenNow = clearLine(f.head, eye) or clearLine(f.head, eye - Vector3.new(0, 1.1, 0))
                local dh, wh, wl = nil, false, 0
                if haveSim then
                    local d1, w1, l1 = simDamage(eye, f.ep, "head")
                    local d2, w2, l2 = simDamage(eye, f.ep, "chest")
                    if (d1 or 0) >= (d2 or 0) then
                        dh, wh, wl = d1, w1, l1
                    else
                        dh, wh, wl = d2, w2, l2
                    end
                end
                f.offDmg, f.offWb, f.offWalls = dh, wh, wl
                local dd, dw, dl = nil, false, 0
                if haveSim then
                    dd, dw, dl = simDamage(f.head, lpe, "chest")
                    if dd and dw and myPen and f.info and tonumber(f.info.penetration_power) and myPen > 0 then
                        dd = dd * mClamp(tonumber(f.info.penetration_power) / myPen, 0.25, 3)
                    end
                end
                f.defDmg, f.defWb, f.defWalls = dd, dw, dl
            end
            local function reach(dirVec)
                local frac = 1
                local ok, f = pcall(trace.line, eye, eye + dirVec * PEEK_REACH)
                if ok and finite(f) then
                    frac = f
                end
                local r = PEEK_REACH * frac - 0.6
                if r < 0.8 then
                    return nil
                end
                return r
            end
            local candidates = {
                {
                    side = "stay",
                    off = 0,
                    pos = eye
                }
            }
            local sideDirs = {
                right = flatRight,
                left = - flatRight,
            }
            for sideName, dirVec in pairs(sideDirs) do
                local r = reach(dirVec)
                if r then
                    local used = {}
                    for _, o in ipairs({
                        1.3,
                        2.6,
                        r
                    }) do
                        local off = mMin(o, r)
                        local key = math.floor(off * 10)
                        if not used[key] then
                            used[key] = true
                            candidates[# candidates + 1] = {
                                side = sideName,
                                off = off,
                                pos = eye + dirVec * off
                            }
                        end
                    end
                end
            end
            for ci = 1, # candidates do
                local c = candidates[ci]
                local see, risk, seeCnt, riskCnt, oneWay, theirOneWay = 0, 0, 0, 0, 0, 0
                local ghostCnt, learnedCnt, learnedDmg = 0, 0, 0
                local riskers = {}
                for i = 1, # threats do
                    local f = threats[i]
                    if f.front or f.dist < 60 then
                        local iSee = (not f.ghost) and (clearLine(c.pos, f.head) or clearLine(c.pos, f.chest))
                        local theySee = clearLine(f.head, c.pos) or clearLine(f.head, c.pos - Vector3.new(0, 1.1, 0))
                        local w = distWeight(f.dist)
                        if iSee then
                            seeCnt = seeCnt + 1
                            see = see + w * (f.hp <= 40 and 1.4 or 1)
                        end
                        if theySee then
                            riskCnt = riskCnt + 1
                            local rw = w
                            if f.ghost then
                                ghostCnt = ghostCnt + 1
                                rw = w * 1.3
                            else
                                if f.fx then
                                    local tx, tz = c.pos.X - f.head.X, c.pos.Z - f.head.Z
                                    local tm = math.sqrt(tx * tx + tz * tz)
                                    if tm > 0.1 then
                                        local cosA = (f.fx * tx + f.fz * tz) / tm
                                        if cosA > 0.9 then
                                            rw = rw * 1.7
                                        elseif cosA < - 0.3 then
                                            rw = rw * 0.5
                                        end
                                    end
                                end
                                if isSniper(f.wep) then
                                    rw = rw * 1.4
                                end
                                riskers[# riskers + 1] = f
                            end
                            risk = risk + rw
                        elseif not f.ghost then
                            local lr = learnedThrough(f.head, c.pos)
                            if lr then
                                learnedCnt = learnedCnt + 1
                                learnedDmg = mMax(learnedDmg, lr.dmg or 0)
                                risk = risk + w * 0.9
                            end
                        end
                        if iSee and not theySee then
                            oneWay = oneWay + 1
                        elseif theySee and not iSee then
                            theirOneWay = theirOneWay + 1
                        end
                    end
                end
                c.see, c.risk, c.seeCnt, c.riskCnt, c.oneWay, c.theirOneWay, c.riskers = see, risk, seeCnt, riskCnt, oneWay, theirOneWay, riskers
                c.ghostCnt, c.learnedCnt, c.learnedDmg = ghostCnt, learnedCnt, learnedDmg
                c.value = see - 1.5 * risk
            end
            local best = nil
            for ci = 2, # candidates do
                local c = candidates[ci]
                if not best or c.value > best.value + 0.05 or (math.abs(c.value - best.value) <= 0.05 and c.off < best.off) then
                    best = c
                end
            end
            local stay = candidates[1]
            local score = 0
            local sub = "No room to peek here"
            local wbPlay = nil
            for i = 1, # foes do
                local f = foes[i]
                if f.offDmg and f.offWb and f.offDmg >= 35 and (not wbPlay or f.offDmg > wbPlay.offDmg) then
                    wbPlay = f
                end
            end
            if best then
                local kindTxt = best.off < 2 and "shoulder peek" or (best.off < 3.5 and "peek" or "wide peek")
                sub = string.format("%s %s (%.1f studs)", best.side:gsub("^%l", string.upper), kindTxt, best.off)
                if best.riskCnt == 0 and best.seeCnt > 0 then
                    score = score + 3.2
                    add(3, "Safe angle: you see " .. tostring(best.seeCnt) .. ", none see you")
                elseif best.riskCnt == 0 then
                    score = score + 1.2
                    add(1, "Peek is safe but reveals nobody")
                else
                    score = score + best.see * 1.1 - best.risk * 2.2
                    add(best.risk >= 1.2 and - 3 or - 1, tostring(best.riskCnt) .. (best.riskCnt == 1 and " enemy can" or " enemies can") .. " hit this " .. best.side .. " peek (see " .. tostring(best.seeCnt) .. ")")
                end
                if best.oneWay > 0 then
                    score = score + 2
                    add(3, "One-way: you see " .. tostring(best.oneWay) .. " without being seen")
                end
                if best.theirOneWay > 0 then
                    score = score - 3
                    add(- 3, tostring(best.theirOneWay) .. (best.theirOneWay == 1 and " enemy has" or " enemies have") .. " a one-way on this angle")
                end
                if best.ghostCnt > 0 then
                    score = score - 2.5
                    add(- 3, "Marked one-way spot covers this peek")
                end
                if best.learnedCnt > 0 then
                    score = score - 2.5
                    add(- 3, "Known wallbang: you were hit through this wall")
                end
                local top = nil
                for i = 1, # best.riskers do
                    local f = best.riskers[i]
                    if not top or distWeight(f.dist) > distWeight(top.dist) then
                        top = f
                    end
                end
                for i = 1, # best.riskers do
                    local f = best.riskers[i]
                    local label = (f.wep ~= "" and f.wep or "Enemy") .. " " .. tostring(roundInt(f.dist)) .. " studs"
                    if isSniper(f.wep) and (f.scoped or f.dist > 60) then
                        score = score - 2
                        add(- 3, label .. " holds this angle")
                    end
                    if f.fx then
                        local tx, tz = best.pos.X - f.head.X, best.pos.Z - f.head.Z
                        local tm = math.sqrt(tx * tx + tz * tz)
                        if tm > 0.1 then
                            local cosA = (f.fx * tx + f.fz * tz) / tm
                            if cosA > 0.94 then
                                score = score - 1.6
                                add(- 2, label .. " is aiming at you")
                            elseif cosA < - 0.3 then
                                score = score + 1
                                add(1, label .. " is facing away")
                            end
                        end
                    end
                    if f.hp <= 35 then
                        score = score + 1.2
                        add(2, "Enemy is low (" .. tostring(roundInt(f.hp)) .. " hp)")
                    end
                end
                if top then
                    local myDmg = nil
                    if haveSim then
                        myDmg = simDamage(best.pos, top.ep, "chest")
                    end
                    if not myDmg and myInfo then
                        myDmg = tonumber(myInfo.damage)
                    end
                    local theirDmg = top.info and tonumber(top.info.damage) or nil
                    if theirDmg and armor > 0 and top.info and tonumber(top.info.armor_penetration) then
                        theirDmg = theirDmg * mClamp(tonumber(top.info.armor_penetration), 0.3, 1)
                    end
                    local mine = shotsToKill(top.hp, myDmg)
                    local theirs = shotsToKill(hp, theirDmg)
                    if mine and theirs then
                        if mine + 1 <= theirs then
                            score = score + 1.5
                            add(2, "Duel: you kill in " .. tostring(mine) .. " shots, they need " .. tostring(theirs))
                        elseif theirs + 1 <= mine then
                            score = score - 1.5
                            add(- 2, "Duel: they kill in " .. tostring(theirs) .. ", you need " .. tostring(mine))
                        end
                    end
                    if top.closing > 8 and top.dist < 70 then
                        score = score - 1.5
                        add(- 2, "Enemy is pushing at you, let them come")
                    elseif top.closing < - 8 then
                        score = score + 0.8
                        add(1, "Enemy is moving away")
                    end
                    if mySniper and top.dist > 150 then
                        score = score + 1
                        add(1, "Long range favors your " .. wname)
                    elseif mySniper and top.dist < 35 then
                        score = score - 1
                        add(- 1, "Too close for a sniper")
                    end
                end
            else
                score = score - 1
                add(- 1, "Walls on both sides, nowhere to peek")
            end
            if stay.riskCnt > 0 then
                score = score - 2
                add(- 2, tostring(stay.riskCnt) .. (stay.riskCnt == 1 and " enemy already sees" or " enemies already see") .. " you here")
            end
            if stay.theirOneWay > 0 then
                score = score - 2.5
                add(- 3, "Enemy has a one-way on your position")
            end
            if stay.ghostCnt > 0 then
                score = score - 2
                add(- 3, "Marked one-way spot sees your position")
            end
            if stay.learnedCnt > 0 then
                score = score - 2.5
                add(- 3, "Known wallbang line here (hit for " .. tostring(roundInt(stay.learnedDmg)) .. ")")
            end
            for i = 1, # foes do
                if foes[i].onOneWay then
                    score = score - 3
                    add(- 3, "Enemy is standing on a marked one-way")
                    break
                end
            end
            local defWorst = nil
            for i = 1, # foes do
                local f = foes[i]
                if f.defWb and f.defDmg and f.defDmg >= 20 and (not defWorst or f.defDmg > defWorst.defDmg) then
                    defWorst = f
                end
            end
            if defWorst then
                score = score - (defWorst.defDmg >= 45 and 2.5 or 1.2)
                add(defWorst.defDmg >= 45 and - 3 or - 2, "Can be wallbanged here (~" .. tostring(roundInt(defWorst.defDmg)) .. " dmg)")
            end
            if wbPlay then
                score = score + 1.5
                add(2, "Wallbang open: " .. tostring(roundInt(wbPlay.offDmg)) .. " dmg through " .. tostring(wbPlay.offWalls) .. " wall(s)")
            end
            local nearEnemies, clusterMax = 0, 1
            for i = 1, # foes do
                local f = foes[i]
                if f.dist <= 80 then
                    nearEnemies = nearEnemies + 1
                end
                local c = 1
                for j = 1, # foes do
                    if i ~= j and (foes[j].pos - f.pos).Magnitude <= 25 then
                        c = c + 1
                    end
                end
                if c > clusterMax then
                    clusterMax = c
                end
            end
            local nearMates = 1
            local mates = safeCall(entity.get_teammates)
            local tradeMate = false
            if type(mates) == "table" then
                for i = 1, # mates do
                    local m = mates[i]
                    if m and m ~= lpe and m ~= lp and safeCall(entity.is_alive, m) ~= false then
                        local mp = safeCall(entity.get_player_position, m)
                        if typeof(mp) == "Vector3" then
                            local d = (mp - eye).Magnitude
                            if d <= 80 then
                                nearMates = nearMates + 1
                            end
                            if d <= 45 then
                                tradeMate = true
                            end
                        end
                    end
                end
            end
            if nearEnemies >= nearMates + 2 then
                score = score - 2
                add(- 2, "Outnumbered nearby: " .. tostring(nearEnemies) .. " vs " .. tostring(nearMates))
            elseif nearMates > nearEnemies and nearEnemies > 0 then
                score = score + 1
                add(1, "Numbers advantage: " .. tostring(nearMates) .. " vs " .. tostring(nearEnemies))
            end
            if clusterMax >= 3 then
                score = score - 1.5
                add(- 2, "Enemy stack of " .. tostring(clusterMax) .. " close together")
            end
            if tradeMate then
                score = score + 1
                add(1, "Teammate close enough to trade")
            end
            for i = 1, # foes do
                local f = foes[i]
                if not f.front and f.seenNow and f.dist <= 70 then
                    score = score - 2.5
                    add(- 3, "Enemy behind you can see you")
                    break
                end
            end
            if hp <= 40 then
                score = score - 2
                add(- 2, "Your health is low (" .. tostring(roundInt(hp)) .. ")")
            end
            if reloading or (ammo and ammo <= 3) then
                score = score - 2.5
                add(- 3, reloading and "You are reloading" or "Almost out of ammo")
            end
            if pingMs >= 120 then
                score = score - 1.5
                add(- 2, "High ping (" .. tostring(roundInt(pingMs)) .. " ms), you peek late")
            end
            if not grounded then
                score = score - 1
                add(- 1, "You are in the air")
            end
            table.sort(lines, function(a, b)
                return math.abs(a.s) > math.abs(b.s)
            end)
            local trimmed = {}
            for i = 1, mMin(MAX_LINES, # lines) do
                trimmed[i] = lines[i]
            end
            local conf = mClamp(40 + math.abs(score) * 11, 40, 95) - (haveSim and 0 or 10)
            local suffix = "  |  " .. tostring(roundInt(conf)) .. "%"
            if wbPlay and (not wbPlay.defDmg or wbPlay.defDmg < wbPlay.offDmg * 0.6) and (wbPlay.offDmg >= wbPlay.hp or wbPlay.offDmg >= 60) then
                setResult(now, "wb", "WALLBANG", "Shoot through the wall" .. suffix, trimmed)
            elseif score >= 1.5 then
                setResult(now, "go", "PEEK", sub .. suffix, trimmed)
            elseif score <= - 1.5 then
                setResult(now, "stop", "DON'T PEEK", sub .. suffix, trimmed)
            else
                setResult(now, "wait", "HOLD", sub .. suffix, trimmed)
            end
        end
        local function ensureUI()
            if gui then
                return true
            end
            local lp = getLocalSafe()
            local pg = lp and (lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui"))
            if not pg then
                pcall(function()
                    pg = game:GetService("CoreGui")
                end)
            end
            if not pg then
                return false
            end
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_PeekHelper")
                if old then
                    old:Destroy()
                end
            end)
            gui = Instance.new("ScreenGui")
            gui.Name = "Mioclient_PeekHelper"
            gui.ResetOnSpawn = false
            gui.IgnoreGuiInset = true
            gui.DisplayOrder = 45
            gui.Parent = pg
            card = Instance.new("Frame")
            card.Visible = false
            card.BackgroundColor3 = Color3.fromRGB(12, 12, 12)
            card.BackgroundTransparency = 0.1
            card.BorderSizePixel = 0
            card.Size = UDim2.new(0, CARD_W, 0, cardH)
            card.Parent = gui
            local cr = Instance.new("UICorner")
            cr.CornerRadius = UDim.new(0, 14)
            cr.Parent = card
            stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(40, 40, 46)
            stroke.Thickness = 1
            stroke.Parent = card
            bar = Instance.new("Frame")
            bar.BackgroundColor3 = VERDICT_COL.wait
            bar.BorderSizePixel = 0
            bar.Position = UDim2.new(0, 8, 0, 10)
            bar.Size = UDim2.new(0, 4, 1, - 20)
            bar.Parent = card
            local bcr = Instance.new("UICorner")
            bcr.CornerRadius = UDim.new(1, 0)
            bcr.Parent = bar
            verdictLbl = Instance.new("TextLabel")
            verdictLbl.BackgroundTransparency = 1
            verdictLbl.Position = UDim2.new(0, 20, 0, 8)
            verdictLbl.Size = UDim2.new(0, 150, 0, 22)
            verdictLbl.Font = Enum.Font.GothamBold
            verdictLbl.TextSize = 17
            verdictLbl.TextXAlignment = Enum.TextXAlignment.Left
            verdictLbl.TextColor3 = VERDICT_COL.wait
            verdictLbl.Text = ""
            verdictLbl.Parent = card
            tagLbl = Instance.new("TextLabel")
            tagLbl.BackgroundTransparency = 1
            tagLbl.Position = UDim2.new(0, CARD_W - 112, 0, 11)
            tagLbl.Size = UDim2.new(0, 98, 0, 14)
            tagLbl.Font = Enum.Font.GothamBold
            tagLbl.TextSize = 10
            tagLbl.TextXAlignment = Enum.TextXAlignment.Right
            tagLbl.TextColor3 = accentColor()
            tagLbl.Text = "PEEK HELPER"
            tagLbl.Parent = card
            subLbl = Instance.new("TextLabel")
            subLbl.BackgroundTransparency = 1
            subLbl.Position = UDim2.new(0, 20, 0, 31)
            subLbl.Size = UDim2.new(0, CARD_W - 34, 0, 14)
            subLbl.Font = Enum.Font.Gotham
            subLbl.TextSize = 11
            subLbl.TextXAlignment = Enum.TextXAlignment.Left
            subLbl.TextTruncate = Enum.TextTruncate.AtEnd
            subLbl.TextColor3 = Color3.fromRGB(160, 160, 168)
            subLbl.Text = ""
            subLbl.Parent = card
            lineLbls = {}
            for i = 1, MAX_LINES do
                local l = Instance.new("TextLabel")
                l.BackgroundTransparency = 1
                l.Position = UDim2.new(0, 20, 0, 52 + (i - 1) * 16)
                l.Size = UDim2.new(0, CARD_W - 34, 0, 15)
                l.Font = Enum.Font.Gotham
                l.TextSize = 11
                l.RichText = true
                l.TextXAlignment = Enum.TextXAlignment.Left
                l.TextTruncate = Enum.TextTruncate.AtEnd
                l.TextColor3 = Color3.fromRGB(225, 225, 230)
                l.Text = ""
                l.Visible = false
                l.Parent = card
                lineLbls[i] = l
            end
            shownId = -1
            lastAccent = nil
            return true
        end
        function PeekHelper.analyze()
            local ok, err = pcall(analyze, nowSafe())
            if not ok then
                setResult(nowSafe(), "wait", "ERROR", tostring(err):sub(1, 60), {})
            end
        end
        function PeekHelper.clear()
            HudDrag.release("peek")
            if gui then
                pcall(function()
                    gui:Destroy()
                end)
                gui, card, stroke, bar, verdictLbl, subLbl, tagLbl = nil, nil, nil, nil, nil, nil, nil
                lineLbls = {}
            end
        end
        function PeekHelper.step(now)
            if not cfg.pkEnabled then
                if card and card.Visible then
                    card.Visible = false
                end
                prevKey = false
                return
            end
            local menuOpen = ZioBridge.isOpen()
            local typing = (type(input) == "table" and type(input.is_typing) == "function" and safeCall(input.is_typing) == true)
            local keyName = tostring(cfg.pkKey or "None")
            local down = false
            if not menuOpen and not typing and isRbxFocused() and # keyName > 0 and keyName ~= "None" then
                if NeverloseUI and type(NeverloseUI.isKeyDownSafe) == "function" then
                    down = NeverloseUI.isKeyDownSafe(keyName) == true
                end
            end
            if down and not prevKey then
                PeekHelper.analyze()
            end
            prevKey = down
            local hold = mClamp(tonumber(cfg.pkHold) or 6, 3, 15)
            local show = result ~= nil and (menuOpen or (now - result.at) <= hold)
            if not show then
                if card and card.Visible then
                    card.Visible = false
                end
                return
            end
            if not ensureUI() then
                return
            end
            if shownId ~= result.id then
                shownId = result.id
                local col = VERDICT_COL[result.kind] or VERDICT_COL.wait
                verdictLbl.Text = result.verdict
                verdictLbl.TextColor3 = col
                bar.BackgroundColor3 = col
                subLbl.Text = result.sub or ""
                local n = # result.lines
                for i = 1, MAX_LINES do
                    local l = lineLbls[i]
                    local ln = result.lines[i]
                    if ln then
                        local mark = ln.s > 0 and '<font color="#4bff82">+</font> ' or (ln.s < 0 and '<font color="#ff5f5f">-</font> ' or "")
                        l.Text = mark .. ln.t
                        l.Visible = true
                    else
                        l.Visible = false
                    end
                end
                cardH = 54 + n * 16 + (n > 0 and 6 or 0)
                card.Size = UDim2.new(0, CARD_W, 0, cardH)
            end
            if not card.Visible then
                card.Visible = true
            end
            local ac = accentColor()
            if ac ~= lastAccent then
                lastAccent = ac
                tagLbl.TextColor3 = ac
                stroke.Color = ac:Lerp(Color3.fromRGB(12, 12, 12), 0.6)
            end
            local gs = gui.AbsoluteSize
            local sw = gs.X > 1 and gs.X or 1280
            local sh = gs.Y > 1 and gs.Y or 720
            HudDrag.update("peek", card, gui, 0, function(x, y)
                cfg.pkDragX = mClamp(x, 0, mMax(0, sw - CARD_W)) / sw
                cfg.pkDragY = mClamp(y, 0, mMax(0, sh - cardH)) / sh
            end, function()
                pcall(saveConfig, false)
            end)
            if (cfg.pkDragX or - 1) >= 0 and (cfg.pkDragY or - 1) >= 0 then
                card.AnchorPoint = Vector2.new(0, 0)
                card.Position = UDim2.new(0, math.floor(cfg.pkDragX * sw + 0.5), 0, math.floor(cfg.pkDragY * sh + 0.5))
            else
                card.AnchorPoint = Vector2.new(0.5, 0)
                card.Position = UDim2.new(0.5, 0, 0, 86)
            end
        end
    end
    local OOFArrows = {}
    do
        local MAX_ARROWS = 24
        local LINES_PER_ARROW = 4
        local MAX_LINES = MAX_ARROWS * LINES_PER_ARROW
        local linePool = {}
        local usedLines = 0
        local function getAccent()
            if win and win.getAccentColor then
                local ok, c = pcall(win.getAccentColor, win)
                if ok and c then
                    return c
                end
            end
            return Color3.fromRGB(115, 205, 255)
        end
        local function hideFrom(startIdx, lastIdx)
            for i = startIdx, lastIdx or MAX_LINES do
                if linePool[i] then
                    pcall(function()
                        linePool[i].Visible = false
                    end)
                end
            end
        end
        local function pushSeg(x1, y1, x2, y2, col, thick, alpha, restyle)
            if usedLines >= MAX_LINES then
                return
            end
            local ln = linePool[usedLines + 1]
            if not ln then
                local okL, created = pcall(Drawing.new, "Line")
                if not (okL and created) then
                    return
                end
                linePool[usedLines + 1] = created
                ln = created
                restyle = true
            end
            usedLines = usedLines + 1
            if restyle then
                ln.Color = col
                ln.Thickness = thick
                ln.Transparency = mClamp(alpha, 0.05, 1)
                ln.ZIndex = 7
            end
            if type(ln.SetCoords) == "function" then
                ln:SetCoords(x1, y1, x2, y2, true)
            else
                ln.From = Vector2.new(x1, y1)
                ln.To = Vector2.new(x2, y2)
                ln.Visible = true
            end
        end
        function OOFArrows.clear()
            hideFrom(1)
            usedLines = 0
        end
        function OOFArrows.shutdown()
            for i = 1, MAX_LINES do
                if linePool[i] then
                    pcall(function()
                        linePool[i]:Destroy()
                    end);
                    linePool[i] = nil
                end
            end
            usedLines = 0
        end
        local SCAN_INTERVAL = 0.05
        local nextScanAt = 0
        local marks = {}
        local cx, cy = 640, 360
        local function scan(cam)
            marks = {}
            local sw, sh = nil, nil
            if type(render) == "table" and type(render.screen_size) == "function" then
                local okSz, rw, rh = pcall(render.screen_size)
                if okSz and finite(rw) and finite(rh) and rw > 1 and rh > 1 then
                    sw, sh = rw, rh
                end
            end
            if not sw then
                local vp = cam.ViewportSize
                sw = (vp and vp.X > 1) and vp.X or 1280
                sh = (vp and vp.Y > 1) and vp.Y or 720
            end
            cx, cy = sw * 0.5, sh * 0.5
            local lp = getLocalSafe()
            local lpe = (type(entity) == "table" and type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            if lpe and type(entity) == "table" and type(entity.is_alive) == "function" then
                local okLa, la = pcall(entity.is_alive, lpe)
                if okLa and la == false then
                    return
                end
            end
            local list = (type(entity) == "table" and type(entity.get_enemies) == "function") and safeCall(entity.get_enemies) or nil
            if type(list) ~= "table" or # list == 0 then
                list = (type(entity) == "table" and type(entity.get_players) == "function") and safeCall(entity.get_players, true) or nil
            end
            if type(list) ~= "table" then
                return
            end
            local onlyOff = (cfg.oofOnlyOffscreen ~= false)
            for i = 1, # list do
                if # marks >= MAX_ARROWS then
                    break
                end
                local p = list[i]
                if p and p ~= lp and p ~= lpe and (type(entity.is_alive) ~= "function" or safeCall(entity.is_alive, p) == true) then
                    local pos = (type(entity.get_player_hitbox_position) == "function") and safeCall(entity.get_player_hitbox_position, p, "chest") or nil
                    if typeof(pos) ~= "Vector3" and type(entity.get_player_position) == "function" then
                        pos = safeCall(entity.get_player_position, p)
                    end
                    if typeof(pos) == "Vector3" then
                        local onScreen = false
                        if onlyOff and type(render) == "table" and type(render.world_to_screen) == "function" then
                            local okS, sx, sy, onScr = pcall(render.world_to_screen, pos)
                            onScreen = okS and onScr and finite(sx) and finite(sy) and sx >= 14 and sx <= sw - 14 and sy >= 14 and sy <= sh - 14
                        end
                        if not onScreen then
                            marks[# marks + 1] = pos
                        end
                    end
                end
            end
        end
        function OOFArrows.step(now)
            local cam = workspace and workspace.CurrentCamera
            if not cfg.oofEnabled or type(Drawing) ~= "table" or type(Drawing.new) ~= "function" or not cam or not cam.CFrame then
                if usedLines > 0 then
                    OOFArrows.clear()
                end
                nextScanAt = 0
                return
            end
            local rescan = now >= nextScanAt
            if rescan then
                nextScanAt = now + SCAN_INTERVAL
                scan(cam)
            end
            local prevUsed = usedLines
            usedLines = 0
            if # marks > 0 then
                local radius = mClamp(cfg.oofRadius or 110, 40, 280)
                local sz = mClamp(cfg.oofSize or 11, 6, 22)
                local alpha = mClamp((cfg.oofOpacity or 85) / 100, 0.15, 1.0)
                if cfg.oofPulse then
                    alpha = alpha * (0.68 + 0.32 * (0.5 + 0.5 * mSin(now * 4.2)))
                end
                local acc = getAccent()
                local tailCol = acc:Lerp(Color3.fromRGB(255, 255, 255), 0.25)
                local wingThick = mClamp(sz * 0.21, 1.8, 3.2)
                local tailThick = mMax(1.2, wingThick * 0.65)
                local camCf = cam.CFrame
                for i = 1, # marks do
                    local okRel, rel = pcall(camCf.PointToObjectSpace, camCf, marks[i])
                    if okRel and typeof(rel) == "Vector3" then
                        local len = mSqrt(rel.X * rel.X + rel.Z * rel.Z)
                        local ux, uy = 0, 1
                        if len > 0.001 then
                            ux, uy = rel.X / len, rel.Z / len
                        end
                        local px, py = - uy, ux
                        local tipX = cx + ux * (radius + sz * 0.58)
                        local tipY = cy + uy * (radius + sz * 0.58)
                        local wingBase = radius - sz * 0.42
                        local halfW = sz * 0.62
                        local leftX = cx + ux * wingBase + px * halfW
                        local leftY = cy + uy * wingBase + py * halfW
                        local rightX = cx + ux * wingBase - px * halfW
                        local rightY = cy + uy * wingBase - py * halfW
                        local notchX = cx + ux * (radius - sz * 0.10)
                        local notchY = cy + uy * (radius - sz * 0.10)
                        pushSeg(leftX, leftY, tipX, tipY, acc, wingThick, alpha, rescan)
                        pushSeg(rightX, rightY, tipX, tipY, acc, wingThick, alpha, rescan)
                        pushSeg(leftX, leftY, notchX, notchY, tailCol, tailThick, alpha * 0.78, rescan)
                        pushSeg(rightX, rightY, notchX, notchY, tailCol, tailThick, alpha * 0.78, rescan)
                    end
                end
            end
            if prevUsed > usedLines then
                hideFrom(usedLines + 1, prevUsed)
            end
        end
    end
    local BulletTracers = {}
    do
        local MAX_TRACERS = 28
        local tracers = {}
        local linePool = {}
        local MAX_LINES = MAX_TRACERS * 2
        local usedLines = 0
        local lastAimFireAt = 0
        local lastWepId = nil
        local lastAmmo = nil
        local prevManualLmb = false
        local lastManualShotAt = 0
        local function toVec3(v)
            if typeof(v) == "Vector3" then
                return v
            end
            if type(v) == "table" then
                local x = tonumber(v.X or v.x or v[1])
                local y = tonumber(v.Y or v.y or v[2])
                local z = tonumber(v.Z or v.z or v[3])
                if finite(x) and finite(y) and finite(z) then
                    return Vector3.new(x, y, z)
                end
            end
            return nil
        end
        local function getAccent()
            if win and win.getAccentColor then
                local ok, c = pcall(win.getAccentColor, win)
                if ok and c then
                    return c
                end
            end
            return Color3.fromRGB(115, 205, 255)
        end
        local function getRenderer()
            if type(render3d) == "table" then
                return render3d
            end
            if type(Drawing3D) == "table" then
                return Drawing3D
            end
            return nil
        end
        local function getScreenDims(cam)
            if type(render) == "table" and type(render.screen_size) == "function" then
                local okS, w, h = pcall(render.screen_size)
                if okS and finite(w) and finite(h) and w > 1 and h > 1 then
                    return w, h
                end
            end
            local vp = cam and cam.ViewportSize
            local sw = (vp and vp.X > 1) and vp.X or 1280
            local sh = (vp and vp.Y > 1) and vp.Y or 720
            return sw, sh
        end
        local function hideLinesFrom(startIdx)
            for i = startIdx, MAX_LINES do
                if linePool[i] then
                    pcall(function()
                        linePool[i].Visible = false
                    end)
                end
            end
        end
        local function pushLine(x1, y1, x2, y2, col, thick, alpha, zIdx)
            if usedLines >= MAX_LINES then
                return
            end
            if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then
                return
            end
            usedLines = usedLines + 1
            local ln = linePool[usedLines]
            if not ln then
                local okL, created = pcall(Drawing.new, "Line")
                if not (okL and created) then
                    usedLines = usedLines - 1
                    return
                end
                linePool[usedLines] = created
                ln = created
            end
            pcall(function()
                ln.Color = col
                ln.Thickness = thick
                ln.Transparency = mClamp(alpha, 0.04, 1)
                ln.ZIndex = zIdx or 6
                if type(ln.SetCoords) == "function" then
                    ln:SetCoords(x1, y1, x2, y2, true)
                else
                    ln.From = Vector2.new(x1, y1)
                    ln.To = Vector2.new(x2, y2)
                    ln.Visible = true
                end
            end)
        end
        local function clip2dToScreen(x1, y1, x2, y2, sw, sh)
            local dx, dy = x2 - x1, y2 - y1
            local t0, t1 = 0, 1
            local checks = {
                {
                    - dx,
                    x1
                },
                {
                    dx,
                    sw - x1
                },
                {
                    - dy,
                    y1
                },
                {
                    dy,
                    sh - y1
                },
            }
            for i = 1, 4 do
                local p, q = checks[i][1], checks[i][2]
                if p == 0 then
                    if q < 0 then
                        return nil
                    end
                else
                    local r = q / p
                    if p < 0 then
                        if r > t1 then
                            return nil
                        end
                        if r > t0 then
                            t0 = r
                        end
                    else
                        if r < t0 then
                            return nil
                        end
                        if r < t1 then
                            t1 = r
                        end
                    end
                end
            end
            return x1 + t0 * dx, y1 + t0 * dy, x1 + t1 * dx, y1 + t1 * dy
        end
        local function projectClippedSegment(cam, cf, p1, p2, sw, sh, cx, cy, focal)
            local okP1, c1 = pcall(function()
                return cf:PointToObjectSpace(p1)
            end)
            local okP2, c2 = pcall(function()
                return cf:PointToObjectSpace(p2)
            end)
            if not (okP1 and okP2 and typeof(c1) == "Vector3" and typeof(c2) == "Vector3") then
                return nil
            end
            local nearZ = - 0.25
            if c1.Z >= nearZ and c2.Z >= nearZ then
                return nil
            end
            local a, b = p1, p2
            local ca, cb = c1, c2
            if c1.Z >= nearZ then
                local t = mClamp((nearZ - c1.Z) / (c2.Z - c1.Z), 0, 1)
                a = p1:Lerp(p2, t)
                ca = c1:Lerp(c2, t)
            elseif c2.Z >= nearZ then
                local t = mClamp((nearZ - c2.Z) / (c1.Z - c2.Z), 0, 1)
                b = p2:Lerp(p1, t)
                cb = c2:Lerp(c1, t)
            end
            if type(render) == "table" and type(render.world_to_screen) == "function" then
                local ok1, sx1, sy1, on1 = pcall(render.world_to_screen, a)
                local ok2, sx2, sy2, on2 = pcall(render.world_to_screen, b)
                if ok1 and ok2 and on1 and on2 and finite(sx1) and finite(sy1) and finite(sx2) and finite(sy2) then
                    return clip2dToScreen(sx1, sy1, sx2, sy2, sw, sh)
                end
            end
            local za, zb = - ca.Z, - cb.Z
            if za <= 0.01 or zb <= 0.01 then
                return nil
            end
            local x1 = cx + (ca.X / za) * focal
            local y1 = cy - (ca.Y / za) * focal
            local x2 = cx + (cb.X / zb) * focal
            local y2 = cy - (cb.Y / zb) * focal
            if not (finite(x1) and finite(y1) and finite(x2) and finite(y2)) then
                return nil
            end
            return clip2dToScreen(x1, y1, x2, y2, sw, sh)
        end
        local function spawnTracer(shotId, startPos, endPoint, status, minDur)
            if typeof(startPos) ~= "Vector3" or typeof(endPoint) ~= "Vector3" then
                return
            end
            if (endPoint - startPos).Magnitude < 0.35 then
                return
            end
            local now = nowSafe()
            local dur = mClamp((cfg.tracerDuration or 15) / 10, 0.3, 4.0)
            if finite(minDur) and minDur > dur then
                dur = minDur
            end
            if # tracers >= MAX_TRACERS then
                table.remove(tracers, 1)
            end
            tracers[# tracers + 1] = {
                id = shotId,
                p1 = startPos,
                p2 = endPoint,
                born = now,
                dur = dur,
                status = status or "fired",
            }
        end
        local function computeMuzzlePos(cam, eyePos, endPoint)
            if typeof(eyePos) ~= "Vector3" or typeof(endPoint) ~= "Vector3" then
                return eyePos
            end
            local delta = endPoint - eyePos
            local dist = delta.Magnitude
            if dist < 0.5 then
                return eyePos
            end
            local dir = delta / dist
            local okCf, cf = pcall(function()
                return cam and cam.CFrame
            end)
            local isFirstPerson = okCf and cf and ((cf.Position - eyePos).Magnitude < 1.5)
            if isFirstPerson then
                local fwd = mMin(1.55, dist * 0.25)
                return eyePos - cf.UpVector * 0.34 + cf.RightVector * 0.32 + dir * fwd
            end
            local right = (okCf and cf) and cf.RightVector or Vector3.new(1, 0, 0)
            local fwd = mMin(0.75, dist * 0.18)
            return eyePos - Vector3.new(0, 0.58, 0) + right * 0.42 + dir * fwd
        end
        function BulletTracers.onFire(shotId, endPoint)
            lastAimFireAt = nowSafe()
            if not cfg.tracerEnabled then
                return
            end
            local ep = toVec3(endPoint)
            if not ep then
                return
            end
            local cam = workspace and workspace.CurrentCamera
            local eyePos = getEyePos() or nil
            eyePos = toVec3(eyePos)
            if not eyePos and cam then
                local okCf, cf = pcall(function()
                    return cam.CFrame
                end)
                if okCf and cf then
                    eyePos = cf.Position
                end
            end
            if not eyePos then
                return
            end
            local startPos = computeMuzzlePos(cam, eyePos, ep)
            spawnTracer(shotId, startPos, ep, "fired")
        end
        function BulletTracers.markShot(shotId, isHit, impactPos)
            local now = nowSafe()
            local ip = toVec3(impactPos)
            if shotId ~= nil then
                for i = # tracers, 1, - 1 do
                    local tr = tracers[i]
                    if tr.id == shotId then
                        tr.status = isHit and "hit" or "miss"
                        if ip then
                            tr.p2 = ip
                        end
                        return
                    end
                end
            end
            for i = # tracers, 1, - 1 do
                local tr = tracers[i]
                if tr.id == nil and tr.status == "fired" and (now - tr.born) < 0.16 then
                    tr.status = isHit and "hit" or "miss"
                    if ip then
                        tr.p2 = ip
                    end
                    return
                end
            end
            if isHit and cfg.tracerEnabled and ip then
                local cam = workspace and workspace.CurrentCamera
                local eyePos = getEyePos() or nil
                eyePos = toVec3(eyePos)
                if not eyePos and cam then
                    local okCf, cf = pcall(function()
                        return cam.CFrame
                    end)
                    if okCf and cf then
                        eyePos = cf.Position
                    end
                end
                if eyePos then
                    local startPos = computeMuzzlePos(cam, eyePos, ip)
                    spawnTracer(shotId, startPos, ip, "hit")
                end
            end
        end
        function BulletTracers.test()
            if not cfg.tracerEnabled then
                if type(notify) == "function" then
                    pcall(notify, "Bullet Tracers", "Enable Tracers first", 2.0, false)
                elseif win and win.toast then
                    win:toast("Bullet Tracers", "Enable Tracers first", 2.0)
                end
                return
            end
            local cam = workspace and workspace.CurrentCamera
            local okCf, cf = pcall(function()
                return cam and cam.CFrame
            end)
            if not (okCf and cf) then
                return
            end
            local startPos = cf.Position + cf.LookVector * 4.0 + cf.RightVector * 3.8 - cf.UpVector * 1.4
            local endPos = cf.Position + cf.LookVector * 32.0 - cf.RightVector * 6.5 + cf.UpVector * 4.5
            spawnTracer(nil, startPos, endPos, "hit", 2.6)
        end
        local function spawnManualBeam(now, cam)
            if (now - lastAimFireAt) <= 0.08 or (now - lastManualShotAt) < 0.11 then
                return
            end
            if cfg.tracerOnlyHit then
                return
            end
            local okCf, cf = pcall(function()
                return cam.CFrame
            end)
            if not (okCf and cf) then
                return
            end
            local eyePos = getEyePos() or nil
            eyePos = toVec3(eyePos) or cf.Position
            local look = cf.LookVector
            local traceStart = ((cf.Position - eyePos).Magnitude >= 1.5) and cf.Position or eyePos
            local endPos = traceStart + look * 280
            if type(trace) == "table" and type(trace.line) == "function" then
                local okT, frac, _, hitPos = pcall(trace.line, traceStart, endPos)
                if okT and finite(frac) and frac < 0.999 and typeof(hitPos) == "Vector3" then
                    endPos = hitPos
                end
            end
            local startPos = computeMuzzlePos(cam, eyePos, endPos)
            lastManualShotAt = now
            spawnTracer(nil, startPos, endPos, "fired")
        end
        local function pollManualShot(now, cam)
            local lp = getLocalSafe()
            local lpe = (type(entity) == "table" and type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            if lpe and type(entity) == "table" and type(entity.is_alive) == "function" then
                local okLa, la = pcall(entity.is_alive, lpe)
                if okLa and la == false then
                    lastWepId, lastAmmo, prevManualLmb = nil, nil, false
                    return
                end
            end
            local wep = (type(weapon) == "table" and type(weapon.get_active) == "function") and safeCall(weapon.get_active) or nil
            if not wep and type(client) == "table" and type(client.get_weapon) == "function" then
                wep = safeCall(client.get_weapon)
            end
            local reloading = (type(wep) == "table" and wep.is_reloading == true) or (type(weapon) == "table" and type(weapon.is_reloading) == "function" and safeCall(weapon.is_reloading) == true)
            local sawAmmoApi = false
            if type(wep) == "table" then
                local wid = tostring(wep.id or wep.name or wep.slot or "")
                local ammo = tonumber(wep.ammo)
                if not finite(ammo) and type(weapon) == "table" and type(weapon.get_ammo) == "function" then
                    ammo = tonumber(safeCall(weapon.get_ammo))
                end
                if finite(ammo) then
                    sawAmmoApi = true
                    if lastWepId == wid and lastAmmo ~= nil and ammo < lastAmmo and not reloading then
                        spawnManualBeam(now, cam)
                    end
                    lastWepId = wid
                    lastAmmo = ammo
                else
                    lastWepId, lastAmmo = wid, nil
                end
            else
                lastWepId, lastAmmo = nil, nil
            end
            local menuOpen = ZioBridge.isOpen()
            local typing = (type(input) == "table" and type(input.is_typing) == "function" and safeCall(input.is_typing) == true)
            if menuOpen or typing or not isRbxFocused() or reloading then
                prevManualLmb = false
                return
            end
            local lmb = false
            if type(input) == "table" and type(input.is_mouse_down) == "function" then
                lmb = (safeCall(input.is_mouse_down, 1) == true)
            else
                local okU, uis = pcall(function()
                    return game:GetService("UserInputService")
                end)
                if okU and uis then
                    local okL, dL = pcall(function()
                        return uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
                    end)
                    lmb = okL and dL == true
                end
            end
            local justPressed = lmb and not prevManualLmb
            prevManualLmb = lmb
            if justPressed and (not sawAmmoApi or (lastAmmo ~= nil and lastAmmo > 0)) then
                local isNonGun = false
                if type(wep) == "table" then
                    if wep.slot == 3 or wep.slot == 4 then
                        isNonGun = true
                    end
                    local nm = string.lower(tostring(wep.name or wep.id or ""))
                    local tp = string.lower(tostring(wep["type"] or wep.category or ""))
                    if tp:find("knife", 1, true) or tp:find("melee", 1, true) or tp:find("grenade", 1, true) or nm:find("knife", 1, true) or nm:find("smoke", 1, true) or nm:find("flash", 1, true) or nm:find("molotov", 1, true) then
                        isNonGun = true
                    end
                end
                if not isNonGun then
                    spawnManualBeam(now, cam)
                end
            end
        end
        function BulletTracers.update(now)
            if not cfg.tracerEnabled then
                if # tracers > 0 then
                    BulletTracers.clear()
                end
                lastWepId, lastAmmo = nil, nil
                return
            end
            local cam = workspace and workspace.CurrentCamera
            if cam then
                pollManualShot(now, cam)
            end
            for i = # tracers, 1, - 1 do
                if (now - tracers[i].born) >= tracers[i].dur then
                    table.remove(tracers, i)
                end
            end
        end
        function BulletTracers.hasActive()
            if not cfg.tracerEnabled or not cfg.tracerImpact or # tracers == 0 then
                return false
            end
            if not cfg.tracerOnlyHit then
                return true
            end
            for i = 1, # tracers do
                if tracers[i].status == "hit" then
                    return true
                end
            end
            return false
        end
        function BulletTracers.clear()
            tracers = {}
            hideLinesFrom(1)
            usedLines = 0
            lastWepId, lastAmmo = nil, nil
        end
        function BulletTracers.shutdown()
            tracers = {}
            for i = 1, MAX_LINES do
                if linePool[i] then
                    pcall(function()
                        linePool[i]:Destroy()
                    end);
                    linePool[i] = nil
                end
            end
            usedLines = 0
            lastWepId, lastAmmo = nil, nil
        end
        function BulletTracers.draw3d(now)
            if not cfg.tracerEnabled or not cfg.tracerImpact or # tracers == 0 then
                return false
            end
            local renderer = getRenderer()
            if not renderer or type(renderer.sphere) ~= "function" then
                return false
            end
            local acc = getAccent()
            local onTop = cfg.tracerThroughWalls == true
            local drawn = false
            for i = 1, # tracers do
                local tr = tracers[i]
                local age = now - tr.born
                if age >= 0 and age < tr.dur and (not cfg.tracerOnlyHit or tr.status == "hit") then
                    local alpha = 1 - (age / tr.dur)
                    pcall(renderer.sphere, tr.p2, 0.20, acc, mClamp(1 - alpha * 0.78, 0.15, 0.96), onTop, 9)
                    drawn = true
                end
            end
            return drawn
        end
        function BulletTracers.draw(now)
            local prevLines = usedLines
            usedLines = 0
            local cam = workspace and workspace.CurrentCamera
            if not cfg.tracerEnabled or not cam or # tracers == 0 then
                if prevLines > 0 then
                    hideLinesFrom(1)
                end
                return
            end
            local okCf, cf = pcall(function()
                return cam.CFrame
            end)
            if not (okCf and cf) then
                if prevLines > 0 then
                    hideLinesFrom(1)
                end
                return
            end
            local sw, sh = getScreenDims(cam)
            local cx, cy = sw * 0.5, sh * 0.5
            if type(render) == "table" and type(render.world_to_screen) == "function" then
                local okC, wx, wy, onC = pcall(render.world_to_screen, cf.Position + cf.LookVector * 10)
                if okC and onC and finite(wx) and finite(wy) then
                    cx, cy = wx, wy
                end
            end
            local okFov, fovDeg = pcall(function()
                return cam.FieldOfView
            end)
            fovDeg = (okFov and finite(fovDeg) and fovDeg > 1 and fovDeg < 175) and fovDeg or 70
            local tanHalf = math.tan(math.rad(fovDeg) * 0.5)
            local focal = (finite(tanHalf) and tanHalf > 0.001) and ((sh * 0.5) / tanHalf) or (sh * 0.7)
            local acc = getAccent()
            local style = cfg.tracerStyle or "Neon Glow"
            local thick = mClamp(cfg.tracerThickness or 2, 1, 6)
            for i = 1, # tracers do
                local tr = tracers[i]
                local age = now - tr.born
                if age >= 0 and age < tr.dur and ((not cfg.tracerOnlyHit) or tr.status == "hit") then
                    local alpha = mClamp(1 - (age / tr.dur), 0, 1)
                    local x1, y1, x2, y2 = projectClippedSegment(cam, cf, tr.p1, tr.p2, sw, sh, cx, cy, focal)
                    if x1 then
                        if style == "Neon Glow" then
                            pushLine(x1, y1, x2, y2, acc, thick * 2.8, alpha * 0.34, 5)
                            local coreCol = acc:Lerp(Color3.fromRGB(255, 255, 255), 0.45)
                            pushLine(x1, y1, x2, y2, coreCol, mMax(1, thick * 0.85), alpha * 0.96, 6)
                        elseif style == "Thin" then
                            pushLine(x1, y1, x2, y2, acc, 1, alpha * 0.94, 6)
                        else
                            pushLine(x1, y1, x2, y2, acc, thick, alpha * 0.94, 6)
                        end
                    end
                end
            end
            if prevLines > usedLines then
                hideLinesFrom(usedLines + 1)
            end
        end
    end
    local PenCrosshair = {}
    do
        local penGui = nil
        local penFrame = nil
        local lastSz = - 1
        local lastCanPen = nil
        local nextCheckAt = 0
        local canPen = false
        local hasWall = false
        local COL_PEN = Color3.fromRGB(68, 255, 115)
        local COL_NO_PEN = Color3.fromRGB(255, 65, 72)
        local SOFT_MATS = {
            [Enum.Material.Wood] = 1.0,
            [Enum.Material.WoodPlanks] = 1.0,
            [Enum.Material.Glass] = 0.7,
            [Enum.Material.Fabric] = 0.8,
            [Enum.Material.Plastic] = 1.25,
            [Enum.Material.SmoothPlastic] = 1.25,
            [Enum.Material.ForceField] = 0.7,
            [Enum.Material.Ice] = 1.2,
            [Enum.Material.Snow] = 1.1,
            [Enum.Material.Foil] = 1.0,
        }
        local MED_MATS = {
            [Enum.Material.Metal] = 1.9,
            [Enum.Material.CorrodedMetal] = 1.9,
            [Enum.Material.DiamondPlate] = 2.0,
            [Enum.Material.Slate] = 2.2,
            [Enum.Material.Pebble] = 2.2,
            [Enum.Material.Sandstone] = 2.1,
            [Enum.Material.Sand] = 2.0,
            [Enum.Material.Grass] = 2.2,
        }
        local function getMaterialCost(part)
            if not part then
                return 3.2
            end
            local okM, mat = pcall(function()
                return part.Material
            end)
            if not okM or not mat then
                return 3.2
            end
            if SOFT_MATS[mat] then
                return SOFT_MATS[mat]
            end
            if MED_MATS[mat] then
                return MED_MATS[mat]
            end
            return 3.2
        end
        local function ensureSquares()
            if penGui and penFrame then
                return true
            end
            local lp = getLocalSafe()
            local pg = lp and (lp:FindFirstChildOfClass("PlayerGui") or lp:FindFirstChild("PlayerGui"))
            if not pg then
                pcall(function()
                    pg = game:GetService("CoreGui")
                end)
            end
            if not pg then
                return false
            end
            pcall(function()
                local old = pg:FindFirstChild("Mioclient_PenXhair")
                if old then
                    old:Destroy()
                end
            end)
            penGui = Instance.new("ScreenGui")
            penGui.Name = "Mioclient_PenXhair"
            penGui.ResetOnSpawn = false
            penGui.IgnoreGuiInset = true
            penGui.DisplayOrder = 45
            penGui.Parent = pg
            penFrame = Instance.new("Frame")
            penFrame.Visible = false
            penFrame.Active = false
            penFrame.AnchorPoint = Vector2.new(0.5, 0.5)
            penFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
            penFrame.Size = UDim2.new(0, 3, 0, 3)
            penFrame.BackgroundColor3 = COL_NO_PEN
            penFrame.BackgroundTransparency = 0
            penFrame.BorderSizePixel = 1
            penFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
            pcall(function()
                penFrame.BorderMode = Enum.BorderMode.Outline
            end)
            penFrame.Parent = penGui
            lastSz = - 1
            lastCanPen = nil
            return true
        end
        local function hideSquares()
            if penFrame and penFrame.Visible then
                penFrame.Visible = false
            end
        end
        function PenCrosshair.clear()
            hideSquares()
            canPen = false
            hasWall = false
        end
        function PenCrosshair.shutdown()
            if penGui then
                pcall(function()
                    penGui:Destroy()
                end)
            end
            penGui, penFrame = nil, nil
            lastSz, lastCanPen = - 1, nil
            canPen = false
            hasWall = false
        end
        local function getWeaponPenBudget()
            local wep = (type(weapon) == "table" and type(weapon.get_active) == "function") and safeCall(weapon.get_active) or nil
            if not wep and type(client) == "table" and type(client.get_weapon) == "function" then
                wep = safeCall(client.get_weapon)
            end
            if type(wep) ~= "table" then
                return 3.2
            end
            local nm = string.lower(tostring(wep.name or wep.id or ""))
            local tp = string.lower(tostring(wep["type"] or wep.category or ""))
            if wep.slot == 3 or wep.slot == 4 or tp:find("knife", 1, true) or tp:find("melee", 1, true) or tp:find("grenade", 1, true) or tp:find("utility", 1, true) or nm:find("knife", 1, true) or nm:find("smoke", 1, true) or nm:find("flash", 1, true) or nm:find("molotov", 1, true) then
                return 0
            end
            if nm:find("awp", 1, true) then
                return 4.6
            elseif nm:find("ssg", 1, true) or nm:find("scout", 1, true) or nm:find("scar", 1, true) or nm:find("g3sg", 1, true) then
                return 3.8
            elseif nm:find("deagle", 1, true) or nm:find("revolver", 1, true) or nm:find("r8", 1, true) then
                return 2.9
            elseif tp:find("rifle", 1, true) or nm:find("ak", 1, true) or nm:find("m4", 1, true) then
                return 2.5
            end
            return 1.6
        end
        local function isEnemyInstance(inst)
            if not inst then
                return false
            end
            local okP, plrs = pcall(function()
                return game:GetService("Players")
            end)
            if not okP or not plrs then
                return false
            end
            local lp = getLocalSafe()
            local cur = inst
            for _ = 1, 5 do
                if not cur then
                    break
                end
                local okG, plr = pcall(function()
                    return plrs:GetPlayerFromCharacter(cur)
                end)
                if okG and plr and plr ~= lp then
                    return true
                end
                cur = cur.Parent
            end
            return false
        end
        local function measurePartThickness(part, entryPos, dir)
            local okT, thick = pcall(function()
                local inc = RaycastParams.new()
                inc.FilterType = Enum.RaycastFilterType.Include
                inc.FilterDescendantsInstances = {
                    part
                }
                local backStart = entryPos + dir * 24
                local res = workspace:Raycast(backStart, - dir * 24.05, inc)
                if res and res.Position then
                    return (res.Position - entryPos).Magnitude
                end
                return 999
            end)
            if okT and finite(thick) and thick < 900 then
                return thick
            end
            local okSz, sz, cf = pcall(function()
                return part.Size, part.CFrame
            end)
            if okSz and typeof(sz) == "Vector3" and cf then
                local okLocal, lDir = pcall(function()
                    return cf:VectorToObjectSpace(dir)
                end)
                if okLocal and typeof(lDir) == "Vector3" then
                    local ax, ay, az = mAbs(lDir.X), mAbs(lDir.Y), mAbs(lDir.Z)
                    local tX = (ax > 0.05) and (sz.X / ax) or 999
                    local tY = (ay > 0.05) and (sz.Y / ay) or 999
                    local tZ = (az > 0.05) and (sz.Z / az) or 999
                    return mMin(tX, mMin(tY, tZ))
                end
            end
            return 999
        end
        local function evaluatePenetration()
            canPen = false
            hasWall = false
            local cam = workspace and workspace.CurrentCamera
            local okCf, cf = pcall(function()
                return cam and cam.CFrame
            end)
            if not (okCf and cf) then
                return
            end
            local budget = getWeaponPenBudget()
            if budget <= 0 then
                return
            end
            local eyePos = getEyePos() or cf.Position
            if typeof(eyePos) ~= "Vector3" then
                eyePos = cf.Position
            end
            local look = cf.LookVector
            local lp = getLocalSafe()
            if type(rage) == "table" and type(rage.get_damage) == "function" and type(entity) == "table" then
                local enemies = (type(entity.get_enemies) == "function" and safeCall(entity.get_enemies)) or (type(entity.get_players) == "function" and safeCall(entity.get_players, true)) or nil
                if type(enemies) == "table" then
                    local bestEnemy, bestDot = nil, 0.9985
                    for i = 1, # enemies do
                        local ep = enemies[i]
                        if ep and ep ~= lp then
                            local aliveE = (type(entity.is_alive) ~= "function") or (safeCall(entity.is_alive, ep) == true)
                            if aliveE then
                                local ePos = (type(entity.get_player_hitbox_position) == "function") and safeCall(entity.get_player_hitbox_position, ep, "chest") or nil
                                if typeof(ePos) == "Vector3" then
                                    local d = ePos - eyePos
                                    if d.Magnitude > 1 then
                                        local dot = look:Dot(d.Unit)
                                        if dot > bestDot then
                                            bestDot = dot
                                            bestEnemy = ep
                                        end
                                    end
                                end
                            end
                        end
                    end
                    if bestEnemy then
                        local okD, dmg, isWb = pcall(rage.get_damage, eyePos, bestEnemy, "chest")
                        if okD and finite(dmg) then
                            hasWall = (isWb == true)
                            canPen = (dmg >= 1)
                            return
                        end
                    end
                end
            end
            local function isLocalCharPart(inst)
                if not inst then
                    return false
                end
                if lp and lp.Character then
                    local okD, desc = pcall(function()
                        return inst:IsDescendantOf(lp.Character)
                    end)
                    if okD and desc == true then
                        return true
                    end
                end
                if cam then
                    local okC, descC = pcall(function()
                        return inst:IsDescendantOf(cam)
                    end)
                    if okC and descC == true then
                        return true
                    end
                end
                return false
            end
            local function raycastWorld(orig, vec)
                local okR, res, okFilt = pcall(function()
                    local rc = RaycastParams.new()
                    rc.FilterType = Enum.RaycastFilterType.Exclude
                    rc.IgnoreWater = true
                    pcall(function()
                        rc.RespectCanCollide = true
                    end)
                    local ignoreList = {}
                    if lp and lp.Character then
                        ignoreList[# ignoreList + 1] = lp.Character
                    end
                    ignoreList[# ignoreList + 1] = cam
                    local fOk = pcall(function()
                        rc.FilterDescendantsInstances = ignoreList
                    end)
                    return workspace:Raycast(orig, vec, rc), fOk
                end)
                if okR and res and res.Instance and res.Position then
                    return res, okFilt
                end
                return nil, okFilt
            end
            local hit, okFilt = raycastWorld(eyePos, look * 320)
            local skipTries = 0
            while hit and isLocalCharPart(hit.Instance) and skipTries < 4 do
                skipTries = skipTries + 1
                local advance = hit.Position + look * 0.55
                local rem = 320 - (advance - eyePos).Magnitude
                if rem <= 1 then
                    hit = nil;
                    break
                end
                hit = raycastWorld(advance, look * rem)
            end
            if not (hit and hit.Instance and hit.Position) or isLocalCharPart(hit.Instance) then
                return
            end
            local part = hit.Instance
            if isEnemyInstance(part) then
                hasWall = false
                canPen = true
                return
            end
            local okTerr, isTerr = pcall(function()
                return part:IsA("Terrain")
            end)
            if okTerr and isTerr then
                hasWall = true
                canPen = false
                return
            end
            hasWall = true
            local totalCost = 0
            local curPart = part
            local curEntry = hit.Position
            for layer = 1, 2 do
                local thick = measurePartThickness(curPart, curEntry, look)
                if thick >= 23 then
                    canPen = false
                    return
                end
                local cost = thick * getMaterialCost(curPart)
                totalCost = totalCost + cost
                if totalCost > budget then
                    canPen = false
                    return
                end
                if layer == 1 then
                    local nextOrigin = curEntry + look * (thick + 0.08)
                    local hit2 = raycastWorld(nextOrigin, look * 5.0)
                    if hit2 and hit2.Instance and hit2.Position and not isLocalCharPart(hit2.Instance) and not isEnemyInstance(hit2.Instance) then
                        local okT2, isT2 = pcall(function()
                            return hit2.Instance:IsA("Terrain")
                        end)
                        if okT2 and isT2 then
                            canPen = false
                            return
                        end
                        curPart = hit2.Instance
                        curEntry = hit2.Position
                    else
                        break
                    end
                end
            end
            canPen = (totalCost > 0.05 and totalCost <= budget)
        end
        function PenCrosshair.step(now)
            if not cfg.penXhair then
                hideSquares()
                return
            end
            if not ensureSquares() then
                return
            end
            if now >= nextCheckAt then
                nextCheckAt = now + 0.033
                evaluatePenetration()
            end
            if cfg.penXhairOnlyWall and not hasWall then
                hideSquares()
                return
            end
            local sz = mClamp(roundInt(cfg.penXhairSize or 3), 2, 8)
            if sz ~= lastSz then
                lastSz = sz
                penFrame.Size = UDim2.new(0, sz, 0, sz)
            end
            if canPen ~= lastCanPen then
                lastCanPen = canPen
                penFrame.BackgroundColor3 = canPen and COL_PEN or COL_NO_PEN
            end
            if not penFrame.Visible then
                penFrame.Visible = true
            end
        end
    end
    local KnifeDT = {}
    do
        local prevLmb = false
        local prevRmb = false
        local lastShiftAt = 0
        local function isHoldingKnife()
            local wep = (type(weapon) == "table" and type(weapon.get_active) == "function") and safeCall(weapon.get_active) or nil
            if not wep and type(client) == "table" and type(client.get_weapon) == "function" then
                wep = safeCall(client.get_weapon)
            end
            if type(wep) ~= "table" then
                return false
            end
            if wep.slot == 3 then
                return true
            end
            local nm = string.lower(tostring(wep.name or wep.id or ""))
            local tp = string.lower(tostring(wep["type"] or wep.category or ""))
            if tp:find("knife", 1, true) or tp:find("melee", 1, true) then
                return true
            end
            return nm:find("knife", 1, true) ~= nil or nm:find("bayonet", 1, true) ~= nil or nm:find("karambit", 1, true) ~= nil or nm:find("butterfly", 1, true) ~= nil or nm:find("m9", 1, true) ~= nil or nm:find("dagger", 1, true) ~= nil or nm:find("bowie", 1, true) ~= nil or nm:find("talon", 1, true) ~= nil or nm:find("stiletto", 1, true) ~= nil or nm:find("melee", 1, true) ~= nil
        end
        local function tryShift(now, tag)
            if not cfg.knifeDtEnabled then
                return false
            end
            if (now - lastShiftAt) < 0.22 then
                return false
            end
            if type(rage) ~= "table" then
                return false
            end
            local shiftFn = (type(rage.shift_ticks) == "function" and rage.shift_ticks) or (type(rage.force_shift) == "function" and rage.force_shift) or nil
            if not shiftFn then
                return false
            end
            if not isHoldingKnife() then
                return false
            end
            if type(rage.is_double_tap_shifting) == "function" and safeCall(rage.is_double_tap_shifting) == true then
                return false
            end
            local wantTicks = mClamp(roundInt(cfg.knifeDtTicks or 14), 12, 14)
            local charge = (type(rage.get_double_tap_charge) == "function" and safeCall(rage.get_double_tap_charge)) or (type(rage.get_dt_charge) == "function" and safeCall(rage.get_dt_charge)) or 0
            local charged = (type(rage.is_double_tap_charged) == "function" and safeCall(rage.is_double_tap_charged) == true) or (type(rage.is_dt_charged) == "function" and safeCall(rage.is_dt_charged) == true) or (finite(charge) and charge >= wantTicks)
            if not charged then
                return false
            end
            local okCall, shifted = pcall(shiftFn, wantTicks, true)
            local didShift = (okCall and shifted == true)
            if didShift then
                lastShiftAt = now
            end
            atLog(130, 220, 255, string.format("[mioclient KNIFE DT] %s | charge=%d | shift(%d, true) -> %s", tostring(tag or "trigger"), roundInt(tonumber(charge) or 0), wantTicks, tostring(didShift)))
            return didShift
        end
        function KnifeDT.onFire()
            if not cfg.knifeDtEnabled then
                return
            end
            local mode = cfg.knifeDtMode or "Both"
            if mode == "Click Only" then
                return
            end
            tryShift(nowSafe(), "knifebot")
        end
        function KnifeDT.step(now)
            if not cfg.knifeDtEnabled then
                prevLmb, prevRmb = false, false
                return
            end
            local mode = cfg.knifeDtMode or "Both"
            if mode == "Bot Only" then
                prevLmb, prevRmb = false, false
                return
            end
            if ZioBridge.isOpen() then
                prevLmb, prevRmb = false, false
                return
            end
            if type(input) == "table" and type(input.is_typing) == "function" and safeCall(input.is_typing) == true then
                prevLmb, prevRmb = false, false
                return
            end
            if not isRbxFocused() then
                prevLmb, prevRmb = false, false
                return
            end
            local lmb = (type(input) == "table" and type(input.is_mouse_down) == "function" and safeCall(input.is_mouse_down, 1) == true)
            local rmb = (type(input) == "table" and type(input.is_mouse_down) == "function" and safeCall(input.is_mouse_down, 2) == true)
            if not (type(input) == "table" and type(input.is_mouse_down) == "function") then
                local okU, uis = pcall(function()
                    return game:GetService("UserInputService")
                end)
                if okU and uis then
                    local okL, dL = pcall(function()
                        return uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
                    end)
                    local okR, dR = pcall(function()
                        return uis:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
                    end)
                    lmb = okL and dL == true
                    rmb = okR and dR == true
                end
            end
            local justL = lmb and not prevLmb
            local justR = rmb and not prevRmb
            prevLmb, prevRmb = lmb, rmb
            if justL or justR then
                tryShift(now, justL and "LMB" or "RMB")
            end
        end
    end
    do
        local owned = false
        local rollOwned = false
        local fpOwned = false
        local lagOwned = false
        local fakeVisOwned = false
        local epochTick = 0
        local lastTick = nil
        local lastStepAt = 0
        local activeState = "Global"
        local candState = nil
        local candCount = 0
        local antiBruteSide = false
        local lastShotTick = - 999
        local defUntilTick = 0
        local defCooldownTick = 0
        local lastHp = nil
        local randCacheStep = - 1
        local randCacheVal = 0
        local function safeAa(fn, a, b)
            if type(fn) == "function" then
                return pcall(fn, a, b)
            end
            return false
        end
        function AABuilder.release()
            if owned and type(aa) == "table" then
                if rollOwned then
                    safeAa(aa.override_extended_angles, nil)
                    safeAa(aa.override_extended_angles_enabled, nil)
                end
                if fpOwned then
                    safeAa(aa.override_fake_pitch, nil)
                    safeAa(aa.override_fake_pitch_angle, nil)
                end
                if lagOwned then
                    safeAa(aa.override_fake_lag, false)
                    safeAa(aa.override_fake_lag_limit, 0)
                end
                if fakeVisOwned then
                    safeAa(aa.override_show_fake, false)
                end
                safeAa(aa.reset)
            end
            owned, rollOwned, fpOwned, lagOwned, fakeVisOwned = false, false, false, false, false
            lastTick = nil
            defUntilTick = 0
            defCooldownTick = 0
            lastShotTick = - 999
        end
        function AABuilder.shutdown()
            AABuilder.release()
        end
        function AABuilder.onShot()
            if not cfg.aaEnabled then
                return
            end
            lastShotTick = getCurTick()
            if cfg.aaAntiBrute then
                antiBruteSide = not antiBruteSide
            end
        end
        function AABuilder.applyPreset(name)
            cfg.aaPreset = name
            cfg.aaEnabled = true
            lastTick = nil
            cfg.aaProfiles = buildDefaultAAProfiles()
            local g = cfg.aaProfiles["Global"]
            local stAir = cfg.aaProfiles["Air"]
            local stAirD = cfg.aaProfiles["Air + Duck"]
            local stCrouch = cfg.aaProfiles["Crouching"]
            local stMove = cfg.aaProfiles["Moving"]
            if name == "Mioclient Meta" then
                cfg.aaFreestand, cfg.aaAntiBrute, cfg.aaDefensive = true, true, true
                cfg.aaFakeLag, cfg.aaLagLimit, cfg.aaLagVar = true, 6, 15
                g.pitch, g.yawBase, g.yawOffset = "Down", "At Targets", 0
                g.yawJitter, g.jitterRange, g.jitterSpeed = "Center", 28, 2
                g.desyncMode, g.desyncLeft, g.desyncRight = "Jitter", 86, 86
                g.rollMode, g.rollAmount, g.fakePitch = "Follow Side", 85, "Down"
                stCrouch.enabled = true
                stCrouch.yawJitter, stCrouch.jitterRange, stCrouch.jitterSpeed = "Center", 18, 2
                stCrouch.desyncMode, stCrouch.desyncLeft, stCrouch.desyncRight = "Jitter", 86, 86
                stCrouch.rollMode, stCrouch.rollAmount, stCrouch.fakePitch = "Opposite Side", 100, "Down"
                stAir.enabled = true
                stAir.pitch, stAir.yawJitter, stAir.jitterRange, stAir.jitterSpeed = "Defensive", "3-Way", 42, 2
                stAir.desyncMode, stAir.desyncLeft, stAir.desyncRight = "Jitter", 86, 86
                stAir.rollMode, stAir.rollAmount, stAir.fakePitch = "Jitter", 90, "Jitter"
                stAirD.enabled = true
                stAirD.pitch, stAirD.yawJitter, stAirD.jitterRange, stAirD.jitterSpeed = "Defensive", "5-Way", 46, 2
                stAirD.desyncMode, stAirD.desyncLeft, stAirD.desyncRight = "Jitter", 86, 86
                stAirD.rollMode, stAirD.rollAmount, stAirD.fakePitch = "Jitter", 100, "Jitter"
            elseif name == "Jitter" or name == "Skeet Jitter" then
                cfg.aaFreestand, cfg.aaAntiBrute, cfg.aaDefensive = true, true, true
                cfg.aaFakeLag, cfg.aaLagLimit, cfg.aaLagVar = true, 5, 20
                g.pitch, g.yawBase, g.yawOffset = "Down", "At Targets", 0
                g.yawJitter, g.jitterRange, g.jitterSpeed = "3-Way", 38, 2
                g.desyncMode, g.desyncLeft, g.desyncRight = "Anti-Brute", 76, 76
                g.rollMode, g.rollAmount, g.fakePitch = "Jitter", 65, "Jitter"
                stMove.enabled = true
                stMove.yawJitter, stMove.jitterRange, stMove.jitterSpeed = "Center", 34, 2
                stMove.desyncMode, stMove.desyncLeft, stMove.desyncRight = "Jitter", 80, 80
                stMove.rollMode, stMove.rollAmount, stMove.fakePitch = "Follow Side", 70, "Down"
                stAir.enabled = true
                stAir.pitch, stAir.yawJitter, stAir.jitterRange, stAir.jitterSpeed = "Defensive", "5-Way", 48, 2
                stAir.rollMode, stAir.rollAmount, stAir.fakePitch = "Jitter", 85, "Jitter"
            elseif name == "Defensive Tank" then
                cfg.aaFreestand, cfg.aaAntiBrute, cfg.aaDefensive = true, true, true
                cfg.aaFakeLag, cfg.aaLagLimit, cfg.aaLagVar = true, 8, 25
                g.pitch, g.yawBase, g.yawOffset = "Defensive", "At Targets", 0
                g.yawJitter, g.jitterRange, g.jitterSpeed = "5-Way", 46, 2
                g.desyncMode, g.desyncLeft, g.desyncRight = "Anti-Brute", 86, 86
                g.rollMode, g.rollAmount, g.fakePitch = "Sway", 100, "Jitter"
                stAir.enabled = true
                stAir.pitch, stAir.yawJitter, stAir.jitterRange, stAir.jitterSpeed = "Defensive", "Random", 58, 2
                stAir.rollMode, stAir.rollAmount, stAir.fakePitch = "Jitter", 100, "Jitter"
            elseif name == "Roll Breaker" then
                cfg.aaFreestand, cfg.aaAntiBrute, cfg.aaDefensive = false, true, true
                cfg.aaFakeLag, cfg.aaLagLimit, cfg.aaLagVar = true, 6, 10
                g.pitch, g.yawBase, g.yawOffset = "Down", "At Targets", 0
                g.yawJitter, g.jitterRange, g.jitterSpeed = "Sway", 34, 3
                g.desyncMode, g.desyncLeft, g.desyncRight = "Jitter", 86, 86
                g.rollMode, g.rollAmount, g.fakePitch = "Opposite Side", 100, "Jitter"
                stCrouch.enabled = true
                stCrouch.yawJitter, stCrouch.jitterRange, stCrouch.jitterSpeed = "Center", 22, 2
                stCrouch.rollMode, stCrouch.rollAmount, stCrouch.fakePitch = "Opposite Side", 100, "Jitter"
            end
        end
        local function detectLocalState()
            local grounded = (type(movement) == "table" and type(movement.is_grounded) == "function") and safeCall(movement.is_grounded)
            if grounded == nil then
                grounded = true
            end
            local ducking = (type(movement) == "table" and type(movement.is_ducking) == "function") and (safeCall(movement.is_ducking) == true)
            local spd = (type(movement) == "table" and type(movement.get_speed) == "function") and safeCall(movement.get_speed) or 0
            if not finite(spd) then
                spd = 0
            end
            local mState = (type(movement) == "table" and type(movement.get_state) == "function") and tostring(safeCall(movement.get_state) or "") or ""
            local stLow = string.lower(mState)
            if stLow:find("jump", 1, true) or stLow:find("air", 1, true) or stLow:find("fall", 1, true) then
                grounded = false
            end
            if not grounded then
                return ducking and "Air + Duck" or "Air"
            end
            if ducking then
                return "Crouching"
            end
            if spd > 1.5 and spd <= 8.5 then
                return "Slowwalk"
            end
            if spd > 8.5 then
                return "Moving"
            end
            return "Standing"
        end
        local function computeJitterOffset(prof, elapsed)
            local mode = prof.yawJitter or "Off"
            local amp = mClamp(tonumber(prof.jitterRange) or 0, 0, 90)
            local spd = mClamp(roundInt(tonumber(prof.jitterSpeed) or 2), 1, 12)
            local step = mFloor(elapsed / spd)
            if mode == "Off" or amp == 0 then
                return 0
            elseif mode == "Center" then
                return (step % 2 == 0) and - amp or amp
            elseif mode == "Offset" then
                return (step % 2 == 0) and 0 or amp
            elseif mode == "3-Way" then
                local m = step % 3
                return (m == 0 and - amp) or (m == 1 and 0) or amp
            elseif mode == "5-Way" then
                local m = step % 5
                local lut = {
                    - amp,
                    - amp * 0.5,
                    0,
                    amp * 0.5,
                    amp
                }
                return lut[m + 1] or 0
            elseif mode == "Random" then
                if step ~= randCacheStep then
                    randCacheStep = step
                    randCacheVal = (mRandom() * 2 - 1) * amp
                end
                return randCacheVal
            elseif mode == "Sway" then
                return mSin(elapsed * (0.65 / spd)) * amp
            elseif mode == "Spin" then
                return normDeg((elapsed * (18 / spd)) % 360)
            end
            return 0
        end
        local function computeFreestandSide(eyePos, targetPos)
            if not (typeof(eyePos) == "Vector3" and typeof(targetPos) == "Vector3") then
                return nil
            end
            if type(trace) ~= "table" or type(trace.line) ~= "function" then
                return nil
            end
            local toE = targetPos - eyePos
            local flat = Vector3.new(toE.X, 0, toE.Z)
            if flat.Magnitude < 1 then
                return nil
            end
            local fwd = flat.Unit
            local right = Vector3.new(- fwd.Z, 0, fwd.X)
            local okL, fL = pcall(trace.line, eyePos - right * 1.9, targetPos)
            local okR, fR = pcall(trace.line, eyePos + right * 1.9, targetPos)
            if okL and okR and finite(fL) and finite(fR) then
                if fL < 0.35 and fR > 0.75 then
                    return true
                elseif fR < 0.35 and fL > 0.75 then
                    return false
                end
            end
            return nil
        end
        function AABuilder.stepTick(eyePos, closestPos, curTick)
            if not cfg.aaEnabled or type(aa) ~= "table" then
                if owned then
                    AABuilder.release()
                end
                return
            end
            local lp = getLocalSafe()
            local lpe = (type(entity) == "table" and type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            local aliveLocal = true
            if lpe and type(entity) == "table" and type(entity.is_alive) == "function" then
                local okA, a = pcall(entity.is_alive, lpe)
                if okA and a == false then
                    aliveLocal = false
                end
            end
            local inVoid = false
            if lp and lp.Character then
                local okV, y = pcall(function()
                    local r = lp.Character:FindFirstChild("HumanoidRootPart") or lp.Character:FindFirstChild("Head")
                    return r and r.Position.Y
                end)
                if okV and finite(y) and y < - 200 then
                    inVoid = true
                end
            end
            if not aliveLocal or inVoid then
                if owned then
                    AABuilder.release()
                end
                lastHp = nil
                return
            end
            if lpe and type(entity) == "table" and type(entity.get_player_health) == "function" then
                local hp = safeCall(entity.get_player_health, lpe)
                if finite(hp) then
                    if lastHp ~= nil and hp < lastHp and cfg.aaAntiBrute then
                        antiBruteSide = not antiBruteSide
                    end
                    lastHp = hp
                end
            end
            if not owned then
                owned = true
                epochTick = curTick
                safeAa(aa.reset)
            end
            if lastTick == curTick then
                return
            end
            if lastTick and curTick < lastTick then
                epochTick = curTick
                defUntilTick = 0
                defCooldownTick = 0
                lastShotTick = - 999
            end
            lastTick = curTick
            lastStepAt = nowSafe()
            local rawSt = detectLocalState()
            if rawSt == candState then
                candCount = candCount + 1
            else
                candState, candCount = rawSt, 1
            end
            if candCount >= 2 then
                activeState = rawSt
            end
            local profs = cfg.aaProfiles or buildDefaultAAProfiles()
            local stProf = profs[activeState]
            local prof = (type(stProf) == "table" and stProf.enabled) and stProf or profs["Global"]
            if type(prof) ~= "table" then
                prof = makeDefaultAAProfile(true)
            end
            local elapsed = mMax(0, curTick - epochTick)
            local effManual = nil
            if cfg.aaRespectManual and type(aa.is_manual) == "function" and type(aa.get_manual) == "function" then
                local okM, isM = pcall(aa.is_manual)
                if okM and isM then
                    local okD, mD = pcall(aa.get_manual)
                    if okD and (mD == "Left" or mD == "Right" or mD == "Back") then
                        effManual = mD
                    end
                end
            end
            local dtCharged = (type(rage) == "table") and ((type(rage.is_double_tap_charged) == "function" and safeCall(rage.is_double_tap_charged) == true) or (type(rage.is_dt_charged) == "function" and safeCall(rage.is_dt_charged) == true))
            local inAir = (activeState == "Air" or activeState == "Air + Duck")
            local recentShot = (curTick - lastShotTick) >= 0 and (curTick - lastShotTick) <= 2
            local wantDef = (prof.pitch == "Defensive") or (cfg.aaDefensive and (inAir or recentShot))
            if wantDef and curTick >= defCooldownTick then
                defUntilTick = curTick + 5
                defCooldownTick = curTick + 12
                local shotPending = (curTick - lastShotTick) >= 0 and (curTick - lastShotTick) <= 32
                if dtCharged and prof.pitch == "Defensive" and not shotPending and not isHoldingGrenade() and type(rage) == "table" and type(rage.shift_ticks) == "function" then
                    pcall(rage.shift_ticks, 14, false)
                end
            end
            local defActive = (curTick < defUntilTick)
            local pitchVal = - 89
            if prof.pitch == "Up" then
                pitchVal = 89
            elseif prof.pitch == "Zero" then
                pitchVal = 0
            elseif prof.pitch == "Jitter" then
                pitchVal = (elapsed % 4 < 2) and - 89 or 89
            elseif prof.pitch == "Defensive" then
                pitchVal = defActive and 89 or - 89
            else
                pitchVal = - 89
            end
            if defActive then
                pitchVal = ((curTick % 2 == 0) and 89 or - 89)
            end
            local baseYaw = 180
            local yawMode = "camera"
            if effManual == "Left" then
                baseYaw = 90
            elseif effManual == "Right" then
                baseYaw = - 90
            elseif effManual == "Back" then
                baseYaw = 180
            else
                if prof.yawBase == "Forward" then
                    baseYaw = 0
                elseif prof.yawBase == "At Targets" and typeof(eyePos) == "Vector3" and typeof(closestPos) == "Vector3" then
                    local cam = workspace and workspace.CurrentCamera
                    local okCf, cf = pcall(function()
                        return cam and cam.CFrame
                    end)
                    if okCf and cf then
                        local look = cf.LookVector
                        local camYaw = math.deg(math.atan2(- look.X, - look.Z))
                        local dx, dz = closestPos.X - eyePos.X, closestPos.Z - eyePos.Z
                        if (dx * dx + dz * dz) > 0.25 then
                            local targetYaw = math.deg(math.atan2(- dx, - dz))
                            baseYaw = normDeg((targetYaw - camYaw) + 180)
                        end
                    end
                end
            end
            local jitterOff = computeJitterOffset(prof, elapsed)
            local yawVal = normDeg(baseYaw + (tonumber(prof.yawOffset) or 0) + jitterOff)
            if defActive then
                yawVal = normDeg(yawVal + ((curTick % 2 == 0) and 68 or - 68))
            end
            local inv = false
            local dMode = prof.desyncMode or "Jitter"
            if dMode == "Right" then
                inv = true
            elseif dMode == "Left" then
                inv = false
            elseif dMode == "Anti-Brute" then
                inv = antiBruteSide
            elseif dMode == "Freestand" then
                local fs = cfg.aaFreestand and computeFreestandSide(eyePos, closestPos) or nil
                if fs ~= nil then
                    inv = fs
                else
                    inv = (mFloor(elapsed / mMax(1, roundInt(prof.jitterSpeed or 2))) % 2 == 1)
                end
            else
                local spd = mMax(1, roundInt(prof.jitterSpeed or 2))
                inv = (mFloor(elapsed / spd) % 2 == 1)
                if cfg.aaAntiBrute and antiBruteSide then
                    inv = not inv
                end
            end
            local dLeft = mClamp(roundInt(tonumber(prof.desyncLeft) or 86), 0, 86)
            local dRight = mClamp(roundInt(tonumber(prof.desyncRight) or 86), 0, 86)
            local rollVal = nil
            local rMode = prof.rollMode or "Off"
            local rAmp = mClamp(roundInt(tonumber(prof.rollAmount) or 0), 0, 100)
            if rMode ~= "Off" and rAmp > 0 then
                if rMode == "Follow Side" then
                    rollVal = inv and rAmp or - rAmp
                elseif rMode == "Opposite Side" then
                    rollVal = inv and - rAmp or rAmp
                elseif rMode == "Jitter" then
                    rollVal = ((elapsed % 2 == 0) and rAmp or - rAmp)
                elseif rMode == "Sway" then
                    rollVal = roundInt(mSin(elapsed * 0.35) * rAmp)
                end
            end
            if defActive then
                rollVal = (curTick % 2 == 0) and 100 or - 100
            end
            local fpVal, fpOff = nil, nil
            local fpMode = prof.fakePitch or "Off"
            if fpMode == "Down" then
                fpVal, fpOff = - 70, 14
            elseif fpMode == "Up" then
                fpVal, fpOff = 70, - 14
            elseif fpMode == "Jitter" then
                local fl = (elapsed % 4 < 2)
                fpVal, fpOff = fl and - 70 or 70, fl and 18 or - 18
            end
            if defActive then
                local fl = (curTick % 2 == 0)
                fpVal, fpOff = fl and 70 or - 70, fl and 20 or - 20
            end
            if defActive and not isHoldingGrenade() then
                safeAa(aa.unchoke)
            end
            safeAa(aa.override_yaw_modifier, "Disabled")
            safeAa(aa.override_yaw_offset, 0, false)
            safeAa(aa.override_pitch, pitchVal)
            safeAa(aa.override_yaw, yawVal, yawMode)
            safeAa(aa.override_body_yaw, true)
            safeAa(aa.override_inverter, inv)
            safeAa(aa.override_desync_limits, dLeft, dRight)
            if cfg.aaFakeLag and not defActive then
                safeAa(aa.override_fake_lag, true)
                safeAa(aa.override_fake_lag_limit, mClamp(roundInt(cfg.aaLagLimit or 6), 0, 14))
                safeAa(aa.override_fake_lag_variability, mClamp(roundInt(cfg.aaLagVar or 15), 0, 100))
                lagOwned = true
            elseif lagOwned then
                safeAa(aa.override_fake_lag, false)
                safeAa(aa.override_fake_lag_limit, 0)
                lagOwned = false
            end
            if rollVal ~= nil and type(aa.override_extended_angles) == "function" then
                safeAa(aa.override_extended_angles_enabled, true)
                safeAa(aa.override_extended_angles, mClamp(rollVal, - 100, 100))
                rollOwned = true
            elseif rollOwned then
                safeAa(aa.override_extended_angles, nil)
                safeAa(aa.override_extended_angles_enabled, nil)
                rollOwned = false
            end
            if fpVal ~= nil and type(aa.override_fake_pitch) == "function" then
                safeAa(aa.override_fake_pitch, fpVal)
                if fpOff ~= nil then
                    safeAa(aa.override_fake_pitch_angle, mClamp(fpOff, - 20, 20))
                end
                fpOwned = true
            elseif fpOwned then
                safeAa(aa.override_fake_pitch, nil)
                safeAa(aa.override_fake_pitch_angle, nil)
                fpOwned = false
            end
            if type(aa.override_show_fake) == "function" then
                if cfg.aaShowFake then
                    safeAa(aa.override_show_fake, true)
                    fakeVisOwned = true
                elseif fakeVisOwned then
                    safeAa(aa.override_show_fake, false)
                    fakeVisOwned = false
                end
            end
        end
        function AABuilder.getLastStepAt()
            return lastStepAt
        end
    end
    local TrashTalk = {}
    do
        local TT_BANKS = {
            ["Polite"] = {
                "nt",
                "try again",
                "almost",
                "gg",
            },
        }
        local lastSentAt = 0
        local lastIdx = 0
        local lastVictimKillAt = {}
        local function parseCustomList(source)
            local out = {}
            local raw = tostring(source or cfg.ttCustom or "")
            for part in string.gmatch(raw, "([^,;|\n]+)") do
                local s = trimStr(part)
                if # s > 0 then
                    out[# out + 1] = s
                end
            end
            if # out == 0 then
                out[1] = "sit"
            end
            return out
        end
        local function sendChatSafe(msg, channel)
            if type(msg) ~= "string" or # msg == 0 then
                return false
            end
            if channel ~= nil and type(chat) == "table" and type(chat.send) == "function" then
                local okS, sent = pcall(chat.send, msg, channel)
                if okS and sent ~= false then
                    return true
                end
            end
            if type(chat) == "table" and type(chat.say) == "function" then
                local ok = pcall(chat.say, msg)
                if ok then
                    return true
                end
            end
            if type(client) == "table" and type(client.say) == "function" then
                local ok = pcall(client.say, msg)
                if ok then
                    return true
                end
            end
            if type(TextChatService) == "table" and type(TextChatService.SendAsync) == "function" then
                local ok = pcall(function()
                    TextChatService:SendAsync(msg)
                end)
                if ok then
                    return true
                end
            end
            return false
        end
        function TrashTalk.onKill(victimSlot, victimName, isHead)
            if not cfg.ttEnabled then
                return
            end
            if cfg.ttHeadOnly and not isHead then
                return
            end
            local now = nowSafe()
            local cd = mClamp(tonumber(cfg.ttCooldown) or 2, 1, 15)
            if (now - lastSentAt) < cd then
                return
            end
            if victimSlot ~= nil then
                if lastVictimKillAt[victimSlot] and (now - lastVictimKillAt[victimSlot]) < 1.2 then
                    return
                end
                lastVictimKillAt[victimSlot] = now
            end
            local bank = (cfg.ttPreset == "Custom") and parseCustomList() or (TT_BANKS[cfg.ttPreset] or TT_BANKS["Polite"])
            if # bank == 0 then
                return
            end
            local idx = mRandom(1, # bank)
            if # bank > 1 and idx == lastIdx then
                idx = (idx % # bank) + 1
            end
            lastIdx = idx
            local phrase = bank[idx]
            local who = (type(victimName) == "string" and # victimName > 0) and victimName or "enemy"
            phrase = (phrase:gsub("{[vV][iI][cC][tT][iI][mM]}", function()
                return who
            end))
            if sendChatSafe(phrase) then
                lastSentAt = now
            end
        end
        function TrashTalk.resetRound()
            lastVictimKillAt = {}
        end
        local DS_BANKS = {
            Lag = {
                "ping diff",
                "w pingplay",
                "ur lower ping then me",
            },
        }
        local lastDeathAt = 0
        local lastDeathIdx = 0
        local deathEventSeen = false
        local awaitEcho, queuedMsg = nil, nil
        function TrashTalk.onDeath(fromEvent)
            if fromEvent then
                deathEventSeen = true
            end
            if not cfg.dsEnabled then
                return
            end
            local now = nowSafe()
            local cd = mClamp(tonumber(cfg.dsCooldown) or 3, 1, 15)
            if (now - lastDeathAt) < cd then
                return
            end
            local bank = (cfg.dsPreset == "Custom") and parseCustomList(cfg.dsCustom) or (DS_BANKS[cfg.dsPreset] or DS_BANKS.Lag)
            if # bank == 0 then
                return
            end
            local idx = mRandom(1, # bank)
            if # bank > 1 and idx == lastDeathIdx then
                idx = (idx % # bank) + 1
            end
            lastDeathIdx = idx
            local phrase = bank[idx]
            if sendChatSafe(phrase, "AllChat") then
                lastDeathAt = now
                if cfg.dsResend then
                    awaitEcho = {
                        text = phrase,
                        untilAt = now + 1.6
                    }
                end
            end
        end
        pcall(function()
            if type(chat) == "table" and type(chat.on_message) == "function" then
                chat.on_message(function(sender, text, isTeam, channelName)
                    if awaitEcho and tostring(text) == awaitEcho.text and string.lower(tostring(channelName or "")) ~= "deadchat" then
                        local lp = getLocalSafe()
                        local s = string.lower(tostring(sender or ""))
                        if lp and (s == string.lower(lp.Name) or s == string.lower(lp.DisplayName)) then
                            awaitEcho = nil
                        end
                    end
                end)
            end
        end)
        local wasAlive = true
        local fallbackAt = nil
        function TrashTalk.step(now)
            if not cfg.dsEnabled then
                awaitEcho, queuedMsg, fallbackAt = nil, nil, nil
                return
            end
            local lp = getLocalSafe()
            local lpe = (type(entity) == "table" and type(entity.get_local_player) == "function") and safeCall(entity.get_local_player) or lp
            local aliveNow = not (lpe ~= nil and type(entity) == "table" and safeCall(entity.is_alive, lpe) == false)
            if wasAlive and not aliveNow and not deathEventSeen then
                fallbackAt = now + 0.4
            end
            wasAlive = aliveNow
            if fallbackAt and now >= fallbackAt then
                fallbackAt = nil
                if not aliveNow and (now - lastDeathAt) > 1 then
                    TrashTalk.onDeath(false)
                end
            end
            if awaitEcho and now >= awaitEcho.untilAt then
                queuedMsg = awaitEcho.text
                awaitEcho = nil
            end
            if queuedMsg and aliveNow then
                local msg = queuedMsg
                queuedMsg = nil
                sendChatSafe(msg)
            end
        end
    end
    local NoSpreadGuard = {}
    do
        local refs = {}
        local saved = {}
        local ownOff = false
        local scans = 0
        local nextScanAt = 0
        local nextCheckAt = 0
        local function classify(key)
            local k = string.lower(tostring(key or ""))
            if k:find("mioclient", 1, true) or k:find("peek", 1, true) or k:find("strafe", 1, true) then
                return nil
            end
            if k:find("auto stop", 1, true) or k:find("autostop", 1, true) or k:find("auto-stop", 1, true) or k:find("auto_stop", 1, true) then
                return "stop"
            end
            if k:find("jump scout", 1, true) or k:find("jumpscout", 1, true) or k:find("jump-scout", 1, true) or k:find("jump_scout", 1, true) then
                return "scout"
            end
            return nil
        end
        local function readRef(h)
            if type(ui) ~= "table" or type(ui.get) ~= "function" then
                return nil
            end
            local ok, v = pcall(ui.get, h)
            if ok then
                return v
            end
            return nil
        end
        local function writeRef(h, v)
            if type(ui) ~= "table" or type(ui.set) ~= "function" then
                return false
            end
            return (pcall(ui.set, h, v))
        end
        local function isEnabledValue(v)
            if type(v) == "boolean" then
                return v
            end
            if type(v) == "table" then
                return next(v) ~= nil
            end
            if type(v) == "string" then
                local s = string.lower(v)
                return s ~= "" and s ~= "off" and s ~= "disabled" and s ~= "none"
            end
            return false
        end
        local function offValueFor(v)
            if type(v) == "boolean" then
                return false
            end
            if type(v) == "table" then
                return {}
            end
            return "Off"
        end
        local function scan()
            refs = {}
            if type(ui) ~= "table" or type(ui.list) ~= "function" then
                return
            end
            local listed = safeCall(ui.list)
            if type(listed) ~= "table" then
                return
            end
            local seen = {}
            local function consider(key, el)
                local group = classify(key)
                if not group then
                    return
                end
                local handle = el
                if type(ui.reference) == "function" then
                    local clean = trimStr((tostring(key):gsub("%s*%[[^%]]+%]%s*$", "")))
                    local okR, r1 = pcall(ui.reference, clean)
                    if okR and r1 ~= nil then
                        handle = r1
                    end
                end
                if handle ~= nil and not seen[handle] and readRef(handle) ~= nil then
                    seen[handle] = true
                    refs[# refs + 1] = {
                        handle = handle,
                        key = tostring(key),
                        group = group
                    }
                    print("[mioclient nospread] " .. group .. " control: " .. tostring(key))
                end
            end
            if type(listed.flags) == "table" then
                for k, el in pairs(listed.flags) do
                    consider(k, el)
                end
            end
            if type(listed.paths) == "table" then
                for k, el in pairs(listed.paths) do
                    consider(k, el)
                end
            end
            if # refs == 0 then
                for i = 1, # listed do
                    if type(listed[i]) == "string" then
                        consider(listed[i], nil)
                    end
                end
            end
        end
        local function restoreRef(r)
            local s = saved[r.handle]
            if s ~= nil then
                if not isEnabledValue(readRef(r.handle)) then
                    writeRef(r.handle, s.value)
                end
                saved[r.handle] = nil
            end
        end
        local function restoreOwn()
            if ownOff then
                if cfg.jsEnabled == false then
                    cfg.jsEnabled = true
                    if NoSpreadGuard.refreshUi then
                        pcall(NoSpreadGuard.refreshUi)
                    end
                end
                ownOff = false
            end
        end
        function NoSpreadGuard.step(now)
            if now < nextCheckAt then
                return
            end
            nextCheckAt = now + 0.4
            local srv = (type(client) == "table") and safeCall(client.get_server_info) or nil
            local noSpread = type(srv) == "table" and srv.nospread == true
            local managed = cfg.nsEnabled == true
            if noSpread and managed and cfg.nsJumpscout then
                if not ownOff and cfg.jsEnabled then
                    cfg.jsEnabled = false
                    Jumpscout.clear()
                    ownOff = true
                    if NoSpreadGuard.refreshUi then
                        pcall(NoSpreadGuard.refreshUi)
                    end
                    print("[mioclient nospread] jumpscout disabled (nospread on)")
                end
            else
                restoreOwn()
            end
            if ((managed and (cfg.nsAutoStop or cfg.nsJumpscout)) or next(saved) ~= nil) and # refs == 0 and now >= nextScanAt and scans < 40 then
                scans = scans + 1
                nextScanAt = now + (scans < 6 and 2 or 15)
                scan()
            end
            for i = 1, # refs do
                local r = refs[i]
                local want = managed and ((r.group == "stop" and cfg.nsAutoStop) or (r.group == "scout" and cfg.nsJumpscout))
                if noSpread and want then
                    if saved[r.handle] == nil then
                        local cur = readRef(r.handle)
                        if isEnabledValue(cur) and writeRef(r.handle, offValueFor(cur)) then
                            saved[r.handle] = {
                                value = cur
                            }
                            print("[mioclient nospread] disabled " .. r.key)
                        end
                    end
                elseif saved[r.handle] ~= nil then
                    restoreRef(r)
                    print("[mioclient nospread] restored " .. r.key)
                end
            end
        end
        function NoSpreadGuard.shutdown()
            for i = 1, # refs do
                restoreRef(refs[i])
            end
            restoreOwn()
        end
    end
    local DEBUG_ANGLES = {
        0,
        58,
        - 58,
        86,
        - 86,
        35,
        - 35
    }
    local ADAPT_CANDS = {
        0,
        0,
        0,
        0,
        0,
        0
    }
    local BODY_HITBOXES = {
        "chest",
        "pelvis"
    }
    local records = {}
    local activeShots = {}
    local shotOrder = {}
    local lastCombatActive = false
    local HsResolver = {}
    do
        local STEP = 4
        local WINDOW = 14
        local ETA = 0.55
        local N_EXP = 10
        local INIT_LW = {0.45, - 0.7, 0.0, 0.2, 0.0, - 0.25, 0.8, - 0.35, - 0.45, - 0.45}
        local SIGMA = {12, 12, 16, 16, 16, 18, 8, 10, 12, 14}
        local FLOOR = 0.035
        local PRIOR = 0.22
        local DENY_TTL = 160
        local function hitWeight(hitbox)
            local s = string.lower(tostring(hitbox or "head"))
            if s == "0" or s:find("head", 1, true) then
                return 1.0
            end
            if s:find("chest", 1, true) or s:find("pelvis", 1, true) or s:find("body", 1, true) or s:find("stomach", 1, true) then
                return 0.3
            end
            if s:find("arm", 1, true) or s:find("leg", 1, true) or s:find("hand", 1, true) or s:find("foot", 1, true) then
                return 0
            end
            return 0.25
        end
        local function sgn(v)
            if v > 0 then
                return 1
            elseif v < 0 then
                return - 1
            end
            return 0
        end
        local function getModel(rec, key)
            local hs = rec.hs
            if not hs then
                hs = {
                    m = {},
                    last = nil
                }
                rec.hs = hs
            end
            local m = hs.m[key]
            if not m then
                m = {
                    lw = {},
                    mem = nil,
                    flipOff = nil,
                    deny = {},
                    par = {
                        [2] = {0, 0},
                        [3] = {0, 0, 0},
                        [4] = {0, 0, 0, 0},
                    },
                    yc = 0,
                    ycn = 0,
                    hits = 0,
                    shots = 0,
                }
                for i = 1, N_EXP do
                    m.lw[i] = INIT_LW[i]
                end
                hs.m[key] = m
            end
            return m
        end
        local function parityPredict(m, tick)
            local bestSide, bestScore = 0, 0.45
            for modulus = 2, 4 do
                local v = m.par[modulus][(tick % modulus) + 1]
                if mAbs(v) > bestScore then
                    bestScore = mAbs(v)
                    bestSide = sgn(v)
                end
            end
            return bestSide
        end
        function HsResolver.solve(rec, bucket, curTick, yawDelta, rawDesync, torsoOff, speed, dynMax, maxDesync, freeSide, peekSide, rSide, inDefensive)
            local m = getModel(rec, bucket)
            local limit = mClamp(dynMax, 24, maxDesync)
            local class = "STAT"
            if inDefensive then
                class = "DEF"
            elseif (rec.switchEma or 0) > 0.35 then
                class = "JIT"
            elseif speed > 4 then
                class = "MOV"
            end
            local props = {}
            local function lim(v)
                return mClamp(v, - limit, limit)
            end
            if not inDefensive and mAbs(rawDesync) > 6 then
                props[1] = lim(rawDesync)
                props[2] = lim(- rawDesync)
            end
            if mAbs(torsoOff) > 8 then
                props[3] = lim(torsoOff * 0.65)
            end
            if freeSide ~= 0 then
                props[4] = freeSide * limit * 0.95
            end
            if peekSide ~= 0 and speed > 3 then
                props[5] = peekSide * limit * 0.9
            end
            if rSide ~= 0 then
                props[6] = rSide * limit * 0.9
            end
            if m.mem then
                props[7] = lim(m.mem.off)
            end
            if m.flipOff then
                props[8] = lim(- m.flipOff)
            end
            local pSide = parityPredict(m, mFloor(curTick))
            if pSide ~= 0 then
                props[9] = pSide * limit * 0.92
            end
            if mAbs(yawDelta) > 14 and m.ycn >= 3 and mAbs(m.yc) >= 0.4 then
                props[10] = sgn(yawDelta) * sgn(m.yc) * limit * 0.9
            end
            local boost = {}
            if class == "JIT" then
                boost[9], boost[10], boost[1], boost[2] = 1.6, 1.6, 0.8, 0.8
            elseif class == "STAT" then
                boost[7] = 1.4
            end
            local maxLw = - 1e9
            for e = 1, N_EXP do
                if props[e] ~= nil then
                    local l = m.lw[e] + math.log(boost[e] or 1)
                    if l > maxLw then
                        maxLw = l
                    end
                end
            end
            local wE, sumW = {}, 0
            for e = 1, N_EXP do
                if props[e] ~= nil then
                    local w = math.exp(mClamp(m.lw[e] + math.log(boost[e] or 1) - maxLw, - 12, 0))
                    wE[e] = w
                    sumW = sumW + w
                end
            end
            local n = mFloor(limit / STEP)
            local cnt = 2 * n + 1
            local sigMul = (class == "JIT") and 1.25 or ((class == "STAT") and 0.85 or 1)
            local baseMass = mMax(sumW, 1)
            local f = {}
            local total = 0
            for i = 1, cnt do
                local g = (i - n - 1) * STEP
                local v = FLOOR * baseMass
                local dp1, dp2 = g - 0.95 * limit, g + 0.95 * limit
                v = v + PRIOR * baseMass * (math.exp(- dp1 * dp1 / (2 * 20 * 20)) + math.exp(- dp2 * dp2 / (2 * 20 * 20)))
                for e = 1, N_EXP do
                    local p = props[e]
                    if p ~= nil then
                        local d = g - p
                        local s = SIGMA[e] * sigMul
                        v = v + wE[e] * math.exp(- d * d / (2 * s * s))
                    end
                end
                for k = # m.deny, 1, - 1 do
                    local dn = m.deny[k]
                    local age = curTick - dn.tick
                    if age < 0 or age >= DENY_TTL then
                        table.remove(m.deny, k)
                    else
                        local dd = g - dn.off
                        v = v * (1 - 0.85 * (1 - age / DENY_TTL) * math.exp(- dd * dd / (2 * 11 * 11)))
                    end
                end
                f[i] = v
                total = total + v
            end
            local win = mFloor(WINDOW / STEP)
            local bestI, bestU = n + 1, - 1
            for i = 1, cnt do
                local u = 0
                for j = mMax(1, i - win), mMin(cnt, i + win) do
                    u = u + f[j]
                end
                u = u - 1e-6 * mAbs(i - n - 1)
                if u > bestU then
                    bestU = u
                    bestI = i
                end
            end
            local num, den = 0, 0
            for j = mMax(1, bestI - win), mMin(cnt, bestI + win) do
                local g = (j - n - 1) * STEP
                num = num + g * f[j]
                den = den + f[j]
            end
            local off = den > 0 and (num / den) or 0
            off = roundInt(mClamp(off, - limit, limit))
            local conf = mClamp(bestU / mMax(total, 1e-6), 0, 1)
            if class == "DEF" then
                conf = conf * 0.6
            end
            rec.hsConf = conf
            rec.hsClass = class
            rec.hs.last = {
                props = props,
                key = bucket,
                tick = curTick,
                yd = yawDelta,
            }
            return off, string.format("HS:%s/%d%%", class, roundInt(conf * 100))
        end
        function HsResolver.onHit(rec, snap, bucket, usedOff, hitbox)
            local hs = rec and rec.hs
            snap = snap or (hs and hs.last)
            if not snap then
                return
            end
            local w = hitWeight(hitbox)
            if w <= 0 then
                return
            end
            local m = getModel(rec, snap.key or bucket or "STAND")
            for e = 1, N_EXP do
                local p = snap.props[e]
                if p ~= nil then
                    local err = mAbs(p - usedOff)
                    local d = (err <= 16 and 1) or (err > 40 and - 0.35) or - 0.1
                    m.lw[e] = mClamp(m.lw[e] + ETA * w * d, - 3, 3)
                end
            end
            m.mem = {
                off = usedOff,
                tick = snap.tick
            }
            m.flipOff = usedOff
            m.hits = m.hits + 1
            m.shots = m.shots + 1
            for k = # m.deny, 1, - 1 do
                if mAbs(m.deny[k].off - usedOff) <= 14 then
                    table.remove(m.deny, k)
                end
            end
            local side = (mAbs(usedOff) > 10) and sgn(usedOff) or 0
            if side ~= 0 then
                local tk = mFloor(snap.tick)
                for modulus = 2, 4 do
                    local idx = (tk % modulus) + 1
                    m.par[modulus][idx] = mClamp(m.par[modulus][idx] * 0.8 + side * 0.2, - 1, 1)
                end
                if mAbs(snap.yd or 0) > 14 then
                    local s = sgn(snap.yd) * side
                    m.yc = (m.yc * m.ycn + s) / (m.ycn + 1)
                    m.ycn = mMin(m.ycn + 1, 12)
                end
            end
        end
        function HsResolver.onMiss(rec, snap, bucket, usedOff, isResolver)
            local hs = rec and rec.hs
            snap = snap or (hs and hs.last)
            if not snap then
                return
            end
            local sev = isResolver and 1 or 0.4
            local m = getModel(rec, snap.key or bucket or "STAND")
            m.shots = m.shots + 1
            for e = 1, N_EXP do
                local p = snap.props[e]
                if p ~= nil then
                    local err = mAbs(p - usedOff)
                    if err <= 14 then
                        m.lw[e] = mClamp(m.lw[e] - ETA * 0.9 * sev, - 3, 3)
                    elseif err > 30 then
                        m.lw[e] = mClamp(m.lw[e] + ETA * 0.12 * sev, - 3, 3)
                    end
                end
            end
            m.deny[# m.deny + 1] = {
                off = usedOff,
                tick = snap.tick
            }
            if # m.deny > 5 then
                table.remove(m.deny, 1)
            end
            if m.mem and mAbs(m.mem.off - usedOff) <= 14 then
                m.mem = nil
            end
            if m.flipOff and mAbs(- m.flipOff - usedOff) <= 14 then
                m.flipOff = nil
            end
            local side = (mAbs(usedOff) > 10) and sgn(usedOff) or 0
            if side ~= 0 then
                local tk = mFloor(snap.tick)
                for modulus = 2, 4 do
                    local idx = (tk % modulus) + 1
                    m.par[modulus][idx] = mClamp(m.par[modulus][idx] * 0.9 - side * 0.18 * sev, - 1, 1)
                end
            end
        end
        function HsResolver.decayRound(rec)
            local hs = rec and rec.hs
            if not hs then
                return
            end
            for _, m in pairs(hs.m) do
                for e = 1, N_EXP do
                    m.lw[e] = m.lw[e] * 0.7
                end
                m.deny = {}
                for modulus = 2, 4 do
                    for i = 1, modulus do
                        m.par[modulus][i] = m.par[modulus][i] * 0.6
                    end
                end
            end
        end
    end
    local NeuralResolver = {}
    do
        local DS_BINS = {
            - 86,
            - 75,
            - 64,
            - 56,
            - 46,
            - 35,
            - 24,
            - 12,
            0,
            12,
            24,
            35,
            46,
            56,
            64,
            75,
            86
        }
        local N_BINS = # DS_BINS
        local LN_N = math.log(N_BINS)
        local HIST_LEN = 32
        local KERNEL, NEAR_LO, NEAR_HI = {}, {}, {}
        for i = 1, N_BINS do
            KERNEL[i] = {}
            for k = 1, N_BINS do
                local d = DS_BINS[i] - DS_BINS[k]
                KERNEL[i][k] = math.exp(- (d * d) / (2 * 16 * 16))
                if mAbs(d) <= 48 then
                    NEAR_LO[i] = NEAR_LO[i] or k
                    NEAR_HI[i] = k
                end
            end
        end
        local function hitWeight(hitbox)
            local s = string.lower(tostring(hitbox or "head"))
            if s == "0" or s:find("head", 1, true) then
                return 1.0
            end
            if s:find("arm", 1, true) or s:find("leg", 1, true) or s:find("hand", 1, true) or s:find("foot", 1, true) then
                return 0
            end
            return 0.25
        end
        local function getBucketModel(rec, bucket)
            if not rec.dsMem then
                rec.dsMem = {}
            end
            local m = rec.dsMem[bucket]
            if not m then
                local lp = {}
                for i = 1, N_BINS do
                    local a = mAbs(DS_BINS[i])
                    if a >= 46 and a <= 86 then
                        lp[i] = 0.25
                    elseif a == 0 then
                        lp[i] = 0.10
                    else
                        lp[i] = 0.0
                    end
                end
                m = {
                    logP = lp,
                    stayCnt = 2.0,
                    flipCnt = 1.0,
                    lastSide = 0,
                    lastDecayTick = 0,
                }
                rec.dsMem[bucket] = m
            end
            return m
        end
        local function pushYawDelta(rec, yd)
            if not rec.dsYawHist then
                rec.dsYawHist = {}
                rec.dsYawIdx = 0
                rec.dsYawCount = 0
            end
            rec.dsYawIdx = (rec.dsYawIdx % HIST_LEN) + 1
            rec.dsYawHist[rec.dsYawIdx] = yd
            if rec.dsYawCount < HIST_LEN then
                rec.dsYawCount = rec.dsYawCount + 1
            end
        end
        local function detectPeriodicity(rec)
            local cnt = rec.dsYawCount or 0
            if cnt < 10 then
                return 0, 0, 0
            end
            local hist = rec.dsYawHist
            local head = rec.dsYawIdx
            local seq = {}
            local energy = 0
            for i = 1, cnt do
                local idx = ((head - cnt + i - 1) % HIST_LEN) + 1
                local v = hist[idx] or 0
                seq[i] = v
                energy = energy + v * v
            end
            if energy < 1600 then
                return 0, 0, 0
            end
            local bestLag, bestCorr = 0, 0.58
            for lag = 2, 6 do
                if cnt > lag + 4 then
                    local dot, nA, nB = 0, 0, 0
                    for i = lag + 1, cnt do
                        local a, b = seq[i], seq[i - lag]
                        dot = dot + a * b
                        nA = nA + a * a
                        nB = nB + b * b
                    end
                    local denom = mSqrt(nA * nB)
                    if denom > 1e-3 then
                        local corr = dot / denom
                        if corr > bestCorr then
                            bestCorr = corr
                            bestLag = lag
                        end
                    end
                end
            end
            if bestLag == 0 then
                return 0, 0, 0
            end
            local predNextDelta = seq[cnt - bestLag + 1] or 0
            return bestLag, bestCorr, predNextDelta
        end
        function NeuralResolver.onHit(rec, bucket, usedOff, hitbox)
            if not rec then
                return
            end
            local w = hitWeight(hitbox)
            if w <= 0 then
                return
            end
            local m = getBucketModel(rec, bucket or "STAND")
            m.cacheTick = nil
            local inv2s2 = 1 / (2 * 14 * 14)
            for i = 1, N_BINS do
                local d = DS_BINS[i] - usedOff
                m.logP[i] = mClamp(m.logP[i] + 2.6 * w * math.exp(- d * d * inv2s2), - 8, 8)
            end
            local side = (usedOff > 8 and 1) or (usedOff < - 8 and - 1) or 0
            if side ~= 0 and w >= 1 then
                if m.lastSide ~= 0 then
                    if side ~= m.lastSide then
                        m.flipCnt = mMin(20, m.flipCnt + 1.2)
                    else
                        m.stayCnt = mMin(20, m.stayCnt + 1.0)
                    end
                end
                m.lastSide = side
            end
        end
        function NeuralResolver.onShared(rec, bucket, off)
            local m = getBucketModel(rec, bucket)
            m.cacheTick = nil
            local inv2s2 = 1 / (2 * 14 * 14)
            for i = 1, N_BINS do
                local d = DS_BINS[i] - off
                m.logP[i] = mClamp(m.logP[i] + 1.3 * math.exp(- d * d * inv2s2), - 8, 8)
            end
        end
        function NeuralResolver.onMiss(rec, bucket, usedOff)
            if not rec then
                return
            end
            local m = getBucketModel(rec, bucket or "STAND")
            m.cacheTick = nil
            local inv2s2 = 1 / (2 * 22 * 22)
            for i = 1, N_BINS do
                local d = DS_BINS[i] - usedOff
                local notch = 2.5 * math.exp(- d * d * inv2s2)
                local oppLift = ((DS_BINS[i] * usedOff) < 0 and mAbs(DS_BINS[i]) >= 35) and 0.35 or 0
                m.logP[i] = mClamp(m.logP[i] - notch + oppLift, - 8, 8)
            end
        end
        function NeuralResolver.decayRound(rec)
            if not rec or not rec.dsMem then
                return
            end
            for _, m in pairs(rec.dsMem) do
                for i = 1, N_BINS do
                    m.logP[i] = m.logP[i] * 0.65
                end
                m.stayCnt = 1.5 + (m.stayCnt - 1.5) * 0.6
                m.flipCnt = 1.0 + (m.flipCnt - 1.0) * 0.6
            end
        end
        function NeuralResolver.solve(rec, bucket, curTick, yawDelta, rawDesync, torsoOff, speed, dynMax, maxDesync, freeSide, peekSide, rSide, inDefensive)
            pushYawDelta(rec, yawDelta)
            local perAge = curTick - (rec.perTick or - 1000)
            if perAge < 0 or perAge >= 8 or rec.dsYawCount < 12 then
                rec.period = detectPeriodicity(rec)
                rec.perTick = curTick
            end
            local period = rec.period
            local key = bucket
            if period > 0 and mAbs(yawDelta) > 14 and not inDefensive then
                key = bucket .. (yawDelta > 0 and "+" or "-")
                local base = getBucketModel(rec, bucket)
                if not rec.dsMem[key] then
                    local seeded = getBucketModel(rec, key)
                    for i = 1, N_BINS do
                        seeded.logP[i] = base.logP[i]
                    end
                end
            end
            rec.nKey = key
            local m = getBucketModel(rec, key)
            if (curTick < (m.lastDecayTick or 0)) or (curTick - (m.lastDecayTick or 0)) >= 32 then
                m.lastDecayTick = curTick
                for i = 1, N_BINS do
                    m.logP[i] = m.logP[i] * 0.98
                end
            end
            local age = curTick - (m.cacheTick or - 1000)
            local ttl = (rec.dsYawCount > 1) and 8 or 48
            if age >= 0 and age < ttl and m.cacheDef == inDefensive then
                return m.cacheDeg, m.cacheTag
            end
            local pFlip = m.flipCnt / mMax(0.1, m.stayCnt + m.flipCnt)
            local liveLogP = {}
            local maxLog = - 1e9
            local effLimit = mClamp(dynMax, 24, maxDesync)
            for i = 1, N_BINS do
                local ang = DS_BINS[i]
                local lp = m.logP[i]
                if mAbs(ang) > effLimit + 6 then
                    lp = lp - (mAbs(ang) - effLimit) * 0.085
                end
                if freeSide ~= 0 and pFlip < 0.62 then
                    if (ang * freeSide) > 0 and mAbs(ang) >= 30 then
                        lp = lp + 0.55
                    elseif (ang * freeSide) < 0 then
                        lp = lp - 0.25
                    end
                end
                if peekSide ~= 0 and speed > 3.0 then
                    if (ang * peekSide) > 0 and mAbs(ang) >= 24 then
                        lp = lp + 0.42
                    end
                end
                if pFlip >= 0.60 and m.lastSide ~= 0 then
                    local wantSide = - m.lastSide
                    if (ang * wantSide) > 0 and mAbs(ang) >= 35 then
                        lp = lp + 0.72 * pFlip
                    end
                end
                if mAbs(rawDesync) > 8 and not inDefensive then
                    local dR = ang - mClamp(rawDesync, - effLimit, effLimit)
                    lp = lp + 0.45 * math.exp(- (dR * dR) / (2 * 22 * 22))
                end
                if mAbs(torsoOff) > 8 and period > 0 then
                    local dT = ang - mClamp(torsoOff * 0.65, - effLimit, effLimit)
                    lp = lp + 0.35 * math.exp(- (dT * dT) / (2 * 24 * 24))
                end
                if rSide ~= 0 and (ang * rSide) > 0 then
                    lp = lp + 0.22
                end
                if inDefensive then
                    lp = lp - (mAbs(ang) / 86) * 0.65
                end
                liveLogP[i] = lp
                if lp > maxLog then
                    maxLog = lp
                end
            end
            local P = {}
            local sumP = 0
            for i = 1, N_BINS do
                local w = math.exp(mClamp(liveLogP[i] - maxLog, - 20, 0))
                P[i] = w
                sumP = sumP + w
            end
            if sumP <= 1e-9 then
                sumP = 1
            end
            local entropy = 0
            for i = 1, N_BINS do
                local pi = P[i] / sumP
                P[i] = pi
                if pi > 1e-6 then
                    entropy = entropy - pi * math.log(pi)
                end
            end
            local confPct = roundInt(mClamp((1 - entropy / LN_N) * 100, 0, 99))
            local bestIdx, bestUtil = 9, - 1
            local utils = {}
            for i = 1, N_BINS do
                local row = KERNEL[i]
                local u = 0
                for k = NEAR_LO[i], NEAR_HI[i] do
                    u = u + P[k] * row[k]
                end
                utils[i] = u
                if u > bestUtil then
                    bestUtil = u
                    bestIdx = i
                end
            end
            local chosenDeg = DS_BINS[bestIdx]
            if bestIdx > 1 and bestIdx < N_BINS then
                local uL, uC, uR = utils[bestIdx - 1], utils[bestIdx], utils[bestIdx + 1]
                local denom = (uL - 2 * uC + uR)
                if mAbs(denom) > 1e-5 then
                    local shift = mClamp(0.5 * (uL - uR) / denom, - 0.5, 0.5)
                    local stepDeg = (shift >= 0) and (DS_BINS[bestIdx + 1] - chosenDeg) or (chosenDeg - DS_BINS[bestIdx - 1])
                    chosenDeg = chosenDeg + shift * stepDeg
                end
            end
            chosenDeg = roundInt(mClamp(chosenDeg, - maxDesync, maxDesync))
            local modeTag
            if inDefensive then
                modeTag = "NEU:DEF/" .. tostring(confPct) .. "%"
            elseif period > 0 then
                modeTag = "NEU:P" .. tostring(period) .. "/" .. tostring(confPct) .. "%"
            elseif pFlip >= 0.60 then
                modeTag = "NEU:FLIP/" .. tostring(confPct) .. "%"
            else
                modeTag = "NEU:BAYES/" .. tostring(confPct) .. "%"
            end
            m.cacheTick, m.cacheDef, m.cacheDeg, m.cacheTag = curTick, inDefensive, chosenDeg, modeTag
            return chosenDeg, modeTag
        end
    end
    local function getMoveBucket(info, anim)
        if info.is_in_air or info.state == "Jumping" then
            return "AIR"
        end
        if info.is_crouching or info.state == "Duck" or (anim and finite(anim.duck_amount) and anim.duck_amount > 0.5) then
            return "DUCK"
        end
        local sp = finite(info.speed) and info.speed or 0
        local fSp = (anim and finite(anim.feet_speed_forwards_or_sideways)) and anim.feet_speed_forwards_or_sideways or 0
        if sp > 2.2 or fSp > 0.25 or info.state == "Run" then
            return "MOVE"
        end
        return "STAND"
    end
    local function getRec(slot)
        local r = records[slot]
        if not r then
            r = {
                lastYaw = nil,
                lastPitch = nil,
                jitterEma = 0,
                switchEma = 0,
                prevYawDelta = 0,
                defensiveUntilTick = 0,
                freeSide = 0,
                nextTraceTick = 0,
                lockedSide = 0,
                lockedOffset = 0,
                lockConf = 0,
                lastMissSide = 0,
                lastBucket = "STAND",
                mem = {},
                misses = 0,
                unkHeadMisses = 0,
                hits = 0,
                debugIdx = 1,
                offset = 0,
                baim = false,
                safe = false,
                tag = "INIT",
                pForceYaw = nil,
                pOffset = nil,
                pForcePitch = nil,
                pPitchVal = nil,
                pBaim = nil,
                pSafe = nil,
                pBodyOnly = false,
            }
            records[slot] = r
        end
        return r
    end
    local function clearPlistCache(enemy, rec)
        if not rec then
            return
        end
        if rec.pForceYaw ~= nil or rec.pForcePitch ~= nil or rec.pBaim ~= nil or rec.pSafe ~= nil or rec.pBodyOnly then
            rec.pForceYaw = nil
            rec.pOffset = nil
            rec.pForcePitch = nil
            rec.pPitchVal = nil
            rec.pBaim = nil
            rec.pSafe = nil
            rec.pBodyOnly = false
            if type(plist) == "table" and type(plist.reset) == "function" then
                pcall(plist.reset, enemy)
            end
        end
    end
    local function applyPlistDirty(enemy, rec, forceYaw, offDeg, forcePitch, pitchVal, baimFlag, safeFlag, bodyOnly)
        if type(plist) ~= "table" or type(plist.set) ~= "function" then
            return
        end
        local wantBody = (bodyOnly == true)
        if rec.pBodyOnly and not wantBody then
            clearPlistCache(enemy, rec)
        end
        if rec.pForceYaw ~= forceYaw then
            rec.pForceYaw = forceYaw
            pcall(plist.set, enemy, "Force body yaw", forceYaw)
        end
        if forceYaw and rec.pOffset ~= offDeg then
            rec.pOffset = offDeg
            pcall(plist.set, enemy, "Override yaw offset", offDeg)
        elseif not forceYaw then
            rec.pOffset = nil
        end
        local fPitch = (forcePitch == true)
        if rec.pForcePitch ~= fPitch then
            rec.pForcePitch = fPitch
            pcall(plist.set, enemy, "Force pitch", fPitch)
        end
        if fPitch and rec.pPitchVal ~= pitchVal then
            rec.pPitchVal = pitchVal
            pcall(plist.set, enemy, "Force pitch value", pitchVal)
        elseif not fPitch then
            rec.pPitchVal = nil
        end
        local bStr = baimFlag and "Force" or "-"
        if rec.pBaim ~= bStr then
            rec.pBaim = bStr
            pcall(plist.set, enemy, "Override prefer body aim", bStr)
        end
        local sStr = safeFlag and "Force" or "-"
        if rec.pSafe ~= sStr then
            rec.pSafe = sStr
            pcall(plist.set, enemy, "Override safe point", sStr)
        end
        if wantBody and not rec.pBodyOnly then
            rec.pBodyOnly = true
            pcall(plist.set, enemy, "Override hitboxes", BODY_HITBOXES)
        end
    end
    local function updateFreestand(enemy, rec, eyePos, pos, curTick, isPriority)
        if not cfg.resFreestand or type(trace) ~= "table" or type(trace.line) ~= "function" then
            rec.freeSide = 0
            return
        end
        local interval = isPriority and 4 or 8
        if curTick < rec.nextTraceTick then
            return
        end
        rec.nextTraceTick = curTick + interval
        local dx = eyePos.X - pos.X
        local dz = eyePos.Z - pos.Z
        local horizSq = dx * dx + dz * dz
        if horizSq < 4 or horizSq > 62500 then
            rec.freeSide = 0
            return
        end
        local invLen = 1 / mSqrt(horizSq)
        local rx = - dz * invLen * 2.6
        local rz = dx * invLen * 2.6
        local headPos = (type(entity.get_player_hitbox_position) == "function") and anyToVec3(safeCall(entity.get_player_hitbox_position, enemy, "head")) or nil
        if not headPos then
            headPos = pos + Vector3.new(0, 4.5, 0)
        end
        local okL, fracL = pcall(trace.line, eyePos, headPos - Vector3.new(rx, 0, rz))
        local okR, fracR = pcall(trace.line, eyePos, headPos + Vector3.new(rx, 0, rz))
        local occL = okL and finite(fracL) and fracL < 0.96
        local occR = okR and finite(fracR) and fracR < 0.96
        if occL and not occR then
            rec.freeSide = - 1
        elseif occR and not occL then
            rec.freeSide = 1
        else
            rec.freeSide = 0
        end
    end
    local function solveEnemy(enemy, slot, rec, eyePos, curTick, isPriority)
        local info = (type(entity) == "table") and safeCall(entity.get_info, enemy) or nil
        if not info or not info.is_alive then
            clearPlistCache(enemy, rec)
            return nil
        end
        if info.name then
            if rec.owner and rec.owner ~= info.name then
                clearPlistCache(enemy, rec)
                rec.dsMem, rec.dsYawHist, rec.dsYawIdx, rec.dsYawCount = nil, nil, nil, nil
                rec.hs, rec.hsConf, rec.hsClass, rec.resMiss = nil, nil, nil, nil
                rec.mem, rec.misses, rec.hits, rec.unkHeadMisses = {}, 0, 0, 0
                rec.lockedSide, rec.lockedOffset, rec.lockConf, rec.lastMissSide = 0, 0, 0, 0
                rec.lastYaw, rec.lastPitch = nil, nil
                rec.jitterEma, rec.switchEma, rec.prevYawDelta, rec.defensiveUntilTick = 0, 0, 0, 0
            end
            rec.owner = info.name
        end
        rec.nKey = nil
        if rec.lastSolveTick and curTick - rec.lastSolveTick > 5 then
            rec.lastYaw, rec.lastPitch, rec.dsYawHist = nil, nil, nil
            rec.dsYawCount, rec.prevYawDelta = 0, 0
        end
        rec.lastSolveTick = curTick
        local anim = (type(entity) == "table") and safeCall(entity.get_anim_state, enemy) or nil
        local eyeYaw = (anim and finite(anim.eye_angles_y) and anim.eye_angles_y) or (finite(info.yaw) and info.yaw) or 0
        local lbyYaw = (anim and finite(anim.goal_feet_yaw) and anim.goal_feet_yaw) or (finite(info.lby) and info.lby) or eyeYaw
        local torsoYaw = (anim and finite(anim.torso_yaw) and anim.torso_yaw) or eyeYaw
        local pitch = finite(info.pitch) and info.pitch or (type(entity.get_prop) == "function" and tonumber(safeCall(entity.get_prop, enemy, "eye_angles_x"))) or 0
        local rawDesync = (anim and finite(anim.desync) and anim.desync) or (finite(info.desync_delta) and info.desync_delta) or angDiff(lbyYaw, eyeYaw)
        local speed = finite(info.speed) and info.speed or 0
        local bucket = getMoveBucket(info, anim)
        rec.lastBucket = bucket
        local bMem = rec.mem[bucket]
        if not bMem then
            bMem = {
                side = 0,
                offset = 0,
                conf = 0,
                hits = 0,
                misses = 0
            }
            rec.mem[bucket] = bMem
        end
        local yawDelta = rec.lastYaw and angDiff(eyeYaw, rec.lastYaw) or 0
        local pitchDelta = rec.lastPitch and (pitch - rec.lastPitch) or 0
        local isFlip = (mAbs(yawDelta) > 22 and mAbs(rec.prevYawDelta) > 22 and (yawDelta * rec.prevYawDelta) < 0) and 1 or 0
        rec.switchEma = rec.switchEma * 0.78 + isFlip * 0.22
        rec.prevYawDelta = yawDelta
        rec.lastYaw = eyeYaw
        rec.lastPitch = pitch
        rec.jitterEma = rec.jitterEma * 0.72 + mAbs(yawDelta) * 0.28
        if mAbs(yawDelta) > 120 or mAbs(pitchDelta) > 85 then
            rec.defensiveUntilTick = curTick + 24
        end
        local inDefensive = curTick <= rec.defensiveUntilTick
        local maxDesync = cfg.maxDesync
        local offDeg, tag = 0, "IDLE"
        local forceYaw = cfg.resEnabled
        local forcePitch, pitchVal = false, "Down"
        local hp = finite(info.health) and info.health or 100
        if cfg.resEnabled then
            if cfg.resMode == "Debug" then
                local seq = DEBUG_ANGLES[rec.debugIdx] or 0
                offDeg = mClamp(seq, - maxDesync, maxDesync)
                tag = "DBG#" .. tostring(rec.debugIdx)
                if cfg.resFakePitch and (pitch > 65 or inDefensive or (rec.misses >= 1 and mAbs(pitch) < 70)) then
                    forcePitch = true
                    pitchVal = (rec.misses >= 2) and 0 or "Down"
                end
            else
                local pos = anyToVec3(info.position)
                if pos and eyePos then
                    updateFreestand(enemy, rec, eyePos, pos, curTick, isPriority)
                end
                local peekSide = 0
                local velocity = anyToVec3(info.velocity)
                if pos and eyePos and velocity and speed >= 2.4 then
                    local dx = pos.X - eyePos.X
                    local dz = pos.Z - eyePos.Z
                    local hSq = dx * dx + dz * dz
                    if hSq > 4 then
                        local invL = 1 / mSqrt(hSq)
                        local rightX, rightZ = - dz * invL, dx * invL
                        local velR = velocity.X * rightX + velocity.Z * rightZ
                        if velR > 2.2 then
                            peekSide = - 1
                        elseif velR < - 2.2 then
                            peekSide = 1
                        end
                    end
                end
                local rInfo = (type(rage) == "table" and type(rage.get_resolver_info) == "function") and safeCall(rage.get_resolver_info, enemy) or nil
                local rSide = (rInfo and finite(rInfo.side)) and rInfo.side or 0
                local fSpeed = (anim and finite(anim.feet_speed_forwards_or_sideways)) and mClamp(anim.feet_speed_forwards_or_sideways, 0, 1) or 0
                local speedRatio = mMax(mClamp(speed / 16, 0, 1), fSpeed * 0.85)
                local dynMax = roundInt(mClamp(maxDesync * (1 - 0.50 * speedRatio), 24, maxDesync))
                if info.is_in_air then
                    dynMax = roundInt(dynMax * 0.82)
                elseif bucket == "DUCK" then
                    dynMax = roundInt(mClamp(dynMax * 1.06, 26, maxDesync))
                end
                if cfg.resMode == "Mioclient" then
                    offDeg, tag = HsResolver.solve(rec, bucket, curTick, yawDelta, rawDesync, angDiff(torsoYaw, eyeYaw), speed, dynMax, maxDesync, rec.freeSide, peekSide, rSide, inDefensive)
                elseif cfg.resMode == "Neural" or cfg.resMode == "DeepSeek" then
                    local torsoOff = angDiff(torsoYaw, eyeYaw)
                    offDeg, tag = NeuralResolver.solve(
rec, bucket, curTick, yawDelta, rawDesync, torsoOff, speed, dynMax, maxDesync, rec.freeSide, peekSide, rSide, inDefensive)
                else
                    local baseSign
                    if bMem.side ~= 0 and bMem.conf >= 0.25 then
                        baseSign = bMem.side
                    elseif rec.lastMissSide ~= 0 and rec.misses > 0 then
                        baseSign = - rec.lastMissSide
                    elseif rec.freeSide ~= 0 then
                        baseSign = rec.freeSide
                    elseif peekSide ~= 0 then
                        baseSign = peekSide
                    elseif rec.lockedSide ~= 0 and rec.lockConf >= 0.35 then
                        baseSign = rec.lockedSide
                    elseif mAbs(rawDesync) > 6 then
                        baseSign = (rawDesync >= 0) and 1 or - 1
                    elseif rSide ~= 0 then
                        baseSign = rSide
                    else
                        baseSign = ((slot % 2 == 0) and 1 or - 1)
                    end
                    if cfg.resHitMemory and bMem.conf >= 0.38 and bMem.misses == 0 and rec.misses == 0 then
                        offDeg = roundInt(mClamp(bMem.offset, - maxDesync, maxDesync))
                        tag = "MEM:" .. bucket:sub(1, 1)
                    elseif rec.misses > 0 then
                        local flipSign = rec.bruteSign or baseSign
                        local step = mMax(1, cfg.missLimit)
                        local mid = roundInt(dynMax * 0.58)
                        ADAPT_CANDS[1] = flipSign * dynMax
                        ADAPT_CANDS[2] = flipSign * mid
                        ADAPT_CANDS[3] = 0
                        ADAPT_CANDS[4] = - flipSign * mid
                        ADAPT_CANDS[5] = - flipSign * dynMax
                        ADAPT_CANDS[6] = flipSign * maxDesync
                        ADAPT_CANDS[7] = - flipSign * maxDesync
                        local count = 0
                        for i = 1, 7 do
                            local c = ADAPT_CANDS[i]
                            local fresh = not rec.bruteFirst or mAbs(c - rec.bruteFirst) > 8
                            for k = 1, count do
                                if mAbs(c - ADAPT_CANDS[k]) <= 8 then
                                    fresh = false
                                end
                            end
                            if fresh then
                                count = count + 1
                                ADAPT_CANDS[count] = c
                            end
                        end
                        local cycleSlot = mFloor((rec.misses - 1) / step) % count + 1
                        offDeg = ADAPT_CANDS[cycleSlot]
                        tag = "BRUTE#" .. tostring(cycleSlot)
                    elseif inDefensive then
                        offDeg = baseSign * roundInt(dynMax * 0.30)
                        tag = "DEF"
                    elseif cfg.resJitterDamper and (rec.jitterEma > 38 or rec.switchEma > 0.35) then
                        local torsoOff = angDiff(torsoYaw, eyeYaw)
                        if bMem.side ~= 0 and bMem.conf >= 0.20 then
                            offDeg = bMem.side * roundInt(dynMax * 0.42)
                        elseif mAbs(torsoOff) > 6 then
                            offDeg = roundInt(mClamp(torsoOff * 0.58, - dynMax * 0.55, dynMax * 0.55))
                        else
                            offDeg = baseSign * roundInt(dynMax * 0.38)
                        end
                        tag = "JITTER"
                    elseif rec.freeSide ~= 0 then
                        offDeg = rec.freeSide * dynMax
                        tag = "FREE"
                    elseif peekSide ~= 0 and speed > 3.5 then
                        offDeg = peekSide * dynMax
                        tag = "PEEK"
                    elseif speed < 1.5 and mAbs(rawDesync) <= 4 then
                        offDeg = 0
                        tag = "LOW"
                    else
                        if mAbs(rawDesync) > 8 then
                            offDeg = roundInt(mClamp(rawDesync, - dynMax, dynMax))
                        else
                            offDeg = baseSign * dynMax
                        end
                        tag = "DESYNC"
                    end
                end
            end
        end
        local unkHead = (cfg.resEnabled and cfg.resAntiExploit) and (rec.unkHeadMisses or 0) or 0
        local antiExpActive = unkHead >= 1
        local antiExpBodyOnly = unkHead >= 2
        if cfg.resEnabled and cfg.resFakePitch then
            if pitch > 65 or (inDefensive and mAbs(pitch) < 70) or ((rec.misses >= 2 or antiExpActive) and mAbs(pitch) < 85) then
                forcePitch = true
                pitchVal = ((rec.misses >= 2 or antiExpBodyOnly) and ((unkHead % 2 == 0) and 0 or "Down")) or "Down"
            end
        end
        local smartBaim = false
        if cfg.baimEnabled then
            if cfg.baimLethalHp > 0 and hp > 0 and hp <= cfg.baimLethalHp then
                smartBaim = true
            elseif cfg.baimAfterMisses > 0 and rec.misses >= cfg.baimAfterMisses then
                smartBaim = true
            elseif cfg.baimInAir and info.is_in_air then
                smartBaim = true
            elseif cfg.baimDefensive and inDefensive then
                smartBaim = true
            end
        end
        local baim = smartBaim or antiExpActive
        local bodyOnly = antiExpBodyOnly or (smartBaim and cfg.baimForceHitboxes)
        local safe = (cfg.resEnabled and cfg.resSafeJitter and ((rec.misses >= mMax(1, cfg.missLimit) and (rec.switchEma > 0.35 or rec.jitterEma > 44)) or (inDefensive and rec.misses >= 1))) or antiExpActive
        if cfg.resEnabled and cfg.resMode == "Mioclient" and cfg.hsSafeLow and rec.hsConf then
            local below = (cfg.hsSafeBelow or 32) / 100
            if rec.hsConf < below and (rec.misses >= 1 or rec.hsClass == "JIT" or rec.hsClass == "DEF") then
                safe = true
            end
            if rec.hsConf < below * 0.6 and rec.misses >= 2 then
                baim = true
            end
        end
        if antiExpBodyOnly then
            tag = "ANTI-EXP"
        end
        rec.offset = offDeg
        rec.baim = baim
        rec.safe = safe
        rec.tag = tag
        applyPlistDirty(enemy, rec, forceYaw, offDeg, forcePitch, pitchVal, baim, safe, bodyOnly)
        return rec
    end
    do
        local HC_BODY_HITBOXES = {
            "chest",
            "pelvis"
        }
        local HC_LIMB_HITBOXES = {
            "arms",
            "legs"
        }
        function AutoHC.classifyWeapon(wName)
            wName = string.lower(tostring(wName or ""))
            if wName:find("awp", 1, true) then
                return 92, 88, "AWP"
            end
            if wName:find("ssg", 1, true) or wName:find("scout", 1, true) then
                return 90, 86, "SCOUT"
            end
            if wName:find("scar", 1, true) or wName:find("g3sg", 1, true) or wName:find("autosniper", 1, true) then
                return 85, 78, "AUTO"
            end
            if wName:find("deagle", 1, true) or wName:find("revolver", 1, true) or wName:find("r8", 1, true) then
                return 88, 82, "HEAVY"
            end
            if wName:find("sniper", 1, true) then
                return 90, 86, "SNIPER"
            end
            if wName:find("cz75", 1, true) or wName:find("usp", 1, true) or wName:find("glock", 1, true) or wName:find("p250", 1, true) or wName:find("tec", 1, true) or wName:find("five", 1, true) or wName:find("dual", 1, true) or wName:find("pistol", 1, true) then
                return 74, 66, "PISTOL"
            end
            if wName:find("ak", 1, true) or wName:find("m4", 1, true) or wName:find("aug", 1, true) or wName:find("sg55", 1, true) or wName:find("famas", 1, true) or wName:find("galil", 1, true) or wName:find("rifle", 1, true) then
                return 78, 70, "RIFLE"
            end
            if wName:find("mp", 1, true) or wName:find("mac", 1, true) or wName:find("p90", 1, true) or wName:find("ump", 1, true) or wName:find("smg", 1, true) then
                return 65, 58, "SMG"
            end
            return 84, 78, "STD"
        end
        local function applyHCDirty(globalVal, headVal, bodyVal, limbVal)
            if type(rage) ~= "table" then
                return
            end
            if ahc.lastAppliedHC ~= globalVal then
                ahc.lastAppliedHC = globalVal
                if type(rage.override_hitchance) == "function" then
                    pcall(rage.override_hitchance, globalVal)
                end
            end
            if type(rage.override_hitbox_hitchance) == "function" then
                if ahc.lastHeadHC ~= headVal then
                    ahc.lastHeadHC = headVal
                    pcall(rage.override_hitbox_hitchance, "head", headVal)
                end
                if ahc.lastBodyHC ~= bodyVal then
                    ahc.lastBodyHC = bodyVal
                    for i = 1, # HC_BODY_HITBOXES do
                        pcall(rage.override_hitbox_hitchance, HC_BODY_HITBOXES[i], bodyVal)
                    end
                end
                if ahc.lastLimbHC ~= limbVal then
                    ahc.lastLimbHC = limbVal
                    for i = 1, # HC_LIMB_HITBOXES do
                        pcall(rage.override_hitbox_hitchance, HC_LIMB_HITBOXES[i], limbVal)
                    end
                end
            end
        end
        function AutoHC.clear()
            if ahc.lastAppliedHC ~= nil or ahc.lastHeadHC ~= nil or ahc.lastBodyHC ~= nil or ahc.lastLimbHC ~= nil then
                applyHCDirty(nil, nil, nil, nil)
            end
            ahc.hasValue = false
            ahc.currentHC = 0
            ahc.headHC = 0
            ahc.bodyHC = 0
            ahc.reason = "OFF"
            ahc.settleTarg = nil
            ahc.settlePart = ""
            ahc.prevLiveHC = nil
        end
        function AutoHC.resetState()
            ahc.lastSpreadAt = 0
            ahc.lastDecayAt = nowSafe()
            ahc.nextPenTick = 0
            ahc.penTarg = nil
            ahc.penPart = ""
            ahc.cachedDmg = 0
            ahc.cachedWb = false
            ahc.cachedWalls = 0
            ahc.settleTarg = nil
            ahc.settlePart = ""
            ahc.prevLiveHC = nil
        end
        local SPREAD_STEP = 5
        local SPREAD_TARGET = {
            Strict = 0.06,
            Balanced = 0.10,
            Fast = 0.18
        }
        local function hitStep()
            local p = SPREAD_TARGET[cfg.autoHcStrict] or 0.06
            return SPREAD_STEP * p / (1 - p)
        end
        function AutoHC.onHit(inAir)
            if not cfg.autoHc or not cfg.autoHcSpreadFb then
                return
            end
            local field = inAir and "airBias" or "bias"
            ahc[field] = mMax(0, (ahc[field] or 0) - hitStep())
        end
        function AutoHC.onSpreadMiss(inAir)
            if not cfg.autoHc or not cfg.autoHcSpreadFb then
                return
            end
            local field = inAir and "airBias" or "bias"
            ahc[field] = mClamp((ahc[field] or 0) + SPREAD_STEP, 0, 22)
            ahc.lastSpreadAt = nowSafe()
            ahc.nextPenTick = 0
        end
        function AutoHC.step(curTarget, closestEnemy, closestPos, eyePos, curTick)
            local now = nowSafe()
            ahc.lastTickAt = now
            if not cfg.autoHc then
                ahc.manualYield = false
                AutoHC.clear()
                return
            end
            if # hudRefs.hcOvBinds > 0 and anyBindActive(hudRefs.hcOvBinds) then
                ahc.manualYield = true
                if ahc.lastAppliedHC ~= nil or ahc.lastHeadHC ~= nil or ahc.lastBodyHC ~= nil or ahc.lastLimbHC ~= nil then
                    applyHCDirty(nil, nil, nil, nil)
                end
                ahc.reason = "OVERRIDE"
                return
            end
            ahc.manualYield = false
            local srv = (type(client) == "table") and safeCall(client.get_server_info) or nil
            if srv and srv.nospread == true then
                ahc.hasValue = true
                ahc.currentHC = 0
                ahc.headHC = 0
                ahc.bodyHC = 0
                ahc.reason = "NOSPREAD"
                applyHCDirty(0, 0, 0, 0)
                return
            end
            local wep = (type(weapon) == "table") and safeCall(weapon.get_active) or nil
            if not wep and type(client) == "table" then
                wep = safeCall(client.get_weapon)
            end
            local wRaw = wep and (tostring(wep.id or "") .. " " .. tostring(wep.name or "") .. " " .. tostring(wep["type"] or "")) or ""
            local headDesired, bodyDesired, wLabel = AutoHC.classifyWeapon(wRaw)
            if ahc.weaponLabel ~= wLabel then
                ahc.biasByWeapon = ahc.biasByWeapon or {}
                if ahc.weaponLabel and ahc.weaponLabel ~= "" then
                    ahc.biasByWeapon[ahc.weaponLabel] = ahc.bias
                    ahc.bias = ahc.biasByWeapon[wLabel] or 0
                end
                ahc.weaponLabel = wLabel
                ahc.nextPenTick = 0
                ahc.settleTarg = nil
                ahc.prevLiveHC = nil
            end
            local profOff = 0
            if cfg.autoHcStrict == "Balanced" then
                profOff = - 4
            elseif cfg.autoHcStrict == "Fast" then
                profOff = - 8
            end
            headDesired = headDesired + profOff
            bodyDesired = bodyDesired + profOff
            local isScoped = (wep and wep.is_scoped == true) or (type(weapon) == "table" and safeCall(weapon.is_scoped) == true)
            local inacc = (type(weapon) == "table" and safeCall(weapon.get_inaccuracy)) or 0
            if not finite(inacc) or inacc < 0 then
                inacc = 0
            end
            local vel = (type(movement) == "table") and safeCall(movement.get_velocity) or nil
            local locSpeed = (type(movement) == "table" and safeCall(movement.get_speed)) or 0
            if locSpeed == 0 and vel then
                locSpeed = mSqrt((vel.X or 0) ^ 2 + (vel.Z or 0) ^ 2)
            end
            local locGround = (type(movement) == "table") and safeCall(movement.is_grounded)
            if locGround == nil then
                locGround = true
            end
            local locDuck = (type(movement) == "table" and safeCall(movement.is_ducking) == true)
            local isSniperClass = (wLabel == "SCOUT" or wLabel == "AWP" or wLabel == "AUTO" or wLabel == "SNIPER")
            local reason = wLabel
            local targEnt = (curTarget and (curTarget.player or curTarget.slot)) or closestEnemy
            local rawHb = string.lower(tostring((curTarget and curTarget.part_name) or "head"))
            local hitbox = "chest"
            if rawHb:find("head", 1, true) then
                hitbox = "head"
            elseif rawHb:find("pelvis", 1, true) or rawHb:find("lower", 1, true) or rawHb:find("stomach", 1, true) then
                hitbox = "pelvis"
            elseif rawHb:find("arm", 1, true) or rawHb:find("hand", 1, true) then
                hitbox = "arms"
            elseif rawHb:find("leg", 1, true) or rawHb:find("foot", 1, true) then
                hitbox = "legs"
            else
                hitbox = "chest"
            end
            local dist = 48
            local isLethal = false
            local isWb = false
            if targEnt ~= nil and eyePos then
                local tPos = (curTarget and anyToVec3(curTarget.aim_point)) or closestPos or (type(entity) == "table" and anyToVec3(safeCall(entity.get_player_position, targEnt)))
                if tPos then
                    dist = (eyePos - tPos).Magnitude
                end
                local tInfo = (type(entity) == "table") and safeCall(entity.get_info, targEnt) or nil
                if tInfo and tInfo.is_in_air then
                    headDesired = headDesired + 4
                    bodyDesired = bodyDesired + 2
                end
                if curTick >= ahc.nextPenTick or ahc.penTarg ~= targEnt or ahc.penPart ~= hitbox then
                    ahc.nextPenTick = curTick + 8
                    ahc.penTarg = targEnt
                    ahc.penPart = hitbox
                    ahc.cachedDmg = (curTarget and finite(curTarget.damage)) and curTarget.damage or 0
                    ahc.cachedWb = false
                    ahc.cachedWalls = 0
                    if type(rage) == "table" and type(rage.get_damage) == "function" then
                        local okD, d, wb, wc = pcall(rage.get_damage, eyePos, targEnt, hitbox)
                        if okD and finite(d) then
                            ahc.cachedDmg = d
                            ahc.cachedWb = (wb == true)
                            ahc.cachedWalls = tonumber(wc) or 0
                        end
                    end
                end
                local simDmg = (curTarget and finite(curTarget.damage)) and curTarget.damage or ahc.cachedDmg
                local hp = (tInfo and finite(tInfo.health)) and tInfo.health or (type(entity) == "table" and safeCall(entity.get_player_health, targEnt)) or 100
                local lethalThresh = (cfg.baimLethalHp and cfg.baimLethalHp > 0) and cfg.baimLethalHp or 45
                if ahc.cachedWb and ahc.cachedWalls > 0 then
                    isWb = true
                end
                if cfg.autoHcLethalBoost and not isWb and hp > 0 and (simDmg >= hp or hp <= lethalThresh) and dist < 75 then
                    isLethal = true
                end
            end
            local highSpread = (inacc > 0.008)
            local settled = locGround and (locSpeed <= 2.6) and (not highSpread) and ((not isSniperClass) or isScoped)
            local headDiscount, bodyDiscount = 0, 0
            if not locGround then
                if wLabel == "SCOUT" then
                    headDesired = mMax(headDesired - 4, 82)
                    bodyDesired = mMax(bodyDesired - 4, 76)
                else
                    headDesired = headDesired + 10
                    bodyDesired = bodyDesired + 8
                end
                reason = "AIR"
            else
                if locSpeed > 3.5 then
                    local runAdd = mClamp((locSpeed - 3.5) * 1.4, 0, 14)
                    headDesired = headDesired + runAdd
                    bodyDesired = bodyDesired + runAdd * 0.85
                    reason = "MOVE"
                end
                if isSniperClass and not isScoped and dist > 14 then
                    headDesired = headDesired + 12
                    bodyDesired = bodyDesired + 10
                    reason = "UNSCOPED"
                end
                if inacc > 0.008 then
                    local inaccAdd = mClamp((inacc - 0.008) * 900, 0, 22)
                    headDesired = headDesired + inaccAdd
                    bodyDesired = bodyDesired + inaccAdd * 0.90
                    reason = "SPREAD"
                end
            end
            if dist > 55 then
                local farAdd = mClamp((dist - 55) * 0.20, 0, 14)
                headDesired = headDesired + farAdd
                bodyDesired = bodyDesired + farAdd * 0.80
                if dist > 85 and settled then
                    reason = "FAR"
                end
            elseif settled then
                if dist <= 10 then
                    headDiscount = headDiscount + 14
                    bodyDiscount = bodyDiscount + 16
                    reason = "POINTBLANK"
                elseif dist < 24 then
                    local closeAlpha = (24 - dist) / 14
                    headDiscount = headDiscount + closeAlpha * 6
                    bodyDiscount = bodyDiscount + closeAlpha * 8
                    if dist < 16 then
                        reason = "CLOSE"
                    end
                end
                if locDuck then
                    headDiscount = headDiscount + 2
                    bodyDiscount = bodyDiscount + 3
                end
            end
            if isWb then
                headDesired = headDesired + 6
                bodyDesired = bodyDesired + 5
                reason = "WB"
            end
            if settled then
                if cfg.autoHcDtBoost and cfg.autoHcStrict ~= "Strict" and (wLabel == "AUTO" or wLabel == "HEAVY" or wLabel == "RIFLE") and type(rage) == "table" and (safeCall(rage.is_dt_active) == true or safeCall(rage.is_double_tap_active) == true) and (safeCall(rage.is_dt_charged) == true or safeCall(rage.is_double_tap_charged) == true) then
                    bodyDiscount = bodyDiscount + 5
                    reason = "DT"
                end
                if isLethal then
                    bodyDiscount = bodyDiscount + 6
                    if dist < 18 then
                        headDiscount = headDiscount + 4
                    end
                    reason = "LETHAL"
                end
            end
            headDesired = headDesired - mMin(headDiscount, 14)
            bodyDesired = bodyDesired - mMin(bodyDiscount, 16)
            if (now - ahc.lastDecayAt) >= 30.0 and (now - ahc.lastSpreadAt) >= 30.0 then
                ahc.lastDecayAt = now
                if ahc.bias > 0 then
                    ahc.bias = mMax(0, ahc.bias - 1.0)
                end
            end
            local biasVal = cfg.autoHcSpreadFb and mClamp(ahc.bias, 0, 22) or 0
            local minFloorHead = (dist <= 10 and settled) and 68 or 74
            local minFloorBody = (dist <= 10 and settled) and 62 or 68
            local finalHeadHC = mClamp(roundInt(headDesired + biasVal), minFloorHead, mClamp(roundInt(headDesired), 96, 100))
            local finalBodyHC = mClamp(roundInt(bodyDesired + biasVal * 0.85), minFloorBody, mClamp(roundInt(bodyDesired), 96, 100))
            local finalLimbHC = mClamp(mMax(finalHeadHC, 88), 80, 100)
            local activeGlobal
            if not curTarget then
                activeGlobal = finalHeadHC
            elseif hitbox:find("head", 1, true) then
                activeGlobal = finalHeadHC
            elseif hitbox:find("arm", 1, true) or hitbox:find("leg", 1, true) then
                activeGlobal = finalLimbHC
            else
                activeGlobal = finalBodyHC
            end
            ahc.hasValue = true
            ahc.headHC = finalHeadHC
            ahc.bodyHC = finalBodyHC
            ahc.currentHC = activeGlobal
            ahc.reason = reason
            applyHCDirty(activeGlobal, finalHeadHC, finalBodyHC, finalLimbHC)
        end
    end
    do
        local JS_HITBOX_PRIO = {
            "head",
            "chest",
            "pelvis"
        }
        local JS_ALL_HITBOXES = {
            "head",
            "chest",
            "pelvis",
            "arms",
            "legs"
        }
        local function clearJsOverrides(handOffToAutoHc)
            if type(rage) == "table" then
                if jsState.didPrio then
                    jsState.didPrio = false
                    if type(rage.override_hitbox_priority) == "function" then
                        pcall(rage.override_hitbox_priority, nil)
                    end
                end
                if jsState.lastHC ~= nil then
                    jsState.lastHC = nil
                    if not handOffToAutoHc then
                        if type(rage.override_hitchance) == "function" then
                            pcall(rage.override_hitchance, nil)
                        end
                        if type(rage.override_hitbox_hitchance) == "function" then
                            for i = 1, # JS_ALL_HITBOXES do
                                pcall(rage.override_hitbox_hitchance, JS_ALL_HITBOXES[i], nil)
                            end
                        end
                    end
                end
            end
            if handOffToAutoHc then
                ahc.lastAppliedHC = nil
                ahc.lastHeadHC = nil
                ahc.lastBodyHC = nil
                ahc.lastLimbHC = nil
            end
            jsState.active = false
            jsState.currentHC = 0
        end
        function Jumpscout.clear()
            clearJsOverrides(cfg.autoHc == true)
        end
        function Jumpscout.shutdown()
            clearJsOverrides(false)
        end
        function Jumpscout.isActive()
            return jsState.active == true
        end
        local function isLocalInAir()
            if type(movement) == "table" then
                if type(movement.is_grounded) == "function" then
                    local g = safeCall(movement.is_grounded)
                    if g == false then
                        return true
                    end
                end
                if type(movement.get_state) == "function" then
                    local st = safeCall(movement.get_state)
                    if type(st) == "string" and string.lower(st):find("air", 1, true) then
                        return true
                    end
                end
            end
            if type(entity) == "table" and type(entity.get_info) == "function" then
                local lpe = type(entity.get_local_player) == "function" and safeCall(entity.get_local_player) or getLocalSafe()
                if lpe ~= nil then
                    local inf = safeCall(entity.get_info, lpe)
                    if type(inf) == "table" and (inf.is_in_air == true or inf.state == "Jumping") then
                        return true
                    end
                end
            end
            local lp = getLocalSafe()
            if lp then
                local okH, air = pcall(function()
                    local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
                    if not hum then
                        return false
                    end
                    local st = hum:GetState()
                    return st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping
                end)
                if okH and air == true then
                    return true
                end
            end
            return false
        end
        function Jumpscout.step()
            if not cfg.jsEnabled then
                if jsState.active or jsState.lastHC ~= nil or jsState.didPrio then
                    clearJsOverrides(cfg.autoHc == true)
                end
                return false
            end
            local wep = (type(weapon) == "table") and safeCall(weapon.get_active) or nil
            if not wep and type(client) == "table" then
                wep = safeCall(client.get_weapon)
            end
            local wRaw = wep and string.lower(tostring(wep.id or "") .. " " .. tostring(wep.name or "") .. " " .. tostring(wep["type"] or "")) or ""
            local isScout = (wRaw:find("ssg", 1, true) ~= nil) or (wRaw:find("scout", 1, true) ~= nil)
            local inAir = isLocalInAir()
            if not isScout or not inAir then
                if jsState.active or jsState.lastHC ~= nil or jsState.didPrio then
                    clearJsOverrides(cfg.autoHc == true)
                end
                return false
            end
            local vel = (type(movement) == "table") and safeCall(movement.get_velocity) or nil
            local vertSpeed = vel and mAbs(vel.Y or 0) or 0
            local atApex = vertSpeed <= 16.0
            local targetHC = mClamp(roundInt(cfg.jsHitchance or 58), 0, 100)
            if cfg.autoHc and cfg.autoHcSpreadFb then
                targetHC = mClamp(targetHC + roundInt(ahc.airBias or 0), 0, mMax(targetHC, 90))
            end
            local srv = (type(client) == "table") and safeCall(client.get_server_info) or nil
            if srv and srv.nospread == true then
                targetHC = 0
            elseif cfg.jsApexOnly and not atApex then
                targetHC = 95
            end
            jsState.active = true
            jsState.currentHC = targetHC
            if type(rage) == "table" then
                if jsState.lastHC ~= targetHC then
                    jsState.lastHC = targetHC
                    if type(rage.override_hitchance) == "function" then
                        pcall(rage.override_hitchance, targetHC)
                    end
                    if type(rage.override_hitbox_hitchance) == "function" then
                        local bodyHC = mMax(0, targetHC - 6)
                        pcall(rage.override_hitbox_hitchance, "head", targetHC)
                        pcall(rage.override_hitbox_hitchance, "chest", bodyHC)
                        pcall(rage.override_hitbox_hitchance, "pelvis", bodyHC)
                        pcall(rage.override_hitbox_hitchance, "arms", targetHC)
                        pcall(rage.override_hitbox_hitchance, "legs", targetHC)
                    end
                end
                if cfg.jsPreferHead and not jsState.didPrio then
                    jsState.didPrio = true
                    if type(rage.override_hitbox_priority) == "function" then
                        pcall(rage.override_hitbox_priority, JS_HITBOX_PRIO)
                    end
                elseif (not cfg.jsPreferHead) and jsState.didPrio then
                    jsState.didPrio = false
                    if type(rage.override_hitbox_priority) == "function" then
                        pcall(rage.override_hitbox_priority, nil)
                    end
                end
            end
            return true
        end
    end
    local function getShotTargetName(slot, e)
        if type(e) == "table" and e.player then
            local okN, nm = pcall(function()
                return e.player.Name
            end)
            if okN and type(nm) == "string" and # nm > 0 then
                return nm
            end
        end
        if slot ~= nil and type(entity) == "table" then
            if type(entity.get_player_name) == "function" then
                local nm = safeCall(entity.get_player_name, slot)
                if type(nm) == "string" and # nm > 0 then
                    return nm
                end
            end
            local info = safeCall(entity.get_info, slot)
            if info and type(info.name) == "string" and # info.name > 0 then
                return info.name
            end
        end
        return "Slot " .. tostring(slot or "?")
    end
    local function pushShot(id, slot, offDeg, bucket, tag, hcVal, hbName, pName, point)
        if id == nil or slot == nil then
            return
        end
        activeShots[id] = {
            slot = slot,
            offset = offDeg or 0,
            bucket = bucket or "STAND",
            tag = tag or "ADAPT",
            hc = hcVal,
            hb = hbName,
            name = pName,
            point = point,
        }
        shotOrder[# shotOrder + 1] = id
        if # shotOrder > 32 then
            local oldId = table.remove(shotOrder, 1)
            if oldId ~= nil then
                activeShots[oldId] = nil
            end
        end
    end
    local function resolveShotSlot(e)
        if type(e) == "table" then
            local recShot = (e.id ~= nil) and activeShots[e.id] or nil
            if e.id ~= nil then
                activeShots[e.id] = nil
            end
            local slot = (recShot and recShot.slot) or e.target
            if slot == nil and e.player and type(entity.get_player_slot) == "function" then
                slot = safeCall(entity.get_player_slot, e.player)
            end
            if slot ~= nil and type(slot) ~= "number" and type(entity) == "table" and type(entity.get_player_slot) == "function" then
                slot = safeCall(entity.get_player_slot, slot) or slot
            end
            return slot, recShot
        end
        return nil, nil
    end
    local function getEventSlot(player)
        if type(player) == "number" then
            return player
        end
        if player ~= nil and type(entity) == "table" then
            local slot = safeCall(entity.get_player_slot, player)
            if type(slot) == "number" then
                return slot
            end
        end
        if type(player) == "string" then
            return tonumber(player)
        end
        return nil
    end
    readHudResolverFn = function()
        if not cfg.resEnabled then
            return "RES: OFF", "CFD: -", "HITS: -", false
        end
        local target = (type(rage) == "table" and type(rage.get_target) == "function") and safeCall(rage.get_target) or nil
        local slot = target ~= nil and getEventSlot(target) or nil
        if slot == nil and type(entity) == "table" then
            local cam = workspace and workspace.CurrentCamera
            local eye = getEyePos()
            if cam and typeof(eye) == "Vector3" then
                local look = cam.CFrame.LookVector
                local enemies = safeCall(entity.get_enemies) or {}
                local bestDot = 0.5
                for i = 1, # enemies do
                    local ep = enemies[i]
                    if ep and safeCall(entity.is_alive, ep) ~= false then
                        local pos = safeCall(entity.get_player_position, ep)
                        if typeof(pos) == "Vector3" then
                            local off = pos + Vector3.new(0, 2.5, 0) - eye
                            if off.Magnitude > 1 then
                                local d = look:Dot(off.Unit)
                                if d > bestDot then
                                    bestDot = d
                                    slot = getEventSlot(ep)
                                end
                            end
                        end
                    end
                end
            end
        end
        local rec = (type(slot) == "number") and records[slot] or nil
        if not rec then
            return "RES: -", "CFD: -", "HITS: -", false
        end
        local hits = rec.hits or 0
        local misses = rec.resMiss or 0
        local tag = tostring(rec.tag or "-")
        local conf = tonumber(tag:match("/(%d+)%%$"))
        tag = (tag:gsub("/%d+%%$", ""))
        if cfg.resMode == "Mioclient" and rec.hsConf then
            conf = roundInt(rec.hsConf * 100)
        end
        local cfdStr = conf and ("CFD: " .. tostring(conf) .. "%") or "CFD: -"
        return "RES: " .. string.lower(tostring(rec.lastBucket or "stand")), cfdStr, "HITS: " .. tostring(hits) .. "/" .. tostring(hits + misses), true
    end
    local lastEnemyPos = {}
    local function coerceVec3(v)
        if typeof(v) == "Vector3" then
            return v
        end
        if type(v) == "table" then
            local x = tonumber(v.X or v.x or v[1])
            local y = tonumber(v.Y or v.y or v[2])
            local z = tonumber(v.Z or v.z or v[3])
            if finite(x) and finite(y) and finite(z) then
                return Vector3.new(x, y, z)
            end
        end
        return nil
    end
    local function normHitboxKey(hbName)
        local s = string.lower(tostring(hbName or ""))
        if hbName == 0 or s == "0" or s:find("head", 1, true) then
            return "head"
        end
        if s:find("pelvis", 1, true) or s:find("lower", 1, true) or s:find("stomach", 1, true) then
            return "pelvis"
        end
        if s:find("right", 1, true) and s:find("arm", 1, true) then
            return "right_arm"
        end
        if s:find("left", 1, true) and s:find("arm", 1, true) then
            return "left_arm"
        end
        if s:find("arm", 1, true) then
            return "right_arm"
        end
        if s:find("right", 1, true) and s:find("leg", 1, true) then
            return "right_leg"
        end
        if s:find("left", 1, true) and s:find("leg", 1, true) then
            return "left_leg"
        end
        if s:find("leg", 1, true) then
            return "right_leg"
        end
        return "chest"
    end
    local function resolveVictimWorldPos(slot, e, recShot, hbName)
        if type(e) == "table" then
            local ep = coerceVec3(e.position) or coerceVec3(e.point)
            if ep then
                return ep
            end
        end
        local ent = (type(e) == "table" and (e.victim or e.player or e.target)) or slot
        if ent ~= nil and type(entity) == "table" then
            local hb = normHitboxKey(hbName)
            local hp = coerceVec3(safeCall(entity.get_player_hitbox_position, ent, hb))
            if hp then
                return hp
            end
            if hb ~= "chest" then
                hp = coerceVec3(safeCall(entity.get_player_hitbox_position, ent, "chest"))
                if hp then
                    return hp
                end
            end
            local player = safeCall(entity.get_player, slot or ent) or ent
            local ok, torso = pcall(function()
                local character = player:IsA("Player") and player.Character or player
                return character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head"))
            end)
            if ok and torso and typeof(torso.Position) == "Vector3" then
                return torso.Position
            end
            if recShot then
                local rp = coerceVec3(recShot.point)
                if rp then
                    return rp
                end
            end
            local pos = coerceVec3(safeCall(entity.get_player_position, ent))
            if pos then
                return pos + Vector3.new(0, 2.2, 0)
            end
        end
        if recShot then
            local rp = coerceVec3(recShot.point)
            if rp then
                return rp
            end
        end
        local sNum = getEventSlot(slot or ent)
        if sNum ~= nil and typeof(lastEnemyPos[sNum]) == "Vector3" then
            return lastEnemyPos[sNum]
        end
        return nil
    end
    local function isLocalAttacker(att)
        if att == nil then
            return false
        end
        local lp = getLocalSafe()
        if lp and (att == lp or att == lp.Character or att == lp.Name) then
            return true
        end
        local lpe = type(entity) == "table" and safeCall(entity.get_local_player) or nil
        if lpe ~= nil and att == lpe then
            return true
        end
        local localSlot = getEventSlot(lpe or lp)
        local attackerSlot = getEventSlot(att)
        if localSlot ~= nil and localSlot == attackerSlot then
            return true
        end
        local numericAttacker = (type(att) == "number" or type(att) == "string") and tonumber(att) or nil
        return lp ~= nil and numericAttacker ~= nil and numericAttacker == lp.UserId
    end
    local sessionRole = "beta"
    if type(_G) == "table" and type(_G.__AT_ROLE) == "string" and # _G.__AT_ROLE > 0 then
        sessionRole = _G.__AT_ROLE
        _G.__AT_ROLE = nil
    end
    win = NeverloseUI.create({
        brand = "MIOCLIENT.ME",
        build = BUILD_LABEL,
        role = sessionRole,
        theme = cfg.theme,
        toggleKey = "None",
        posX = cfg.posX,
        posY = cfg.posY,
        onSave = function()
            saveConfig(true)
        end,
        onPositionSaved = function(px, py)
            cfg.posX, cfg.posY = px, py
            saveConfig(false)
        end,
        onThemeChanged = function()
            refreshCrosshairHud(nowSafe())
            if win then
                ZioBridge.applyTheme(win:getAccentColor())
            end
        end,
    })
    win:setOpen(false)
    win.setOpen = function()
    end
    win.toggle = function()
    end
    xhairHud = win:createCrosshairHud()
    scheduleHudProbe(nowSafe())
    local ZioUI = ZioBridge.new()
    local tabRage = ZioUI:addTab("Rage")
    local tabAA = ZioUI:addTab("Anti-Aim")
    local tabVisuals = ZioUI:addTab("Visuals")
    local tabMisc = ZioUI:addTab("Misc")
    local tabConfigs = ZioUI:addTab("Configs")
    local cfgSyncList = {}
    local function bindCfg(w, getter)
        if w and type(w.set) == "function" then
            cfgSyncList[# cfgSyncList + 1] = function()
                pcall(w.set, getter(), true)
            end
        end
        return w
    end
    local sRes = tabRage:newSection("RESOLVER", "Left")
    bindCfg(sRes:newToggle("Enabled", cfg.resEnabled, function(v)
        cfg.resEnabled = v
    end), function()
        return cfg.resEnabled
    end)
    if cfg.resMode == "DeepSeek" then
        cfg.resMode = "Neural"
    end
    bindCfg(sRes:newDropdown("Mode", {
        "Adaptive",
        "Neural",
        "Mioclient",
        "Debug"
    }, cfg.resMode, function(v)
        cfg.resMode = v
        if hudRefs.hsApplyVis then
            hudRefs.hsApplyVis()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "HS Safe On Low Conf",
                get = function()
                    return cfg.hsSafeLow
                end,
                set = function(v)
                    cfg.hsSafeLow = v
                end
            },
            {
                kind = "toggle",
                label = "Hit Memory",
                get = function()
                    return cfg.resHitMemory
                end,
                set = function(v)
                    cfg.resHitMemory = v
                end
            },
            {
                kind = "toggle",
                label = "Freestanding",
                get = function()
                    return cfg.resFreestand
                end,
                set = function(v)
                    cfg.resFreestand = v
                end
            },
            {
                kind = "toggle",
                label = "Jitter Damper",
                get = function()
                    return cfg.resJitterDamper
                end,
                set = function(v)
                    cfg.resJitterDamper = v
                end
            },
            {
                kind = "toggle",
                label = "Fake Pitch Fix",
                get = function()
                    return cfg.resFakePitch
                end,
                set = function(v)
                    cfg.resFakePitch = v
                end
            },
            {
                kind = "toggle",
                label = "Safe on Jitter",
                get = function()
                    return cfg.resSafeJitter
                end,
                set = function(v)
                    cfg.resSafeJitter = v
                end
            },
            {
                kind = "toggle",
                label = "Anti-Exploit",
                get = function()
                    return cfg.resAntiExploit
                end,
                set = function(v)
                    cfg.resAntiExploit = v
                end
            },
        },
    }), function()
        return cfg.resMode
    end)
    bindCfg(sRes:newSlider("Max Desync", 35, 86, cfg.maxDesync, "°", function(v)
        cfg.maxDesync = v
    end), function()
        return cfg.maxDesync
    end)
    bindCfg(sRes:newSlider("Miss Limit", 1, 5, cfg.missLimit, "", function(v)
        cfg.missLimit = v
    end), function()
        return cfg.missLimit
    end)
    hudRefs.hsConf = bindCfg(sRes:newSlider("HS Min Confidence", 10, 60, cfg.hsSafeBelow, "%", function(v)
        cfg.hsSafeBelow = v
    end), function()
        return cfg.hsSafeBelow
    end)
    hudRefs.hsApplyVis = function()
        if hudRefs.hsConf and hudRefs.hsConf.setVisible then
            hudRefs.hsConf.setVisible(cfg.resMode == "Mioclient")
        end
    end
    hudRefs.hsApplyVis()
    local sBaim = tabRage:newSection("SMART BAIM", "Right")
    bindCfg(sBaim:newToggle("Enable Smart BAim", cfg.baimEnabled, function(v)
        cfg.baimEnabled = v
    end, {
        cog = {
            {
                kind = "toggle",
                label = "BAim in Air",
                get = function()
                    return cfg.baimInAir
                end,
                set = function(v)
                    cfg.baimInAir = v
                end
            },
            {
                kind = "toggle",
                label = "BAim on Defensive",
                get = function()
                    return cfg.baimDefensive
                end,
                set = function(v)
                    cfg.baimDefensive = v
                end
            },
            {
                kind = "toggle",
                label = "Force Body Hitboxes",
                get = function()
                    return cfg.baimForceHitboxes
                end,
                set = function(v)
                    cfg.baimForceHitboxes = v
                end
            },
        },
    }), function()
        return cfg.baimEnabled
    end)
    bindCfg(sBaim:newSlider("Lethal HP", 0, 100, cfg.baimLethalHp, " hp", function(v)
        cfg.baimLethalHp = v
    end), function()
        return cfg.baimLethalHp
    end)
    bindCfg(sBaim:newSlider("BAim After Misses", 0, 5, cfg.baimAfterMisses, "", function(v)
        cfg.baimAfterMisses = v
    end), function()
        return cfg.baimAfterMisses
    end)
    local sHc = tabRage:newSection("AUTO HC", "Right")
    bindCfg(sHc:newToggle("Auto HC", cfg.autoHc, function(v)
        cfg.autoHc = v
        if not v then
            AutoHC.clear()
            atLog(175, 185, 200, "[mioclient HC] Auto HC DISABLED (menu hitchance restored)")
        else
            ahc.lastAppliedHC = nil
            ahc.lastHeadHC = nil
            ahc.lastBodyHC = nil
            ahc.lastLimbHC = nil
            atLog(120, 210, 255, "[mioclient HC] Auto HC ENABLED")
        end
        refreshCrosshairHud(nowSafe())
    end, {
        cog = {
            {
                kind = "choice",
                label = "Strictness",
                options = {
                    "Strict",
                    "Balanced",
                    "Fast"
                },
                get = function()
                    return cfg.autoHcStrict
                end,
                set = function(v)
                    cfg.autoHcStrict = v
                end
            },
            {
                kind = "toggle",
                label = "Spread Feedback",
                get = function()
                    return cfg.autoHcSpreadFb
                end,
                set = function(v)
                    cfg.autoHcSpreadFb = v;
                    if not v then
                        ahc.bias = 0
                    end
                end
            },
            {
                kind = "toggle",
                label = "DT Boost",
                get = function()
                    return cfg.autoHcDtBoost
                end,
                set = function(v)
                    cfg.autoHcDtBoost = v
                end
            },
            {
                kind = "toggle",
                label = "Lethal Boost",
                get = function()
                    return cfg.autoHcLethalBoost
                end,
                set = function(v)
                    cfg.autoHcLethalBoost = v
                end
            },
        },
    }), function()
        return cfg.autoHc
    end)
    NoSpreadGuard.refreshUi = function()
        for i = 1, # cfgSyncList do
            pcall(cfgSyncList[i])
        end
        refreshCrosshairHud(nowSafe())
    end
    local sNs = tabRage:newSection("NOSPREAD MANAGEMENT", "Right")
    bindCfg(sNs:newToggle("NoSpread Management", cfg.nsEnabled, function(v)
        cfg.nsEnabled = v
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Disable Autostop",
                get = function()
                    return cfg.nsAutoStop
                end,
                set = function(v)
                    cfg.nsAutoStop = v
                end
            },
            {
                kind = "toggle",
                label = "Disable Jumpscout",
                get = function()
                    return cfg.nsJumpscout
                end,
                set = function(v)
                    cfg.nsJumpscout = v
                end
            },
        },
    }), function()
        return cfg.nsEnabled
    end)
    local sJs = tabRage:newSection("JUMPSCOUT", "Right")
    bindCfg(sJs:newToggle("Enable Jumpscout", cfg.jsEnabled, function(v)
        cfg.jsEnabled = v
        if not v then
            Jumpscout.clear()
        end
        refreshCrosshairHud(nowSafe())
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Apex Only",
                get = function()
                    return cfg.jsApexOnly
                end,
                set = function(v)
                    cfg.jsApexOnly = v
                end
            },
            {
                kind = "toggle",
                label = "Prefer Head",
                get = function()
                    return cfg.jsPreferHead
                end,
                set = function(v)
                    cfg.jsPreferHead = v
                end
            },
        },
    }), function()
        return cfg.jsEnabled
    end)
    bindCfg(sJs:newSlider("Air Hitchance", 0, 100, cfg.jsHitchance, "%", function(v)
        cfg.jsHitchance = v
    end), function()
        return cfg.jsHitchance
    end)
    local sKdt = tabRage:newSection("KNIFE DOUBLE-TAP", "Right")
    bindCfg(sKdt:newToggle("Enable Knife DT", cfg.knifeDtEnabled, function(v)
        cfg.knifeDtEnabled = v
    end, {
        cog = {
            {
                kind = "choice",
                label = "Trigger",
                options = {
                    "Both",
                    "Click Only",
                    "Bot Only"
                },
                get = function()
                    return cfg.knifeDtMode
                end,
                set = function(v)
                    cfg.knifeDtMode = v
                end
            },
            {
                kind = "slider",
                label = "Shift Ticks",
                min = 12,
                max = 14,
                step = 1,
                suffix = "t",
                get = function()
                    return cfg.knifeDtTicks
                end,
                set = function(v)
                    cfg.knifeDtTicks = v
                end
            },
        },
    }), function()
        return cfg.knifeDtEnabled
    end)
    do
        local editState = "Global"
        local wCondEnabled, wCondPitch, wCondYawBase, wCondYawOff, wCondJitter, wCondJitRng, wCondJitSpd
        local wCondDesync, wCondDesL, wCondDesR, wCondRollMode, wCondRollAmt, wCondFakePitch
        local function getEditProf()
            if type(cfg.aaProfiles) ~= "table" then
                cfg.aaProfiles = buildDefaultAAProfiles()
            end
            local p = cfg.aaProfiles[editState]
            if type(p) ~= "table" then
                p = makeDefaultAAProfile(editState == "Global")
                cfg.aaProfiles[editState] = p
            end
            return p
        end
        local function syncCondWidgets()
            local p = getEditProf()
            if wCondEnabled then
                if wCondEnabled.setVisible then
                    wCondEnabled.setVisible(editState ~= "Global")
                end
                if wCondEnabled.set then
                    wCondEnabled.set(p.enabled == true, true)
                end
            end
            if wCondPitch and wCondPitch.set then
                wCondPitch.set(p.pitch, true)
            end
            if wCondYawBase and wCondYawBase.set then
                wCondYawBase.set(p.yawBase, true)
            end
            if wCondYawOff and wCondYawOff.set then
                wCondYawOff.set(p.yawOffset, true)
            end
            if wCondJitter and wCondJitter.set then
                wCondJitter.set(p.yawJitter, true)
            end
            if wCondJitRng and wCondJitRng.set then
                wCondJitRng.set(p.jitterRange, true)
            end
            if wCondJitSpd and wCondJitSpd.set then
                wCondJitSpd.set(p.jitterSpeed, true)
            end
            if wCondDesync and wCondDesync.set then
                wCondDesync.set(p.desyncMode, true)
            end
            if wCondDesL and wCondDesL.set then
                wCondDesL.set(p.desyncLeft, true)
            end
            if wCondDesR and wCondDesR.set then
                wCondDesR.set(p.desyncRight, true)
            end
            if wCondRollMode and wCondRollMode.set then
                wCondRollMode.set(p.rollMode, true)
            end
            if wCondRollAmt and wCondRollAmt.set then
                wCondRollAmt.set(p.rollAmount, true)
            end
            if wCondFakePitch and wCondFakePitch.set then
                wCondFakePitch.set(p.fakePitch, true)
            end
        end
        cfgSyncList[# cfgSyncList + 1] = syncCondWidgets
        local sAaMain = tabAA:newSection("AA BUILDER", "Left")
        local wAaEnabled = bindCfg(sAaMain:newToggle("Enable AA Builder", cfg.aaEnabled, function(v)
            cfg.aaEnabled = v
            if not v then
                AABuilder.release()
            end
        end, {
            cog = {
                {
                    kind = "toggle",
                    label = "Freestanding",
                    get = function()
                        return cfg.aaFreestand
                    end,
                    set = function(v)
                        cfg.aaFreestand = v
                    end
                },
                {
                    kind = "toggle",
                    label = "Anti-Bruteforce",
                    get = function()
                        return cfg.aaAntiBrute
                    end,
                    set = function(v)
                        cfg.aaAntiBrute = v
                    end
                },
                {
                    kind = "toggle",
                    label = "Defensive Burst",
                    get = function()
                        return cfg.aaDefensive
                    end,
                    set = function(v)
                        cfg.aaDefensive = v
                    end
                },
                {
                    kind = "toggle",
                    label = "Respect Manual",
                    get = function()
                        return cfg.aaRespectManual
                    end,
                    set = function(v)
                        cfg.aaRespectManual = v
                    end
                },
                {
                    kind = "toggle",
                    label = "Show Fake Ghost",
                    get = function()
                        return cfg.aaShowFake
                    end,
                    set = function(v)
                        cfg.aaShowFake = v
                    end
                },
                {
                    kind = "toggle",
                    label = "Fake Lag",
                    get = function()
                        return cfg.aaFakeLag
                    end,
                    set = function(v)
                        cfg.aaFakeLag = v
                    end
                },
                {
                    kind = "slider",
                    label = "Lag Limit",
                    min = 0,
                    max = 14,
                    step = 1,
                    suffix = "t",
                    get = function()
                        return cfg.aaLagLimit
                    end,
                    set = function(v)
                        cfg.aaLagLimit = v
                    end
                },
                {
                    kind = "slider",
                    label = "Lag Variation",
                    min = 0,
                    max = 100,
                    step = 5,
                    suffix = "%",
                    get = function()
                        return cfg.aaLagVar
                    end,
                    set = function(v)
                        cfg.aaLagVar = v
                    end
                },
            },
        }), function()
            return cfg.aaEnabled
        end)
        if cfg.aaPreset == "Skeet Jitter" then
            cfg.aaPreset = "Jitter"
        end
        bindCfg(sAaMain:newDropdown("AA Preset", AA_PRESETS, cfg.aaPreset, function(v)
            cfg.aaPreset = v
        end), function()
            return cfg.aaPreset
        end)
        sAaMain:newButton("Apply Preset", function()
            AABuilder.applyPreset(cfg.aaPreset or "Mioclient Meta")
            if wAaEnabled and wAaEnabled.set then
                wAaEnabled.set(true, true)
            end
            syncCondWidgets()
            if type(notify) == "function" then
                pcall(notify, "AA Builder", "Applied & enabled: " .. tostring(cfg.aaPreset), 2.0, false)
            elseif win and win.toast then
                win:toast("AA Builder", "Applied & enabled: " .. tostring(cfg.aaPreset), 2.0)
            end
        end)
        local sAaCond = tabAA:newSection("CONDITION EDITOR", "Right")
        sAaCond:newDropdown("Condition", AA_STATES, editState, function(v)
            editState = v
            syncCondWidgets()
        end)
        wCondEnabled = sAaCond:newToggle("Override Condition", false, function(v)
            if editState ~= "Global" then
                getEditProf().enabled = v
            end
        end)
        wCondPitch = sAaCond:newDropdown("Pitch", {
            "Down",
            "Up",
            "Zero",
            "Jitter",
            "Defensive"
        }, "Down", function(v)
            getEditProf().pitch = v
        end)
        wCondYawBase = sAaCond:newDropdown("Yaw Base", {
            "At Targets",
            "Backward",
            "Forward"
        }, "At Targets", function(v)
            getEditProf().yawBase = v
        end)
        wCondYawOff = sAaCond:newSlider("Yaw Offset", - 180, 180, 0, "°", function(v)
            getEditProf().yawOffset = v
        end)
        wCondJitter = sAaCond:newDropdown("Yaw Jitter", {
            "Off",
            "Center",
            "Offset",
            "3-Way",
            "5-Way",
            "Random",
            "Sway",
            "Spin"
        }, "Center", function(v)
            getEditProf().yawJitter = v
        end)
        wCondJitRng = sAaCond:newSlider("Jitter Range", 0, 90, 26, "°", function(v)
            getEditProf().jitterRange = v
        end)
        wCondJitSpd = sAaCond:newSlider("Jitter Speed", 1, 12, 2, "t", function(v)
            getEditProf().jitterSpeed = v
        end)
        wCondDesync = sAaCond:newDropdown("Desync Mode", {
            "Jitter",
            "Freestand",
            "Anti-Brute",
            "Left",
            "Right"
        }, "Jitter", function(v)
            getEditProf().desyncMode = v
        end)
        wCondDesL = sAaCond:newSlider("Desync Left", 0, 86, 86, "°", function(v)
            getEditProf().desyncLeft = v
        end)
        wCondDesR = sAaCond:newSlider("Desync Right", 0, 86, 86, "°", function(v)
            getEditProf().desyncRight = v
        end)
        wCondRollMode = sAaCond:newDropdown("Roll / Lean", {
            "Off",
            "Follow Side",
            "Opposite Side",
            "Jitter",
            "Sway"
        }, "Follow Side", function(v)
            getEditProf().rollMode = v
        end)
        wCondRollAmt = sAaCond:newSlider("Roll Amount", 0, 100, 80, "%", function(v)
            getEditProf().rollAmount = v
        end)
        wCondFakePitch = sAaCond:newDropdown("Fake Pitch", {
            "Off",
            "Down",
            "Up",
            "Jitter"
        }, "Down", function(v)
            getEditProf().fakePitch = v
        end)
        syncCondWidgets()
    end
    local sInd = tabVisuals:newSection("INDICATORS", "Left")
    bindCfg(sInd:newToggle("Info HUD", cfg.xhairHud, function(v)
        cfg.xhairHud = v
        refreshCrosshairHud(nowSafe())
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Header Brand",
                get = function()
                    return cfg.xhairBrand
                end,
                set = function(v)
                    cfg.xhairBrand = v;
                    refreshCrosshairHud(nowSafe())
                end
            },
            {
                kind = "toggle",
                label = "Accent Line",
                get = function()
                    return cfg.xhairBar
                end,
                set = function(v)
                    cfg.xhairBar = v;
                    refreshCrosshairHud(nowSafe())
                end
            },
            {
                kind = "choice",
                label = "DMG Bind Mode",
                options = {
                    "Auto",
                    "Toggle",
                    "Hold"
                },
                get = function()
                    return cfg.xhairDmgMode
                end,
                set = function(v)
                    cfg.xhairDmgMode = v;
                    refreshCrosshairHud(nowSafe())
                end
            },
        },
    }), function()
        return cfg.xhairHud
    end)
    bindCfg(sInd:newDropdown("Display Items", {
        "Hitchance",
        "Min Damage",
        "Manual",
        "Resolver",
        "Confidence",
        "Hits"
    }, {
        ["Hitchance"] = cfg.xhairHc,
        ["Min Damage"] = cfg.xhairMinDmg,
        ["Manual"] = cfg.xhairManual,
        ["Resolver"] = cfg.xhairRes,
        ["Confidence"] = cfg.xhairCfd,
        ["Hits"] = cfg.xhairHits,
    }, function(picked)
        cfg.xhairHc = (picked["Hitchance"] == true)
        cfg.xhairMinDmg = (picked["Min Damage"] == true)
        cfg.xhairManual = (picked["Manual"] == true)
        cfg.xhairRes = (picked["Resolver"] == true)
        cfg.xhairCfd = (picked["Confidence"] == true)
        cfg.xhairHits = (picked["Hits"] == true)
        refreshCrosshairHud(nowSafe())
    end, {
        multi = true
    }), function()
        return {
            ["Hitchance"] = cfg.xhairHc,
            ["Min Damage"] = cfg.xhairMinDmg,
            ["Manual"] = cfg.xhairManual,
            ["Resolver"] = cfg.xhairRes,
            ["Confidence"] = cfg.xhairCfd,
            ["Hits"] = cfg.xhairHits,
        }
    end)
    bindCfg(sInd:newToggle("Damage Popups", cfg.dmgPopEnabled, function(v)
        cfg.dmgPopEnabled = v
        if not v then
            DamagePopups.clear()
        end
    end, {
        cog = {
            {
                kind = "slider",
                label = "Duration (x0.1s)",
                min = 4,
                max = 25,
                step = 1,
                suffix = "",
                get = function()
                    return cfg.dmgPopDuration
                end,
                set = function(v)
                    cfg.dmgPopDuration = v
                end
            },
        },
    }), function()
        return cfg.dmgPopEnabled
    end)
    bindCfg(sInd:newToggle("Movement Graph", cfg.velGraph, function(v)
        cfg.velGraph = v
        if not v then
            JumpGraph.clear()
        end
    end), function()
        return cfg.velGraph
    end)
    bindCfg(sInd:newToggle("Keystrokes", cfg.keystrokes, function(v)
        cfg.keystrokes = v
        if not v then
            Keystrokes.clear()
        end
    end), function()
        return cfg.keystrokes
    end)
    sInd:newButton("Reset HUD Positions", function()
        cfg.ksDragX, cfg.ksDragY = - 1, - 1
        cfg.velGraphDragX, cfg.velGraphDragY = - 1, - 1
        cfg.pkDragX, cfg.pkDragY = - 1, - 1
        cfg.xhairDragX, cfg.xhairDragY = - 1, - 1
        pcall(saveConfig, false)
    end)
    bindCfg(sInd:newToggle("On-Screen Arrows", cfg.oofEnabled, function(v)
        cfg.oofEnabled = v
        if not v then
            OOFArrows.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Only Offscreen",
                get = function()
                    return cfg.oofOnlyOffscreen
                end,
                set = function(v)
                    cfg.oofOnlyOffscreen = v
                end
            },
            {
                kind = "toggle",
                label = "Pulse",
                get = function()
                    return cfg.oofPulse
                end,
                set = function(v)
                    cfg.oofPulse = v
                end
            },
            {
                kind = "slider",
                label = "Radius",
                min = 45,
                max = 260,
                step = 5,
                suffix = "px",
                get = function()
                    return cfg.oofRadius
                end,
                set = function(v)
                    cfg.oofRadius = v
                end
            },
            {
                kind = "slider",
                label = "Size",
                min = 6,
                max = 22,
                step = 1,
                suffix = "px",
                get = function()
                    return cfg.oofSize
                end,
                set = function(v)
                    cfg.oofSize = v
                end
            },
            {
                kind = "slider",
                label = "Opacity",
                min = 15,
                max = 100,
                step = 5,
                suffix = "%",
                get = function()
                    return cfg.oofOpacity
                end,
                set = function(v)
                    cfg.oofOpacity = v
                end
            },
        },
    }), function()
        return cfg.oofEnabled
    end)
    bindCfg(sInd:newToggle("Penetration Crosshair", cfg.penXhair, function(v)
        cfg.penXhair = v
        if not v then
            PenCrosshair.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Only On Wall",
                get = function()
                    return cfg.penXhairOnlyWall
                end,
                set = function(v)
                    cfg.penXhairOnlyWall = v
                end
            },
            {
                kind = "slider",
                label = "Size",
                min = 2,
                max = 8,
                step = 1,
                suffix = "px",
                get = function()
                    return cfg.penXhairSize
                end,
                set = function(v)
                    cfg.penXhairSize = v
                end
            },
        },
    }), function()
        return cfg.penXhair
    end)
    local sNade = tabVisuals:newSection("GRENADE HELPER", "Left")
    bindCfg(sNade:newToggle("Show Saved Lineups", cfg.nadeHelper, function(v)
        cfg.nadeHelper = v
        if not v then
            Grenades.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Through Walls",
                get = function()
                    return cfg.nadeThroughWalls
                end,
                set = function(v)
                    cfg.nadeThroughWalls = v
                end
            },
        },
    }), function()
        return cfg.nadeHelper
    end)
    bindCfg(sNade:newDropdown("Throw Type", {
        "Stand",
        "Jumpthrow",
        "Run",
        "Crouch"
    }, cfg.nadeThrowType, function(v)
        cfg.nadeThrowType = v
    end), function()
        return cfg.nadeThrowType
    end)
    bindCfg(sNade:newTextbox("Spot Name", "e.g. A Main Smoke", cfg.nadeSpotName, function(v)
        cfg.nadeSpotName = trimStr(v):sub(1, 32)
    end), function()
        return cfg.nadeSpotName
    end)
    sNade:newButton("Save Current Spot", function()
        Grenades.saveCurrentSpot()
    end)
    sNade:newButton("Delete Nearest Spot", function()
        Grenades.deleteNearestSpot()
    end)
    local sPos = tabVisuals:newSection("POSITION HELPER", "Left")
    bindCfg(sPos:newToggle("Show Saved Positions", cfg.posHelper, function(v)
        cfg.posHelper = v
        if not v then
            PositionHelper.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Through Walls",
                get = function()
                    return cfg.posThroughWalls
                end,
                set = function(v)
                    cfg.posThroughWalls = v
                end
            },
        },
    }), function()
        return cfg.posHelper
    end)
    bindCfg(sPos:newDropdown("Position Type", {
        "Hold",
        "Peek",
        "Sniper",
        "Boost",
        "One-Way"
    }, cfg.posType, function(v)
        cfg.posType = v
    end), function()
        return cfg.posType
    end)
    bindCfg(sPos:newTextbox("Position Name", "e.g. Long Hold", cfg.posName, function(v)
        cfg.posName = trimStr(v):sub(1, 32)
    end), function()
        return cfg.posName
    end)
    bindCfg(sPos:newKeybind("Save Position Key", cfg.posSaveKey, function(k)
        cfg.posSaveKey = k
    end, {
        allowClear = true
    }), function()
        return cfg.posSaveKey
    end)
    bindCfg(sPos:newKeybind("Delete Nearest Key", cfg.posDeleteKey, function(k)
        cfg.posDeleteKey = k
    end, {
        allowClear = true
    }), function()
        return cfg.posDeleteKey
    end)
    bindCfg(sPos:newKeybind("Mark One-Way Key", cfg.posOneWayKey, function(k)
        cfg.posOneWayKey = k
    end, {
        allowClear = true
    }), function()
        return cfg.posOneWayKey
    end)
    sPos:newButton("Mark Nearest Enemy One-Way", function()
        PositionHelper.markNearestEnemy()
    end)
    sPos:newButton("Save Current Position", function()
        PositionHelper.save()
    end)
    sPos:newButton("Delete Nearest Position", function()
        PositionHelper.deleteNearest()
    end)
    local sPk = tabVisuals:newSection("PEEK HELPER", "Right")
    bindCfg(sPk:newToggle("Enable Peek Helper", cfg.pkEnabled, function(v)
        cfg.pkEnabled = v
        if not v then
            PeekHelper.clear()
        end
    end), function()
        return cfg.pkEnabled
    end)
    bindCfg(sPk:newKeybind("Analyze Key", cfg.pkKey, function(k)
        cfg.pkKey = k
    end, {
        allowClear = true
    }), function()
        return cfg.pkKey
    end)
    bindCfg(sPk:newSlider("Display Time", 3, 15, cfg.pkHold, " s", function(v)
        cfg.pkHold = v
    end), function()
        return cfg.pkHold
    end)
    bindCfg(sPk:newToggle("Learn Wallbangs", cfg.wbLearn, function(v)
        cfg.wbLearn = v
    end), function()
        return cfg.wbLearn
    end)
    sPk:newButton("Analyze Now", function()
        PeekHelper.analyze()
    end)
    sPk:newButton("Clear Learned Walls", function()
        PeekHelper.clearLearned()
    end)
    local sHat = tabVisuals:newSection("CHINA HAT", "Left")
    bindCfg(sHat:newToggle("Enable China Hat", cfg.hatEnabled, function(v)
        cfg.hatEnabled = v
        if not v then
            ChinaHat.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Through Walls",
                get = function()
                    return cfg.hatThroughWalls
                end,
                set = function(v)
                    cfg.hatThroughWalls = v
                end
            },
            {
                kind = "slider",
                label = "Opacity",
                min = 10,
                max = 100,
                step = 5,
                suffix = "%",
                get = function()
                    return cfg.hatOpacity
                end,
                set = function(v)
                    cfg.hatOpacity = v
                end
            },
            {
                kind = "slider",
                label = "Radius",
                min = 8,
                max = 26,
                step = 1,
                suffix = "",
                get = function()
                    return cfg.hatRadius
                end,
                set = function(v)
                    cfg.hatRadius = v
                end
            },
            {
                kind = "slider",
                label = "Height",
                min = 4,
                max = 16,
                step = 1,
                suffix = "",
                get = function()
                    return cfg.hatHeight
                end,
                set = function(v)
                    cfg.hatHeight = v
                end
            },
        },
    }), function()
        return cfg.hatEnabled
    end)
    bindCfg(sHat:newDropdown("Hat Style", {
        "Solid 3D",
        "Filled",
        "Gradient",
        "Wireframe",
        "Halo"
    }, cfg.hatStyle, function(v)
        cfg.hatStyle = v
    end), function()
        return cfg.hatStyle
    end)
    bindCfg(sHat:newDropdown("Hat Color", {
        "Theme",
        "Theme Pulse",
        "Rainbow"
    }, cfg.hatColor, function(v)
        cfg.hatColor = v
    end), function()
        return cfg.hatColor
    end)
    local sTracer = tabVisuals:newSection("BULLET TRACERS", "Right")
    bindCfg(sTracer:newToggle("Enable Tracers", cfg.tracerEnabled, function(v)
        cfg.tracerEnabled = v
        if not v then
            BulletTracers.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Impact Dot",
                get = function()
                    return cfg.tracerImpact
                end,
                set = function(v)
                    cfg.tracerImpact = v
                end
            },
            {
                kind = "toggle",
                label = "Through Walls",
                get = function()
                    return cfg.tracerThroughWalls
                end,
                set = function(v)
                    cfg.tracerThroughWalls = v
                end
            },
            {
                kind = "toggle",
                label = "Only On Hit",
                get = function()
                    return cfg.tracerOnlyHit
                end,
                set = function(v)
                    cfg.tracerOnlyHit = v
                end
            },
            {
                kind = "slider",
                label = "Duration (x0.1s)",
                min = 3,
                max = 40,
                step = 1,
                suffix = "",
                get = function()
                    return cfg.tracerDuration
                end,
                set = function(v)
                    cfg.tracerDuration = v
                end
            },
            {
                kind = "slider",
                label = "Thickness",
                min = 1,
                max = 6,
                step = 1,
                suffix = "px",
                get = function()
                    return cfg.tracerThickness
                end,
                set = function(v)
                    cfg.tracerThickness = v
                end
            },
        },
    }), function()
        return cfg.tracerEnabled
    end)
    bindCfg(sTracer:newDropdown("Beam Style", {
        "Neon Glow",
        "Solid",
        "Thin"
    }, cfg.tracerStyle, function(v)
        cfg.tracerStyle = v
    end), function()
        return cfg.tracerStyle
    end)
    local sPart = tabVisuals:newSection("PARTICLES", "Right")
    bindCfg(sPart:newToggle("Hit / Kill Particles", cfg.partEnabled, function(v)
        cfg.partEnabled = v
        if not v then
            Particles.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "On Hit",
                get = function()
                    return cfg.partOnHit
                end,
                set = function(v)
                    cfg.partOnHit = v
                end
            },
            {
                kind = "toggle",
                label = "On Kill",
                get = function()
                    return cfg.partOnKill
                end,
                set = function(v)
                    cfg.partOnKill = v
                end
            },
            {
                kind = "toggle",
                label = "Ash Embers",
                get = function()
                    return cfg.partAsh
                end,
                set = function(v)
                    cfg.partAsh = v
                end
            },
            {
                kind = "toggle",
                label = "Falling Lines",
                get = function()
                    return cfg.partLines
                end,
                set = function(v)
                    cfg.partLines = v
                end
            },
            {
                kind = "toggle",
                label = "Through Walls",
                get = function()
                    return cfg.partAlwaysOnTop
                end,
                set = function(v)
                    cfg.partAlwaysOnTop = v
                end
            },
            {
                kind = "slider",
                label = "Amount",
                min = 50,
                max = 200,
                step = 10,
                suffix = "%",
                get = function()
                    return cfg.partAmount
                end,
                set = function(v)
                    cfg.partAmount = v
                end
            },
        },
    }), function()
        return cfg.partEnabled
    end)
    local sHb = tabVisuals:newSection("TARGET HITBOX", "Right")
    bindCfg(sHb:newToggle("Enable Target Hitbox", cfg.hbEnabled, function(v)
        cfg.hbEnabled = v
        if not v then
            TargetHitbox.clear()
        end
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Live Target",
                get = function()
                    return cfg.hbLive
                end,
                set = function(v)
                    cfg.hbLive = v
                end
            },
            {
                kind = "toggle",
                label = "On Shot Ghost",
                get = function()
                    return cfg.hbOnShot
                end,
                set = function(v)
                    cfg.hbOnShot = v
                end
            },
            {
                kind = "toggle",
                label = "Aim Point Dot",
                get = function()
                    return cfg.hbAimPoint
                end,
                set = function(v)
                    cfg.hbAimPoint = v
                end
            },
            {
                kind = "toggle",
                label = "Through Walls",
                get = function()
                    return cfg.hbThroughWalls
                end,
                set = function(v)
                    cfg.hbThroughWalls = v
                end
            },
            {
                kind = "slider",
                label = "Shot Fade (x0.1s)",
                min = 4,
                max = 30,
                step = 2,
                suffix = "",
                get = function()
                    return roundInt((cfg.hbShotTime or 1.2) * 10)
                end,
                set = function(v)
                    cfg.hbShotTime = v / 10
                end
            },
        },
    }), function()
        return cfg.hbEnabled
    end)
    local sTheme = tabMisc:newSection("APPEARANCE", "Left")
    bindCfg(sTheme:newDropdown("Theme", THEME_LIST, cfg.theme, function(v)
        cfg.theme = v
        win:setTheme(v)
    end), function()
        return cfg.theme
    end)
    local sCt = tabMisc:newSection("CLANTAG", "Left")
    bindCfg(sCt:newToggle("Enable Clantag", cfg.clantagEnabled, function(v)
        cfg.clantagEnabled = v
        Clantag.apply()
    end), function()
        return cfg.clantagEnabled
    end)
    local wCtCustom = nil
    local wCtStyle = nil
    bindCfg(sCt:newDropdown("Clantag preset", CLANTAG_PRESETS, cfg.clantagPreset, function(v)
        cfg.clantagPreset = v
        if wCtCustom and wCtCustom.setVisible then
            wCtCustom.setVisible(v == "Custom")
        end
        if wCtStyle and wCtStyle.setVisible then
            wCtStyle.setVisible(v == "Custom")
        end
        Clantag.apply()
    end), function()
        return cfg.clantagPreset
    end)
    wCtCustom = bindCfg(sCt:newTextbox("Custom clantag", "mioclient.me", cfg.clantagCustom, function(v)
        local clean = trimStr(v):sub(1, 32)
        cfg.clantagCustom = clean ~= "" and clean or "mioclient.me"
        Clantag.apply()
    end), function()
        return cfg.clantagCustom
    end)
    wCtStyle = bindCfg(sCt:newDropdown("Animation style", CLANTAG_STYLES, cfg.clantagStyle, function(v)
        cfg.clantagStyle = v
        Clantag.apply()
    end), function()
        return cfg.clantagStyle
    end)
    if wCtCustom and wCtCustom.setVisible then
        wCtCustom.setVisible(cfg.clantagPreset == "Custom")
    end
    if wCtStyle and wCtStyle.setVisible then
        wCtStyle.setVisible(cfg.clantagPreset == "Custom")
    end
    bindCfg(sCt:newSlider("Animation speed", 100, 1000, cfg.clantagSpeed, " ms", function(v)
        cfg.clantagSpeed = v
        Clantag.apply()
    end), function()
        return cfg.clantagSpeed
    end)
    local sTt = tabMisc:newSection("TRASH TALK", "Left")
    bindCfg(sTt:newToggle("Enable Killsay", cfg.ttEnabled, function(v)
        cfg.ttEnabled = v
    end, {
        cog = {
            {
                kind = "toggle",
                label = "Headshot Only",
                get = function()
                    return cfg.ttHeadOnly
                end,
                set = function(v)
                    cfg.ttHeadOnly = v
                end
            },
            {
                kind = "slider",
                label = "Cooldown",
                min = 1,
                max = 15,
                step = 1,
                suffix = "s",
                get = function()
                    return cfg.ttCooldown
                end,
                set = function(v)
                    cfg.ttCooldown = v
                end
            },
        },
    }), function()
        return cfg.ttEnabled
    end)
    local wTtCustom = nil
    bindCfg(sTt:newDropdown("Phrase Pack", {
        "Polite",
        "Custom"
    }, (cfg.ttPreset == "Custom") and "Custom" or "Polite", function(v)
        cfg.ttPreset = v
        if wTtCustom and wTtCustom.setVisible then
            wTtCustom.setVisible(v == "Custom")
        end
    end), function()
        return (cfg.ttPreset == "Custom") and "Custom" or "Polite"
    end)
    wTtCustom = bindCfg(sTt:newTextbox("Custom Phrases", "sit, nt {victim}, folded", cfg.ttCustom, function(v)
        cfg.ttCustom = trimStr(v):sub(1, 240)
    end), function()
        return cfg.ttCustom
    end)
    if wTtCustom and wTtCustom.setVisible then
        wTtCustom.setVisible(cfg.ttPreset == "Custom")
    end
    do
        local sDs = tabMisc:newSection("DEATH SAY", "Left")
        bindCfg(sDs:newToggle("Enable Death Say", cfg.dsEnabled, function(v)
            cfg.dsEnabled = v
        end, {
            cog = {
                {
                    kind = "toggle",
                    label = "Resend If Blocked",
                    get = function()
                        return cfg.dsResend
                    end,
                    set = function(v)
                        cfg.dsResend = v
                    end
                },
                {
                    kind = "slider",
                    label = "Cooldown",
                    min = 1,
                    max = 15,
                    step = 1,
                    suffix = "s",
                    get = function()
                        return cfg.dsCooldown
                    end,
                    set = function(v)
                        cfg.dsCooldown = v
                    end
                },
            },
        }), function()
            return cfg.dsEnabled
        end)
        bindCfg(sDs:newDropdown("Phrase Pack", {
            "Lag",
            "Custom"
        }, cfg.dsPreset, function(v)
            cfg.dsPreset = v
            if hudRefs.dsCustom and hudRefs.dsCustom.setVisible then
                hudRefs.dsCustom.setVisible(v == "Custom")
            end
        end), function()
            return cfg.dsPreset
        end)
        hudRefs.dsCustom = bindCfg(sDs:newTextbox("Custom Phrases", "ping diff, w pingplay", cfg.dsCustom, function(v)
            cfg.dsCustom = trimStr(v):sub(1, 240)
        end), function()
            return cfg.dsCustom
        end)
        if hudRefs.dsCustom and hudRefs.dsCustom.setVisible then
            hudRefs.dsCustom.setVisible(cfg.dsPreset == "Custom")
        end
    end
    local sSnd = tabMisc:newSection("SOUNDS", "Right")
    bindCfg(sSnd:newToggle("Hitsound", cfg.hsEnabled, function(v)
        cfg.hsEnabled = v
        Sounds.apply()
    end, {
        cog = {
            {
                kind = "slider",
                label = "Volume",
                min = 10,
                max = 200,
                step = 5,
                suffix = "%",
                get = function()
                    return cfg.hsVolume
                end,
                set = function(v)
                    cfg.hsVolume = v;
                    Sounds.apply()
                end
            },
            {
                kind = "slider",
                label = "Pitch",
                min = 50,
                max = 200,
                step = 5,
                suffix = "%",
                get = function()
                    return cfg.hsPitch
                end,
                set = function(v)
                    cfg.hsPitch = v;
                    Sounds.apply()
                end
            },
        },
    }), function()
        return cfg.hsEnabled
    end)
    local wHsCustom = nil
    bindCfg(sSnd:newDropdown("Hitsound preset", SOUND_PRESETS, cfg.hsPreset, function(v)
        cfg.hsPreset = v
        if wHsCustom and wHsCustom.setVisible then
            wHsCustom.setVisible(v == "Custom")
        end
        Sounds.apply()
    end), function()
        return cfg.hsPreset
    end)
    wHsCustom = bindCfg(sSnd:newTextbox("Hitsound ID", "rbxassetid://...", cfg.hsCustomId, function(v)
        cfg.hsCustomId = trimStr(v)
        Sounds.apply()
    end), function()
        return cfg.hsCustomId
    end)
    if wHsCustom and wHsCustom.setVisible then
        wHsCustom.setVisible(cfg.hsPreset == "Custom")
    end
    bindCfg(sSnd:newToggle("Killsound", cfg.ksEnabled, function(v)
        cfg.ksEnabled = v
        Sounds.apply()
    end, {
        cog = {
            {
                kind = "slider",
                label = "Volume",
                min = 10,
                max = 200,
                step = 5,
                suffix = "%",
                get = function()
                    return cfg.ksVolume
                end,
                set = function(v)
                    cfg.ksVolume = v;
                    Sounds.apply()
                end
            },
            {
                kind = "slider",
                label = "Pitch",
                min = 50,
                max = 200,
                step = 5,
                suffix = "%",
                get = function()
                    return cfg.ksPitch
                end,
                set = function(v)
                    cfg.ksPitch = v;
                    Sounds.apply()
                end
            },
        },
    }), function()
        return cfg.ksEnabled
    end)
    local wKsCustom = nil
    bindCfg(sSnd:newDropdown("Killsound preset", SOUND_PRESETS, cfg.ksPreset, function(v)
        cfg.ksPreset = v
        if wKsCustom and wKsCustom.setVisible then
            wKsCustom.setVisible(v == "Custom")
        end
        Sounds.apply()
    end), function()
        return cfg.ksPreset
    end)
    wKsCustom = bindCfg(sSnd:newTextbox("Killsound ID", "rbxassetid://...", cfg.ksCustomId, function(v)
        cfg.ksCustomId = trimStr(v)
        Sounds.apply()
    end), function()
        return cfg.ksCustomId
    end)
    if wKsCustom and wKsCustom.setVisible then
        wKsCustom.setVisible(cfg.ksPreset == "Custom")
    end
    local sWin = tabMisc:newSection("WINDOW", "Right")
    bindCfg(sWin:newToggle("Debug Logs", cfg.debugLogs, function(v)
        cfg.debugLogs = v
    end), function()
        return cfg.debugLogs
    end)
    bindCfg(sWin:newKeybind("Menu Keybind", cfg.toggleKey, function(k)
        cfg.toggleKey = k
        ZioBridge.setToggleKey(k)
    end), function()
        return cfg.toggleKey
    end)
    sWin:newButton("Hide Menu", function()
        ZioBridge.close()
    end)
    do
        local cfgsDbKey = "mioclient.cfgs.v1." .. uidStr
        local savedConfigs = {}
        local rawC = PersistStore.read(cfgsDbKey)
        if type(rawC) ~= "table" and uidStr ~= "0" then
            rawC = PersistStore.read("mioclient.cfgs.v1.0")
        end
        if type(rawC) == "table" then
            for k, v in pairs(rawC) do
                if type(k) == "string" and # k > 0 and type(v) == "table" then
                    savedConfigs[k] = v
                end
            end
        end
        local function cloneCfgSnapshot(src)
            local out = {}
            for k, defVal in pairs(DEFAULT_CFG) do
                if k ~= "posX" and k ~= "posY" then
                    if k == "aaProfiles" then
                        out[k] = mergeAAProfiles(type(src) == "table" and src.aaProfiles or nil)
                    else
                        local v = (type(src) == "table") and src[k] or nil
                        if v ~= nil and type(v) == type(defVal) then
                            out[k] = v
                        else
                            out[k] = defVal
                        end
                    end
                end
            end
            return out
        end
        if savedConfigs["Default"] == nil then
            savedConfigs["Default"] = cloneCfgSnapshot(DEFAULT_CFG)
        end
        local function flushConfigsDb()
            PersistStore.write(cfgsDbKey, savedConfigs)
        end
        flushConfigsOnShutdown = flushConfigsDb
        local function getSortedConfigNames()
            local names = {}
            for name in pairs(savedConfigs) do
                if type(name) == "string" and # name > 0 then
                    names[# names + 1] = name
                end
            end
            table.sort(names)
            if # names == 0 then
                names[1] = "Default"
            end
            return names
        end
        local function toastCfg(msg)
            atLog(120, 215, 255, "[mioclient CFG] " .. msg)
            if type(notify) == "function" then
                pcall(notify, "Configs", msg, 2.2, false)
            elseif win and win.toast then
                win:toast("Configs", msg, 2.2)
            end
        end
        local function applyConfigTable(src, labelMsg)
            if type(src) ~= "table" then
                return false
            end
            local keepX, keepY = cfg.posX, cfg.posY
            for k, defVal in pairs(DEFAULT_CFG) do
                if k ~= "posX" and k ~= "posY" then
                    if k == "aaProfiles" then
                        cfg.aaProfiles = mergeAAProfiles(src.aaProfiles)
                    else
                        local v = src[k]
                        if v ~= nil and type(v) == type(defVal) then
                            cfg[k] = v
                        else
                            cfg[k] = defVal
                        end
                    end
                end
            end
            cfg.posX, cfg.posY = keepX, keepY
            if not NeverloseUI.THEMES[cfg.theme] then
                cfg.theme = DEFAULT_CFG.theme
            end
            if type(normalizeSoundPreset) == "function" then
                cfg.hsPreset = normalizeSoundPreset(cfg.hsPreset, DEFAULT_CFG.hsPreset)
                cfg.ksPreset = normalizeSoundPreset(cfg.ksPreset, DEFAULT_CFG.ksPreset)
            end
            cfg.maxDesync = mClamp(roundInt(cfg.maxDesync or 86), 35, 86)
            cfg.missLimit = mClamp(roundInt(cfg.missLimit or 2), 1, 5)
            cfg.tracerDuration = mClamp(roundInt(cfg.tracerDuration or 15), 3, 40)
            cfg.penXhairSize = mClamp(roundInt(cfg.penXhairSize or 3), 2, 8)
            for i = 1, # cfgSyncList do
                cfgSyncList[i]()
            end
            if wCtCustom and wCtCustom.setVisible then
                wCtCustom.setVisible(cfg.clantagPreset == "Custom")
                if wCtStyle and wCtStyle.setVisible then
                    wCtStyle.setVisible(cfg.clantagPreset == "Custom")
                end
            end
            if wHsCustom and wHsCustom.setVisible then
                wHsCustom.setVisible(cfg.hsPreset == "Custom")
            end
            if wKsCustom and wKsCustom.setVisible then
                wKsCustom.setVisible(cfg.ksPreset == "Custom")
            end
            if wTtCustom and wTtCustom.setVisible then
                wTtCustom.setVisible(cfg.ttPreset == "Custom")
            end
            if hudRefs.dsCustom and hudRefs.dsCustom.setVisible then
                hudRefs.dsCustom.setVisible(cfg.dsPreset == "Custom")
            end
            if hudRefs.hsApplyVis then
                hudRefs.hsApplyVis()
            end
            win:setTheme(cfg.theme)
            ZioBridge.setToggleKey(cfg.toggleKey)
            Sounds.apply()
            Clantag.apply()
            if not cfg.partEnabled then
                Particles.clear()
            end
            if not cfg.nadeHelper then
                Grenades.clear()
            end
            if not cfg.posHelper then
                PositionHelper.clear()
            end
            if not cfg.pkEnabled then
                PeekHelper.clear()
            end
            if not cfg.hbEnabled then
                TargetHitbox.clear()
            end
            if not cfg.hatEnabled then
                ChinaHat.clear()
            end
            if not cfg.dmgPopEnabled then
                DamagePopups.clear()
            end
            if not cfg.velGraph then
                JumpGraph.clear()
            end
            if not cfg.keystrokes then
                Keystrokes.clear()
            end
            if not cfg.oofEnabled then
                OOFArrows.clear()
            end
            if not cfg.penXhair then
                PenCrosshair.clear()
            end
            if not cfg.tracerEnabled then
                BulletTracers.clear()
            end
            if not cfg.jsEnabled then
                Jumpscout.clear()
            end
            if not cfg.aaEnabled then
                AABuilder.release()
            end
            if not cfg.autoHc then
                AutoHC.clear()
            else
                ahc.lastAppliedHC, ahc.lastHeadHC, ahc.lastBodyHC, ahc.lastLimbHC = nil, nil, nil, nil
            end
            refreshCrosshairHud(nowSafe())
            saveConfig(false)
            if labelMsg then
                toastCfg(labelMsg)
            end
            return true
        end
        local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        local B64_LUT = {}
        for i = 1, # B64_CHARS do
            B64_LUT[string.byte(B64_CHARS, i)] = i - 1
        end
        local function b64Encode(data)
            local out = {}
            local len = # data
            local i = 1
            while i <= len do
                local b1 = string.byte(data, i) or 0
                local b2 = string.byte(data, i + 1)
                local b3 = string.byte(data, i + 2)
                local n = b1 * 65536 + (b2 or 0) * 256 + (b3 or 0)
                local c1 = mFloor(n / 262144) % 64 + 1
                local c2 = mFloor(n / 4096) % 64 + 1
                local c3 = mFloor(n / 64) % 64 + 1
                local c4 = n % 64 + 1
                out[# out + 1] = string.sub(B64_CHARS, c1, c1)
                out[# out + 1] = string.sub(B64_CHARS, c2, c2)
                out[# out + 1] = b2 and string.sub(B64_CHARS, c3, c3) or "="
                out[# out + 1] = b3 and string.sub(B64_CHARS, c4, c4) or "="
                i = i + 3
            end
            return table.concat(out)
        end
        local function b64Decode(str)
            local clean = tostring(str or ""):gsub("[^A-Za-z0-9+/=]", "")
            local out = {}
            local len = # clean
            local i = 1
            while i <= len do
                local a = B64_LUT[string.byte(clean, i)]
                local b = B64_LUT[string.byte(clean, i + 1)]
                if not a or not b then
                    break
                end
                local cByte = string.byte(clean, i + 2)
                local dByte = string.byte(clean, i + 3)
                local c = (cByte and cByte ~= 61) and B64_LUT[cByte] or nil
                local d = (dByte and dByte ~= 61) and B64_LUT[dByte] or nil
                local n = a * 262144 + b * 4096 + (c or 0) * 64 + (d or 0)
                out[# out + 1] = string.char(mFloor(n / 65536) % 256)
                if c ~= nil then
                    out[# out + 1] = string.char(mFloor(n / 256) % 256)
                end
                if d ~= nil then
                    out[# out + 1] = string.char(n % 256)
                end
                i = i + 4
            end
            return table.concat(out)
        end
        local function buildDeltaSnapshot(src)
            local delta = {}
            for k, defVal in pairs(DEFAULT_CFG) do
                if k ~= "posX" and k ~= "posY" then
                    if k == "aaProfiles" then
                        local curP = mergeAAProfiles(type(src) == "table" and src.aaProfiles or nil)
                        local defP = DEFAULT_CFG.aaProfiles
                        local aaDiff = {}
                        local hasAaDiff = false
                        for st, sp in pairs(curP) do
                            local dp = defP and defP[st]
                            if type(dp) == "table" then
                                local stDiff = {}
                                local hasSt = false
                                for pk, pv in pairs(sp) do
                                    if dp[pk] ~= pv then
                                        stDiff[pk] = pv
                                        hasSt = true
                                    end
                                end
                                if hasSt then
                                    aaDiff[st] = stDiff
                                    hasAaDiff = true
                                end
                            end
                        end
                        if hasAaDiff then
                            delta.aaProfiles = aaDiff
                        end
                    else
                        local v = (type(src) == "table") and src[k] or nil
                        if v ~= nil and type(v) == type(defVal) and v ~= defVal then
                            delta[k] = v
                        end
                    end
                end
            end
            return delta
        end
        local function encodeCfgJson(t)
            local delta = buildDeltaSnapshot(t)
            local rawJson = encodeJsonRaw(delta)
            if not rawJson then
                return nil
            end
            return "AT2:" .. b64Encode(rawJson)
        end
        local function decodeCfgJson(raw)
            local s = trimStr(raw or "")
            if # s < 2 then
                return nil
            end
            if s:sub(1, 4) == "AT2:" then
                local decoded = b64Decode(s:sub(5))
                return decodeJsonRaw(decoded)
            end
            if s:sub(1, 7) == "ATCFG1:" then
                s = s:sub(8)
            end
            return decodeJsonRaw(s)
        end
        local namesInit = getSortedConfigNames()
        local selectedCfgName = namesInit[1] or "Default"
        local newCfgName = ""
        local importText = ""
        local sCfgList = tabConfigs:newSection("CONFIG LIST", "Left")
        local wCfgDrop = sCfgList:newDropdown("Selected Config", namesInit, selectedCfgName, function(v)
            selectedCfgName = v
        end)
        local wCfgNameBox = sCfgList:newTextbox("Config Name", "e.g. scout", "", function(v)
            newCfgName = trimStr(v):sub(1, 24)
        end)
        sCfgList:newButton("Load Selected", function()
            local snap = savedConfigs[selectedCfgName]
            if type(snap) ~= "table" then
                toastCfg("Config not found: " .. tostring(selectedCfgName))
                return
            end
            applyConfigTable(snap, "Loaded '" .. selectedCfgName .. "'")
        end)
        sCfgList:newButton("Save / Create", function()
            local typed = trimStr((wCfgNameBox and wCfgNameBox.get and wCfgNameBox.get()) or newCfgName):sub(1, 24)
            local targetName = (typed ~= "") and typed or selectedCfgName
            if targetName == "" then
                targetName = "Default"
            end
            savedConfigs[targetName] = cloneCfgSnapshot(cfg)
            flushConfigsDb()
            saveConfig(false)
            selectedCfgName = targetName
            newCfgName = ""
            if wCfgNameBox and wCfgNameBox.set then
                wCfgNameBox.set("", true)
            end
            if wCfgDrop and wCfgDrop.setOptions then
                wCfgDrop.setOptions(getSortedConfigNames(), selectedCfgName)
            end
            toastCfg("Saved '" .. targetName .. "'")
        end)
        sCfgList:newButton("Delete Selected", function()
            if selectedCfgName == "Default" then
                toastCfg("Cannot delete Default")
                return
            end
            if savedConfigs[selectedCfgName] ~= nil then
                local removed = selectedCfgName
                savedConfigs[removed] = nil
                flushConfigsDb()
                local nextList = getSortedConfigNames()
                selectedCfgName = nextList[1] or "Default"
                if wCfgDrop and wCfgDrop.setOptions then
                    wCfgDrop.setOptions(nextList, selectedCfgName)
                end
                toastCfg("Deleted '" .. removed .. "'")
            end
        end)
        sCfgList:newButton("Reset to Default", function()
            applyConfigTable(DEFAULT_CFG, "Reset to Default")
        end)
        local sCfgShare = tabConfigs:newSection("IMPORT / EXPORT", "Right")
        local wImportBox = nil
        sCfgShare:newButton("Export Config", function()
            local encoded = encodeCfgJson(cloneCfgSnapshot(cfg))
            if not encoded then
                toastCfg("Export failed (no JSON encoder)")
                return
            end
            if wImportBox and wImportBox.set then
                wImportBox.set(encoded, true)
            end
            if type(setclipboard) == "function" then
                pcall(setclipboard, encoded)
                toastCfg("Copied to clipboard (" .. tostring(# encoded) .. " chars)")
            else
                if wImportBox and wImportBox.tb then
                    pcall(function()
                        wImportBox.tb:CaptureFocus()
                        wImportBox.tb.SelectionStart = 1
                        wImportBox.tb.CursorPosition = # encoded + 1
                    end)
                end
                local exportLine = "[mioclient EXPORT] " .. encoded
                if type(client) == "table" and type(client.log) == "function" then
                    pcall(client.log, exportLine)
                else
                    rawPrint(exportLine)
                end
                toastCfg("Code selected (" .. tostring(# encoded) .. "ch) \226\128\148 press Ctrl+C")
            end
        end)
        wImportBox = sCfgShare:newTextbox("Config Code", "AT2:...", "", function(v)
            importText = trimStr(v)
        end)
        sCfgShare:newButton("Import Config", function()
            local raw = (wImportBox and wImportBox.get and trimStr(wImportBox.get())) or importText
            local parsed = decodeCfgJson(raw)
            if type(parsed) ~= "table" then
                toastCfg("Invalid config code")
                return
            end
            applyConfigTable(parsed, "Imported config")
            if wImportBox and wImportBox.set then
                wImportBox.set("", true)
            end
            importText = ""
        end)
    end
    local function stepTick()
        if not alive then
            return
        end
        local combatActive = (cfg.resEnabled == true) or (cfg.baimEnabled == true)
        if not combatActive then
            if lastCombatActive then
                lastCombatActive = false
                for _, rec in pairs(records) do
                    rec.pForceYaw, rec.pOffset, rec.pForcePitch, rec.pPitchVal, rec.pBaim, rec.pSafe, rec.pBodyOnly = nil, nil, nil, nil, nil, nil, nil
                end
                if type(plist) == "table" and type(plist.reset_all) == "function" then
                    pcall(plist.reset_all)
                end
            end
        end
        local jsActive = cfg.jsEnabled and Jumpscout.step() or false
        if not cfg.jsEnabled and Jumpscout.isActive() then
            Jumpscout.clear()
        end
        local needEnemyCache = (cfg.partEnabled == true) or (cfg.tracerEnabled == true) or (cfg.dmgPopEnabled == true)
        if not combatActive and not cfg.autoHc and not cfg.aaEnabled and not needEnemyCache then
            if ahc.lastAppliedHC ~= nil or ahc.lastHeadHC ~= nil or ahc.lastBodyHC ~= nil or ahc.lastLimbHC ~= nil then
                AutoHC.clear()
            end
            AABuilder.release()
            return
        end
        local curTick = getCurTick()
        local eyePos = getEyePos()
        local curTarget = (type(rage) == "table") and safeCall(rage.get_target) or nil
        local prioSlot = curTarget and curTarget.slot or nil
        local enemies = (type(entity) == "table" and type(entity.get_enemies) == "function") and entity.get_enemies() or {}
        local foundPrio = false
        local closestEnemy, closestPos, closestDistSq = nil, nil, math.huge
        if combatActive then
            lastCombatActive = true
        end
        for i = 1, # enemies do
            local enemy = enemies[i]
            local slot = type(entity.get_player_slot) == "function" and safeCall(entity.get_player_slot, enemy) or nil
            local rec, isPrio, due = nil, false, false
            if type(slot) == "number" then
                rec = getRec(slot)
                isPrio = (prioSlot ~= nil and slot == prioSlot) or (prioSlot == nil and not foundPrio)
                local nextAt = rec.nextSolveTick
                due = isPrio or nextAt == nil or curTick >= nextAt or nextAt - curTick > 32
                if due then
                    rec.nextSolveTick = curTick + (nextAt and 16 or (1 + slot % 16))
                end
            end
            local isUp = due and (type(entity.is_alive) ~= "function" or safeCall(entity.is_alive, enemy) == true)
            if isUp then
                local cPos = type(entity.get_player_hitbox_position) == "function" and coerceVec3(safeCall(entity.get_player_hitbox_position, enemy, "chest")) or nil
                if not cPos and type(entity.get_player_position) == "function" then
                    local ep = coerceVec3(safeCall(entity.get_player_position, enemy))
                    if ep then
                        cPos = ep + Vector3.new(0, 2.2, 0)
                    end
                end
                if cPos then
                    lastEnemyPos[slot] = cPos
                end
            end
            if combatActive then
                if due and not isUp then
                    clearPlistCache(enemy, rec)
                elseif isUp then
                    local okS, solved = pcall(solveEnemy, enemy, slot, rec, eyePos, curTick, isPrio)
                    if okS and solved and isPrio then
                        foundPrio = true
                    end
                    if not okS and nowSafe() >= (NeuralResolver.nextErrorAt or 0) then
                        NeuralResolver.nextErrorAt = nowSafe() + 5
                        print("[mioclient] resolver error: " .. tostring(solved))
                    end
                end
            end
            if (cfg.autoHc or cfg.aaEnabled) and eyePos and type(entity.is_alive) == "function" and safeCall(entity.is_alive, enemy) == true then
                local ePos = type(entity.get_player_position) == "function" and coerceVec3(safeCall(entity.get_player_position, enemy)) or nil
                if ePos then
                    local dx, dy, dz = ePos.X - eyePos.X, ePos.Y - eyePos.Y, ePos.Z - eyePos.Z
                    local dSq = dx * dx + dy * dy + dz * dz
                    if dSq < closestDistSq then
                        closestDistSq = dSq
                        closestEnemy = enemy
                        closestPos = ePos
                    end
                end
            end
        end
        if cfg.aaEnabled then
            pcall(AABuilder.stepTick, eyePos, closestPos, curTick)
        else
            AABuilder.release()
        end
        if cfg.autoHc and not jsActive then
            local ok, err = pcall(AutoHC.step, curTarget, closestEnemy, closestPos, eyePos, curTick)
            if not ok and nowSafe() >= (ahc.nextErrorAt or 0) then
                ahc.nextErrorAt = nowSafe() + 5
                print("[mioclient] auto hc error: " .. tostring(err))
            end
        elseif jsActive then
            ahc.lastTickAt = nowSafe()
        elseif (not cfg.autoHc) and (not jsActive) and (ahc.lastAppliedHC ~= nil or ahc.lastHeadHC ~= nil or ahc.lastBodyHC ~= nil or ahc.lastLimbHC ~= nil) then
            AutoHC.clear()
        end
    end
    client.set_event_callback("aim_fire", function(e)
        if not alive then
            return
        end
        if type(e) ~= "table" then
            e = {
                target = e
            }
        end
        local slot = e.target
        if slot == nil and e.player and type(entity) == "table" and type(entity.get_player_slot) == "function" then
            slot = safeCall(entity.get_player_slot, e.player)
        end
        local aimPt = coerceVec3(e.point) or resolveVictimWorldPos(slot, e, nil, e.hitbox or "head")
        BulletTracers.onFire(e.id, aimPt)
        KnifeDT.onFire()
        AABuilder.onShot()
        if slot == nil then
            return
        end
        local rec = getRec(slot)
        local nm = getShotTargetName(slot, e)
        pushShot(e.id, slot, rec.offset, rec.lastBucket, rec.tag, e.hitchance, e.hitbox, nm, aimPt)
        local shot = (e.id ~= nil) and activeShots[e.id] or nil
        if shot then
            shot.nKey = rec.nKey
            shot.hsSnap = rec.hs and rec.hs.last or nil
            shot.air = Jumpscout.isActive()
        end
        TargetHitbox.onFire(e.id, e.player or slot, e.hitbox, aimPt)
        Particles.rememberOrigin(getEventSlot(slot), aimPt)
    end)
    client.set_event_callback("aim_hit", function(e, hbArg, dmgArg)
        if not alive then
            return
        end
        if type(e) ~= "table" then
            e = {
                target = e,
                hitbox = hbArg,
                damage = dmgArg
            }
        end
        local slot, recShot = resolveShotSlot(e)
        local nm = (recShot and recShot.name) or getShotTargetName(slot, e)
        local rawHb = (type(e) == "table" and e.hitbox) or (recShot and recShot.hb) or "body"
        local hb = (rawHb == 0 or tostring(rawHb) == "0") and "head" or tostring(rawHb)
        local dmg = (type(e) == "table" and finite(e.damage)) and roundInt(e.damage) or 0
        local remHp = (type(e) == "table" and finite(e.health_remaining)) and roundInt(e.health_remaining) or nil
        local usedOff = (recShot and recShot.offset) or 0
        local usedBucket = (recShot and recShot.bucket) or "STAND"
        local usedTag = (recShot and recShot.tag) or "MEM"
        local hbLow = hb:lower()
        local isGunHit = (recShot ~= nil) or hbLow:find("head", 1, true) ~= nil or dmg >= 20
        local recHbLow = recShot and string.lower(tostring(recShot.hb or "")) or ""
        local isSpreadClip = isGunHit and dmg > 0 and dmg <= 12 and ((hbLow:find("arm", 1, true) ~= nil or hbLow:find("leg", 1, true) ~= nil) and (recHbLow:find("head", 1, true) ~= nil or recHbLow:find("chest", 1, true) ~= nil or recHbLow:find("pelvis", 1, true) ~= nil))
        if slot ~= nil and isGunHit and not isSpreadClip then
            local rec = getRec(slot)
            usedOff = (recShot and recShot.offset) or rec.offset
            usedBucket = (recShot and recShot.bucket) or rec.lastBucket or "STAND"
            usedTag = (recShot and recShot.tag) or rec.tag or usedTag
            local usedSide = (usedOff > 6 and 1) or (usedOff < - 6 and - 1) or 0
            rec.misses = 0
            if hb:lower():find("head", 1, true) and (rec.unkHeadMisses or 0) > 0 then
                rec.unkHeadMisses = mMax(0, rec.unkHeadMisses - 1)
            end
            rec.hits = rec.hits + 1
            rec.lastMissSide = 0
            rec.lockedOffset = usedOff
            if usedSide ~= 0 then
                rec.lockedSide = usedSide
            end
            rec.lockConf = mClamp(rec.lockConf + 0.35, 0, 1)
            local bMem = rec.mem[usedBucket]
            if not bMem then
                bMem = {
                    side = 0,
                    offset = 0,
                    conf = 0,
                    hits = 0,
                    misses = 0
                }
                rec.mem[usedBucket] = bMem
            end
            bMem.misses = 0
            bMem.hits = bMem.hits + 1
            bMem.offset = usedOff
            if usedSide ~= 0 then
                bMem.side = usedSide
            end
            bMem.conf = mClamp(bMem.conf + 0.42, 0, 1)
            NeuralResolver.onHit(rec, (recShot and recShot.nKey) or usedBucket, usedOff, hb)
            HsResolver.onHit(rec, recShot and recShot.hsSnap or nil, usedBucket, usedOff, hb)
        end
        local hitPos = (cfg.partEnabled or cfg.dmgPopEnabled or cfg.tracerEnabled) and resolveVictimWorldPos(slot, e, recShot, hb) or nil
        if cfg.partEnabled then
            local victimSlot = getEventSlot(slot)
            if remHp ~= nil and remHp <= 0 and cfg.partOnKill then
                Particles.onKillDedup(victimSlot, hitPos)
            elseif hitPos then
                Particles.rememberOrigin(victimSlot, hitPos)
                Particles.spawnBurst(hitPos, false)
            end
        end
        if cfg.dmgPopEnabled and hitPos and dmg > 0 then
            local isHead = hb:lower():find("head", 1, true) ~= nil
            local armor = (slot ~= nil and type(entity) == "table" and type(entity.get_player_armor) == "function") and safeCall(entity.get_player_armor, slot) or 0
            local isKill = (remHp ~= nil and remHp <= 0)
            DamagePopups.spawn(hitPos, dmg, isHead, finite(armor) and armor > 0, isKill)
        end
        if remHp ~= nil and remHp <= 0 and isGunHit then
            TrashTalk.onKill(getEventSlot(slot), nm, hbLow:find("head", 1, true) ~= nil)
        end
        if isSpreadClip then
            AutoHC.onSpreadMiss(recShot and recShot.air)
        elseif isGunHit then
            AutoHC.onHit(recShot and recShot.air)
        end
        local hitShotId = (type(e) == "table") and e.id or nil
        if hitShotId ~= nil then
            TargetHitbox.markShot(hitShotId, true)
        end
        BulletTracers.markShot(hitShotId, true, hitPos)
        local hcNum = (type(e) == "table" and finite(e.hitchance) and e.hitchance > 0 and roundInt(e.hitchance)) or (recShot and finite(recShot.hc) and recShot.hc > 0 and roundInt(recShot.hc)) or (cfg.autoHc and ahc.currentHC or 0)
        atLog(130, 240, 145, string.format("[mioclient] hit %s in %s for -%d hp | hc %d%% | %+d\194\176 | %s", nm, hb, dmg, hcNum, usedOff, string.lower(tostring(usedBucket))))
    end)
    client.set_event_callback("aim_miss", function(e, hbArg, reasonArg)
        if not alive then
            return
        end
        if type(e) ~= "table" then
            e = {
                target = e,
                hitbox = hbArg,
                reason = reasonArg
            }
        end
        local slot, recShot = resolveShotSlot(e)
        if type(e) == "table" and e.id ~= nil then
            TargetHitbox.markShot(e.id, false)
            BulletTracers.markShot(e.id, false)
        end
        local reason = (type(e) == "table" and tostring(e.reason or "unknown")) or "unknown"
        local rLow = string.lower(reason)
        local nm = (recShot and recShot.name) or getShotTargetName(slot, e)
        local hb = tostring((type(e) == "table" and e.hitbox) or (recShot and recShot.hb) or "head")
        local usedOff = (recShot and recShot.offset) or 0
        local hcNum = (type(e) == "table" and finite(e.hitchance) and e.hitchance > 0 and roundInt(e.hitchance)) or (recShot and finite(recShot.hc) and recShot.hc > 0 and roundInt(recShot.hc)) or (cfg.autoHc and ahc.currentHC or 0)
        local stateTxt = string.lower(tostring((recShot and recShot.bucket) or "stand"))
        if rLow:find("spread", 1, true) then
            AutoHC.onSpreadMiss(recShot and recShot.air)
            atLog(255, 195, 85, string.format("[mioclient] missed due to %s | %+d\194\176 | hc %d%% | %s", reason, usedOff, hcNum, stateTxt))
            return
        end
        if rLow:find("death", 1, true) or rLow:find("occlus", 1, true) or rLow:find("lagcomp", 1, true) or rLow:find("rewind", 1, true) or rLow:find("backtrack", 1, true) then
            atLog(200, 185, 255, string.format("[mioclient] missed due to %s | %+d\194\176 | hc %d%% | %s", reason, usedOff, hcNum, stateTxt))
            return
        end
        if slot ~= nil then
            local rec = getRec(slot)
            usedOff = (recShot and recShot.offset) or rec.offset
            local usedBucket = (recShot and recShot.bucket) or rec.lastBucket or "STAND"
            rec.misses = rec.misses + 1
            rec.lastMissSide = (usedOff >= 0) and 1 or - 1
            if rec.misses == 1 then
                rec.bruteSign, rec.bruteFirst = - rec.lastMissSide, usedOff
            end
            rec.lockConf = mClamp(rec.lockConf - 0.50, 0, 1)
            if rec.lockConf < 0.15 then
                rec.lockedSide = 0
            end
            local bMem = rec.mem[usedBucket]
            if bMem then
                bMem.misses = bMem.misses + 1
                bMem.conf = mClamp(bMem.conf - 0.55, 0, 1)
                if bMem.conf < 0.20 then
                    bMem.side = 0
                end
            end
            NeuralResolver.onMiss(rec, (recShot and recShot.nKey) or usedBucket, usedOff)
            HsResolver.onMiss(rec, recShot and recShot.hsSnap or nil, usedBucket, usedOff, rLow:find("resolver", 1, true) ~= nil)
            if rLow:find("resolver", 1, true) then
                rec.resMiss = (rec.resMiss or 0) + 1
                if cfg.resMode == "Debug" and (rec.misses % mMax(1, cfg.missLimit)) == 0 then
                    rec.debugIdx = (rec.debugIdx % # DEBUG_ANGLES) + 1
                end
                atLog(255, 95, 95, string.format("[mioclient] missed due to resolver | %+d\194\176 | hc %d%% | %s", usedOff, hcNum, string.lower(tostring(usedBucket))))
            elseif cfg.resAntiExploit then
                local isHead = hb:lower():find("head", 1, true) ~= nil or hb == ""
                if isHead then
                    rec.unkHeadMisses = (rec.unkHeadMisses or 0) + 1
                end
                rec.defensiveUntilTick = getCurTick() + 48
                atLog(255, 115, 165, string.format("[mioclient] missed due to %s | %+d\194\176 | hc %d%% | %s", reason, usedOff, hcNum, string.lower(tostring(usedBucket))))
            end
        end
    end)
    client.set_event_callback("player_spawn", function(e)
        if not alive or type(e) ~= "table" then
            return
        end
        if isLocalAttacker(e.player or e.slot) then
            AutoHC.resetState()
        end
        Particles.resetVictim(getEventSlot(e.slot or e.player))
        local r = records[e.slot]
        if r then
            r.misses = 0
            r.unkHeadMisses = 0
            r.lastMissSide = 0
            r.defensiveUntilTick = 0
            r.jitterEma = 0
            r.switchEma = 0
        end
    end)
    client.set_event_callback("player_death", function(e)
        if not alive or type(e) ~= "table" then
            return
        end
        local slot = getEventSlot(e.victim or e.player or e.target)
        local r = (type(slot) == "number") and records[slot] or nil
        if r then
            r.misses = 0
            r.unkHeadMisses = 0
            r.lastMissSide = 0
            r.defensiveUntilTick = 0
        end
        if isLocalAttacker(e.attacker) then
            if cfg.partEnabled and cfg.partOnKill then
                local pos = resolveVictimWorldPos(slot, e, nil, "chest")
                Particles.onKillDedup(slot, pos)
            end
            local vName = getShotTargetName(slot, e)
            TrashTalk.onKill(slot, vName, e.headshot == true)
        end
        if e.attacker ~= nil and isLocalAttacker(e.victim or e.player or e.target) and not isLocalAttacker(e.attacker) then
            TrashTalk.onDeath(true)
            pcall(PeekHelper.onDeath, e)
        end
    end)
    client.set_event_callback("round_start", function()
        if not alive then
            return
        end
        activeShots = {}
        shotOrder = {}
        lastEnemyPos = {}
        AutoHC.resetState()
        TargetHitbox.clear()
        BulletTracers.clear()
        TrashTalk.resetRound()
        Particles.resetKills()
        for _, r in pairs(records) do
            r.misses = 0
            r.unkHeadMisses = 0
            r.lastMissSide = 0
            r.lockConf = r.lockConf * 0.65
            r.defensiveUntilTick = 0
            if r.mem then
                for _, bm in pairs(r.mem) do
                    bm.misses = 0
                    bm.conf = bm.conf * 0.70
                end
            end
            NeuralResolver.decayRound(r)
            HsResolver.decayRound(r)
        end
    end)
    do
        local CLEANUP_SECONDS = 3
        local function gate(mod, key, setting)
            if type(mod) ~= "table" or type(mod[key]) ~= "function" then
                return
            end
            local fn, offAt = mod[key], nil
            mod[key] = function(...)
                if cfg[setting] then
                    offAt = nil
                    return fn(...)
                end
                local now = nowSafe()
                offAt = offAt or now
                if now - offAt < CLEANUP_SECONDS then
                    return fn(...)
                end
            end
        end
        gate(TargetHitbox, "update", "hbEnabled")
        gate(TargetHitbox, "draw", "hbEnabled")
        gate(Particles, "step", "partEnabled")
        gate(Grenades, "draw", "nadeHelper")
        gate(ChinaHat, "draw", "hatEnabled")
        gate(ChinaHat, "draw3d", "hatEnabled")
        gate(BulletTracers, "update", "tracerEnabled")
        gate(BulletTracers, "draw", "tracerEnabled")
        gate(BulletTracers, "draw3d", "tracerEnabled")
        gate(OOFArrows, "step", "oofEnabled")
        gate(PenCrosshair, "step", "penXhair")
        gate(KnifeDT, "step", "knifeDtEnabled")
        gate(DamagePopups, "step", "dmgPopEnabled")
        gate(JumpGraph, "step", "velGraph")
        gate(Keystrokes, "step", "keystrokes")
        gate(Clantag, "tick", "clantagEnabled")
    end
    if type(events) == "table" and type(events.on_tick) == "function" then
        events.on_tick(function()
            if not alive then
                return
            end
            local ok, err = pcall(stepTick)
            if not ok and nowSafe() >= (NeuralResolver.nextTickErrorAt or 0) then
                NeuralResolver.nextTickErrorAt = nowSafe() + 5
                print("[mioclient] tick error: " .. tostring(err))
            end
        end)
    else
        local okRs, rs = pcall(function()
            return game:GetService("RunService")
        end)
        if okRs and rs then
            local nextStepAt = 0
            tickConn = rs.Heartbeat:Connect(function()
                if not alive then
                    return
                end
                local t = nowSafe()
                if t >= nextStepAt then
                    nextStepAt = t + 0.015625
                    pcall(stepTick)
                end
            end)
        end
    end
    refreshCrosshairHud(nowSafe())
    Clantag.apply()
    Sounds.apply()
    local nextXhairAt = 0
    local lastParticleFrame = nil
    local had3dDraw = false
    cfgSyncList[# cfgSyncList + 1] = ZioBridge.sync
    ZioBridge.finish(cfg.toggleKey, win:getAccentColor(), function()
        saveConfig(false)
    end)
    client.set_event_callback("paint", function()
        if not alive then
            return
        end
        pcall(win.step, win)
        local now = nowSafe()
        pcall(Clantag.tick, now)
        local dt = lastParticleFrame and (now - lastParticleFrame) or 1 / 60
        lastParticleFrame = now
        local frameTime = type(globals) == "table" and safeCall(globals.frametime) or nil
        if finite(frameTime) and frameTime > 0 then
            dt = frameTime
        end
        if dt <= 0 then
            dt = 1 / 60
        end
        pcall(TargetHitbox.update, dt)
        pcall(BulletTracers.update, now)
        pcall(PositionHelper.step, now)
        pcall(TrashTalk.step, now)
        pcall(PeekHelper.learnStep, now)
        pcall(PeekHelper.step, now)
        local need3d = Particles.hasActive() or Grenades.hasActive() or PositionHelper.hasActive() or TargetHitbox.hasActive() or ChinaHat.hasActive() or BulletTracers.hasActive()
        local r3d = (type(render3d) == "table" and render3d) or (type(Drawing3D) == "table" and Drawing3D) or nil
        if need3d then
            if r3d and type(r3d.clear) == "function" then
                pcall(r3d.clear)
            end
            local okParticles, pDrawn = pcall(Particles.step, dt, true)
            if not okParticles then
                Particles.reportFailure("frame update", pDrawn)
            end
            local okNd, ndDrawn = pcall(Grenades.draw)
            local okPh, phDrawn = pcall(PositionHelper.draw)
            local okHb, hbDrawn = pcall(TargetHitbox.draw)
            local okHat3d, hat3dDrawn = pcall(ChinaHat.draw3d, dt)
            local okTr3d, tr3dDrawn = pcall(BulletTracers.draw3d, now)
            had3dDraw = (okParticles and pDrawn == true) or (okNd and ndDrawn == true) or (okPh and phDrawn == true) or (okHb and hbDrawn == true) or (okHat3d and hat3dDrawn == true) or (okTr3d and tr3dDrawn == true)
        elseif had3dDraw then
            if r3d and type(r3d.clear) == "function" then
                pcall(r3d.clear)
            end
            pcall(Grenades.draw)
            pcall(PositionHelper.draw)
            had3dDraw = false
        else
            pcall(Grenades.draw)
            pcall(PositionHelper.draw)
        end
        pcall(ChinaHat.draw, dt)
        pcall(BulletTracers.draw, now)
        pcall(OOFArrows.step, now)
        pcall(PenCrosshair.step, now)
        pcall(KnifeDT.step, now)
        if cfg.aaEnabled and (now - AABuilder.getLastStepAt()) > 0.08 then
            local eyePos = getEyePos() or nil
            pcall(AABuilder.stepTick, eyePos, nil, getCurTick())
        end
        pcall(DamagePopups.step, dt)
        pcall(JumpGraph.step, now)
        pcall(InfoHudDrag.step)
        pcall(NoSpreadGuard.step, now)
        pcall(Keystrokes.step)
        if cfg.xhairHud and cfg.xhairMinDmg and # hudRefs.dmgOvBinds > 0 then
            pcall(anyBindActive, hudRefs.dmgOvBinds, cfg.xhairDmgMode, hudRefs.dmgOvModes)
        end
        if now >= nextXhairAt then
            nextXhairAt = now + 0.05
            if (now - ahc.lastTickAt) > 0.15 then
                local jsAct = cfg.jsEnabled and Jumpscout.step() or false
                if cfg.autoHc and not jsAct then
                    local curTarget = (type(rage) == "table") and safeCall(rage.get_target) or nil
                    local eyePos = getEyePos() or nil
                    pcall(AutoHC.step, curTarget, nil, nil, eyePos, getCurTick())
                end
            end
            pcall(refreshCrosshairHud, now)
        end
    end)
    client.set_event_callback("shutdown", function()
        if not alive then
            return
        end
        alive = false
        pcall(saveConfig, false)
        if type(flushConfigsOnShutdown) == "function" then
            pcall(flushConfigsOnShutdown)
        end
        if tickConn then
            pcall(function()
                tickConn:Disconnect()
            end)
        end
        Clantag.stop()
        Sounds.stop()
        Particles.clear()
        Grenades.shutdown()
        PositionHelper.shutdown()
        PeekHelper.clear()
        TargetHitbox.clear()
        ChinaHat.clear()
        DamagePopups.clear()
        JumpGraph.clear()
        Keystrokes.clear()
        NoSpreadGuard.shutdown()
        OOFArrows.shutdown()
        PenCrosshair.shutdown()
        BulletTracers.shutdown()
        AABuilder.shutdown()
        Jumpscout.shutdown()
        AutoHC.clear()
        if type(plist) == "table" and type(plist.reset_all) == "function" then
            pcall(plist.reset_all)
        end
        if type(aa) == "table" and type(aa.reset) == "function" then
            pcall(aa.reset)
        end
        win:destroy()
    end)
    print(string.format("[%s] Build %s loaded", SCRIPT_NAME, BUILD))
end
startMioclient()