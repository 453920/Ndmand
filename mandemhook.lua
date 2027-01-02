-- MandemH00k made by ugv.666

-- menu
local tab         = menu.new_tab("MandemHook", "rbxassetid://10734975692")
local secCore     = tab:new_section("Base", "Left")
local secLayer    = tab:new_section("Exploit Cfgs", "Left")

local master      = secCore:new_toggle("enable MandemHook", false)
local aggressive  = secCore:new_toggle("force aggressive", false)

local ampchoke    = secLayer:new_toggle("amplify choke", false)
local extdesyncmax   = secLayer:new_toggle("max desync extend", false)
local extdesync  = secLayer:new_slider("desync extend", 86, 140, 86, 0, "°")
local btOn  = secLayer:new_toggle("backtrack teleport", false)
local stOn     = secLayer:new_toggle("shift tickbase", false)
local emDt  = secLayer:new_toggle("emulate double tap", false)
local cyaw    = secLayer:new_toggle("chaos-yaw", false)
local schoke = secLayer:new_toggle("sway-choke", false)

-- state
local S = {
    t             = 0,
    burstCooldown = 0,
    burstActive   = false,
    burstStart    = 0,
}

local function now() return globals.realtime() end

-- burst
local function can_burst()
    if not btOn:get() and not stOn:get() then return false end
    local info = aa.get_info()
    if not info then return false end
    if info.choked_ticks < 12 then return false end
    if stOn:get() and rage.get_double_tap_charge() < 8 then return false end
    return now() >= S.burstCooldown
end

local function run_burst()
    S.burstActive = true
    S.burstStart  = now()

    if btOn:get() then
        aa.force_teleport()
    end
    if stOn:get() then
        rage.shift_ticks(nil, emDt:get())
    end
    aa.unchoke()

    S.burstCooldown = now() + 0.35
end

-- ticker sometihing
events.on_tick(function(_)
    if not master:get() then
        aa.reset(); plist.reset_all()
        return
    end

    S.t = S.t + globals.frametime()
    local t = S.t

    -- choke saturation
    if ampchoke:get() then
        aa.override_fake_lag(true)
        aa.override_fake_lag_limit(14)
        aa.override_fake_lag_variability(0)
    end

    -- choke strobe
    if schoke:get() and ampchoke:get() then
        aa.override_fake_lag_limit(math.random(12, 14))
    end

    -- desync override
    if extdesyncmax:get() then
        local push = extdesync:get()
        push = aggressive:get() and math.min(140, push) or math.min(86, push)
        aa.override_body_yaw(true)
        aa.override_desync(-push, push)
        aa.override_desync_limits(86, 86)
    end

    -- yaw chaos
    if cyaw:get() then
        aa.override_yaw_modifier(function(tt, _base)
            local slow = math.sin(tt * 0.17) * 70
            local fast = math.sin(tt * 1.9)  * 18
            local step = ((math.floor(tt * 12) % 2) == 0) and 86 or -86
            return slow + fast + step * 0.55
        end)
    end

    -- burst
    if can_burst() then
        run_burst()
    end

    if S.burstActive and (now() - S.burstStart) > 0.08 then
        S.burstActive = false
        aa.override_yaw_offset(nil)
    end
end)

-- unload
client.set_event_callback("shutdown", function()
    aa.reset(); plist.reset_all(); render.clear()
end)