-- ===================== best stunt photo =====================
-- Everything hangs off menu.photo, so this adds NO new top-level locals (Lua allows 200 per scope).
-- A jump is captured at the top of its arc into pending.jpg. When the score is known (on landing) the
-- picture is either kept as a new best or deleted.
menu.photo = {want = false, shot = nil, toast = nil, fov = nil, warned = false}

-- the full path of the photo folder
function menu.photo.dir()
    local f = tostring(C.photo.folder):gsub('/', '\\'):gsub('\\+$', '')
    if f:match('^%a:') or f:match('^\\\\') then return f end
    return getWorkingDirectory() .. '\\' .. f
end

-- creates the folder, parents included
function menu.photo.makeDir(dir)
    if doesDirectoryExist(dir) then return true end
    local path = dir:match('^\\\\[^\\]+\\[^\\]+') or ''
    for part in dir:sub(#path + 1):gmatch('[^\\]+') do
        path = (path == '') and part or (path .. '\\' .. part)
        if not path:match('^%a:$') and not doesDirectoryExist(path) then createDirectory(path) end
    end
    return doesDirectoryExist(dir)
end

-- changes the folder, but only if it can really be written to
function menu.photo.setFolder(text)
    local f = tostring(text or ''):gsub('^[%s"]+', ''):gsub('[%s"]+$', '')
    if f == '' or f:find('[\r\n<>|?*;]') then return false end
    local old = C.photo.folder
    C.photo.folder = f
    local ok, good = pcall(function()
        local dir = menu.photo.dir()
        if not menu.photo.makeDir(dir) then return false end
        local test = io.open(dir .. '\\stuntcam_test.tmp', 'w')
        if not test then return false end
        test:close()
        os.remove(dir .. '\\stuntcam_test.tmp')
        return true
    end)
    if not (ok and good) then C.photo.folder = old; return false end
    saveConfig()
    return true
end

-- how far the camera should zoom in for this vehicle (1 = not at all)
function menu.photo.zoomFactor(car)
    if not (on(C.photo.zoom) and car and doesVehicleExist(car)) or type(cameraSetLerpFov) ~= 'function'
        or type(convert3DCoordsToScreen) ~= 'function' or not isPointOnScreen then return 1 end
    local x, y, z = getCarCoordinates(car)
    if not isPointOnScreen(x, y, z, 1.0) then return 1 end
    local sw, sh = getScreenResolution()
    local cx, cy = convert3DCoordsToScreen(x, y, z)
    local radius = 0 -- on-screen size of 3 m around the vehicle
    for _, o in ipairs({{3, 0, 0}, {0, 3, 0}, {0, 0, 3}}) do
        local px, py = convert3DCoordsToScreen(x + o[1], y + o[2], z + o[3])
        radius = math.max(radius, math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2))
    end
    if radius < 1 then return 1 end
    local zoom = math.min((tonumber(C.photo.zoomFill) or 0.55) * sh / (2 * radius), tonumber(C.photo.maxZoom) or 3)
    -- the zoom goes into the middle of the screen: don't push an off-centre vehicle out of the picture
    zoom = math.min(zoom, 0.35 * sw / math.max(1, math.abs(cx - sw / 2)), 0.35 * sh / math.max(1, math.abs(cy - sh / 2)))
    return math.max(1, zoom)
end

-- holds the zoomed FOV frame by frame, then eases back
function menu.photo.stepFov(t)
    local F = menu.photo.fov
    if not F then return end
    local k = clamp((t - F.t0) / F.dur, 0, 1)
    F.cur = F.from + (F.to - F.from) * k
    pcall(cameraSetLerpFov, F.cur, F.cur, 1000, true)
    if F.back and k >= 1 then menu.photo.fov = nil end
end

function menu.photo.unzoom(t)
    local F = menu.photo.fov
    if F and not F.back then
        menu.photo.fov = {from = F.cur, cur = F.cur, to = F.normal, normal = F.normal, t0 = t, dur = 0.2, back = true}
    end
end

-- where the small copy of a photo lives
function menu.photo.thumbOf(path)
    return (path:gsub('([^\\]+)$', 'thumbs\\%1'))
end

-- the small copy if there is one, else the photo itself (photos from before this version)
function menu.photo.preview(path)
    local thumb = menu.photo.thumbOf(path)
    if doesFileExist(thumb) or (doesFileExist(path) and menu.photo.makeThumb(path)) then return thumb end
    return path
