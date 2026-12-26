-- hhgym-base-astro.lua -- Astronomiekern der hhgym-tex-Pakete
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
--
-- Zeit, Bahnelemente, Planetenorte und Koordinatensysteme; Winkel in Grad,
-- Entfernungen in AE.
--   local A = require('hhgym-base-astro')
--   A.jd(y, m, d, h, mi, s)            Julianisches Datum (gregorianisch, Zeit in UT)
--   A.parsejd(datum, zeit, h0)        aus 'JJJJ-MM-TT' und 'hh:mm[:ss]' (h0: Stunde, falls leer)
--   A.caldate(jd)                      -> y, m, d
--   A.T(jd)                            Julianische Jahrhunderte seit J2000
--   A.obliquity(jd)                    Schiefe der Ekliptik (Grad)
--   A.gmst(jd)                         mittlere Sternzeit Greenwich (Stunden)
--   A.precession(jd)                   allgemeine Praezession in Laenge seit J2000 (Grad)
--   A.elements(key, jd, eqdate)        Bahnelemente nach Standish (JPL), 1800-2050; Kleinkoerper
--                                      aus A.smallbodies (JPL SBDB) oder "name|q=..;e=..;..."
--   A.bodydata(key), A.parsebody(spec) Elemente eines Kleinkoerpers
--   A.helio(key, jd, eqdate)           heliozentrischer Ort (Ekliptik) x, y, z
--   A.orbitpos(el, u)                  Ort auf der Bahn beim Argument der Breite u
--   A.sun(jd)                          Sonne geozentrisch: Laenge, Rekt. (Grad), Deklination
--   A.subsolar(jd)                     Bildpunkt der Sonne: geogr. Laenge, Breite
--   A.ecl2equ(lon, lat, eps)           ekliptikal -> Rektaszension (Grad), Deklination
--   A.equ2hz(t, dec, phi)              Stundenwinkel, Dekl., geogr. Breite -> Azimut (Nord = 0, Ost = 90), Hoehe
--   A.hourangle(lst, ra)               Stundenwinkel in [-180, 180)
--   A.sethourangle(dec, phi)           Stundenwinkel des Untergangs (nil: zirkumpolar/nie sichtbar)
--   A.texhz, A.texset                  dieselben Rechnungen als Text fuer \\hhgym@luacall
local A = {}
local sin, cos, tan, asin, atan, sqrt, floor = math.sin, math.cos, math.tan, math.asin, math.atan, math.sqrt, math.floor
local rad, deg = math.rad, math.deg

-- --------------------------------------------------------------- Zeit
function A.jd(y, m, d, h, mi, s)
  h, mi, s = h or 0, mi or 0, s or 0
  if m < 3 then y = y - 1; m = m + 12 end
  local a = floor(y / 100)
  return floor(365.25 * (y + 4716)) + floor(30.6001 * (m + 1)) + d + 2 - a + floor(a / 4) - 1524.5
    + (h + mi / 60 + s / 3600) / 24
end
function A.parsejd(ds, ts, h0)
  local y, m, d = tostring(ds or ""):match("(%-?%d+)%-(%d+)%-(%d+)")
  y, m, d = tonumber(y) or 2000, tonumber(m) or 1, tonumber(d) or 1
  ts = tostring(ts or "")
  local hh, mm, ss = ts:match("^%s*(%d+):?(%d*):?(%d*)")
  if not hh then return A.jd(y, m, d, h0 or 0) end
  return A.jd(y, m, d, tonumber(hh), tonumber(mm) or 0, tonumber(ss) or 0)
end
function A.caldate(jd)
  local z = floor(jd + 0.5)
  local alpha = floor((z - 1867216.25) / 36524.25)
  local a = z + 1 + alpha - floor(alpha / 4) + 1524
  local c = floor((a - 122.1) / 365.25)
  local e = floor((a - floor(365.25 * c)) / 30.6001)
  local d = a - floor(365.25 * c) - floor(30.6001 * e)
  local m = e < 14 and e - 1 or e - 13
  local y = m > 2 and c - 4716 or c - 4715
  return y, m, d
end
function A.T(jd) return (jd - 2451545) / 36525 end
function A.obliquity(jd) return 23.43928 - 0.0130042 * A.T(jd) end
function A.gmst(jd)
  local T = A.T(jd)
  return (18.697374558 + 24.06570982441908 * (jd - 2451545.0) + (0.000387933 * T * T - T ^ 3 / 38710000) / 15) % 24
