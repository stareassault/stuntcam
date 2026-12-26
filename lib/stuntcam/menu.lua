-- ===================== settings menu =====================
-- A hand-drawn settings window (no mimgui needed). Open it with the hotkey (menu.key, default INSERT) or /stuntcam menu.
-- Left click changes things and drags sliders, right click a label to reset that setting, the mouse wheel scrolls.
-- It only changes StuntCam's own settings: visual and audio, nothing is sent to the server.
menu.open, menu.tab, menu.scroll = false, 1, {}
menu.mx, menu.my, menu.down, menu.rdown, menu.click, menu.rclick = 0, 0, false, false, false, false
menu.drag, menu.hold, menu.bind = nil, nil, false
menu.wheel, menu.dirty, menu.fontDirty, menu.needFonts = 0, false, false, false
menu.toast, menu.toastT, menu.confirmAt = '', -1e9, -1e9
menu.shown, menu.pages, menu.rects = {}, nil, {rows = {}, tabs = {}, win = nil}
menu.broken, menu.good = false, nil

menu.vkNames = {[0x2D] = 'INSERT', [0x2E] = 'DELETE', [0x24] = 'HOME', [0x23] = 'END', [0x21] = 'PAGE UP',
    [0x22] = 'PAGE DOWN', [0x13] = 'PAUSE', [0x91] = 'SCROLL LOCK', [0x14] = 'CAPS LOCK', [0x09] = 'TAB', [0xC0] = '~'}

function menu.keyName(vk)
    vk = tonumber(vk) or 0
    if menu.vkNames[vk] then return menu.vkNames[vk] end
    if vk >= 0x70 and vk <= 0x7B then return 'F' .. (vk - 0x6F) end
    if (vk >= 0x30 and vk <= 0x39) or (vk >= 0x41 and vk <= 0x5A) then return string.char(vk) end
    if vk >= 0x60 and vk <= 0x69 then return 'NUM ' .. (vk - 0x60) end
    return string.format('KEY 0x%02X', vk)
end

-- ---------- drawing helpers (own alpha, so a faint HUD opacity never hides the menu) ----------
function menu.col(a, rgb) return math.floor(clamp(a, 0, 1) * 255 + 0.5) * 16777216 + (rgb % 16777216) end
function menu.box(x, y, w, h, rgb, a) renderDrawBox(x, y, w, h, menu.col(a, rgb)) end
function menu.text(font, s, x, y, rgb, a, align)
    s = tostring(s)
    if align == 'c' then x = x - textW(font, s) / 2 elseif align == 'r' then x = x - textW(font, s) end
    renderFontDrawText(font, s, x, y, menu.col(a or 1, rgb))
end
function menu.say(text) menu.toast, menu.toastT = text, now() end
function menu.inside(x, y, w, h) return menu.mx >= x and menu.mx <= x + w and menu.my >= y and menu.my <= y + h end

-- ---------- reading / writing settings by path ("sound.volume") ----------
function menu.split(path) return path:match('^(%w+)%.(%w+)$') end
function menu.getv(path) local s, k = menu.split(path); return C[s] and C[s][k] end
function menu.def(path) local s, k = menu.split(path); return defaults[s] and defaults[s][k] end

-- everything that has to happen when a setting changes
function menu.changed(path)
    menu.dirty = true
    local s, k = menu.split(path)
    if s == 'hud' and (k == 'font' or k == 'titleFont' or k == 'size' or k == 'scale') then
        menu.fontDirty = true -- fonts are rebuilt once the mouse is released (and never in the middle of drawing)
    elseif s == 'hud' and (k == 'theme' or k == 'accentColor') then
        menu.applyTheme()
    elseif s == 'hud' and k == 'enabled' then
        uiBroken = false
    elseif s == 'sound' and k == 'enabled' and not on(C.sound.enabled) then
        stopSound('grind'); buildupUpdate(nil)
    elseif s == 'main' and k == 'enabled' and not on(C.main.enabled) and active then
        stopCamera(false)
    elseif s == 'airtricks' and k == 'enabled' and not on(C.airtricks.enabled) then
        af.on = false
    end
end

function menu.setv(path, v)
    local s, k = menu.split(path)
    if not C[s] then C[s] = {} end
    C[s][k] = v
    menu.changed(path)
end

function menu.reset(it)
    local d = menu.def(it.path)
    if d == nil then return end
    menu.setv(it.path, d)
    menu.say('Reset: ' .. it.label)
end

function menu.round(v) return tonumber(string.format('%.6f', v)) end

-- sets a number from a slider position or a +/- step, inside the item's limits
function menu.setNum(it, v)
    if it.lo then v = math.max(it.lo, v) end
    if it.hi then v = math.min(it.hi, v) end
    menu.setv(it.path, menu.round(v))
end

