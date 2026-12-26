-- hhgym-base-coordinates.lua -- Sternzeit, Oerter von Himmelskoerpern, Umrechnung
-- zwischen den Koordinatensystemen der Astronomie
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
--
-- Zeiten als Julianisches Datum (UT), Winkel in Grad, Sternzeiten in Stunden.
--   local C = require('hhgym-base-coordinates')
--   C.sidereal(jd, lon)          { gmst, gast, lmst, last (Stunden), eqeq (Sekunden) }
--   C.fromsidereal(jd0, lon, st, kind)  Zeitpunkte (JD) am Tag ab jd0, zu denen die Ortssternzeit st
--                                ist (kind = "last" (Vorgabe) oder "lmst"); ein oder zwei Eintraege
--   C.system(text, epoch)        System aus "horizontal", "hour angle", "equatorial", "ecliptic",
--                                "galactic", "supergalactic", auch mit Aequinoktium: "equatorial date",
--                                "ecliptic B1950"; epoch: Vorgabe dafuer ("J2000", "B1950", "date", Jahr, JD)
--       s.key, s.epoch (JD oder "date"), s.name (Text des Aequinoktiums)
--   C.target(tg, jd)             Ort eines Ziels von hhgym-base-observe: astrometrisch, J2000
--   C.coords(p, s, ctx)          Laenge, Breite, Entfernung im System s; ctx = { jd, site, refraction,
--                                south (Azimut ab Sueden), centre = "topocentric"|"geocentric" }
--   C.place(s, lon, lat, ctx)    Umkehrung: Ort aus Koordinaten im System s
--   C.frame(s, ctx)              Matrix (Zeilen: Achsen des Systems in J2000), wahr/falsch: scheinbar
--   C.vector(lon, lat), C.angles(v)
--   C.poles                      Pole des galaktischen und supergalaktischen Systems
-- Entfernungen: p.r in p.unit ("au" oder "km"), nur bei Koerpern des Sonnensystems.
-- "Scheinbar" (Aequinoktium date, Horizont, Stundenwinkel) heisst: mit Praezession, Nutation
-- und Aberration. Quellen: J. Meeus, Astronomical Algorithms, Kap. 12, 13, 21 bis 23, 40;
-- galaktischer Pol nach ESA 1997 (Hipparcos, Bd. 1), supergalaktischer Pol nach de Vaucouleurs u. a. 1991.
local A = require('hhgym-base-astro')
local E = require('hhgym-base-ephem')
local O = require('hhgym-base-observe')
local V = require('hhgym-base-vec')
local K = require('hhgym-base')
local C = {}
local floor = math.floor
local rad, deg = math.rad, math.deg
local function sd(x) return math.sin(rad(x)) end
local function cd(x) return math.cos(rad(x)) end

-- --------------------------------------------------------------- Sternzeit
local SID = 1.00273790935          -- Sternzeit je Weltzeit
C.rate = SID
function C.sidereal(jd, lon)
  lon = lon or 0
  local dp = E.nutation(jd)
  local eq = dp * cd(E.trueobliquity(jd))            -- Grad
  local g = A.gmst(jd)
  local a = (g + eq / 15) % 24
  return { gmst = g, gast = a, lmst = (g + lon / 15) % 24, last = (a + lon / 15) % 24, eqeq = eq * 240 }