end
function A.precession(jd)
  local T = A.T(jd)
  return 1.396971 * T + 0.0003086 * T * T
end

-- --------------------------------------------------------------- Bahnelemente
-- E. M. Standish, "Keplerian Elements for Approximate Positions of the Major
-- Planets" (JPL), Tabelle 1 (1800-2050): a, a', e, e', I, I', L, L', varpi, varpi', Omega, Omega'
A.standish = {
  mercury = {0.38709927,0.00000037,0.20563593,0.00001906,7.00497902,-0.00594749,
             252.25032350,149472.67411175,77.45779628,0.16047689,48.33076593,-0.12534081},
  venus   = {0.72333566,0.00000390,0.00677672,-0.00004107,3.39467605,-0.00078890,
             181.97909950,58517.81538729,131.60246718,0.00268329,76.67984255,-0.27769418},
  earth   = {1.00000261,0.00000562,0.01671123,-0.00004392,-0.00001531,-0.01294668,
             100.46457166,35999.37244981,102.93768193,0.32327364,0,0},
  mars    = {1.52371034,0.00001847,0.09339410,0.00007882,1.84969142,-0.00813131,
             -4.55343205,19140.30268499,-23.94362959,0.44441088,49.55953891,-0.29257343},
  jupiter = {5.20288700,-0.00011607,0.04838624,-0.00013253,1.30439695,-0.00183714,
             34.39644051,3034.74612775,14.72847983,0.21252668,100.47390909,0.20469106},
  saturn  = {9.53667594,-0.00125060,0.05386179,-0.00050991,2.48599187,0.00193609,
             49.95424423,1222.49362201,92.59887831,-0.41897216,113.66242448,-0.28867794},
  uranus  = {19.18916464,-0.00196176,0.04725744,-0.00004397,0.77263783,-0.00242939,
             313.23810451,428.48202785,170.95427630,0.40805281,74.01692503,0.04240589},
  neptune = {30.06992276,0.00026291,0.00859048,0.00005105,1.77004347,0.00035372,
             -55.12002969,218.45945325,44.96476227,-0.32241464,131.78422574,-0.00508664},
  pluto   = {39.48211675,-0.00031596,0.24882730,0.00005170,17.14001206,0.00004818,
             238.92903833,145.20780515,224.06891629,-0.04062942,110.30393684,-0.01183482},
}
-- Kleinkoerper: oskulierende Elemente aus der JPL Small-Body Database (SBDB),
-- Aequinoktium und Ekliptik J2000. q Periheldistanz (AE), e, i, om (Knoten),
-- w (Argument des Perihels), tp Periheldurchgang (JD), n mittlere Bewegung
-- (Grad/Tag), ep Epoche. Ohne Stoerungen: genau fuer einige Jahre um die Epoche
-- (Kometen: um den Periheldurchgang).
A.smallbodies = {
  ceres    = { kind = "dwarf", q = 2.545159361382861, e = 0.07969229514816586, i = 10.58802780183462,
               om = 80.24862682043221, w = 73.29421453021587, tp = 2461599.841466614, n = 0.21430445064843, ep = 2461200.5 },
  pallas   = { kind = "asteroid", q = 2.130621471209779, e = 0.2307000995648547, i = 34.93279321851542,
               om = 172.8866193357694, w = 310.9699161652136, tp = 2461695.031164383, n = 0.2138396029251949, ep = 2461200.5 },
  vesta    = { kind = "asteroid", q = 2.148361914524259, e = 0.09020374382834395, i = 7.143925545058711,
               om = 103.701293265032, w = 151.4686478221564, tp = 2460901.587379843, n = 0.2716183613599909, ep = 2461200.5 },
  eros     = { kind = "asteroid", q = 1.133233327946397, e = 0.2228779627700761, i = 10.82854410314273,
               om = 304.2679713350896, w = 178.9181319135911, tp = 2461088.81349404, n = 0.5597046347038453, ep = 2461200.5 },
  eris     = { kind = "dwarf", q = 38.16267353549761, e = 0.4382385347971672, i = 43.9258279471791,
               om = 36.00477044417249, w = 150.7949235840312, tp = 2545407.716847013, n = 0.001760247770619088, ep = 2461200.5 },
  haumea   = { kind = "dwarf", q = 34.68751758088936, e = 0.1944430148898797, i = 28.20847393040364,
               om = 121.7860561329425, w = 240.6905472508661, tp = 2500416.599615283, n = 0.003488097731816818, ep = 2461200.5 },
  makemake = { kind = "dwarf", q = 38.33021338173601, e = 0.1588889953992523, i = 29.02785603743067,
               om = 79.2948338209406, w = 297.0922733397207, tp = 2408158.694098616, n = 0.003203850120050116, ep = 2461200.5 },
  halley   = { kind = "comet", q = 0.5748638313743413, e = 0.9679359956953211, i = 162.1905300439129,
               om = 59.09894720612437, w = 112.2414314637764, tp = 2446469.973616147, n = 0.01298324443268444, ep = 2439875.5 },
  encke    = { kind = "comet", q = 0.3394588840071771, e = 0.846979230409067, i = 11.33886832759377,
               om = 334.01423065, w = 187.2845404331129, tp = 2460240.032679871, n = 0.2982969947368875, ep = 2460552.5 },
  churyumov = { kind = "comet", q = 1.243265640702404, e = 0.6409081308996354, i = 7.040294937543767,
               om = 50.13557377155012, w = 12.79824970228189, tp = 2457247.588657812, n = 0.1529912291873851, ep = 2457305.5 },
  halebopp = { kind = "comet", q = 0.890537663547794, e = 0.9949810027633206, i = 89.28759424740302,
               om = 282.7334213961641, w = 130.4146670659176, tp = 2450537.134907144, n = 0.0004170144183266921, ep = 2459837.5 },
}
-- eigene Elemente als Text "q=..;e=..;i=..;om=..;w=..;tp=.." (Grad, AE, JD);
-- statt q geht a, statt tp die mittlere Anomalie M zur Epoche ep; n optional
-- (sonst aus a nach Kepler)
function A.parsebody(spec)
  local t = {}
  for k, v in tostring(spec):gmatch("([%a]+)%s*=%s*([^;]+)") do t[k] = tonumber(v) end
  local e = t.e or 0
  if not t.q and t.a then t.q = t.a * (1 - e) end
  if not t.q then error("hhgym-base-astro: Bahnelemente brauchen q oder a", 0) end
  local a = t.q / (1 - e)
  t.n = t.n or 0.9856076686 / (a ^ 1.5)
  if not t.tp then t.tp = (t.ep or 2451545) - (t.M or 0) / t.n end
  t.e, t.i, t.om, t.w = e, t.i or 0, t.om or 0, t.w or 0
  t.kind = t.kind or "asteroid"
  return t
