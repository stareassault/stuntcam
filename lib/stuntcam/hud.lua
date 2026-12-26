-- HUD: Pro Skater style combo readout, score + special meter, balance bar, air stats, banners, result card
-- and the drag / resize layout editor. Positions are fractions of the screen (x = centre, y = top).
menu.hud = {fonts = {}, used = {}, lastT = 0, shown = 0, seen = 0, mult = 1, punchT = -1e9, grab = nil}
local H = menu.hud
local floor, max, min, sqrt, abs, sin = math.floor, math.max, math.min, math.sqrt, math.abs, math.sin

-- rounded rectangle with soft edges; the pieces never overlap, so transparency stays even
function menu.rrect(x, y, w, h, rgb, a, r)
    x, y, w, h = floor(x + 0.5), floor(y + 0.5), floor(w + 0.5), floor(h + 0.5)
    if w < 1 or h < 1 or a <= 0.004 then return end
    r = floor(min(r or (tonumber(C.hud.radius) or 10) * ui.u, w / 2, h / 2))
    local col = menu.col(a, rgb)
    if r < 1 then renderDrawBox(x, y, w, h, col); return end
    if h > 2 * r then renderDrawBox(x, y + r, w, h - 2 * r, col) end
    for i = 0, r - 1 do
        local d = r - i - 0.5
        local dx = r - sqrt(r * r - d * d)
        local ix = math.ceil(dx)
        local edge = menu.col(a * (ix - dx), rgb)
        for _, yy in ipairs({y + i, y + h - 1 - i}) do
            if w > 2 * ix then renderDrawBox(x + ix, yy, w - 2 * ix, 1, col) end
            if ix > 0 and ix - dx > 0.05 then
                renderDrawBox(x + ix - 1, yy, 1, 1, edge); renderDrawBox(x + w - ix, yy, 1, 1, edge)
            end
        end
    end
end

local function op() return clamp(tonumber(C.hud.opacity) or 0.95, 0.1, 1) end
local function box(x, y, w, h, rgb, a, r) menu.rrect(x, y, w, h, rgb, a * op(), r) end
local function panel(x, y, w, h, a, accent)
    local bg = clamp(tonumber(C.hud.panel) or 0.7, 0, 1)
    box(x, y, w, h, 0x0C0D12, bg * a)
    if on(C.hud.accent) then box(x + 10 * ui.u, y + h - 3 * ui.u, w - 20 * ui.u, 3 * ui.u, accent or YELLOW, 0.95 * a) end
end