end
function C.fromsidereal(jd0, lon, st, kind)
  kind = kind or "last"
  local t = jd0 + ((st - C.sidereal(jd0, lon)[kind]) % 24) / SID / 24
  for _ = 1, 2 do                                    -- Gleichung der Aequinoktien
    t = t + ((st - C.sidereal(t, lon)[kind] + 12) % 24 - 12) / SID / 24
  end
  local out = {}
  for _, x in ipairs({ t, t + 1 / SID }) do if x >= jd0 - 1e-9 and x < jd0 + 1 then out[#out + 1] = x end end
  return out
end

-- --------------------------------------------------------------- Matrizen (Zeilen)
local function mul(a, b)
  local m = {}
  for i = 1, 3 do
    m[i] = {}
    for j = 1, 3 do m[i][j] = a[i][1] * b[1][j] + a[i][2] * b[2][j] + a[i][3] * b[3][j] end
  end
  return m
end
local function app(m, v) return { V.dot(m[1], v), V.dot(m[2], v), V.dot(m[3], v) } end
local function tr(m)
  return { { m[1][1], m[2][1], m[3][1] }, { m[1][2], m[2][2], m[3][2] }, { m[1][3], m[2][3], m[3][3] } }
end
-- Drehung des Achsenkreuzes um die x- bzw. z-Achse
local function R1(a) return { { 1, 0, 0 }, { 0, cd(a), sd(a) }, { 0, -sd(a), cd(a) } } end
local function R2(a) return { { cd(a), 0, -sd(a) }, { 0, 1, 0 }, { sd(a), 0, cd(a) } } end
local function R3(a) return { { cd(a), sd(a), 0 }, { -sd(a), cd(a), 0 }, { 0, 0, 1 } } end
C.multiply, C.apply, C.transpose = mul, app, tr

function C.vector(lon, lat) return { cd(lat) * cd(lon), cd(lat) * sd(lon), sd(lat) } end
function C.angles(v)
  local r = V.norm(v)
  return deg(math.atan(v[2], v[1])) % 360, deg(math.asin(math.max(-1, math.min(1, v[3] / r)))), r
end

-- mittleres Aequinoktium J2000 -> mittleres Aequinoktium jd
local function prec(jd)
  local z1, z2, th = O.precangles(jd)
  return mul(R3(-z2), mul(R2(th), R3(-z1)))
end
-- mittlerer -> wahrer Aequator des Datums
local function nut(jd)
  local dp, de = E.nutation(jd)
  local e = A.obliquity(jd)
  return mul(R1(-e - de), mul(R3(-dp), R1(e)))
end
-- Pol des neuen Systems im alten (Laenge, Breite) und neue Laenge des alten Pols
C.poles = {
  galactic = { lon = 192.85948, lat = 27.12825, node = 122.93192 },        -- in Rektaszension/Deklination J2000
  supergalactic = { lon = 47.37, lat = 6.32, node = 90 },                  -- in galaktischen Koordinaten
}
local function polar(p) return mul(R3(180 - p.node), mul(R2(90 - p.lat), R3(p.lon))) end
local GAL = polar(C.poles.galactic)
local SGAL = mul(polar(C.poles.supergalactic), GAL)

-- --------------------------------------------------------------- Systeme
local KEYS = { horizontal = "horizontal", horizon = "horizontal", altaz = "horizontal", hz = "horizontal",
  hourangle = "hourangle", ha = "hourangle", equatorial = "equatorial", radec = "equatorial", icrs = "equatorial",
  ecliptic = "ecliptic", ecliptical = "ecliptic", galactic = "galactic", supergalactic = "supergalactic" }
C.order = { "horizontal", "hourangle", "equatorial", "ecliptic", "galactic", "supergalactic" }
function C.epoch(s)
  s = K.trim(tostring(s or "J2000"))
  local l = s:lower()
  if l == "date" then return "date", "date" end
  if l == "j2000" or l == "2000" then return 2451545, "J2000" end
  if l == "b1950" then return 2433282.4235, "B1950" end
  local y = tonumber((l:gsub("^j", "")))
  if not y then error("Aequinoktium '" .. s .. "' unbekannt", 0) end
  if y > 100000 then return y, "JD " .. K.fmt(y, 1) end
  return 2451545 + (y - 2000) * 365.25, "J" .. K.fmt(y, 1)
end
function C.system(text, epoch)
  local s = K.trim(tostring(text)):lower():gsub("hour%s*angle", "hourangle")
  local w, e = s:match("^(%a+)%s+(%S+)$")
  w = w or s
  local k = KEYS[w]
  if not k then error("Koordinatensystem '" .. tostring(text) .. "' unbekannt", 0) end
  local sys = { key = k }
  if k == "equatorial" or k == "ecliptic" then sys.epoch, sys.name = C.epoch(e or epoch)
  elseif k == "horizontal" or k == "hourangle" then sys.epoch, sys.name = "date", "date"
  else sys.epoch, sys.name = 2451545, "J2000" end
  sys.hours = k == "equatorial" or k == "hourangle"   -- Laenge ueblicherweise in Stunden
  return sys
end

function C.frame(s, ctx)
  local k = s.key
  if k == "galactic" then return GAL, false end
  if k == "supergalactic" then return SGAL, false end
  if s.epoch ~= "date" then
    local P = prec(s.epoch)
    if k == "ecliptic" then P = mul(R1(A.obliquity(s.epoch)), P) end
    return P, false
  end
  local jd = ctx.jd
  if not jd then error("fuer dieses Koordinatensystem fehlt der Zeitpunkt (date)", 0) end
  local M = mul(nut(jd), prec(jd))
  if k == "equatorial" then return M, true end
  if k == "ecliptic" then return mul(R1(E.trueobliquity(jd)), M), true end
  local site = ctx.site
  if not site then error("fuer dieses Koordinatensystem fehlt der Ort (site)", 0) end
  M = mul(R3(E.gast(jd) + site.lon), M)               -- x: Meridian, y: Osten
  M[2] = V.scale(-1, M[2])                            -- Stundenwinkel nach Westen
  if k == "hourangle" then return M, true end
  -- Horizont: x Norden (oder Sueden), y Osten (oder Westen)
  local sl, cl = sd(site.lat), cd(site.lat)
  local H = { { -sl, 0, cl }, { 0, -1, 0 }, { cl, 0, sl } }
  if ctx.south then H[1], H[2] = V.scale(-1, H[1]), V.scale(-1, H[2]) end
  return mul(H, M), true
end

-- --------------------------------------------------------------- Oerter
-- Geschwindigkeit der Erde (Einheit c), J2000, Aequator
local EQ0 = tr(R1(A.obliquity(2451545)))
local function velocity(jd)
  local x1, y1, z1 = A.helio("earth", jd + 0.5)
  local x0, y0, z0 = A.helio("earth", jd - 0.5)
  return app(EQ0, V.scale(1 / 173.1446327, { x1 - x0, y1 - y0, z1 - z0 }))
end
local function meandate(jd, lon, lat)                 -- mittlere Ekliptik des Datums -> J2000
  return app(tr(mul(R1(A.obliquity(jd)), prec(jd))), C.vector(lon, lat))
end
function C.target(tg, jd)
  if tg.kind == "fixed" then
    local ra, dec = O.moved(tg, jd)
    return { v = C.vector(ra, dec), jd = jd }
  end
  local dp = E.nutation(jd)
  if tg.key == "sun" then
    local lon, lat, r = E.sun(jd)
    return { v = meandate(jd, lon - dp + 20.4898 / 3600 / r, lat), r = r, unit = "au", jd = jd }
  elseif tg.key == "moon" then
    local lon, lat, r = E.moon(jd)
    return { v = meandate(jd, lon - dp, lat), r = r, unit = "km", near = true, jd = jd }
  end
  local lon, lat, r = E.geo(tg.key, jd)
  return { v = meandate(jd, lon, lat), r = r, unit = "au", jd = jd }
end

local function istopo(s, ctx)
  if ctx.centre then return ctx.centre == "topocentric" end
  return s.key == "horizontal" or s.key == "hourangle"
end
function C.coords(p, s, ctx)
  local v, r = p.v, p.r
  local M, apparent = C.frame(s, ctx)
  if p.near and ctx.site and istopo(s, ctx) then      -- Parallaxe des Mondes
    local T = mul(nut(ctx.jd), prec(ctx.jd))
    v = V.sub(V.scale(r, v), app(tr(T), (E.observer(ctx.jd, ctx.site.lon, ctx.site.lat))))
    r = V.norm(v)
    v = V.scale(1 / r, v)
  end
  if apparent and not p.near and not p.apparent then v = V.unit(V.add(v, velocity(ctx.jd))) end
  local lon, lat = C.angles(app(M, v))
  if s.key == "horizontal" and ctx.refraction then lat = lat + O.refraction(lat) end
  return lon, lat, r
end
function C.place(s, lon, lat, ctx)
  if s.key == "horizontal" and ctx.refraction then lat = lat - O.refraction(lat, true) end
  local M, apparent = C.frame(s, ctx)
  local v = app(tr(M), C.vector(lon, lat))
  if apparent then
    local b, w = velocity(ctx.jd), v
    for _ = 1, 4 do w = V.unit(V.sub(V.scale(V.norm(V.add(w, b)), v), b)) end
    v = w
  end
  return { v = v, jd = ctx.jd }
end

return C