end
-- Schluessel: Name aus A.smallbodies oder "body|<Elemente>"
function A.bodydata(key)
  local b = A.smallbodies[key]
  if b then return b end
  local spec = tostring(key):match("^[^|]*|(.*)$")
  if spec then return A.parsebody(spec) end
  return nil
end
local function smallelements(b, jd, eqdate)
  local a = b.q / (1 - b.e)
  local varpi = b.om + b.w
  local M = b.n * (jd - b.tp)
  return { T = A.T(jd), a = a, e = b.e, I = b.i, O = b.om, w = varpi, L = M + varpi,
           p = eqdate and A.precession(jd) or 0, om = b.w, small = true }
end

-- eqdate = true: Aequinoktium des Datums (Praezession), sonst J2000
function A.elements(key, jd, eqdate)
  local e = A.standish[key]
  if not e then
    local b = A.bodydata(key)
    if b then return smallelements(b, jd, eqdate) end
    error("hhgym-base-astro: unbekannter Koerper '" .. tostring(key) .. "'")
  end
  local T = A.T(jd)
  local el = {
    T = T,
    a = e[1] + e[2] * T, e = e[3] + e[4] * T, I = e[5] + e[6] * T,
    L = e[7] + e[8] * T, w = e[9] + e[10] * T, O = e[11] + e[12] * T,
    p = eqdate and A.precession(jd) or 0,
  }
  el.om = el.w - el.O            -- Argument des Perihels
  return el
end
-- Drehung aus der Bahnebene (xp, yp; Perihel auf der x-Achse) in die Ekliptik
local function toecl(el, xp, yp)
  local om, O, I = rad(el.om), rad(el.O + el.p), rad(el.I)
  local co, so, cO, sO, cI, sI = cos(om), sin(om), cos(O), sin(O), cos(I), sin(I)
  local x = (co * cO - so * sO * cI) * xp - (so * cO + co * sO * cI) * yp
  local y = (co * sO + so * cO * cI) * xp + (co * cO * cI - so * sO) * yp
  local z = (so * xp + co * yp) * sI
  return x, y, z