-- ---------- the settings pages ----------
function menu.fontOptions(cur)
    local list, seen = {}, {}
    for _, f in ipairs(menu.fonts) do list[#list + 1] = f; seen[f] = true end
    cur = tostring(cur or '')
    if cur ~= '' and not seen[cur] then table.insert(list, 1, cur) end
    return list
end

function menu.autoStep(v)
    local a = math.abs(v)
    if v == math.floor(v) then
        if a < 20 then return 1 elseif a < 200 then return 5 elseif a < 2000 then return 25 end
        return 100
    end
    if a < 1 then return 0.05 elseif a < 10 then return 0.1 elseif a < 50 then return 0.5 end
    return 1
end

function menu.build()
    menu.shown = {}
    local function mark(p) menu.shown[p] = true; return p end
    local function sec(text) return {t = 'sec', text = text} end
    local function tog(label, p) return {t = 'tog', label = label, path = mark(p)} end
    local function sld(label, p, lo, hi, step, f) return {t = 'sld', label = label, path = mark(p), lo = lo, hi = hi, step = step, fmt = f} end
    local function stp(label, p, step, lo, hi) return {t = 'stp', label = label, path = mark(p), step = step, lo = lo, hi = hi} end
    local function cho(label, p, opts) return {t = 'cho', label = label, path = mark(p), opts = opts} end
    local function btn(label, text, fn) return {t = 'btn', label = label, text = text, fn = fn} end
    local function snd(label, name) return {t = 'snd', label = label, path = mark('soundvol.' .. name), name = name, lo = 0, hi = 3, step = 0.05} end
    local styles = {'auto', 'low', 'side', 'high', 'follow', 'sky'}
    local themeNames, accentNames = {}, {}
    for _, th in ipairs(menu.themes) do themeNames[#themeNames + 1] = th.name end
    for _, a in ipairs(menu.accents) do accentNames[#accentNames + 1] = a.name end

    local general = {
        sec('StuntCam'),
        tog('StuntCam enabled', 'main.enabled'),
        tog('Stay quiet when the server has the camera', 'main.respectServer'),
        tog('Scoring', 'scoring.enabled'),
        tog('Flight tricks (no stunt camera needed)', 'airtricks.enabled'),
        tog('Flips, rolls and spins', 'tricks.enabled'),
        tog('Bike wheelies and stoppies', 'tricks.wheelies'),
        tog('Car grinds (two wheels)', 'tricks.grind'),
        tog('Car drifts', 'tricks.drift'),
        tog('Landing in water = splashdown', 'water.enabled'),
        sec('Stunt photo'),
        tog('Auto-save your best stunts', 'photo.enabled'),
        sld('How many top stunts to save', 'photo.topCount', 1, 20, 1, '%d'),
        tog('Caption on saved photos', 'photo.caption'),
        {t = 'key', label = 'Keep last stunt photo key', path = mark('photo.key')},
        tog('Camera flash', 'photo.flash'),
        tog('Zoom in on the vehicle', 'photo.zoom'),
        sld('Vehicle size in the photo', 'photo.zoomFill', 0.2, 0.9, 0.05),
        sld('Maximum zoom', 'photo.maxZoom', 1, 5, 0.25, '%.2fx'),
        sld('Popup height from the bottom', 'photo.toastBottom', 0.02, 0.5, 0.01),
        {t = 'sec', text = 'Photos are saved in'},
        {t = 'path'},
        btn('Copy this path', 'COPY', function()
            if type(setClipboardText) == 'function' then setClipboardText(menu.photo.dir()); menu.say('Path copied') end
        end),
        btn('Use the folder path you copied', 'PASTE', function()
            local text = type(getClipboardText) == 'function' and getClipboardText()
            if menu.photo.setFolder(text) then menu.say('Photo folder changed')
            else menu.say('Copy a valid folder path first') end
        end),
        btn('Go back to the default folder', 'DEFAULT', function()
            menu.photo.setFolder(defaults.photo.folder); menu.say('Default photo folder')
        end),
        tog('Keep the HUD out of the photo', 'photo.cleanShot'),
        sld('Photo popup stays (s)', 'photo.toastTime', 2, 10, 0.5, '%.1fs'),
        btn('Start the top list over', 'RESET', function()
            menu.photo.resetRanking(); menu.say('Top list reset (files are kept)')
        end),
        sec('Menu'),
        {t = 'key', label = 'Menu hotkey', path = mark('menu.key')},
        tog('Draw my own cursor on top', 'menu.ownCursor'),
        sld('Menu opacity', 'menu.opacity', 0.5, 1, 0.02),
        sec('Settings file'),
        btn('Save the settings now', 'SAVE', function() saveConfig(); menu.dirty = false; menu.say('Saved') end),
        btn('Reload them from the ini file', 'RELOAD', function()
            loadConfig(); releaseSounds(); menu.needFonts = true; menu.pages = nil; menu.say('Reloaded')
        end),
        btn('Put everything back to the defaults', 'RESET', function()
            if now() - menu.confirmAt < 3 then menu.resetAll(); menu.confirmAt = -1e9
            else menu.confirmAt = now(); menu.say('Click RESET again within 3 seconds to confirm') end
        end),
        tog('Debug overlay', 'main.debug'),
    }

    local soundPage = {
        sec('Sound'),
        tog('Sound effects', 'sound.enabled'),
        sld('Master volume', 'sound.volume', 0, 2, 0.05),
        sec('Volume of each sound (right click a name = default)'),
        snd('Whoosh (camera cut)', 'whoosh'), snd('Impact (landing)', 'impact'), snd('Grind (wheelie / drift)', 'grind'),
        snd('Combo', 'combo'), snd('Trick sting', 'trick'), snd('Tier 1', 'tier1'), snd('Tier 2', 'tier2'),
        snd('Tier 3', 'tier3'), snd('Perfect landing', 'perfect'), snd('Splash (water)', 'splash'),
        snd('Boo (wipeout)', 'boo'), snd('Camera snap (photo)', 'snap'), snd('Air-time buildup', 'buildup'),
        btn('Reset all the sound volumes', 'RESET', function()
            C.soundvol = deepcopy(defaults.soundvol); menu.dirty = true; menu.say('Sound volumes reset')
        end),
        sec('Combo and tier sounds'),
        sld('Combo vs tier (- = combo first)', 'sound.comboOffset', -3, 3, 0.05, '%.2fs'),
        btn('Hear the combo + tier pair', 'PLAY', function() menu.testPair() end),
        tog('Combo pitch rises with the combo', 'sound.comboPitch'),
        tog('Tier sound only when a new tier is reached', 'sound.tierOnlyOnRise'),
        stp('Combo total for tier 1', 'sound.tier1Score', 250, 0),
        stp('Combo total for tier 2', 'sound.tier2Score', 250, 0),
        stp('Combo total for tier 3', 'sound.tier3Score', 250, 0),
        sec('Other sounds'),
        tog('Boo the moment you wreck', 'sound.instantBoo'),
        tog('Boo on rough landings too', 'sound.booOnRough'),
        tog('Sting for each completed trick', 'sound.trickSting'),
        tog('Mute while spectating', 'sound.muteSpectating'),
        tog('Mute while the chat is open', 'sound.muteChat'),
        sld('Buildup starts after (s)', 'sound.buildupStart', 0, 3, 0.1, '%.1fs'),
        sld('Buildup reaches full volume (s)', 'sound.buildupRamp', 0.5, 6, 0.1, '%.1fs'),
        sld('Landing sound min. speed (m/s)', 'sound.impactMinSpeed', 0, 15, 0.5, '%.1f'),
        sld('Landing sound cooldown (s)', 'sound.impactCooldown', 0, 3, 0.1, '%.1fs'),
    }

    local edit = btn('Move and resize the HUD on screen', 'EDIT LAYOUT', function() menu.editing, menu.wheel = true, 0 end)
    local hudPage = {
        sec('HUD'),
        edit,
        tog('HUD on', 'hud.enabled'),
        tog('Result card after a stunt', 'hud.scorecard'),
        tog('Trick callouts and landing banners', 'hud.popups'),
        tog('Live air / height / distance', 'hud.live'),
        tog('Balance meter', 'hud.balance'),
        sec('Size of each element'),
        sld('Everything', 'hud.scale', 0.5, 2, 0.05, '%.2fx'),
        sld('Score', 'hud.scoreScale', 0.5, 2, 0.05, '%.2fx'),
        sld('Combo', 'hud.comboScale', 0.5, 2, 0.05, '%.2fx'),
        sld('Balance meter', 'hud.balanceSize', 0.5, 2, 0.05, '%.2fx'),
        sld('Air stats', 'hud.liveScale', 0.5, 2, 0.05, '%.2fx'),
        sld('Call-outs', 'hud.bannerScale', 0.5, 2, 0.05, '%.2fx'),
        sld('Result card', 'hud.cardScale', 0.5, 2, 0.05, '%.2fx'),
        sec('Text'),
        sld('Text size', 'hud.size', 8, 16, 1, '%d'),
        cho('Text font', 'hud.font', menu.fontOptions(C.hud.font)),
        cho('Headline font', 'hud.titleFont', menu.fontOptions(C.hud.titleFont)),
        sec('Timing'),
        sld('Result card stays (s)', 'hud.cardTime', 1, 10, 0.5, '%.1fs'),
        sld('Trick result stays (s)', 'hud.resultTime', 0.5, 6, 0.1, '%.1fs'),
    }

    local function preset(name, v)
        return btn(name, 'APPLY', function()
            C.hud.theme, C.hud.accentColor, C.hud.titleFont, C.hud.font = v[1], 'Theme', v[2], v[3]
            C.hud.radius, C.hud.panel, C.hud.accent = v[4], v[5], v[6]
            menu.applyTheme()
            menu.needFonts, menu.dirty, menu.pages = true, true, nil
            menu.say(name .. ' applied')
        end)
    end
    local themePage = {
        sec('Presets'),
        preset('Pro Skater', {'Skater', 'Impact', 'Arial', 6, 0.6, true}),
        preset('Modern', {'Ice', 'Segoe UI', 'Segoe UI', 14, 0.75, false}),
        preset('Neon Night', {'Neon', 'Impact', 'Trebuchet MS', 12, 0.65, true}),
        preset('Minimal', {'Mono', 'Arial', 'Arial', 8, 0, false}),
        preset('Classic GTA', {'Classic', 'Impact', 'Arial', 2, 0.45, true}),
        sec('Theme'),
        cho('Colour theme', 'hud.theme', themeNames),
        cho('Accent colour', 'hud.accentColor', accentNames),
        {t = 'swatch', label = 'Preview'},
        sec('Look'),
        sld('HUD opacity', 'hud.opacity', 0.1, 1, 0.05),
        sld('Panel darkness', 'hud.panel', 0, 1, 0.05),
        sld('Corner roundness', 'hud.radius', 0, 20, 1, '%d'),
        tog('Accent lines', 'hud.accent'),
    }

    local cameraPage = {
        sec('Camera'),
        cho('Camera mode', 'camera.mode', {'classic', 'gta6'}),
        sec('GTA 6 mode (experimental)'),
        tog('Slow motion (changes game speed)', 'camera.viSlow'),
        sld('Slow motion speed', 'camera.viSpeed', 0.15, 1, 0.05, '%.2fx'),
        sld('Lens (FOV)', 'camera.viFov', 35, 80, 1, '%d'),
        sld('Camera distance', 'camera.viDist', 0.5, 2, 0.05, '%.2fx'),
        sld('Camera travel speed', 'camera.viOrbit', 0.3, 2, 0.1, '%.1fx'),
        {t = 'key', label = 'Back to normal view', path = mark('camera.exitKey')},
        sec('Classic mode'),
        cho('Style (all vehicles)', 'camera.style', styles),
        cho('Style for bikes (when auto)', 'camera.styleBike', styles),
        cho('Style for cars (when auto)', 'camera.styleCar', styles),
        cho('When the view is blocked', 'camera.fallback', {'sky', 'follow'}),
        tog('Watch for a blocked camera', 'camera.blockCheck'),
        sld('Distance', 'camera.distance', 0.5, 2, 0.05, '%.2fx'),
        sld('Cooldown between shots (s)', 'camera.cooldown', 0, 10, 0.5, '%.1fs'),
        sld('Longest shot (s)', 'camera.maxCamTime', 2, 15, 0.5, '%.1fs'),
        sec('Motion'),
        tog('Slow camera drift', 'camera.drift'), sld('Drift amount', 'camera.driftScale', 0, 3, 0.1),
        tog('Smooth cut in', 'camera.smoothIn'), tog('Smooth return', 'camera.smoothReturn'),
        tog('Shake on hard landings', 'camera.landingShake'),
        sec('Letterbox bars'),
        tog('Cinematic bars', 'camera.bars'), sld('Bar size', 'camera.barSize', 0, 0.25, 0.01),
        sld('Bar speed (s)', 'camera.barSpeed', 0.1, 1.5, 0.05, '%.2fs'),
        sec('Zoom'),
        tog('Zoom punch on the cut', 'camera.fovPunch'),
        sld('Start FOV', 'camera.fovFrom', 50, 120, 1, '%d'), sld('End FOV', 'camera.fovTo', 50, 100, 1, '%d'),
        sld('Zoom time (ms)', 'camera.fovTime', 100, 1500, 50, '%d'),
        sec('Fallback cameras'),
        sld('Overhead distance (m)', 'camera.skyDistance', 10, 80, 1, '%d'),
        sld('Chase distance (m)', 'camera.followDistance', 4, 25, 0.5, '%.1f'),
        sld('Chase height (m)', 'camera.followHeight', 1, 10, 0.5, '%.1f'),
    }

    local pages = {
        {name = 'GENERAL', items = general}, {name = 'PHOTOS', items = {}, gallery = true}, {name = 'SOUND', items = soundPage}, {name = 'HUD', items = hudPage},
        {name = 'THEME', items = themePage}, {name = 'CAMERA', items = cameraPage},
    }
    -- ADVANCED: every other number / on-off setting in the ini, so nothing is left out
    local adv = {}
    for _, s in ipairs({'main', 'car', 'bike', 'landing', 'tricks', 'scoring', 'feedback', 'sound', 'bonus', 'hud',
                        'camera', 'airtricks', 'water', 'menu'}) do
        local keys = {}
        for k, v in pairs(defaults[s] or {}) do
            if not menu.shown[s .. '.' .. k] and (type(v) == 'number' or type(v) == 'boolean') then keys[#keys + 1] = k end
        end
        table.sort(keys)
        if #keys > 0 then
            adv[#adv + 1] = sec(s:upper())
            for _, k in ipairs(keys) do
                local v, p = defaults[s][k], s .. '.' .. k
                if type(v) == 'boolean' then adv[#adv + 1] = {t = 'tog', label = k, path = p}
                else adv[#adv + 1] = {t = 'stp', label = k, path = p, step = menu.autoStep(v), lo = (v >= 0) and 0 or nil} end
            end
        end
    end
    pages[#pages + 1] = {name = 'ADVANCED', items = adv}
    menu.pages = pages
end

-- ---------- actions ----------
function menu.resetAll()
    for s, d in pairs(defaults) do
        if s ~= 'stats' and s ~= 'spots' and s ~= 'records' then
            local best, file = C.photo.best, C.photo.file
            C[s] = deepcopy(d)
            if s == 'photo' then C.photo.best, C.photo.file = best, file end
        end
    end
    releaseSounds(); menu.needFonts = true; menu.pages = nil; saveConfig(); menu.dirty = false
    menu.say('Everything is back to the defaults')
end

function menu.testSound(name)
    if not on(C.sound.enabled) then menu.say('Sound effects are switched off'); return end
    if name == 'combo' then
        playCombo(2)
    else
        if not getSound(name) and not FALLBACK[name] then menu.say('No file for this sound (' .. SOUND_FILES[name] .. ')'); return end
        playSound(name)
    end
end

function menu.testPair()
    if not on(C.sound.enabled) then menu.say('Sound effects are switched off'); return end
    local tierName
    for i = 3, 1, -1 do
        if getSound('tier' .. i) then tierName = 'tier' .. i; break end
    end
    if not tierName then menu.say('No tier sound files found - playing the combo sound only') end
    menu.pair(tierName, 4)
end

-- the fonts are rebuilt at the start of a frame, never in the middle of drawing; a font that fails to build is undone
function menu.applyFonts()
    createFonts()
    if hudFont then menu.good = {C.hud.font, C.hud.titleFont, C.hud.size, C.hud.scale}; return true end
    local g = menu.good
    if g then C.hud.font, C.hud.titleFont, C.hud.size, C.hud.scale = g[1], g[2], g[3], g[4]; createFonts() end
    menu.dirty = true
    menu.say('That font could not be created - the previous one was restored')
    return false
end

function menu.setCursor(show)
    if type(sampToggleCursor) == 'function' then pcall(sampToggleCursor, show)
    elseif type(showCursor) == 'function' then pcall(showCursor, show, show) end
end

-- SA:MP resets its cursor mode whenever chat / dialogs / input change, so the normal (Windows) cursor is
-- switched on again every frame while the menu is open, the way other render-drawn menus do it
function menu.keepCursor()
    local active
    if type(sampIsCursorActive) == 'function' then
        local ok, a = pcall(sampIsCursorActive)
        active = ok and a
    end
    if active then return end
    if type(sampToggleCursor) == 'function' then pcall(sampToggleCursor, true)
    elseif type(showCursor) == 'function' then pcall(showCursor, true, true) end
end

-- an arrow drawn by the menu itself, painted after everything else so it is always on top (optional: menu.ownCursor)
menu.arrow = {
    'B...........', 'BB..........', 'BWB.........', 'BWWB........', 'BWWWB.......', 'BWWWWB......', 'BWWWWWB.....',
    'BWWWWWWB....', 'BWWWWWWWB...', 'BWWWWWWWWB..', 'BWWWWWWWWWB.', 'BWWWWWWBBBBB', 'BWWBWWB.....', 'BWB.BWWB....',
    'BB..BWWB....', 'B....BWWB...', '.....BWWB...', '......BB....',
}
function menu.drawCursor()
    local s = math.max(1, math.floor(ui.u + 0.5))
    for r, line in ipairs(menu.arrow) do
        local c = 1
        while c <= #line do
            local ch = line:sub(c, c)
            local e = c
            while e < #line and line:sub(e + 1, e + 1) == ch do e = e + 1 end
            if ch ~= '.' then
                renderDrawBox(menu.mx + (c - 1) * s, menu.my + (r - 1) * s, (e - c + 1) * s, s, menu.col(1, ch == 'B' and 0x000000 or 0xFFFFFF))
            end
            c = e + 1
        end
    end
end

function menu.toggle(force)
    local want = force
    if want == nil then want = not menu.open end
    if want == menu.open then return end
    if want then
        if not hudFont then -- the menu needs a font to draw text: try the plain default
            local f, tf = C.hud.font, C.hud.titleFont
            createFonts()
            if not hudFont then
                C.hud.font, C.hud.titleFont = 'Arial', 'Arial'
                createFonts()
                if hudFont then msg('the HUD fonts were reset to Arial') else C.hud.font, C.hud.titleFont = f, tf end
            end
            if not hudFont then msg('the settings menu needs the HUD fonts, which could not be created.'); return end
        end
        if not menu.pages then menu.build() end
        menu.good = {C.hud.font, C.hud.titleFont, C.hud.size, C.hud.scale}
        menu.drag, menu.hold, menu.bind, menu.wheel = nil, nil, false, 0
        menu.down, menu.rdown = true, true -- a click that is still held does not press anything
        menu.open = true
        menu.setCursor(true)
    else
        menu.open = false
        menu.drag, menu.hold, menu.bind = nil, nil, false
        menu.setCursor(false)
        if menu.fontDirty or menu.needFonts then menu.fontDirty, menu.needFonts = false, false; menu.applyFonts() end
        if menu.dirty then saveConfig(); menu.dirty = false end
    end
end

-- ---------- input ----------
function menu.input()
    local mx, my = 0, 0
    if type(getCursorPos) == 'function' then mx, my = getCursorPos() end
    menu.mx, menu.my = tonumber(mx) or 0, tonumber(my) or 0
    local d = type(isKeyDown) == 'function' and isKeyDown(0x01) and true or false
    local r = type(isKeyDown) == 'function' and isKeyDown(0x02) and true or false
    menu.click, menu.rclick = d and not menu.down, r and not menu.rdown
    menu.down, menu.rdown = d, r
    if not d then menu.drag, menu.hold = nil, nil end
end

function menu.scanKey()
    for vk = 8, 254 do
        if vk ~= 1 and vk ~= 2 and vk ~= 4 and isKeyJustPressed(vk) then return vk end
    end
    return nil
end

function menu.hotkey()
    if type(isKeyJustPressed) ~= 'function' or menu.bind then return end
    local vk = tonumber(C.menu.key) or 0x2D
    if vk > 0 and isKeyJustPressed(vk) then
        if type(sampIsChatInputActive) == 'function' and sampIsChatInputActive() then return end
        if type(sampIsDialogActive) == 'function' and sampIsDialogActive() then return end
        menu.toggle()
    end
end

-- ---------- widgets ----------
function menu.button(x, y, w, h, text, hot)
    local u = ui.u
    local hover = menu.inside(x, y, w, h)
    local lit = hot or hover
    menu.rrect(x, y, w, h, lit and YELLOW or 0xFFFFFF, hot and (hover and 0.65 or 0.45) or (hover and 0.30 or 0.11), 8 * u)
    menu.text(hudFontMid, text, x + w / 2, y + (h - textH(hudFontMid)) / 2 - u,
        (hover and not hot) and YELLOW or WHITE, 1, 'c')
    return hover and menu.click
end

-- one settings row: label on the left, the control on the right
function menu.drawRow(it, L, y)
    local u, rh = ui.u, L.rh
    if it.t == 'sec' then
        menu.text(hudFontMid, it.text, L.x, y + (rh - textH(hudFontMid)) / 2 - u, YELLOW, 1)
        menu.box(L.x, y + rh - 3 * u, L.w, 1, YELLOW, 0.35)
        return
    end
    if it.t == 'path' then
        local path = menu.photo.dir()
        if textW(hudFont, path) > L.w then -- keep the end of a long path, it is the useful part
            while #path > 1 and textW(hudFont, '...' .. path) > L.w do path = path:sub(2) end
            path = '...' .. path
        end
        menu.text(hudFont, path, L.x, y + (rh - textH(hudFont)) / 2 - u, CYAN, 1)
        return
    end
    local rows = menu.rects.rows
    rows[#rows + 1] = {it = it, x = L.x, y = y, w = L.w, h = rh, cx = L.cx, cw = L.cw}
    if menu.inside(L.x, y, L.w, rh - 2 * u) then menu.rrect(L.x - 6 * u, y, L.w + 12 * u, rh - 2 * u, 0xFFFFFF, 0.07, 8 * u) end
    local labelW = L.cx - L.x - 12 * u
    local lf = textW(hudFontMid, it.label) <= labelW and hudFontMid or hudFont -- a long label drops to the small font
    local label = it.label
    if textW(lf, label) > labelW then
        while #label > 1 and textW(lf, label .. '...') > labelW do label = label:sub(1, -2) end
        label = label .. '...'
    end
    menu.text(lf, label, L.x, y + (rh - textH(lf)) / 2 - u, WHITE, 1)
    if menu.rclick and it.path and menu.inside(L.x, y, labelW, rh) then menu.reset(it) end

    local cx, cw, t = L.cx, L.cw, it.t
    local cy = y + (rh - 2 * u) / 2
    if t == 'tog' then
        local v = on(menu.getv(it.path))
        local bs, pw = 20 * u, 40 * u -- a pill switch
        local by = cy - bs / 2
        menu.rrect(cx, by, pw, bs, v and GREEN or 0x50525C, 1, bs / 2)
        menu.rrect(cx + (v and pw - bs + 3 * u or 3 * u), by + 3 * u, bs - 6 * u, bs - 6 * u, 0xFFFFFF, 1, bs)
        menu.text(hudFontMid, v and 'ON' or 'OFF', cx + pw + 10 * u, cy - textH(hudFontMid) / 2 - u, v and GREEN or GRAY, 1)
        if menu.click and menu.inside(cx, by, bs + 70 * u, bs) then menu.setv(it.path, not v) end

    elseif t == 'sld' or t == 'snd' then
        local v = tonumber(menu.getv(it.path)) or it.lo
        local testW = (t == 'snd') and 64 * u or 0
        local tx, tw = cx, cw - 84 * u - testW
        local frac = clamp((v - it.lo) / (it.hi - it.lo), 0, 1)
        menu.rrect(tx, cy - 3 * u, tw, 6 * u, 0xFFFFFF, 0.18, 3 * u)
        menu.rrect(tx, cy - 3 * u, tw * frac, 6 * u, YELLOW, 1, 3 * u)
        menu.rrect(tx + tw * frac - 8 * u, cy - 8 * u, 16 * u, 16 * u, WHITE, 1, 8 * u)
        local id = it.path
        if menu.click and menu.inside(tx - 6 * u, y, tw + 12 * u, rh) then menu.drag = id end
        if menu.drag == id and menu.down then
            local nv = it.lo + clamp((menu.mx - tx) / tw, 0, 1) * (it.hi - it.lo)
            nv = it.lo + math.floor((nv - it.lo) / it.step + 0.5) * it.step
            if math.abs(nv - v) > 1e-9 then menu.setNum(it, nv) end
        end
        menu.text(hudFontMid, menu.fmtVal(it, v), tx + tw + 10 * u, cy - textH(hudFontMid) / 2 - u, WHITE, 1)
        if t == 'snd' and menu.button(cx + cw - testW + 6 * u, y + 2 * u, testW - 6 * u, rh - 6 * u, 'TEST', false) then
            menu.testSound(it.name)
        end

    elseif t == 'stp' then
        local v = tonumber(menu.getv(it.path)) or 0
        local bw = 26 * u
        local mx0 = cx + bw + 6 * u
        local vw = cw - 2 * bw - 12 * u
        local function bump(dir) menu.setNum(it, v + dir * it.step) end
        for k = 1, 2 do
            local bx = (k == 1) and cx or (cx + cw - bw)
            local dir = (k == 1) and -1 or 1
            local hover = menu.inside(bx, y + 2 * u, bw, rh - 6 * u)
            menu.rrect(bx, y + 2 * u, bw, rh - 6 * u, hover and YELLOW or 0xFFFFFF, hover and 0.3 or 0.1)
            menu.text(hudFontMid, dir < 0 and '-' or '+', bx + bw / 2, cy - textH(hudFontMid) / 2 - u, WHITE, 1, 'c')
            if hover and menu.click then
                bump(dir); menu.hold = {id = it.path .. dir, t0 = now(), last = now(), dir = dir}
            elseif hover and menu.down and menu.hold and menu.hold.id == it.path .. dir then
                local tn = now()
                if tn - menu.hold.t0 > 0.4 and tn - menu.hold.last > 0.07 then bump(dir); menu.hold.last = tn end
            end
        end
        menu.text(hudFontMid, menu.fmtVal(it, v), mx0 + vw / 2, cy - textH(hudFontMid) / 2 - u, WHITE, 1, 'c')

    elseif t == 'cho' then
        local cur = tostring(menu.getv(it.path))
        local idx = 0
        for i, o in ipairs(it.opts) do if o == cur then idx = i; break end end
        local by = y + 2 * u
        local hover = menu.inside(cx, by, cw, rh - 6 * u)
        menu.rrect(cx, by, cw, rh - 6 * u, hover and YELLOW or 0xFFFFFF, hover and 0.25 or 0.10)
        menu.text(hudFontMid, cur, cx + cw / 2, cy - textH(hudFontMid) / 2 - u, WHITE, 1, 'c')
        menu.text(hudFont, '<', cx + 8 * u, cy - textH(hudFont) / 2 - u, GRAY, 1)
        menu.text(hudFont, '>', cx + cw - 8 * u, cy - textH(hudFont) / 2 - u, GRAY, 1, 'r')
        if hover and (menu.click or menu.rclick) and #it.opts > 0 then
            local n = #it.opts
            idx = menu.click and (idx % n + 1) or ((idx - 2) % n + 1)
            menu.setv(it.path, it.opts[idx])
        end

    elseif t == 'btn' then
        if menu.button(cx, y + 2 * u, cw, rh - 6 * u, it.text, false) then it.fn() end

    elseif t == 'key' then
        local waiting = menu.bind == it.path
        local txt = waiting and 'PRESS A KEY...' or menu.keyName(menu.getv(it.path))
        if menu.button(cx, y + 2 * u, cw, rh - 6 * u, txt, waiting) then menu.bind = not waiting and it.path end

    elseif t == 'swatch' then
        local cols = {WHITE, YELLOW, GOLD, GREEN, RED, CYAN, GRAY, ORANGE}
        local sw = math.min(34 * u, (cw - 7 * 4 * u) / 8)
        for i, c in ipairs(cols) do menu.rrect(cx + (i - 1) * (sw + 4 * u), cy - sw / 2, sw, sw, c, 1, 8 * u) end
    end
end

function menu.fmtVal(it, v)
    v = tonumber(v) or 0
    if it.fmt then return string.format(it.fmt, v) end
    if v == math.floor(v) then return string.format('%d', v) end
    return (string.format('%.3f', v):gsub('0+$', ''):gsub('%.$', ''))
end

-- ---------- the window ----------
function menu.frame(t)
    if menu.broken then return end
    menu.hotkey()
    if not menu.open then return end
    if menu.needFonts then menu.needFonts = false; menu.applyFonts() end
    if not hudFont then menu.toggle(false); return end
    if not menu.pages then menu.build() end
    menu.keepCursor()
    menu.input()
    if menu.editing then menu.hud.editor(t); return end

    if menu.bind then -- waiting for the new hotkey
        local vk = menu.scanKey()
        if vk then
            local path = menu.bind
            menu.bind = false
            local taken = false
            for _, p in ipairs({'menu.key', 'photo.key', 'camera.exitKey'}) do
                if p ~= path and tonumber(menu.getv(p)) == vk then taken = true end
            end
            if taken then
                menu.say(menu.keyName(vk) .. ' is already used by another hotkey')
            elseif vk ~= 0x1B then
                menu.setv(path, vk)
                menu.dirty = true
                menu.say('Hotkey: ' .. menu.keyName(vk))
            end
        end
    end

    local sw, sh = getScreenResolution()
    local u = ui.u
    local minW, minH = math.min(620 * u, sw - 20), math.min(420 * u, sh - 20)
    local W = clamp((tonumber(C.menu.w) or 820) * u, minW, sw - 20)
    local Hh = clamp((tonumber(C.menu.h) or 580) * u, minH, sh - 20)
    local x0 = clamp((tonumber(C.menu.x) or 0.5) * sw - W / 2, 0, sw - W)
    local y0 = clamp((tonumber(C.menu.y) or 0.5) * sh - Hh / 2, 0, sh - Hh)
    -- drag the title bar to move, the bottom right corner to resize
    if menu.click and menu.inside(x0 + W - 18 * u, y0 + Hh - 18 * u, 22 * u, 22 * u) then
        menu.drag, menu.grab = 'size', {x0, y0, x0 + W - menu.mx, y0 + Hh - menu.my}
    elseif menu.click and menu.inside(x0, y0, W, 46 * u) then
        menu.drag, menu.grab = 'move', {menu.mx - x0, menu.my - y0}
    end
    if menu.down and menu.drag == 'move' then
        x0, y0 = clamp(menu.mx - menu.grab[1], 0, sw - W), clamp(menu.my - menu.grab[2], 0, sh - Hh)
        C.menu.x, C.menu.y, menu.dirty = menu.round((x0 + W / 2) / sw), menu.round((y0 + Hh / 2) / sh), true
    elseif menu.down and menu.drag == 'size' then
        x0, y0 = menu.grab[1], menu.grab[2]
        W = clamp(menu.mx + menu.grab[3] - x0, minW, sw - x0)
        Hh = clamp(menu.my + menu.grab[4] - y0, minH, sh - y0)
        C.menu.w, C.menu.h, menu.dirty = menu.round(W / u), menu.round(Hh / u), true
        C.menu.x, C.menu.y = menu.round((x0 + W / 2) / sw), menu.round((y0 + Hh / 2) / sh)
    end
    local pad, titleH, footH, tabW = 12 * u, 46 * u, 40 * u, 140 * u
    menu.rects.win, menu.rects.rows, menu.rects.tabs = {x = x0, y = y0, w = W, h = Hh}, {}, {}
    local over = menu.inside(x0, y0, W, Hh)
    local op = clamp(tonumber(C.menu.opacity) or 0.94, 0.5, 1)

    menu.rrect(x0, y0, W, Hh, 0x0E0F14, op, 16 * u)
    menu.rrect(x0 + pad, y0 + titleH - 3 * u, W - 2 * pad, 3 * u, YELLOW, 0.95, u)
    menu.text(hudFontBig, 'STUNTCAM', x0 + pad, y0 + (titleH - textH(hudFontBig)) / 2 - u, YELLOW, 1)
    menu.text(hudFont, 'settings', x0 + pad + textW(hudFontBig, 'STUNTCAM') + 10 * u,
        y0 + titleH - textH(hudFont) - 8 * u, GRAY, 1)
    menu.text(hudFont, 'Close: ' .. menu.keyName(C.menu.key), x0 + W - pad, y0 + (titleH - textH(hudFont)) / 2 - u, GRAY, 1, 'r')

    -- tabs
    local tabH = 34 * u
    for i, p in ipairs(menu.pages) do
        local ty = y0 + titleH + pad + (i - 1) * (tabH + 4 * u)
        local hover = menu.inside(x0 + pad, ty, tabW, tabH)
        local sel = (i == menu.tab)
        menu.rrect(x0 + pad, ty, tabW, tabH, sel and YELLOW or 0xFFFFFF, sel and 0.45 or (hover and 0.14 or 0.05), 10 * u)
        menu.text(hudFontMid, p.name, x0 + pad + 14 * u, ty + (tabH - textH(hudFontMid)) / 2 - u, WHITE, 1)
        menu.rects.tabs[#menu.rects.tabs + 1] = {x = x0 + pad, y = ty, w = tabW, h = tabH, i = i}
        if hover and menu.click then menu.tab, menu.drag = i, nil end
    end

    -- rows
    local page = menu.pages[menu.tab] or menu.pages[1]
    local items = page.items
    local cx0 = x0 + pad + tabW + pad
    local cwid = W - tabW - 3 * pad - 12 * u
    local rowsTop = y0 + titleH + pad
    local rowsBot = y0 + Hh - footH - pad
    local rh = math.max(28 * u, textH(hudFontMid) + 10 * u)
    local n = math.max(1, math.floor((rowsBot - rowsTop) / rh))
    local maxStart = math.max(0, #items - n)
    local start = menu.scroll[menu.tab] or 0
    if over and menu.wheel ~= 0 then start = start - menu.wheel * 3 end
    menu.wheel = 0
    if isKeyJustPressed(0x21) then start = start - n end
    if isKeyJustPressed(0x22) then start = start + n end
    if #items > n then -- scroll bar
        local bx, bh = cx0 + cwid + 4 * u, rowsBot - rowsTop
        local thumb = math.max(24 * u, bh * n / #items)
        if menu.click and menu.inside(bx - 4 * u, rowsTop, 16 * u, bh) then menu.drag = 'scroll' end
        if menu.drag == 'scroll' and menu.down then
            start = math.floor(clamp((menu.my - rowsTop - thumb / 2) / math.max(1, bh - thumb), 0, 1) * maxStart + 0.5)
        end
        start = math.floor(clamp(start, 0, maxStart) + 0.5)
        menu.rrect(bx, rowsTop, 8 * u, bh, 0xFFFFFF, 0.08, 4 * u)
        menu.rrect(bx, rowsTop + (bh - thumb) * (maxStart > 0 and start / maxStart or 0), 8 * u, thumb, YELLOW, 0.9, 4 * u)
    end
    start = math.floor(clamp(start, 0, maxStart) + 0.5)
    menu.scroll[menu.tab] = start

    local L = {x = cx0, w = cwid, rh = rh, cx = cx0 + cwid * 0.58, cw = cwid * 0.42}
    for k = 1, n do
        local it = items[start + k]
        if not it then break end
        menu.drawRow(it, L, rowsTop + (k - 1) * rh)
    end
    if page.gallery then menu.photo.gallery(cx0, rowsTop, cwid, rowsBot - rowsTop) end

    -- footer
    local fy = y0 + Hh - footH
    local hint = 'Drag title: move    Drag corner: resize    Right click name: default'
    if now() - menu.toastT < 3 then menu.text(hudFontMid, menu.toast, x0 + pad, fy + (footH - textH(hudFontMid)) / 2 - u, GREEN, 1)
    else menu.text(hudFont, hint, x0 + pad, fy + (footH - textH(hudFont)) / 2 - u, GRAY, 1) end
    local bw, bh = 90 * u, footH - 12 * u
    if menu.button(x0 + W - pad - bw - 8 * u, fy + 6 * u, bw, bh, 'CLOSE', true) then menu.toggle(false); return end
    if menu.button(x0 + W - pad - 2 * bw - 16 * u, fy + 6 * u, bw, bh, 'SAVE', false) then
        saveConfig(); menu.dirty = false; menu.say('Saved')
    end
    for i = 1, 3 do -- resize grip
        for j = 1, 4 - i do menu.box(x0 + W - 5 * u * i, y0 + Hh - 5 * u * j, 2 * u, 2 * u, GRAY, 0.9) end
    end

    if on(C.menu.ownCursor) then menu.drawCursor() end -- last, so it is on top of the whole menu

    -- fonts are rebuilt after the mouse is released; settings are saved once nothing is being dragged
    if menu.fontDirty and not menu.down then menu.fontDirty, menu.needFonts = false, true end
    if menu.dirty and not menu.down then saveConfig(); menu.dirty = false end
end

function menu.crash(err)
    if menu.open then
        menu.open = false
        menu.drag, menu.hold, menu.bind = nil, nil, false
        menu.setCursor(false)
        msg('settings menu error - it was closed (' .. tostring(err) .. ')')
    else
        menu.broken = true
        msg('settings menu error - it is switched off for this session (' .. tostring(err) .. ')')
    end
end