-- one font per size, made on demand. kind: 'big' = outlined title font, 'body' = bold text
-- (no italic: the game's font renderer cuts off the slanted edges of the characters)
function H.font(kind, size)
    size = floor(clamp(size * (tonumber(C.hud.size) or 11) / 11 * ui.u, 7, 44) + 0.5)
    local key = kind .. size
    local f = H.fonts[key]
    H.used[key] = os.clock()
    if f then return f end
    if kind == 'big' then
        f = renderCreateFont(tostring(C.hud.titleFont), size, 5)
    else
        f = renderCreateFont(tostring(C.hud.font), size, 9)
    end
    f = f or hudFont
    H.fonts[key] = f
    return f
end

function H.freeFonts()
    if type(renderReleaseFont) == 'function' then
        for _, f in pairs(H.fonts) do if f ~= hudFont then pcall(renderReleaseFont, f) end end
    end
    H.fonts, H.used = {}, {}
end

-- every size is its own font in video memory: give back the ones nothing has drawn with for a while
function H.trim()
    local c = os.clock()
    if c - (H.trimmed or 0) < 2 then return end
    H.trimmed = c
    for key, f in pairs(H.fonts) do
        if c - (H.used[key] or 0) > 20 then
            if f ~= hudFont and type(renderReleaseFont) == 'function' then pcall(renderReleaseFont, f) end
            H.fonts[key], H.used[key] = nil, nil
        end
    end
end

local function text(f, s, x, y, rgb, a, align) drawText(f, s, x, y, rgb, a, align) end

-- ---------- score + special meter (top left) ----------
local function score(t, w, h, demo)
    local S, k = C.scoring, ui.u * (tonumber(C.hud.scoreScale) or 1)
    local s = tonumber(C.hud.scoreScale) or 1
    local left = S.comboWindow - (t - combo.last)
    if not demo and (combo.n == 0 or left < -3) then H.shown = session.score; return end
    local a = (demo or left > 0) and 1 or clamp((left + 3) / 3, 0, 1)
    local total = demo and 12450 or session.score
    H.shown = H.shown + (total - H.shown) * clamp(H.dt * 6, 0, 1)
    local n = demo and 4 or combo.n
    local frac = demo and 0.7 or clamp(left / S.comboWindow, 0, 1)
    local bw, bh = 250 * k, 84 * k
    local x, y = w * (tonumber(C.hud.scoreX) or 0.11) - bw / 2, h * (tonumber(C.hud.scoreY) or 0.20)
    local special = n >= 4
    local hot = special and (floor(t * 6) % 2 == 0) and WHITE or YELLOW
    panel(x, y, bw, bh, a, hot)
    text(H.font('body', 9 * s), 'SCORE', x + 14 * k, y + 7 * k, GRAY, a)
    text(H.font('body', 9 * s), 'x' .. n .. ' CHAIN', x + bw - 14 * k, y + 7 * k, ORANGE, a, 'r')
    text(H.font('big', 24 * s), fmt(demo and total or H.shown), x + 14 * k, y + 20 * k, WHITE, a)
    local mx, my, mw = x + 14 * k, y + bh - 22 * k, bw - 28 * k
    box(mx, my, mw, 11 * k, 0x000000, 0.6 * a, 5 * k)
    if frac > 0 then box(mx + 2 * k, my + 2 * k, max(7 * k, (mw - 4 * k) * frac), 7 * k, frac > 0.25 and hot or RED, a, 3 * k) end
    if special then text(H.font('big', 11 * s), 'SPECIAL!', x + bw - 14 * k, y + 28 * k, hot, a, 'r') end
    return x, y, bw, bh
end

-- ---------- the combo string and "points x multiplier" (bottom centre) ----------
local function tricks()
    if ground.kind and (ground.acc or 0) >= 0.3 then
        local S = C.scoring
        local per = (ground.kind == 'GRIND' and S.grindPoints) or (ground.kind == 'DRIFT' and S.driftPoints) or S.wheeliePoints
        local names, pts = {{ground.kind, ground.t0}}, ground.acc * per
        if ground.kind == 'DRIFT' and (ground.switches or 0) > 0 then
            names[2] = {'SWITCH x' .. ground.switches, ground.switchT or ground.t0}
            pts = pts + ground.switches * (tonumber(C.tricks.driftSwitchPoints) or 150)
        end
        return 'live', names, pts
    elseif #ft.list > 0 and (af.on or (active and stunt)) then
        local names = {}
        for _, e in ipairs(ft.list) do names[#names + 1] = {e.name, e.t0} end
        return 'live', names, ftTotal() + near.n * (tonumber(C.bonus.nearMissPoints) or 0)
    elseif tl.state == 'result' and tl.t1 and now() < tl.t1 then
        local names = {}
        for _, n in ipairs(tl.names) do names[#names + 1] = {n, 0} end
        return 'result', names, tl.pts
    end
end

local function comboHud(t, w, h, demo)
    local mode, names, target = tricks()
    if demo then mode, names, target = 'live', {{'BACKFLIP', 0}, {'360 SPIN', 0}, {'MAJOR HANG TIME', 0}}, 2350 end
    if not mode then H.seen, H.roll = 0, 0; return end
    local s = tonumber(C.hud.comboScale) or 1
    local k = ui.u * s
    local cx, y = w * (tonumber(C.hud.trickX) or 0.5), h * (tonumber(C.hud.trickY) or 0.74)
    local a = 1
    if mode == 'result' then a = clamp((tl.t1 - t) / 0.35, 0, 1) end
    while #names > 8 do table.remove(names, 1) end

    -- wrap the trick string into lines
    local f = H.font('big', 15 * s)
    local maxW, lines, line, lw = min(w * 0.6, 640 * k), {}, {}, 0
    for i, n in ipairs(names) do
        local word = n[1] .. (i < #names and '  +  ' or '')
        local ww = textW(f, word)
        if lw + ww > maxW and #line > 0 then lines[#lines + 1] = {line, lw}; line, lw = {}, 0 end
        line[#line + 1] = {word, n[2], i == #names, ww}
        lw = lw + ww
    end
    lines[#lines + 1] = {line, lw}
    local lh, widest = textH(f), 0
    local yy = y
    for _, l in ipairs(lines) do
        local x = cx - l[2] / 2
        widest = max(widest, l[2])
        for _, word in ipairs(l[1]) do
            local age = demo and 1 or t - word[2]
            local pop = 1 - clamp(age / 0.18, 0, 1) -- a new trick drops in and flashes
            text(f, word[1], x, yy - pop * 16 * k, (word[3] and mode == 'live') and (pop > 0 and WHITE or YELLOW) or WHITE,
                a * (1 - pop * 0.6))
            x = x + word[4]
        end
        yy = yy + lh
    end

    -- the big number
    if #names > H.seen then H.punchT = t end
    H.seen = #names
    local punch = 1 - clamp((t - H.punchT) / 0.22, 0, 1)
    local head, sub, rgb = nil, nil, WHITE
    local shake = 0
    if mode == 'live' then
        H.roll = (H.roll or 0) + (target - (H.roll or 0)) * clamp(H.dt * 10, 0, 1)
        head = fmt(demo and target or H.roll) .. '  x  ' .. multStr(demo and 3 or nextMult(t))
    elseif tl.outcome == 'crash' then
        head, rgb = 'BAIL!', RED
        shake = sin(t * 55) * 7 * k * clamp(1 - (t - tl.t0) / 0.6, 0, 1)
    else
        head, rgb = fmt(tl.pts), (tl.outcome == 'rough' and ORANGE) or (tl.outcome == 'splash' and CYAN) or GREEN
        sub = string.format('%s   %s x %s', tl.label, fmt(tl.base), multStr(tl.mult))
    end
    local big = H.font('big', (27 + floor(punch * 3) * 3) * s)
    text(big, head, cx + shake, yy + 2 * k - punch * 5 * k, rgb, a, 'c')
    yy = yy + textH(big)
    if sub then text(H.font('body', 10 * s), sub, cx, yy, GRAY, a, 'c'); yy = yy + textH(H.font('body', 10 * s)) end
    widest = max(widest, textW(big, head))
    return cx - widest / 2, y, widest, yy - y
end

-- ---------- balance meter: an arc with a marker sliding along it; the ends are where it goes wrong ----------
local function balance(t, w, h, demo)
    if not on(C.hud.balance) and not demo then return end
    bal.alpha = clamp(bal.alpha + (bal.on and 1 or -1) * H.dt * 5, 0, 1)
    if bal.alpha <= 0 and not demo then return end
    bal.disp = bal.disp + (bal.b - bal.disp) * clamp(H.dt * 14, 0, 1)
    local a = demo and 1 or bal.alpha
    local s = tonumber(C.hud.balanceSize) or 1
    local k = ui.u * s
    local R, phim = 150 * k, math.rad(52)
    local ax, cy = w * (tonumber(C.hud.arcX) or 0.36), h * (tonumber(C.hud.arcY) or 0.50) -- ax = left edge of the arc
    local cx = ax + R
    local function pt(phi) return cx - R * math.cos(phi), cy - R * math.sin(phi) end
    local function dot(px, py, d, rgb, alpha) box(px - d / 2, py - d / 2, d, d, rgb, alpha, d / 2) end

    -- one strip per screen row: smooth, and far fewer draw calls than a chain of dots
    local half = floor(R * math.sin(phim) + 0.5)
    local back = menu.col(a * op(), 0x0C0D12)
    local thick, rim = max(3, floor(7 * k + 0.5)), max(1, floor(3 * k + 0.5))
    for dy = -half, half do
        local f = abs(math.asin(clamp(dy / R, -1, 1))) / phim
        local px = cx - sqrt(R * R - dy * dy)
        -- near the ends the arc runs flatter, so a row has to be a bit wider to keep the same thickness
        local wide = thick * R / (cx - px)
        renderDrawBox(px - wide / 2 - rim, cy + dy, wide + 2 * rim, 1, back)
        renderDrawBox(px - wide / 2, cy + dy, wide, 1, menu.col(a * op(), f > 0.8 and RED or (f > 0.6 and ORANGE or CYAN)))
    end
    for _, sgn in ipairs({1, -1}) do -- end caps
        local px, py = pt(sgn * phim)
        dot(px, py, 20 * k, 0x0C0D12, a); dot(px, py, 14 * k, RED, a); dot(px, py, 6 * k, WHITE, a)
    end

    -- the marker: a triangle pointing at the arc from the side you are leaning / sliding towards
    local lean = demo and sin(t * 2) * 0.7 or clamp(bal.disp, -1.12, 1.12)
    local side = demo and (lean < 0 and -1 or 1) or bal.side
    local mx, my = pt(lean * phim)
    local grace = not demo and bal.grace < 1
    local danger = not grace and abs(demo and lean or bal.b) > 0.8
    local rgb = danger and (floor(t * 8) % 2 == 0 and WHITE or RED) or (grace and ORANGE) or YELLOW
    local L, half, gap = 18 * k, floor(10 * k + 0.5), 9 * k
    local function triangle(grow, col, alpha)
        local hh = half + grow
        for dy = -hh, hh do
            local len = (L + 2 * grow) * (1 - abs(dy) / hh)
            if side < 0 then renderDrawBox(mx - gap - L - grow, my + dy, len, 1, menu.col(alpha * op(), col))
            else renderDrawBox(mx + gap + L + grow - len, my + dy, len, 1, menu.col(alpha * op(), col)) end
        end
    end
    triangle(floor(2 * k + 0.5), 0x0C0D12, a) -- outline
    triangle(0, rgb, a)

    local lx, ly = pt(-phim)
    local f = H.font('big', 12 * s)
    text(f, demo and 'GRIND' or bal.kind, lx, ly + 16 * k, WHITE, a, 'c')
    if grace then
        local bw, by = 70 * k, ly + 18 * k + textH(f)
        box(lx - bw / 2, by, bw, 6 * k, 0x0C0D12, 0.8 * a, 3 * k)
        box(lx - bw / 2, by, bw * bal.grace, 6 * k, ORANGE, a, 3 * k)
    end
    local top = cy - R * math.sin(phim) - 12 * k
    return ax - 30 * k, top, R * (1 - math.cos(phim)) + 60 * k, ly + 20 * k + textH(f) - top
end

-- ---------- live air stats ----------
local function airStats(t, w, h, demo)
    if not demo and not (on(C.hud.live) and live.on and live.air >= 0.4) then return end
    local s = tonumber(C.hud.liveScale) or 1
    local k = ui.u * s
    local cells = {{'AIR', string.format('%.1fs', demo and 2.4 or live.air)},
        {'HEIGHT', string.format('%dm', floor((demo and 12 or live.height) + 0.5))},
        {'DISTANCE', string.format('%dm', floor((demo and 48 or live.dist) + 0.5))}}
    local cw, ph = 104 * k, 50 * k
    local x, y = w * (tonumber(C.hud.liveX) or 0.5) - cw * 1.5, h * (tonumber(C.hud.liveY) or 0.08)
    panel(x, y, cw * 3, ph, 1)
    for i, c in ipairs(cells) do
        local cx = x + cw * (i - 0.5)
        text(H.font('body', 8 * s), c[1], cx, y + 5 * k, GRAY, 1, 'c')
        text(H.font('big', 16 * s), c[2], cx, y + 18 * k, WHITE, 1, 'c')
    end
    return x, y, cw * 3, ph
end

-- ---------- call-outs ----------
local function callouts(t, w, h, demo)
    local life = 2.0
    for i = #banners, 1, -1 do if t - banners[i].t0 > life then table.remove(banners, i) end end
    local list = demo and {{text = 'PERFECT LANDING!', color = GOLD, t0 = t - 0.5}} or banners
    if #list == 0 then return end
    local s = tonumber(C.hud.bannerScale) or 1
    local cx, y = w * (tonumber(C.hud.bannerX) or 0.5), h * (tonumber(C.hud.bannerY) or 0.22)
    local line, widest = textH(H.font('big', 22 * s)) * 1.15, 0
    for i = #list, 1, -1 do
        local b = list[i]
        local age = t - b.t0
        local pop = 1 - clamp(age / 0.2, 0, 1)
        local f = H.font('big', (22 + floor(pop * 3) * 4) * s) -- slams in big, settles
        text(f, b.text, cx, y + (#list - i) * line - pop * 8 * ui.u, b.color, clamp((life - age) / 0.35, 0, 1), 'c')
        widest = max(widest, textW(f, b.text))
    end
    return cx - widest / 2, y, widest, #list * line
end

-- ---------- result card ----------
local function result(t, w, h, demo)
    local c = card
    if demo then
        c = {t0 = t - 2, head = 'CLEAN LANDING', color = GREEN, items = {{name = 'BACKFLIP', pts = 500}, {name = '360 SPIN', pts = 300}},
            pts = 2350, base = 1175, mult = 2, n = 3, total = 6400, air = 2.4, height = 12, dist = 48, notes = {'NEW SPOT RECORD'}, outcome = 'clean'}
    end
    if not c then return end
    local age, life = t - c.t0, tonumber(C.hud.cardTime) or 4.5
    if age > life then card = nil; return end
    local s = tonumber(C.hud.cardScale) or 1
    local k = ui.u * s
    local ease = 1 - (1 - clamp(age / 0.3, 0, 1)) ^ 3
    local a = clamp(age / 0.15, 0, 1) * clamp((life - age) / 0.45, 0, 1)
    local crash = c.outcome == 'crash'
    local items = crash and {} or c.items
    local cw, row = 360 * k, 24 * k
    local ph = 52 * k + (crash and 0 or 58 * k) + #items * row + (#items > 0 and 8 * k or 0) + 52 * k + 28 * k + #c.notes * 20 * k
    local x, y = w * (tonumber(C.hud.cardX) or 0.82) - cw / 2, h * (tonumber(C.hud.cardY) or 0.30)
    x = x + (1 - ease) * 60 * k -- slides in from the side
    panel(x, y, cw, ph, a, c.color)
    box(x + 10 * k, y + 10 * k, cw - 20 * k, 32 * k, c.color, 0.95 * a, 8 * k)
    text(H.font('big', 15 * s), c.head, x + cw / 2, y + 13 * k, WHITE, a, 'c')
    local cy = y + 52 * k
    if not crash then
        text(H.font('big', 32 * s), fmt(c.pts * clamp(age / 0.8, 0, 1)), x + cw / 2, cy - 4 * k, YELLOW, a, 'c')
        text(H.font('body', 9 * s), string.format('%s  x %.2f', fmt(c.base), c.mult), x + cw / 2, cy + 40 * k, GRAY, a, 'c')
        cy = cy + 58 * k
    end
    local body = H.font('body', 10 * s)
    for i, it in ipairs(items) do
        local ra = a * clamp((age - 0.15 - 0.1 * i) / 0.15, 0, 1)
        box(x + 14 * k, cy, cw - 28 * k, row - 3 * k, 0xFFFFFF, 0.08 * ra, 6 * k)
        text(body, it.name, x + 24 * k, cy + 2 * k, WHITE, ra)
        text(body, '+' .. fmt(it.pts), x + cw - 24 * k, cy + 2 * k, YELLOW, ra, 'r')
        cy = cy + row
    end
    if #items > 0 then cy = cy + 8 * k end
    local stats = {{'AIR', string.format('%.1fs', c.air)}, {'HEIGHT', string.format('%dm', floor(c.height + 0.5))},
        {'DISTANCE', string.format('%dm', floor(c.dist + 0.5))}}
    local sw = (cw - 28 * k - 12 * k) / 3
    for i, v in ipairs(stats) do
        local sx = x + 14 * k + (i - 1) * (sw + 6 * k)
        box(sx, cy, sw, 44 * k, 0x000000, 0.45 * a, 8 * k)
        text(H.font('body', 8 * s), v[1], sx + sw / 2, cy + 4 * k, GRAY, a, 'c')
        text(H.font('big', 14 * s), v[2], sx + sw / 2, cy + 17 * k, WHITE, a, 'c')
    end
    cy = cy + 52 * k
    text(body, c.n > 1 and ('COMBO x' .. c.n .. '    TOTAL ' .. fmt(c.total)) or ('TOTAL ' .. fmt(c.total)), x + cw / 2, cy, ORANGE, a, 'c')
    cy = cy + 28 * k
    for _, n in ipairs(c.notes) do
        text(body, n, x + cw / 2, cy - 6 * k, GOLD, a, 'c')
        cy = cy + 20 * k
    end
    return x, y, cw, ph
end

H.widgets = {
    {name = 'SCORE', fn = score, x = 'scoreX', y = 'scoreY', s = 'scoreScale'},
    {name = 'COMBO', fn = comboHud, x = 'trickX', y = 'trickY', s = 'comboScale'},
    {name = 'BALANCE', fn = balance, x = 'arcX', y = 'arcY', s = 'balanceSize'},
    {name = 'AIR STATS', fn = airStats, x = 'liveX', y = 'liveY', s = 'liveScale'},
    {name = 'CALL-OUTS', fn = callouts, x = 'bannerX', y = 'bannerY', s = 'bannerScale'},
    {name = 'RESULT CARD', fn = result, x = 'cardX', y = 'cardY', s = 'cardScale'},
}

local function ready() return hudFont and type(renderDrawBox) == 'function' end

function H.draw(t)
    H.trim()
    H.dt = clamp(t - H.lastT, 0.001, 0.2)
    H.lastT = t
    if menu.editing and not menu.open then menu.editing = false end
    if menu.editing or not (on(C.hud.enabled) and ready()) then return end
    local w, h = getScreenResolution()
    for _, wd in ipairs(H.widgets) do wd.fn(t, w, h) end
end

-- layout editor: drag an element to move it, mouse wheel over it to resize
function H.editor(t)
    H.trim()
    local w, h = getScreenResolution()
    local u = ui.u
    H.dt = 0.016
    renderDrawBox(0, 0, w, h, menu.col(0.35, 0x000000))
    local hover, boxes = nil, {}
    for _, wd in ipairs(H.widgets) do
        local x, y, bw, bh = wd.fn(t, w, h, true)
        if x then
            boxes[wd] = {x - 6 * u, y - 6 * u, bw + 12 * u, bh + 12 * u}
            if menu.inside(unpack(boxes[wd])) then hover = wd end
        end
    end
    if menu.click and hover then H.grab = {wd = hover,
        dx = menu.mx - w * (tonumber(C.hud[hover.x]) or 0.5), dy = menu.my - h * (tonumber(C.hud[hover.y]) or 0.5)} end
    if not menu.down then
        if H.grab then H.grab = nil; saveConfig() end
    elseif H.grab then
        C.hud[H.grab.wd.x] = menu.round(clamp((menu.mx - H.grab.dx) / w, 0, 1))
        C.hud[H.grab.wd.y] = menu.round(clamp((menu.my - H.grab.dy) / h, 0, 0.95))
    end
    if hover and menu.wheel ~= 0 then
        C.hud[hover.s] = menu.round(clamp((tonumber(C.hud[hover.s]) or 1) + (menu.wheel > 0 and 0.05 or -0.05), 0.5, 2))
        menu.dirty = true
    end
    menu.wheel = 0
    for wd, b in pairs(boxes) do
        local sel = wd == hover or (H.grab and H.grab.wd == wd)
        local c = menu.col(sel and 1 or 0.45, sel and YELLOW or WHITE)
        renderDrawBox(b[1], b[2], b[3], 2, c); renderDrawBox(b[1], b[2] + b[4] - 2, b[3], 2, c)
        renderDrawBox(b[1], b[2], 2, b[4], c); renderDrawBox(b[1] + b[3] - 2, b[2], 2, b[4], c)
        menu.text(hudFont, string.format('%s  %d%%', wd.name, floor((tonumber(C.hud[wd.s]) or 1) * 100 + 0.5)),
            b[1], b[2] - textH(hudFont) - 2, sel and YELLOW or WHITE, 1)
    end
    menu.text(hudFontMid, 'DRAG to move  -  MOUSE WHEEL to resize', w / 2, h * 0.47, WHITE, 1, 'c')
    if menu.button(w / 2 - 130 * u, h * 0.52, 120 * u, 34 * u, 'DONE', true) then menu.editing = false; saveConfig() end
    if menu.button(w / 2 + 10 * u, h * 0.52, 120 * u, 34 * u, 'RESET', false) then
        for _, wd in ipairs(H.widgets) do
            for _, key in ipairs({wd.x, wd.y, wd.s}) do C.hud[key] = defaults.hud[key] end
        end
        saveConfig()
    end
    if on(C.menu.ownCursor) then menu.drawCursor() end
end