end
function A.helio(key, jd, eqdate)
  if key == "sun" then return 0, 0, 0 end
  local el = A.elements(key, jd, eqdate)
  local ec = el.e
  local M = el.L - el.w
  M = rad(M - 360 * floor(M / 360 + 0.5))
  local E = ec < 0.8 and M + ec * sin(M) * (1 + ec * cos(M)) or (M >= 0 and math.pi or -math.pi)
  for _ = 1, 60 do
    local dE = (E - ec * sin(E) - M) / (1 - ec * cos(E))
    E = E - dE
    if math.abs(dE) < 1e-13 then break end
  end
  return toecl(el, el.a * (cos(E) - ec), el.a * sqrt(1 - ec * ec) * sin(E))
end
-- Ort auf der Bahn beim Argument der Breite u (Grad, vom aufsteigenden Knoten)
function A.orbitpos(el, u)
  local r = el.a * (1 - el.e * el.e) / (1 + el.e * cos(rad(u - el.om)))
  local O, I = rad(el.O + el.p), rad(el.I)
  local cu, su = cos(rad(u)), sin(rad(u))
  return r * (cos(O) * cu - sin(O) * su * cos(I)),
         r * (sin(O) * cu + cos(O) * su * cos(I)),
         r * su * sin(I)
end

-- --------------------------------------------------------------- Sonne
-- niedrige Genauigkeit (ca. 0,01 Grad), 1950-2050
function A.sun(jd)
  local n = jd - 2451545.0
  local L = (280.460 + 0.9856474 * n) % 360
  local g = rad((357.528 + 0.9856003 * n) % 360)
  local lam = rad(L + 1.915 * sin(g) + 0.020 * sin(2 * g))
  local eps = rad(23.439 - 0.0000004 * n)
  local dec = asin(sin(eps) * sin(lam))
  local ra = atan(cos(eps) * sin(lam), cos(lam))
  return deg(lam), deg(ra), deg(dec)
end
local function wrap180(x) return (x + 180) % 360 - 180 end
function A.subsolar(jd)
  local _, ra, dec = A.sun(jd)
  return wrap180(ra - A.gmst(jd) * 15), dec
end

-- --------------------------------------------------------------- Koordinaten
function A.ecl2equ(lon, lat, eps)
  local l, b, e = rad(lon), rad(lat), rad(eps)
  local x = cos(b) * cos(l)
  local y = cos(b) * sin(l) * cos(e) - sin(b) * sin(e)
  local z = cos(b) * sin(l) * sin(e) + sin(b) * cos(e)
  local ra = deg(atan(y, x))
  if ra < 0 then ra = ra + 360 end
  return ra, deg(asin(z))
end
-- Stundenwinkel t, Deklination, geogr. Breite -> Azimut (Nord = 0, Ost = 90), Hoehe
function A.equ2hz(t, dec, phi)
  local h, d, p = rad(t), rad(dec), rad(phi)
  local az = deg(atan(-cos(d) * sin(h), sin(d) * cos(p) - cos(d) * cos(h) * sin(p)))
  if az < 0 then az = az + 360 end
  local s = sin(p) * sin(d) + cos(p) * cos(d) * cos(h)
  return az, deg(asin(math.max(-1, math.min(1, s))))
end
-- Stundenwinkel aus Sternzeit und Rektaszension (Grad) in [-180, 180)
function A.hourangle(lst, ra) return wrap180(lst - ra) end
-- Stundenwinkel des Untergangs (Grad, Horizont ohne Refraktion); nil: zirkumpolar/nie sichtbar
function A.sethourangle(dec, phi)
  local x = -tan(rad(phi)) * tan(rad(dec))
  if math.abs(x) >= 1 then return nil end
  return deg(math.acos(x))
end

-- --------------------------------------------------------------- fuer TeX (\hhgym@luacall)
local function f10(v) return string.format("%.10f", v) end
-- "t,Hoehe,Azimut" aus Sternzeit, Rektaszension, Deklination, Breite (Grad)
function A.texhz(lst, ra, dec, phi)
  local t = A.hourangle(lst, ra)
  local az, alt = A.equ2hz(t, dec, phi)
  return f10(t) .. "," .. f10(alt) .. "," .. f10(az)
end
-- Stundenwinkel des Untergangs oder "none"
function A.texset(dec, phi)
  local t = A.sethourangle(dec, phi)
  return t and f10(t) or "none"
end

return A
