-- hhgym-base-observe.lua -- Beobachtungsplanung: Orte, Ziele, Hoehe, Luftmasse,
-- Auf- und Untergaenge, Daemmerung, Sichtbarkeit ueber Nacht und Jahr
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
--
-- Zeiten als Julianisches Datum (UT), Winkel in Grad, Azimut von Norden ueber Osten.
--   local O = require('hhgym-base-observe')
--   O.site(spec, reg)            Ort: Name (eingebaut oder registriert) oder "Laenge,Breite[,Hoehe]"
--   O.target(spec, reg)          Ziel: Stern-/Messiername, Koerper (sun, moon, jupiter, ceres ...),
--                                "Name=RA Dec" (RA hh:mm:ss, Dec +dd:mm:ss; zwei Zahlen: Grad)
--   O.altaz(tg, jd, site)        Hoehe, Azimut, Stundenwinkel (Mond topozentrisch)
--   O.moved(tg, jd)              fester Ort (J2000) mit Eigenbewegung; O.precangles(jd) Praezessionswinkel
--   O.refraction(alt, seen)      Hebung am Himmel zur wahren (seen: zur gesehenen) Hoehe
--   O.airmass(alt)               Luftmasse nach Pickering (2002)
--   O.night(jd, site)            Sonnenunter-/aufgang und Daemmerungen um die Nacht nach jd
--   O.riseset(tg, jd, site)      Auf-, Untergang, Kulmination am Ortstag von jd
--   O.observable(tg, night, site, alt, sunalt)  Stunden ueber alt bei Sonne unter sunalt
-- Quellen: J. Meeus, Astronomical Algorithms (Kap. 15 Auf-/Untergaenge, Kap. 21
-- Praezession); Sterne aus dem Yale Bright Star Catalogue (5. Aufl., J2000),
-- Messierobjekte nach der Messier-Liste (J2000).
local A = require('hhgym-base-astro')
local E = require('hhgym-base-ephem')
local K = require('hhgym-base')
local sin, cos, asin, atan, sqrt, floor = math.sin, math.cos, math.asin, math.atan, math.sqrt, math.floor
local rad, deg = math.rad, math.deg
local function sd(x) return sin(rad(x)) end
local function cd(x) return cos(rad(x)) end

local O = {}

-- Eingebaute Orte: Laenge (Ost +), Breite, Hoehe (m)
O.sites = {
  orm = { "Roque de los Muchachos (La Palma)", -17.8792, 28.7606, 2396 },
  teide = { "Observatorio del Teide", -16.5097, 28.3008, 2390 },
  calaralto = { "Calar Alto", -2.5461, 37.2236, 2168 },
  paranal = { "Paranal", -70.4042, -24.6272, 2635 },
  lasilla = { "La Silla", -70.7345, -29.2563, 2400 },
  pachon = { "Cerro Pachón", -70.7366, -30.2407, 2715 },
  maunakea = { "Mauna Kea", -155.4681, 19.8206, 4207 },
  kittpeak = { "Kitt Peak", -111.5967, 31.9583, 2096 },
  sidingspring = { "Siding Spring", 149.0661, -31.2733, 1165 },
  sutherland = { "Sutherland (SAAO)", 20.8107, -32.3760, 1798 },
  wendelstein = { "Wendelstein", 12.0119, 47.7036, 1838 },
  greenwich = { "Greenwich", 0.0, 51.4769, 46 },
  berlin = { "Berlin", 13.405, 52.52, 34 },
}
O.sites.lapalma = O.sites.orm