end

-- moves a photo together with its small copy
function menu.photo.move(from, to)
    local P = menu.photo
    local ok = os.rename(from, to)
    if ok then
        os.remove(P.thumbOf(to))
        os.rename(P.thumbOf(from), P.thumbOf(to))
    end
    return ok
end

-- saves the finished frame as a JPG through Direct3D 9 (only call from onD3DPresent)
function menu.photo.capture(path)
    if not ffi then return false, 'ffi not available' end
    local P = menu.photo
    if not P.d3dx then
        pcall(ffi.cdef, 'long __stdcall D3DXSaveSurfaceToFileA(const char*, int, void*, void*, void*);')
        P.d3dx = ffi.load('d3dx9_25.dll')
    end
    local dev = ffi.cast('void*', type(getD3DDevicePtr) == 'function' and getD3DDevicePtr() or 0xC97C28)
    if type(getD3DDevicePtr) ~= 'function' then dev = ffi.cast('void**', dev)[0] end
    P.types = P.types or {} -- parse each signature once: a new C type per photo is never freed
    local function method(obj, index, sig)
        local ct = P.types[sig]
        if not ct then ct = ffi.typeof and ffi.typeof(sig) or sig; P.types[sig] = ct end
        return ffi.cast(ct, ffi.cast('void***', obj)[0][index])
    end
    local function release(obj) method(obj, 2, 'unsigned long(__stdcall*)(void*)')(obj) end

    local back = ffi.new('void*[1]')
    if method(dev, 18, 'long(__stdcall*)(void*, unsigned, unsigned, int, void**)')(dev, 0, 0, 0, back) ~= 0 then
        return false, 'no back buffer'
    end
    local desc = ffi.new('unsigned int[8]') -- [0] format, [6] width, [7] height
    method(back[0], 12, 'long(__stdcall*)(void*, void*)')(back[0], desc)
    -- copy into a plain surface first, so it also works with anti-aliasing on
    local copy = ffi.new('void*[1]')
    local ok, err = false, 'could not copy the frame'
    if method(dev, 28, 'long(__stdcall*)(void*, unsigned, unsigned, int, int, unsigned long, int, void**, void*)')(
            dev, desc[6], desc[7], desc[0], 0, 0, 0, copy, nil) == 0 then
        if method(dev, 34, 'long(__stdcall*)(void*, void*, void*, void*, void*, int)')(
                dev, back[0], nil, copy[0], nil, 0) == 0 then
            local fullW, fullH = tonumber(desc[6]), tonumber(desc[7])
            -- writes the copied frame as a JPG, shrunk to 'width' if that is narrower; returns the D3D result
            local function write(file, width)
                if width >= fullW then return P.d3dx.D3DXSaveSurfaceToFileA(file, 1, copy[0], nil, nil) end
                local small = ffi.new('void*[1]')
                local hr = method(dev, 28, 'long(__stdcall*)(void*, unsigned, unsigned, int, int, unsigned long, int, void**, void*)')(
                    dev, width, math.floor(width * fullH / fullW), desc[0], 0, 0, 0, small, nil)
                if hr ~= 0 then return hr end
                hr = method(dev, 34, 'long(__stdcall*)(void*, void*, void*, void*, void*, int)')(dev, copy[0], nil, small[0], nil, 2)
                if hr == 0 then hr = P.d3dx.D3DXSaveSurfaceToFileA(file, 1, small[0], nil, nil) end
                release(small[0])
                return hr
            end
            local hr = write(path, fullW)
            if hr ~= 0 then -- usually memory: give back our own pictures and try again, then at half size
                P.freeTexture(); P.freeThumbs(); collectgarbage()
                hr = write(path, fullW)
                if hr ~= 0 then
                    hr = write(path, math.floor(fullW / 2))
                    if hr == 0 then msg('low on memory: this photo was saved at half size') end
                end
            end
            ok = hr == 0
            err = string.format('could not write the file (error 0x%08X)', tonumber(hr) % 4294967296)
            if ok then -- a small copy for the popup and gallery, so they never load full-size pictures
                local thumb = P.thumbOf(path)
                P.makeDir(thumb:match('^(.*)\\'))
                os.remove(thumb)
                write(thumb, math.min(640, fullW - 1))
            end
        end
        release(copy[0])
    end
    release(back[0])
    collectgarbage() -- free this shot's temporary data now, not at some later point
    return ok, err
end

