script_name('StuntCam')
script_author('stareassault')
script_description('Auto stunt camera for SA:MP - cinematic angles, chase-cam fallback, trick detection, combo scoring, Tony-Hawk-style HUD. Visual only, no slow-mo, no gameplay changes.')

-- Settings live in moonloader/config/stuntcam.ini (created on first run).
-- Commands: /stuntcam help shows all of them. /stuntcam menu (or the menu hotkey, INSERT by default) opens the settings menu.

local FILE = 'stuntcam.ini'

local defaults = {
    main = {
        enabled        = true,
        debug          = false,
        respectServer  = true,   -- stay quiet while the server controls the camera / you spectate
        serverCamPause = 10.0,   -- s to stay quiet after the server moves your camera
    },
    car = {
        minAirTime  = 0.30,
        minHeight   = 6.0,
        longAirTime = 0.90,
        longHeight  = 4.0,
        minSpeed    = 4.0,
        roughDamage = 200,
    },
    bike = {
        minAirTime  = 0.35,
        minHeight   = 5.0,
        longAirTime = 1.00,
        longHeight  = 3.5,
        minSpeed    = 5.0,
        roughDamage = 120,
    },
    camera = {
        mode          = 'classic', -- classic | gta6 (experimental moving camera)
        viSlow        = false,  -- gta6 mode: slow motion while airborne (changes game speed: risky on servers)
        viSpeed       = 0.35,   -- game speed during slow motion (mouse wheel changes it in the shot)
        viFov         = 55.0,   -- narrower than normal, for the film look
        viDist        = 1.0,
        viOrbit       = 1.0,    -- how fast the camera travels around the car
        exitKey       = 0x58,   -- gta6 mode: back to the normal view (X)
        style         = 'auto', -- auto | low | side | high | follow | sky
        maxCamTime    = 6.0,    -- a jump longer than this resets the camera
        smoothReturn  = true,
        smoothIn      = false,
        cooldown      = 2.5,
        highAt        = 15.0,
        distance      = 1.0,
        gravity       = 20.0,
        drift         = true,   -- slow camera movement during the shot
        driftScale    = 1.0,
        bars          = true,   -- cinematic letterbox bars
        barSize       = 0.11,   -- fraction of screen height per bar
        barSpeed      = 0.35,   -- s for bars to slide in/out
        landingShake  = true,   -- shake the camera on hard landings
        styleBike     = 'low',  -- auto | low | side | high (used while style = auto)
        styleCar      = 'auto', -- auto | low | side | high (used while style = auto)
        fovPunch      = true,   -- quick zoom-in when the camera cuts in
        fovFrom       = 88.0,
        fovTo         = 70.0,   -- 70 = the game's normal FOV
        fovTime       = 450,    -- ms
        blockCheck    = true,   -- watch for the camera being blocked by scenery
        blockGrace    = 0.35,   -- s the view must stay blocked before the camera moves
        fallback      = 'sky',  -- when the main camera is blocked: sky (overhead) | follow (chase)
        skyDistance   = 32.0,   -- overhead fallback: distance from the car, in metres
        skySmooth     = 9.0,    -- overhead fallback: how tightly it tracks the car
        maxCamDistance = 90.0,  -- m, a fixed camera further than this from the car counts as blocked
        followDistance = 10.0,  -- chase camera: metres behind the car
        followHeight   = 3.5,   -- chase camera: metres above the car
        followSmooth   = 7.0,   -- chase camera: higher = tighter, lower = floatier
    },
    landing = {
        cleanHold = 0.9,
        roughHold = 2.0,
        crashHold = 3.0,
    },
    tricks = {
        enabled       = true,   -- flips, barrel rolls, spins
        wheelies      = true,   -- bike wheelies and stoppies
        wheelieAngle  = 25.0,   -- degrees nose-up (relative to the slope)
        stoppieAngle  = 12.0,   -- degrees nose-down
        minTrickTime  = 1.5,    -- s a wheelie/stoppie/grind must last to count
        grind         = true,   -- cars: driving on two wheels counts as a grind
        grindMinRoll  = 30.0,   -- degrees of sideways tilt
        grindMaxRoll  = 80.0,
        drift         = true,   -- cars: holding a sideways slide counts as a drift
        driftMinAngle = 20.0,   -- degrees between where the car points and where it travels
        driftMaxAngle = 120.0,  -- (reversing is ~180, so it is excluded)
        driftMinSpeed = 10.0,   -- m/s
        driftGrace    = 1.5,    -- s a drift survives with no slide (switching sides, a quick straighten-up)
        driftSwitchPoints = 150, -- bonus for every switch from one side to the other
        driftTop      = 75.0,   -- degrees of slide at the "spin out" end of the balance meter
        wheelieTop    = 70.0,   -- degrees nose-up at the "flipping over" end of the balance meter
        stoppieBottom = -55.0,  -- degrees nose-down at the "flipping over" end of the balance meter
    },
    scoring = {
        enabled       = true,
        comboWindow   = 25.0,   -- s to chain the next stunt
        maxMultiplier = 4.0,
        airPoints     = 100,    -- per second of air
        heightPoints  = 10,     -- per metre of peak height
        distPoints    = 2,      -- per metre travelled
        flipPoints    = 500,
        rollPoints    = 400,
        spinPoints    = 150,    -- per 180 degrees
        wheeliePoints = 150,    -- per second
        roughFactor   = 0.5,    -- score multiplier for a rough landing
        grindPoints   = 120,    -- per second on two wheels
        driftPoints   = 100,    -- per second of drifting
    },
    feedback = {
        enabled  = true,
        showTime = 4000,
    },
    sound = {
        enabled   = true,
        volume    = 1.0,                 -- master volume, 0.0 - 1.0
        folder    = 'resource\\stuntcam', -- relative to the moonloader folder
        booOnRough = false,              -- also play the boo on rough landings (always plays on a wipeout)
        instantBoo     = true,   -- boo the moment you wreck instead of after crashHold
        trickSting     = true,   -- short sound when a flip / roll / spin is completed mid-air
        buildupStart   = 0.6,    -- s of air time before the buildup whistle starts
        buildupRamp    = 2.5,    -- s for the whistle to reach full volume
        muteSpectating = true,   -- silence everything while spectating
        muteChat       = false,  -- silence everything while the chat input is open
        impactMinSpeed = 4.0,    -- m/s of downward speed needed for the landing sound / shake
        impactCooldown = 0.8,    -- s before another landing sound can play (stops spam while rolling)
        comboPitch     = true,   -- combo sound rises in pitch the bigger the combo (uses combo_up1-6.mp3)
        tier1Score     = 2500,   -- COMBO TOTAL that plays tier1.mp3
        tier2Score     = 7500,   -- ... tier2.mp3
        tier3Score     = 20000,  -- ... tier3.mp3
        comboOffset    = -0.35,  -- s between the combo and the tier sound: negative = combo FIRST, positive = tier first, 0 = together
        tierOnlyOnRise = false,  -- true: only play a tier sound when the combo climbs into a NEW tier
    },
    soundvol = {                 -- loudness of each sound (1.0 = as recorded, above 1.0 amplifies) - see the SOUND page of the menu
        whoosh = 1.0, impact = 1.0, grind = 1.0, combo = 1.6, boo = 1.0, buildup = 1.0, trick = 1.0,
        tier1 = 0.7, tier2 = 0.7, tier3 = 0.7, perfect = 1.0, splash = 1.0, snap = 1.0,
    },
    menu = {
        x = 0.5, y = 0.5, w = 820, h = 580, -- settings window position and size (drag it in game)
        key     = 45,            -- hotkey that opens the settings menu (45 = INSERT; rebind it in the menu)
        opacity = 0.94,
        ownCursor = false,       -- draw an arrow cursor on top of the menu (only needed if the normal cursor doesn't show)
    },
    bonus = {
        nearMiss       = true,   -- fly close past / over other vehicles
        nearMissRadius = 7.0,    -- m
        nearMissMin    = 2.5,    -- m, closer than this is a collision, not a near miss
        nearMissPoints = 150,    -- per vehicle
        distTiers      = true,   -- bonus for very long jumps
        longDist = 60,   longPoints = 250,
        megaDist = 120,  megaPoints = 600,
        insaneDist = 200, insanePoints = 1200,
        perfectLanding = true,   -- bonus + sound for landing level and straight
        perfectPoints  = 300,
        perfectPitch   = 12.0,   -- max nose up/down (degrees, relative to the slope)
        perfectRoll    = 10.0,   -- max sideways tilt
        perfectAlign   = 25.0,   -- max angle between where the car points and where it travels
        goodPitch      = 25.0,   -- limits for a GOOD landing
        goodRoll       = 20.0,
        goodAlign      = 60.0,
        risk           = true,   -- risk bonuses: backwards landing, late trick
        reversePoints  = 200,    -- landing while travelling backwards
        latePoints     = 150,    -- finishing a flip / roll / spin just before touchdown
        lateWindow     = 0.6,    -- s before touchdown that counts as "late"
        spots          = true,   -- remember your best jump from each take-off spot
        spotSize       = 30,     -- m, size of one spot
    },
    hud = {
        enabled   = true,        -- on-screen score panel, banners and result card
        scorecard = true,        -- result card after each stunt (off = plain on-screen text)
        panelX    = 0.03,        -- score / combo panel position (fraction of the screen)
        panelY    = 0.20,
        size      = 11,          -- base font size, everything else scales from it
        scale     = 1.0,         -- overall HUD size multiplier
        opacity   = 0.9,         -- 0.1 - 1.0, fades everything the HUD draws
        bgAlpha   = 0.0,         -- 0 = no panel backgrounds, up to 1 = solid black (try 0.15)
        accent    = true,        -- slim coloured line next to each block
        font      = 'Arial',
        titleFont = 'Impact',    -- big numbers and headings
        theme     = 'Classic',   -- Classic | Neon | Ice | Ember | Mint | Mono
        accentColor = 'Theme',   -- Theme (the theme's own) or a colour from the menu
        popups    = true,        -- mid-air trick feed and landing banners
        bannerY   = 0.22,
        cardY     = 0.30,
        cardTime  = 4.5,         -- s the result card stays up
        live      = true,        -- live air time / height / distance while jumping
        liveY     = 0.07,
        trickY    = 0.80,        -- trick names + score line (fraction of the screen height)
        resultTime = 2.4,        -- s the result stays on screen after a trick ends
        balance   = true,        -- balance meter for wheelies, stoppies, grinds and drifts
        balanceX  = 0.36,        -- where the meter's arc sits (fraction of the screen)
        balanceY  = 0.50,
        balanceSize = 1.0,
        radius    = 10,          -- corner roundness of panels and the menu
        panel     = 0.7,         -- darkness of HUD panels (0 = none)
        scoreX = 0.11, scoreY = 0.20, scoreScale = 1.0,
        trickX = 0.5,  comboScale = 1.0,
        arcX = 0.36,   arcY = 0.50,   -- balance arc: left edge and middle
        liveX = 0.5,   liveScale = 1.0,
        bannerX = 0.5, bannerScale = 1.0,
        cardX = 0.82,  cardScale = 1.0,
    },
    airtricks = {
        enabled     = true,   -- flight tricks are scored on any jump, no stunt camera needed
        minHeight   = 2.0,    -- m above the ground at some point of the flight
        minAirTime  = 0.5,    -- s in the air
        settle      = 0.5,    -- s after touchdown before the landing is judged
        multiBonus  = 0.2,    -- each extra flip / roll of the same kind is worth this much more
        holdTime    = 0.6,    -- s a posture must be held (inverted, nose dive, rocket, sidewinder)
        holdPoints  = 200,    -- base points for a held posture
        holdPerSec  = 150,    -- extra points for every second held beyond holdTime
        hangTime    = 2.0,  hangPoints    = 200,   -- HANG TIME
        bigHangTime = 3.5,  bigHangPoints = 500,   -- MAJOR HANG TIME
        twisterPoints   = 400,   -- flip + barrel roll
        corkscrewPoints = 300,   -- barrel roll + spin
        heliflipPoints  = 300,   -- flip + spin
        fullSendPoints  = 800,   -- flip + barrel roll + spin
    },
    water = {
        enabled      = true,     -- landing in water ends the stunt with a splash instead of cancelling it
        splashHold   = 1.6,      -- s the camera stays on the splash
        splashFactor = 0.6,      -- score multiplier for a splashdown
    },
    photo = {
        enabled   = true,     -- photograph jumps mid-air and keep the ones that beat your best score
        flash     = true,     -- white camera flash the moment the picture is written
        folder    = 'resource\\stuntcam\\photos', -- relative to the moonloader folder, or a full path (D:\...)
        zoom      = true,     -- crop in on the vehicle so big jumps don't look tiny
        zoomFill  = 0.55,     -- how much of the picture height the vehicle should fill (roughly)
        maxZoom   = 3.0,      -- strongest camera zoom for the shot
        key       = 0x50,     -- keeps the last stunt's photo (P)
        topCount  = 5,        -- stunts that score into the top this many are saved automatically
        caption   = true,     -- strip with tricks, points, air time and height on saved photos
        toastBottom = 0.27,   -- popup height above the screen bottom (0.27 clears the radar)
        toastTime = 5.0,      -- s the popup stays up
        cleanShot = true,     -- hide the script's HUD on the captured frame
        best      = 0,        -- score of the best photo so far
        file      = 'none',   -- its file name (in resource/stuntcam/photos)
    },
    stats = { stunts = 0, wipeouts = 0, air = 0, dist = 0, groundTime = 0 },
    spots = {},
    records = { air = 0, height = 0, dist = 0, score = 0, combo = 0, wheelie = 0, wheelieDist = 0, grind = 0, drift = 0 },
}

-- ===================== helpers =====================
local C = {}
local menu = {} -- settings menu + sound pairing + theme (everything for them hangs off this one table)
local atan2 = math.atan2 or math.atan

local function deepcopy(t)
    if type(t) ~= 'table' then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = deepcopy(v) end
    return r
end

local function merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == 'table' then
            if type(dst[k]) ~= 'table' then dst[k] = {} end
            merge(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

local function on(v) return v == true or v == 'true' or v == 1 or v == '1' end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end

local okIni, inicfg = pcall(require, 'inicfg')
if not okIni then inicfg = nil end
local okEv, sampev = pcall(require, 'samp.events')
if not okEv then sampev = nil end
local okFfi, ffi = pcall(require, 'ffi')
if not okFfi then ffi = nil end

local function saveConfig()
    if inicfg then pcall(inicfg.save, C, FILE) end
end

local function loadConfig()
    local ini
    if inicfg then
        local ok, res = pcall(inicfg.load, deepcopy(defaults), FILE)
        if ok then ini = res end
    end
    -- the tiers used to be much lower (they were per-stunt): move old default values up to the new ones
    if ini and type(ini.sound) == 'table' then
        local s = ini.sound
        local t1, t2, t3 = tonumber(s.tier1Score), tonumber(s.tier2Score), tonumber(s.tier3Score)
        if (t1 == 500 and t2 == 1500 and t3 == 3000) or (t1 == 5000 and t2 == 15000 and t3 == 40000) then
            s.tier1Score, s.tier2Score, s.tier3Score = 2500, 7500, 20000
        end
    end
    if ini and type(ini.sound) == 'table' and (ini.sound.comboVolume ~= nil or ini.sound.tierVolume ~= nil) then
        if type(ini.soundvol) ~= 'table' then ini.soundvol = {} end
        local cv, tv = tonumber(ini.sound.comboVolume), tonumber(ini.sound.tierVolume)
        if cv then ini.soundvol.combo = cv end
        if tv then ini.soundvol.tier1, ini.soundvol.tier2, ini.soundvol.tier3 = tv, tv, tv end
        ini.sound.comboVolume, ini.sound.tierVolume = nil, nil
    end
    C = merge(ini or {}, defaults)
    saveConfig()
end

loadConfig()

local function msg(text)
    if type(sampAddChatMessage) == 'function' then
        sampAddChatMessage('{FFCC00}[StuntCam]{FFFFFF} ' .. text, -1)
    end
end

-- the script's clock follows the game speed, so slow motion never counts as extra air time
menu.vi = {scale = 1.0, lost = 0, last = os.clock()}
local function now()
    local V, c = menu.vi, os.clock()
    if V.scale < 1 then V.lost = V.lost + (c - V.last) * (1 - V.scale) end
    V.last = c
    return c - V.lost
end

-- sounds live in lib/stuntcam/sound.lua
local soundMuted = function() return false end -- replaced below, once spectate state exists

-- ===================== state =====================
local active, trackedCar = false, nil
local usedStyle, lastStyle = nil, nil
local camStart, cooldownEnd = 0, 0
local airStart, takeoff, peak = nil, nil, 0
local landedAt, crashAt = nil, nil
local lastPos = {x = 0, y = 0}
local startHealth = 1000
local suppress = false
local stunt = nil
local prevPos = nil
local vel = {x = 0, y = 0, z = 0}
local flightMinVz = 0
local lastImpact = -1e9
local rot = {pitch = 0, roll = 0, yaw = 0, last = nil}
local combo = {n = 0, total = 0, last = -1e9}
local ground = {kind = nil, t0 = 0, tLast = 0, x0 = 0, y0 = 0, x = 0, y = 0}
local barAmt, lastFrame = 0, now()
local spectating, serverCamUntil = false, 0
local near = {n = 0, set = {}, t = 0}
local hudFont, hudFontMid, hudFontBig, hudFontTitle
local live = {on = false, air = 0, height = 0, dist = 0}
local banners = {}            -- big centre call-outs (landing grade ...): {text, color, t0}
local card = nil              -- result card of the last stunt
local session = {score = 0}   -- points scored since the script started
local ft = {list = {}, byKey = {}, run = {}, best = {}} -- tricks of the current flight, in the order they happened
local af = {on = false, t0 = 0, x0 = 0, y0 = 0, x1 = 0, y1 = 0, peak = 0, minVz = 0, landedAt = nil,
    startHealth = 1000, grade = nil}                    -- a flight tracked WITHOUT the stunt camera
local tl = {state = 'idle', outcome = 'clean', names = {}, base = 0, pts = 0, mult = 1, label = '', note = nil,
    t0 = 0, t1 = 0}                                     -- result line shown under the trick names
local bal = {on = false, alpha = 0, b = 0, disp = 0, side = -1, grace = 1, kind = ''} -- balance meter
local history = {}            -- last stunts this session
local lateTrickAt = -1e9      -- when the last flip / roll / spin was completed
local camShown = false        -- true while our stunt camera is on screen
local splashAt = nil          -- when the car hit the water during a stunt
local follow = {dx = 0, dy = 1, x = 0, y = 0, z = 0, last = 0, nextCheck = 0, opt = nil, blockedSince = nil}

-- the result shown under the trick names after a flight / ground trick ends
local function tlResult(outcome, names, base, pts, mult, label, note)
    tl.state, tl.outcome, tl.names, tl.base, tl.pts, tl.mult = 'result', outcome, names, base, pts, mult
    tl.label, tl.note = label or '', note
    tl.t0 = now()
    tl.t1 = tl.t0 + (tonumber(C.hud.resultTime) or 2.4)
end

-- big centre call-out (landing grade, spot record, splashdown ...)
local function addPopup(text, color)
    if not on(C.hud.popups) then return end
    banners[#banners + 1] = {text = text, color = color or 0xFFFFFFFF, t0 = now()}
    if #banners > 3 then table.remove(banners, 1) end
end

local function pushHistory(e)
    history[#history + 1] = e
    if #history > 5 then table.remove(history, 1) end
end

-- ===================== server awareness =====================
local function serverTouchedCamera()
    if on(C.main.respectServer) then serverCamUntil = now() + C.main.serverCamPause end
end

if sampev then
    sampev.onTogglePlayerSpectating = function(state) spectating = state and true or false end
    sampev.onSpectatePlayer  = function() spectating = true end
    sampev.onSpectateVehicle = function() spectating = true end
    for _, name in ipairs({'onSetCameraPosition', 'onSetPlayerCameraPos', 'onSetCameraLookAt',
                           'onSetPlayerCameraLookAt', 'onCameraTarget'}) do
        sampev[name] = function() serverTouchedCamera() end
    end
end

local function serverCamBusy(t)
    if not on(C.main.respectServer) then return false end
    return spectating or t < serverCamUntil
end

soundMuted = function()
    if on(C.sound.muteSpectating) and spectating then return true end
    if on(C.sound.muteChat) and type(sampIsChatInputActive) == 'function' then
        local ok, active = pcall(sampIsChatInputActive)
        if ok and active then return true end
    end
    return false
end

local function controlsLocked()
    return on(C.main.respectServer) and type(isPlayerControlOn) == 'function'
        and not isPlayerControlOn(PLAYER_HANDLE)
end

-- ===================== world queries =====================
local function groundBelow(x, y, z)
    local a, b = getGroundZFor3dCoord(x, y, z)
    if type(a) == 'number' and b == nil then return a end
    if a then return b end
    return nil
end

local function updateVelocity(car)
    local x, y, z = getCarCoordinates(car)
    local t = now()
    if prevPos then
        local dt = t - prevPos.t
        if dt > 0.0001 then
            vel.x, vel.y, vel.z = (x - prevPos.x) / dt, (y - prevPos.y) / dt, (z - prevPos.z) / dt
        end
    end
    prevPos = {x = x, y = y, z = z, t = t}
    return x, y, z
end

local function airborne(car, height)
    local proper = isCarInAirProper(car)
    return proper or (height > 3.0 and vel.z < -1.5), proper
end

local function predictLanding(x, y, z)
    local px, py, pz = x, y, z
    local vx, vy, vz = vel.x, vel.y, vel.z
    local step = 0.05
    for _ = 1, 100 do
        vz = vz - C.camera.gravity * step
        px, py, pz = px + vx * step, py + vy * step, pz + vz * step
        local gz = groundBelow(px, py, pz + 1.0)
        if gz and pz <= gz + 0.6 then return px, py, gz end
    end
    return px, py, (groundBelow(px, py, pz + 1.0) or pz)
end

-- ===================== orientation / tricks =====================
-- Reads the vehicle's rotation matrix (right / forward / up vectors) straight from memory.
local function orient(car)
    if not ffi then return nil end
    local ok, res = pcall(function()
        local ptr = getCarPointer(car)
        if not ptr or ptr == 0 then return nil end
        local m = ffi.cast('uint32_t*', ptr + 0x14)[0]
        if m == 0 then return nil end
        local f = ffi.cast('float*', m)
        return {r = {f[0], f[1], f[2]}, f = {f[4], f[5], f[6]}, u = {f[8], f[9], f[10]}}
    end)
    return ok and res or nil
end

local function ftReset()
    if #ft.list > 0 or next(ft.run) ~= nil or next(ft.best) ~= nil then
        ft.list, ft.byKey, ft.run, ft.best = {}, {}, {}, {}
    end
end

local function rotReset()
    rot.pitch, rot.roll, rot.yaw, rot.last = 0, 0, 0, nil
    lateTrickAt = -1e9
    ftReset()
    if near.n > 0 then near.n, near.set = 0, {} end
end

local function rotUpdate(o)
    if not o then return end
    local L = rot.last
    if L then
        rot.pitch = rot.pitch + math.deg(atan2(dot(o.f, L.u), dot(o.f, L.f)))
        rot.roll  = rot.roll  + math.deg(atan2(dot(o.u, L.r), dot(o.u, L.u)))
        if math.abs(o.f[3]) < 0.7 and o.u[3] > 0.3 then -- only while roughly level
            local d = atan2(o.f[2], o.f[1]) - atan2(L.f[2], L.f[1])
            if d > math.pi then d = d - 2 * math.pi elseif d < -math.pi then d = d + 2 * math.pi end
            rot.yaw = rot.yaw + math.deg(d)
        end
    end
    rot.last = o
end

-- ---------------------------------------------------------------------------------------------
-- Flight tricks. Everything done in the air is collected in `ft` in the order it happened. It works on
-- any jump, with or without the stunt camera: the trick line names each trick as it happens, and the
-- points are paid out when the car lands.
-- ---------------------------------------------------------------------------------------------
local function ftSet(key, name, pts, t)
    local e = ft.byKey[key]
    if not e then
        e = {key = key, name = name, pts = pts, t0 = t}
        ft.list[#ft.list + 1] = e
        ft.byKey[key] = e
        return 'new'
    end
    e.pts = pts
    if e.name ~= name then e.name, e.t0 = name, t; return 'grew' end
    return nil
end

local function ftTotal()
    local sum = 0
    for _, e in ipairs(ft.list) do sum = sum + e.pts end
    return sum
end

-- hang time alone is not a trick: a flight needs at least one real trick to be scored
local function hasRealTrick()
    for _, e in ipairs(ft.list) do
        if e.key ~= 'hang' then return true end
    end
    return false
end

local MULTI = {'', 'DOUBLE ', 'TRIPLE ', 'QUAD '}
local function multiName(n, name)
    if n <= 1 then return name end
    return (MULTI[n] or (n .. 'x ')) .. name
end

local function multiPts(n, per)
    return per * n * (1 + (tonumber(C.airtricks.multiBonus) or 0.2) * (n - 1))
end

-- names, total points and {name, pts} items of the tricks done so far this flight
local function describeTricks()
    local names, pts, items = {}, 0, {}
    if not on(C.tricks.enabled) then return names, pts, items end
    for _, e in ipairs(ft.list) do
        names[#names + 1] = e.name
        items[#items + 1] = {name = e.name, pts = e.pts}
        pts = pts + e.pts
    end
    return names, pts, items
end

-- a posture held for long enough (inverted, nose dive ...) counts as a trick; the longest hold sets the points
local function holdTrick(key, name, cond, t)
    local A = C.airtricks
    if cond then
        local since = ft.run[key]
        if not since then since = t; ft.run[key] = since end
        if t - since > (ft.best[key] or 0) then ft.best[key] = t - since end
    else
        ft.run[key] = nil
    end
    local best = ft.best[key] or 0
    local need = tonumber(A.holdTime) or 0.6
    if best < need then return nil end
    return ftSet(key, name, (tonumber(A.holdPoints) or 200) + (tonumber(A.holdPerSec) or 150) * (best - need), t)
end

-- once per airborne frame: looks at how far the car has turned and how it is sitting, and records tricks
local function scanTricks(o, t, airTime)
    if not on(C.tricks.enabled) then return end
    local S, A = C.scoring, C.airtricks
    local fresh = false
    local function got(change, isRot)
        if change then
            fresh = true
            if isRot then lateTrickAt = t end
        end
    end
    if o then
        local flips = math.floor(math.abs(rot.pitch) / 360 + 0.25)
        local rolls = math.floor(math.abs(rot.roll) / 360 + 0.25)
        local halves = math.floor(math.abs(rot.yaw) / 180 + 0.12)
        if flips > 0 then
            got(ftSet('flip', multiName(flips, rot.pitch > 0 and 'BACKFLIP' or 'FRONTFLIP'),
                multiPts(flips, S.flipPoints), t), true)
        end
        if rolls > 0 then
            got(ftSet('roll', multiName(rolls, 'BARREL ROLL'), multiPts(rolls, S.rollPoints), t), true)
        end
        if halves > 0 then
            got(ftSet('spin', (halves * 180) .. ' SPIN', halves * S.spinPoints, t), true)
        end
        -- two or three kinds of rotation in one flight earn a named combo trick
        local cName, cPts
        if flips > 0 and rolls > 0 and halves > 0 then cName, cPts = 'FULL SEND', A.fullSendPoints
        elseif flips > 0 and rolls > 0 then cName, cPts = 'TWISTER', A.twisterPoints
        elseif rolls > 0 and halves > 0 then cName, cPts = 'CORKSCREW', A.corkscrewPoints
        elseif flips > 0 and halves > 0 then cName, cPts = 'HELIFLIP', A.heliflipPoints end
        if cName then got(ftSet('combo', cName, tonumber(cPts) or 0, t), false) end

        -- held postures
        local pitchDeg = math.deg(math.asin(clamp(o.f[3], -1, 1)))
        local inverted = o.u[3] < -0.5
        got(holdTrick('inverted', 'INVERTED', inverted, t), false)
        got(holdTrick('nosedive', 'NOSE DIVE', pitchDeg <= -55 and not inverted, t), false)
        got(holdTrick('rocket', 'ROCKET', pitchDeg >= 55 and not inverted, t), false)
        got(holdTrick('sidewinder', 'SIDEWINDER', math.abs(o.r[3]) >= 0.87, t), false)
    end
    if airTime >= (tonumber(A.bigHangTime) or 3.5) then
        got(ftSet('hang', 'MAJOR HANG TIME', tonumber(A.bigHangPoints) or 0, t), false)
    elseif airTime >= (tonumber(A.hangTime) or 2.0) then
        got(ftSet('hang', 'HANG TIME', tonumber(A.hangPoints) or 0, t), false)
    end
    if fresh and on(C.sound.trickSting) then menu.snd.playSound('trick') end
end

-- counts other vehicles passed within nearMissRadius (but not touched) during the jump
local function nearUpdate(car, x, y, z, t)
    if not on(C.bonus.nearMiss) or type(getAllVehicles) ~= 'function' then return end
    if t - near.t < 0.1 then return end
    near.t = t
    local ok, list = pcall(getAllVehicles)
    if not ok or type(list) ~= 'table' then return end
    local R, Rmin = tonumber(C.bonus.nearMissRadius) or 7.0, tonumber(C.bonus.nearMissMin) or 2.5
    for _, v in ipairs(list) do
        if v ~= car and not near.set[v] and doesVehicleExist(v) then
            local vx, vy, vz = getCarCoordinates(v)
            local dx, dy, dz = vx - x, vy - y, vz - z
            local d = math.sqrt(dx * dx + dy * dy + dz * dz)
            if d <= R and d >= Rmin then
                near.set[v] = true
                near.n = near.n + 1
            end
        end
    end
end

-- one frame of in-air tracking, shared by camera stunts and camera-less flights
local function trackAir(car, x, y, z, t, airTime)
    local o = orient(car)
    if o then rotUpdate(o) end
    scanTricks(o, t, airTime)
    nearUpdate(car, x, y, z, t)
end

-- grades the touchdown: PERFECT / GOOD / ROUGH, and whether the car landed travelling backwards
local function landingGrade(car, x, y, z, gz, hspeed)
    local o = orient(car)
    if not o then return nil end
    local B = C.bonus
    local pitch = math.deg(math.asin(clamp(o.f[3], -1, 1)))
    local fl = math.sqrt(o.f[1] * o.f[1] + o.f[2] * o.f[2])
    if gz and fl > 0.01 then -- subtract the slope so landing on a hill isn't punished
        local gz2 = groundBelow(x + o.f[1] / fl * 3, y + o.f[2] / fl * 3, z + 3)
        if gz2 then pitch = pitch - math.deg(atan2(gz2 - gz, 3)) end
    end
    pitch = math.abs(pitch)
    local roll = math.abs(math.deg(math.asin(clamp(o.r[3], -1, 1))))
    local ang = 0
    if hspeed >= 3 and fl > 0.05 then
        ang = math.deg(math.acos(clamp((o.f[1] * vel.x + o.f[2] * vel.y) / (fl * hspeed), -1, 1)))
    end
    local backwards = hspeed >= 5 and ang >= 150
    local upright = o.u[3] > 0.3
    local goodP, goodR, goodA = tonumber(B.goodPitch) or 25, tonumber(B.goodRoll) or 20, tonumber(B.goodAlign) or 60
    local perfP, perfR, perfA = tonumber(B.perfectPitch) or 12, tonumber(B.perfectRoll) or 10, tonumber(B.perfectAlign) or 25
    local grade = 'ROUGH'
    if upright and pitch <= goodP and roll <= goodR and (ang <= goodA or backwards) then grade = 'GOOD' end
    if upright and pitch <= perfP and roll <= perfR and ang <= perfA then grade = 'PERFECT' end
    return {grade = grade, backwards = backwards and upright and pitch <= goodP and roll <= goodR}
end

-- ===================== scoring =====================
local function award(outcome, base, t)
    local S = C.scoring
    if outcome == 'crash' then
        combo.n, combo.total = 0, 0
        menu.snd.lastTier = 0
        return 0, 0, 0, 1
    end
    if t - combo.last > S.comboWindow then combo.n, combo.total = 0, 0; menu.snd.lastTier = 0 end
    combo.n = combo.n + 1
    local mult = math.min(1 + 0.25 * (combo.n - 1), S.maxMultiplier)
    local factor = (outcome == 'rough') and S.roughFactor
        or ((outcome == 'splash') and (tonumber(C.water.splashFactor) or 0.6) or 1.0)
    local pts = math.floor(base * mult * factor)
    combo.total = combo.total + pts
    combo.last = t
    session.score = session.score + pts
    return pts, combo.n, combo.total, mult
end

local recordNames = {
    {'air', 'air time'}, {'height', 'height'}, {'dist', 'distance'},
    {'score', 'score'}, {'combo', 'combo'}, {'wheelie', 'wheelie'},
    {'wheelieDist', 'wheelie distance'}, {'grind', 'grind'}, {'drift', 'drift'},
}

local function checkRecords(vals)
    local R, new, changed = C.records, {}, false
    for _, e in ipairs(recordNames) do
        local k, label = e[1], e[2]
        local v = vals[k]
        if v and v > (tonumber(R[k]) or 0) then
            if (tonumber(R[k]) or 0) > 0 then new[#new + 1] = label end
            R[k], changed = v, true
        end
    end
    if changed then saveConfig() end
    return new
end

-- ===================== camera styles =====================
local function groundOr(cx, cy, ref, fallback)
    return groundBelow(cx, cy, ref) or fallback
end

local generators = {
    side = function(c)
        local out = {}
        for _, o in ipairs({{14, 6}, {-14, 6}, {10, 14}, {-10, 14}, {18, 0}, {-18, 0}}) do
            local cx = c.mx + (c.rx * o[1] + c.dx * o[2]) * c.k
            local cy = c.my + (c.ry * o[1] + c.dy * o[2]) * c.k
            out[#out + 1] = {cx, cy, groundOr(cx, cy, c.pz + 2, c.lz) + 1.8}
        end
        return out
    end,
    low = function(c)
        local out = {}
        for _, o in ipairs({{6, 18}, {-6, 18}, {4, 26}, {-4, 26}, {8, 12}, {-8, 12}}) do
            local cx = c.lx + (c.rx * o[1] + c.dx * o[2]) * c.k
            local cy = c.ly + (c.ry * o[1] + c.dy * o[2]) * c.k
            out[#out + 1] = {cx, cy, groundOr(cx, cy, c.lz + 3, c.lz) + 0.9}
        end
        return out
    end,
    high = function(c)
        local out = {}
        for _, o in ipairs({{22, 0}, {-22, 0}, {26, 10}, {-26, 10}, {30, -6}, {-30, -6}}) do
            local cx = c.mx + (c.rx * o[1] + c.dx * o[2]) * c.k
            local cy = c.my + (c.ry * o[1] + c.dy * o[2]) * c.k
            local gz = groundOr(cx, cy, c.pz + 2, c.lz)
            out[#out + 1] = {cx, cy, math.max(c.pz + 3, gz + 8)}
        end
        return out
    end,
}

-- slow camera movement per style (m/s): low rises, side tracks along the path, high sinks in
local driftVec = {
    low  = function(c) return 0, 0, 0.7 end,
    side = function(c) return c.dx * 4, c.dy * 4, 0 end,
    high = function(c) return 0, 0, -1.2 end,
}

local function styleOk(s) return s == 'follow' or s == 'sky' or generators[s] ~= nil end

local function pickStyle(height)
    local forced = tostring(C.camera.style):lower()
    if not styleOk(forced) then -- style = auto: use the per-vehicle setting
        local isBike = isCharOnAnyBike(PLAYER_PED)
        forced = tostring(isBike and C.camera.styleBike or C.camera.styleCar):lower()
    end
    if styleOk(forced) then return forced end
    local pool = (height >= C.camera.highAt) and {'high', 'side', 'low'} or {'low', 'side'}
    local filtered = {}
    for _, s in ipairs(pool) do
        if s ~= lastStyle then filtered[#filtered + 1] = s end
    end
    if #filtered == 0 then filtered = pool end
    return filtered[math.random(#filtered)]
end

local function lineClear(cx, cy, cz, x, y, z)
    local ok, blocked = pcall(processLineOfSight, cx, cy, cz, x, y, z,
        true, false, false, true, false, false, false, false)
    return not (ok and blocked)
end

-- Is the view from (cx,cy,cz) to the car blocked? Rays go to the car's centre and to its sides and roof, so a
-- trunk, pole or wall in the middle of the shot counts, while a lone obstacle at the very edge does not.
local function viewBlocked(cx, cy, cz, x, y, z)
    if not lineClear(cx, cy, cz, x, y, z + 0.4) then return true end
    local dx, dy = x - cx, y - cy
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then return false end -- looking (almost) straight down: nothing to side-step
    local px, py = -dy / len, dx / len
    local hits = 0
    for _, o in ipairs({{1.3, 0.4}, {-1.3, 0.4}, {0, 1.3}}) do
        if not lineClear(cx, cy, cz, x + px * o[1], y + py * o[1], z + o[2]) then hits = hits + 1 end
    end
    return hits >= 2
end

local function chooseCamera(car, x, y, z, height, forceStyle)
    local lx, ly, lz = predictLanding(x, y, z)
    local dx, dy = vel.x, vel.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then
        local h = math.rad(getCarHeading(car))
        dx, dy, len = -math.sin(h), math.cos(h), 1
    end
    dx, dy = dx / len, dy / len
    local c = {
        px = x, py = y, pz = z, lx = lx, ly = ly, lz = lz,
        mx = (x + lx) / 2, my = (y + ly) / 2,
        dx = dx, dy = dy, rx = dy, ry = -dx,
        k = C.camera.distance,
    }
    local first = forceStyle or pickStyle(height)
    if first == 'follow' or first == 'sky' then return nil, nil, nil, first, c end -- chosen on purpose
    local order = {first}
    for _, s in ipairs({'side', 'low', 'high'}) do
        if s ~= first then order[#order + 1] = s end
    end
    for _, s in ipairs(order) do
        for _, p in ipairs(generators[s](c)) do
            if not viewBlocked(p[1], p[2], p[3], x, y, z) then return p[1], p[2], p[3], s, c end
        end
    end
    -- every fixed angle is blocked: the caller switches to the fallback camera
    return nil, nil, nil, 'blocked', c
end

-- Overhead "sky" camera: the fallback when the main camera cannot see the car. It looks down from high above
-- (steepest angles first, because almost nothing sits between the sky and the car) and tracks the car every frame.
local sky = {x = 0, y = 0, z = 0, opt = nil, last = 0, nextCheck = 0, blockedSince = nil}
local SKY_OPTS = { -- {elevation above the horizon (deg), azimuth measured from "behind the car" (deg)}
    {80, 0}, {80, 90}, {80, -90}, {80, 180},
    {68, 0}, {68, 90}, {68, -90}, {68, 180},
    {55, 0}, {55, 90}, {55, -90}, {55, 180},
    {42, 0}, {42, 90}, {42, -90}, {42, 180},
}

local function travelDir(car)
    local dx, dy = vel.x, vel.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 2 then
        local hd = math.rad(getCarHeading(car))
        return -math.sin(hd), math.cos(hd)
    end
    return dx / len, dy / len
end

-- first overhead offset {ox, oy, oz} (relative to the car) with a clear view, or nil if even the sky is blocked
local function pickSkyOffset(car, x, y, z)
    local dx, dy = travelDir(car)
    local R = tonumber(C.camera.skyDistance) or 32.0
    local bx, by = -dx, -dy -- "behind" the car
    for _, o in ipairs(SKY_OPTS) do
        local el, az = math.rad(o[1]), math.rad(o[2])
        local ux = bx * math.cos(az) - by * math.sin(az)
        local uy = bx * math.sin(az) + by * math.cos(az)
        local ox, oy, oz = ux * R * math.cos(el), uy * R * math.cos(el), R * math.sin(el)
        if not viewBlocked(x + ox, y + oy, z + oz, x, y, z) then return {ox, oy, oz} end
    end
    return nil
end

local FOLLOW_OPTS = {{1.0, 1.0}, {0.7, 1.4}, {0.45, 0.8}, {0.3, 2.2}, {0.6, 2.6}} -- {distance scale, height scale}

-- chase camera: sits behind and above the car and keeps following it, so it is never frozen in place
local function startFollow(car, x, y, z, fromX, fromY, fromZ)
    local dx, dy = vel.x, vel.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then
        local hd = math.rad(getCarHeading(car))
        dx, dy, len = -math.sin(hd), math.cos(hd), 1
    end
    follow.dx, follow.dy = dx / len, dy / len
    local D, H = tonumber(C.camera.followDistance) or 10.0, tonumber(C.camera.followHeight) or 3.5
    if fromX then
        follow.x, follow.y, follow.z = fromX, fromY, fromZ -- continue from where the old camera was
    else
        follow.x, follow.y, follow.z = x - follow.dx * D, y - follow.dy * D, z + H
    end
    follow.last, follow.nextCheck, follow.opt, follow.blockedSince = now(), 0, nil, nil
    stunt.mode = 'follow'
    usedStyle = 'follow'
    setFixedCameraPosition(follow.x, follow.y, follow.z, 0.0, 0.0, 0.0)
end

local function startSky(car, x, y, z, opt)
    sky.opt = opt
    sky.x, sky.y, sky.z = x + opt[1], y + opt[2], z + opt[3] -- hard cut straight to the new view
    sky.last, sky.nextCheck, sky.blockedSince = now(), now() + 0.1, nil
    stunt.mode = 'sky'
    stunt.skyTried = true
    usedStyle = 'sky'
    setFixedCameraPosition(sky.x, sky.y, sky.z, 0.0, 0.0, 0.0)
end

-- the main camera cannot see the car: overhead camera first, chase camera if even the sky is blocked
local function startFallback(car, x, y, z, fromX, fromY, fromZ)
    if tostring(C.camera.fallback):lower() ~= 'follow' then
        local opt = pickSkyOffset(car, x, y, z)
        if opt then startSky(car, x, y, z, opt); return end
    end
    startFollow(car, x, y, z, fromX, fromY, fromZ)
end

local function newFixedCam(c, s, cx, cy, cz, t0)
    local vx, vy, vz = driftVec[s](c)
    local minZ = (groundBelow(cx, cy, cz + 1) or (cz - 1.8)) + 1.0
    stunt.mode = 'fixed'
    stunt.skyTried = false
    stunt.cam = {x = cx, y = cy, z = cz, vx = vx, vy = vy, vz = vz, minZ = minZ, t0 = t0}
    usedStyle = s
    setFixedCameraPosition(cx, cy, cz, 0.0, 0.0, 0.0)
end

local function startCamera(car, x, y, z, height)
    local cx, cy, cz, s, c
    if tostring(C.camera.mode) ~= 'gta6' then cx, cy, cz, s, c = chooseCamera(car, x, y, z, height) end
    stunt.repicks, stunt.blockedSince, stunt.nextBlockCheck = 0, nil, 0
    stunt.cuts, stunt.shotStart, stunt.landCam, stunt.nextCutTry = 0, now(), false, 0
    camShown = true
    if tostring(C.camera.mode) == 'gta6' then
        menu.vi.start(car, x, y, z)
    elseif cx then
        lastStyle = s
        newFixedCam(c, s, cx, cy, cz, now())
    elseif s == 'follow' then
        startFollow(car, x, y, z)                 -- style = follow
    elseif s == 'sky' then
        local opt = pickSkyOffset(car, x, y, z)   -- style = sky
        if opt then startSky(car, x, y, z, opt) else startFollow(car, x, y, z) end
    else
        startFallback(car, x, y, z)               -- every fixed angle is blocked
    end
    pointCameraAtCar(car, 15, on(C.camera.smoothIn) and 1 or 2) -- 15 = fixed mode; 1 = blend, 2 = cut
    menu.snd.playSound('whoosh')
    if stunt.mode ~= 'vi' and on(C.camera.fovPunch) and type(cameraSetLerpFov) == 'function' then
        pcall(cameraSetLerpFov, tonumber(C.camera.fovFrom) or 88.0, tonumber(C.camera.fovTo) or 70.0,
            math.floor(tonumber(C.camera.fovTime) or 450), true)
    end
end

-- nothing works (even the chase camera is blocked): hand the view back, the stunt itself keeps being tracked
local function giveUpCamera()
    if camShown then restoreCameraJumpcut() end
    camShown = false
    if stunt then stunt.camOff = true end
end

local function fixedCamPos(t)
    local c = stunt.cam
    local e = on(C.camera.drift) and (t - c.t0) or 0
    local k = tonumber(C.camera.driftScale) or 1.0
    return c.x + c.vx * e * k, c.y + c.vy * e * k, math.max(c.minZ, c.z + c.vz * e * k)
end

-- ===================== gta6-style camera (experimental) =====================
-- One continuous moving shot: starts low behind the car, sweeps to its side, then comes round to the front.
-- keys: seconds since the cut, angle from the travel direction (180 = behind), distance, height above the car
menu.vi.keys = {{0.0, 165, 5.5, 0.1}, {0.6, 125, 6.0, -0.1}, {1.4, 90, 7.0, 0.2}, {2.6, 42, 8.0, 0.9}, {4.5, 18, 9.5, 1.6}}

function menu.vi.place(car, x, y, z, t)
    local V = menu.vi.shot
    local age = (t - V.t0) * (tonumber(C.camera.viOrbit) or 1.0)
    local K = menu.vi.keys
    local a, b = K[#K], K[#K]
    for i = 1, #K - 1 do
        if age < K[i + 1][1] then a, b = K[i], K[i + 1]; break end
    end
    local f = a == b and 0 or clamp((age - a[1]) / (b[1] - a[1]), 0, 1)
    f = f * f * (3 - 2 * f)
    local function mix(n) return a[n] + (b[n] - a[n]) * f end
    local dist = mix(3) * (tonumber(C.camera.viDist) or 1.0)
    local function at(side, shrink, lift)
        local r = V.heading + side * math.rad(mix(2))
        return x + math.cos(r) * dist * shrink, y + math.sin(r) * dist * shrink, z + mix(4) + lift
    end
    -- scenery in the way: try the other side, then closer and higher
    local cx, cy, cz
    for _, o in ipairs({{V.side, 1, 0}, {-V.side, 1, 0}, {V.side, 0.6, 1}, {-V.side, 0.6, 1}, {V.side, 0.3, 4}}) do
        cx, cy, cz = at(o[1], o[2], o[3])
        if lineClear(cx, cy, cz, x, y, z) then V.side = o[1]; break end
    end
    local gz = groundBelow(cx, cy, cz + 1.5)
    if gz then cz = math.max(cz, gz + 0.4) end
    -- ease the offset (not the position), so a fast car never leaves the camera behind
    local k = V.ox and (1 - math.exp(-7 * clamp(t - V.last, 0.001, 0.1))) or 1
    V.ox, V.oy, V.oz = (V.ox or 0) + (cx - x - (V.ox or 0)) * k, (V.oy or 0) + (cy - y - (V.oy or 0)) * k,
        (V.oz or 0) + (cz - z - (V.oz or 0)) * k
    V.last = t
    setFixedCameraPosition(x + V.ox, y + V.oy, z + V.oz, 0.0, 0.0, 0.0)
end

function menu.vi.start(car, x, y, z)
    local heading
    if vel.x * vel.x + vel.y * vel.y > 1 then heading = math.atan2(vel.y, vel.x)
    else heading = math.rad(getCarHeading(car) + 90) end
    menu.vi.shot = {t0 = now(), last = now(), heading = heading, side = math.random(2) == 1 and 1 or -1}
    stunt.mode = 'vi'
    menu.vi.place(car, x, y, z, now())
end

function menu.vi.setSpeed(v)
    if type(setTimeScale) == 'function' then setTimeScale(v)
    elseif ffi then ffi.cast('float*', 0xB7CB64)[0] = v end
end

-- every frame: slow motion, lens and the "normal view" key. This is the only place that changes game speed,
-- so however a shot ends (landing, crash, key, cancel) the speed goes back to normal here.
function menu.vi.update(dtReal)
    local V = menu.vi
    local on_ = active and camShown and stunt and stunt.mode == 'vi'
    local vk = tonumber(C.camera.exitKey) or 0x58
    if on_ and not menu.open and type(isKeyJustPressed) == 'function' and isKeyJustPressed(vk)
        and not (type(sampIsChatInputActive) == 'function' and sampIsChatInputActive())
        and not (type(sampIsDialogActive) == 'function' and sampIsDialogActive()) then
        restoreCameraJumpcut() -- the stunt is still tracked and scored
        camShown, stunt.camOff, on_ = false, true, false
    end
    if on_ and not menu.photo.fov and type(cameraSetLerpFov) == 'function' then
        local fov = tonumber(C.camera.viFov) or 55.0
        pcall(cameraSetLerpFov, fov, fov, 1000, true)
        V.lens = true
    elseif not on_ and V.lens and not menu.photo.fov then
        V.lens = false
        pcall(cameraSetLerpFov, 70.0, 70.0, 200, true)
    end
    local want = 1.0
    if on_ and on(C.camera.viSlow) and not menu.open and not (landedAt or crashAt or splashAt) then
        want = clamp(tonumber(C.camera.viSpeed) or 0.35, 0.15, 1.0)
    end
    if want ~= V.scale then
        now() -- settle the clock at the old speed first
        local step = clamp(dtReal, 0, 0.05) * 4
        V.scale = want > V.scale and math.min(want, V.scale + step) or math.max(want, V.scale - step)
        pcall(V.setSpeed, V.scale)
    end
end

-- every frame while our camera is on screen: moves it, and reacts when scenery blocks the view
local function updateCamera(car, x, y, z, t, height, inAir)
    if not (stunt and camShown) then return end

    if stunt.mode == 'vi' then
        if inAir and not landedAt and not splashAt then menu.vi.place(car, x, y, z, t) end -- holds still on landing
        return
    end

    if stunt.mode == 'follow' then
        local dt = clamp(t - follow.last, 0.001, 0.1)
        follow.last = t
        local D = (tonumber(C.camera.followDistance) or 10.0) * (tonumber(C.camera.distance) or 1.0)
        local H = tonumber(C.camera.followHeight) or 3.5
        -- smoothed travel direction (falls back to the last one when the car is nearly still)
        local hs = math.sqrt(vel.x * vel.x + vel.y * vel.y)
        if hs > 2 then
            local a = 1 - math.exp(-3 * dt)
            local nx = follow.dx + (vel.x / hs - follow.dx) * a
            local ny = follow.dy + (vel.y / hs - follow.dy) * a
            local nl = math.sqrt(nx * nx + ny * ny)
            if nl > 0.01 then follow.dx, follow.dy = nx / nl, ny / nl end
        end
        local function target(o) return x - follow.dx * D * o[1], y - follow.dy * D * o[1], z + H * o[2] end
        if t >= follow.nextCheck then -- ~10 times a second: is the view still clear? if not, pull in / go higher
            follow.nextCheck = t + 0.1
            local ok = false
            if follow.opt then
                local tx, ty, tz = target(follow.opt)
                ok = lineClear(tx, ty, tz, x, y, z)
            end
            if not ok then
                follow.opt = nil
                for _, o in ipairs(FOLLOW_OPTS) do
                    local tx, ty, tz = target(o)
                    if lineClear(tx, ty, tz, x, y, z) then follow.opt = o; break end
                end
            end
        end
        if follow.opt then
            follow.blockedSince = nil
            local tx, ty, tz = target(follow.opt)
            local k = 1 - math.exp(-(tonumber(C.camera.followSmooth) or 7.0) * dt)
            follow.x, follow.y, follow.z = follow.x + (tx - follow.x) * k, follow.y + (ty - follow.y) * k,
                follow.z + (tz - follow.z) * k
        else
            follow.blockedSince = follow.blockedSince or t
            if not stunt.skyTried and t - follow.blockedSince > 0.3 then
                stunt.skyTried = true
                local opt = pickSkyOffset(car, x, y, z)
                if opt then startSky(car, x, y, z, opt); return end
            end
            if t - follow.blockedSince > 0.8 then giveUpCamera(); return end
        end
        local gz = groundBelow(follow.x, follow.y, follow.z + 1)
        setFixedCameraPosition(follow.x, follow.y, gz and math.max(follow.z, gz + 0.8) or follow.z, 0.0, 0.0, 0.0)
        return
    end

    if stunt.mode == 'sky' then
        local dt = clamp(t - sky.last, 0.001, 0.1)
        sky.last = t
        if t >= sky.nextCheck then -- ~10 times a second: still a clear view? if not, look for another overhead spot
            sky.nextCheck = t + 0.1
            local ok = sky.opt and not viewBlocked(x + sky.opt[1], y + sky.opt[2], z + sky.opt[3], x, y, z)
            if not ok then sky.opt = pickSkyOffset(car, x, y, z) end
        end
        if sky.opt then
            sky.blockedSince = nil
            local k = 1 - math.exp(-(tonumber(C.camera.skySmooth) or 9.0) * dt)
            sky.x = sky.x + (x + sky.opt[1] - sky.x) * k
            sky.y = sky.y + (y + sky.opt[2] - sky.y) * k
            sky.z = sky.z + (z + sky.opt[3] - sky.z) * k
        else
            sky.blockedSince = sky.blockedSince or t
            if t - sky.blockedSince > 0.4 then startFollow(car, x, y, z, sky.x, sky.y, sky.z); return end
        end
        setFixedCameraPosition(sky.x, sky.y, sky.z, 0.0, 0.0, 0.0)
        return
    end

    -- fixed camera: slow drift, plus blocked-view detection
    local cx, cy, cz = fixedCamPos(t)
    if on(C.camera.drift) then setFixedCameraPosition(cx, cy, cz, 0.0, 0.0, 0.0) end
    if not on(C.camera.blockCheck) or t < (stunt.nextBlockCheck or 0) then return end
    stunt.nextBlockCheck = t + 0.12
    local dx, dy, dz = cx - x, cy - y, cz - z
    local far = math.sqrt(dx * dx + dy * dy + dz * dz) > (tonumber(C.camera.maxCamDistance) or 90.0)
    if not far and not viewBlocked(cx, cy, cz, x, y, z) then stunt.blockedSince = nil; return end
    stunt.blockedSince = stunt.blockedSince or t
    if t - stunt.blockedSince < (tonumber(C.camera.blockGrace) or 0.35) then return end

    -- stayed blocked (a tree, a wall, the bridge...): switch to the fallback camera instead of nudging the same angle
    stunt.blockedSince = nil
    startFallback(car, x, y, z, cx, cy, cz)
    menu.snd.playSound('whoosh', 0.45)
end

local function stopCamera(smooth)
    menu.snd.buildupUpdate(nil)
    live.on = false
    if active and camShown then
        if smooth and on(C.camera.smoothReturn) then restoreCamera() else restoreCameraJumpcut() end
    end
    camShown = false
    active, trackedCar, stunt = false, nil, nil
    airStart, landedAt, crashAt, splashAt = nil, nil, nil, nil
    cooldownEnd = now() + C.camera.cooldown
end

local function doShake(fall)
    if not on(C.camera.landingShake) or fall < 7 or type(shakeCam) ~= 'function' then return end
    pcall(shakeCam, math.floor(clamp(fall * 15, 120, 600)))
end

local function drawBars(t)
    local dt = t - lastFrame
    lastFrame = t
    local target = (camShown and on(C.camera.bars)) and 1 or 0
    local step = dt / math.max(C.camera.barSpeed, 0.05)
    if barAmt < target then barAmt = math.min(target, barAmt + step)
    elseif barAmt > target then barAmt = math.max(target, barAmt - step) end
    if barAmt > 0 and type(renderDrawBox) == 'function' then
        local w, h = getScreenResolution()
        local bh = h * C.camera.barSize * barAmt
        renderDrawBox(0, 0, w, bh, 0xFF000000)
        renderDrawBox(0, h - bh, w, bh, 0xFF000000)
    end
end

-- ===================== HUD =====================
-- Score panel + combo meter (left), live flight stats (top), banners and a result card (centre).
local ui = {u = 1.0, prev = 0}
local widthCache, heightCache, widthCount = {}, {}, 0 -- font metrics are looked up once, not every frame
local uiBroken = false                                   -- set if the HUD ever errors; the stunt camera keeps working
local WHITE, YELLOW, GOLD, GREEN, RED, CYAN, GRAY, ORANGE =
    0xFFFFFF, 0xFFCC00, 0xFFD700, 0x55E070, 0xFF4040, 0x40D0FF, 0xB4B4B4, 0xFF8A2A

-- colour themes: white, yellow (the main accent), gold, green, red, cyan, gray, orange
menu.themes = {
    {name = 'Classic', 0xFFFFFF, 0xFFCC00, 0xFFD700, 0x55E070, 0xFF4040, 0x40D0FF, 0xB4B4B4, 0xFF8A2A},
    {name = 'Neon',    0xF4F4FF, 0xFF2BD6, 0x39FF14, 0x00FFA2, 0xFF3860, 0x00E5FF, 0xA6A6C8, 0xFFA800},
    {name = 'Ice',     0xF0FAFF, 0x7FDBFF, 0xBFEFFF, 0x7CFFCB, 0xFF6B81, 0x39B7FF, 0xA9BCCB, 0xFFB86B},
    {name = 'Ember',   0xFFF3E6, 0xFF7A1A, 0xFFB347, 0xA8E05F, 0xFF3B30, 0xFFD166, 0xC9B8A8, 0xFF5A1F},
    {name = 'Mint',    0xF2FFF8, 0x2EE6A6, 0x9CFFD8, 0x3DDC84, 0xFF5C7A, 0x5CE1E6, 0xA8C4B8, 0xFFB070},
    {name = 'Skater',  0xFFFFFF, 0xFFD21E, 0xFFE45C, 0x6BFF3A, 0xFF2A2A, 0x36C8FF, 0xD0D0D0, 0xFF7A00},
    {name = 'Mono',    0xFFFFFF, 0xE0E0E0, 0xFFFFFF, 0xD0D0D0, 0xB0B0B0, 0xC8C8C8, 0x9A9A9A, 0xBEBEBE},
}
menu.accents = {
    {name = 'Theme'}, {name = 'Gold', rgb = 0xFFD700}, {name = 'Orange', rgb = 0xFF8A2A}, {name = 'Red', rgb = 0xFF4040},
    {name = 'Pink', rgb = 0xFF5CC8}, {name = 'Purple', rgb = 0xB07CFF}, {name = 'Blue', rgb = 0x4DA3FF},
    {name = 'Cyan', rgb = 0x40D0FF}, {name = 'Green', rgb = 0x55E070}, {name = 'White', rgb = 0xFFFFFF},
}
menu.fonts = {'Arial', 'Arial Black', 'Verdana', 'Tahoma', 'Trebuchet MS', 'Segoe UI', 'Calibri', 'Impact',
    'Franklin Gothic Medium', 'Century Gothic', 'Georgia', 'Consolas', 'Courier New', 'Lucida Console', 'Comic Sans MS'}

-- puts the chosen theme (and accent colour) into the palette the whole HUD draws with
function menu.applyTheme()
    local name, th = tostring(C.hud.theme), nil
    for _, x in ipairs(menu.themes) do
        if x.name == name then th = x; break end
    end
    th = th or menu.themes[1]
    WHITE, YELLOW, GOLD, GREEN, RED, CYAN, GRAY, ORANGE = th[1], th[2], th[3], th[4], th[5], th[6], th[7], th[8]
    local acc = tostring(C.hud.accentColor)
    for _, a in ipairs(menu.accents) do
        if a.name == acc and a.rgb then YELLOW = a.rgb end
    end
end

local function argb(a, rgb)
    local op = clamp(tonumber(C.hud.opacity) or 0.9, 0.1, 1.0)
    return math.floor(clamp(a * op, 0, 1) * 255 + 0.5) * 16777216 + (rgb % 16777216)
end

local function fmt(n) -- 12345 -> "12,345"
    local str = tostring(math.floor((tonumber(n) or 0) + 0.5))
    local r = str:reverse():gsub('(%d%d%d)', '%1,')
    r = r:reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end

local function createFonts()
    menu.applyTheme()
    if menu.hud then menu.hud.freeFonts() end
    if type(renderCreateFont) ~= 'function' then return end
    local _, h = getScreenResolution()
    ui.u = clamp(h / 900, 0.7, 2.2) * (tonumber(C.hud.scale) or 1.0)
    local base = (tonumber(C.hud.size) or 11) * ui.u
    local body, title = tostring(C.hud.font), tostring(C.hud.titleFont)
    -- Sizes are capped: very large fonts can fail to build, and using a broken font crashes the script.
    local sSmall = math.floor(clamp(base, 8, 16) + 0.5)
    local sMid   = math.floor(clamp(base * 1.35, 11, 22) + 0.5)
    local sBig   = math.floor(clamp(base * 2.3, 16, 32) + 0.5)
    widthCache, heightCache, widthCount = {}, {}, 0
    if type(renderReleaseFont) == 'function' then -- give the old fonts back when they are rebuilt (scale / font changes)
        for _, f in ipairs({hudFont or false, hudFontMid or false, hudFontBig or false}) do
            if f then pcall(renderReleaseFont, f) end
        end
    end
    hudFont, hudFontMid, hudFontBig, hudFontTitle = nil, nil, nil, nil
    local f1 = renderCreateFont(body, sSmall, 4)   -- small labels
    local f2 = renderCreateFont(body, sMid, 5)     -- rows
    local f3 = renderCreateFont(title, sBig, 5)    -- numbers and headings
    if f1 and f2 and f3 then
        hudFont, hudFontMid, hudFontBig, hudFontTitle = f1, f2, f3, f3 -- headings reuse the big font
    else
        msg('HUD fonts could not be created - HUD disabled. Try another hud.font / hud.titleFont in the ini.')
    end
end

-- Font metrics: called directly (never through pcall) and cached.
local function textW(font, text)
    text = tostring(text)
    local key = tostring(font) .. '|' .. text
    local w = widthCache[key]
    if w then return w end
    if type(renderGetFontDrawTextLength) == 'function' then
        w = tonumber(renderGetFontDrawTextLength(font, text))
    end
    w = w or (#text * 9 * ui.u)
    if widthCount > 400 then widthCache, widthCount = {}, 0 end
    widthCache[key], widthCount = w, widthCount + 1
    return w
end

local function textH(font)
    local hh = heightCache[font]
    if hh then return hh end
    if type(renderGetFontDrawHeight) == 'function' then hh = tonumber(renderGetFontDrawHeight(font)) end
    hh = hh or (20 * ui.u)
    heightCache[font] = hh
    return hh
end

-- align: nil/'l' = left, 'c' = centred on x, 'r' = right edge at x
local function drawText(font, text, x, y, rgb, a, align)
    if align == 'c' then x = x - textW(font, text) / 2
    elseif align == 'r' then x = x - textW(font, text) end
    renderFontDrawText(font, text, x, y, argb(a or 1, rgb))
end

local function nextMult(t) -- multiplier the next stunt would get
    local n = (t - combo.last > C.scoring.comboWindow) and 0 or combo.n
    return math.min(1 + 0.25 * n, C.scoring.maxMultiplier)
end

local function multStr(m) -- 1.5 -> "1.5", 3 -> "3"
    local str = string.format('%.2f', m)
    str = str:gsub('0+$', '')
    str = str:gsub('%.$', '')
    return str
end

-- Water impact: watches for the vehicle (or a thrown rider) going into water, whether or not the
-- stunt camera or the trick scoring is following the jump.
menu.water = {seen = -1e9, dry = false, fall = 0, fallT = 0, played = -1e9}
function menu.water.watch(t)
    local W = menu.water
    if not (on(C.main.enabled) and on(C.water.enabled)) then W.dry = false; return end
    local car = isCharInAnyCar(PLAYER_PED) and storeCarCharIsInNoSave(PLAYER_PED) or nil
    if car then W.car, W.seen = car, t end
    if t - W.seen > 2 or not doesVehicleExist(W.car) then W.dry, W.z = false, nil; return end -- on foot
    local x, y, z = getCarCoordinates(W.car)
    if W.z and t > W.t then
        local down = (W.z - z) / (t - W.t)
        if down > 80 then W.dry = false -- a teleport, not a fall
        elseif down > W.fall or t - W.fallT > 0.6 then W.fall, W.fallT = down, t end
    end
    W.z, W.t = z, t
    local wet = isCarInWater(W.car) or (type(isCharInWater) == 'function' and isCharInWater(PLAYER_PED))
    if wet and W.dry and t - W.played > 2 and not (isCharInAnyBoat(PLAYER_PED) and W.fall < 4) then
        W.played = t
        menu.snd.playSound('splash', clamp(W.fall / 20, 0.45, 1.0))
    end
    W.dry = not wet
end

function onD3DPresent()
    menu.photo.present()
end

-- ===================== feedback =====================
local function showText(text)
    if on(C.feedback.enabled) and not menu.photo.saved then printStringNow(text, C.feedback.showTime) end
end

-- true when the HUD result card replaces the plain on-screen text
local function cardActive()
    return on(C.hud.enabled) and on(C.hud.scorecard) and hudFont ~= nil
end

local function scoreLines(pts, n, total, mult, outcome)
    if not on(C.scoring.enabled) or outcome == 'crash' then return '' end
    local line = string.format('~n~~y~Score %d', pts)
    if n > 1 then line = line .. string.format('   Combo x%d (%.2fx)   Total %d', n, mult, total) end
    return line
end

-- best jump per take-off spot (a grid cell of bonus.spotSize metres)
local function spotKey(x, y)
    local s = tonumber(C.bonus.spotSize) or 30
    local function cell(v)
        local g = math.floor(v / s)
        return g < 0 and ('m' .. -g) or tostring(g)
    end
    return 's' .. cell(x) .. '_' .. cell(y)
end

local function checkSpot(x, y, pts)
    if not on(C.bonus.spots) then return false end
    C.spots = C.spots or {}
    local key = spotKey(x, y)
    local prev = tonumber(C.spots[key]) or 0
    if pts > prev then
        C.spots[key] = pts
        return prev > 0
    end
    return false
end

local function finishStunt(outcome, t, playerDead)
    local touch = landedAt or splashAt
    local endT = touch or crashAt or t
    local air = endT - (stunt.airStart or endT)
    local dx, dy = lastPos.x - stunt.takeoff.x, lastPos.y - stunt.takeoff.y
    local dist = math.sqrt(dx * dx + dy * dy)
    local names, trickPts, items = {}, 0, {}
    local function add(name, pts)
        pts = tonumber(pts) or 0
        names[#names + 1] = name
        items[#items + 1] = {name = name, pts = pts}
        trickPts = trickPts + pts
    end

    if outcome ~= 'crash' then
        local _, _, trickItems = describeTricks()
        for _, it in ipairs(trickItems) do add(it.name, it.pts) end
        if near.n > 0 then
            add((near.n > 1 and (near.n .. 'x ') or '') .. 'NEAR MISS', near.n * (tonumber(C.bonus.nearMissPoints) or 0))
        end
        if on(C.bonus.distTiers) then
            for _, tr in ipairs({{'INSANE JUMP', 'insane'}, {'MEGA JUMP', 'mega'}, {'LONG JUMP', 'long'}}) do
                local d = tonumber(C.bonus[tr[2] .. 'Dist'])
                if d and dist >= d then
                    add(tr[1], C.bonus[tr[2] .. 'Points'])
                    break
                end
            end
        end
        local B, L = C.bonus, stunt.landing
        if outcome == 'clean' and L then
            if L.grade == 'PERFECT' and on(B.perfectLanding) then add('PERFECT LANDING', B.perfectPoints) end
            if L.backwards and on(B.risk) then add('BACKWARDS LANDING', B.reversePoints) end
        end
        if on(B.risk) and touch and (touch - lateTrickAt) <= (tonumber(B.lateWindow) or 0.6) then
            add('LATE TRICK', B.latePoints)
        end
    end

    local S = C.scoring
    local jumpPts = air * S.airPoints + stunt.peak * S.heightPoints + dist * S.distPoints
    local base = jumpPts + trickPts
    local pts, n, total, mult = award(outcome, base, t)
    local factor = (outcome == 'rough' and S.roughFactor)
        or (outcome == 'splash' and (tonumber(C.water.splashFactor) or 0.6)) or 1.0

    if outcome == 'crash' or (outcome == 'rough' and on(C.sound.booOnRough)) then
        if not stunt.booed then menu.snd.playSound('boo') end
    else
        menu.snd.rewardSounds(total, n)
    end

    -- plain-text version (used when the HUD card is off)
    local head = (outcome == 'clean' and '~g~STUNT!')
        or (outcome == 'rough' and '~y~ROUGH LANDING!')
        or (outcome == 'splash' and '~b~SPLASH!')
        or '~r~WIPEOUT!'
    local text = head
    if #names > 0 then text = text .. '~n~~w~' .. table.concat(names, ', ') end
    text = text .. string.format('~n~~w~Air %.1fs  Height %dm  Dist %dm',
        air, math.floor(stunt.peak + 0.5), math.floor(dist + 0.5))
    text = text .. scoreLines(pts, n, total, mult, outcome)

    local notes = {}
    if outcome ~= 'crash' then
        local new = checkRecords({air = air, height = stunt.peak, dist = dist, score = pts, combo = total})
        if #new > 0 then
            text = text .. '~n~~y~New personal best: ' .. table.concat(new, ', ')
            notes[#notes + 1] = 'NEW PERSONAL BEST: ' .. table.concat(new, ', ')
        end
        if checkSpot(stunt.takeoff.x, stunt.takeoff.y, pts) then
            text = text .. '~n~~y~New record for this spot!'
            notes[#notes + 1] = 'NEW RECORD FOR THIS SPOT'
            addPopup('NEW SPOT RECORD', 0xFFFFD700)
        end
        pushHistory({kind = 'JUMP', outcome = outcome, pts = pts, air = air, dist = dist,
            height = stunt.peak, names = table.concat(names, ', ')})
    elseif on(S.enabled) and combo.last > 0 then
        text = text .. '~n~~r~Combo lost'
        notes[#notes + 1] = 'COMBO LOST'
    end
    local st = C.stats
    if outcome == 'crash' then
        st.wipeouts = (tonumber(st.wipeouts) or 0) + 1
    else
        st.stunts = (tonumber(st.stunts) or 0) + 1
        st.air = (tonumber(st.air) or 0) + air
        st.dist = (tonumber(st.dist) or 0) + dist
    end
    saveConfig()

    local heads = {
        clean  = {'LANDED!', 0xFF55E070}, rough = {'SLOPPY LANDING', 0xFFFF8A2A},
        splash = {'SPLASHDOWN!', 0xFF40D0FF}, crash = {'WIPEOUT!', 0xFFFF4040},
    }
    local hd = heads[outcome] or heads.clean
    card = {t0 = now(), head = hd[1], color = hd[2], items = items, jump = jumpPts, base = base, mult = mult,
        factor = factor, pts = pts, n = n, total = total, outcome = outcome,
        air = air, height = stunt.peak, dist = dist, notes = notes}
    if not cardActive() then showText(text) end
    menu.photo.commit(pts, {names = table.concat(names, ', '), air = air, height = stunt.peak})
    stopCamera(not playerDead)
end

-- ===================== bike wheelies / stoppies / car grinds =====================
local groundLabels = {WHEELIE = '~g~WHEELIE!', STOPPIE = '~g~STOPPIE!', GRIND = '~g~GRIND!', DRIFT = '~g~DRIFT!'}

-- true when the HUD is on: results then appear on the trick line instead of as plain on-screen text
local function hudReady()
    return on(C.hud.enabled) and hudFont ~= nil
end

-- balance meter value: -1 at lo, 0 halfway, +1 at hi
local function rangeB(v, lo, hi)
    return (v - lo) / (hi - lo) * 2 - 1
end

local function groundBegin(kind, x, y, t, dir)
    ground.kind, ground.t0, ground.tLast, ground.last = kind, t, t, t
    ground.acc, ground.x0, ground.y0, ground.x, ground.y = 0, x, y, x, y
    ground.switches, ground.switchT, ground.dir, ground.airSince, ground.sounding = 0, nil, dir, nil, false
end

local function endGround(t, award_it)
    if ground.kind then
        local dur = ground.acc or 0 -- time the trick was actually being held
        if award_it and dur >= C.tricks.minTrickTime then
            local dx, dy = ground.x - ground.x0, ground.y - ground.y0
            local dist = math.sqrt(dx * dx + dy * dy)
            local S = C.scoring
            local per = (ground.kind == 'GRIND' and S.grindPoints) or (ground.kind == 'DRIFT' and S.driftPoints)
                or S.wheeliePoints
            local sw = (ground.kind == 'DRIFT') and (ground.switches or 0) or 0
            local trickPts = dur * per + sw * (tonumber(C.tricks.driftSwitchPoints) or 150)
            local distPts = dist * S.distPoints
            local base = trickPts + distPts
            local pts, n, total, mult = award('clean', base, t)
            menu.snd.rewardSounds(total, n)

            local vals = {score = pts, combo = total}
            if ground.kind == 'GRIND' then vals.grind = dur
            elseif ground.kind == 'DRIFT' then vals.drift = dur
            else vals.wheelie, vals.wheelieDist = dur, dist end
            pushHistory({kind = ground.kind, outcome = 'clean', pts = pts, dur = dur, dist = dist})
            local new = checkRecords(vals)
            local st = C.stats
            st.groundTime = (tonumber(st.groundTime) or 0) + dur
            saveConfig()

            local names = {ground.kind}
            if sw > 0 then names[2] = sw > 1 and ('SWITCH x' .. sw) or 'SWITCH' end
            local note = (#new > 0) and ('NEW PERSONAL BEST: ' .. table.concat(new, ', ')) or nil
            tlResult('clean', names, base, pts, mult, string.format('%.1fs   %dm', dur, math.floor(dist + 0.5)), note)
            if not hudReady() then
                local text = string.format('%s~n~~w~Time %.1fs  Dist %dm', groundLabels[ground.kind] or '~g~TRICK!',
                    dur, math.floor(dist + 0.5)) .. scoreLines(pts, n, total, mult, 'clean')
                if note then text = text .. '~n~~y~New personal best: ' .. table.concat(new, ', ') end
                showText(text)
            end
        end
    end
    if ground.sounding then menu.snd.stopSound('grind'); ground.sounding = false end
    ground.kind = nil
    bal.on = false
end

-- leaving the ground for a moment (a bump, a kerb) does not end a drift or a wheelie
local function groundAirborne(t)
    if not ground.kind then return end
    ground.airSince = ground.airSince or t
    if t - ground.airSince > 0.5 then endGround(t, false) end
end

-- Each frame on the ground: decides which trick (if any) is being held, feeds the balance meter, and for a
-- drift keeps the trick alive across a switch from one side to the other (driftGrace seconds).
local function updateGroundTricks(car, x, y, z, gz, hspeed, height, t)
    ground.airSince = nil
    if on(C.water.enabled) and type(isCarInWater) == 'function' and isCarInWater(car) then
        endGround(t, false); return
    end
    local onBike = isCharOnAnyBike(PLAYER_PED)
    if onBike and not on(C.tricks.wheelies) then endGround(t, false); return end
    if not onBike and not (on(C.tricks.enabled) and (on(C.tricks.grind) or on(C.tricks.drift))) then
        endGround(t, false); return
    end
    local o = orient(car)
    if not o then return end
    local T = C.tricks
    local pitch = math.deg(math.asin(clamp(o.f[3], -1, 1)))
    local kind, bval, dir
    if not onBike then -- cars: two wheels = grind, a held sideways slide = drift
        local roll = math.abs(math.deg(math.asin(clamp(o.r[3], -1, 1))))
        if on(T.grind) and height < 1.5 and hspeed >= 5 and o.u[3] > 0.05
            and roll >= T.grindMinRoll and roll <= T.grindMaxRoll then
            kind = 'GRIND'
            bval = rangeB(roll, T.grindMinRoll - 5, T.grindMaxRoll)
        elseif on(T.drift) and height < 1.5 and hspeed >= T.driftMinSpeed and o.u[3] > 0.7 then
            local fl = math.sqrt(o.f[1] * o.f[1] + o.f[2] * o.f[2])
            if fl > 0.05 then
                local ang = math.deg(math.acos(clamp((o.f[1] * vel.x + o.f[2] * vel.y) / (fl * hspeed), -1, 1)))
                if ang >= T.driftMinAngle and ang <= T.driftMaxAngle then
                    kind = 'DRIFT'
                    -- which way the nose points relative to the travel direction: +1 right, -1 left
                    dir = ((o.f[1] * vel.y - o.f[2] * vel.x) > 0) and 1 or -1
                    bval = rangeB(ang, T.driftMinAngle - 5, tonumber(T.driftTop) or 75)
                end
            end
        end
    elseif height < 1.5 and hspeed >= 4 and o.u[3] > 0.2 then
        local rel = pitch
        if math.abs(pitch) > 10 and gz then -- subtract the slope so hills don't count
            local fl = math.sqrt(o.f[1] * o.f[1] + o.f[2] * o.f[2])
            if fl > 0.01 then
                local gz2 = groundBelow(x + o.f[1] / fl * 3, y + o.f[2] / fl * 3, z + 3)
                if gz2 then rel = pitch - math.deg(atan2(gz2 - gz, 3)) end
            end
        end
        if rel >= T.wheelieAngle then
            kind = 'WHEELIE'
            bval = rangeB(rel, T.wheelieAngle - 5, tonumber(T.wheelieTop) or 70)
        elseif rel <= -T.stoppieAngle then
            kind = 'STOPPIE'
            bval = rangeB(rel, tonumber(T.stoppieBottom) or -55, -(T.stoppieAngle - 4))
        end
    end

    if kind then
        local dtg = (ground.kind == kind) and clamp(t - ground.last, 0, 0.1) or 0
        if ground.kind ~= kind then
            endGround(t, true)
            groundBegin(kind, x, y, t, dir)
        end
        ground.acc = ground.acc + dtg
        ground.last, ground.tLast, ground.x, ground.y = t, t, x, y
        if kind == 'DRIFT' then
            if ground.dir and dir ~= ground.dir then -- slid the other way: the trick carries on, with a bonus
                ground.switches = ground.switches + 1
                ground.switchT = t
                if on(C.sound.trickSting) then menu.snd.playSound('trick') end
            end
            ground.dir = dir
        end
        bal.kind, bal.b, bal.grace = kind, bval, 1
        bal.side = (kind == 'DRIFT') and dir or -1
        if not bal.on and ground.acc >= 0.25 then bal.on, bal.disp = true, bval end
        if not ground.sounding and ground.acc >= T.minTrickTime then
            ground.sounding = true
            menu.snd.playSound('grind', 1.0, true)
        end
    elseif ground.kind then
        ground.last = t
        -- a drift waits (driftGrace) for the next slide, e.g. when you switch sides; the rest end quickly
        local limit = (ground.kind == 'DRIFT') and (tonumber(T.driftGrace) or 1.5) or 0.3
        local waited = t - ground.tLast
        if ground.kind == 'DRIFT' then bal.b, bal.grace = -1.15, clamp(1 - waited / limit, 0, 1) end
        if waited > limit then endGround(t, true) end
    else
        bal.on = false
    end
end

-- ===================== flight tricks without the stunt camera =====================
local function ftNames()
    local names = {}
    for _, e in ipairs(ft.list) do names[#names + 1] = e.name end
    return names
end

-- the car was lost mid-flight: if the rider died, the tricks end in a bail
local function afAbort(t)
    if af.on and on(C.airtricks.enabled) and hasRealTrick() and isCharDead(PLAYER_PED) then
        local hadCombo = combo.n > 0
        award('crash', 0, t)
        menu.snd.playSound('boo')
        tlResult('crash', ftNames(), 0, 0, 1, 'BAIL!', hadCombo and 'COMBO LOST' or nil)
    end
    af.on = false
end

local function afAirborne(car, x, y, z, height, t)
    if af.on and t - af.t0 > 25 then af.on = false end -- safety net for a car that bounces along forever
    if not af.on then
        af.on, af.t0, af.x0, af.y0, af.peak, af.minVz = true, t, x, y, height, 0
        af.landedAt, af.grade = nil, nil
        af.startHealth = getCarHealth(car)
        rotReset()
    elseif af.landedAt then
        af.landedAt, af.grade = nil, nil -- bounced back into the air: still the same flight
    end
    af.peak = math.max(af.peak, height)
    af.minVz = math.min(af.minVz, vel.z)
    trackAir(car, x, y, z, t, t - af.t0)
end

-- the landing has settled: judge it and pay out the tricks (or bail)
local function afFinish(car, t, P)
    local touch = af.landedAt or t
    local air = touch - af.t0
    af.on = false
    local A = C.airtricks
    if not (on(A.enabled) and hasRealTrick() and af.peak >= (tonumber(A.minHeight) or 2.0)
        and air >= (tonumber(A.minAirTime) or 0.5)) then
        return -- just a hop
    end
    local dead = isCarDead(car) or getCarHealth(car) < 250 or isCharDead(PLAYER_PED) or not isCharInCar(PLAYER_PED, car)
    local lost = af.startHealth - getCarHealth(car)
    local flipped = type(isCarUpsidedown) == 'function' and isCarUpsidedown(car)
    local water = on(C.water.enabled) and type(isCarInWater) == 'function' and isCarInWater(car)
    local outcome = dead and 'crash' or (water and 'splash') or ((lost >= P.roughDamage or flipped) and 'rough' or 'clean')

    local names, base = {}, 0
    local function add(name, pts)
        names[#names + 1] = name
        base = base + (tonumber(pts) or 0)
    end
    local hadCombo = combo.n > 0
    if outcome ~= 'crash' then
        local _, _, items = describeTricks()
        for _, it in ipairs(items) do add(it.name, it.pts) end
        local B, g = C.bonus, af.grade
        if near.n > 0 then
            add((near.n > 1 and (near.n .. 'x ') or '') .. 'NEAR MISS', near.n * (tonumber(B.nearMissPoints) or 0))
        end
        if outcome == 'clean' and g then
            if g.grade == 'PERFECT' and on(B.perfectLanding) then add('PERFECT LANDING', B.perfectPoints) end
            if g.backwards and on(B.risk) then add('BACKWARDS LANDING', B.reversePoints) end
        end
        if on(B.risk) and (touch - lateTrickAt) <= (tonumber(B.lateWindow) or 0.6) then add('LATE TRICK', B.latePoints) end
    else
        names = ftNames()
    end
    local pts, n, total, mult = award(outcome, base, t)

    local label, note
    if outcome == 'crash' then
        menu.snd.playSound('boo')
        label, note = 'BAIL!', hadCombo and 'COMBO LOST' or nil
    else
        menu.snd.rewardSounds(total, n)
        local new = checkRecords({score = pts, combo = total})
        if #new > 0 then note = 'NEW PERSONAL BEST: ' .. table.concat(new, ', ') end
        local dx, dy = af.x1 - af.x0, af.y1 - af.y0
        pushHistory({kind = 'JUMP', outcome = outcome, pts = pts, air = air, dist = math.sqrt(dx * dx + dy * dy),
            height = af.peak, names = table.concat(names, ', ')})
        saveConfig()
        label = (outcome == 'clean' and 'LANDED') or (outcome == 'rough' and 'SLOPPY LANDING') or 'SPLASHDOWN'
    end
    tlResult(outcome, names, base, pts, mult, label, note)
    menu.photo.commit(pts, {names = table.concat(names, ', '), air = air, height = af.peak})
    if not hudReady() then
        showText(string.format('%s~n~~w~%s~n~~y~Score %d', outcome == 'crash' and '~r~BAIL!' or '~g~TRICKS!',
            table.concat(names, ', '), pts))
    end
end

local function afLanded(car, x, y, z, gz, hspeed, t, P)
    if not af.on then return end
    if not af.landedAt then
        af.landedAt, af.x1, af.y1 = t, x, y
        local fall = -af.minVz
        if hasRealTrick() and fall >= (tonumber(C.sound.impactMinSpeed) or 4.0)
            and t - lastImpact >= (tonumber(C.sound.impactCooldown) or 0.8) then
            lastImpact = t
            menu.snd.playSound('impact', clamp(fall / 20, 0.35, 1.0))
            af.grade = landingGrade(car, x, y, z, gz, hspeed)
            if af.grade and af.grade.grade == 'PERFECT' then
                menu.snd.playSound('perfect')
                addPopup('PERFECT LANDING', 0xFFFFD700)
            end
            if af.grade and af.grade.backwards then addPopup('BACKWARDS LANDING', 0xFF66DDFF) end
        end
    end
    if t - af.landedAt >= (tonumber(C.airtricks.settle) or 0.5) then afFinish(car, t, P) end
end

-- ===================== per-frame logic =====================
local function playerCar()
    if not isCharInAnyCar(PLAYER_PED) then return nil end
    if isCharInFlyingVehicle(PLAYER_PED) or isCharInAnyBoat(PLAYER_PED) then return nil end
    local car = storeCarCharIsInNoSave(PLAYER_PED)
    if car == nil or getDriverOfCar(car) ~= PLAYER_PED then return nil end
    return car
end

local function debugOverlay(proper, inAir, height, hspeed, gz, state)
    if not on(C.main.debug) or menu.photo.saved then return end
    printStringNow(string.format('proper %s air %s h %.1f hs %.1f vz %.1f~n~gz %s state %s style %s~n~pitch %d roll %d yaw %d combo %d',
        tostring(proper), tostring(inAir), height, hspeed, vel.z,
        gz and string.format('%.1f', gz) or 'NIL', state, tostring(usedStyle),
        math.floor(rot.pitch), math.floor(rot.roll), math.floor(rot.yaw), combo.n), 100)
end

local function updateIdle(t)
    live.on = false
    if not on(C.main.enabled) then airStart, prevPos = nil, nil; af.on = false; menu.snd.buildupUpdate(nil); endGround(t, false); return end
    local car = playerCar()
    if not car then
        airStart, prevPos, suppress = nil, nil, false
        afAbort(t)
        menu.snd.buildupUpdate(nil)
        endGround(t, false)
        return
    end

    local x, y, z = updateVelocity(car)
    local isBike = isCharOnAnyBike(PLAYER_PED)
    local P = isBike and C.bike or C.car
    local gz = groundBelow(x, y, z + 0.5)
    local height = gz and (z - gz) or 0
    local hspeed = math.sqrt(vel.x * vel.x + vel.y * vel.y)
    local inAir, proper = airborne(car, height)
    debugOverlay(proper, inAir, height, hspeed, gz, airStart and 'AIR' or 'idle')

    if not inAir then
        airStart, suppress, peak = nil, false, 0
        afLanded(car, x, y, z, gz, hspeed, t, P)   -- judges a trick flight once the landing has settled
        if not af.on then rotReset() end
        menu.snd.buildupUpdate(nil)
        updateGroundTricks(car, x, y, z, gz, hspeed, height, t)
        return
    end
    groundAirborne(t)
    afAirborne(car, x, y, z, height, t)            -- tricks are tracked on every jump, camera or not
    if suppress or t < cooldownEnd or serverCamBusy(t) or controlsLocked() then
        airStart = nil
        menu.snd.buildupUpdate(nil)
        return
    end
    if not airStart then
        airStart, takeoff, peak = t, {x = x, y = y, z = z}, height
        flightMinVz = 0
    end
    peak = math.max(peak, height)
    flightMinVz = math.min(flightMinVz, vel.z)
    menu.snd.buildupUpdate(t - airStart)
    live.on, live.air, live.height = true, t - airStart, peak
    live.dist = math.sqrt((x - takeoff.x) ^ 2 + (y - takeoff.y) ^ 2)

    local airTime = t - airStart
    local bigDrop  = airTime >= P.minAirTime  and height >= P.minHeight
    local longJump = airTime >= P.longAirTime and height >= P.longHeight
    if (bigDrop or longJump) and hspeed >= P.minSpeed then
        trackedCar = car
        startHealth = getCarHealth(car)
        active, camStart, landedAt, crashAt, splashAt = true, t, nil, nil, nil
        af.on = false -- the stunt now owns this flight (and its tricks)
        lastPos = {x = x, y = y}
        stunt = {airStart = airStart, takeoff = takeoff, peak = peak, profile = P}
        startCamera(car, x, y, z, height)
    end
end

local function updateActive(t)
    local car = trackedCar
    if not car or not doesVehicleExist(car) then stopCamera(false); return end
    if serverCamBusy(t) then stopCamera(false); return end

    local x, y, z = updateVelocity(car)
    lastPos.x, lastPos.y = x, y
    local gz = groundBelow(x, y, z + 0.5)
    local height = gz and (z - gz) or 0
    local hspeed = math.sqrt(vel.x * vel.x + vel.y * vel.y)
    local inAir, proper = airborne(car, height)
    stunt.peak = math.max(stunt.peak, height)
    debugOverlay(proper, inAir, height, hspeed, gz, 'CAM')

    if inAir and not landedAt then
        flightMinVz = math.min(flightMinVz, vel.z)
        trackAir(car, x, y, z, t, t - (stunt.airStart or camStart))
    end
    menu.snd.buildupUpdate((inAir and not landedAt and not crashAt and not splashAt) and (t - (stunt.airStart or camStart)) or nil)
    live.on = inAir and not landedAt and not crashAt and not splashAt
    if live.on then
        live.air, live.height = t - (stunt.airStart or camStart), stunt.peak
        live.dist = math.sqrt((x - stunt.takeoff.x) ^ 2 + (y - stunt.takeoff.y) ^ 2)
    end
    updateCamera(car, x, y, z, t, height, inAir)

    -- hand the view back on the first touch of ground or water (the stunt is still tracked and scored)
    if camShown and ((not inAir and height < 1.5) or isCarInWater(car)) then giveUpCamera() end

    local playerDead = isCharDead(PLAYER_PED)
    local inCar = isCharInCar(PLAYER_PED, car)
    local carDead = isCarDead(car) or getCarHealth(car) < 250

    if carDead or playerDead or not inCar then
        if not crashAt then
            menu.snd.buildupUpdate(nil)
            if on(C.sound.instantBoo) then menu.snd.playSound('boo'); stunt.booed = true end
        end
        crashAt = crashAt or t
        if t - crashAt >= C.landing.crashHold then finishStunt('crash', t, playerDead) end
        return
    end

    if isCarInWater(car) then
        if not on(C.water.enabled) then suppress = true; stopCamera(true); return end
        -- landing in water: a splashdown ends the stunt (scored, but worth less than a clean landing)
        if not splashAt then
            splashAt = t
            menu.snd.buildupUpdate(nil)
            local fall = -flightMinVz
            if fall >= 3 then
                doShake(fall * 0.6)
            end
            addPopup('SPLASHDOWN', 0xFF40D0FF)
            flightMinVz = 0
        end
        if t - splashAt >= (tonumber(C.water.splashHold) or 1.6) then finishStunt('splash', t, false) end
        return
    end

    if (t - camStart) > C.camera.maxCamTime + ((stunt.mode == 'vi') and 4 or 0) then
        suppress = true
        stopCamera(true)
        return
    end

    if not inAir and height < 1.5 then
        if not landedAt then
            landedAt = t
            -- only a real landing counts: enough downward speed, and not right after the last one
            -- (a rolling car flickers between airborne and grounded, which used to retrigger this)
            if -flightMinVz >= (tonumber(C.sound.impactMinSpeed) or 4.0)
                and t - lastImpact >= (tonumber(C.sound.impactCooldown) or 0.8) then
                lastImpact = t
                doShake(-flightMinVz)
                menu.snd.playSound('impact', clamp(-flightMinVz / 20, 0.35, 1.0))
                if not stunt.landing then -- grade the first real touchdown of this stunt
                    local L = landingGrade(car, x, y, z, gz, hspeed)
                    if L then
                        stunt.landing = L
                        addPopup(L.grade .. ' LANDING', L.grade == 'PERFECT' and 0xFFFFD700
                            or (L.grade == 'GOOD' and 0xFF66FF66 or 0xFFFF6644))
                        if L.backwards then addPopup('BACKWARDS LANDING', 0xFF66DDFF) end
                        if L.grade == 'PERFECT' then menu.snd.playSound('perfect') end
                    end
                end
            end
            flightMinVz = 0
        end
        local lost = startHealth - getCarHealth(car)
        local flipped = type(isCarUpsidedown) == 'function' and isCarUpsidedown(car)
        local rough = lost >= stunt.profile.roughDamage or flipped
        local hold = rough and C.landing.roughHold or C.landing.cleanHold
        if t - landedAt >= hold then finishStunt(rough and 'rough' or 'clean', t, false) end
    else
        landedAt = nil
    end
end

-- the mouse wheel scrolls the page the cursor is over
function onWindowMessage(m, wparam, lparam)
    if m == 0x020A and not menu.open and menu.vi.scale < 1 then -- wheel during slow motion changes its speed
        local hi = math.floor((tonumber(wparam) or 0) / 65536) % 65536
        C.camera.viSpeed = clamp((tonumber(C.camera.viSpeed) or 0.35) + (hi < 32768 and 0.05 or -0.05), 0.15, 1.0)
    end
    if m == 0x020A and menu.open then
        local hi = math.floor((tonumber(wparam) or 0) / 65536) % 65536
        if hi >= 32768 then hi = hi - 65536 end
        menu.wheel = menu.wheel + (hi > 0 and 1 or (hi < 0 and -1 or 0))
    end
end

-- ===================== entry points =====================
function main()
    while not isPlayerPlaying(PLAYER_HANDLE) do wait(100) end
    math.randomseed(os.time())

    if not inicfg then msg('inicfg not found - using built-in defaults (no ini file, no saved records).') end
    if not sampev then msg('samp.events not found - server camera/spectate detection is off.') end
    if not ffi then msg('ffi not available - flips, rolls, spins and wheelies are disabled.') end

    if type(sampRegisterChatCommand) == 'function' then
        sampRegisterChatCommand('stuntcam', function(arg)
            local cmd, rest = (arg or ''):lower():match('^(%S*)%s*(.-)$')
            if cmd == 'debug' then
                C.main.debug = not on(C.main.debug)
                saveConfig()
                msg('debug ' .. (C.main.debug and 'on' or 'off'))
            elseif cmd == 'menu' or cmd == 'gui' or cmd == 'settings' then
                menu.toggle()
            elseif cmd == 'reload' then
                loadConfig()
                menu.snd.releaseSounds()
                createFonts()
                menu.pages = nil
                msg('config reloaded')
            elseif cmd == 'sound' then
                if rest == 'spectate' then
                    C.sound.muteSpectating = not on(C.sound.muteSpectating)
                    msg('mute while spectating ' .. (on(C.sound.muteSpectating) and 'on' or 'off'))
                elseif rest == 'chat' then
                    C.sound.muteChat = not on(C.sound.muteChat)
                    msg('mute while chat is open ' .. (on(C.sound.muteChat) and 'on' or 'off'))
                else
                    C.sound.enabled = not on(C.sound.enabled)
                    if not on(C.sound.enabled) then menu.snd.stopSound('grind'); menu.snd.buildupUpdate(nil) end
                    msg('sound ' .. (on(C.sound.enabled) and 'on' or 'off'))
                end
                saveConfig()
            elseif cmd == 'hud' then
                local what, val = rest:match('^(%a*)%s*(.-)$')
                local num = tonumber(val)
                if what == 'bg' and num then
                    C.hud.bgAlpha = clamp(num, 0, 1)
                    msg('HUD background: ' .. C.hud.bgAlpha)
                elseif what == 'opacity' and num then
                    C.hud.opacity = clamp(num, 0.1, 1)
                    msg('HUD opacity: ' .. C.hud.opacity)
                elseif what == 'scale' and num then
                    C.hud.scale = clamp(num, 0.5, 2)
                    createFonts()
                    msg('HUD scale: ' .. C.hud.scale)
                elseif what == 'accent' then
                    C.hud.accent = not on(C.hud.accent)
                    msg('HUD accent lines ' .. (on(C.hud.accent) and 'on' or 'off'))
                elseif what == 'card' then
                    C.hud.scorecard = not on(C.hud.scorecard)
                    msg('result card ' .. (on(C.hud.scorecard) and 'on' or 'off'))
                elseif what == 'balance' then
                    C.hud.balance = not on(C.hud.balance)
                    msg('balance meter ' .. (on(C.hud.balance) and 'on' or 'off'))
                elseif what == '' then
                    uiBroken = false
                    C.hud.enabled = not on(C.hud.enabled)
                    msg('HUD ' .. (on(C.hud.enabled) and 'on' or 'off'))
                else
                    msg('usage: /stuntcam hud | hud bg <0-1> | hud opacity <0.1-1> | hud scale <0.5-2> | hud accent | hud card | hud balance')
                end
                saveConfig()
            elseif cmd == 'memory' then
                menu.photo.memory()
            elseif cmd == 'photo' then
                local folder = (arg or ''):match('^%S+%s+[Ff][Oo][Ll][Dd][Ee][Rr]%s+(.+)$') -- keeps upper case
                if folder then
                    msg(menu.photo.setFolder(folder) and ('photo folder: ' .. menu.photo.dir()) or 'that folder cannot be used')
                elseif rest == 'reset' then
                    menu.photo.resetRanking()
                    msg('photo best reset (files are kept)')
                elseif rest == '' then
                    C.photo.enabled = not on(C.photo.enabled)
                    msg('stunt photos ' .. (on(C.photo.enabled) and 'on' or 'off'))
                else
                    msg(string.format('best photo: %s (%d pts) - usage: /stuntcam photo | photo reset | photo folder <path>',
                        tostring(C.photo.file), math.floor(tonumber(C.photo.best) or 0)))
                    msg('folder: ' .. menu.photo.dir())
                end
                saveConfig()
            elseif cmd == 'tricks' then
                C.airtricks.enabled = not on(C.airtricks.enabled)
                if not on(C.airtricks.enabled) then af.on = false end
                saveConfig()
                msg('flight tricks ' .. (on(C.airtricks.enabled) and 'on' or 'off'))
            elseif cmd == 'stats' then
                local s = C.stats
                msg(string.format('stunts %d, wipeouts %d, total air %.1fs, total distance %dm, wheelie/grind time %.1fs',
                    math.floor(tonumber(s.stunts) or 0), math.floor(tonumber(s.wipeouts) or 0),
                    tonumber(s.air) or 0, math.floor(tonumber(s.dist) or 0), tonumber(s.groundTime) or 0))
            elseif cmd == 'resetstats' then
                C.stats = deepcopy(defaults.stats)
                saveConfig()
                msg('stats reset')
            elseif cmd == 'help' then
                msg('/stuntcam - turn the script on/off')
                msg('/stuntcam menu - the settings menu (hotkey: see the menu, INSERT by default) | /stuntmenu does the same')
                msg('/stuntcam help - this list')
                msg('/stuntcam style [bike|car] <auto|low|side|high|follow|sky> - camera style (follow = chase camera; bike/car only apply while the global style is auto)')
                msg('/stuntcam sound - sound on/off | sound spectate | sound chat - toggle muting while spectating / typing')
                msg('/stuntcam hud - HUD on/off | hud bg|opacity|scale <n> | hud accent | hud card | hud balance')
                msg('/stuntcam photo - stunt photos on/off | photo info | photo reset | photo folder <path> | P keeps the last stunt photo')
                msg('/stuntcam tricks - flight tricks (flips, rolls, spins ...) on/off')
                msg('/stuntcam best - personal records | resetbest - clear them')
                msg('/stuntcam stats - lifetime stats | resetstats - clear them')
                msg('/stuntcam last - your last 5 stunts')
                msg('/stuntcam spot - best jump from where you stand | resetspots - clear spot records')
                msg('/stuntcam reload - reload the ini and sounds | debug - debug overlay')
            elseif cmd == 'best' then
                local R = C.records
                msg(string.format('records - air %.1fs, height %dm, dist %dm, wheelie %.1fs',
                    tonumber(R.air) or 0, math.floor(tonumber(R.height) or 0),
                    math.floor(tonumber(R.dist) or 0), tonumber(R.wheelie) or 0))
                msg(string.format('best stunt score %d, best combo total %d',
                    math.floor(tonumber(R.score) or 0), math.floor(tonumber(R.combo) or 0)))
                msg(string.format('best wheelie distance %dm, best grind %.1fs, best drift %.1fs',
                    math.floor(tonumber(R.wheelieDist) or 0), tonumber(R.grind) or 0, tonumber(R.drift) or 0))
            elseif cmd == 'last' then
                if #history == 0 then msg('no stunts yet this session') end
                for i = #history, 1, -1 do
                    local e = history[i]
                    if e.dur then
                        msg(string.format('%s - %d pts, %.1fs, %dm', e.kind, e.pts, e.dur, math.floor(e.dist + 0.5)))
                    else
                        msg(string.format('JUMP (%s) - %d pts, air %.1fs, %dm long, %dm high%s', e.outcome, e.pts, e.air,
                            math.floor(e.dist + 0.5), math.floor(e.height + 0.5),
                            e.names ~= '' and (' - ' .. e.names) or ''))
                    end
                end
            elseif cmd == 'spot' then
                local px, py = getCharCoordinates(PLAYER_PED)
                local count = 0
                for _ in pairs(C.spots or {}) do count = count + 1 end
                local best = tonumber((C.spots or {})[spotKey(px, py)]) or 0
                if best > 0 then
                    msg(string.format('best stunt from this spot: %d pts (%d spots saved)', math.floor(best), count))
                else
                    msg(string.format('no jump recorded from this spot yet (%d spots saved)', count))
                end
            elseif cmd == 'resetspots' then
                C.spots = {}
                saveConfig()
                msg('spot records reset')
            elseif cmd == 'resetbest' then
                C.records = deepcopy(defaults.records)
                saveConfig()
                msg('records reset')
            elseif cmd == 'style' then
                local who, which = rest:match('^(%a+)%s+(%a+)$')
                if (who == 'bike' or who == 'car') and (which == 'auto' or styleOk(which)) then
                    C.camera[who == 'bike' and 'styleBike' or 'styleCar'] = which
                    saveConfig()
                    msg(who .. ' camera style: ' .. which)
                elseif rest == 'auto' or styleOk(rest) then
                    C.camera.style = rest
                    saveConfig()
                    msg('camera style: ' .. rest)
                else
                    msg('usage: /stuntcam style [bike|car] auto|low|side|high|follow|sky')
                end
            else
                C.main.enabled = not on(C.main.enabled)
                if not C.main.enabled and active then stopCamera(false) end
                saveConfig()
                msg(C.main.enabled and 'enabled' or 'disabled')
            end
        end)
    end

    if type(sampRegisterChatCommand) == 'function' then
        sampRegisterChatCommand('stuntmenu', function() menu.toggle() end)
    end

    createFonts()

    while true do
        wait(0)
        local t = now()
        if active then updateActive(t) else updateIdle(t) end
        menu.vi.update(os.clock() - (menu.vi.frame or os.clock()))
        menu.vi.frame = os.clock()
        menu.water.watch(t)
        menu.photo.tick(t)
        drawBars(t)
        local hidden = menu.photo.clean() -- keep the HUD out of the picture
        if not uiBroken and not hidden then
            local ok, err = pcall(menu.hud.draw, t)
            if not ok then
                uiBroken = true
                msg('HUD error - HUD switched off for this session (/stuntcam hud to retry): ' .. tostring(err))
            end
        end
        if not hidden then pcall(menu.photo.draw, t) end
        local mok, merr = pcall(menu.frame, t) -- drawn last, on top of the HUD; an error only closes the menu
        if not mok then menu.crash(merr) end
        menu.snd.soundTick(t)
    end
end

function onScriptTerminate(s, quitGame)
    if s == thisScript() then
        if active and camShown then restoreCameraJumpcut() end
        if menu.vi.scale < 1 then pcall(menu.vi.setSpeed, 1.0) end
        if menu.vi.lens then pcall(cameraSetLerpFov, 70.0, 70.0, 100, true) end
        if menu.open then menu.setCursor(false) end
        menu.snd.releaseSounds()
        menu.photo.freeTexture()
        menu.photo.freeThumbs()
        menu.photo.setHidden(false)
        if menu.hud then menu.hud.freeFonts() end
        if type(renderReleaseFont) == 'function' then -- or every script reload leaves three fonts behind
            for _, f in ipairs({hudFont or false, hudFontMid or false, hudFontBig or false}) do
                if f then pcall(renderReleaseFont, f) end
            end
            hudFont, hudFontMid, hudFontBig, hudFontTitle = nil, nil, nil, nil
        end
        if menu.photo.fov then pcall(cameraSetLerpFov, menu.photo.fov.normal, menu.photo.fov.normal, 100, true) end
    end
end

-- ===================== modules: lib/stuntcam/*.lua =====================
-- The modules see the locals of this file through these accessors (so a value that is reassigned stays current).
menu.snd = {}
do
    local mainEnv = getfenv(1)
    local get, set = {}, {}
    get.C, set.C = function() return C end, function(v) C = v end
    get.CYAN, set.CYAN = function() return CYAN end, function(v) CYAN = v end
    get.GOLD, set.GOLD = function() return GOLD end, function(v) GOLD = v end
    get.GRAY, set.GRAY = function() return GRAY end, function(v) GRAY = v end
    get.GREEN, set.GREEN = function() return GREEN end, function(v) GREEN = v end
    get.ORANGE, set.ORANGE = function() return ORANGE end, function(v) ORANGE = v end
    get.RED, set.RED = function() return RED end, function(v) RED = v end
    get.WHITE, set.WHITE = function() return WHITE end, function(v) WHITE = v end
    get.YELLOW, set.YELLOW = function() return YELLOW end, function(v) YELLOW = v end
    get.active, set.active = function() return active end, function(v) active = v end
    get.af, set.af = function() return af end, function(v) af = v end
    get.camStart, set.camStart = function() return camStart end, function(v) camStart = v end
    get.clamp, set.clamp = function() return clamp end, function(v) clamp = v end
    get.crashAt, set.crashAt = function() return crashAt end, function(v) crashAt = v end
    get.createFonts, set.createFonts = function() return createFonts end, function(v) createFonts = v end
    get.deepcopy, set.deepcopy = function() return deepcopy end, function(v) deepcopy = v end
    get.defaults, set.defaults = function() return defaults end, function(v) defaults = v end
    get.ffi, set.ffi = function() return ffi end, function(v) ffi = v end
    get.fmt, set.fmt = function() return fmt end, function(v) fmt = v end
    get.hasRealTrick, set.hasRealTrick = function() return hasRealTrick end, function(v) hasRealTrick = v end
    get.hudFont, set.hudFont = function() return hudFont end, function(v) hudFont = v end
    get.hudFontBig, set.hudFontBig = function() return hudFontBig end, function(v) hudFontBig = v end
    get.hudFontMid, set.hudFontMid = function() return hudFontMid end, function(v) hudFontMid = v end
    get.landedAt, set.landedAt = function() return landedAt end, function(v) landedAt = v end
    get.loadConfig, set.loadConfig = function() return loadConfig end, function(v) loadConfig = v end
    get.menu, set.menu = function() return menu end, function(v) menu = v end
    get.msg, set.msg = function() return msg end, function(v) msg = v end
    get.now, set.now = function() return now end, function(v) now = v end
    get.on, set.on = function() return on end, function(v) on = v end
    get.saveConfig, set.saveConfig = function() return saveConfig end, function(v) saveConfig = v end
    get.soundMuted, set.soundMuted = function() return soundMuted end, function(v) soundMuted = v end
    get.splashAt, set.splashAt = function() return splashAt end, function(v) splashAt = v end
    get.stopCamera, set.stopCamera = function() return stopCamera end, function(v) stopCamera = v end
    get.stunt, set.stunt = function() return stunt end, function(v) stunt = v end
    get.textH, set.textH = function() return textH end, function(v) textH = v end
    get.textW, set.textW = function() return textW end, function(v) textW = v end
    get.trackedCar, set.trackedCar = function() return trackedCar end, function(v) trackedCar = v end
    get.ui, set.ui = function() return ui end, function(v) ui = v end
    get.uiBroken, set.uiBroken = function() return uiBroken end, function(v) uiBroken = v end
    get.vel, set.vel = function() return vel end, function(v) vel = v end
    get.bal, set.bal = function() return bal end, function(v) bal = v end
    get.banners, set.banners = function() return banners end, function(v) banners = v end
    get.card, set.card = function() return card end, function(v) card = v end
    get.combo, set.combo = function() return combo end, function(v) combo = v end
    get.drawText, set.drawText = function() return drawText end, function(v) drawText = v end
    get.ft, set.ft = function() return ft end, function(v) ft = v end
    get.ftTotal, set.ftTotal = function() return ftTotal end, function(v) ftTotal = v end
    get.ground, set.ground = function() return ground end, function(v) ground = v end
    get.live, set.live = function() return live end, function(v) live = v end
    get.multStr, set.multStr = function() return multStr end, function(v) multStr = v end
    get.near, set.near = function() return near end, function(v) near = v end
    get.nextMult, set.nextMult = function() return nextMult end, function(v) nextMult = v end
    get.session, set.session = function() return session end, function(v) session = v end
    get.tl, set.tl = function() return tl end, function(v) tl = v end
    local shared = setmetatable({}, {
        __index = function(_, k)
            local g = get[k]
            if g then return g() end
            local v = menu.snd[k]
            if v ~= nil then return v end
            return mainEnv[k]
        end,
        __newindex = function(_, k, v)
            if set[k] then set[k](v) else mainEnv[k] = v end
        end,
    })
    for _, name in ipairs({'sound', 'hud', 'photo', 'menu'}) do
        local path = getWorkingDirectory() .. '\\lib\\stuntcam\\' .. name .. '.lua'
        local chunk, err = loadfile(path)
        if not chunk then error('StuntCam: cannot load ' .. path .. ' - ' .. tostring(err)) end
        setfenv(chunk, shared)
        chunk(menu.snd)
    end
end