-- Helle Sterne (Name, RA, Dec in Grad J2000, V) aus dem Yale Bright Star Catalogue
O.stars = {
  {"Alpheratz", 2.0971, 29.0906, 2.06},
  {"Caph", 2.2946, 59.1497, 2.27},
  {"Ankaa", 6.5708, -42.3061, 2.39},
  {"Schedar", 10.1271, 56.5372, 2.23},
  {"Diphda", 10.8975, -17.9867, 2.04},
  {"Navi", 14.1771, 60.7167, 2.47},
  {"Mirach", 17.4329, 35.6206, 2.06},
  {"Polaris", 37.9529, 89.2642, 2.02},
  {"Achernar", 24.4288, -57.2367, 0.46},
  {"Almach", 30.9750, 42.3297, 2.26},
  {"Hamal", 31.7933, 23.4625, 2.00},
  {"Menkar", 45.5700, 4.0897, 2.53},
  {"Algol", 47.0421, 40.9556, 2.12},
  {"Mirfak", 51.0808, 49.8611, 1.79},
  {"Aldebaran", 68.9800, 16.5092, 0.85},
  {"Capella", 79.1725, 45.9981, 0.08},
  {"Rigel", 78.6346, -8.2017, 0.12},
  {"Bellatrix", 81.2829, 6.3497, 1.64},
  {"Elnath", 81.5729, 28.6075, 1.65},
  {"Mintaka", 83.0017, -0.2992, 2.23},
  {"Arneb", 83.1825, -17.8222, 2.58},
  {"Alnilam", 84.0533, -1.2019, 1.70},
  {"Alnitak", 85.1896, -1.9428, 2.05},
  {"Saiph", 86.9392, -9.6697, 2.06},
  {"Betelgeuse", 88.7929, 7.4069, 0.50},
  {"Menkalinan", 89.8821, 44.9475, 1.90},
  {"Mirzam", 95.6750, -17.9558, 1.98},
  {"Canopus", 95.9879, -52.6958, -0.72},
  {"Alhena", 99.4279, 16.3992, 1.93},
  {"Sirius", 101.2871, -16.7161, -1.46},
  {"Adhara", 104.6562, -28.9722, 1.50},
  {"Wezen", 107.0979, -26.3933, 1.84},
  {"Aludra", 111.0238, -29.3031, 2.45},
  {"Castor", 113.6500, 31.8883, 1.98},
  {"Procyon", 114.8254, 5.2250, 0.38},
  {"Pollux", 116.3287, 28.0261, 1.14},
  {"Naos", 120.8963, -40.0033, 2.25},
  {"Avior", 125.6283, -59.5097, 1.86},
  {"Suhail", 136.9992, -43.4325, 2.21},
  {"Miaplacidus", 138.3000, -69.7172, 1.68},
  {"Aspidiske", 139.2725, -59.2753, 2.25},
  {"Alphard", 141.8967, -8.6586, 1.98},
  {"Regulus", 152.0929, 11.9672, 1.35},
  {"Merak", 165.4604, 56.3825, 2.37},
  {"Dubhe", 165.9321, 61.7508, 1.79},
  {"Zosma", 168.5271, 20.5236, 2.56},
  {"Denebola", 177.2650, 14.5719, 2.14},
  {"Phecda", 178.4575, 53.6947, 2.44},
  {"Gienah", 183.9517, -17.5419, 2.59},
  {"Acrux", 186.6496, -63.0992, 1.33},
  {"Gacrux", 187.7913, -57.1133, 1.63},
  {"Mimosa", 191.9300, -59.6886, 1.25},
  {"Alioth", 193.5071, 55.9597, 1.77},
  {"Mizar", 200.9812, 54.9253, 2.27},
  {"Spica", 201.2983, -11.1614, 0.98},
  {"Alkaid", 206.8850, 49.3133, 1.86},
  {"Hadar", 210.9558, -60.3731, 0.61},
  {"Menkent", 211.6708, -36.3700, 2.06},
  {"Arcturus", 213.9154, 19.1825, -0.04},
  {"Rigil Kentaurus", 219.8996, -60.8353, -0.01},
  {"Kochab", 222.6763, 74.1556, 2.08},
  {"Alphecca", 233.6721, 26.7147, 2.23},
  {"Dschubba", 240.0833, -22.6217, 2.32},
  {"Antares", 247.3517, -26.4319, 0.96},
  {"Atria", 252.1662, -69.0278, 1.92},
  {"Sabik", 257.5946, -15.7247, 2.43},
  {"Shaula", 263.4021, -37.1039, 1.63},
  {"Sargas", 264.3300, -42.9978, 1.87},
  {"Rasalhague", 263.7337, 12.5600, 2.08},
  {"Girtab", 265.6221, -39.0300, 2.41},
  {"Eltanin", 269.1517, 51.4889, 2.23},
  {"Kaus Australis", 276.0429, -34.3847, 1.85},
  {"Vega", 279.2346, 38.7836, 0.03},
  {"Nunki", 283.8163, -26.2967, 2.02},
  {"Ascella", 285.6529, -29.8803, 2.60},
  {"Altair", 297.6958, 8.8683, 0.77},
  {"Peacock", 306.4121, -56.7350, 1.94},
  {"Sadr", 305.5571, 40.2567, 2.20},
  {"Deneb", 310.3579, 45.2803, 1.25},
  {"Alderamin", 319.6450, 62.5856, 2.44},
  {"Enif", 326.0467, 9.8750, 2.39},
  {"Alnair", 332.0583, -46.9611, 1.74},
  {"Fomalhaut", 344.4129, -29.6222, 1.16},
  {"Scheat", 345.9438, 28.0828, 2.42},
  {"Markab", 346.1904, 15.2053, 2.49},
}
-- Eigenbewegung dieser Sterne (Bogensekunden je Jahr in RA * cos Dec und Dec) ab 0,1"; dieselbe Quelle
O.propermotions = {
  ["alpheratz"] = { 0.136, -0.163 }, ["caph"] = { 0.525, -0.181 }, ["ankaa"] = { 0.203, -0.396 },
  ["diphda"] = { 0.234, 0.033 }, ["mirach"] = { 0.178, -0.114 }, ["achernar"] = { 0.095, -0.035 },
  ["hamal"] = { 0.19, -0.148 }, ["aldebaran"] = { 0.063, -0.19 }, ["capella"] = { 0.076, -0.425 },
  ["elnath"] = { 0.022, -0.175 }, ["sirius"] = { -0.553, -1.205 }, ["castor"] = { -0.171, -0.098 },
  ["procyon"] = { -0.71, -1.023 }, ["pollux"] = { -0.628, -0.046 }, ["miaplacidus"] = { -0.162, 0.108 },
  ["regulus"] = { -0.248, 0.006 }, ["dubhe"] = { -0.119, -0.067 }, ["zosma"] = { 0.142, -0.13 },
  ["denebola"] = { -0.497, -0.114 }, ["gienah"] = { -0.161, 0.023 }, ["gacrux"] = { 0.023, -0.262 },
  ["alioth"] = { 0.112, -0.006 }, ["mizar"] = { 0.122, -0.02 }, ["alkaid"] = { -0.122, -0.011 },
  ["menkent"] = { -0.519, -0.519 }, ["arcturus"] = { -1.093, -1.998 },
  ["rigilkentaurus"] = { -3.642, 0.699 }, ["alphecca"] = { 0.121, -0.089 }, ["sabik"] = { 0.039, 0.098 },
  ["rasalhague"] = { 0.12, -0.226 }, ["kausaustralis"] = { -0.038, -0.124 }, ["vega"] = { 0.202, 0.286 },
  ["altair"] = { 0.538, 0.386 }, ["alderamin"] = { 0.151, 0.049 }, ["alnair"] = { 0.129, -0.151 },
  ["fomalhaut"] = { 0.333, -0.165 }, ["scheat"] = { 0.189, 0.137 },
}
-- Messierobjekte (Name, RA, Dec J2000, Bezeichnung)
O.messier = {
  { "M1", 83.6329, 22.0145, "Krebsnebel" }, { "M8", 270.9042, -24.3867, "Lagunennebel" },
  { "M11", 282.7750, -6.2667, "Wildentenhaufen" }, { "M13", 250.4217, 36.4599, "Herkuleshaufen" },
  { "M16", 274.7000, -13.8167, "Adlernebel" }, { "M17", 275.1083, -16.1767, "Omeganebel" },
  { "M20", 270.5958, -23.0300, "Trifidnebel" }, { "M27", 299.9013, 22.7211, "Hantelnebel" },
  { "M31", 10.6846, 41.2692, "Andromedagalaxie" }, { "M33", 23.4583, 30.6602, "Dreiecksgalaxie" },
  { "M42", 83.8221, -5.3911, "Orionnebel" }, { "M44", 130.1000, 19.9833, "Praesepe" },
  { "M45", 56.8500, 24.1167, "Plejaden" }, { "M51", 202.4696, 47.1953, "Whirlpoolgalaxie" },
  { "M57", 283.3963, 33.0292, "Ringnebel" }, { "M81", 148.8883, 69.0653, "Bodes Galaxie" },
  { "M82", 148.9675, 69.6797, "Zigarrengalaxie" }, { "M101", 210.8025, 54.3492, "Feuerradgalaxie" },
  { "M104", 189.9975, -11.6231, "Sombrerogalaxie" },
}
local function key(s) return (tostring(s):lower():gsub("[%s%-_]", "")) end
local catalog
local function cat()
  if catalog then return catalog end
  catalog = {}
  for _, s in ipairs(O.stars) do catalog[key(s[1])] = { name = s[1], ra = s[2], dec = s[3], mag = s[4],
    pm = O.propermotions[key(s[1])] } end
  for _, s in ipairs(O.messier) do catalog[key(s[1])] = { name = s[1], ra = s[2], dec = s[3], label = s[4] } end
  return catalog
