local exports = ...

-- ===================== sound effects =====================
-- Put whoosh.mp3, impact.mp3, grind.mp3, combo.mp3, boo.mp3 and buildup.mp3 in moonloader/resource/stuntcam/
-- (or directly in moonloader/resource/). trick.mp3 is optional; without it mid-air tricks are silent.
-- tier1.mp3 / tier2.mp3 / tier3.mp3 are optional sounds played when your COMBO TOTAL reaches a tier.
-- perfect.mp3 is optional (perfect landing); without it trick.mp3 is used, and without that it is silent.
-- combo_up1.mp3 ... combo_up6.mp3 are optional pitched-up copies of combo.mp3 for bigger combos.
local SOUND_FILES = {
    whoosh = 'whoosh.mp3',  -- camera cut-in
    impact = 'impact.mp3',  -- landing
    grind  = 'grind.mp3',   -- wheelie / stoppie
    combo  = 'combo.mp3',   -- chained stunt
    boo    = 'boo.mp3',     -- wipeout
    buildup = 'buildup.mp3', -- airtime whistle, fades in the longer you stay airborne
    trick  = 'trick.mp3',   -- flip / roll / spin completed (optional)
    tier1  = 'tier1.mp3',   -- stunt score reached tier 1 (optional)
    tier2  = 'tier2.mp3',   -- stunt score reached tier 2 (optional)
    tier3  = 'tier3.mp3',   -- stunt score reached tier 3 (optional)
    perfect = 'perfect.mp3', -- perfect landing (optional)
    splash = 'splash.mp3',   -- landing in water (optional; falls back to a quieter impact.mp3)
    snap = 'snap.mp3',       -- camera shutter for a new best stunt photo (optional)
}
local OPTIONAL = {trick = true, tier1 = true, tier2 = true, tier3 = true, perfect = true, splash = true, snap = true}
local FALLBACK = {perfect = 'trick', splash = 'impact'} -- perfect.mp3 missing -> trick.mp3; trick.mp3 missing -> silence
-- pre-pitched copies of combo.mp3 (MoonLoader has no live pitch control): combo_up1.mp3 ... combo_up6.mp3
local COMBO_STEPS = 6
for i = 1, COMBO_STEPS do
    SOUND_FILES['comboup' .. i] = 'combo_up' .. i .. '.mp3'
    OPTIONAL['comboup' .. i] = true
end
local buildup = {on = false}
local sounds = {}

local function getSound(name)
    local s = sounds[name]
    if s ~= nil then return s or nil end
    local h, tried = nil, nil
    if type(loadAudioStream) == 'function' and type(getWorkingDirectory) == 'function' then
        -- configured folder first, then the plain resource folder
        for _, dir in ipairs({tostring(C.sound.folder), 'resource'}) do
            local path = getWorkingDirectory() .. '\\' .. dir .. '\\' .. SOUND_FILES[name]
            tried = tried or path
            if doesFileExist(path) then
                local ok, res = pcall(loadAudioStream, path)
                if ok and res then h = res; break end
            end
        end
    end
    if not h and not OPTIONAL[name] then msg('sound file not found: ' .. tostring(tried or SOUND_FILES[name])) end
    sounds[name] = h or false
    return h
end