function menu.photo.loadToast(path)
    local P = menu.photo
    P.freeTexture()
    local tex
    if type(renderLoadTextureFromFile) == 'function' then
        local ok, res = pcall(renderLoadTextureFromFile, P.preview(path))
        if ok then tex = res end
    end
    P.toast = {t0 = now(), tex = tex}
    return P.toast
end

function menu.photo.present()
    local P = menu.photo
    if not P.want then return end
    P.want = false
    if not P.shot then return end
    local ran, ok, err = pcall(function()
        local dir = P.dir()
        if not P.makeDir(dir) then return false, 'cannot create the folder ' .. dir end
        P.shot.dir = dir
        os.remove(dir .. '\\pending.jpg')
        return P.capture(dir .. '\\pending.jpg')
    end)
    if ran and ok then
        P.shot.ready = true
        playSound('snap')
        -- the picture flies from full screen into the corner (starts after the grab, so it is not in it)
        P.shot.toast = P.loadToast(P.shot.dir .. '\\pending.jpg')
    else -- say it every time, with the reason
        msg('stunt photo failed: ' .. tostring(ran and err or ok))
    end
    P.unzoom(now())
end

-- ---------- the list of saved photos (index.txt in the photo folder) ----------
function menu.photo.entries(dir)
    local P = menu.photo
    dir = dir or P.dir()
    if P.list and P.listDir == dir then return P.list end
    local list = {}
    local f = io.open(dir .. '\\index.txt', 'r')
    if f then
        for line in f:lines() do
            local name, pts, kind, date, air, height, names =
                line:match('^([^\t]+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t\r]*)')
            if name and doesFileExist(dir .. '\\' .. name) then
                list[#list + 1] = {name = name, pts = tonumber(pts) or 0, kind = kind, date = date,
                    air = tonumber(air) or 0, height = tonumber(height) or 0, names = names}
            end
        end
        f:close()
    elseif C.photo.file ~= 'none' and doesFileExist(dir .. '\\' .. tostring(C.photo.file)) then
        -- the single best photo of the previous version
        list[1] = {name = C.photo.file, pts = tonumber(C.photo.best) or 0, kind = 'top', date = '', air = 0, height = 0, names = ''}
    end
    P.list, P.listDir = list, dir
    return list
end

function menu.photo.store(dir)
    local f = io.open(dir .. '\\index.txt', 'w')
    if not f then msg('could not write the photo list in ' .. dir); return end
    for _, e in ipairs(menu.photo.entries(dir)) do
        f:write(string.format('%s\t%d\t%s\t%s\t%.1f\t%.1f\t%s\n', e.name, e.pts, e.kind, e.date, e.air, e.height, e.names))
    end
    f:close()
end

-- place a score would take among the automatic photos, or nil if it doesn't make the top list
function menu.photo.rank(pts, dir)
    if pts <= 0 then return nil end
    local place = 1
    for _, e in ipairs(menu.photo.entries(dir)) do
        if e.kind == 'top' and e.pts >= pts then place = place + 1 end
    end
    return place <= (tonumber(C.photo.topCount) or 5) and place or nil
end

function menu.photo.resetRanking()
    local dir = menu.photo.dir()
    for _, e in ipairs(menu.photo.entries(dir)) do
        if e.kind == 'top' then e.kind = 'old' end
    end
    C.photo.best, C.photo.file = 0, 'none'
    menu.photo.store(dir)
    saveConfig()
end