end
O.catalog = cat

-- Registrierte Eintraege "kind:name=spec;;" -> Tabelle
local function regtab(reg, kind)
  local t = {}
  for k, n, v in tostring(reg or ""):gmatch("(%w+):([^=;]+)=(.-);;") do
    if k == kind then t[key(n)] = { n, v } end
  end
  return t
end

-- Sexagesimal: "hh:mm:ss", "hh mm ss", "05h35m17s" -> Zahl
local function sexa(s)
  s = K.trim(tostring(s)):gsub("[hdms°'′″\"]", " ")
  local sign = 1
  if s:match("^%-") or s:match("^−") then sign = -1 end
  s = s:gsub("^[%+%-]", ""):gsub("^−", "")
  local p = {}
  for x in s:gmatch("[%d%.]+") do p[#p + 1] = tonumber(x) end
  if #p == 0 then return nil end
  return sign * ((p[1] or 0) + (p[2] or 0) / 60 + (p[3] or 0) / 3600), #p
end
O.sexa = sexa
-- "RA Dec" in einem der Formate -> ra, dec (Grad); hours = false: die erste
-- Zahl ist auch sexagesimal ein Winkel in Grad (Laenge, Azimut)
function O.parsecoords(s, hours)
  local h = hours == false and 1 or 15
  s = K.trim(tostring(s)):gsub(",", " ")
  local toks = {}
  for x in s:gmatch("%S+") do toks[#toks + 1] = x end
  if #toks == 2 then
    local a, b = toks[1], toks[2]
    if a:find("[:hH]") then return sexa(a) * h, sexa(b) end
    return tonumber(a), tonumber(b)
  elseif #toks == 6 then
    return sexa(toks[1] .. " " .. toks[2] .. " " .. toks[3]) * h, sexa(toks[4] .. " " .. toks[5] .. " " .. toks[6])
  elseif #toks == 4 then
    return sexa(toks[1] .. " " .. toks[2]) * h, sexa(toks[3] .. " " .. toks[4])
  end
  error("Koordinaten '" .. s .. "' nicht lesbar", 0)
end

function O.site(spec, reg)
  spec = K.trim(tostring(spec or ""))
  if spec == "" then spec = "berlin" end
  local r = regtab(reg, "site")[key(spec)]
  if r then
    local m = K.parse(r[2]).map
    local s = { name = m.name or r[1], lon = K.eval(m.lon) or 0, lat = K.eval(m.lat) or 0,
      h = K.eval(m.height or "0") or 0, tz = K.eval(m.tz or "0") or 0 }
    return s
  end
  local b = O.sites[key(spec)]
  if b then return { name = b[1], lon = b[2], lat = b[3], h = b[4], tz = 0 } end
  local x = {}
  for v in spec:gmatch("[^,%s]+") do x[#x + 1] = tonumber(v) end
  if #x >= 2 then return { name = "", lon = x[1], lat = x[2], h = x[3] or 0, tz = x[4] or 0 } end
  error("Ort '" .. spec .. "' unbekannt", 0)
end

local bodies = { sun = 1, moon = 1, mercury = 1, venus = 1, mars = 1, jupiter = 1, saturn = 1,
  uranus = 1, neptune = 1, pluto = 1 }
local bodyalias = { sonne = "sun", mond = "moon", merkur = "mercury", jupiter = "jupiter",
  saturn = "saturn", uranus = "uranus", neptun = "neptune" }
function O.target(spec, reg)
  spec = K.trim(tostring(spec))
  local n, c = spec:match("^([^=]+)=(.+)$")
  if n then
    local ra, dec = O.parsecoords(c)
    return { name = K.trim(n), kind = "fixed", ra = ra, dec = dec }
  end
  local r = regtab(reg, "target")[key(spec)]
  if r then
    local m = K.parse(r[2]).map
    local ra, dec
    if m.coords then ra, dec = O.parsecoords(m.coords)
    else ra, dec = sexa(m.ra), sexa(m.dec)
      if tostring(m.ra):find("[:hH ]") then ra = ra * 15 end end
    local pm
    if m.pm then
      local a, b = tostring(m.pm):match("^%s*(%S+)[%s,;]+(%S+)%s*$")
      pm = { K.eval(a) or 0, K.eval(b) or 0 }
    end
    return { name = m.name or r[1], kind = "fixed", ra = ra, dec = dec, pm = pm }
  end
  local k = key(spec)
  k = bodyalias[k] or k
  if bodies[k] then return { name = spec, kind = "body", key = k } end
  local c2 = cat()[k]
  if c2 then return { name = c2.name, kind = "fixed", ra = c2.ra, dec = c2.dec, pm = c2.pm } end
  local ok, small = pcall(A.bodydata, k)
  if ok and small then return { name = spec, kind = "body", key = k } end
  error("Ziel '" .. spec .. "' unbekannt", 0)
end

-- Praezession J2000 -> Datum (Meeus 21.2/21.3)
function O.precangles(jd)                -- zeta, z, theta (Grad)
  local T = (jd - 2451545) / 36525
  return (2306.2181 * T + 0.30188 * T * T + 0.017998 * T ^ 3) / 3600,
    (2306.2181 * T + 1.09468 * T * T + 0.018203 * T ^ 3) / 3600,
    (2004.3109 * T - 0.42665 * T * T - 0.041833 * T ^ 3) / 3600
end
-- Ort eines festen Ziels (Aequinoktium J2000) mit Eigenbewegung bis jd
function O.moved(tg, jd)
  if not tg.pm then return tg.ra, tg.dec end
  local y = (jd - 2451545) / 365.25 / 3600
  return tg.ra + tg.pm[1] * y / cd(tg.dec), tg.dec + tg.pm[2] * y
end
function O.precess(ra, dec, jd)
  local z1, z2, th = O.precangles(jd)
  local A_ = cd(dec) * sd(ra + z1)
  local B = cd(th) * cd(dec) * cd(ra + z1) - sd(th) * sd(dec)
  local C = sd(th) * cd(dec) * cd(ra + z1) + cd(th) * sd(dec)
  return (deg(atan(A_, B)) + z2) % 360, deg(asin(math.max(-1, math.min(1, C))))
end

-- RA/Dec des Datums (Mond: topozentrisch, wenn site gegeben)
function O.radec(tg, jd, site)
  if tg.kind == "fixed" then
    local ra, dec = O.moved(tg, jd)
    return O.precess(ra, dec, jd)
  end
  local eps = E.trueobliquity(jd)
  local lon, lat, r
  if tg.key == "sun" then lon, lat = E.sun(jd)
  elseif tg.key == "moon" then
    lon, lat, r = E.moon(jd)
    local ra, dec = A.ecl2equ(lon, lat, eps)
    if site then
      local M = { r * cd(dec) * cd(ra), r * cd(dec) * sd(ra), r * sd(dec) }
      local P = E.observer(jd, site.lon, site.lat)
      local v = { M[1] - P[1], M[2] - P[2], M[3] - P[3] }
      local d = sqrt(v[1] ^ 2 + v[2] ^ 2 + v[3] ^ 2)
      return deg(atan(v[2], v[1])) % 360, deg(asin(v[3] / d)), d
    end
    return ra, dec, r
  else lon, lat = E.geo(tg.key, jd) end
  return A.ecl2equ(lon, lat, eps)
end

-- Hoehe (geometrisch), Azimut (N ueber O), Stundenwinkel
function O.altaz(tg, jd, site)
  local ra, dec = O.radec(tg, jd, site)
  local H = (E.gast(jd) + site.lon - ra) % 360
  local az, alt = A.equ2hz(H, dec, site.lat)
  return alt, az, H, ra, dec
end
function O.sunalt(jd, site) return (O.altaz({ kind = "body", key = "sun" }, jd, site)) end

-- Luftmasse (Pickering 2002), unter dem Horizont nil
function O.airmass(alt)
  if alt <= 0 then return nil end
  return 1 / sd(alt + 244 / (165 + 47 * alt ^ 1.1))
end
-- Refraktion (Grad) bei 1010 hPa und 10 Grad Celsius: zur wahren Hoehe (Saemundsson), mit
-- seen = true zur gesehenen Hoehe (Bennett); unter -1 Grad 0 (Meeus Kap. 16)
function O.refraction(alt, seen)
  if alt < -1 then return 0 end
  if seen then return math.max(0, 1 / (60 * math.tan(rad(alt + 7.31 / (alt + 4.4))))) end
  return math.max(0, 1.02 / (60 * math.tan(rad(alt + 10.3 / (alt + 5.11)))))
end
-- Hoehe zur Luftmasse (Umkehrung durch Bisektion)
function O.altforairmass(X)
  local a, b = 0.5, 90
  for _ = 1, 50 do
    local m = (a + b) / 2
    if O.airmass(m) > X then a = m else b = m end
  end
  return (a + b) / 2
end

-- Nullstellen von f(t) - level in [t0, t1]: Liste {jd, up}
local function crossings(f, t0, t1, level, step)
  step = step or 1 / 96
  local out = {}
  local ta, fa = t0, f(t0) - level
  local n = math.max(1, floor((t1 - t0) / step + 0.5))
  for i = 1, n do
    local tb = t0 + (t1 - t0) * i / n
    local fb = f(tb) - level
    if (fa < 0) ~= (fb < 0) then
      local a, b, ga = ta, tb, fa
      for _ = 1, 40 do
        local m = (a + b) / 2
        local gm = f(m) - level
        if (gm < 0) == (ga < 0) then a, ga = m, gm else b = m end
      end
      out[#out + 1] = { jd = (a + b) / 2, up = fa < 0 }
    end
    ta, fa = tb, fb
  end
  return out
end
O.crossings = crossings

-- Ortsmittag (UT) des Tages, in den jd faellt
local function localnoon(jd, site)
  local d0 = floor(jd + 0.5) - 0.5          -- 0 h UT
  return d0 + (12 - site.lon / 15) / 24
end
O.localnoon = localnoon

-- Nacht nach dem Ortsmittag des Tages von jd: Zeiten (jd) der Ereignisse; nil, wenn sie fehlen
function O.night(jd, site)
  local t0 = localnoon(jd, site)
  local t1 = t0 + 1
  local f = function(t) return O.sunalt(t, site) end
  local res = { start = t0, stop = t1 }
  local levels = { { "sunset", "sunrise", -0.8333 }, { "civil dusk", "civil dawn", -6 },
    { "nautical dusk", "nautical dawn", -12 }, { "astronomical dusk", "astronomical dawn", -18 } }
  for _, L in ipairs(levels) do
    for _, c in ipairs(crossings(f, t0, t1, L[3], 1 / 48)) do
      if c.up then res[L[2]] = res[L[2]] or c.jd else res[L[1]] = res[L[1]] or c.jd end
    end
  end
  -- Mitternacht: tiefster Sonnenstand
  local a, b = t0 + 0.25, t0 + 0.75
  for _ = 1, 50 do
    local m1, m2 = a + (b - a) / 3, b - (b - a) / 3
    if f(m1) > f(m2) then a = m1 else b = m2 end
  end
  res.midnight = (a + b) / 2
  return res
end

-- Standardhoehe fuer Auf-/Untergang (Refraktion, Radius, Parallaxe)
local function h0(tg, jd, site)
  if tg.kind == "body" and tg.key == "sun" then return -0.8333 end
  if tg.kind == "body" and tg.key == "moon" then return -0.8333 end  -- topozentrisch: Radius + Refraktion
  return -0.5667
end

-- Auf-/Untergang und Kulmination am Ortstag (Ortsmitternacht bis Ortsmitternacht)
function O.riseset(tg, jd, site)
  local t0 = localnoon(jd, site) - 0.5
  local t1 = t0 + 1
  local f = function(t) return (O.altaz(tg, t, site)) end
  local lev = h0(tg, jd, site)
  local res = {}
  for _, c in ipairs(crossings(f, t0, t1, lev, 1 / 96)) do
    if c.up then res.rise = res.rise or c.jd else res.set = res.set or c.jd end
  end
  -- Kulmination: Stundenwinkel 0 (obere)
  local g = function(t) local _, _, H = O.altaz(tg, t, site); return ((H + 180) % 360) - 180 end
  local best
  local n = 96
  local ta, ga = t0, g(t0)
  for i = 1, n do
    local tb = t0 + i / n
    local gb = g(tb)
    if ga < 0 and gb >= 0 and gb - ga < 90 then
      local a, b = ta, tb
      for _ = 1, 40 do local m = (a + b) / 2; if g(m) < 0 then a = m else b = m end end
      best = (a + b) / 2
      break
    end
    ta, ga = tb, gb
  end
  res.transit = best
  if best then res.altitude = f(best) end
  if not res.rise and not res.set then
    res.always = f(t0) > lev       -- zirkumpolar (true) oder nie sichtbar (false)
  end
  if res.rise then local _, az = O.altaz(tg, res.rise, site); res.azrise = az end
  if res.set then local _, az = O.altaz(tg, res.set, site); res.azset = az end
  return res
end

-- Intervalle in [t0, t1], in denen f(t) > level (bzw. < level bei below)
local function intervals(f, t0, t1, level, below)
  local cr = crossings(f, t0, t1, level, 1 / 96)
  local inside = (f(t0) > level) ~= (below and true or false)
  local out, start = {}, inside and t0 or nil
  for _, c in ipairs(cr) do
    if start then out[#out + 1] = { start, c.jd }; start = nil else start = c.jd end
  end
  if start then out[#out + 1] = { start, t1 } end
  return out
end
O.intervals = intervals
-- Beobachtbare Zeit (Stunden) in der Nacht nach dem Ortsmittag von jd: Ziel hoeher als alt,
-- Sonne tiefer als sunalt; Grenzen exakt aus den Schnittpunkten
function O.observable(tg, jd, site, alt, sunalt)
  local t0 = localnoon(jd, site)
  local t1 = t0 + 1
  local A_ = intervals(function(t) return O.sunalt(t, site) end, t0, t1, sunalt, true)
  if #A_ == 0 then return 0 end
  local B = intervals(function(t) return (O.altaz(tg, t, site)) end, t0, t1, alt)
  local h = 0
  for _, a in ipairs(A_) do
    for _, b in ipairs(B) do
      local lo, hi = math.max(a[1], b[1]), math.min(a[2], b[2])
      if hi > lo then h = h + (hi - lo) * 24 end
    end
  end
  return h
end

-- Winkelabstand zweier Ziele (Grad)
function O.separation(tg1, tg2, jd, site)
  local a1, d1 = O.radec(tg1, jd, site)
  local a2, d2 = O.radec(tg2, jd, site)
  local c = sd(d1) * sd(d2) + cd(d1) * cd(d2) * cd(a1 - a2)
  return deg(math.acos(math.max(-1, math.min(1, c))))
end

-- Sonne: scheinbare Rektaszension/Deklination (Grad)
local function sunradec(jd)
  local lon, lat = E.sun(jd)
  return A.ecl2equ(lon, lat, E.trueobliquity(jd))
end
O.sunradec = sunradec
local function wrap180(x) return (x + 180) % 360 - 180 end
-- Zeitgleichung (Minuten): wahre minus mittlere Sonnenzeit
function O.eot(jd)
  local ra = sunradec(jd)
  local ut = ((jd + 0.5) % 1) * 360
  return 4 * wrap180(E.gast(jd) - ra + 180 - ut)
end
-- Zeitpunkt (jd UT), zu dem die Sonne den Stundenwinkel H (Grad) hat, nahe t
local SID = 360.98564736629
local function sunatH(t, site, H)
  for _ = 1, 4 do
    local ra = sunradec(t)
    t = t - wrap180(E.gast(t) + site.lon - ra - H) / SID
  end
  return t
end
O.sunatH = sunatH
-- Sonnenereignisse am Ortstag von jd analytisch (iteriert): Durchgang, Auf-/Untergang
-- bei Hoehe h (Standard -0.8333); nil, wenn die Sonne die Hoehe nicht kreuzt
function O.sunevents(jd, site, h)
  h = h or -0.8333
  local tr = sunatH(localnoon(jd, site), site, 0)
  local res = { transit = tr }
  local _, dec = sunradec(tr)
  res.altitude = 90 - math.abs(site.lat - dec)
  local function H0(t)
    local _, d = sunradec(t)
    local c = (sd(h) - sd(site.lat) * sd(d)) / (cd(site.lat) * cd(d))
    if c > 1 then return nil, false end
    if c < -1 then return nil, true end
    return deg(math.acos(c))
  end
  for _, sgn in ipairs({ -1, 1 }) do
    local t = tr
    local ok = true
    for _ = 1, 4 do
      local hh, always = H0(t)
      if not hh then ok = false; res.always = always; break end
      local ra = sunradec(t)
      t = t - wrap180(E.gast(t) + site.lon - ra - sgn * hh) / SID
    end
    if ok then res[sgn < 0 and "rise" or "set"] = t end
  end
  if res.rise and res.set then res.length = (res.set - res.rise) * 24
  else res.length = res.always and 24 or 0 end
  return res
end

return O