-- loudness of one sound from the SOUND page of the menu (the pitched combo copies share the combo's)
function menu.gain(name)
    local v = C.soundvol
    if type(v) ~= 'table' then return 1.0 end
    return tonumber(v[name:find('^comboup') and 'combo' or name]) or 1.0
end

local function playSound(name, vol, loop)
    if not on(C.sound.enabled) or soundMuted() then return end
    local h = getSound(name)
    local fb = name
    for _ = 1, 2 do -- optional sounds fall back (perfect -> trick -> combo), a bit quieter each step
        if h then break end
        fb = FALLBACK[fb]
        if not fb then break end
        h, vol = getSound(fb), (vol or 1.0) * 0.6
    end
    if not h then return end
    pcall(function()
        setAudioStreamState(h, 0) -- stop, so it restarts from the beginning
        setAudioStreamVolume(h, clamp((vol or 1.0) * menu.gain(name) * (tonumber(C.sound.volume) or 1.0), 0.0, 4.0))
        if loop and type(setAudioStreamLooped) == 'function' then setAudioStreamLooped(h, true) end
        setAudioStreamState(h, 1)
    end)
end

local function stopSound(name)
    local h = sounds[name]
    if h then pcall(setAudioStreamState, h, 0) end
end

local function setSoundVolume(name, vol)
    local h = sounds[name]
    if h then pcall(setAudioStreamVolume, h, clamp(vol * menu.gain(name) * (tonumber(C.sound.volume) or 1.0), 0.0, 4.0)) end
end

-- Tiers follow the COMBO TOTAL, not a single stunt. A wipeout resets the combo, and with it the tier.
local pending = {} -- sounds waiting to play: {name = ..., at = ...}
exports.lastTier = 0 -- highest tier already reached in the current combo

local function tierOf(score)
    for i = 3, 1, -1 do
        local th = tonumber(C.sound['tier' .. i .. 'Score'])
        if th and score >= th then return i end
    end
    return 0
end

-- the highest tier sound that the combo total reaches and that has a file (nil = none). Does not play it.
local function tierPick(total)
    local tier = tierOf(total)
    if tier == 0 then return nil end
    if on(C.sound.tierOnlyOnRise) and tier <= exports.lastTier then return nil end
    exports.lastTier = math.max(exports.lastTier, tier)
    for i = tier, 1, -1 do
        if getSound('tier' .. i) then return 'tier' .. i end
    end
    return nil
end

-- length of a loaded sound in seconds (assumes 2 s if MoonLoader can't tell)
local function soundLength(name)
    local h = sounds[name]
    if h and type(getAudioStreamLength) == 'function' then
        local ok, len = pcall(getAudioStreamLength, h)
        if ok and tonumber(len) then return tonumber(len) end
    end
    return 2.0
end

-- combo sound that rises in pitch with the combo count: x2 = combo.mp3, x3 = combo_up1, ... x8+ = combo_up6
local function playCombo(n)
    if on(C.sound.comboPitch) then
        for i = clamp(n - 2, 0, COMBO_STEPS), 1, -1 do
            if getSound('comboup' .. i) then playSound('comboup' .. i); return end
        end
    end
    playSound('combo')
end

-- plays the combo sound (n = combo count, 0/1 = none) and the tier sound (nil = none) as a pair.
-- sound.comboOffset decides the order: negative = the combo sound first and the tier sound that many seconds later,
-- positive = the tier sound first, 0 = both at once.
function menu.pair(tierName, n)
    local hasCombo = n > 1
    if not tierName then
        if hasCombo then playCombo(n) end
        return
    end
    if not hasCombo then playSound(tierName); return end
    local off = clamp(tonumber(C.sound.comboOffset) or -0.35, -3, 3)
    if off < 0 then
        playCombo(n)
        pending[#pending + 1] = {name = tierName, at = now() - off}
    elseif off > 0 then
        playSound(tierName)
        pending[#pending + 1] = {combo = n, at = now() + off}
    else
        playCombo(n)
        playSound(tierName)
    end
end

-- end-of-stunt reward sounds
local function rewardSounds(total, n)
    local tierName = tierPick(total)
    menu.pair(tierName, n)
    return tierName ~= nil or n > 1 -- true if a tier or combo sound was played / queued
end

-- plays queued sounds once their time comes (called every frame)
local function soundTick(t)
    for i = #pending, 1, -1 do
        if t >= pending[i].at then
            local e = table.remove(pending, i)
            if e.combo then playCombo(e.combo) else playSound(e.name) end
        end
    end
end

-- airTime = seconds airborne, or nil to stop the whistle
local function buildupUpdate(airTime)
    local S = C.sound
    local start = tonumber(S.buildupStart) or 0.6
    if not airTime or airTime < start or not on(S.enabled) or soundMuted() then
        if buildup.on then stopSound('buildup'); buildup.on = false end
        return
    end
    local vol = 0.1 + 0.9 * clamp((airTime - start) / math.max(tonumber(S.buildupRamp) or 2.5, 0.1), 0, 1)
    if not buildup.on then
        buildup.on = true
        playSound('buildup', vol, true)
    else
        setSoundVolume('buildup', vol)
    end
end

local function releaseSounds()
    for _, h in pairs(sounds) do
        if h then pcall(releaseAudioStream, h) end
    end
    sounds = {}
    buildup.on = false
end

exports.FALLBACK = FALLBACK
exports.SOUND_FILES = SOUND_FILES
exports.buildupUpdate = buildupUpdate
exports.getSound = getSound
exports.playCombo = playCombo
exports.playSound = playSound
exports.releaseSounds = releaseSounds
exports.rewardSounds = rewardSounds
exports.soundTick = soundTick
exports.stopSound = stopSound
exports.tierOf = tierOf