-- ---------- caption strip and thumbnails (GDI+, part of Windows) ----------
function menu.photo.startGdi()
    local P = menu.photo
    if not P.gdi then
        pcall(ffi.cdef, [[
            typedef struct { uint32_t v; void* cb; int noThread; int noCodecs; } SC_GdipInput;
            typedef struct { uint32_t a; uint16_t b, c; uint8_t d[8]; } SC_CLSID;
            typedef struct { float x, y, w, h; } SC_RectF;
            int __stdcall GdiplusStartup(uintptr_t*, const SC_GdipInput*, void*);
            int __stdcall GdipLoadImageFromFile(const uint16_t*, void**);
            int __stdcall GdipGetImageWidth(void*, uint32_t*);
            int __stdcall GdipGetImageHeight(void*, uint32_t*);
            int __stdcall GdipGetImageGraphicsContext(void*, void**);
            int __stdcall GdipCreateSolidFill(uint32_t, void**);
            int __stdcall GdipFillRectangle(void*, void*, float, float, float, float);
            int __stdcall GdipCreateFontFamilyFromName(const uint16_t*, void*, void**);
            int __stdcall GdipCreateFont(void*, float, int, int, void**);
            int __stdcall GdipDrawString(void*, const uint16_t*, int, void*, const SC_RectF*, void*, void*);
            int __stdcall GdipSaveImageToFile(void*, const uint16_t*, const SC_CLSID*, void*);
            int __stdcall GdipDeleteFont(void*);
            int __stdcall GdipDeleteFontFamily(void*);
            int __stdcall GdipDeleteBrush(void*);
            int __stdcall GdipDeleteGraphics(void*);
            int __stdcall GdipDisposeImage(void*);
            int __stdcall GdipGetImageThumbnail(void*, uint32_t, uint32_t, void**, void*, void*);
        ]])
        local lib = ffi.load(ffi.os == 'Windows' and 'gdiplus.dll' or 'gdiplus')
        local token = ffi.new('uintptr_t[1]')
        assert(lib.GdiplusStartup(token, ffi.new('SC_GdipInput', 1), nil) == 0, 'GDI+ did not start')
        P.gdi = lib
    end
end

