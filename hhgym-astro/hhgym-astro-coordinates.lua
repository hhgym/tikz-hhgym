-- hhgym-astro-coordinates.lua -- Bibliothek coordinates von hhgym-astro: Sternzeit,
-- Oerter von Himmelskoerpern, Umrechnung zwischen Koordinatensystemen (Werte, Tabellen,
-- Rechenwege, Himmelskugel, Himmelskarte). Rechnung: hhgym-base-coordinates.
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
local K = require('hhgym-base')
local AS = require('hhgym-base-astro')
local E = require('hhgym-base-ephem')
local O = require('hhgym-base-observe')
local TZ = require('hhgym-base-timezone')
local C = require('hhgym-base-coordinates')
local V = require('hhgym-base-vec')
local View = require('hhgym-base-view')
local Pr = require('hhgym-base-projection')
local floor, abs, sin, cos, rad, deg, sqrt, max, min = math.floor, math.abs, math.sin, math.cos, math.rad, math.deg, math.sqrt, math.max, math.min

local Lb = require('hhgym-base-labels')

return function(A, H)
  local X = A._obs
  local L, fmtnum = X.L, X.fmtnum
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
  local function context(reg, date, m, defsite)
    local site = X.siteof(m, reg, defsite)
    if m.lat or m.lon then
      site = { name = "", h = 0, tz = 0, lat = K.eval(m.lat) or site.lat, lon = K.eval(m.lon) or site.lon }
    end
    local zone
    if m.zone then
      zone = TZ.zone(K.trim(tostring(m.zone)))
      if not zone then error("Zeitzone '" .. tostring(m.zone) .. "' unbekannt", 0) end
    end
    local jd
    if date and K.trim(date) ~= "" then
      jd = A.jdof(date)
      if zone then jd = TZ.toUT(zone, jd) end
    end
    local centre = m.centre and K.trim(tostring(m.centre))
    if centre and centre ~= "topocentric" and centre ~= "geocentric" then error("centre=" .. centre .. " unbekannt", 0) end
    return { jd = jd, site = site, zone = zone, refraction = K.bool(m.refraction, false), centre = centre,
      south = X.azshift(m, reg) == 180 }
  end
  -- erster Schalter ohne Wert, der in names steht
  local function flag(spec, names, default)
    for _, o in ipairs(K.parse(spec).order) do if o.v == nil and names[o.k] then return o.k end end
    return default
  end
  local function targetlist(s, reg)
    local r = {}
    for x in tostring(s or ""):gmatch("[^;]+") do
      if K.trim(x) ~= "" then r[#r + 1] = O.target(x, reg) end
    end
    return r
  end
  -- Seite eines Textes an einem Punkt: die erste in prefs ohne Ueberdeckung, sonst die mit der kleinsten
  local SHIFT = { west = { 0, -0.5 }, east = { -1, -0.5 }, south = { -0.5, 0 }, north = { -0.5, -1 }, ["south west"] = { 0, 0 },
    ["south east"] = { -1, 0 }, ["north west"] = { 0, -1 }, ["north east"] = { -1, -1 }, center = { -0.5, -0.5 } }
  local function placer()
    local boxes = {}
    local T = {}
    function T.block(x, y, r) boxes[#boxes + 1] = { x - r, y - r, x + r, y + r } end
    function T.place(x, y, text, size, prefs)
      local w, h = Lb.textsize(text, size)
      w, h = w + 0.1, h + 0.1
      local best
      for i, a in ipairs(prefs) do
        local q = SHIFT[a]
        local b = { x + q[1] * w, y + q[2] * h }
        b[3], b[4] = b[1] + w, b[2] + h
        local cost = 0.002 * i
        for _, o in ipairs(boxes) do
          cost = cost + max(0, min(b[3], o[3]) - max(b[1], o[1])) * max(0, min(b[4], o[4]) - max(b[2], o[2]))
        end
        if not best or cost < best[1] - 1e-9 then best = { cost, a, b } end
      end
      boxes[#boxes + 1] = best[3]
      return best[2]
    end
    return T
  end
  local function around(x)
    if x >= 0 then return { "south west", "west", "north west", "south", "north", "south east", "east", "north east" } end
    return { "south east", "east", "north east", "south", "north", "south west", "west", "north west" }
  end
  local BODY = { sun = { "Sonne", "Sun" }, moon = { "Mond", "Moon" }, mercury = { "Merkur", "Mercury" }, neptune = { "Neptun", "Neptune" } }
  local function tname(tg, lang)
    if tg.kind == "body" then
      local b = BODY[tg.key]
      if b then return L(lang, b[1], b[2]) end
      return tg.key:sub(1, 1):upper() .. tg.key:sub(2)
    end
    return tg.name
  end

  ---------------------------------------------------------------------------
  -- Zahlen
  ---------------------------------------------------------------------------
  local function sixty(x, digits)                        -- Betrag -> ganze, Minuten, Sekunden (gerundet)
    local q = 10 ^ digits
    local n = floor(x * 3600 * q + 0.5)
    local s = n % (60 * q) / q
    local mi = floor(n / (60 * q))
    return mi // 60, mi % 60, string.format(digits > 0 and "%0" .. (digits + 3) .. "." .. digits .. "f" or "%02d", digits > 0 and s or floor(s))
  end
  local function comma(s, lang) if lang == "de" then s = s:gsub("%.", "{,}") end return s end
  -- x in Grad; form: hms, dms, hours, degrees, colon, raw; plus: Vorzeichen immer; hours: Winkel in Stunden (colon)
  local function angle(x, form, digits, lang, plus, hours)
    if form == "raw" then return K.fmt(x, digits or 6) end
    local sign = x < 0 and "-" or (plus and "+" or "")
    if form == "hms" or (form == "colon" and hours) then
      local a = abs(x) / 15
      local h, mi, s = sixty(a, digits or 0)
      if not plus and x >= 0 then h = h % 24 end
      if form == "colon" then return string.format("%s%d:%02d:%s", sign, h, mi, (comma(s, lang))) end
      return string.format("$%s%d^{\\mathrm{h}}\\,%02d^{\\mathrm{m}}\\,%s^{\\mathrm{s}}$", sign, h, mi, (comma(s, lang)))
    elseif form == "dms" or form == "colon" then
      local d, mi, s = sixty(abs(x), digits or 0)
      if form == "colon" then return string.format("$%s$%d:%02d:%s", sign, d, mi, (comma(s, lang))) end
      return string.format("$%s%d^\\circ\\,%02d'\\,%s''$", sign, d, mi, (comma(s, lang)))
    elseif form == "hours" then return "$" .. (plus and x >= 0 and "+" or "") .. fmtnum(x / 15, digits or 3, lang) .. "^{\\mathrm{h}}$" end
    return "$" .. (plus and x >= 0 and "+" or "") .. fmtnum(x, digits or 2, lang) .. "^\\circ$"
  end
  local FORMS = { automatic = 1, sexagesimal = 1, hms = 1, dms = 1, hours = 1, degrees = 1, colon = 1, raw = 1 }
  -- Schreibweise von Laenge und Breite eines Systems
  local function forms(s, m)
    local f = K.trim(tostring(m.format or "automatic"))
    if not FORMS[f] then error("format=" .. f .. " unbekannt", 0) end
    if f == "automatic" then
      if s.hours then return "hms", "dms" end
      return "degrees", "degrees"
    elseif f == "sexagesimal" then return s.hours and "hms" or "dms", "dms"
    elseif f == "hms" or f == "hours" then return f, f == "hms" and "dms" or "degrees" end
    return f, f
  end
  local function lonlat(s, lon, lat, m, lang)
    local f1, f2 = forms(s, m)
    local d = m.digits and K.eval(m.digits)
    if s.key == "hourangle" and f1 ~= "raw" and lon > 180 and K.trim(tostring(m["hour angle"] or "signed")) ~= "positive" then lon = lon - 360 end
    return angle(lon, f1, d, lang, false, s.hours), angle(lat, f2, d, lang, true)
  end
  local SYM = { horizontal = { "A", "h" }, hourangle = { "H", "\\delta" }, equatorial = { "\\alpha", "\\delta" },
    ecliptic = { "\\lambda", "\\beta" }, galactic = { "l", "b" }, supergalactic = { "\\mathrm{SGL}", "\\mathrm{SGB}" } }
  local SYS = { horizontal = { "Horizontsystem", "Horizontal" }, hourangle = { "Stundenwinkelsystem", "Hour angle" },
    equatorial = { "Äquatorsystem", "Equatorial" }, ecliptic = { "Ekliptiksystem", "Ecliptic" },
    galactic = { "galaktisch", "Galactic" }, supergalactic = { "supergalaktisch", "Supergalactic" } }
  local CIRCLE = { horizontal = { "Horizont", "horizon" }, equatorial = { "Himmelsäquator", "celestial equator" },
    hourangle = { "Himmelsäquator", "celestial equator" }, ecliptic = { "Ekliptik", "ecliptic" },
    galactic = { "galaktischer Äquator", "galactic equator" }, supergalactic = { "supergalaktischer Äquator", "supergalactic equator" } }
  local function epochname(s, lang)
    if s.key == "equatorial" or s.key == "ecliptic" then
      return s.name == "date" and L(lang, "Datum", "of date") or comma(s.name, lang)
    end
  end
  local function sysname(s, lang)
    local e = epochname(s, lang)
    return L(lang, SYS[s.key][1], SYS[s.key][2]) .. (e and " (" .. e .. ")" or "")
  end
  local function systems(list, m, fallback)
    local r = {}
    for x in tostring(list or fallback):gmatch("[^;,]+") do r[#r + 1] = C.system(x, m.epoch) end
    return r
  end

  ---------------------------------------------------------------------------
  -- Sternzeit
  ---------------------------------------------------------------------------
  local STF = { last = 1, lmst = 1, gast = 1, gmst = 1, equinoxes = 1 }
  A.siderealtime = guard(function(reg, date, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    if not c.jd then error("Datum fehlt", 0) end
    local f = flag(spec, STF, "last")
    local s = C.sidereal(c.jd, c.site.lon)
    if f == "equinoxes" then
      if m.format and K.trim(tostring(m.format)) == "raw" then return K.fmt(s.eqeq, 4) end
      return "$" .. fmtnum(s.eqeq, K.eval(m.digits) or 2, lang) .. "\\,\\mathrm{s}$"
    end
    local form = forms({ hours = true }, m)
    return angle(s[f] * 15, form, K.eval(m.digits), lang, false, true)
  end)
  local function clock(jd, zone, sec)
    local t = jd + 0.5
    if zone then t = t + TZ.offset(zone, jd) / 24 end
    local n = floor(t % 1 * (sec and 86400 or 1440) + 0.5) % (sec and 86400 or 1440)
    if sec then return string.format("%d:%02d:%02d", n // 3600, n % 3600 // 60, n % 60) end
    return string.format("%d:%02d", n // 60, n % 60)
  end
  -- Uhrzeit zur Ortssternzeit an einem Tag (Ziel statt Sternzeit: Kulmination)
  A.fromsidereal = guard(function(reg, date, st, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    st = K.trim(st)
    local h = O.sexa(st:match("^[%d%.:hms ]+$") and st or "")
    if not h then
      local p = C.target(O.target(st, reg), c.jd + 0.5)
      h = C.coords(p, C.system("equatorial date"), c) / 15 -- fuer jd; Aenderung am Tag folgt unten
      if p.r then
        for _ = 1, 3 do
          local t = C.fromsidereal(c.jd, c.site.lon, h)[1] or c.jd + 0.5
          c.jd, c.jd0 = t, c.jd0 or c.jd
          h = C.coords(C.target(O.target(st, reg), t), C.system("equatorial date"), c) / 15
          c.jd = c.jd0
        end
      end
    end
    local r = {}
    for _, t in ipairs(C.fromsidereal(c.jd, c.site.lon, h, m.mean and "lmst" or "last")) do
      r[#r + 1] = clock(t, c.zone, K.bool(m.seconds, false))
    end
    if #r == 0 then return "--" end
    return table.concat(r, L(lang, " und ", " and "))
  end)
  A.siderealtable = guard(function(reg, year, spec, defsite, lang)
    local m = K.parse(spec).map
    year = tonumber((K.trim(year):match("^%-?%d+"))) or 2027
    local days = {}
    for x in tostring(m.days or "1;11;21"):gmatch("%d+") do days[#days + 1] = tonumber(x) end
    local time = K.trim(tostring(m.time or "0:00"))
    local head = { L(lang, "Monat", "Month") }
    for _, d in ipairs(days) do head[#head + 1] = lang == "de" and d .. "." or tostring(d) end
    local rows = {}
    for mo = 1, 12 do
      local row = { (X.MONTHS[lang] or X.MONTHS.en)[mo] }
      for _, d in ipairs(days) do
        local c = context(reg, string.format("%d-%d-%d %s", year, mo, d, time), m, defsite)
        local _, m2 = AS.caldate(AS.jd(year, mo, d) + 0.5)
        local n = floor(C.sidereal(c.jd, c.site.lon).lmst * 60 + 0.5) % 1440
        row[#row + 1] = m2 == mo and string.format("%d:%02d", n // 60, n % 60) or "--"
      end
      rows[#rows + 1] = table.concat(row, "&")
    end
    return "\\begin{tabular}{@{}l" .. ("r"):rep(#days) .. "@{}}\\hline " .. table.concat(head, "&") .. "\\\\\\hline " ..
      table.concat(rows, "\\\\ ") .. "\\\\\\hline\\end{tabular}"
  end)

  ---------------------------------------------------------------------------
  -- Orte und Umrechnung: Werte und Tabellen
  ---------------------------------------------------------------------------
  local FIELD = { azimuth = { "horizontal", 1 }, altitude = { "horizontal", 2 }, hourangle = { "hourangle", 1 }, ["hour angle"] = { "hourangle", 1 },
    ra = { "equatorial", 1 }, dec = { "equatorial", 2 }, lambda = { "ecliptic", 1 }, beta = { "ecliptic", 2 },
    l = { "galactic", 1 }, b = { "galactic", 2 }, sgl = { "supergalactic", 1 }, sgb = { "supergalactic", 2 }, distance = { "distance" } }
  local PART = { longitude = 1, latitude = 2 }
  local function position(p, c, m, spec, lang, default)
    local f = FIELD[flag(spec, FIELD, "")]
    if f and f[1] == "distance" then
      if not p.r then return "--" end
      local _, _, r = C.coords(p, C.system("equatorial date"), c)
      if K.trim(tostring(m.format or "")) == "raw" then return K.fmt(r, 8) end
      if p.unit == "km" then return "\\qty{" .. string.format("%.0f", r) .. "}{\\kilo\\metre}" end
      return "\\qty{" .. string.format("%." .. (K.eval(m.digits) or 3) .. "f", r) .. "}{\\hhau}"
    end
    local s = C.system(f and f[1] or m.system or m.to or default, m.epoch)
    local lon, lat = C.coords(p, s, c)
    local a, b = lonlat(s, lon, lat, m, lang)
    local part = f and f[2] or PART[flag(spec, PART, "")]
    if part then return part == 1 and a or b end
    if K.trim(tostring(m.format or "")) == "raw" then return a .. "," .. b end
    if K.bool(m.symbols, true) then
      a, b = "$" .. SYM[s.key][1] .. "=$~" .. a, "$" .. SYM[s.key][2] .. "=$~" .. b
    end
    return a .. ", " .. b
  end
  A.position = guard(function(reg, date, target, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    if not c.jd then error("Datum fehlt", 0) end
    return position(C.target(O.target(target, reg), c.jd), c, m, spec, lang, "horizontal")
  end)
  -- Ausgangsort: Koordinaten im System from oder (ohne from) auch der Name eines Ziels
  local function source(arg, m, reg, c)
    arg = K.trim(arg)
    if not m.from and not arg:match("^[%+%-]?%d") then
      local tg = O.target(arg, reg)
      if tg.kind == "body" and not c.jd then error("fuer '" .. arg .. "' fehlt der Zeitpunkt (date)", 0) end
      return C.target(tg, c.jd or 2451545), C.system(tg.kind == "body" and "equatorial date" or "equatorial J2000")
    end
    local s = C.system(m.from or "equatorial", m["from epoch"] or m.epoch)
    local lon, lat = O.parsecoords(arg, s.hours)
    if not lon or not lat then error("Koordinaten '" .. arg .. "' nicht lesbar", 0) end
    return C.place(s, lon, lat, c), s
  end
  A.transform = guard(function(reg, arg, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, m.date and tostring(m.date), m, defsite)
    local p = source(arg, m, reg, c)
    return position(p, c, m, spec, lang, "galactic")
  end)
  A.positions = guard(function(reg, date, list, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    if not c.jd then error("Datum fehlt", 0) end
    local tgs = targetlist(list, reg)
    if #tgs == 0 then error("keine Ziele angegeben", 0) end
    local layout = K.trim(tostring(m.layout or (#tgs == 1 and "systems" or "objects")))
    local rows = {}
    if layout == "systems" then
      local sys = systems(m.systems, m, "horizontal; hourangle; equatorial date; equatorial; ecliptic; galactic; supergalactic")
      for i, tg in ipairs(tgs) do
        local p = C.target(tg, c.jd)
        if i > 1 then rows[#rows] = rows[#rows] .. "\\hline" end
        for j, s in ipairs(sys) do
          local lon, lat = C.coords(p, s, c)
          local a, b = lonlat(s, lon, lat, m, lang)
          rows[#rows + 1] = (#tgs > 1 and (j == 1 and tname(tg, lang) or "") .. "&" or "") .. sysname(s, lang) ..
            "&$" .. SYM[s.key][1] .. "=$&" .. a .. "&$" .. SYM[s.key][2] .. "=$&" .. b .. "\\\\"
        end
      end
      rows[#rows] = rows[#rows]:gsub("\\\\$", "")
      return "\\begin{tabular}{@{}l" .. (#tgs > 1 and "l" or "") .. "r@{ }r@{\\qquad}r@{ }r@{}}\\hline " .. table.concat(rows, " ") .. "\\\\\\hline\\end{tabular}"
    end
    local sys = systems(m.systems, m, "equatorial; horizontal")
    local h1, h2 = { "" }, { L(lang, "Ziel", "Target") }
    for _, s in ipairs(sys) do
      h1[#h1 + 1] = "\\multicolumn{2}{c}{" .. sysname(s, lang) .. "}"
      h2[#h2 + 1] = "\\multicolumn{1}{c}{$" .. SYM[s.key][1] .. "$}"
      h2[#h2 + 1] = "\\multicolumn{1}{c}{$" .. SYM[s.key][2] .. "$}"
    end
    local dist = K.bool(m.distance, false)
    if dist then h1[#h1 + 1] = "" h2[#h2 + 1] = "\\multicolumn{1}{c}{" .. L(lang, "Entfernung", "Distance") .. "}" end
    for _, tg in ipairs(tgs) do
      local p = C.target(tg, c.jd)
      local row = { tname(tg, lang) }
      for _, s in ipairs(sys) do
        local lon, lat = C.coords(p, s, c)
        row[#row + 1], row[#row + 2] = lonlat(s, lon, lat, m, lang)
      end
      if dist then row[#row + 1] = position(p, c, { digits = m.digits }, "distance", lang) end
      rows[#rows + 1] = table.concat(row, "&")
    end
    return "\\begin{tabular}{@{}l" .. ("rr"):rep(#sys) .. (dist and "r" or "") .. "@{}}\\hline " .. table.concat(h1, "&") .. "\\\\ " .. table.concat(h2, "&") ..
      "\\\\\\hline " .. table.concat(rows, "\\\\ ") .. "\\\\\\hline\\end{tabular}"
  end)

  ---------------------------------------------------------------------------
  -- Rechenwege
  ---------------------------------------------------------------------------
  local function sheet(rows)                              -- { Ueberschrift } oder { links, rechts }
    local r = {}
    for i, x in ipairs(rows) do
      local strut = tostring(x[2]):find("\\dfrac") and "\\rule[-3ex]{0pt}{7ex}" or ""
      if x[2] then r[#r + 1] = strut .. (x[1] ~= "" and "$" .. x[1] .. "$" or "") .. "&$" .. x[2] .. "$\\\\[3pt]"
      else r[#r + 1] = "\\multicolumn{2}{@{}l@{}}{\\textbf{" .. x[1] .. "}}\\\\[3pt]" end
    end
    return "\\begin{tabular}{@{}r@{\\;}l@{}}" .. table.concat(r, " ") .. "\\end{tabular}"
  end
  A.siderealsteps = guard(function(reg, date, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    if not c.jd then error("Datum fehlt", 0) end
    local s = C.sidereal(c.jd, c.site.lon)
    local function hms(h) return (angle(h * 15, "hms", K.eval(m.digits) or 0, lang, false, true):gsub("%$", "")) end
    local D = c.jd - 2451545
    local theta = 280.46061837 + 360.98564736629 * D
    local mean = K.bool(m.mean, false)
    local R = {}
    R[#R + 1] = { "\\mathrm{JD}", "= " .. fmtnum(c.jd, 5, lang) }
    R[#R + 1] = { "D", "= \\mathrm{JD}-" .. fmtnum(2451545, 1, lang) .. " = " .. fmtnum(D, 5, lang) }
    R[#R + 1] = { "\\theta_{\\mathrm{G}}", "= " .. comma("280.46062", lang) .. "^\\circ+" .. comma("360.98564737", lang) .. "^\\circ\\cdot D = " .. fmtnum(theta, 4, lang) .. "^\\circ" }
    R[#R + 1] = { "", "\\mathrel{\\widehat{=}} " .. fmtnum(theta % 360, 4, lang) .. "^\\circ = " .. hms(s.gmst) .. "\\quad\\text{" .. L(lang, "(mittlere Sternzeit Greenwich)", "(Greenwich mean sidereal time)") .. "}" }
    if not mean then
      R[#R + 1] = { "\\theta_{\\mathrm{G}}'", "= \\theta_{\\mathrm{G}}+\\Delta\\psi\\cos\\varepsilon = \\theta_{\\mathrm{G}}" .. (s.eqeq < 0 and "-" or "+") .. fmtnum(abs(s.eqeq), 2, lang) ..
        "\\,\\mathrm{s} = " .. hms(s.gast) .. "\\quad\\text{" .. L(lang, "(scheinbare Sternzeit)", "(apparent sidereal time)") .. "}" }
    end
    local st = mean and s.lmst or s.last
    local lon = c.site.lon
    R[#R + 1] = { "\\theta", "= \\theta_{\\mathrm{G}}" .. (mean and "" or "'") .. (lon < 0 and "-" or "+") .. "\\dfrac{" .. fmtnum(abs(lon), 3, lang) .. "^\\circ}{15^\\circ/\\mathrm{h}} = " .. hms(st) ..
      "\\quad\\text{" .. L(lang, "(Ortssternzeit", "(local sidereal time") .. (c.site.name ~= "" and " " .. c.site.name or "") .. ")}" }
    if m.target then
      local tg = O.target(K.stripbraces(tostring(m.target)), reg)
      local cc = setmetatable({ centre = "topocentric" }, { __index = c })
      local ra = C.coords(C.target(tg, c.jd), C.system("equatorial date"), cc)
      R[#R + 1] = { "H", "= \\theta-\\alpha = " .. hms(st) .. "-" .. hms(ra / 15) .. " = " ..
        (angle((st * 15 - ra + 180) % 360 - 180, "hms", K.eval(m.digits) or 0, lang, false, true):gsub("%$", "")) .. "\\quad\\text{" .. L(lang, "(Stundenwinkel ", "(hour angle, ") .. tname(tg, lang) .. ")}" }
    end
    return sheet(R)
  end)

  local function chain(s)                                 -- Weg eines Systems zum Aequatorsystem
    local k = s.key
    if k == "horizontal" then return { s, C.system("hourangle"), C.system("equatorial date") }
    elseif k == "hourangle" then return { s, C.system("equatorial date") }
    elseif k == "ecliptic" then return { s, { key = "equatorial", epoch = s.epoch, name = s.name, hours = true } }
    elseif k == "galactic" then return { s, C.system("equatorial J2000") }
    elseif k == "supergalactic" then return { s, C.system("galactic"), C.system("equatorial J2000") } end
    return { s }
  end
  local function same(a, b) return a.key == b.key and a.epoch == b.epoch end
  local function path(a, b)
    local p, q = chain(a), chain(b)
    for i, x in ipairs(p) do
      for j, y in ipairs(q) do
        if same(x, y) then
          local r = {}
          for k = 1, i do r[k] = p[k] end
          for k = j - 1, 1, -1 do r[#r + 1] = q[k] end
          return r
        end
      end
    end
    for k = #q, 1, -1 do p[#p + 1] = q[k] end
    return p
  end
  A.transformsteps = guard(function(reg, arg, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, m.date and tostring(m.date), m, defsite)
    local p, from = source(arg, m, reg, c)
    local to = C.system(m.to or "horizontal", m.epoch)
    local way = path(from, to)
    if #way < 2 then error("from und to sind dasselbe System", 0) end
    for _, s in ipairs(way) do if s.key == "horizontal" or s.key == "hourangle" then c.centre = c.centre or "topocentric" end end
    local refr = c.refraction
    c.refraction = false
    local dg = K.eval(m.digits) or 3
    local function N(x, d) return (fmtnum(x, d or dg, lang)) end
    local function G(x) return N(x) .. "^\\circ" end
    local function P(x) return x < 0 and "(" .. G(x) .. ")" or G(x) end
    local function sd(x) return sin(rad(x)) end
    local function cd(x) return cos(rad(x)) end
    local function strip(s) return (s:gsub("%$", "")) end
    local function both(s, lon, lat)
      local a, b = lonlat(s, lon, lat, { format = m.format, ["hour angle"] = m["hour angle"] }, lang)
      return strip(a), strip(b)
    end
    local R = {}
    local function row(a, b) R[#R + 1] = { a, "= " .. b } end
    -- Winkel aus tan = y/x: Hauptwert, Quadrant
    local function arctan(sym, num, den, y, x)
      row("\\tan " .. sym, "\\dfrac{" .. num .. "}{" .. den .. "} = \\dfrac{" .. N(y, dg + 1) .. "}{" .. N(x, dg + 1) .. "}")
      local w = deg(math.atan(y / x))
      local v = deg(math.atan(y, x)) % 360
      local plus = floor((v - w) / 180 + 0.5) * 180
      local why = x < 0 and L(lang, "Nenner negativ", "denominator negative") or L(lang, "Zähler negativ", "numerator negative")
      row(sym, G(w) .. (plus == 0 and "" or "+" .. plus .. "^\\circ = " .. G(v) .. "\\quad\\text{(" .. why .. ")}"))
      return v
    end
    local function arcsin(sym, formula, numbers, v)
      row("\\sin " .. sym, formula)
      row("", numbers .. " = " .. N(sd(v), dg + 1))
      row(sym, G(v))
    end
    -- sin(neu) = sin a sin b + cos a cos b cos w mit Zahlen
    local function cosine(a, b, w)
      return "\\sin " .. P(a) .. "\\sin " .. P(b) .. "+\\cos " .. P(a) .. "\\cos " .. P(b) .. "\\cos " .. P(w)
    end
    local lon, lat = C.coords(p, way[1], c)
    do
      local a, b = both(way[1], lon, lat)
      R[#R + 1] = { L(lang, "Gegeben: ", "Given: ") .. sysname(way[1], lang) }
      local y = SYM[way[1].key]
      row(y[1], a .. (way[1].hours and " = " .. G(lon) or "") .. ",\\quad " .. y[2] .. " = " .. b .. (way[1].hours and " = " .. G(lat) or ""))
    end
    for i = 2, #way do
      local s0, s1 = way[i - 1], way[i]
      local x0, y0 = lon, lat
      lon, lat = C.coords(p, s1, c)
      local k0, k1 = s0.key, s1.key
      R[#R + 1] = { (i - 1) .. ". " .. (i == #way and L(lang, "Ergebnis: ", "Result: ") or "") .. sysname(s1, lang) }
      if k0 == "equatorial" and k1 == "equatorial" then
        R[#R + 1] = { "", "\\text{" .. ((s0.epoch == "date" or s1.epoch == "date") and L(lang, "Präzession, Nutation und Aberration", "precession, nutation and aberration") or L(lang, "Präzession", "precession")) .. "}" }
      elseif k1 == "hourangle" and k0 == "equatorial" then
        local st = C.sidereal(c.jd, c.site.lon).last * 15
        row("\\theta", strip(angle(st, "hms", 0, lang, false, true)) .. " = " .. G(st) .. "\\quad\\text{" .. L(lang, "(Ortssternzeit)", "(local sidereal time)") .. "}")
        row("H", "\\theta-\\alpha = " .. G(st) .. "-" .. G(x0) .. " = " .. G((st - x0 + 180) % 360 - 180))
      elseif k0 == "hourangle" and k1 == "equatorial" then
        local st = C.sidereal(c.jd, c.site.lon).last * 15
        row("\\theta", strip(angle(st, "hms", 0, lang, false, true)) .. " = " .. G(st) .. "\\quad\\text{" .. L(lang, "(Ortssternzeit)", "(local sidereal time)") .. "}")
        local h = (x0 + 180) % 360 - 180
        row("\\alpha", "\\theta-H = " .. G(st) .. "-" .. P(h) .. " = " .. G(lon))
      elseif k1 == "horizontal" then
        local h, f = (x0 + 180) % 360 - 180, c.site.lat
        row("\\varphi", G(f) .. "\\quad\\text{" .. L(lang, "(geographische Breite)", "(geographic latitude)") .. "}")
        arcsin("h", "\\sin\\varphi\\sin\\delta+\\cos\\varphi\\cos\\delta\\cos H", cosine(f, y0, h), lat)
        local y, x = -sd(h), math.tan(rad(y0)) * cd(f) - cd(h) * sd(f)
        if c.south then arctan("A", "\\sin H", "\\cos H\\sin\\varphi-\\tan\\delta\\cos\\varphi", -y, -x)
        else arctan("A", "-\\sin H", "\\tan\\delta\\cos\\varphi-\\cos H\\sin\\varphi", y, x) end
      elseif k0 == "horizontal" then
        local f = c.site.lat
        local a = c.south and (x0 + 180) % 360 or x0
        row("\\varphi", G(f) .. "\\quad\\text{" .. L(lang, "(geographische Breite)", "(geographic latitude)") .. "}")
        if c.south then row("A_{\\mathrm{N}}", "A+180^\\circ \\mathrel{\\widehat{=}} " .. G(a)) end
        local An = c.south and "A_{\\mathrm{N}}" or "A"
        arcsin("\\delta", "\\sin\\varphi\\sin h+\\cos\\varphi\\cos h\\cos " .. An, cosine(f, y0, a), lat)
        arctan("H", "-\\sin " .. An, "\\tan h\\cos\\varphi-\\cos " .. An .. "\\sin\\varphi", -sd(a), math.tan(rad(y0)) * cd(f) - cd(a) * sd(f))
      elseif k1 == "ecliptic" or k0 == "ecliptic" then
        local e = s1.epoch == "date" and E.trueobliquity(c.jd) or AS.obliquity(s1.epoch)
        row("\\varepsilon", G(e) .. "\\quad\\text{" .. L(lang, "(Schiefe der Ekliptik)", "(obliquity of the ecliptic)") .. "}")
        if k1 == "ecliptic" then
          arcsin("\\beta", "\\cos\\varepsilon\\sin\\delta-\\sin\\varepsilon\\cos\\delta\\sin\\alpha",
            "\\cos " .. G(e) .. "\\sin " .. P(y0) .. "-\\sin " .. G(e) .. "\\cos " .. P(y0) .. "\\sin " .. G(x0), lat)
          arctan("\\lambda", "\\sin\\alpha\\cos\\varepsilon+\\tan\\delta\\sin\\varepsilon", "\\cos\\alpha", sd(x0) * cd(e) + math.tan(rad(y0)) * sd(e), cd(x0))
        else
          arcsin("\\delta", "\\cos\\varepsilon\\sin\\beta+\\sin\\varepsilon\\cos\\beta\\sin\\lambda",
            "\\cos " .. G(e) .. "\\sin " .. P(y0) .. "+\\sin " .. G(e) .. "\\cos " .. P(y0) .. "\\sin " .. G(x0), lat)
          arctan("\\alpha", "\\sin\\lambda\\cos\\varepsilon-\\tan\\beta\\sin\\varepsilon", "\\cos\\lambda", sd(x0) * cd(e) - math.tan(rad(y0)) * sd(e), cd(x0))
        end
      else
        -- Pol des einen Systems im anderen: hin (alt -> neu) und zurueck
        local super = k0 == "supergalactic" or k1 == "supergalactic"
        local pole = C.poles[super and "supergalactic" or "galactic"]
        local a, b = super and "l" or "\\alpha", super and "b" or "\\delta"
        local x, y = super and "\\mathrm{SGL}" or "l", super and "\\mathrm{SGB}" or "b"
        local ap, bp, xn = a .. "_{\\mathrm{P}}", b .. "_{\\mathrm{P}}", x .. "_{\\mathrm{P}}"
        local function P2(v) return N(v, super and 2 or dg) .. "^\\circ" end
        row(ap, P2(pole.lon) .. ",\\quad " .. bp .. " = " .. P2(pole.lat) .. ",\\quad " .. xn .. " = " .. P2(pole.node))
        if k1 == "supergalactic" or (k1 == "galactic" and not super) then
          local w = (x0 - pole.lon + 180) % 360 - 180
          arcsin(y, "\\sin " .. bp .. "\\sin " .. b .. "+\\cos " .. bp .. "\\cos " .. b .. "\\cos(" .. a .. "-" .. ap .. ")", cosine(pole.lat, y0, w), lat)
          local v = arctan("u", "\\sin(" .. a .. "-" .. ap .. ")", "\\tan " .. b .. "\\cos " .. bp .. "-\\sin " .. bp .. "\\cos(" .. a .. "-" .. ap .. ")", sd(w),
            math.tan(rad(y0)) * cd(pole.lat) - sd(pole.lat) * cd(w))
          row(x, xn .. "-u = " .. P2(pole.node) .. "-" .. G(v) .. (pole.node - v < 0 and "+360^\\circ" or "") .. " = " .. G(lon))
        else
          local w = (pole.node - x0 + 180) % 360 - 180
          arcsin(b, "\\sin " .. bp .. "\\sin " .. y .. "+\\cos " .. bp .. "\\cos " .. y .. "\\cos(" .. xn .. "-" .. x .. ")", cosine(pole.lat, y0, w), lat)
          local v = arctan("u", "\\sin(" .. xn .. "-" .. x .. ")", "\\tan " .. y .. "\\cos " .. bp .. "-\\sin " .. bp .. "\\cos(" .. xn .. "-" .. x .. ")", sd(w),
            math.tan(rad(y0)) * cd(pole.lat) - sd(pole.lat) * cd(w))
          row(a, ap .. "+u = " .. P2(pole.lon) .. "+" .. G(v) .. (pole.lon + v >= 360 and "-360^\\circ" or "") .. " = " .. G(lon))
        end
      end
      local a, b = both(s1, lon, lat)
      if s1.hours or i == #way or k0 == k1 then
        local y = SYM[k1]
        row(y[1], a .. ",\\quad " .. y[2] .. " = " .. b)
      end
      if k1 == "horizontal" and refr then
        local h1 = lat + O.refraction(lat)
        row("h'", "h+R = " .. G(lat) .. "+" .. G(O.refraction(lat)) .. " = " .. G(h1) .. "\\quad\\text{" .. L(lang, "(mit Refraktion)", "(with refraction)") .. "}")
      end
    end
    return sheet(R)
  end)

  ---------------------------------------------------------------------------
  -- Himmelskugel mit den Grundkreisen der Systeme und den Koordinaten eines Ziels
  ---------------------------------------------------------------------------
  local function hand(M) return V.dot(V.cross(M[1], M[2]), M[3]) end
  local ORIGIN = { equatorial = "$\\Upsilon$", ecliptic = "$\\Upsilon$" }
  A.coordsphere = guard(function(reg, date, list, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    if not c.jd then error("Datum fehlt", 0) end
    local R = K.eval(m.radius or "3") or 3
    local sys = systems(m.systems, m, "horizontal; equatorial date")
    local main = m.coords and C.system(m.coords, m.epoch) or sys[1]
    local up = m.up and C.system(m.up, m.epoch) or sys[1]
    -- Blickrichtung beim Horizont immer von Sueden ueber Osten, wie in celestialscene
    local cu = {}
    for k, v in pairs(c) do cu[k] = v end
    cu.south = true
    local U = C.frame(up, cu)
    if hand(U) < 0 then U = { U[1], V.scale(-1, U[2]), U[3] } end
    local az, el = View.angles(m.view, up.key == "horizontal" and 25 or (up.key == "hourangle" and -35 or 30), 22)
    local vw = View.new { az = az, el = el, scale = R }
    -- Einheitsvektor im System s -> Bild
    local cache = {}
    local function world(s, lon, lat)
      cache[s] = cache[s] or C.multiply(U, C.transpose(C.frame(s, c)))
      return C.apply(cache[s], C.vector(lon, lat))
    end
    local function P(w) return pt(vw.proj(w)) end
    local out = { "\\begin{scope}", "\\path[astro coordinate sphere] (0,0) circle[radius=" .. f3(R) .. "];" }
    local back, front = {}, {}
    -- Kurve f(t), t in [a, b]: vorn durchgezogen, hinten gestrichelt
    local function curve(style, f, a, b, n)
      n = n or max(4, math.ceil(abs(b - a) / 3))
      local cur, side = {}, nil
      local function flush()
        if #cur > 1 then
          local t = side and front or back
          t[#t + 1] = "\\draw[" .. style .. (side and "" or ",astro coordinate hidden") .. "] " .. table.concat(cur, " -- ") .. ";"
        end
      end
      for i = 0, n do
        local w = f(a + (b - a) * i / n)
        local s = vw.depth(w) >= -1e-9
        if side ~= nil and s ~= side then cur[#cur + 1] = P(w) flush() cur = {} end
        side = s
        cur[#cur + 1] = P(w)
      end
      flush()
    end
    -- Grundkreise, Pole, Namen am Rand
    local used, nodes, seen = {}, {}, {}
    local texts, T = {}, placer()
    -- Text an (x, y): Stil, Vorrang (klein: zuerst), moegliche Seiten
    local function text(prio, style, x, y, t, size, prefs)
      texts[#texts + 1] = { prio, #texts, style, x, y, t, size, prefs }
    end
    local function gap(x) local d = 360 for _, u in ipairs(used) do d = min(d, abs((x - u + 180) % 360 - 180)) end return d end
    for _, s in ipairs(sys) do
      local style = "astro coordinate " .. (s.key == "hourangle" and "equatorial" or s.key)
      local id = s.key == "hourangle" and "equatorial" or s.key
      if not seen[id] then
        seen[id] = true
        if K.bool(m.fill, true) and s == up then
          local r = {}
          for t = 0, 355, 5 do r[#r + 1] = P(world(s, t, 0)) end
          out[#out + 1] = "\\path[" .. style .. " plane] " .. table.concat(r, " -- ") .. " -- cycle;"
        end
        curve(style, function(t) return world(s, t, 0) end, 0, 360, 120)
        if K.bool(m.axes, true) then
          local n = world(s, 0, 90)
          local vis = vw.depth(n) >= 0
          local x, y = vw.proj(n)
          local t = back
          t[#t + 1] = "\\draw[" .. style .. " axis] " .. P(V.scale(-1, n)) .. " -- " .. P(n) .. ";"
          t = vis and front or back
          t[#t + 1] = "\\path[" .. style .. " pole] " .. pt(x, y) .. " circle[radius=0.05];"
          local name = ({ horizontal = L(lang, "Zenit", "zenith"), equatorial = L(lang, "Himmelsnordpol", "north celestial pole"),
            ecliptic = L(lang, "Ekliptikpol", "ecliptic pole"), galactic = L(lang, "galaktischer Pol", "galactic pole"),
            supergalactic = L(lang, "supergalaktischer Pol", "supergalactic pole") })[id]
          if K.bool(m.names, true) then text(3, "astro coordinate label," .. style .. " text", x, y, name, 7, around(x)) end
          if y > 0.8 * R then used[#used + 1] = deg(math.atan(y, x)) end
        end
        if K.bool(m.names, true) then
          -- Schnittpunkte des Kreises mit dem Umriss
          local n = world(s, 0, 90)
          local x, y = vw.proj(n)
          local a = deg(math.atan(y, x)) - 90
          if gap(a + 180) > gap(a) + 1 then a = a + 180 end
          if gap(a) < 9 then a = a + 9 end
          used[#used + 1] = a
          a = (a + 180) % 360 - 180
          text(1, "astro coordinate label," .. style .. " text", (R + 0.08) * cos(rad(a)), (R + 0.08) * sin(rad(a)),
            L(lang, CIRCLE[id][1], CIRCLE[id][2]), 7, abs(a) <= 90 and { "west", "south west", "north west" } or { "east", "south east", "north east" })
        end
        if id == "horizontal" and K.bool(m.compass, true) then
          local dir = { N = 0, [L(lang, "O", "E")] = 90, S = 180, W = 270 }
          for _, d in ipairs({ "N", L(lang, "O", "E"), "S", "W" }) do
            local x, y = vw.proj(world(s, dir[d] - (c.south and 180 or 0), 0))
            out[#out + 1] = "\\node[astro coordinate compass] at " .. pt(0.87 * x, 0.87 * y) .. " {" .. d .. "};"
          end
        end
      end
    end
    -- Ziele: Bogen der Laenge und der Breite im System main
    local style = "astro coordinate " .. (main.key == "hourangle" and "equatorial" or main.key)
    local arcs = K.bool(m.arcs, true)
    local o0 = world(main, 0, 0)
    for i, tg in ipairs(targetlist(list, reg)) do
      local lon, lat = C.coords(C.target(tg, c.jd), main, c)
      local w = world(main, lon, lat)
      if arcs then
        local signed = lon
        if main.key == "hourangle" and lon > 180 then signed = lon - 360 end
        local foot = world(main, lon, 0)
        local r = { "(0,0)" }
        local n = max(2, math.ceil(abs(signed) / 4))
        if K.bool(m.sectors, true) then
          for k = 0, n do r[#r + 1] = P(world(main, signed * k / n, 0)) end
          out[#out + 1] = "\\path[astro coordinate sector 1] " .. table.concat(r, " -- ") .. " -- cycle;"
          r, n = { "(0,0)" }, max(2, math.ceil(abs(lat) / 4))
          for k = 0, n do r[#r + 1] = P(world(main, lon, lat * k / n)) end
          out[#out + 1] = "\\path[astro coordinate sector 2] " .. table.concat(r, " -- ") .. " -- cycle;"
        end
        back[#back + 1] = "\\draw[astro coordinate ray] " .. P(o0) .. " -- (0,0) -- " .. P(foot) .. " (0,0) -- " .. P(w) .. ";"
        curve("astro coordinate circle", function(t) return world(main, lon, t) end, lat >= 0 and lat or 0, 90)
        curve("astro coordinate arc 1", function(t) return world(main, t, 0) end, 0, signed)
        curve("astro coordinate arc 2", function(t) return world(main, lon, t) end, 0, lat)
        local a, b = lonlat(main, lon, lat, m, lang)
        local s1, s2 = SYM[main.key][1], SYM[main.key][2]
        local vals = K.bool(m.values, false)
        local x1, y1 = vw.proj(V.scale(0.55, world(main, signed / 2, 0)))
        local x2, y2 = vw.proj(V.scale(0.62, world(main, lon, lat / 2)))
        local all = { "center", "south", "north", "west", "east" }
        text(2, "astro coordinate value 1", x1, y1, vals and "$" .. s1 .. "=$~" .. a or "$" .. s1 .. "$", 8, all)
        text(2, "astro coordinate value 2", x2, y2, vals and "$" .. s2 .. "=$~" .. b or "$" .. s2 .. "$", 8, all)
      end
      local vis = vw.depth(w) >= 0
      nodes[#nodes + 1] = "\\path[astro coordinate target" .. (vis and "" or ",astro coordinate target hidden") .. "] " .. P(w) .. " circle[radius=0.08];"
      local x, y = vw.proj(w)
      T.block(x, y, 0.06)
      text(0, "astro coordinate target label", x, y, tname(tg, lang), 8, around(x))
    end
    if ORIGIN[main.key] then
      nodes[#nodes + 1] = "\\path[astro coordinate origin] " .. P(o0) .. " circle[radius=0.06];"
      local x, y = vw.proj(o0)
      text(1, "astro coordinate label", x, y, ORIGIN[main.key], 8, { "north", "north east", "north west" })
    end
    table.sort(texts, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
    for _, t in ipairs(texts) do
      nodes[#nodes + 1] = "\\node[" .. t[3] .. ",anchor=" .. T.place(t[4], t[5], t[6], t[7], t[8]) .. "] at " .. pt(t[4], t[5]) .. " {" .. t[6] .. "};"
    end
    for _, t in ipairs({ back, front, nodes }) do for _, x in ipairs(t) do out[#out + 1] = x end end
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Karte des ganzen Himmels in einem System, mit den Grundkreisen der anderen
  ---------------------------------------------------------------------------
  local SD
  A.coordmap = guard(function(reg, date, list, spec, defsite, lang)
    SD = SD or require('hhgym-base-skydata')
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    local s = C.system(m.system or "equatorial", m.epoch)
    local proj = Pr[K.trim(tostring(m.projection or "hammer"))]
    if not proj then error("projection=" .. tostring(m.projection) .. " unbekannt", 0) end
    local W = (K.eval(m.width or "12") or 12) / 2
    local k = W / proj(math.pi, 0)
    local _, top = proj(0, math.pi / 2)
    top = k * top
    local mid = K.eval(m.centre and tostring(m.centre):match("^%-?[%d%.]+$") or m["centre longitude"]
      or (({ equatorial = 180, ecliptic = 180, horizontal = c.south and 0 or 180 })[s.key] or 0))
    c.centre = nil
    local dir = (s.key == "horizontal" or s.key == "hourangle") and 1 or -1
    if m.direction then dir = K.trim(tostring(m.direction)) == "right" and 1 or -1 end
    local M = C.frame(s, c)
    local function XY(l, b)                               -- l: Laenge ab der Mitte in [-180, 180]
      local x, y = proj(rad(l), rad(b))
      return dir * k * x, k * y
    end
    local function rel(lon) return (lon - mid + 180) % 360 - 180 end
    local function hub(v) return C.angles(C.apply(M, v)) end
    local out = { "\\begin{scope}" }
    -- Rand
    local rim = {}
    for b = -90, 90, 3 do rim[#rim + 1] = pt(XY(180, b)) end
    for b = 90, -90, -3 do rim[#rim + 1] = pt(XY(-180, b)) end
    if m.projection and K.trim(tostring(m.projection)) == "plate" then
      rim = { pt(XY(180, -90)), pt(XY(180, 90)), pt(XY(-180, 90)), pt(XY(-180, -90)) }
    end
    rim = table.concat(rim, " -- ") .. " -- cycle"
    out[#out + 1] = "\\path[astro map sky] " .. rim .. ";"
    out[#out + 1] = "\\begin{scope}\\clip " .. rim .. ";"
    -- Linienzug aus {Laenge, Breite}; am Kartenrand getrennt
    local function line(style, pts)
      local cur, last = {}, nil
      local function flush() if #cur > 1 then out[#out + 1] = "\\draw[" .. style .. "] " .. table.concat(cur, " -- ") .. ";" end cur = {} end
      for _, q in ipairs(pts) do
        local l = rel(q[1])
        if last and abs(l - last[1]) > 180 then             -- bis zum Rand und auf der anderen Seite weiter
          local e = l < last[1] and 180 or -180
          local t = (e - last[1]) / (l + 2 * e - last[1])
          local b = last[2] + t * (q[2] - last[2])
          cur[#cur + 1] = pt(XY(e, b))
          flush()
          cur[1] = pt(XY(-e, b))
        end
        cur[#cur + 1] = pt(XY(l, q[2]))
        last = { l, q[2] }
      end
      flush()
    end
    -- Milchstrasse: je Laengenstreifen die Abschnitte zwischen den Raendern (gerade-ungerade)
    if K.bool(m["milky way"], true) then
      local step = 2
      local gl, gb = hub(C.transpose(C.frame(C.system("galactic"), c))[3] and C.apply(C.transpose(C.frame(C.system("galactic"), c)), { 0, 0, 1 }))
      local ref = floor((rel(gl) + 180) / step + 0.5)        -- Streifen durch den galaktischen Pol: dort ist aussen
      local levels, names = {}, {}
      for _, ring in ipairs(SD.milkyway) do
        if not levels[ring[1]] then levels[ring[1]] = {} names[#names + 1] = ring[1] end
        local q, t = ring[2], {}
        for i = 1, #q, 2 do local l, b = hub(C.vector(q[i], q[i + 1])) t[#t + 1] = { rel(l) + 180.00137, b } end -- nie genau auf einem Streifen
        table.insert(levels[ring[1]], t)
      end
      local n = 360 // step
      for _, name in ipairs(names) do
        local cr = {}
        for i = 0, n do cr[i] = {} end
        for _, t in ipairs(levels[name]) do
          for i = 1, #t do
            local a, b = t[i], t[i % #t + 1]
            local d = (b[1] - a[1] + 180) % 360 - 180
            local l0, l1, b0, b1 = a[1], a[1] + d, a[2], b[2]
            if d < 0 then l0, l1, b0, b1 = l1, l0, b1, b0 end
            for j = math.ceil(l0 / step), math.ceil(l1 / step) - 1 do
              local y = b0 + (j * step - l0) / (l1 - l0) * (b1 - b0)
              table.insert(cr[j % n], y)
            end
          end
        end
        cr[n] = cr[0]
        for i = 0, n - 1 do table.sort(cr[i]) end
        local below = 0
        for _, y in ipairs(cr[ref % n]) do if y < gb then below = below + 1 end end
        local function spans(i)
          local r, t = {}, {}
          if below % 2 == 1 then t[1] = -90 end
          for _, y in ipairs(cr[i]) do t[#t + 1] = y end
          if #t % 2 == 1 then t[#t + 1] = 90 end
          for j = 1, #t, 2 do r[#r + 1] = { t[j], t[j + 1] } end
          return r
        end
        local path = {}
        local prev = spans(0)
        for i = 0, n - 1 do
          local nxt = spans(i + 1)
          local l0, l1 = i * step - 180, (i + 1) * step - 180
          local function quad(a, b)
            local q = {}
            local function edge(l, y0, y1)
              local e = max(1, math.ceil(abs(y1 - y0) / 20))
              for j = 0, e do q[#q + 1] = pt(XY(l, y0 + (y1 - y0) * j / e)) end
            end
            edge(l0, a[1], a[2]) edge(l1, b[2], b[1])
            path[#path + 1] = table.concat(q, "--") .. "--cycle"
          end
          if #prev == #nxt then for j = 1, #prev do quad(prev[j], nxt[j]) end
          else
            for _, a in ipairs(prev) do                    -- Luecke geht auf oder zu: ueberlappende Abschnitte verbinden
              for _, b in ipairs(nxt) do
                if a[1] < b[2] and b[1] < a[2] then quad(a, b) end
              end
            end
          end
          prev = nxt
        end
        if #path > 0 then out[#out + 1] = "\\fill[astro map milky way " .. name:sub(-1) .. "] " .. table.concat(path, " ") .. ";" end
      end
    end
    -- Netz
    local g = K.eval(m.grid ~= false and tostring(m.grid or "30"):match("^%d+$") or "0") or 0
    if g > 0 then
      for b = -90 + g, 90 - g, g do local t = {} for l = -180, 180, 4 do t[#t + 1] = pt(XY(l, b)) end out[#out + 1] = "\\draw[astro map grid] " .. table.concat(t, " -- ") .. ";" end
      for l = 0, 359, g do
        local t = {}
        for b = -90, 90, 3 do t[#t + 1] = pt(XY(rel(l), b)) end
        out[#out + 1] = "\\draw[astro map grid] " .. table.concat(t, " -- ") .. ";"
      end
    end
    if K.bool(m.lines, false) then
      for _, ln in ipairs(SD.lines) do
        local q, t = ln[2], {}
        for i = 1, #q, 2 do t[#t + 1] = { hub(C.vector(q[i], q[i + 1])) } end
        line("astro map line", t)
      end
    end
    local mag = K.eval(m.stars == nil and "3.5" or (tostring(m.stars) == "false" and "-9" or tostring(m.stars))) or 3.5
    for _, st in ipairs(SD.stars) do
      if st[3] <= mag then
        local l, b = hub(C.vector(st[1], st[2]))
        out[#out + 1] = "\\fill[astro map star] " .. pt(XY(rel(l), b)) .. " circle[radius=" .. f3(max(0.3, (mag + 1 - st[3]) * 0.32)) .. "pt];"
      end
    end
    -- Ziele (gezeichnet werden sie zuletzt)
    local T, marks, spots = placer(), {}, {}
    for _, tg in ipairs(targetlist(list, reg)) do
      if tg.kind == "body" and not c.jd then error("Datum fehlt", 0) end
      local l, b = C.coords(C.target(tg, c.jd or 2451545), s, c)
      local x, y = XY(rel(l), b)
      spots[#spots + 1] = { x, y }
      marks[#marks + 1] = "\\path[astro coordinate target] " .. pt(x, y) .. " circle[radius=0.07];"
      marks[#marks + 1] = "\\node[astro coordinate target label,anchor=" .. T.place(x, y, tname(tg, lang), 8, around(x > 0.75 * W and -1 or 1)) .. "] at " .. pt(x, y) .. " {" .. tname(tg, lang) .. "};"
    end
    -- Grundkreise
    local labels = {}
    local own = s.key == "hourangle" and "equatorial" or s.key
    local circ = m.circles == nil and (own == "galactic" and "equatorial; ecliptic" or (own == "ecliptic" and "equatorial; galactic" or "ecliptic; galactic")) or tostring(m.circles)
    if circ ~= "none" and circ ~= "false" then
      for n, o in ipairs(systems(circ, m, "")) do
        local T2 = C.transpose(C.frame(o, c))
        local style = "astro coordinate " .. (o.key == "hourangle" and "equatorial" or o.key)
        local t, best = {}, nil
        for l = 0, 360, 2 do
          local lo, la = hub(C.apply(T2, C.vector(l, 0)))
          t[#t + 1] = { lo, la }
          local x, y = XY(rel(lo), la)
          -- Name an einer ruhigen Stelle: fern vom Rand und von anderen Namen
          local x2, y2 = XY(rel((hub(C.apply(T2, C.vector(l + 2, 0))))), select(2, hub(C.apply(T2, C.vector(l + 2, 0)))))
          local d = sqrt((x2 - x) ^ 2 + (y2 - y) ^ 2)
          local score = d < 0.001 and -9 or -abs(abs(x) / W - 0.45) - 0.8 * abs(y2 - y) / d
          local len = Lb.textsize(L(lang, CIRCLE[o.key][1], CIRCLE[o.key][2]), 7) / 2 + 0.1
          for _, q in ipairs({ -1, 1 }) do                 -- Enden des Textes in der Karte
            local ex, ey = x + q * len * (x2 - x) / max(d, 0.001), y + q * len * (y2 - y) / max(d, 0.001)
            if (ex / W) ^ 2 + (ey / top) ^ 2 > 0.8 then score = score - 3 end
          end
          for _, b in ipairs(spots) do score = score - max(0, 1.1 - sqrt((x - b[1] - 0.3) ^ 2 + (y - b[2]) ^ 2)) end
          for _, b in ipairs(labels) do score = score - max(0, 1.6 - sqrt((x - b[1]) ^ 2 + (y - b[2]) ^ 2)) end
          if abs(la) < 65 and (not best or score > best[3]) then best = { x, y, score, l } end
        end
        line(style, t)
        if best then
          local x2, y2 = (function(l) local lo, la = hub(C.apply(T2, C.vector(l, 0))) return XY(rel(lo), la) end)(best[4] + 3)
          local a = deg(math.atan(y2 - best[2], x2 - best[1]))
          if a > 90 then a = a - 180 elseif a < -90 then a = a + 180 end
          labels[#labels + 1] = { best[1], best[2], "\\node[astro coordinate label," .. style .. " text,anchor=south,rotate=" .. f3(a) .. "] at " ..
            pt(best[1], best[2]) .. " {" .. L(lang, CIRCLE[o.key][1], CIRCLE[o.key][2]) .. "};" }
        end
        if K.bool(m.poles, false) then
          for _, q in ipairs({ 1, -1 }) do
            local l, b = hub(C.apply(T2, { 0, 0, q }))
            out[#out + 1] = "\\path[" .. style .. " pole] " .. pt(XY(rel(l), b)) .. " circle[radius=0.06];"
          end
        end
      end
    end
    do local t = {} for l = -180, 180, 4 do t[#t + 1] = pt(XY(l, 0)) end
      out[#out + 1] = "\\draw[astro coordinate " .. own .. "] " .. table.concat(t, " -- ") .. ";" end
    out[#out + 1] = "\\end{scope}"
    out[#out + 1] = "\\draw[astro map frame] " .. rim .. ";"
    if K.bool(m.names, true) then for _, b in ipairs(labels) do out[#out + 1] = b[3] end end
    -- Zahlen am Netz
    if g > 0 and K.bool(m.numbers, true) then
      for l = 0, 359, g do
        local r = rel(l)
        if abs(abs(r) - 180) > 1 then
          local x, y = XY(r, 0)
          out[#out + 1] = "\\node[astro map number,anchor=north] at " .. pt(x, y) .. " {$" .. (s.hours and fmtnum(l / 15, l % 15 == 0 and 0 or 1, lang) .. "^{\\mathrm{h}}" or l .. "^\\circ") .. "$};"
        end
      end
      for b = -90 + g, 90 - g, g do
        if b ~= 0 then
          local x, y = XY(-180 * dir, b)
          out[#out + 1] = "\\node[astro map number,anchor=" .. (b > 0 and "south east" or "north east") .. "] at " .. pt(x, y) .. " {$" .. (b > 0 and "+" or "") .. b .. "^\\circ$};"
        end
      end
    end
    if s.key == "horizontal" then
      for _, q in ipairs({ { 0, "N" }, { 90, L(lang, "O", "E") }, { 180, "S" }, { 270, "W" } }) do
        local x, y = XY(rel(q[1] - (c.south and 180 or 0)), 0)
        if abs(abs(x) - W) > 0.01 then out[#out + 1] = "\\node[astro coordinate compass,anchor=south] at " .. pt(x, y) .. " {" .. q[2] .. "};" end
      end
    end
    for _, x in ipairs(marks) do out[#out + 1] = x end
    if K.bool(m.title, false) then
      out[#out + 1] = "\\node[astro map title] at " .. pt(0, top + 0.35) .. " {" .. sysname(s, lang) .. "};"
    end
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Sternzeituhr: Blick vom Himmelsnordpol; der Meridian zeigt auf die Sternzeit
  ---------------------------------------------------------------------------
  A.siderealclock = guard(function(reg, date, list, spec, defsite, lang)
    local m = K.parse(spec).map
    local c = context(reg, date, m, defsite)
    if not c.jd then error("Datum fehlt", 0) end
    c.centre = c.centre or "topocentric"
    local R = K.eval(m.radius or "3") or 3
    local st = C.sidereal(c.jd, c.site.lon).last * 15
    -- Rektaszension a -> Winkel im Bild: Meridian oben, Osten (steigende RA) links herum
    local function W(a) return 90 + a - st end
    local function at(w, r) return pt(r * cos(rad(w)), r * sin(rad(w))) end
    local out = { "\\begin{scope}", "\\path[astro clock face] (0,0) circle[radius=" .. f3(R) .. "];" }
    for h = 0, 23.5, 0.5 do
      local full = h % 1 == 0
      out[#out + 1] = "\\draw[astro clock tick] " .. at(W(15 * h), R) .. " -- " .. at(W(15 * h), R - (full and 0.18 or 0.1)) .. ";"
      if full and (h % 2 == 0 or R >= 2.4) then
        out[#out + 1] = "\\node[astro clock number] at " .. at(W(15 * h), R - 0.38) .. " {" .. floor(h) .. "};"
      end
    end
    out[#out + 1] = "\\draw[astro clock meridian] (0,0) -- " .. pt(0, R + 0.35) .. ";"
    out[#out + 1] = "\\node[astro coordinate label,anchor=south] at " .. pt(0, R + 0.35) .. " {" .. L(lang, "Meridian (Süden)", "meridian (south)") .. "};"
    local vals = K.bool(m.values, true)
    local function arc(style, a, b, r, text, value)          -- Pfeil von Rektaszension a nach b
      local w0, w1 = W(a), W(b)
      out[#out + 1] = "\\draw[" .. style .. "] " .. at(w0, r) .. " arc[start angle=" .. f3(w0) .. ", end angle=" .. f3(w1) .. ", radius=" .. f3(r) .. "];"
      local w = (w0 + w1) / 2
      out[#out + 1] = "\\node[" .. style .. " text] at " .. at(w, r) .. " {" .. (vals and "$" .. text .. "=$~" .. value or "$" .. text .. "$") .. "};"
    end
    local E0 = W(0)
    out[#out + 1] = "\\draw[astro clock equinox] (0,0) -- " .. at(E0, R) .. ";"
    out[#out + 1] = "\\node[astro coordinate label] at " .. at(E0, R + 0.25) .. " {$\\Upsilon$};"
    local function hm(x) local n = floor(abs(x) * 4 + 0.5) return (x < 0 and "$-$" or "") .. string.format("%d:%02d", n // 60, n % 60) end
    arc("astro clock arc time", 0, st, 0.3 * R, "\\theta", hm(st))
    local n = 0
    for _, tg in ipairs(targetlist(list, reg)) do
      local ra = C.coords(C.target(tg, c.jd), C.system("equatorial date"), c)
      local w = W(ra)
      out[#out + 1] = "\\draw[astro clock hour circle] (0,0) -- " .. at(w, R) .. ";"
      out[#out + 1] = "\\path[astro coordinate target] " .. at(w, R) .. " circle[radius=0.08];"
      local ww = (w + 180) % 360 - 180
      local anchor = abs(ww) < 60 and "west" or (abs(ww) > 120 and "east" or (ww > 0 and (ww < 90 and "south west" or "south east") or "north"))
      out[#out + 1] = "\\node[astro coordinate target label,anchor=" .. anchor .. "] at " .. at(w, R + 0.12) .. " {" .. tname(tg, lang) .. "};"
      if n == 0 and K.bool(m.arcs, true) then
        arc("astro clock arc ra", 0, ra, 0.5 * R, "\\alpha", hm(ra))
        local h = (st - ra + 180) % 360 - 180
        arc("astro clock arc hour", ra + h, ra, 0.7 * R, "H", hm(h))
      end
      n = n + 1
    end
    if K.bool(m.sun, false) then
      local ra = C.coords(C.target({ kind = "body", key = "sun" }, c.jd), C.system("equatorial date"), c)
      out[#out + 1] = "\\path[astro clock sun] " .. at(W(ra), R) .. " circle[radius=0.16];"
      out[#out + 1] = "\\node[astro coordinate label] at " .. at(W(ra), R + 0.5) .. " {" .. L(lang, "Sonne", "Sun") .. "};"
    end
    out[#out + 1] = "\\path[astro clock earth] (0,0) circle[radius=0.14];"
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)

  ---------------------------------------------------------------------------
  -- Sterntag und Sonnentag (Blick vom Nordpol der Ekliptik, Winkel uebertrieben)
  ---------------------------------------------------------------------------
  A.siderealday = guard(function(spec, lang)
    local m = K.parse(spec).map
    local R = K.eval(m.radius or "4") or 4
    local a = K.eval(m.angle or "35") or 35
    local r = K.eval(m["earth radius"] or "0.45") or 0.45
    local w0 = -90 - a / 2
    local w1 = w0 + a
    local function at(w, q, x, y) return pt((x or 0) + q * cos(rad(w)), (y or 0) + q * sin(rad(w))) end
    local out = { "\\begin{scope}" }
    out[#out + 1] = "\\draw[astro day orbit] " .. at(w0 - 18, R) .. " arc[start angle=" .. f3(w0 - 18) .. ", end angle=" .. f3(w1 + 18) .. ", radius=" .. f3(R) .. "];"
    out[#out + 1] = "\\path[astro day sun] (0,0) circle[radius=0.35];"
    local names = K.bool(m.labels, true)
    if names then out[#out + 1] = "\\node[astro day label,anchor=south] at (0,0.4) {" .. L(lang, "Sonne", "Sun") .. "};" end
    local star = w0 + 180                                     -- Richtung zum fernen Stern
    for i, w in ipairs({ w0, w1 }) do
      local x, y = R * cos(rad(w)), R * sin(rad(w))
      out[#out + 1] = "\\draw[astro day sun ray] " .. at(w + 180, r, x, y) .. " -- " .. at(w + 180, R - 0.35, x, y) .. ";"
      if i == 2 then out[#out + 1] = "\\draw[astro day star ray] " .. at(star, r, x, y) .. " -- " .. at(star, 0.75 * R, x, y) .. ";"
        if names then out[#out + 1] = "\\node[astro day label,anchor=south] at " .. at(star, 0.75 * R, x, y) .. " {" .. L(lang, "zum Stern", "to the star") .. "};" end
        out[#out + 1] = "\\draw[astro day angle] " .. at(star, 0.45 * R, x, y) .. " arc[start angle=" .. f3(star) .. ", end angle=" .. f3(star + a) .. ", radius=" .. f3(0.45 * R) .. "];"
        if names then out[#out + 1] = "\\node[astro day label] at " .. at(star + a / 2, 0.45 * R + 0.3, x, y) .. " {$\\approx 1^\\circ$};" end
      end
      out[#out + 1] = "\\path[astro day earth] " .. pt(x, y) .. " circle[radius=" .. f3(r) .. "];"
      out[#out + 1] = "\\path[astro day observer] " .. at(star, r, x, y) .. " circle[radius=0.07];"
      if i == 2 then
        out[#out + 1] = "\\path[astro day observer 2] " .. at(star + a, r, x, y) .. " circle[radius=0.07];"
      end
      if names then
        out[#out + 1] = "\\node[astro day label,align=center,anchor=" .. (i == 1 and "north east" or "north west") .. "] at " .. at(w, r + 0.1, x, y) .. " {" ..
          (i == 1 and L(lang, "Mittag, Stern und\\\\Sonne im Süden", "noon, star and\\\\Sun in the south") or
          L(lang, "Stern wieder im Süden: \\SI{23}{\\hour}\\,\\SI{56}{\\minute}\\,\\SI{4}{\\second}\\\\Sonne wieder im Süden: \\SI{24}{\\hour}",
            "star in the south again: \\SI{23}{\\hour}\\,\\SI{56}{\\minute}\\,\\SI{4}{\\second}\\\\Sun in the south again: \\SI{24}{\\hour}")) .. "};"
      end
    end
    out[#out + 1] = "\\end{scope}"
    return table.concat(out, "\n")
  end)
end
