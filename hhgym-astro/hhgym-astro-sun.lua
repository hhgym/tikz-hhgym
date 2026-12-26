-- hhgym-astro-sun.lua -- Bibliothek sky von hhgym-astro: Sonnenstandsdiagramm,
-- Zeitgleichung, Analemma, Tageslaenge, Sonnenzeiten ueber das Jahr.
-- Rechnungen in hhgym-base-observe (Sonne nach VSOP87, Nutation, Aberration).
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
local K = require('hhgym-base')
local AS = require('hhgym-base-astro')
local O = require('hhgym-base-observe')
local floor, abs = math.floor, math.abs

return function(A, H)
  local X = A._obs
  local guard, L, f3, fmtnum = X.guard, X.L, X.f3, X.fmtnum
  local COLORS, DASH = X.COLORS, X.DASH
  local SUN = { kind = "body", key = "sun" }

  local function yearof(s)
    return tonumber(K.trim(tostring(s)):match("^(%-?%d+)")) or 2027
  end
  -- Liste "a; b, c" -> Eintraege
  local function items(s)
    local out = {}
    for x in tostring(s or ""):gmatch("[^;]+") do
      x = K.trim(x)
      if x ~= "" then out[#out + 1] = x end
    end
    return out
  end
  -- Datum im Jahr: "06-21", "21.6.", "2027-06-21", "summer"
  local SPECIAL = { winter = { 12, 21 }, summer = { 6, 21 }, spring = { 3, 20 }, autumn = { 9, 23 },
    winteranfang = { 12, 21 }, sommeranfang = { 6, 21 }, fruehlingsanfang = { 3, 20 }, herbstanfang = { 9, 23 } }
  local function dayof(s, year)
    s = K.trim(s)
    local sp = SPECIAL[s:lower()]
    if sp then return AS.jd(year, sp[1], sp[2]) end
    local y, mo, d = s:match("^(%d%d%d%d)%-(%d+)%-(%d+)$")
    if y then return AS.jd(tonumber(y), tonumber(mo), tonumber(d)) end
    mo, d = s:match("^(%d+)%-(%d+)$")
    if mo then return AS.jd(year, tonumber(mo), tonumber(d)) end
    d, mo = s:match("^(%d+)%.%s*(%d+)%.?$")
    if d then return AS.jd(year, tonumber(mo), tonumber(d)) end
    error("Datum '" .. s .. "' nicht lesbar", 0)
  end
  local function shortdate(jd, lang)
    local _, mo, d = AS.caldate(jd)
    if lang == "de" then return string.format("%d.\\,%d.", floor(d), mo) end
    local ml = X.MONTHS.en
    return ml[mo] .. "~" .. floor(d)
  end
  local function hm(hours, lang)
    if not hours then return "--" end
    local mins = floor(hours * 60 + 0.5)
    return string.format("%d\\,h\\,%02d\\,min", floor(mins / 60), mins % 60)
  end
  -- Ort oder Breite: "berlin", "lat=60", "60", "13.4,52.5"
  local function placeof(spec, reg, lang)
    local lat = spec:match("^lat%s*=%s*(%-?[%d%.]+)$") or spec:match("^(%-?[%d%.]+)$")
    if lat then
      lat = tonumber(lat)
      return { name = "$\\varphi=" .. fmtnum(lat, abs(lat) % 1 == 0 and 0 or 1, lang) .. "^\\circ$",
        lon = 0, lat = lat, h = 0, tz = 0 }
    end
    return O.site(spec, reg)
  end
  -- Europaeische Sommerzeit: letzter Sonntag im Maerz 1 UT bis letzter Sonntag im Oktober 1 UT
  local function lastsunday(year, mo)
    local j = AS.jd(year, mo, 31)
    local dow = floor(j + 1.5) % 7      -- 0 = Sonntag
    return j - dow
  end
  local function dstoffset(jd, mode)
    if mode ~= "eu" then return 0 end
    local y = AS.caldate(jd)
    local a = lastsunday(y, 3) + 1 / 24
    local b = lastsunday(y, 10) + 1 / 24
    return (jd >= a and jd < b) and 1 or 0
  end

  ---------------------------------------------------------------------------
  -- Werte
  ---------------------------------------------------------------------------
  A.sunvalue = guard(function(reg, date, field, defsite, lang)
    local site = O.site(defsite, reg)
    local jd = A.jdof(date)
    field = K.trim(field or "eot")
    if field == "eot" or field == "eotraw" then
      local d0 = floor(jd + 0.5) - 0.5
      local tt = (jd - d0 > 1e-9) and jd or (d0 + 0.5)
      local e = O.eot(tt)
      if field == "eotraw" then return f3(e) end
      local sgn = e < 0 and "$-$" or "$+$"
      local s = floor(abs(e) * 60 + 0.5)
      return sgn .. string.format("%d\\,min\\,%02d\\,s", floor(s / 60), s % 60)
    end
    local ev = O.sunevents(jd, site)
    if field == "daylength" then return hm(ev.length, lang) end
    if field == "daylengthraw" then return f3(ev.length) end
    if field == "noon" then return X.clock(ev.transit, site.tz, true) end
    if field == "altitude" then return fmtnum(ev.altitude, 1, lang) .. "\\textdegree" end
    if field == "declination" then
      local _, dec = O.sunradec(ev.transit)
      return "$" .. fmtnum(dec, 1, lang):gsub("^%-", "-") .. "^\\circ$"
    end
    if field == "sunrise" or field == "sunset" then
      local v = ev[field == "sunrise" and "rise" or "set"]
      if not v then return ev.always and L(lang, "Polartag", "midnight sun") or L(lang, "Polarnacht", "polar night") end
      return X.clock(v, site.tz, true)
    end
    error("Feld '" .. field .. "' unbekannt", 0)
  end)

  ---------------------------------------------------------------------------
  -- Sonnenstandsdiagramm: Hoehe ueber Azimut fuer einzelne Tage mit Stundenlinien
  ---------------------------------------------------------------------------
  local COMPASS = { de = { "N", "NO", "O", "SO", "S", "SW", "W", "NW" },
    en = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" } }
  local function azaxis(site, lang)
    local c = site.lat >= 0 and 180 or 0
    local function x(az) return (az - c + 180) % 360 end
    local pos, lab = {}, {}
    local cl = COMPASS[lang] or COMPASS.en
    for i = 0, 8 do
      local xx = i * 45
      local az = (xx - 180 + c) % 360
      pos[#pos + 1] = xx
      lab[#lab + 1] = cl[floor(az / 45 + 0.5) % 8 + 1] .. (lang == "de" and "" or "")
    end
    return x, pos, lab
  end
  local function horizon(spec, shift)
    local pts = {}
    for a, h in tostring(spec):gmatch("(%-?[%d%.]+)%s*:%s*(%-?[%d%.]+)") do
      pts[#pts + 1] = { (tonumber(a) + shift) % 360, tonumber(h) }
    end
    if #pts == 0 then return nil end
    table.sort(pts, function(p, q) return p[1] < q[1] end)
    return function(az)
      az = az % 360
      local n = #pts
      for i = 1, n do
        local p, q = pts[i], pts[i % n + 1]
        local a1, a2 = p[1], q[1]
        if i == n then a2 = a2 + 360 end
        local aa = az
        if aa < a1 and i == n then aa = aa + 360 end
        if aa >= a1 and aa <= a2 then
          if a2 == a1 then return p[2] end
          return p[2] + (q[2] - p[2]) * (aa - a1) / (a2 - a1)
        end
      end
      return pts[1][2]
    end
  end

  A.sunpath = guard(function(reg, yearstr, spec, defsite, lang)
    local m = K.parse(spec).map
    local site = X.siteof(m, reg, defsite)
    local year = yearof(yearstr)
    local hours = K.trim(tostring(m.hours or "solar"))
    local dlist = items(K.stripbraces(tostring(m.dates or
      "12-21; 1-20; 2-20; 3-20; 4-20; 5-21; 6-21")))
    local days = {}
    for _, s in ipairs(dlist) do days[#days + 1] = dayof(s, year) end
    local xof, pos, lab = azaxis(site, lang)
    local W = m.width or "12cm"
    local Hh = m.height or "7cm"
    -- Tageskurven
    local curves, maxalt, minx, maxx = {}, 0, 360, 0
    for i, d in ipairs(days) do
      local ev = O.sunevents(d, site)
      local t0, t1 = ev.rise, ev.set
      if not t0 then
        if ev.always then t0, t1 = ev.transit - 0.5, ev.transit + 0.5 else t0 = nil end
      end
      local pts = {}
      if t0 then
        local n = 96
        local last
        for k = 0, n do
          local t = t0 + (t1 - t0) * k / n
          local alt, az = O.altaz(SUN, t, site)
          local x = xof(az)
          if last and abs(x - last) > 180 then pts[#pts + 1] = "(nan,nan)" end
          pts[#pts + 1] = "(" .. f3(x) .. "," .. f3(math.max(alt, -1)) .. ")"
          last = x
          if alt > -1 then minx = math.min(minx, x); maxx = math.max(maxx, x) end
        end
        maxalt = math.max(maxalt, ev.altitude)
      end
      curves[i] = { pts = pts, day = d, ev = ev }
    end
    local xmin = K.eval(m.xmin or "") or math.max(0, floor((minx - 5) / 15) * 15)
    local xmax = K.eval(m.xmax or "") or math.min(360, math.ceil((maxx + 5) / 15) * 15)
    local ymax = K.eval(m.ymax or "") or math.min(90, math.ceil((maxalt + 3) / 10) * 10)
    local opts = "astro axis, width=" .. W .. ", height=" .. Hh .. ", xmin=" .. xmin .. ", xmax=" .. xmax ..
      ", ymin=0, ymax=" .. ymax .. ", xtick={" .. table.concat(pos, ",") .. "}, xticklabels={" ..
      table.concat(lab, ",") .. "}, minor x tick num=2, ylabel={" .. L(lang, "Sonnenhöhe", "Solar altitude") ..
      " (\\textdegree)}, xlabel={" .. L(lang, "Azimut", "Azimuth") .. "}, xmajorgrids, ymajorgrids, " ..
      "unbounded coords=jump, clip mode=individual"
    if K.bool(m.title, true) then
      local hl = hours == "solar" and L(lang, "wahre Ortszeit", "apparent solar time") or X.tzlabel(site.tz, lang)
      opts = opts .. ", title={" .. (site.name ~= "" and site.name .. ", " or "") ..
        "$\\varphi=" .. fmtnum(site.lat, 1, lang) .. "^\\circ$, " .. year .. ", " .. hl .. "}"
    end
    if m.axis then opts = opts .. "," .. K.stripbraces(tostring(m.axis)) end
    local out = { "\\begin{axis}[" .. opts .. "]" }
    -- Horizontprofil
    local hz = m.horizon and horizon(K.stripbraces(tostring(m.horizon)), X.azshift(m, reg))
    if hz then
      local pts = {}
      for x = xmin, xmax, 1 do
        local az = (x - 180 + (site.lat >= 0 and 180 or 0)) % 360
        pts[#pts + 1] = "(" .. x .. "," .. f3(math.max(0, hz(az))) .. ")"
      end
      out[#out + 1] = "\\fill[astro sun horizon] (" .. xmin .. ",0) -- " .. table.concat(pts, " -- ") ..
        " -- (" .. xmax .. ",0) -- cycle;"
    end
    -- Stundenlinien
    local hstep = K.eval(m["hour step"] or "1") or 1
    local analemma = K.bool(m.analemma, hours ~= "solar")
    local hlabels = K.bool(m["hour labels"], true)
    for h = 0, 24 - 1e-9, hstep do
      local pts, top, topalt = {}, nil, -90
      local function add(t)
        local alt, az = O.altaz(SUN, t, site)
        if alt > -0.5 then
          local x = xof(az)
          pts[#pts + 1] = "(" .. f3(x) .. "," .. f3(alt) .. ")"
          if alt > topalt then topalt, top = alt, { x, alt } end
        elseif #pts > 0 and pts[#pts] ~= "(nan,nan)" then
          pts[#pts + 1] = "(nan,nan)"
        end
      end
      if hours == "solar" then
        local sorted = {}
        for _, d in ipairs(days) do
          local _, dec = O.sunradec(d + 0.5)
          sorted[#sorted + 1] = { d, site.lat >= 0 and dec or -dec }
        end
        table.sort(sorted, function(a, b) return a[2] < b[2] end)
        for _, d in ipairs(sorted) do
          add(O.sunatH(O.localnoon(d[1], site), site, 15 * (h - 12)))
        end
      elseif analemma then
        local j0 = AS.jd(year, 1, 1)
        for k = 0, 365, 4 do add(j0 + k + (h - site.tz) / 24) end
        add(j0 + (h - site.tz) / 24)
      else
        for _, d in ipairs(days) do add(d + (h - site.tz) / 24) end
      end
      if #pts > 1 then
        out[#out + 1] = "\\addplot[astro sun hour] coordinates {" .. table.concat(pts, " ") .. "};"
        if hlabels and top and top[1] >= xmin and top[1] <= xmax and top[2] < ymax then
          out[#out + 1] = "\\node[astro sun hour label] at (axis cs:" .. f3(top[1]) .. "," .. f3(top[2]) ..
            ") {" .. (h % 1 == 0 and string.format("%d", h) or fmtnum(h, 1, lang)) .. "};"
        end
      end
    end
    -- Tageskurven darueber
    local dlabels = K.bool(m["date labels"], true)
    for i, c in ipairs(curves) do
      if #c.pts > 0 then
        out[#out + 1] = "\\addplot[astro sun day] coordinates {" .. table.concat(c.pts, " ") .. "};"
        if dlabels then
          local alt, az = O.altaz(SUN, c.ev.transit, site)
          out[#out + 1] = "\\node[astro sun day label] at (axis cs:" .. f3(xof(az)) .. "," .. f3(alt) ..
            ") {" .. shortdate(c.day, lang) .. "};"
        end
      end
    end
    out[#out + 1] = "\\end{axis}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Zeitgleichung ueber das Jahr
  ---------------------------------------------------------------------------
  A.equationoftime = guard(function(reg, yearstr, spec, lang)
    local m = K.parse(spec).map
    local year = yearof(yearstr)
    local j0 = AS.jd(year, 1, 1)
    local j1 = AS.jd(year + 1, 1, 1)
    local step = K.eval(m.step or "1") or 1
    local W = m.width or "12cm"
    local Hh = m.height or "6cm"
    local opts = "astro axis, width=" .. W .. ", height=" .. Hh .. ", " .. X.yearaxis(year, lang) ..
      ", ymin=-17.5, ymax=17.5, ytick={-15,-10,...,15}, ymajorgrids, ylabel={" ..
      L(lang, "Zeitgleichung (min)", "Equation of time (min)") .. "}"
    if K.bool(m.title, true) then
      opts = opts .. ", title={" .. L(lang, "Zeitgleichung ", "Equation of time ") .. year .. "}"
    end
    local comps = K.bool(m.components, false)
    if comps or K.bool(m.legend, comps) then opts = opts .. ", legend pos=outer north east, legend style={font=\\scriptsize}" end
    if m.axis then opts = opts .. "," .. K.stripbraces(tostring(m.axis)) end
    local out = { "\\begin{axis}[" .. opts .. "]", "\\draw[astro sun zero] (axis cs:0,0) -- (axis cs:" .. f3(j1 - j0) .. ",0);" }
    local pts, vals = {}, {}
    local t = j0
    while t <= j1 + 1e-9 do
      local e = O.eot(t + 0.5)
      pts[#pts + 1] = "(" .. f3(t - j0) .. "," .. f3(e) .. ")"
      vals[#vals + 1] = { t, e }
      t = t + step
    end
    if comps then
      local p1, p2 = {}, {}
      for _, v in ipairs(vals) do
        local D = 6.24004077 + 0.01720197 * (v[1] + 0.5 - 2451545.0)
        p1[#p1 + 1] = "(" .. f3(v[1] - j0) .. "," .. f3(-7.659 * math.sin(D)) .. ")"
        p2[#p2 + 1] = "(" .. f3(v[1] - j0) .. "," .. f3(9.863 * math.sin(2 * D + 3.5932)) .. ")"
      end
      out[#out + 1] = "\\addplot[astro sun eccentricity] coordinates {" .. table.concat(p1, " ") .. "};"
      out[#out + 1] = "\\addlegendentry{" .. L(lang, "Exzentrizität", "eccentricity") .. "}"
      out[#out + 1] = "\\addplot[astro sun obliquity] coordinates {" .. table.concat(p2, " ") .. "};"
      out[#out + 1] = "\\addlegendentry{" .. L(lang, "Schiefe der Ekliptik", "obliquity") .. "}"
    end
    out[#out + 1] = "\\addplot[astro sun eot] coordinates {" .. table.concat(pts, " ") .. "};"
    if comps then out[#out + 1] = "\\addlegendentry{" .. L(lang, "Summe", "sum") .. "}" end
    if K.bool(m.extrema, true) then
      for i = 2, #vals - 1 do
        local a, b, c = vals[i - 1][2], vals[i][2], vals[i + 1][2]
        if (b > a and b >= c) or (b < a and b <= c) then
          local s = floor(abs(b) * 60 + 0.5)
          local txt = (b < 0 and "$-$" or "$+$") .. string.format("%d:%02d", floor(s / 60), s % 60)
          out[#out + 1] = "\\node[astro sun extremum, anchor=" .. (b > 0 and "south" or "north") ..
            "] at (axis cs:" .. f3(vals[i][1] - j0) .. "," .. f3(b) .. ") {" .. shortdate(vals[i][1], lang) ..
            ": " .. txt .. "};"
        end
      end
    end
    out[#out + 1] = "\\end{axis}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Analemma: Sonne zur festen Uhrzeit ueber das Jahr
  ---------------------------------------------------------------------------
  A.analemma = guard(function(reg, yearstr, time, spec, defsite, lang)
    local m = K.parse(spec).map
    local site = X.siteof(m, reg, defsite)
    local year = yearof(yearstr)
    local hh, mm = tostring(time):match("(%d+):(%d+)")
    local hour = hh and (tonumber(hh) + tonumber(mm) / 60) or (tonumber(time) or 12)
    local kind = K.trim(tostring(m.type or "sky"))
    local dst = K.trim(tostring(m.dst or "none"))
    local W = m.width or (kind == "sky" and "7cm" or "6cm")
    local Hh = m.height or "9cm"
    local j0 = AS.jd(year, 1, 1)
    local xof = select(1, azaxis(site, lang))
    local pts, marks = {}, {}
    local xs, ys = {}, {}
    for k = 0, 365 do
      local d = j0 + k
      local y2 = AS.caldate(d)
      if y2 ~= year then break end
      local t = d + (hour - site.tz - dstoffset(d + (hour - site.tz) / 24, dst)) / 24
      local x, y
      if kind == "sky" then
        local alt, az = O.altaz(SUN, t, site)
        x, y = xof(az), alt
      else
        local _, dec = O.sunradec(t)
        x, y = O.eot(t), dec
      end
      pts[#pts + 1] = "(" .. f3(x) .. "," .. f3(y) .. ")"
      xs[#xs + 1] = x; ys[#ys + 1] = y
      local _, mo, dd = AS.caldate(d)
      if floor(dd) == 1 then marks[#marks + 1] = { x, y, mo } end
    end
    local function rng(v, pad)
      local a, b = math.huge, -math.huge
      for _, z in ipairs(v) do a = math.min(a, z); b = math.max(b, z) end
      return a - pad, b + pad
    end
    local x0, x1 = rng(xs, kind == "sky" and 2 or 1.5)
    local y0, y1 = rng(ys, 3)
    local opts = "astro axis, width=" .. W .. ", height=" .. Hh .. ", xmin=" .. f3(x0) .. ", xmax=" .. f3(x1) ..
      ", ymin=" .. f3(y0) .. ", ymax=" .. f3(y1) .. ", xmajorgrids, ymajorgrids"
    if kind == "sky" then
      opts = opts .. ", xlabel={" .. L(lang, "Azimut", "Azimuth") .. " (\\textdegree)}, ylabel={" ..
        L(lang, "Sonnenhöhe", "Solar altitude") .. " (\\textdegree)}, xticklabel={$\\pgfmathparse{mod(\\tick+" ..
        ((site.lat >= 0 and 0 or 180) + X.azshift(m, reg)) .. ",360)}\\pgfmathprintnumber{\\pgfmathresult}$}"
    else
      opts = opts .. ", xlabel={" .. L(lang, "Zeitgleichung (min)", "Equation of time (min)") ..
        "}, ylabel={" .. L(lang, "Deklination", "Declination") .. " (\\textdegree)}"
    end
    if K.bool(m.title, true) then
      local tl = string.format("%d:%02d", floor(hour), floor((hour % 1) * 60 + 0.5))
      opts = opts .. ", title={" .. (kind == "sky" and site.name ~= "" and site.name .. ", " or "") ..
        (kind == "sky" and (tl .. " " .. (dst == "eu" and L(lang, "Uhrzeit (mit Sommerzeit)", "clock time (with DST)") or X.tzlabel(site.tz, lang))) or
        L(lang, "Analemma", "Analemma")) .. "}"
    end
    if m.axis then opts = opts .. "," .. K.stripbraces(tostring(m.axis)) end
    local out = { "\\begin{axis}[" .. opts .. "]",
      "\\addplot[astro analemma] coordinates {" .. table.concat(pts, " ") .. "};" }
    if K.bool(m.months, true) then
      local ml = X.MONTHS[lang] or X.MONTHS.en
      for _, mk in ipairs(marks) do
        out[#out + 1] = "\\fill[astro analemma mark] (axis cs:" .. f3(mk[1]) .. "," .. f3(mk[2]) ..
          ") circle[radius=1.3pt] node[astro analemma label] {" .. ml[mk[3]] .. "};"
      end
    end
    out[#out + 1] = "\\end{axis}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Tageslaenge ueber das Jahr fuer mehrere Orte oder Breiten
  ---------------------------------------------------------------------------
  A.daylength = guard(function(reg, yearstr, list, spec, defsite, lang)
    local m = K.parse(spec).map
    local year = yearof(yearstr)
    local j0 = AS.jd(year, 1, 1)
    local j1 = AS.jd(year + 1, 1, 1)
    local step = K.eval(m.step or "2") or 2
    local h = K.eval(m.sun or "-0.8333") or -0.8333
    local W = m.width or "12cm"
    local Hh = m.height or "6.5cm"
    local opts = "astro axis, width=" .. W .. ", height=" .. Hh .. ", " .. X.yearaxis(year, lang) ..
      ", ymin=0, ymax=24, ytick={0,4,...,24}, ymajorgrids, ylabel={" ..
      L(lang, "Tageslänge (h)", "Day length (h)") .. "}"
    if K.bool(m.title, true) then
      opts = opts .. ", title={" .. L(lang, "Tageslänge ", "Day length ") .. year .. "}"
    end
    if K.bool(m.legend, true) then opts = opts .. ", legend pos=outer north east, legend style={font=\\scriptsize}" end
    if m.axis then opts = opts .. "," .. K.stripbraces(tostring(m.axis)) end
    local out = { "\\begin{axis}[" .. opts .. "]" }
    local ls = items(list)
    if #ls == 0 then ls = { defsite } end
    for i, s in ipairs(ls) do
      local site = placeof(s, reg, lang)
      local pts = {}
      local t = j0
      while t <= j1 + 1e-9 do
        local ev = O.sunevents(t, site, h)
        pts[#pts + 1] = "(" .. f3(t - j0) .. "," .. f3(ev.length) .. ")"
        t = t + step
      end
      out[#out + 1] = "\\addplot[astro target, draw=" .. COLORS[(i - 1) % #COLORS + 1] .. ", " ..
        DASH[(i - 1) % #DASH + 1] .. "] coordinates {" .. table.concat(pts, " ") .. "};"
      if K.bool(m.legend, true) then
        out[#out + 1] = "\\addlegendentry{" .. (site.name ~= "" and site.name or s) .. "}"
      end
    end
    out[#out + 1] = "\\end{axis}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Sonnenauf-/-untergang, Mittag und Daemmerung ueber das Jahr
  ---------------------------------------------------------------------------
  A.suntimes = guard(function(reg, yearstr, spec, defsite, lang)
    local m = K.parse(spec).map
    local site = X.siteof(m, reg, defsite)
    local year = yearof(yearstr)
    local dst = K.trim(tostring(m.dst or "none"))
    local j0 = AS.jd(year, 1, 1)
    local j1 = AS.jd(year + 1, 1, 1)
    local step = K.eval(m.step or "2") or 2
    local W = m.width or "12cm"
    local Hh = m.height or "7cm"
    local function zt(jd)
      if not jd then return nil end
      local v = (jd + 0.5 + site.tz / 24) % 1 * 24 + dstoffset(jd, dst)
      return v
    end
    local levels = { { -18, "astro sun astronomical" }, { -12, "astro sun nautical" },
      { -6, "astro sun civil" }, { -0.8333, "astro sun daylight" } }
    local tw = K.bool(m.twilight, true)
    local days = {}
    local t = j0
    while t <= j1 + 1e-9 do
      local row = { t = t }
      for li, lv in ipairs(levels) do
        if tw or li == 4 then
          local ev = O.sunevents(t, site, lv[1])
          local a, b = zt(ev.rise), zt(ev.set)
          if not ev.rise then
            if ev.always then a, b = 0, 24 else a, b = nil, nil end
          end
          row[li] = { a, b }
          if li == 4 then row.noon = zt(ev.transit) end
        end
      end
      days[#days + 1] = row
      t = t + step
    end
    local opts = "astro axis, width=" .. W .. ", height=" .. Hh .. ", " .. X.yearaxis(year, lang) ..
      ", ymin=0, ymax=24, ytick={0,2,...,24}, ymajorgrids, axis on top, unbounded coords=jump, ylabel={" ..
      (dst == "eu" and L(lang, "Uhrzeit (mit Sommerzeit)", "clock time (with DST)") or X.tzlabel(site.tz, lang)) .. "}"
    if K.bool(m.title, true) then
      opts = opts .. ", title={" .. (site.name ~= "" and site.name .. ", " or "") .. year .. "}"
    end
    if m.axis then opts = opts .. "," .. K.stripbraces(tostring(m.axis)) end
    local out = { "\\begin{axis}[" .. opts .. "]",
      "\\fill[astro sun night] (axis cs:0,0) rectangle (axis cs:" .. f3(j1 - j0) .. ",24);" }
    -- Flaechen: fuer jede Stufe Polygon aus Morgen- und Abendkurve (zusammenhaengende Abschnitte)
    for li, lv in ipairs(levels) do
      if tw or li == 4 then
        local seg = {}
        local function flush()
          if #seg > 1 then
            local fw, bw = {}, {}
            for _, r in ipairs(seg) do
              fw[#fw + 1] = "(axis cs:" .. f3(r.t - j0) .. "," .. f3(r[li][1]) .. ")"
            end
            for k = #seg, 1, -1 do
              local r = seg[k]
              bw[#bw + 1] = "(axis cs:" .. f3(r.t - j0) .. "," .. f3(r[li][2]) .. ")"
            end
            out[#out + 1] = "\\fill[" .. lv[2] .. "] " .. table.concat(fw, " -- ") .. " -- " ..
              table.concat(bw, " -- ") .. " -- cycle;"
          end
          seg = {}
        end
        for _, r in ipairs(days) do
          if r[li] and r[li][1] and r[li][2] and r[li][2] > r[li][1] then seg[#seg + 1] = r else flush() end
        end
        flush()
      end
    end
    local function line(idx, style, legend)
      local pts = {}
      local last
      for _, r in ipairs(days) do
        local v
        if idx == "noon" then v = r.noon else v = r[4] and r[4][idx] end
        if v and r[4] and r[4][1] == 0 and r[4][2] == 24 then v = nil end
        if v and last and abs(v - last) > 0.75 and dst == "eu" then
          pts[#pts + 1] = "(nan,nan)"
        end
        pts[#pts + 1] = "(" .. f3(r.t - j0) .. "," .. (v and f3(v) or "nan") .. ")"
        last = v
      end
      out[#out + 1] = "\\addplot[" .. style .. "] coordinates {" .. table.concat(pts, " ") .. "};"
    end
    line(1, "astro sunrise")
    line(2, "astro sunset")
    if K.bool(m.noon, true) then line("noon", "astro sun noon") end
    out[#out + 1] = "\\end{axis}"
    return table.concat(out, "\n")
  end)
end
