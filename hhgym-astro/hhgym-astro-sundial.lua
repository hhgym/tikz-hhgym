-- hhgym-astro-sundial.lua -- Bibliothek sundial von hhgym-astro: Zifferblaetter,
-- Schattenwerfer, raeumliche Ansicht, Schattenstab, Umrechnung wahre Ortszeit - Zonenzeit
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
local K = require('hhgym-base')
local AS = require('hhgym-base-astro')
local O = require('hhgym-base-observe')
local TZ = require('hhgym-base-timezone')
local SD = require('hhgym-base-sundial')
local floor, abs, sin, cos, tan, rad, deg, sqrt, max, min = math.floor, math.abs, math.sin, math.cos, math.tan, math.rad, math.deg, math.sqrt, math.max, math.min

return function(A, H)
  local X = A._obs
  local L, fmtnum = X.L, X.fmtnum
  -- geschuetztes Leerzeichen als Befehl, da das Ergebnis mit festen Kategoriecodes gelesen wird
  local function guard(f)
    return X.guard(function(...) return (f(...):gsub("~", "\\nobreakspace{}")) end)
  end
  local function f3(x)
    local s = string.format("%.3f", x)
    return s == "-0.000" and "0.000" or s
  end
  local function pt(x, y) return "(" .. f3(x) .. "," .. f3(y) .. ")" end

  ---------------------------------------------------------------------------
  -- Angaben lesen
  ---------------------------------------------------------------------------
  local DIR = { n = 0, no = 45, ne = 45, o = 90, e = 90, so = 135, se = 135, s = 180, sw = 225, w = 270, nw = 315 }
  local function setup(reg, kind, spec, defsite)
    local m = K.parse(spec).map
    local site = X.siteof(m, reg, defsite)
    if m.lat then site.lat = K.eval(m.lat) end
    if m.lon then site.lon = K.eval(m.lon) end
    kind = K.trim(kind)
    if kind == "" then kind = "horizontal" end
    local fc = m.facing and DIR[K.trim(tostring(m.facing)):lower()]
    if m.facing and not fc then
      fc = K.eval(m.facing)
      if not fc then error("facing=" .. tostring(m.facing) .. " unbekannt", 0) end
      fc = (fc + X.azshift(m, reg)) % 360
    end
    local zone
    if m.zone then
      zone = TZ.zone(K.trim(tostring(m.zone)))
      if not zone then error("Zeitzone '" .. tostring(m.zone) .. "' unbekannt", 0) end
    elseif site.name == "Berlin" then zone = TZ.zone("Europe/Berlin")
    elseif site.tz ~= 0 then zone = TZ.zone(tostring(site.tz))
    else zone = TZ.zone(tostring(floor(site.lon / 15 + 0.5))) end
    return m, site, kind, fc, zone
  end
  local function dialof(site, kind, fc, m)
    local ok = { horizontal = 1, vertical = 1, equatorial = 1, polar = 1, plane = 1 }
    if not ok[kind] then error("Sonnenuhr '" .. kind .. "' unbekannt", 0) end
    return SD.dial(site.lat, kind, fc, m.tilt and K.eval(m.tilt))
  end
  local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII" }
  local function numeral(h, mode, add)
    h = (floor(h + 0.5) + (add or 0) - 1) % 24 + 1
    if mode == "roman" then return ROMAN[(h - 1) % 12 + 1] end
    return tostring(h)
  end
  -- Datum: "06-21", "21.6.", "2027-06-21"
  local function dateof(s, year)
    s = K.trim(s)
    local y, mo, d = s:match("^(%d%d%d%d)%-(%d+)%-(%d+)$")
    if not y then mo, d = s:match("^(%d+)%-(%d+)$") end
    if not mo then d, mo = s:match("^(%d+)%.%s*(%d+)%.?$") end
    if not mo then error("Datum '" .. s .. "' nicht lesbar", 0) end
    return AS.jd(tonumber(y or year), tonumber(mo), tonumber(d)) + 0.5
  end
  local function datetext(jd, lang)
    local _, mo, d = AS.caldate(jd)
    if lang == "de" then return floor(d) .. ".\\," .. mo .. "." end
    return X.MONTHS.en[mo] .. "~" .. floor(d)
  end
  -- Zeitpunkt "2027-07-01 15:00" in Zonenzeit -> UT
  local function moment(s, zone)
    s = K.trim(s)
    local ds, ts = s:match("^(%S+)[ T]+(%d+:?%d*:?%d*)$")
    if not ds then ds, ts = s, "12:00" end
    return TZ.toUT(zone, AS.parsejd(ds, ts, 12))
  end
  local function clock(h, sec)
    h = h % 24
    if sec then
      local t = floor(h * 3600 + 0.5) % 86400
      return string.format("%d:%02d:%02d", t // 3600, t % 3600 // 60, t % 60)
    end
    local t = floor(h * 60 + 0.5) % 1440
    return string.format("%d:%02d", t // 60, t % 60)
  end
  local function minsec(x)                                -- Minuten -> +3 min 12 s
    local s = floor(abs(x) * 60 + 0.5)
    return (x < 0 and "$-$" or "$+$") .. string.format("%d\\,min\\,%02d\\,s", s // 60, s % 60)
  end
  -- Stundenwinkel der Uhrzeit t auf dem Blatt
  local function hourangle(t, m, site, zone)
    if K.trim(tostring(m.time or "solar")) == "zone" then
      return 15 * (t - 12 - zone.std) + site.lon
    end
    return 15 * (t - 12)
  end
  local yearcache
  local function yeardata()
    if not yearcache then
      yearcache = {}
      for i = 0, 72 do
        local jd = AS.jd(2027, 1, 1) + 0.5 + i * 365.2422 / 72
        local _, dec = O.sunradec(jd)
        yearcache[i + 1] = { jd = jd, dec = dec, eot = O.eot(jd) }
      end
    end
    return yearcache
  end

  ---------------------------------------------------------------------------
  -- Zifferblatt
  ---------------------------------------------------------------------------
  local SYM = { "Widder", "Stier", "Zwillinge", "Krebs", "Löwe", "Jungfrau", "Waage", "Skorpion", "Schütze", "Steinbock", "Wassermann", "Fische" }
  local function datelines(m, lang, year)
    local s = K.trim(tostring(m.dates or "seasons"))
    if s == "none" or s == "false" then return {} end
    local e = SD.EPS
    if s == "seasons" or s == "true" then
      return { { e, L(lang, "21.\\,6.", "Jun~21") }, { 0, L(lang, "Tag-und-Nacht-Gleiche", "equinox") }, { -e, L(lang, "21.\\,12.", "Dec~21") } }
    end
    if s == "zodiac" then
      local z = SD.zodiac
      return { { z[4], L(lang, "21.\\,6.", "Jun~21") }, { z[3], L(lang, "21.\\,5. / 23.\\,7.", "May~21 / Jul~23") },
        { z[2], L(lang, "20.\\,4. / 23.\\,8.", "Apr~20 / Aug~23") }, { 0, L(lang, "20.\\,3. / 23.\\,9.", "Mar~20 / Sep~23") },
        { z[8], L(lang, "19.\\,2. / 23.\\,10.", "Feb~19 / Oct~23") }, { z[9], L(lang, "20.\\,1. / 22.\\,11.", "Jan~20 / Nov~22") },
        { z[10], L(lang, "21.\\,12.", "Dec~21") } }
    end
    local r = {}
    for x in s:gmatch("[^;]+") do
      local jd = dateof(x, year)
      local _, dec = O.sunradec(jd)
      r[#r + 1] = { dec, datetext(jd, lang) }
    end
    return r
  end
  -- Umriss: Kreis oder Rechteck um den Ursprung; liefert die Strecke bis zum Rand
  local function plate(m, R)
    local shape = K.trim(tostring(m.shape or "circle"))
    if shape == "circle" then
      return function(dx, dy, x0, y0)
        local b = x0 * dx + y0 * dy
        return -b + sqrt(max(0, b * b - x0 * x0 - y0 * y0 + R * R))
      end, function(x, y) return x * x + y * y <= R * R * 1.0001 end,
        "\\path[astro dial plate] (0,0) circle[radius=" .. f3(R) .. "];",
        "(0,0) circle[radius=" .. f3(R) .. "]"
    end
    local w, h = R, R
    if shape == "rectangle" then w = 1.35 * R end
    if m["plate width"] then w = K.eval(m["plate width"]) / 2 end
    if m["plate height"] then h = K.eval(m["plate height"]) / 2 end
    return function(dx, dy, x0, y0)
      local t = 1e9
      if abs(dx) > 1e-9 then t = min(t, ((dx > 0 and w or -w) - x0) / dx) end
      if abs(dy) > 1e-9 then t = min(t, ((dy > 0 and h or -h) - y0) / dy) end
      return t
    end, function(x, y) return abs(x) <= w * 1.0001 and abs(y) <= h * 1.0001 end,
      "\\path[astro dial plate] " .. pt(-w, -h) .. " rectangle " .. pt(w, h) .. ";",
      pt(-w, -h) .. " rectangle " .. pt(w, h), w, h
  end
  local function layout(d, m, R)
    -- Mitte des Blattes: beim Senkrechtblatt nach oben, sonst Ursprung; Nodushoehe g
    local g = m.nodus and K.eval(m.nodus)
    local cx, cy = 0, 0
    if d.kind == "vertical" or d.kind == "plane" then
      if d.centre then
        -- Polstab oben (Suedseite) oder unten (Nordseite)
        local up = d.centre[2] >= 0 and 1 or -1
        cx, cy = 0, up * 0.55 * R
        local sx = d.centre[1]
        if abs(d.substyle or 0) % 180 > 4 then cx = (sx > 0 and 1 or -1) * min(0.45, abs(sin(rad(d.substyle)))) * R end
      end
    elseif d.kind == "horizontal" then cy = (d.lat >= 0 and -0.35 or 0.35) * R end
    if m.centre then
      local a, b = tostring(m.centre):match("^%s*(%-?[%d%.]+)%s*[;,]%s*(%-?[%d%.]+)")
      if a then cx, cy = tonumber(a), tonumber(b) end
    end
    if not g then
      if d.centre then g = 0.95 * R / d:extent() else g = 0.45 * R end
      g = min(g, 0.6 * R)
    end
    if not d.centre then cx, cy = 0, 0 end
    -- Lotfusspunkt des Nodus
    local fx, fy = cx, cy
    if d.centre then fx, fy = cx - g * d.centre[1], cy - g * d.centre[2] end
    return g, cx, cy, fx, fy
  end
  local function hoursof(m)
    local a, b = tostring(m.hours or "4-20"):match("^%s*(%d+)%s*%-+%s*(%d+)")
    return tonumber(a) or 4, tonumber(b) or 20, m.step and K.eval(m.step) or 0.5
  end

  local function analemmatic(m, site, zone, lang, year)
    local R = K.eval(m.radius or "3.5")
    local lat = site.lat
    local out = { "\\begin{scope}" }
    local b = abs(sin(rad(lat))) * R
    out[#out + 1] = "\\draw[astro dial ellipse] (0,0) ellipse[x radius=" .. f3(R) .. ", y radius=" .. f3(b) .. "];"
    out[#out + 1] = "\\draw[astro dial axis] " .. pt(-R, 0) .. " -- " .. pt(R, 0) .. " " .. pt(0, -b) .. " -- " .. pt(0, b) .. ";"
    local h0, h1 = hoursof(m)
    local add = K.bool(m.summer, false) and 1 or 0
    local s = lat >= 0 and 1 or -1
    for h = h0, h1 do
      local Hh = hourangle(h, m, site, zone)
      -- nur Stunden mit Sonne am laengsten Tag
      local c = -tan(rad(lat)) * tan(rad(SD.EPS * s))
      if c <= -1 or abs(Hh) <= deg(math.acos(max(-1, min(1, c)))) + 0.01 then
        local p = SD.analemmatic(lat, Hh)
        local x, y = R * p[1], R * p[2] * s
        local q = sqrt(p[1] ^ 2 + (p[2] / abs(sin(rad(lat)))) ^ 2)
        local nx, ny = p[1] / q, p[2] * s / q
        out[#out + 1] = "\\path[astro dial hour point] " .. pt(x, y) .. " circle[radius=0.07];"
        if tostring(m.numbers or "arabic") ~= "none" then
          out[#out + 1] = "\\node[astro dial number] at " .. pt(x + 0.32 * nx, y + 0.32 * ny / max(0.5, abs(sin(rad(lat))))) .. " {" .. numeral(h, m.numbers, add) .. "};"
        end
      end
    end
    -- Datumsskala: Standort des Stabes
    local w = 0.16
    local top, bot = R * SD.analemmaticdate(lat, SD.EPS) , R * SD.analemmaticdate(lat, -SD.EPS)
    out[#out + 1] = "\\draw[astro dial scale] " .. pt(-w, bot) .. " rectangle " .. pt(w, top) .. " " .. pt(0, bot) .. " -- " .. pt(0, top) .. ";"
    for mo = 1, 12 do
      local _, dec = O.sunradec(AS.jd(year, mo, 1) + 0.5)
      local y = R * SD.analemmaticdate(lat, dec)
      -- erste Jahreshaelfte rechts, zweite links
      local sg = mo <= 6 and 1 or -1
      out[#out + 1] = "\\draw[astro dial scale] " .. pt(0, y) .. " -- " .. pt(sg * w, y) .. ";"
      local _, dm = O.sunradec(AS.jd(year, mo, 15) + 0.5)
      out[#out + 1] = "\\node[astro dial month,anchor=" .. (sg > 0 and "west" or "east") .. "] at " .. pt(sg * (w + 0.03), R * SD.analemmaticdate(lat, dm)) ..
        " {" .. (X.MONTHS[lang] or X.MONTHS.en)[mo] .. "};"
    end
    if m.shadow then
      local jd = moment(tostring(m.shadow), zone)
      local alt, az = O.altaz({ kind = "body", key = "sun" }, jd, site)
      local _, dec = O.sunradec(jd)
      if alt > 0 then
        local y0 = R * SD.analemmaticdate(lat, dec)
        local len = min(1.25 * R, 0.5 * R / tan(rad(alt)) + 0.6 * R)
        local dx, dy = -sin(rad(az)), -cos(rad(az))
        out[#out + 1] = "\\draw[astro dial shadow] " .. pt(0, y0) .. " -- " .. pt(len * dx, y0 + len * dy) .. ";"
        out[#out + 1] = "\\path[astro dial nodus] " .. pt(0, y0) .. " circle[radius=0.09];"
      end
    end
    out[#out + 1] = "\\node[astro dial compass] at " .. pt(0, max(b, 0) + 0.85) .. " {N};"
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end

  A.sundial = guard(function(reg, kindstr, spec, defsite, lang)
    local m, site, kind, fc, zone = setup(reg, kindstr, spec, defsite)
    local year = tonumber(m.year) or 2027
    if kind == "analemmatic" then return analemmatic(m, site, zone, lang, year) end
    local d = dialof(site, kind, fc, m)
    local R = K.eval(m.radius or "3.5")
    local edge, inside, body, clip = plate(m, R)
    local g, cx, cy, fx, fy = layout(d, m, R)
    local out = { "\\begin{scope}", body }
    local function Q(q) return fx + g * q[1], fy + g * q[2] end
    local function polyline(style, pts)
      -- pts: Punkte oder false (Luecke)
      local cur = {}
      local function flush()
        if #cur > 1 then out[#out + 1] = "\\draw[" .. style .. "] " .. table.concat(cur, " -- ") .. ";" end
        cur = {}
      end
      for _, p in ipairs(pts) do
        if p and abs(p[1]) < 200 and abs(p[2]) < 200 then cur[#cur + 1] = pt(p[1], p[2]) else flush() end
      end
      flush()
    end
    -- Datumslinien
    out[#out + 1] = "\\begin{scope}\\clip " .. clip .. ";"
    local labels = {}
    for _, dl in ipairs(datelines(m, lang, year)) do
      local pts, last = {}, nil
      for h = -180, 180, 2 do
        local q = d:at(h, dl[1], 1)
        if q then
          local x, y = Q(q)
          pts[#pts + 1] = { x, y }
          if inside(x, y) then last = { x, y, pts[#pts - 1] } end
        else pts[#pts + 1] = false end
      end
      polyline(abs(dl[1]) < 0.01 and "astro dial equinox" or "astro dial date", pts)
      if last and last[3] then
        labels[#labels + 1] = { last[1], last[2], dl[2], deg(math.atan(last[2] - last[3][2], last[1] - last[3][1])) }
      end
    end
    out[#out + 1] = "\\end{scope}"
    -- Stundenlinien
    local h0, h1, st = hoursof(m)
    local add = K.bool(m.summer, false) and 1 or 0
    local nummode = K.trim(tostring(m.numbers or "arabic"))
    local n = floor((h1 - h0) / st + 0.5)
    local lastnum
    for i = 0, n do
      local t = h0 + i * st
      local full = abs(t - floor(t + 0.5)) < 1e-6
      local Hh = hourangle(t, m, site, zone)
      local style = full and "astro dial hour" or "astro dial minor"
      if d.centre then
        local dir = d:hourline(Hh)
        if dir then
          local e = edge(dir[1], dir[2], cx, cy)
          if e > 0.02 * R then
            local a = full and min(0.12 * R, 0.5 * e) or (abs(t * 2 - floor(t * 2 + 0.5)) < 1e-6 and 0.86 or 0.93) * e
            out[#out + 1] = "\\draw[" .. style .. "] " .. pt(cx + a * dir[1], cy + a * dir[2]) .. " -- " .. pt(cx + e * dir[1], cy + e * dir[2]) .. ";"
            if full and nummode ~= "none" then
              local r = e + 0.28
              out[#out + 1] = "\\node[astro dial number] at " .. pt(cx + r * dir[1], cy + r * dir[2]) .. " {" .. numeral(t, nummode, add) .. "};"
            end
          end
        end
      else
        -- Polarblatt: parallele Linien zum Polstab
        local q = d:at(Hh, 0)
        if q then
          local x, y = Q(q)
          local px, py = d.pole[1] * d.e[1] + d.pole[2] * d.e[2] + d.pole[3] * d.e[3], d.pole[1] * d.u[1] + d.pole[2] * d.u[2] + d.pole[3] * d.u[3]
          if inside(x, y) then
            local e1, e2 = edge(px, py, x, y), edge(-px, -py, x, y)
            local x1, y1, x2, y2 = x + e1 * px, y + e1 * py, x - e2 * px, y - e2 * py
            if not full then local k = 0.08 x1, y1 = x2 + (x1 - x2) * k, y2 + (y1 - y2) * k end
            out[#out + 1] = "\\draw[" .. style .. "] " .. pt(x1, y1) .. " -- " .. pt(x2, y2) .. ";"
            if full and nummode ~= "none" and (not lastnum or abs(x2 - lastnum) > 0.24) then
              lastnum = x2
              out[#out + 1] = "\\node[astro dial number] at " .. pt(x2 - 0.28 * px, y2 - 0.28 * py) .. " {" .. numeral(t, nummode, add) .. "};"
            end
          end
        end
      end
    end
    -- Zeitgleichung: Achterschleifen fuer Zonenzeit bzw. mittlere Zeit
    if m.analemma then
      out[#out + 1] = "\\begin{scope}\\clip " .. clip .. ";"
      local list = {}
      if m.analemma == true or m.analemma == "true" then list = { 12 }
      elseif m.analemma == "all" then for h = h0, h1 do list[#list + 1] = h end
      else for x in tostring(m.analemma):gmatch("[%d%.]+") do list[#list + 1] = tonumber(x) end end
      for _, t in ipairs(list) do
        local a, b = {}, {}
        for _, y in ipairs(yeardata()) do
          local q = d:at(hourangle(t, m, site, zone) + y.eot / 4, y.dec, 1)
          local p = false
          if q then local x, z = Q(q) p = { x, z } end
          local rising = y.jd < AS.jd(2027, 6, 21) or y.jd > AS.jd(2027, 12, 21)
          if rising then a[#a + 1] = p else b[#b + 1] = p end
          if y.jd > AS.jd(2027, 12, 21) and y.jd < AS.jd(2027, 12, 27) then table.insert(b, p) end
        end
        -- Dezember bis Juni in einem Zug
        local r = {}
        for i, y in ipairs(yeardata()) do if y.jd > AS.jd(2027, 12, 21) then r[#r + 1] = table.remove(a) end end
        local seq = {}
        for i = #r, 1, -1 do seq[#seq + 1] = r[i] end
        for _, p in ipairs(a) do seq[#seq + 1] = p end
        seq[#seq + 1] = b[1]
        polyline("astro dial analemma rising", seq)
        polyline("astro dial analemma falling", b)
      end
      out[#out + 1] = "\\end{scope}"
    end
    for _, l in ipairs(labels) do
      if K.bool(m["date labels"], true) and inside(l[1], l[2]) then
        local a = l[4]
        if a > 90 then a = a - 180 elseif a < -90 then a = a + 180 end
        out[#out + 1] = "\\node[astro dial date label,anchor=" .. (abs(l[4]) <= 90 and "south east" or "south west") .. ",rotate=" .. f3(a) .. "] at " .. pt(l[1], l[2]) .. " {" .. l[3] .. "};"
      end
    end
    -- Schattenwerfer, in das Blatt geklappt
    if K.bool(m.gnomon, true) and d.centre and d.style < 89.9 then
      local sx, sy = fx - cx, fy - cy
      local s = sqrt(sx * sx + sy * sy)
      out[#out + 1] = "\\draw[astro dial substyle] " .. pt(cx, cy) .. " -- " .. pt(fx, fy) .. ";"
      if K.bool(m.fold, false) then
        local nx, ny = -sy / s, sx / s
        if d.kind == "vertical" and nx < 0 then nx, ny = -nx, -ny end
        out[#out + 1] = "\\path[astro dial fold] " .. pt(cx, cy) .. " -- " .. pt(fx, fy) .. " -- " .. pt(fx + g * nx, fy + g * ny) .. " -- cycle;"
      end
    end
    if d.centre then out[#out + 1] = "\\path[astro dial centre] " .. pt(cx, cy) .. " circle[radius=0.06];" end
    -- Schatten zu einem Zeitpunkt
    if m.shadow then
      local jd = moment(tostring(m.shadow), zone)
      local alt, az = O.altaz({ kind = "body", key = "sun" }, jd, site)
      local s = { cos(rad(alt)) * sin(rad(az)), cos(rad(alt)) * cos(rad(az)), sin(rad(alt)) }
      local q = d:shadow(s, 0.3)
      if q then
        local x, y = Q(q)
        out[#out + 1] = "\\begin{scope}\\clip " .. clip .. ";"
        if d.centre then out[#out + 1] = "\\draw[astro dial shadow] " .. pt(cx, cy) .. " -- " .. pt(max(-90, min(90, x)), max(-90, min(90, y))) .. ";"
        else
          local px, py = d.pole[2] * d.e[2] + d.pole[3] * d.e[3], d.pole[2] * d.u[2] + d.pole[3] * d.u[3]
          out[#out + 1] = "\\draw[astro dial shadow] " .. pt(x - 0.4 * R * px, y - 0.4 * R * py) .. " -- " .. pt(x + 0.4 * R * px, y + 0.4 * R * py) .. ";"
        end
        if K.bool(m["nodus mark"], true) then out[#out + 1] = "\\path[astro dial nodus] " .. pt(x, y) .. " circle[radius=0.07];" end
        out[#out + 1] = "\\end{scope}"
      end
    end
    if m.motto and m.motto ~= true then
      local my = (d.kind == "horizontal" and (d.lat >= 0 and -0.62 or 0.62) or -0.8) * R
      out[#out + 1] = "\\node[astro dial motto] at " .. pt(0, my) .. " {" .. tostring(m.motto) .. "};"
    end
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Schattenwerfer in wahrer Groesse (gleicher radius wie das Blatt)
  ---------------------------------------------------------------------------
  A.gnomon = guard(function(reg, kindstr, spec, defsite, lang)
    local m, site, kind, fc = setup(reg, kindstr, spec, defsite)
    local d = dialof(site, kind, fc, m)
    local R = K.eval(m.radius or "3.5")
    local g = layout(d, m, R)
    if not d.centre or d.style > 89.9 then
      return "\\node[astro dial number] {" .. L(lang, "Stab senkrecht zum Blatt, Höhe ", "rod perpendicular to the dial, height ") .. fmtnum(g, 2, lang) .. "\\,cm};"
    end
    local b = g / tan(rad(d.style))
    local out = { "\\begin{scope}", "\\path[astro gnomon] (0,0) -- " .. pt(b, 0) .. " -- " .. pt(b, g) .. " -- cycle;" }
    if K.bool(m.tab, true) then
      out[#out + 1] = "\\path[astro gnomon tab] (0,0) -- (0.3,-0.45) -- " .. pt(b - 0.1, -0.45) .. " -- " .. pt(b, 0) .. " -- cycle;"
      out[#out + 1] = "\\node[astro gnomon label] at " .. pt(b / 2 + 0.1, -0.22) .. " {" .. L(lang, "Klebelasche", "glue tab") .. "};"
    end
    local r = min(1, 0.4 * b)
    out[#out + 1] = "\\draw[astro gnomon angle] " .. pt(r, 0) .. " arc[start angle=0, end angle=" .. f3(d.style) .. ", radius=" .. f3(r) .. "];"
    out[#out + 1] = "\\node[astro gnomon label,anchor=west] at " .. pt((r + 0.05) * cos(rad(d.style / 2)), r * sin(rad(d.style / 2))) .. " {$" .. fmtnum(d.style, 1, lang) .. "^\\circ$};"
    out[#out + 1] = "\\draw[astro gnomon dimension] " .. pt(b + 0.25, 0) .. " -- node[astro gnomon label,right] {" .. fmtnum(g, 2, lang) .. "\\,cm} " .. pt(b + 0.25, g) .. ";"
    out[#out + 1] = "\\draw[astro gnomon dimension] (0,-0.65) -- node[astro gnomon label,below] {" .. fmtnum(b, 2, lang) .. "\\,cm} " .. pt(b, -0.65) .. ";"
    out[#out + 1] = "\\node[astro gnomon label,anchor=south east,rotate=" .. f3(d.style) .. "] at " .. pt(b, g) .. " {" .. L(lang, "Polstab", "style") .. "};"
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Raeumliche Ansicht: Blatt, Polstab, Schatten, Sonnenstrahl
  ---------------------------------------------------------------------------
  A.sundialview = guard(function(reg, kindstr, spec, defsite, lang)
    local m, site, kind, fc, zone = setup(reg, kindstr, spec, defsite)
    local d = dialof(site, kind, fc, m)
    local R = K.eval(m.radius or "2.5")
    local va, ve = tostring(m.view or ""):match("(%-?[%d%.]+)[^%d%-%.]+(%-?[%d%.]+)")
    va, ve = tonumber(va), tonumber(ve)
    if not va then
      ve = 28
      va = kind == "horizontal" and 215 or (d.facing + (kind == "equatorial" and 55 or 30))
      if site.lat < 0 and kind == "horizontal" then va = 35 end
    end
    local sa, ca, se, ce = sin(rad(va)), cos(rad(va)), sin(rad(ve)), cos(rad(ve))
    local function P3(p) return pt(-p[1] * ca + p[2] * sa, p[3] * ce - (p[1] * sa + p[2] * ca) * se) end
    local g, cx, cy, fx, fy = layout(d, m, R)
    local function W(x, y, z)
      z = z or 0
      return { x * d.e[1] + y * d.u[1] + z * d.n[1], x * d.e[2] + y * d.u[2] + z * d.n[2], x * d.e[3] + y * d.u[3] + z * d.n[3] }
    end
    local function P(x, y, z) return P3(W(x, y, z)) end
    local edge, _, _, _, pw, ph = plate(m, R)
    local out = { "\\begin{scope}" }
    -- Boden mit Himmelsrichtungen
    local low = 0
    for _, c in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do low = min(low, W(c[1] * R, c[2] * R)[3]) end
    if kind == "horizontal" then low = -0.05 elseif tostring(m.shape or "") ~= "square" and tostring(m.shape or "") ~= "rectangle" then low = low * 0.75 end
    if K.bool(m.ground, true) then
      local k = 1.45 * R
      out[#out + 1] = "\\path[astro dial ground] " .. P3({ -k, -k, low }) .. " -- " .. P3({ k, -k, low }) .. " -- " .. P3({ k, k, low }) .. " -- " .. P3({ -k, k, low }) .. " -- cycle;"
      for _, q in ipairs({ { 0, 1, "N" }, { 0, -1, "S" }, { 1, 0, L(lang, "O", "E") }, { -1, 0, "W" } }) do
        out[#out + 1] = "\\node[astro dial compass] at " .. P3({ q[1] * 1.3 * R, q[2] * 1.3 * R, low }) .. " {" .. q[3] .. "};"
      end
    end
    local ring = {}
    if pw then ring = { P(-pw, -ph), P(pw, -ph), P(pw, ph), P(-pw, ph) } end
    for i = 0, pw and -1 or 71 do
      local a = rad(5 * i)
      local e = edge(cos(a), sin(a), 0, 0)
      ring[#ring + 1] = P(e * cos(a), e * sin(a))
    end
    out[#out + 1] = "\\path[astro dial plate] " .. table.concat(ring, " -- ") .. " -- cycle;"
    local h0, h1 = hoursof(m)
    local nummode = K.trim(tostring(m.numbers or "arabic"))
    for t = h0, h1 do
      local dir = d:hourline(hourangle(t, m, site, zone))
      if dir then
        local e = edge(dir[1], dir[2], cx, cy)
        out[#out + 1] = "\\draw[astro dial hour] " .. P(cx + 0.1 * e * dir[1], cy + 0.1 * e * dir[2]) .. " -- " .. P(cx + 0.86 * e * dir[1], cy + 0.86 * e * dir[2]) .. ";"
        if nummode ~= "none" then
          out[#out + 1] = "\\node[astro dial small number] at " .. P(cx + 0.93 * e * dir[1], cy + 0.93 * e * dir[2]) .. " {" .. numeral(t, nummode, K.bool(m.summer, false) and 1 or 0) .. "};"
        end
      elseif not d.centre then
        local q = d:at(hourangle(t, m, site, zone), 0)
        if q and abs(g * q[1]) < 0.95 * R then
          local x = fx + g * q[1]
          local e1, e2 = edge(0, 1, x, 0), edge(0, -1, x, 0)
          out[#out + 1] = "\\draw[astro dial hour] " .. P(x, 0.85 * e1) .. " -- " .. P(x, -0.85 * e2) .. ";"
        end
      end
    end
    -- Schatten und Strahl
    local jd = moment(tostring(m.shadow or "2027-06-21 15:00"), zone)
    local alt, az = O.altaz({ kind = "body", key = "sun" }, jd, site)
    local s = { cos(rad(alt)) * sin(rad(az)), cos(rad(alt)) * cos(rad(az)), sin(rad(alt)) }
    local q = d:shadow(s, 0.3)
    local tip = P(fx, fy, g)
    if q then
      local x, y = fx + g * q[1], fy + g * q[2]
      if d.centre then
        local dx, dy = x - cx, y - cy
        local r = sqrt(dx * dx + dy * dy)
        local e = min(r, edge(dx / r, dy / r, cx, cy))
        if d.style < 89.9 then
          local lf = sqrt((fx - cx) ^ 2 + (fy - cy) ^ 2)
          if e >= r then out[#out + 1] = "\\path[astro dial shadow area] " .. P(cx, cy) .. " -- " .. P(fx, fy) .. " -- " .. P(x, y) .. " -- cycle;" end
        end
        out[#out + 1] = "\\draw[astro dial shadow] " .. P(cx, cy) .. " -- " .. P(cx + e * dx / r, cy + e * dy / r) .. ";"
        if e >= r then out[#out + 1] = "\\draw[astro dial ray] " .. P(x, y) .. " -- " .. tip .. ";" end
      end
    end
    -- Polstab und seine Stuetze
    if d.centre then
      if d.style < 89.9 then
        out[#out + 1] = "\\path[astro dial gnomon] " .. P(cx, cy) .. " -- " .. P(fx, fy) .. " -- " .. tip .. " -- cycle;"
      else out[#out + 1] = "\\draw[astro dial rod] " .. P(cx, cy, -0.5 * g) .. " -- " .. tip .. ";" end
      out[#out + 1] = "\\draw[astro dial rod] " .. P(cx, cy) .. " -- " .. tip .. ";"
      if K.bool(m.axis, kind ~= "vertical") then
        local w = W(fx, fy, g)
        local k = 0.45 * R
        out[#out + 1] = "\\draw[astro dial pole axis] " .. tip .. " -- " .. P3({ w[1] + k * d.pole[1], w[2] + k * d.pole[2], w[3] + k * d.pole[3] }) ..
          " node[astro dial compass,above] {" .. L(lang, "zum Himmelspol", "to the celestial pole") .. "};"
      end
    else
      out[#out + 1] = "\\draw[astro dial rod] " .. P(0, -0.6 * R, g) .. " -- " .. P(0, 0.6 * R, g) .. " " .. P(0, -0.55 * R) .. " -- " .. P(0, -0.55 * R, g) .. " " .. P(0, 0.55 * R) .. " -- " .. P(0, 0.55 * R, g) .. ";"
      if q then
        local x = fx + g * q[1]
        if abs(x) < 0.95 * R then out[#out + 1] = "\\draw[astro dial shadow] " .. P(x, -0.6 * R) .. " -- " .. P(x, 0.6 * R) .. ";" end
      end
    end
    if q and K.bool(m.sun, true) then
      local w = W(fx, fy, g)
      local k = 1.1 * R
      out[#out + 1] = "\\draw[astro dial ray] " .. tip .. " -- " .. P3({ w[1] + k * s[1], w[2] + k * s[2], w[3] + k * s[3] }) .. ";"
      out[#out + 1] = "\\path[astro dial sun] " .. P3({ w[1] + k * s[1], w[2] + k * s[2], w[3] + k * s[3] }) .. " circle[radius=0.2];"
    end
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Schattenstab: Bahnen der Schattenspitze, Stundenpunkte, Indischer Kreis
  ---------------------------------------------------------------------------
  A.shadowstick = guard(function(reg, spec, defsite, lang)
    local m, site, _, _, zone = setup(reg, "horizontal", spec, defsite)
    local d = SD.dial(site.lat, "horizontal")
    local year = tonumber(m.year) or 2027
    local g = K.eval(m.height or "1")
    local R = K.eval(m.radius or "4")
    local out = { "\\begin{scope}", "\\begin{scope}\\clip (0,0) circle[radius=" .. f3(R) .. "];" }
    local s = site.lat >= 0 and 1 or -1                   -- Sueden (Sonne) unten
    if m.dates == nil then m.dates = "06-21; 04-20; 03-20; 01-20; 12-21" end
    local labels = {}
    local h0, h1 = hoursof(m)
    for _, dl in ipairs(datelines(m, lang, year)) do
      local pts = {}
      for h = -170, 170, 2 do
        local q = d:at(h, dl[1], 1.5)
        if q and abs(q[1] * g) < 3 * R and abs(q[2] * g) < 3 * R then pts[#pts + 1] = pt(g * q[1], g * q[2]) end
      end
      if #pts > 1 then out[#out + 1] = "\\draw[astro stick path] " .. table.concat(pts, " -- ") .. ";" end
      if K.bool(m["hour points"], true) then
        for t = h0, h1 do
          local q = d:at(hourangle(t, m, site, zone), dl[1], 1.5)
          if q then out[#out + 1] = "\\path[astro stick hour] " .. pt(g * q[1], g * q[2]) .. " circle[radius=0.045];" end
        end
      end
      local q = d:at(0, dl[1], 1.5)
      if q and abs(g * q[2]) < R then labels[#labels + 1] = "\\node[astro stick label] at " .. pt(0, g * q[2]) .. " {" .. dl[2] .. "};" end
    end
    out[#out + 1] = "\\end{scope}"
    out[#out + 1] = "\\draw[astro stick frame] (0,0) circle[radius=" .. f3(R) .. "];"
    out[#out + 1] = "\\draw[astro stick axis] " .. pt(0, -R) .. " -- " .. pt(0, R) .. " " .. pt(-R, 0) .. " -- " .. pt(R, 0) .. ";"
    for _, q in ipairs({ { 0, 1, "N" }, { 0, -1, "S" }, { 1, 0, L(lang, "O", "E") }, { -1, 0, "W" } }) do
      out[#out + 1] = "\\node[astro dial compass] at " .. pt(q[1] * (R + 0.25), q[2] * (R + 0.25)) .. " {" .. q[3] .. "};"
    end
    if K.bool(m["hour labels"], true) and K.bool(m["hour points"], true) then
      -- Uhrzeiten an der Bahn mit dem laengsten Bogen im Bild: erste Datumslinie
      local dl = datelines(m, lang, year)[1]
      for t = h0, h1 do
        local q = d:at(hourangle(t, m, site, zone), dl[1], 1.5)
        if q and (g * q[1]) ^ 2 + (g * q[2]) ^ 2 < (0.93 * R) ^ 2 then
          out[#out + 1] = "\\node[astro stick hour label,anchor=" .. (q[2] * s < 0 and "north" or (s > 0 and "north" or "south")) .. "] at " .. pt(g * q[1], g * q[2]) .. " {" .. numeral(t, m.numbers) .. "};"
        end
      end
    end
    if K.bool(m.circle, false) or tonumber(m.circle) then
      -- Indischer Kreis: gleich lange Schatten vor und nach Mittag
      local dl = datelines(m, lang, year)[1]
      local r = tonumber(m.circle) or 1.6 * g * abs(d:at(0, dl[1])[2])
      local lo, hi = 0, 100
      while hi - lo > 0.001 do
        local c = (lo + hi) / 2
        local q = d:at(c, dl[1])
        if q and g * sqrt(q[1] ^ 2 + q[2] ^ 2) < r then lo = c else hi = c end
      end
      local p, q = d:at(-lo, dl[1]), d:at(lo, dl[1])
      out[#out + 1] = "\\draw[astro stick circle] (0,0) circle[radius=" .. f3(r) .. "];"
      out[#out + 1] = "\\draw[astro stick construction] (0,0) -- " .. pt(g * p[1], g * p[2]) .. " (0,0) -- " .. pt(g * q[1], g * q[2]) .. " " .. pt(g * p[1], g * p[2]) .. " -- " .. pt(g * q[1], g * q[2]) .. ";"
      out[#out + 1] = "\\path[astro dial nodus] " .. pt(g * p[1], g * p[2]) .. " circle[radius=0.07] " .. pt(g * q[1], g * q[2]) .. " circle[radius=0.07];"
    end
    out[#out + 1] = "\\path[astro stick foot] (0,0) circle[radius=0.08];"
    if K.bool(m["date labels"], true) then for _, l in ipairs(labels) do out[#out + 1] = l end end
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Tabelle der Stundenlinien und Werte
  ---------------------------------------------------------------------------
  A.sundialtable = guard(function(reg, kindstr, spec, defsite, lang)
    local m, site, kind, fc, zone = setup(reg, kindstr, spec, defsite)
    local h0, h1 = hoursof(m)
    local st = m.step and K.eval(m.step) or 1
    local rows = {}
    local zt = K.trim(tostring(m.time or "solar")) == "zone"
    local head = (zt and L(lang, "Zonenzeit", "Zone time") or L(lang, "wahre Ortszeit", "Solar time")) .. "&" .. L(lang, "Stundenwinkel", "Hour angle")
    local d
    if kind == "analemmatic" then head = head .. "&$x/a$&$y/a$"
    else
      d = dialof(site, kind, fc, m)
      head = head .. "&" .. (d.centre and L(lang, "Winkel der Linie", "Line angle") or L(lang, "Abstand/$g$", "Distance/$g$"))
    end
    for i = 0, floor((h1 - h0) / st + 0.5) do
      local t = h0 + i * st
      local Hh = hourangle(t, m, site, zone)
      local row = clock(t) .. "&$" .. fmtnum(Hh, 1, lang) .. "^\\circ$"
      if kind == "analemmatic" then
        local c = -tan(rad(site.lat)) * tan(rad(SD.EPS * (site.lat >= 0 and 1 or -1)))
        if c <= -1 or abs(Hh) <= deg(math.acos(min(1, c))) then
          local p = SD.analemmatic(site.lat, Hh)
          rows[#rows + 1] = row .. "&$" .. fmtnum(p[1], 3, lang) .. "$&$" .. fmtnum(p[2], 3, lang) .. "$"
        end
      elseif d.centre then
        local dir = d:hourline(Hh)
        local noon = d:hourline(0)
        if dir then
          local ref = noon and deg(math.atan(noon[1], noon[2])) or ((d.kind == "vertical" and d.centre[2] >= 0) and 180 or 0)
          local a = (deg(math.atan(dir[1], dir[2])) - ref + 180) % 360 - 180
          if (d.kind == "vertical" or d.kind == "plane" or d.kind == "equatorial") and abs(ref) > 90 then a = -a end
          if site.lat < 0 and d.kind == "horizontal" then a = -a end
          rows[#rows + 1] = row .. "&$" .. fmtnum(a, 1, lang) .. "^\\circ$"
        end
      else
        local q = d:at(Hh, 0)
        if q then rows[#rows + 1] = row .. "&$" .. fmtnum(q[1], 3, lang) .. "$" end
      end
    end
    local cols = kind == "analemmatic" and "rrrr" or "rrr"
    return "\\begin{tabular}{@{}" .. cols .. "@{}}\\hline " .. head .. "\\\\\\hline " .. table.concat(rows, "\\\\ ") .. "\\\\\\hline\\end{tabular}"
  end)
  A.sundialvalue = guard(function(reg, kindstr, spec, defsite, lang)
    local p = K.parse(spec)
    local field = p.order[1] and p.order[1].v == nil and p.order[1].k or "style"
    local m, site, kind, fc, zone = setup(reg, kindstr, spec, defsite)
    if field == "correction" then return minsec(4 * (site.lon - 15 * zone.std)) end
    local d = dialof(site, kind, fc, m)
    if field == "style" then return "$" .. fmtnum(d.style, 1, lang) .. "^\\circ$" end
    if field == "substyle" then
      local a = d.substyle or 0
      if d.centre and d.centre[2] > 0 then a = (a + 360) % 360 - 180 end
      return "$" .. fmtnum(a, 1, lang) .. "^\\circ$"
    end
    if field == "nodus" then
      local g = layout(d, m, K.eval(m.radius or "3.5"))
      return fmtnum(g, 2, lang) .. "\\,cm"
    end
    error("Feld '" .. field .. "' unbekannt", 0)
  end)

  ---------------------------------------------------------------------------
  -- Umrechnung Zonenzeit <-> wahre Ortszeit
  ---------------------------------------------------------------------------
  local function solartime(jd, site, zone)
    local off, dst, ab = TZ.offset(zone, jd)
    local e = O.eot(jd)
    local ut = (jd + 0.5) % 1 * 24
    return { off = off, dst = dst, ab = ab, eot = e, ut = ut, lon = site.lon / 15, zone = (ut + off) % 24,
      mean = (ut + site.lon / 15) % 24, true_ = (ut + site.lon / 15 + e / 60) % 24 }
  end
  A.solartime = guard(function(reg, date, spec, defsite, lang)
    local p = K.parse(spec)
    local field = p.order[1] and p.order[1].v == nil and p.order[1].k or "true"
    local _, site, _, _, zone = setup(reg, "", spec, defsite)
    local jd
    if field == "zone" or field == "clock" then
      -- gegebene wahre Ortszeit -> Zonenzeit
      local ds, ts = K.trim(date):match("^(%S+)[ T]+(%S+)$")
      if not ds then ds, ts = K.trim(date), "12:00" end
      local w = AS.parsejd(ds, ts, 12)
      jd = w - site.lon / 360
      for _ = 1, 3 do jd = w - site.lon / 360 - O.eot(jd) / 1440 end
      return clock(solartime(jd, site, zone).zone)
    end
    jd = moment(date, zone)
    local s = solartime(jd, site, zone)
    if field == "true" then return clock(s.true_) end
    if field == "mean" then return clock(s.mean) end
    if field == "ut" then return clock(s.ut) end
    if field == "eot" then return minsec(s.eot) end
    if field == "correction" then return minsec(60 * (s.lon - s.off) + s.eot) end
    if field == "hourangle" then return "$" .. fmtnum(15 * (s.true_ - 12), 1, lang) .. "^\\circ$" end
    error("Feld '" .. field .. "' unbekannt", 0)
  end)
  A.solartimesteps = guard(function(reg, date, spec, defsite, lang)
    local _, site, _, _, zone = setup(reg, "", spec, defsite)
    local s = solartime(moment(date, zone), site, zone)
    local r = { L(lang, "Uhrzeit", "Clock time") .. " (" .. TZ.text(s.off) .. ")&" .. clock(s.zone, true) }
    if s.dst then r[#r + 1] = L(lang, "$-$ Sommerzeit", "$-$ daylight saving time") .. "&$-$1:00:00" end
    local lk = 4 * (site.lon - 15 * (s.off - (s.dst and s.off - zone.std or 0)))
    r[#r + 1] = L(lang, "$+$ Längenkorrektur $4\\,\\mathrm{min}\\cdot(", "$+$ longitude correction $4\\,\\mathrm{min}\\cdot(") .. fmtnum(site.lon, 2, lang) .. "-" .. fmtnum(15 * zone.std, 0, lang) .. ")$&" .. minsec(lk)
    r[#r + 1] = "\\hline " .. L(lang, "mittlere Ortszeit", "Local mean time") .. "&" .. clock(s.mean, true)
    r[#r + 1] = L(lang, "$+$ Zeitgleichung", "$+$ equation of time") .. "&" .. minsec(s.eot)
    r[#r + 1] = "\\hline\\textbf{" .. L(lang, "wahre Ortszeit", "Apparent solar time") .. "}&\\textbf{" .. clock(s.true_, true) .. "}"
    return "\\begin{tabular}{@{}lr@{}}" .. table.concat(r, "\\\\ ") .. "\\end{tabular}"
  end)
end