local function wide(str)
    local w = ffi.new('uint16_t[?]', #str + 1)
    for i = 1, #str do w[i - 1] = str:byte(i) end
    return w
end

-- photos from before thumbnails existed would be loaded full size (many MB each): make the small copy once
function menu.photo.makeThumb(path)
    local P = menu.photo
    local thumb = P.thumbOf(path)
    local ran = pcall(function()
        P.startGdi()
        local gp = P.gdi
        P.makeDir(thumb:match('^(.*)\\'))
        local img, small = ffi.new('void*[1]'), ffi.new('void*[1]')
        assert(gp.GdipLoadImageFromFile(wide(path), img) == 0)
        local wv, hv = ffi.new('uint32_t[1]'), ffi.new('uint32_t[1]')
        gp.GdipGetImageWidth(img[0], wv); gp.GdipGetImageHeight(img[0], hv)
        local ok = gp.GdipGetImageThumbnail(img[0], 640, math.floor(640 * tonumber(hv[0]) / tonumber(wv[0])), small, nil, nil) == 0
        if ok then
            local jpeg = ffi.new('SC_CLSID', 0x557CF401, 0x1A04, 0x11D3, {0x9A, 0x73, 0x00, 0x00, 0xF8, 0x1E, 0xF3, 0x2E})
            gp.GdipSaveImageToFile(small[0], wide(thumb), jpeg, nil)
            gp.GdipDisposeImage(small[0])
        end
        gp.GdipDisposeImage(img[0])
    end)
    return ran and doesFileExist(thumb)
end

-- memory report for /stuntcam memory
function menu.photo.memory()
    local fonts, thumbs = 0, 0
    for _ in pairs(menu.hud.fonts) do fonts = fonts + 1 end
    for _, tex in pairs(menu.photo.thumbs or {}) do if tex then thumbs = thumbs + 1 end end
    local text = string.format('script memory %.1f MB, HUD fonts %d, pictures loaded %d', collectgarbage('count') / 1024,
        fonts, thumbs + ((menu.photo.toast and menu.photo.toast.tex) and 1 or 0))
    local ok, free = pcall(function()
        pcall(ffi.cdef, [[
            typedef struct { uint32_t len, load; uint64_t totalPhys, availPhys, totalPage, availPage,
                totalVirtual, availVirtual, availExtended; } SC_MEMSTAT;
            int __stdcall GlobalMemoryStatusEx(SC_MEMSTAT*);
        ]])
        local st = ffi.new('SC_MEMSTAT')
        st.len = ffi.sizeof('SC_MEMSTAT')
        assert(ffi.C.GlobalMemoryStatusEx(st) ~= 0)
        return string.format(' | game has %d of %d MB address space free', tonumber(st.availVirtual / 1048576),
            tonumber(st.totalVirtual / 1048576))
    end)
    msg(text .. (ok and free or ''))
end
function menu.photo.caption(path, e)
    if not (on(C.photo.caption) and ffi) then return end
    local P = menu.photo
    local ran, err = pcall(function()
        P.startGdi()
        local gp = P.gdi
        local function check(code, what) assert(code == 0, what .. ' failed (' .. tostring(code) .. ')') end
        local img, gfx, back, white, fam, font = ffi.new('void*[1]'), ffi.new('void*[1]'), ffi.new('void*[1]'),
            ffi.new('void*[1]'), ffi.new('void*[1]'), ffi.new('void*[1]')
        check(gp.GdipLoadImageFromFile(wide(path), img), 'load')
        local ok, why = pcall(function()
            local wv, hv = ffi.new('uint32_t[1]'), ffi.new('uint32_t[1]')
            gp.GdipGetImageWidth(img[0], wv); gp.GdipGetImageHeight(img[0], hv)
            local w, h = tonumber(wv[0]), tonumber(hv[0])
            local strip = h * 0.09
            check(gp.GdipGetImageGraphicsContext(img[0], gfx), 'draw')
            gp.GdipCreateSolidFill(0xB0000000, back)
            gp.GdipCreateSolidFill(0xFFFFFFFF, white)
            gp.GdipFillRectangle(gfx[0], back[0], 0, h - strip, w, strip)
            check(gp.GdipCreateFontFamilyFromName(wide('Arial'), nil, fam), 'font')
            check(gp.GdipCreateFont(fam[0], strip * 0.34, 1, 2, font), 'font') -- bold, size in pixels
            local lines = {e.names ~= '' and e.names or 'STUNT',
                string.format('%d points    %.1fs air    %dm high', e.pts, e.air, math.floor(e.height + 0.5))}
            for n, line in ipairs(lines) do
                local rect = ffi.new('SC_RectF', w * 0.015, h - strip + strip * (0.08 + (n - 1) * 0.45), w * 0.97, strip * 0.45)
                gp.GdipDrawString(gfx[0], wide(line), -1, font[0], rect, nil, white[0])
            end
            local jpeg = ffi.new('SC_CLSID', 0x557CF401, 0x1A04, 0x11D3, {0x9A, 0x73, 0x00, 0x00, 0xF8, 0x1E, 0xF3, 0x2E})
            check(gp.GdipSaveImageToFile(img[0], wide(path .. '.tmp'), jpeg, nil), 'save')
        end)
        if font[0] ~= nil then gp.GdipDeleteFont(font[0]) end
        if fam[0] ~= nil then gp.GdipDeleteFontFamily(fam[0]) end
        if back[0] ~= nil then gp.GdipDeleteBrush(back[0]) end
        if white[0] ~= nil then gp.GdipDeleteBrush(white[0]) end
        if gfx[0] ~= nil then gp.GdipDeleteGraphics(gfx[0]) end
        gp.GdipDisposeImage(img[0]) -- releases the file
        assert(ok, why)
        os.remove(path)
        assert(os.rename(path .. '.tmp', path), 'rename failed')
    end)
    if not ran and not P.capWarned then
        P.capWarned = true
        msg('photo caption failed (photo saved without it): ' .. tostring(err))
    end
end

-- ---------- saving ----------
-- moves a temporary picture to its final name, adds the caption and lists it
function menu.photo.save(dir, source, e, kind)
    local P = menu.photo
    local list = P.entries(dir)
    local stamp = os.date('%Y%m%d_%H%M%S')
    local name, n = string.format('stunt_%s_%d.jpg', stamp, e.pts), 1
    while doesFileExist(dir .. '\\' .. name) do
        n = n + 1
        name = string.format('stunt_%s_%d_%d.jpg', stamp, e.pts, n)
    end
    if not P.move(source, dir .. '\\' .. name) then msg('stunt photo could not be saved'); return nil end
    P.caption(dir .. '\\' .. name, e)
    e.name, e.kind = name, kind
    list[#list + 1] = e
    P.store(dir)
    return name
end

-- not saved: hold on to it as "last.jpg" until the next stunt, so the key can still keep it
function menu.photo.stash(dir, e)
    local P = menu.photo
    os.remove(dir .. '\\last.jpg')
    P.last = P.move(dir .. '\\pending.jpg', dir .. '\\last.jpg') and {dir = dir, entry = e} or nil
    local T = P.toast
    if P.last and T then T.state, T.outAt = 'last', math.max(now(), T.t0 + 0.5) + 4 end
end

function menu.photo.showSaved(dir, name, e, state)
    local T = menu.photo.loadToast(dir .. '\\' .. name)
    T.state, T.pts, T.name = state, e.pts, name
    T.outAt = T.t0 + (tonumber(C.photo.toastTime) or 5.0)
end

-- the key (P): keep the photo of the last stunt even though it is not a top one
function menu.photo.hotkey()
    local P = menu.photo
    local vk = tonumber(C.photo.key) or 0x50
    if menu.open or vk <= 0 or type(isKeyJustPressed) ~= 'function' or not isKeyJustPressed(vk) then return end
    if type(sampIsChatInputActive) == 'function' and sampIsChatInputActive() then return end
    if type(sampIsDialogActive) == 'function' and sampIsDialogActive() then return end
    if P.shot then -- still in the air
        P.shot.keep = true
        msg('this stunt photo will be kept')
    elseif P.last then
        local last = P.last
        P.last = nil
        local name = P.save(last.dir, last.dir .. '\\last.jpg', last.entry, 'kept')
        if name then playSound('snap'); P.showSaved(last.dir, name, last.entry, 'kept') end
    else
        msg('no unsaved stunt photo to keep')
    end
end

function menu.photo.discard()
    local P = menu.photo
    local shot = P.shot
    if not shot then return end
    P.shot, P.want = nil, false
    P.unzoom(now())
    if not shot.ready then return end
    local e = {pts = 0, air = 0, height = 0, names = '', date = os.date('%Y-%m-%d %H:%M')}
    if shot.keep then
        local name = P.save(shot.dir, shot.dir .. '\\pending.jpg', e, 'kept')
        if name then P.showSaved(shot.dir, name, e, 'kept') end
    else
        P.stash(shot.dir, e)
    end
end

-- once per frame: zooms in and takes the picture
function menu.photo.tick(t)
    local P = menu.photo
    P.stepFov(t)
    P.hotkey()
    local page = menu.open and menu.pages and menu.pages[menu.tab]
    if P.thumbs and not (page and page.gallery) then P.freeThumbs() end
    local flying = (active and stunt and not landedAt and not crashAt and not splashAt)
        or (af.on and not af.landedAt)
    if not (active or af.on) then P.discard(); return end
    if P.shot and P.shot.zooming then
        if not flying then P.discard()
        elseif t - P.shot.zt >= 0.2 then P.shot.zooming, P.want = false, true end
        return
    end
    if not on(C.photo.enabled) or not flying or vel.z > 0.5 then return end -- wait for the top of the arc
    if active then
        -- give the stunt camera a moment to settle; replaces a shot taken before it cut in
        if t - camStart < 0.2 or (P.shot and P.shot.cam) then return end
    else
        -- no stunt camera: only jumps with a real trick (not every kerb hop)
        if P.shot or t - af.t0 < 0.4 or not hasRealTrick()
            or af.peak < (tonumber(C.airtricks.minHeight) or 2.0) then return end
    end
    local car = trackedCar
    if not active then car = storeCarCharIsInNoSave(PLAYER_PED) end
    P.shot = {cam = active and true or false, ready = false, keep = P.shot and P.shot.keep}
    local zoom = P.zoomFactor(car)
    P.shot.zooming, P.shot.zt = true, t -- short lead-in even without zoom, so the screen is clean in time
    if zoom <= 1.05 then return end
    local normal, cur = 70.0, nil
    if active then
        normal = tonumber(C.camera.fovTo) or 70.0
        local k = (t - camStart) * 1000 / (tonumber(C.camera.fovTime) or 450)
        if on(C.camera.fovPunch) and k < 1 then
            local from = tonumber(C.camera.fovFrom) or 88.0
            cur = from + (normal - from) * k
        end
    end
    if active and stunt and stunt.mode == 'vi' then normal = tonumber(C.camera.viFov) or 55.0; cur = normal end
    cur = cur or normal
    local target = math.deg(2 * math.atan(math.tan(math.rad(cur) / 2) / zoom))
    P.fov = {from = cur, cur = cur, to = target, normal = normal, t0 = t, dur = 0.15}
    P.stepFov(t)
end

-- hides the radar, game HUD, SA-MP chat and text callouts, or puts them back exactly as they were
function menu.photo.setHidden(hide)
    local P = menu.photo
    if hide == (P.saved ~= nil) then return end
    local saved = P.saved or {}
    if hide then
        P.saved = saved
        if type(clearPrints) == 'function' then pcall(clearPrints) end
        if ffi then
            pcall(function()
                local hud, radar = ffi.cast('uint8_t*', 0xBA6769), ffi.cast('uint8_t*', 0xBA676C)
                saved.hud, saved.radar = hud[0], radar[0]
                hud[0], radar[0] = 0, 2
            end)
        end
        if type(sampGetChatDisplayMode) == 'function' and type(sampSetChatDisplayMode) == 'function' then
            pcall(function() saved.chat = sampGetChatDisplayMode(); sampSetChatDisplayMode(0) end)
        end
    else
        P.saved = nil
        if saved.hud then
            pcall(function()
                ffi.cast('uint8_t*', 0xBA6769)[0] = saved.hud
                ffi.cast('uint8_t*', 0xBA676C)[0] = saved.radar
            end)
        end
        if saved.chat then pcall(sampSetChatDisplayMode, saved.chat) end
    end
end

-- true while the screen has to stay clean for a picture
function menu.photo.clean()
    local P = menu.photo
    local hide = (on(C.photo.cleanShot) and (P.shot and (P.shot.zooming or P.want))) and true or false
    P.setHidden(hide)
    return hide
end

function menu.photo.freeTexture()
    local T = menu.photo.toast
    if T and T.tex and type(renderReleaseTexture) == 'function' then pcall(renderReleaseTexture, T.tex) end
    menu.photo.toast = nil
end

-- the score is in: save it if it makes the top list (or the key was pressed), otherwise hold on to it
function menu.photo.commit(pts, info)
    local P = menu.photo
    local shot = P.shot
    if not (shot and shot.ready) then P.discard(); return end
    P.shot = nil
    P.unzoom(now())
    pts = math.floor(tonumber(pts) or 0)
    local e = {pts = pts, air = info.air or 0, height = info.height or 0,
        names = tostring(info.names or ''):gsub('[\t\r\n]', ' '), date = os.date('%Y-%m-%d %H:%M')}
    local place = P.rank(pts, shot.dir)
    if not (place or shot.keep) then P.stash(shot.dir, e); return end
    local name = P.save(shot.dir, shot.dir .. '\\pending.jpg', e, place and 'top' or 'kept')
    if not name then return end
    P.last = nil
    if place == 1 then C.photo.best, C.photo.file = pts, name; saveConfig() end
    P.showSaved(shot.dir, name, e, place and ('#' .. place) or 'kept')
    if not place then playSound('snap') end
end

-- ---------- gallery (PHOTOS tab of the menu) ----------
function menu.photo.freeThumbs()
    for _, tex in pairs(menu.photo.thumbs or {}) do
        if tex and type(renderReleaseTexture) == 'function' then pcall(renderReleaseTexture, tex) end
    end
    menu.photo.thumbs = nil
end

function menu.photo.delete(name)
    local P = menu.photo
    local dir = P.dir()
    local list = P.entries(dir)
    for i, e in ipairs(list) do
        if e.name == name then
            os.remove(dir .. '\\' .. name)
            os.remove(P.thumbOf(dir .. '\\' .. name))
            table.remove(list, i)
            break
        end
    end
    if C.photo.file == name then C.photo.best, C.photo.file = 0, 'none' end
    P.freeThumbs()
    P.store(dir)
    saveConfig()
end

function menu.photo.gallery(x, y, w, h)
    local P = menu.photo
    local u, dir = ui.u, P.dir()
    local list = P.entries(dir)
    if #list == 0 then
        menu.text(hudFontMid, 'No photos yet - land a stunt!', x, y + 8 * u, GRAY, 1)
        return
    end
    local pages = math.ceil(#list / 4)
    local page = clamp(P.page or 1, 1, pages)
    local shown = {}
    local sw, sh = getScreenResolution()
    local cellW, cellH = (w - 10 * u) / 2, (h - 36 * u) / 2
    local textRows = 2 * textH(hudFont) + 6 * u
    local th = math.min(cellH - textRows - 6 * u, cellW * sh / sw)
    local tw = th * sw / sh
    P.thumbs = P.thumbs or {}
    for k = 1, 4 do
        local e = list[#list - (page - 1) * 4 - k + 1] -- newest first
        if e then
            local cx, cy = x + ((k - 1) % 2) * (cellW + 10 * u), y + math.floor((k - 1) / 2) * cellH
            shown[e.name] = true
            if P.thumbs[e.name] == nil then
                local ok, tex = false, nil
                if type(renderLoadTextureFromFile) == 'function' then ok, tex = pcall(renderLoadTextureFromFile, P.preview(dir .. '\\' .. e.name)) end
                P.thumbs[e.name] = ok and tex or false
            end
            menu.box(cx, cy, tw, th, 0x000000, 0.6)
            if P.thumbs[e.name] then renderDrawTexture(P.thumbs[e.name], cx, cy, tw, th, 0, menu.col(1, 0xFFFFFF)) end
            local tag = (e.kind == 'top' and 'TOP') or (e.kind == 'kept' and 'KEPT') or 'OLD'
            menu.text(hudFont, fmt(e.pts) .. ' pts  ' .. tag, cx, cy + th + 2 * u, e.kind == 'top' and GOLD or WHITE, 1)
            menu.text(hudFont, e.date, cx, cy + th + 2 * u + textH(hudFont), GRAY, 1)
            local armed = P.confirm and P.confirm.name == e.name and now() - P.confirm.t < 3
            local bw = 80 * u
            if menu.button(cx + cellW - bw, cy + th + 4 * u, bw, 26 * u, armed and 'SURE?' or 'DELETE', armed) then
                if armed then
                    P.confirm = nil
                    P.delete(e.name)
                    return
                end
                P.confirm = {name = e.name, t = now()}
            end
        end
    end
    for name, tex in pairs(P.thumbs) do -- only the visible page stays in video memory
        if not shown[name] then
            if tex and type(renderReleaseTexture) == 'function' then pcall(renderReleaseTexture, tex) end
            P.thumbs[name] = nil
        end
    end
    local by = y + h - 28 * u
    if menu.button(x, by, 90 * u, 26 * u, 'NEWER', false) then page = math.max(1, page - 1) end
    if menu.button(x + w - 90 * u, by, 90 * u, 26 * u, 'OLDER', false) then page = math.min(pages, page + 1) end
    menu.text(hudFont, string.format('page %d / %d  (%d photos)', page, pages, #list), x + w / 2, by + 4 * u, GRAY, 1, 'c')
    P.page = page
end

-- like an iPhone screenshot: flash, shrink into the bottom left, then swipe off to the left
function menu.photo.draw(t)
    local P = menu.photo
    local T = P.toast
    if not T or type(renderDrawBox) ~= 'function' then return end
    local w, h = getScreenResolution()
    local u, age = ui.u, t - T.t0
    local k = clamp((age - 0.12) / 0.4, 0, 1)
    local e = 1 - (1 - k) ^ 3
    local tw = 260 * u
    local th = tw * h / w
    local capH = (hudFont and hudFontMid) and (textH(hudFontMid) + textH(hudFont) + 12 * u) or 0
    local fx, fy = 16 * u, h * (1 - (tonumber(C.photo.toastBottom) or 0.27)) - th - capH
    local out = T.outAt and clamp((t - T.outAt) / 0.25, 0, 1) or 0
    if out >= 1 then P.freeTexture(); return end
    local x = fx * e - out * out * (fx + tw + 20 * u)
    local y, rw, rh = fy * e, w + (tw - w) * e, h + (th - h) * e
    local b = 4 * u * e
    menu.box(x - b, y - b, rw + 2 * b, rh + 2 * b, 0xFFFFFF, 1)
    if T.tex and type(renderDrawTexture) == 'function' then
        renderDrawTexture(T.tex, x, y, rw, rh, 0, menu.col(1, 0xFFFFFF))
    else
        menu.box(x, y, rw, rh, 0x0E0F14, 1)
    end
    if k >= 1 and capH > 0 then
        local cy = y + rh + b
        menu.rrect(x - b, cy, rw + 2 * b, capH, 0x0E0F14, 0.92)
        local key = menu.keyName(C.photo.key)
        local head = 'PHOTO TAKEN'
        if T.state == 'kept' then head = 'PHOTO KEPT'
        elseif T.state == 'last' then head = 'NOT SAVED'
        elseif T.state then head = 'TOP SHOT ' .. T.state end
        local sub = 'press ' .. key .. ' to keep it'
        if T.state and T.state ~= 'last' then sub = fmt(T.pts) .. ' points - saved' end
        menu.text(hudFontMid, head, x + 4 * u, cy + 4 * u, (T.state and T.state ~= 'last') and GOLD or WHITE, 1)
        menu.text(hudFont, sub, x + 4 * u, cy + 6 * u + textH(hudFontMid), GRAY, 1)
    end
    local flash = 1 - age / 0.3
    if flash > 0 and on(C.photo.flash) then renderDrawBox(0, 0, w, h, menu.col(0.85 * flash * flash, 0xFFFFFF)) end
end
