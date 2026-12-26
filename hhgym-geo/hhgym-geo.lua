-- hhgym-geo.lua -- Rechenkern fuer hhgym-geo (Kartennetzentwuerfe, Weltkarten, Globen)
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
--
-- Aufruf aus hhgym-geo.sty: LuaLaTeX ueber \directlua, pdfLaTeX ueber texlua
-- (-shell-escape). Ergebnis: TeX-Datei mit PGF-Pfaden (Cache).

local G = {}
local pi, sin, cos, tan, asin, acos, sqrt, abs, log, exp, floor =
  math.pi, math.sin, math.cos, math.tan, math.asin, math.acos, math.sqrt,
  math.abs, math.log, math.exp, math.floor
local atan2 = function(y, x) return math.atan(y, x) end
local rad, deg = math.rad, math.deg
local huge = math.huge
local fmt = string.format
local insert = table.insert
local EARTH = 6371.0088          -- mittlerer Erdradius in km
local PT = 28.452755             -- pt pro cm

local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end
local function wrap180(x) x = (x + 180) % 360 - 180 return x end

---------------------------------------------------------------------------
-- Daten
---------------------------------------------------------------------------
local datacache = {}
local function finddata(name)
  local f = name .. '.lua'
  if kpse and kpse.find_file then
    local ok, p = pcall(function() return kpse.find_file(f, 'lua') or kpse.find_file(f) end)
    if not ok then p = nil end
    if p then return p end
  end
  return f
end
local function data(name)
  if not datacache[name] then
    local ok, d = pcall(dofile, finddata('hhgym-geo-data-' .. name))
    if not ok then
      G.warn('Datei hhgym-geo-data-' .. name .. '.lua nicht gefunden')
      d = {}
    end
    datacache[name] = d
  end
  return datacache[name]
end
G.data = data

local warnings = {}
function G.warn(s) insert(warnings, s) end

-- flache Koordinatenliste {lon*S, lat*S, ...} -> {{lon,lat},...}
local function decode(t, S)
  local r = {}
  for i = 1, #t - 1, 2 do r[#r + 1] = {t[i] / S, t[i + 1] / S} end
  return r
end

---------------------------------------------------------------------------
-- Projektionen. Welt-Entwuerfe: f(l, p) mit l = Laenge relativ zum
-- Mittelmeridian (rad, -pi..pi), p = Breite (rad). Azimutale Entwuerfe
-- arbeiten mit dem Einheitsvektor (X,Y,Z) im Blicksystem (Z = Mitte).
---------------------------------------------------------------------------
local P = {}
local Pr = require('hhgym-base-projection')
local SQ2, SQ3 = sqrt(2), sqrt(3)


P.equirectangular = {kind = 'world', f = function(l, p, S) return l * S.cosp1, p end}
P['plate carree'] = {kind = 'world', f = function(l, p) return l, p end}
P.mercator = {kind = 'world', latmin = -85, latmax = 85,
  f = function(l, p) return l, log(tan(pi / 4 + p / 2)) end}
P.miller = {kind = 'world',
  f = function(l, p) return l, 1.25 * log(tan(pi / 4 + 0.4 * p)) end}
P['cylindrical equal area'] = {kind = 'world', p1 = 0,
  f = function(l, p, S) return l * S.cosp1, sin(p) / S.cosp1 end}
P.lambert = P['cylindrical equal area']
P['gall peters'] = {kind = 'world', p1 = 45, f = P.lambert.f}
P.behrmann = {kind = 'world', p1 = 30, f = P.lambert.f}
P['central cylindrical'] = {kind = 'world', latmin = -70, latmax = 70,
  f = function(l, p) return l, tan(p) end}
P['gall stereographic'] = {kind = 'world',
  f = function(l, p) return l / SQ2, (1 + SQ2 / 2) * tan(p / 2) end}
P.sinusoidal = {kind = 'world', f = function(l, p) return l * cos(p), p end}
P['sanson flamsteed'] = P.sinusoidal
P.mollweide = {kind = 'world', f = Pr.mollweide}
P.babinet = P.mollweide
local ROB = { -- Robinson-Tabelle (alle 5 Grad): PLEN, PDFE
  {1.0000, 0.0000}, {0.9986, 0.0620}, {0.9954, 0.1240}, {0.9900, 0.1860},
  {0.9822, 0.2480}, {0.9730, 0.3100}, {0.9600, 0.3720}, {0.9427, 0.4340},
  {0.9216, 0.4958}, {0.8962, 0.5571}, {0.8679, 0.6176}, {0.8350, 0.6769},
  {0.7986, 0.7346}, {0.7597, 0.7903}, {0.7186, 0.8435}, {0.6732, 0.8936},
  {0.6213, 0.9394}, {0.5722, 0.9761}, {0.5322, 1.0000}}
P.robinson = {kind = 'world', f = function(l, p)
  local a = abs(deg(p)) / 5
  local i = math.min(floor(a), 17)
  local t = a - i
  local i0, i1 = ROB[i + 1], ROB[i + 2]
  local im = ROB[math.max(i, 1)]
  local ip = ROB[math.min(i + 3, 19)]
  local function interp(k)
    -- Catmull-Rom zwischen i0 und i1
    local p0, p1, p2, p3 = im[k], i0[k], i1[k], ip[k]
    if i == 0 then p0 = 2 * p1 - p2 end
    if i >= 17 then p3 = 2 * p2 - p1 end
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
      + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t)
  end
  local plen, pdfe = interp(1), interp(2)
  local y = 1.3523 * pdfe
  if p < 0 then y = -y end
  return 0.8487 * plen * l, y end}
P['equal earth'] = {kind = 'world', f = function(l, p)
  local A1, A2, A3, A4 = 1.340264, -0.081106, 0.000893, 0.003796
  local t = asin(SQ3 / 2 * sin(p))
  local t2 = t * t
  local t6 = t2 * t2 * t2
  local x = 2 * SQ3 * l * cos(t) / (3 * (9 * A4 * t6 * t2 + 7 * A3 * t6 + 3 * A2 * t2 + A1))
  local y = t * (A1 + A2 * t2 + t6 * (A3 + A4 * t2))
  return x, y end}
P['eckert iv'] = {kind = 'world', f = function(l, p)
  local t = p / 2
  local rhs = (2 + pi / 2) * sin(p)
  if abs(abs(p) - pi / 2) < 1e-9 then t = p
  else
    for _ = 1, 40 do
      local d = (t + sin(t) * cos(t) + 2 * sin(t) - rhs) / (2 * cos(t) * (1 + cos(t)))
      t = t - d
      if abs(d) < 1e-12 then break end
    end
  end
  return 2 / sqrt(pi * (4 + pi)) * l * (1 + cos(t)), 2 * sqrt(pi / (4 + pi)) * sin(t) end}
P.collignon = {kind = 'world', f = function(l, p)
  local s = sqrt(math.max(0, 1 - sin(abs(p))))
  local y = sqrt(pi) * (1 - s)
  if p < 0 then y = -y end
  return 2 / sqrt(pi) * l * s, y end}
P.kavrayskiy = {kind = 'world', f = function(l, p)
  return 3 * l / (2 * pi) * sqrt(pi * pi / 3 - p * p), p end}
local function sinc(a) if abs(a) < 1e-12 then return 1 end return sin(a) / a end
P.aitoff = {kind = 'world', f = function(l, p)
  local a = acos(clamp(cos(p) * cos(l / 2), -1, 1))
  local sa = sinc(a)
  return 2 * cos(p) * sin(l / 2) / sa, sin(p) / sa end}
P['winkel tripel'] = {kind = 'world', f = function(l, p)
  local a = acos(clamp(cos(p) * cos(l / 2), -1, 1))
  local sa = sinc(a)
  local c1 = 2 / pi
  return 0.5 * (l * c1 + 2 * cos(p) * sin(l / 2) / sa), 0.5 * (p + sin(p) / sa) end}
P.hammer = {kind = 'world', f = Pr.hammer}
P.bonne = {kind = 'world', p1 = 45, f = function(l, p, S)
  local p1 = S.p1r
  if abs(p1) < 1e-6 then return l * cos(p), p end
  local cot = cos(p1) / sin(p1)
  local rho = cot + p1 - p
  local E = (abs(rho) < 1e-12) and 0 or l * cos(p) / rho
  return rho * sin(E), cot - rho * cos(E) end}
-- Kegelentwuerfe: Vorbereitung in S (n, C, rho0 ...)
P.albers = {kind = 'world', conic = true, f = function(l, p, S)
  local rho = sqrt(math.max(0, S.C - 2 * S.n * sin(p))) / S.n
  local th = S.n * l
  return rho * sin(th), S.rho0 - rho * cos(th) end,
  setup = function(S)
    local s1, s2 = sin(S.p1r), sin(S.p2r)
    S.n = (s1 + s2) / 2
    if abs(S.n) < 1e-9 then S.n = 1e-9 end
    S.C = cos(S.p1r) ^ 2 + 2 * S.n * s1
    S.rho0 = sqrt(math.max(0, S.C - 2 * S.n * sin(S.p0r))) / S.n
  end}
local function tlat(p) return tan(pi / 4 + p / 2) end
P['lambert conic'] = {kind = 'world', conic = true, f = function(l, p, S)
  local q = tlat(clamp(p, -pi / 2 + 1e-6, pi / 2 - 1e-6))
  local rho = S.F / q ^ S.n
  local th = S.n * l
  return rho * sin(th), S.rho0 - rho * cos(th) end,
  setup = function(S)
    local p1, p2 = S.p1r, S.p2r
    if abs(p1 - p2) < 1e-9 then S.n = sin(p1)
    else S.n = log(cos(p1) / cos(p2)) / log(tlat(p2) / tlat(p1)) end
    if abs(S.n) < 1e-6 then S.n = 1e-6 end
    S.F = cos(p1) * tlat(p1) ^ S.n / S.n
    S.rho0 = S.F / tlat(S.p0r) ^ S.n
    if S.n > 0 then S.latmin = S.latmin or -55 else S.latmax = S.latmax or 55 end
  end}
P['equidistant conic'] = {kind = 'world', conic = true, f = function(l, p, S)
  local rho = S.Gc - p
  local th = S.n * l
  return rho * sin(th), S.rho0 - rho * cos(th) end,
  setup = function(S)
    local p1, p2 = S.p1r, S.p2r
    if abs(p1 - p2) < 1e-9 then S.n = sin(p1)
    else S.n = (cos(p1) - cos(p2)) / (p2 - p1) end
    if abs(S.n) < 1e-6 then S.n = 1e-6 end
    S.Gc = cos(p1) / S.n + p1
    S.rho0 = S.Gc - S.p0r
  end}
-- azimutale Entwuerfe: g(X,Y,Z) -> x,y
P.orthographic = {kind = 'cap', cap = 90, g = function(X, Y, Z) return X, Y end}
P.globe = P.orthographic
P.stereographic = {kind = 'cap', cap = 120, g = function(X, Y, Z)
  local k = 2 / (1 + Z) return k * X, k * Y end}
P.gnomonic = {kind = 'cap', cap = 60, g = function(X, Y, Z) return X / Z, Y / Z end}
P['azimuthal equidistant'] = {kind = 'cap', cap = 179.5, g = function(X, Y, Z)
  local c = acos(clamp(Z, -1, 1))
  local k = (c < 1e-9) and 1 or c / sin(c)
  return k * X, k * Y end}
P['lambert azimuthal'] = {kind = 'cap', cap = 179.5, g = function(X, Y, Z)
  local k = sqrt(2 / (1 + Z)) return k * X, k * Y end}
P.perspective = {kind = 'cap', g = function(X, Y, Z, S)
  local Pd = S.dist
  local k = (Pd - 1) / (Pd - Z)
  return k * X, k * Y end}

-- Goode: Homolosine (Sinusoidal bis 40 Grad 44', darueber Mollweide), unterbrochen
local HOMOLAT = rad(40 + 44 / 60 + 11.8 / 3600)
P.homolosine = {kind = 'world', f = function(l, p)
  if abs(p) <= HOMOLAT then return l * cos(p), p end
  local x, y = P.mollweide.f(l, p)
  return x, y - 0.0528035274542 * ((p > 0) and 1 or -1) end}
-- Lappen: Laengenbereich (relativ), Breitenbereich, Mittelmeridian des Lappens
local GOODELOBES = {
  {-180, -40, 0, 90, -100}, {-40, 180, 0, 90, 30},
  {-180, -100, -90, 0, -160}, {-100, -20, -90, 0, -60}, {-20, 80, -90, 0, 20},
  {80, 180, -90, 0, 140}}
P.goode = {kind = 'world', f = P.homolosine.f, lobes = GOODELOBES}
P['interrupted mollweide'] = {kind = 'world', f = P.mollweide.f, lobes = GOODELOBES}
P['interrupted sinusoidal'] = {kind = 'world', f = P.sinusoidal.f, lobes = GOODELOBES}
-- Dymaxion: Ikosaeder in Fullers Lage, jede Flaeche gnomonisch, Netz siehe unten
P.dymaxion = {kind = 'poly'}

local ALIAS = {
  ['1'] = 'mercator', ['2'] = 'plate carree', ['3'] = 'lambert',
  ['4'] = 'sinusoidal', ['5'] = 'central cylindrical', ['6'] = 'mollweide',
  ['7'] = 'collignon', ['8'] = 'bonne',
  ['plate carrée'] = 'plate carree', equidistant = 'plate carree',
  ['equirectangular'] = 'equirectangular', ['equal-earth'] = 'equal earth',
  ['equalearth'] = 'equal earth', ['eckert4'] = 'eckert iv', winkel = 'winkel tripel',
  ['gall-peters'] = 'gall peters', albers = 'albers', lcc = 'lambert conic',
  ['lambert conformal conic'] = 'lambert conic', aeqd = 'azimuthal equidistant',
  laea = 'lambert azimuthal', ortho = 'orthographic', stereo = 'stereographic',
  ['kavrayskiy vii'] = 'kavrayskiy', ['hammer aitoff'] = 'hammer',
  ['goode homolosine'] = 'goode', ['interrupted goode'] = 'goode', fuller = 'dymaxion',
  icosahedral = 'dymaxion', ['lambert cylindrical'] = 'lambert',
  ['lambert conformal'] = 'lambert conic', ['albers equal area'] = 'albers',
  ['lambert azimuthal equal area'] = 'lambert azimuthal', ['eckert 4'] = 'eckert iv',
}
G.P, G.ALIAS = P, ALIAS

---------------------------------------------------------------------------
-- Szene
---------------------------------------------------------------------------
local S          -- aktuelle Szene
local out        -- Ausgabepuffer
local function emit(s) out[#out + 1] = s end

local function vec(lon, lat)
  local l, p = rad(lon), rad(lat)
  return cos(p) * cos(l), cos(p) * sin(l), sin(p)
end
local function lonlat(x, y, z)
  return deg(atan2(y, x)), deg(asin(clamp(z, -1, 1)))
end
-- Vektor -> Blicksystem
local function toview(x, y, z)
  return x * S.ex + y * S.ey + z * S.ez,
         x * S.nx + y * S.ny + z * S.nz,
         x * S.cx + y * S.cy + z * S.cz
end

-- Projektion eines Punktes (lon, lat in Grad, bereits geprueft) -> x,y in pt
local function proj_world(lu, lat)   -- lu = Laenge relativ, -180..180
  local x, y = S.P.f(rad(lu), rad(clamp(lat, -90, 90)), S)
  return x, y
end
local function finish_xy(x, y)
  if S.tilt ~= 0 then x, y = x * S.ct - y * S.st, x * S.st + y * S.ct end
  return x * S.scale - S.ox, y * S.scale - S.oy
end
-- Weltentwurf mit Lappen: Lappen zu (lu, lat) suchen
local function lobeof(lu, lat)
  local L = S.lobes
  if #L == 1 then return L[1] end
  for _, b in ipairs(L) do
    if lu >= b[1] - 1e-9 and lu <= b[2] + 1e-9 and lat >= b[3] - 1e-9 and lat <= b[4] + 1e-9 then
      return b
    end
  end
  return L[1]
end
local function pwl(lu, lat, b)
  local x, y = proj_world(lu - b[5], lat)
  return x + b.xoff, y
end
function G.pw(lu, lat) return pwl(lu, lat, lobeof(lu, lat)) end
local function proj_view(X, Y, Z)
  return S.P.g(X, Y, Z, S)
end

-- einzelner Punkt: x,y (pt), sichtbar?
local function projpoint(lon, lat)
  if S.kind == 'world' then
    local lu = wrap180(lon - S.lon0)
    local la = lat
    local vis = la >= S.latmin - 1e-9 and la <= S.latmax + 1e-9
    local x, y = G.pw(lu, clamp(la, S.latmin, S.latmax))
    x, y = finish_xy(x, y)
    return x, y, vis
  elseif S.kind == 'poly' then
    local x, y = G.polyproj(vec(lon, lat))
    x, y = finish_xy(x, y)
    return x, y, true
  else
    local X, Y, Z = toview(vec(lon, lat))
    local vis = Z >= S.capcos - 1e-9
    if not vis and S.back then
      local x, y = finish_xy(X, Y)
      return x, y, false, true
    end
    if not vis then
      -- auf den Rand
      local r = sqrt(X * X + Y * Y)
      if r < 1e-12 then X, Y = 1, 0 r = 1 end
      X, Y, Z = S.capsin * X / r, S.capsin * Y / r, S.capcos
    end
    local x, y = finish_xy(proj_view(X, Y, Z))
    return x, y, vis
  end
end
G.projpoint = function(lon, lat) return projpoint(lon, lat) end

---------------------------------------------------------------------------
-- Ausgabe von Pfaden
---------------------------------------------------------------------------
local function num(v)
  local s = fmt('%.2f', v)
  if s == '-0.00' then s = '0.00' end
  return s
end
-- rings: Liste von Listen {x,y}; closed
local function pathstr(rings, closed)
  local b = {}
  local mind = S.mindist
  local tol = S.tol
  for _, r in ipairs(rings) do
    local n = #r
    if closed and n >= 2 then
      -- winzige Ringe (Inseln unter etwa 0,3 pt) weglassen
      local x0, x1, y0, y1 = huge, -huge, huge, -huge
      for i = 1, n do
        local q = r[i]
        if q[1] < x0 then x0 = q[1] end
        if q[1] > x1 then x1 = q[1] end
        if q[2] < y0 then y0 = q[2] end
        if q[2] > y1 then y1 = q[2] end
      end
      if x1 - x0 < S.minring and y1 - y0 < S.minring then n = 0 end
    end
    if n >= 2 then
      local lx, ly = r[1][1], r[1][2]
      b[#b + 1] = '\\tgM ' .. num(lx) .. ' ' .. num(ly) .. ' '
      local cnt = 1
      local skipped = {}
      for i = 2, n do
        local x, y = r[i][1], r[i][2]
        local keep = (i == n)
        if not keep then
          local dx, dy = x - lx, y - ly
          if abs(dx) + abs(dy) > mind then
            -- weglassen nur, wenn dieser und alle schon weggelassenen Punkte
            -- fast auf der Strecke vom letzten Punkt zum naechsten liegen
            local nx, ny = r[i + 1][1] - lx, r[i + 1][2] - ly
            local L = sqrt(nx * nx + ny * ny)
            if L < 1e-9 or #skipped > 60 then
              keep = true
            else
              skipped[#skipped + 1] = r[i]
              for _, q in ipairs(skipped) do
                local qx, qy = q[1] - lx, q[2] - ly
                if abs(qx * ny - qy * nx) / L > tol or qx * nx + qy * ny < 0 then
                  keep = true
                  break
                end
              end
              if not keep then
                -- bleibt weggelassen
              else
                skipped[#skipped] = nil
              end
            end
          end
        end
        if keep then
          b[#b + 1] = '\\tgL ' .. num(x) .. ' ' .. num(y) .. ' '
          lx, ly = x, y
          skipped = {}
          cnt = cnt + 1
          if cnt % 8 == 0 then b[#b + 1] = '\n' end
        end
      end
      if closed then b[#b + 1] = '\\tgZ\n' else b[#b + 1] = '\n' end
    end
  end
  return table.concat(b)
end
local function stylename(s)
  if not s then return '' end
  return 'map@s' .. s
end
local cliprect
-- Sutherland-Hodgman an einer Halbebene; axis 1 (l) oder 2 (p); keep >= v (sgn 1) oder <= v (sgn -1)
local function shclip(ring, axis, v, sgn)
  local res = {}
  local n = #ring
  if n == 0 then return res end
  local prev = ring[n]
  local pin = sgn * (prev[axis] - v) >= 0
  for i = 1, n do
    local cur = ring[i]
    local cin = sgn * (cur[axis] - v) >= 0
    if cin ~= pin then
      local t = (v - prev[axis]) / (cur[axis] - prev[axis])
      local q = {prev[1] + t * (cur[1] - prev[1]), prev[2] + t * (cur[2] - prev[2])}
      q[axis] = v
      res[#res + 1] = q
    end
    if cin then res[#res + 1] = cur end
    prev, pin = cur, cin
  end
  return res
end
-- Kleine Ausschnitte: Punkte weit ausserhalb des Rahmens vergroessern die Masse
-- ueber die Grenze von TeX (16383pt). Dann vorher am erweiterten Rahmen schneiden.
local FAR = 5000
local function nearframe(rings, closed)
  local F = S.frame
  local m = 40
  local x1, y1, x2, y2 = F[1] - m, F[2] - m, F[3] + m, F[4] + m
  local res = {}
  for _, r in ipairs(rings) do
    local far = false
    for _, q in ipairs(r) do
      if abs(q[1]) > FAR or abs(q[2]) > FAR then far = true break end
    end
    if not far then
      res[#res + 1] = r
    elseif closed then
      local c = shclip(shclip(shclip(shclip(r, 1, x1, 1), 1, x2, -1), 2, y1, 1), 2, y2, -1)
      if #c > 2 then res[#res + 1] = c end
    else
      local cur
      for i = 1, #r - 1 do
        local p, q = r[i], r[i + 1]
        local dx, dy = q[1] - p[1], q[2] - p[2]
        local t0, t1 = 0, 1
        for _, e in ipairs{{-dx, p[1] - x1}, {dx, x2 - p[1]}, {-dy, p[2] - y1}, {dy, y2 - p[2]}} do
          if e[1] == 0 then
            if e[2] < 0 then t0, t1 = 1, 0 end
          elseif e[1] < 0 then t0 = math.max(t0, e[2] / e[1])
          else t1 = math.min(t1, e[2] / e[1]) end
        end
        if t0 < t1 then
          if not cur or t0 > 0 then
            cur = {{p[1] + t0 * dx, p[2] + t0 * dy}}
            res[#res + 1] = cur
          end
          cur[#cur + 1] = {p[1] + t1 * dx, p[2] + t1 * dy}
          if t1 < 1 then cur = nil end
        else
          cur = nil
        end
      end
    end
  end
  return res
end
local function emitpath(rings, closed, style, extra, noclip)
  if cliprect then rings = nearframe(rings, closed) end
  if #rings == 0 then return end
  local body = pathstr(rings, closed)
  if body == '' then return end
  if extra == 'clip' then
    emit('\\clip\\pgfextra{' .. body .. '};\n')
    return
  end
  local opt = stylename(style)
  if extra and extra ~= '' then opt = opt .. ',' .. extra end
  local useclip = cliprect and not noclip
  if useclip then emit('\\begin{scope}' .. cliprect) end
  emit('\\path[' .. opt .. ']\\pgfextra{' .. body .. '};\n')
  if useclip then emit('\\end{scope}\n') end
end

---------------------------------------------------------------------------
-- Welt-Modus: Abschneiden im (l,p)-Rechteck (Laenge relativ)
---------------------------------------------------------------------------
local function unwrap(pts)
  -- pts: {{lon,lat}}; Laenge relativ zu lon0 und stetig gemacht
  local r = {}
  local prev
  for i, q in ipairs(pts) do
    local l = q[1] - S.lon0
    if prev then
      while l - prev > 180 do l = l - 360 end
      while l - prev < -180 do l = l + 360 end
    else
      l = wrap180(l)
    end
    r[i] = {l, q[2]}
    prev = l
  end
  return r
end
local function densify_ll(r, closed, step)
  step = step or S.step
  local res = {}
  local n = #r
  for i = 1, n do
    local a = r[i]
    res[#res + 1] = a
    local b
    if i < n then b = r[i + 1] elseif closed then b = r[1] end
    if b then
      local d = math.max(abs(b[1] - a[1]), abs(b[2] - a[2]))
      if d > step then
        local k = math.ceil(d / step)
        for j = 1, k - 1 do
          local t = j / k
          res[#res + 1] = {a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2])}
        end
      end
    end
  end
  return res
end
local function bbox_ll(r)
  local a, b, c, d = huge, -huge, huge, -huge
  for _, q in ipairs(r) do
    if q[1] < a then a = q[1] end
    if q[1] > b then b = q[1] end
    if q[2] < c then c = q[2] end
    if q[2] > d then d = q[2] end
  end
  return a, b, c, d
end
local function project_ll_list(r, b)
  b = b or S.lobes[1]
  local res = {}
  for i, q in ipairs(r) do
    local x, y = pwl(q[1], q[2], b)
    x, y = finish_xy(x, y)
    res[i] = {x, y}
  end
  return res
end

-- Ring (lon/lat) im Welt-Modus -> Liste projizierter Ringe
local function world_ring(pts)
  local r = unwrap(pts)
  local n = #r
  if n < 3 then return {} end
  -- Polumlauf schliessen
  local tot = 0
  for i = 1, n do
    local a, b = r[i], r[i % n + 1]
    local d = b[1] - a[1]
    if i == n then d = wrap180(pts[1][1] - pts[n][1]) end
    tot = tot + d
  end
  if abs(tot) > 180 then
    local lend = r[n][1] + wrap180(pts[1][1] - pts[n][1])
    local pole = (tot > 0) and 90 or -90
    -- Ring offen lassen bis lend, dann ueber den Pol zurueck
    r[#r + 1] = {lend, r[1][2]}
    r[#r + 1] = {lend, pole}
    r[#r + 1] = {r[1][1], pole}
  end
  local a, b, c, d = bbox_ll(r)
  local result = {}
  for _, L in ipairs(S.lobes) do
    local la, lb = math.max(S.latmin, L[3]), math.min(S.latmax, L[4])
    if d >= la and c <= lb then
      for k = -2, 2 do
        local sh = 360 * k
        if b + sh >= L[1] and a + sh <= L[2] then
          local q = {}
          for i, v in ipairs(r) do q[i] = {v[1] + sh, v[2]} end
          if a + sh < L[1] then q = shclip(q, 1, L[1], 1) end
          if b + sh > L[2] then q = shclip(q, 1, L[2], -1) end
          if c < la then q = shclip(q, 2, la, 1) end
          if d > lb then q = shclip(q, 2, lb, -1) end
          if #q >= 3 then
            q = densify_ll(q, true)
            result[#result + 1] = project_ll_list(q, L)
          end
        end
      end
    end
  end
  return result
end

-- Linie (lon/lat) im Welt-Modus -> Liste projizierter Linienstuecke
local function clipseg(ax, ay, bx, by, xmin, xmax, ymin, ymax)
  -- Liang-Barsky; gibt t0,t1 oder nil
  local t0, t1 = 0, 1
  local dx, dy = bx - ax, by - ay
  local function edge(p, q)
    if p == 0 then return q >= 0 end
    local t = q / p
    if p < 0 then
      if t > t1 then return false end
      if t > t0 then t0 = t end
    else
      if t < t0 then return false end
      if t < t1 then t1 = t end
    end
    return true
  end
  if edge(-dx, ax - xmin) and edge(dx, xmax - ax) and edge(-dy, ay - ymin)
     and edge(dy, ymax - ay) then
    return t0, t1
  end
  return nil
end
local function world_line(pts)
  local r = unwrap(pts)
  if #r < 2 then return {} end
  local a, b = bbox_ll(r)
  local res = {}
  for _, L in ipairs(S.lobes) do
    local la, lb = math.max(S.latmin, L[3]), math.min(S.latmax, L[4])
    local pieces = {}
    for k = -2, 2 do
      local sh = 360 * k
      if b + sh >= L[1] and a + sh <= L[2] then
        local cur
        for i = 1, #r - 1 do
          local ax, ay, bx, by = r[i][1] + sh, r[i][2], r[i + 1][1] + sh, r[i + 1][2]
          local t0, t1 = clipseg(ax, ay, bx, by, L[1], L[2], la, lb)
          if t0 then
            local p0 = {ax + t0 * (bx - ax), ay + t0 * (by - ay)}
            local p1 = {ax + t1 * (bx - ax), ay + t1 * (by - ay)}
            if not cur then cur = {p0} pieces[#pieces + 1] = cur end
            cur[#cur + 1] = p1
            if t1 < 1 then cur = nil end
          else
            cur = nil
          end
        end
      end
    end
    for _, pc in ipairs(pieces) do
      if #pc >= 2 then res[#res + 1] = project_ll_list(densify_ll(pc, false), L) end
    end
  end
  return res
end

---------------------------------------------------------------------------
-- Kappen-Modus (azimutal): Abschneiden an einem Kleinkreis um die Mitte
---------------------------------------------------------------------------
-- Ring/Linie in lon/lat -> Liste von Blickvektoren, Kanten in lon/lat verdichtet
local function viewlist(pts, closed, step)
  step = step or S.step
  local res = {}
  local n = #pts
  for i = 1, n do
    local a = pts[i]
    res[#res + 1] = {toview(vec(a[1], a[2]))}
    local b
    if i < n then b = pts[i + 1] elseif closed then b = pts[1] end
    if b then
      local dl = wrap180(b[1] - a[1])
      local dp = b[2] - a[2]
      local d = math.max(abs(dl), abs(dp))
      if d > step then
        local k = math.ceil(d / step)
        for j = 1, k - 1 do
          local t = j / k
          res[#res + 1] = {toview(vec(a[1] + t * dl, a[2] + t * dp))}
        end
      end
    end
  end
  return res
end
local function inside(v) return v[3] >= S.capcos end
-- Schnittpunkt der Kante a-b mit dem Kappenrand (Bisektion auf der Sehne, normiert)
local function crossing(a, b)
  local lo, hi = 0, 1
  local ain = inside(a)
  local m
  for _ = 1, 30 do
    local t = (lo + hi) / 2
    local x, y, z = a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2]), a[3] + t * (b[3] - a[3])
    local r = sqrt(x * x + y * y + z * z)
    m = {x / r, y / r, z / r}
    if inside(m) == ain then lo = t else hi = t end
  end
  return m
end
local function retract(v, prev)
  local X, Y = v[1], v[2]
  local r = sqrt(X * X + Y * Y)
  if r < 1e-9 then
    if prev then X, Y = prev[1], prev[2] r = sqrt(X * X + Y * Y) end
    if r < 1e-9 then X, Y, r = 1, 0, 1 end
  end
  return {S.capsin * X / r, S.capsin * Y / r, S.capcos}
end
local function projv(v)
  local x, y = proj_view(v[1], v[2], v[3])
  return {finish_xy(x, y)}
end
local function rimpoints(a, b, res)
  -- Punkte auf dem Rand zwischen a und b (kurzer Weg)
  local t1, t2 = atan2(a[2], a[1]), atan2(b[2], b[1])
  local d = t2 - t1
  while d > pi do d = d - 2 * pi end
  while d < -pi do d = d + 2 * pi end
  local k = math.ceil(abs(d) / rad(2))
  for j = 1, k - 1 do
    local t = t1 + d * j / k
    res[#res + 1] = {S.capsin * cos(t), S.capsin * sin(t), S.capcos}
  end
end
local function rimcircle()
  local r = {}
  for i = 0, 179 do
    local t = 2 * pi * i / 180
    r[#r + 1] = projv({S.capsin * cos(t), S.capsin * sin(t), S.capcos})
  end
  return r
end
-- Windungszahl des Rings um die Blickachse (Vorzeichen)
local function winding(vs)
  local tot, prev = 0, nil
  for _, v in ipairs(vs) do
    if v[1] * v[1] + v[2] * v[2] > 1e-14 then
      local t = atan2(v[2], v[1])
      if prev then
        local d = t - prev
        while d > pi do d = d - 2 * pi end
        while d < -pi do d = d + 2 * pi end
        tot = tot + d
      end
      prev = t
    end
  end
  -- schliessen
  local f
  for _, v in ipairs(vs) do
    if v[1] * v[1] + v[2] * v[2] > 1e-14 then f = atan2(v[2], v[1]) break end
  end
  if f and prev then
    local d = f - prev
    while d > pi do d = d - 2 * pi end
    while d < -pi do d = d + 2 * pi end
    tot = tot + d
  end
  return floor(tot / (2 * pi) + 0.5)
end
-- Ring -> Liste projizierter Ringe, evenodd-Flag
local function cap_ring(pts, step)
  local vs = viewlist(pts, true, step)
  local n = #vs
  if n < 3 then return {}, false end
  local allin, allout = true, true
  for _, v in ipairs(vs) do
    if inside(v) then allout = false else allin = false end
  end
  if allin then
    local r = {}
    for i, v in ipairs(vs) do r[i] = projv(v) end
    return {r}, false
  end
  -- Ringe gegen den Uhrzeigersinn: Windung -1 = Gegenpunkt der Mitte im
  -- Polygon, +1 = Mitte im Polygon, 0 = keines von beiden
  local w = winding(vs)
  local anti = (w < 0)
  if allout then
    -- Rand ganz verdeckt: Kappe ganz innen (Mitte im Polygon) oder ganz aussen
    if w > 0 then return {rimcircle()}, false end
    return {}, false
  end
  local res = {}
  local prev = vs[n]
  local lastrim
  for i = 1, n do
    local cur = vs[i]
    local pin, cin = inside(prev), inside(cur)
    if pin ~= cin then
      local m = crossing(prev, cur)
      if lastrim and not pin then rimpoints(lastrim, m, res) end
      res[#res + 1] = m
      lastrim = m
    end
    if cin then
      res[#res + 1] = cur
      lastrim = nil
    else
      local q = retract(cur, prev)
      if lastrim then rimpoints(lastrim, q, res) end
      res[#res + 1] = q
      lastrim = q
    end
    prev = cur
  end
  local r = {}
  for i, v in ipairs(res) do r[i] = projv(v) end
  if anti then return {rimcircle(), r}, true end
  return {r}, false
end
-- Linie -> sichtbare Stuecke, verdeckte Stuecke
local function cap_line(pts, step, closed)
  local vs = viewlist(pts, closed, step)
  if closed and #vs > 0 then vs[#vs + 1] = vs[1] end
  local vis, hid = {}, {}
  local cur
  local curin
  for i, v in ipairs(vs) do
    local vin = inside(v)
    if i == 1 then
      cur = {v} curin = vin
    elseif vin == curin then
      cur[#cur + 1] = v
    else
      local m = crossing(vs[i - 1], v)
      cur[#cur + 1] = m
      if curin then vis[#vis + 1] = cur else hid[#hid + 1] = cur end
      cur = {m, v} curin = vin
    end
  end
  if cur and #cur >= 2 then
    if curin then vis[#vis + 1] = cur else hid[#hid + 1] = cur end
  end
  local function pr(list, back)
    local res = {}
    for _, l in ipairs(list) do
      local r = {}
      for i, v in ipairs(l) do
        if back then r[i] = {finish_xy(v[1], v[2])} else r[i] = projv(v) end
      end
      res[#res + 1] = r
    end
    return res
  end
  local backlist = {}
  if S.back then backlist = pr(hid, true) end
  return pr(vis), backlist
end

---------------------------------------------------------------------------
-- Vielflaechner-Modus (Dymaxion): Abschneiden an den Kugeldreiecken
---------------------------------------------------------------------------
-- Ecken des Ikosaeders in Fullers Lage (Laenge, Breite) und ein ueberlappungs-
-- freies Kantennetz (Ecke, x, y; Kantenlaenge 1), berechnet so, dass moeglichst
-- wenig Land zerschnitten wird.
local DYMVERT = {{10.536199, 64.7}, {-5.24539, 2.300882}, {58.157706, 10.447378},
  {122.3, 39.1}, {-143.47849, 50.103201}, {-67.13233, 23.717925},
  {36.52151, -50.103201}, {112.86767, -23.717925}, {174.75461, -2.300882},
  {-57.7, -39.1}, {-121.842294, -10.447378}, {-169.463801, -64.7}}
local DYMFACES = {
{{1,0.250000,0.433013},{2,-0.250000,1.299038},{3,-0.750000,0.433013}},
{{1,0.250000,0.433013},{6,0.750000,1.299038},{2,-0.250000,1.299038}},
{{1,0.250000,0.433013},{3,-0.750000,0.433013},{4,-0.250000,-0.433013}},
{{1,0.250000,0.433013},{4,-0.250000,-0.433013},{5,0.750000,-0.433013}},
{{1,0.250000,0.433013},{5,0.750000,-0.433013},{6,1.250000,0.433013}},
{{2,-0.250000,1.299038},{7,-1.250000,1.299038},{3,-0.750000,0.433013}},
{{2,1.750000,1.299038},{6,1.250000,0.433013},{10,2.250000,0.433013}},
{{2,1.750000,1.299038},{10,2.250000,0.433013},{7,2.750000,1.299038}},
{{3,-0.750000,0.433013},{8,-1.250000,-0.433013},{4,-0.250000,-0.433013}},
{{3,-1.750000,0.433013},{7,-2.250000,-0.433013},{8,-1.250000,-0.433013}},
{{4,-0.250000,-0.433013},{9,0.250000,-1.299038},{5,0.750000,-0.433013}},
{{4,-0.250000,-0.433013},{8,-1.250000,-0.433013},{9,-0.750000,-1.299038}},
{{5,0.750000,-0.433013},{11,1.750000,-0.433013},{6,1.250000,0.433013}},
{{5,0.750000,-0.433013},{9,0.250000,-1.299038},{11,1.250000,-1.299038}},
{{6,1.250000,0.433013},{11,1.750000,-0.433013},{10,2.250000,0.433013}},
{{7,-2.250000,-0.433013},{12,-1.750000,-1.299038},{8,-1.250000,-0.433013}},
{{7,-2.250000,-0.433013},{10,-2.750000,-1.299038},{12,-1.750000,-1.299038}},
{{8,-1.250000,-0.433013},{12,-1.750000,-1.299038},{9,-0.750000,-1.299038}},
{{9,2.250000,-1.299038},{12,2.750000,-0.433013},{11,1.750000,-0.433013}},
{{10,2.250000,0.433013},{11,1.750000,-0.433013},{12,2.750000,-0.433013}}}

local function v3(a) return {vec(a[1], a[2])} end
local function cross3(a, b) return {a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1]} end
local function dot3(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function inv3(m) -- m: Spalten c1,c2,c3 -> Zeilen der Inversen
  local c1, c2, c3 = m[1], m[2], m[3]
  local r1, r2, r3 = cross3(c2, c3), cross3(c3, c1), cross3(c1, c2)
  local det = dot3(c1, r1)
  for i = 1, 3 do r1[i], r2[i], r3[i] = r1[i] / det, r2[i] / det, r3[i] / det end
  return {r1, r2, r3}
end
local function polysetup()
  local faces = {}
  local V = {}
  for i, a in ipairs(DYMVERT) do V[i] = v3(a) end
  local edge
  for _, F in ipairs(DYMFACES) do
    local a, b, c = V[F[1][1]], V[F[2][1]], V[F[3][1]]
    local ce = {a[1] + b[1] + c[1], a[2] + b[2] + c[2], a[3] + b[3] + c[3]}
    local l = sqrt(dot3(ce, ce))
    ce = {ce[1] / l, ce[2] / l, ce[3] / l}
    local g = {}
    for i, v in ipairs({a, b, c}) do
      local k = 1 / dot3(v, ce)
      g[i] = {v[1] * k, v[2] * k, v[3] * k}
    end
    if not edge then
      local d = {g[1][1] - g[2][1], g[1][2] - g[2][2], g[1][3] - g[2][3]}
      edge = sqrt(dot3(d, d))
    end
    local n = {cross3(a, b), cross3(b, c), cross3(c, a)}
    faces[#faces + 1] = {c = ce, n = n, inv = inv3(g),
      N = {{F[1][2], F[1][3]}, {F[2][2], F[2][3]}, {F[3][2], F[3][3]}}}
  end
  for _, f in ipairs(faces) do
    for _, q in ipairs(f.N) do q[1], q[2] = q[1] * edge, q[2] * edge end
  end
  S.faces = faces
end
local function faceproj(f, v)
  local k = 1 / dot3(v, f.c)
  local g = {v[1] * k, v[2] * k, v[3] * k}
  local w1, w2, w3 = dot3(f.inv[1], g), dot3(f.inv[2], g), dot3(f.inv[3], g)
  local N = f.N
  return w1 * N[1][1] + w2 * N[2][1] + w3 * N[3][1], w1 * N[1][2] + w2 * N[2][2] + w3 * N[3][2]
end
local function faceof(v)
  local best, bd = nil, -huge
  for _, f in ipairs(S.faces) do
    local d = dot3(v, f.c)
    if d > bd then best, bd = f, d end
  end
  return best
end
function G.polyproj(x, y, z)
  local v = {x, y, z}
  return faceproj(faceof(v), v)
end
-- Liste {lon,lat} -> verdichtete Einheitsvektoren
local function veclist(pts, closed, step)
  step = step or S.step
  local res = {}
  local n = #pts
  for i = 1, n do
    local a = pts[i]
    res[#res + 1] = {vec(a[1], a[2])}
    local b
    if i < n then b = pts[i + 1] elseif closed then b = pts[1] end
    if b then
      local dl = wrap180(b[1] - a[1])
      local dp = b[2] - a[2]
      local d = math.max(abs(dl) * cos(rad(math.max(abs(a[2]), abs(b[2])))), abs(dp))
      if d > step then
        local k = math.ceil(d / step)
        for j = 1, k - 1 do
          local t = j / k
          res[#res + 1] = {vec(a[1] + t * dl, a[2] + t * dp)}
        end
      end
    end
  end
  return res
end
local function planeclip(ring, n)
  local res = {}
  local m = #ring
  if m == 0 then return res end
  local prev = ring[m]
  local dp = dot3(prev, n)
  for i = 1, m do
    local cur = ring[i]
    local dc = dot3(cur, n)
    if (dc >= 0) ~= (dp >= 0) then
      local t = dp / (dp - dc)
      res[#res + 1] = {prev[1] + t * (cur[1] - prev[1]), prev[2] + t * (cur[2] - prev[2]),
        prev[3] + t * (cur[3] - prev[3])}
    end
    if dc >= 0 then res[#res + 1] = cur end
    prev, dp = cur, dc
  end
  return res
end
local function poly_ring(pts)
  local vs = veclist(pts, true)
  local out = {}
  for _, f in ipairs(S.faces) do
    local q = vs
    for _, n in ipairs(f.n) do
      q = planeclip(q, n)
      if #q < 3 then break end
    end
    if #q >= 3 then
      local r = {}
      for i, v in ipairs(q) do r[i] = {finish_xy(faceproj(f, v))} end
      out[#out + 1] = r
    end
  end
  return out
end
local function poly_line(pts, closed)
  local vs = veclist(pts, closed)
  if closed and #vs > 0 then vs[#vs + 1] = vs[1] end
  local out = {}
  for _, f in ipairs(S.faces) do
    local cur
    for i = 1, #vs - 1 do
      local a, b = vs[i], vs[i + 1]
      local t0, t1 = 0, 1
      for _, n in ipairs(f.n) do
        local da, db = dot3(a, n), dot3(b, n)
        if da < 0 and db < 0 then t0, t1 = 1, 0 break end
        if da < 0 then t0 = math.max(t0, da / (da - db))
        elseif db < 0 then t1 = math.min(t1, da / (da - db)) end
      end
      if t0 < t1 then
        local function at(t) return {a[1] + t * (b[1] - a[1]), a[2] + t * (b[2] - a[2]), a[3] + t * (b[3] - a[3])} end
        local p0, p1 = at(t0), at(t1)
        if not cur or t0 > 0 then cur = {{finish_xy(faceproj(f, p0))}} out[#out + 1] = cur end
        cur[#cur + 1] = {finish_xy(faceproj(f, p1))}
        if t1 < 1 then cur = nil end
      else
        cur = nil
      end
    end
  end
  return out
end
local function poly_outline()
  local res = {}
  for _, f in ipairs(S.faces) do
    local r = {}
    for k = 0, 2 do
      local A, B = f.N[k + 1], f.N[(k + 1) % 3 + 1]
      for j = 0, 9 do
        local t = j / 10
        r[#r + 1] = {finish_xy(A[1] + t * (B[1] - A[1]), A[2] + t * (B[2] - A[2]))}
      end
    end
    res[#res + 1] = r
  end
  return res
end

---------------------------------------------------------------------------
-- gemeinsame Schnittstelle
---------------------------------------------------------------------------
-- Ausschnitt-Vorfilter (lon/lat-Rechteck)
local function regionhit(pts)
  if not S.region then return true end
  local a, b, c, d = bbox_ll(pts)
  local R = S.region
  if d < R[3] - 2 or c > R[4] + 2 then return false end
  if b - a > 300 then return true end
  for k = -1, 1 do
    if b + 360 * k >= R[1] - 2 and a + 360 * k <= R[2] + 2 then return true end
  end
  return false
end

-- Polygon (Liste von Ringen, lon/lat) zeichnen
local function polygons(polys, style, extra)
  local rings = {}
  local evenodd = false
  for _, poly in ipairs(polys) do
    if regionhit(poly[1]) then
      for _, ring in ipairs(poly) do
        if S.kind == 'world' then
          for _, r in ipairs(world_ring(ring)) do rings[#rings + 1] = r end
        elseif S.kind == 'poly' then
          for _, r in ipairs(poly_ring(ring)) do rings[#rings + 1] = r end
        else
          local rs, eo = cap_ring(ring)
          if eo then
            -- eigener Pfad mit even odd rule
            emitpath(rs, true, style, (extra and extra .. ',' or '') .. 'even odd rule')
          else
            for _, r in ipairs(rs) do rings[#rings + 1] = r end
          end
        end
      end
    end
  end
  if #rings > 0 then emitpath(rings, true, style, extra) end
end
local function lines(list, style, closed, backstyle)
  local res, back = {}, {}
  for _, l in ipairs(list) do
    if regionhit(l) then
      if S.kind == 'world' then
        local ll = l
        if closed then ll = {} for i, q in ipairs(l) do ll[i] = q end ll[#ll + 1] = l[1] end
        for _, r in ipairs(world_line(ll)) do res[#res + 1] = r end
      elseif S.kind == 'poly' then
        for _, r in ipairs(poly_line(l, closed)) do res[#res + 1] = r end
      else
        local v, h = cap_line(l, nil, closed)
        for _, r in ipairs(v) do res[#res + 1] = r end
        for _, r in ipairs(h) do back[#back + 1] = r end
      end
    end
  end
  if #back > 0 then emitpath(back, false, style, 'map back' .. (backstyle or '')) end
  if #res > 0 then emitpath(res, false, style) end
end

-- Daten-Polygone dekodieren (mit Zwischenspeicher)
local decoded = setmetatable({}, {__mode = 'k'})
local function polys_of(raw, Sc)
  if decoded[raw] then return decoded[raw] end
  local res = {}
  for _, poly in ipairs(raw) do
    local p = {}
    for _, ring in ipairs(poly) do p[#p + 1] = decode(ring, Sc) end
    res[#res + 1] = p
  end
  decoded[raw] = res
  return res
end
local function lines_of(raw, Sc)
  if decoded[raw] then return decoded[raw] end
  local res = {}
  for _, l in ipairs(raw) do res[#res + 1] = decode(l, Sc) end
  decoded[raw] = res
  return res
end

---------------------------------------------------------------------------
-- Kleinkreise, Grosskreise, Loxodromen
---------------------------------------------------------------------------
-- Kleinkreis um (lon,lat) mit Winkelradius r (Grad), gegen den Uhrzeigersinn
local function smallcircle(lon, lat, r, n)
  n = n or math.max(72, math.ceil(360 / S.step))
  local cx, cy, cz = vec(lon, lat)
  local l, p = rad(lon), rad(lat)
  local ex, ey, ez = -sin(l), cos(l), 0
  local nx, ny, nz = -sin(p) * cos(l), -sin(p) * sin(l), cos(p)
  local rr = rad(r)
  local res = {}
  for i = 0, n - 1 do
    local t = 2 * pi * i / n
    local a, b = sin(rr) * cos(t), sin(rr) * sin(t)
    local x = cx * cos(rr) + a * ex + b * nx
    local y = cy * cos(rr) + a * ey + b * ny
    local z = cz * cos(rr) + a * ez + b * nz
    local lo, la = lonlat(x, y, z)
    res[#res + 1] = {lo, la}
  end
  return res
end
local function greatarc(a, b, extend)
  local ax, ay, az = vec(a[1], a[2])
  local bx, by, bz = vec(b[1], b[2])
  local d = acos(clamp(ax * bx + ay * by + az * bz, -1, 1))
  local res = {}
  if d < 1e-12 then return {a, b} end
  -- orthonormale Basis in der Ebene
  local ux, uy, uz = ax, ay, az
  local wx, wy, wz = bx - cos(d) * ax, by - cos(d) * ay, bz - cos(d) * az
  local wl = sqrt(wx * wx + wy * wy + wz * wz)
  wx, wy, wz = wx / wl, wy / wl, wz / wl
  local t0, t1 = 0, d
  if extend then t0, t1 = 0, 2 * pi end
  local n = math.max(2, math.ceil(deg(t1 - t0) / (S.step / 2)))
  for i = 0, n do
    local t = t0 + (t1 - t0) * i / n
    local x = ux * cos(t) + wx * sin(t)
    local y = uy * cos(t) + wy * sin(t)
    local z = uz * cos(t) + wz * sin(t)
    res[#res + 1] = {lonlat(x, y, z)}
  end
  return res, deg(d)
end
local function rhumb(a, b)
  local p1, p2 = rad(a[2]), rad(b[2])
  local dl = wrap180(b[1] - a[1])
  local n = math.max(2, math.ceil(math.max(abs(dl), abs(b[2] - a[2])) / (S.step / 2)))
  local res = {}
  local y1, y2 = log(tan(pi / 4 + p1 / 2)), log(tan(pi / 4 + p2 / 2))
  for i = 0, n do
    local t = i / n
    local lat
    if abs(p2 - p1) < 1e-12 then lat = a[2]
    else lat = deg(2 * math.atan(exp(y1 + t * (y2 - y1))) - pi / 2) end
    res[#res + 1] = {a[1] + t * dl, lat}
  end
  return res
end
local function gcdist(a, b)
  local p1, p2 = rad(a[2]), rad(b[2])
  local dl = rad(b[1] - a[1])
  local h = sin((p2 - p1) / 2) ^ 2 + cos(p1) * cos(p2) * sin(dl / 2) ^ 2
  return deg(2 * asin(math.min(1, sqrt(h))))
end
local function bearing(a, b)
  local p1, p2 = rad(a[2]), rad(b[2])
  local dl = rad(b[1] - a[1])
  local y = sin(dl) * cos(p2)
  local x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
  return (deg(atan2(y, x)) + 360) % 360
end
local function rhumbdist(a, b)
  local p1, p2 = rad(a[2]), rad(b[2])
  local dp = p2 - p1
  local dpsi = log(tan(pi / 4 + p2 / 2) / tan(pi / 4 + p1 / 2))
  local q = (abs(dpsi) > 1e-12) and dp / dpsi or cos(p1)
  local dl = rad(wrap180(b[1] - a[1]))
  return deg(sqrt(dp * dp + q * q * dl * dl)), (deg(atan2(dl, dpsi)) + 360) % 360
end

---------------------------------------------------------------------------
-- Orte: Benutzerpunkte, Zahlen, Staedte
---------------------------------------------------------------------------
local userpts = {}
local cityidx
local function lower(s)
  s = s:lower()
  s = s:gsub('Ä', 'ä'):gsub('Ö', 'ö'):gsub('Ü', 'ü')
  return s
end
local function cityindex()
  if cityidx then return cityidx end
  cityidx = {}
  local d = data('places').places or {}
  for _, c in ipairs(d) do
    for _, nm in ipairs({c[1], c[2]}) do
      local k = lower(nm)
      local old = cityidx[k]
      if not old or (c[6] > old[6]) or (c[7] > old[7] and c[6] == old[6]) then cityidx[k] = c end
    end
  end
  return cityidx
end
local function parseangle(s)
  s = s:gsub('%s', '')
  local v = tonumber(s)
  if v then return v end
  -- 52d31m12s N / 52:31:12N / 52°31'N
  local sign = 1
  local h = s:match('[NSEWOnsewo]$')
  if h then
    s = s:sub(1, -2)
    if h == 'S' or h == 's' or h == 'W' or h == 'w' then sign = -1 end
  end
  local parts = {}
  for n in s:gmatch('[%d%.]+') do parts[#parts + 1] = tonumber(n) end
  if #parts == 0 then return nil end
  local neg = s:match('^%-') and -1 or 1
  local val = (parts[1] or 0) + (parts[2] or 0) / 60 + (parts[3] or 0) / 3600
  return sign * neg * val
end
local trim = require('hhgym-base').trim
-- Liste von Namen: Trenner ';' oder ','
local function splitnames(s)
  if type(s) == 'table' then return s end
  local res = {}
  local sep = s:find(';') and ';' or ','
  for item in (s .. sep):gmatch('([^' .. sep .. ']*)' .. sep) do
    item = trim(item)
    if item ~= '' then res[#res + 1] = item end
  end
  return res
end
-- Ortsliste: Trenner ';' oder ','; zwei Zahlen hintereinander = ein Ort
-- (der erste Teil darf einen Namen tragen: Brocken=10.616,51.799)
local function isnum(t) return t:match('^%(?%s*%-?[%d%.]+[^%a]*[NSEWO]?%s*%)?$') ~= nil end
local function splitplaces(s)
  if type(s) == 'table' then return s end
  if s:find(';') then return splitnames(s) end
  local toks = splitnames(s)
  local res = {}
  local i = 1
  while i <= #toks do
    local t = toks[i]
    if (isnum(t) or isnum(t:match('^[^=]+=(.*)$') or '')) and toks[i + 1] and isnum(toks[i + 1]) then
      res[#res + 1] = (t .. ',' .. toks[i + 1]):gsub('[()]', '')
      i = i + 2
    else
      res[#res + 1] = t
      i = i + 1
    end
  end
  return res
end
local getpoint
local function landmark(k)
  for _, c in ipairs(data('points').points or {}) do
    if lower(c[1]) == k or lower(c[2]) == k then return c end
  end
  for _, c in ipairs(data('names').peaks or {}) do
    if c[1] ~= '' and (lower(c[1]) == k or lower(c[2]) == k) then return c end
  end
end
getpoint = function(name)
  if type(name) == 'table' then return name end
  name = trim(name):gsub('^%((.*)%)$', '%1')
  if userpts[name] then return userpts[name] end
  local nm, pos = name:match('^([^=]+)=(.*)$')
  if nm then
    local q = getpoint(pos)
    return q and {q[1], q[2], city = q.city, name = trim(nm)}
  end
  local a, b = name:match('^([^,]+),([^,]+)$')
  if a then
    local lon, lat = parseangle(a), parseangle(b)
    if lon and lat then return {lon, lat} end
  end
  local c = cityindex()[lower(name)]
  if c then return {c[4], c[5], city = c} end
  c = landmark(lower(name))
  if c then return {c[3], c[4], name = name} end
  G.warn('Ort "' .. name .. '" unbekannt')
  return nil
end
G.getpoint = getpoint

local function cityname(c)
  if not c then return '' end
  if S.lang == 'de' then return c[2] end
  return c[1]
end

---------------------------------------------------------------------------
-- Gradnetz, Rand
---------------------------------------------------------------------------
local function meridianline(lon)
  local r = {}
  local a, b = S.latmin, S.latmax
  local n = math.ceil((b - a) / (S.step / 2))
  for i = 0, n do r[#r + 1] = {lon, a + (b - a) * i / n} end
  return r
end
local function parallelline(lat)
  local r = {}
  local n = math.ceil(360 / (S.step / 2))
  for i = 0, n do r[#r + 1] = {S.lon0 - 180 + 360 * i / n, lat} end
  return r
end
-- Umriss der Karte (projiziert)
local function outline_rings()
  if S.kind == 'cap' then return {rimcircle()} end
  if S.kind == 'poly' then return poly_outline() end
  local st = S.step / 2
  local res = {}
  local function edge(L, l1, p1, l2, p2)
    local n = math.max(1, math.ceil(math.max(abs(l2 - l1), abs(p2 - p1)) / st))
    for i = 0, n do
      local t = i / n
      local x, y = pwl(l1 + t * (l2 - l1), p1 + t * (p2 - p1), L)
      res[#res + 1] = {finish_xy(x, y)}
    end
  end
  local a, b = S.latmin, S.latmax
  if #S.lobes == 1 then
    local L = S.lobes[1]
    edge(L, -180, a, -180, b) edge(L, -180, b, 180, b)
    edge(L, 180, b, 180, a) edge(L, 180, a, -180, a)
    return {res}
  end
  local north, south = {}, {}
  for _, L in ipairs(S.lobes) do
    if L[4] > 0 then north[#north + 1] = L else south[#south + 1] = L end
  end
  table.sort(north, function(u, v) return u[1] < v[1] end)
  table.sort(south, function(u, v) return u[1] > v[1] end)
  for _, L in ipairs(north) do
    local lo, hi = math.max(a, L[3]), math.min(b, L[4])
    edge(L, L[1], lo, L[1], hi) edge(L, L[1], hi, L[2], hi) edge(L, L[2], hi, L[2], lo)
  end
  for _, L in ipairs(south) do
    local lo, hi = math.max(a, L[3]), math.min(b, L[4])
    edge(L, L[2], hi, L[2], lo) edge(L, L[2], lo, L[1], lo) edge(L, L[1], lo, L[1], hi)
  end
  return {res}
end
local function outline() return outline_rings()[1] end

local function degtext(v, kind)
  local a = abs(v)
  local s
  if abs(a - floor(a + 0.5)) < 1e-6 then s = fmt('%d', floor(a + 0.5))
  else s = fmt('%.1f', a):gsub('%.', '{,}') end
  local h = ''
  if kind == 'lon' then
    if v > 1e-9 and v < 180 - 1e-9 then h = (S.lang == 'de') and 'O' or 'E'
    elseif v < -1e-9 and v > -180 + 1e-9 then h = 'W' end
  else
    if v > 1e-9 then h = 'N' elseif v < -1e-9 then h = 'S' end
  end
  if h ~= '' then h = '\\,' .. h end
  return '$' .. s .. '^\\circ$' .. h
end

---------------------------------------------------------------------------
-- Datum, Sonnenstand
---------------------------------------------------------------------------
-- Zeit und Sonnenstand kommen aus dem Astronomiekern hhgym-base-astro
local Astro = require('hhgym-base-astro')
local Pl = require('hhgym-base-place')
local function parsedate(ds, ts) return Astro.parsejd(ds, ts, 12) end
local subsolar = Astro.subsolar
G.subsolar = subsolar

---------------------------------------------------------------------------
-- Szene aufbauen
---------------------------------------------------------------------------
local setup
function G.setup(p) return setup(p) end
setup = function(p)
  S = {}
  local name = (p.projection or 'equirectangular'):lower():gsub('%-', ' ')
  name = ALIAS[name] or name
  local PR = P[name]
  if not PR then
    G.warn('Entwurf "' .. name .. '" unbekannt, nehme equirectangular')
    PR = P.equirectangular name = 'equirectangular'
  end
  S.P, S.kind, S.name = PR, PR.kind, name
  S.lang = p.language or 'de'
  S.histsource = p.histsource
  S.today = p.today
  S.lon0 = tonumber(p.lon0) or 0
  S.lat0 = tonumber(p.lat0)
  S.p1 = tonumber(p.p1) or PR.p1
  S.p2 = tonumber(p.p2)
  S.tilt = rad(tonumber(p.tilt) or 0)
  S.ct, S.st = cos(S.tilt), sin(S.tilt)
  S.step = tonumber(p.step) or 1
  S.mindist = (tonumber(p.mindist) and tonumber(p.mindist) * PT) or 0.4
  S.tol = 0.12
  S.back = (p.back == true)
  S.res = p.resolution or 'auto'
  S.minring = tonumber(p.minring) or 0.3
  -- Ausschnitt
  if p.region then
    local R = {}
    for i = 1, 4 do R[i] = tonumber(p.region[i]) end
    if R[1] > R[2] then R[2] = R[2] + 360 end
    S.region = R
    if not S.lat0 then S.lat0 = (R[3] + R[4]) / 2 end
    if not tonumber(p.lon0) then S.lon0 = wrap180((R[1] + R[2]) / 2) end
    if not S.p1 and PR.conic then
      S.p1 = R[3] + (R[4] - R[3]) / 6
      S.p2 = S.p2 or (R[4] - (R[4] - R[3]) / 6)
    end
  end
  if not S.lat0 then
    if PR.conic then S.lat0 = ((S.p1 or 30) + (S.p2 or S.p1 or 60)) / 2 else S.lat0 = 0 end
  end
  if PR.conic then
    S.p1 = S.p1 or 30
    S.p2 = S.p2 or (S.p1 == 30 and 60 or S.p1)
  end
  S.p1 = S.p1 or 0
  S.p2 = S.p2 or S.p1
  S.p1r, S.p2r, S.p0r = rad(S.p1), rad(S.p2), rad(S.lat0)
  S.cosp1 = cos(S.p1r)
  if abs(S.cosp1) < 1e-6 then S.cosp1 = 1e-6 end
  S.latmin, S.latmax = PR.latmin, PR.latmax
  if p.latrange then S.latmin, S.latmax = tonumber(p.latrange[1]), tonumber(p.latrange[2]) end
  if PR.setup then PR.setup(S) end
  S.latmin, S.latmax = S.latmin or -90, S.latmax or 90
  S.lobes = {}
  for _, b in ipairs(PR.lobes or {{-180, 180, -90, 90, 0}}) do
    local L = {b[1], b[2], b[3], b[4], b[5]}
    L.xoff = (S.kind == 'world') and (PR.f(rad(b[5]), 0, S)) or 0
    S.lobes[#S.lobes + 1] = L
  end
  if S.kind == 'poly' then polysetup() end
  -- Kappe
  if S.kind == 'cap' then
    local cap = tonumber(p.cap) or PR.cap
    if name == 'perspective' then
      S.dist = tonumber(p.distance) or 3
      if S.dist <= 1.0001 then S.dist = 1.0001 end
      local c = deg(acos(1 / S.dist))
      cap = math.min(tonumber(p.cap) or c, c)
    end
    S.cap = cap
    S.capcos, S.capsin = cos(rad(cap)), sin(rad(cap))
    local l, ph = rad(S.lon0), rad(S.lat0)
    S.ex, S.ey, S.ez = -sin(l), cos(l), 0
    S.nx, S.ny, S.nz = -sin(ph) * cos(l), -sin(ph) * sin(l), cos(ph)
    S.cx, S.cy, S.cz = cos(ph) * cos(l), cos(ph) * sin(l), sin(ph)
    if name ~= 'orthographic' then S.back = false end
  end
  -- Massstab
  S.scale, S.ox, S.oy = 1, 0, 0
  local xs, ys = {}, {}
  local function addpt(x, y) xs[#xs + 1] = x ys[#ys + 1] = y end
  if S.region then
    local R = S.region
    local n = 40
    for i = 0, n do
      for j = 0, n do
        local lon, lat = R[1] + (R[2] - R[1]) * i / n, R[3] + (R[4] - R[3]) * j / n
        if i == 0 or j == 0 or i == n or j == n or (i % 5 == 0 and j % 5 == 0) then
          local x, y, vis = projpoint(lon, lat)
          if vis ~= false then addpt(x, y) end
        end
      end
    end
  else
    for _, r in ipairs(outline_rings()) do
      for _, q in ipairs(r) do addpt(q[1], q[2]) end
    end
  end
  local xmin, xmax, ymin, ymax = huge, -huge, huge, -huge
  for i = 1, #xs do
    xmin, xmax = math.min(xmin, xs[i]), math.max(xmax, xs[i])
    ymin, ymax = math.min(ymin, ys[i]), math.max(ymax, ys[i])
  end
  local w, h = xmax - xmin, ymax - ymin
  if w <= 0 then w = 1 end
  if h <= 0 then h = 1 end
  local sc
  if tonumber(p.radius) then sc = tonumber(p.radius) * PT
  elseif tonumber(p.width) and tonumber(p.height) then
    sc = math.min(tonumber(p.width) * PT / w, tonumber(p.height) * PT / h)
  elseif tonumber(p.height) then sc = tonumber(p.height) * PT / h
  elseif tonumber(p.width) then sc = tonumber(p.width) * PT / w
  elseif S.kind == 'cap' and not S.region then sc = 3 * PT
  else sc = 12 * PT / w end
  S.scale = sc
  -- Aufloesung nach Massstab (pt je Grad am Mittelpunkt)
  if S.res == 'auto' then
    local ptdeg = sc * pi / 180
    if S.kind == 'world' then ptdeg = ptdeg * (S.cosp1 or 1) end
    S.res = (ptdeg > 3) and '50m' or '110m'
  elseif S.res == 'medium' or S.res == '50m' then S.res = '50m'
  else S.res = '110m' end
  if S.region then
    S.ox, S.oy = (xmin + xmax) / 2 * sc, (ymin + ymax) / 2 * sc
    S.frame = {xmin * sc - S.ox, ymin * sc - S.oy, xmax * sc - S.ox, ymax * sc - S.oy}
    cliprect = fmt('\\clip (%spt,%spt) rectangle (%spt,%spt);', num(S.frame[1]), num(S.frame[2]),
      num(S.frame[3]), num(S.frame[4]))
  else
    S.frame = {xmin * sc, ymin * sc, xmax * sc, ymax * sc}
    cliprect = nil
  end
end

---------------------------------------------------------------------------
-- Operationen
---------------------------------------------------------------------------
local OPS = {}
local values = {}
local function setvalue(name, text, raw)
  values[#values + 1] = {name, text, raw}
end
local function numtext(v, digits)
  digits = digits or 0
  local s = fmt('%.' .. digits .. 'f', v)
  if S and S.lang == 'de' then
    s = s:gsub('%.', '{,}')
    -- Tausenderpunkte (schmaler Abstand)
    local sign, int, rest = s:match('^(%-?)(%d+)(.*)$')
    if int and #int > 4 then
      local parts = {}
      local first = #int % 3
      if first > 0 then parts[#parts + 1] = int:sub(1, first) end
      for i = first + 1, #int, 3 do parts[#parts + 1] = int:sub(i, i + 2) end
      s = sign .. table.concat(parts, '\\,') .. rest
    end
  end
  return s
end

local function node(x, y, style, text, extra)
  emit(fmt('\\node[%s%s] at (%spt,%spt) {%s};\n', stylename(style),
    extra and (',' .. extra) or '', num(x), num(y), text or ''))
end
local function coordinate(name, x, y)
  emit(fmt('\\coordinate (map-%s) at (%spt,%spt);\n', name, num(x), num(y)))
end
local function inframe(x, y)
  if not S.region then return true end
  local F = S.frame
  return x >= F[1] - 0.01 and x <= F[3] + 0.01 and y >= F[2] - 0.01 and y <= F[4] + 0.01
end

OPS.ocean = function(o)
  emitpath(outline_rings(), true, o.style, nil, false)
end
OPS.outline = function(o)
  if S.region then
    local F = S.frame
    emit(fmt('\\path[%s] (%spt,%spt) rectangle (%spt,%spt);\n', stylename(o.style),
      num(F[1]), num(F[2]), num(F[3]), num(F[4])))
  else
    emitpath(outline_rings(), true, o.style)
  end
end
OPS.shade = OPS.ocean
OPS.land = function(o)
  local d = data(S.res)
  polygons(polys_of(d.land or {}, d.scale), o.style)
end
OPS.lakes = function(o)
  local d = data(S.res)
  polygons(polys_of(d.lakes or {}, d.scale), o.style)
end
OPS.coast = function(o)
  local d = data(S.res)
  lines(lines_of(d.coast or {}, d.scale), o.style)
end
OPS.rivers = function(o)
  local d = data(S.res)
  lines(lines_of(d.rivers or {}, d.scale), o.style)
end
OPS.borders = function(o)
  local d = data(S.res)
  lines(lines_of(d.borders or {}, d.scale), o.style)
end

local function matchcountry(c, sel)
  if sel.all then return true end
  for _, k in ipairs(sel) do
    local kl = lower(k)
    if kl == lower(c.iso) or kl == lower(c.iso2 or '') or kl == lower(c.en or '')
       or kl == lower(c.de or '') or kl == lower(c.cont or '') then return true end
  end
  return false
end
OPS.countries = function(o)
  local d = data(S.res)
  local sel = splitnames(o.list or '')
  if #sel == 0 or (#sel == 1 and lower(sel[1]) == 'all') or (#sel == 1 and sel[1] == '*') then
    sel = {all = true}
  end
  local found = {}
  for _, c in ipairs(d.countries or {}) do
    if matchcountry(c, sel) then
      found[#found + 1] = c
      local extra
      if o.political then extra = 'map color ' .. c.col end
      polygons(polys_of(c.poly, d.scale), o.style, extra)
    end
  end
  if o.outline then
    for _, c in ipairs(found) do
      for _, poly in ipairs(polys_of(c.poly, d.scale)) do
        lines(poly, o.outline, true)
      end
    end
  end
  if o.labels then
    for _, c in ipairs(found) do
      local x, y, vis = projpoint(c.lx, c.ly)
      if vis and inframe(x, y) then
        local t = (S.lang == 'de') and c.de or c.en
        if o.quiz then t = G.I.quiztext(o, t, t, c.lx, c.ly) end
        node(x, y, o.lstyle, t)
      end
    end
  end
  if not sel.all then
    for _, k in ipairs(sel) do
      local ok = false
      for _, c in ipairs(found) do if matchcountry(c, {k}) then ok = true end end
      if not ok then G.warn('Land "' .. k .. '" nicht gefunden') end
    end
  end
end
OPS.states = function(o)
  local d = data('states')
  local sc = 1000
  local sel = splitnames(o.list or '')
  local found = {}
  local list = {}
  for _, st in ipairs(d.states or {}) do list[#list + 1] = st end
  -- weitere Laender aus hhgym-geo-data-admin1.lua, nur wenn noetig
  local need = false
  for _, k in ipairs(sel) do
    local kl, hit = lower(k), false
    for _, st in ipairs(list) do
      if kl == lower(st.iso) or kl == lower(st.name) or kl == lower(st.code) then hit = true break end
    end
    if not hit then need = true break end
  end
  if need then for _, st in ipairs(data('admin1').states or {}) do list[#list + 1] = st end end
  for _, st in ipairs(list) do
    local ok = false
    for _, k in ipairs(sel) do
      local kl = lower(k)
      if kl == lower(st.iso) or kl == lower(st.name) or kl == lower(st.code) or kl == lower(st.en or '') then ok = true end
    end
    if ok then
      found[#found + 1] = st
      local extra
      if o.political then extra = 'map color ' .. ((#found - 1) % 7 + 1) end
      polygons(polys_of(st.poly, sc), o.style, extra)
    end
  end
  if o.outline then
    for _, st in ipairs(found) do
      for _, poly in ipairs(polys_of(st.poly, sc)) do lines(poly, o.outline, true) end
    end
  end
  if o.labels then
    for _, st in ipairs(found) do
      local x, y, vis = projpoint(st.lx, st.ly)
      if vis and inframe(x, y) then
        local t = (o.labels == 'code') and st.code or st.name
        if o.quiz then t = G.I.quiztext(o, t, st.name, st.lx, st.ly) end
        node(x, y, o.lstyle, t)
      end
    end
  end
  if #found == 0 then G.warn('keine Verwaltungseinheiten gefunden') end
end
OPS.plates = function(o)
  local d = data('plates')
  local sc = d.scale or 1000
  if o.ridge then lines(lines_of(d.ridge or {}, sc), o.ridge) end
  if o.transform then lines(lines_of(d.transform or {}, sc), o.transform) end
  if o.trench then lines(lines_of(d.trench or {}, sc), o.trench) end
end

OPS.grid = function(o)
  local ls, ps = tonumber(o.lonstep) or 30, tonumber(o.latstep) or 30
  local ml = {}
  local lo = math.ceil((S.lon0 - 180) / ls - 1e-9) * ls
  local lonlist = {}
  for l = lo, S.lon0 + 180 + 1e-9, ls do
    if not (S.kind == 'world' and abs(l - (S.lon0 + 180)) < 1e-9 and abs(lo - (S.lon0 - 180)) < 1e-9) then
      lonlist[#lonlist + 1] = l
    end
  end
  local latlist = {}
  local a = math.ceil(-90 / ps - 1e-9) * ps
  for la = a, 90 + 1e-9, ps do
    if abs(la) < 90 - 1e-9 then latlist[#latlist + 1] = la end
  end
  if not o.nolines then
    for _, l in ipairs(lonlist) do ml[#ml + 1] = meridianline(l) end
    for _, la in ipairs(latlist) do
      if la > S.latmin + 1e-9 and la < S.latmax - 1e-9 then ml[#ml + 1] = parallelline(la) end
    end
    local saved = S.region
    S.region = nil
    lines(ml, o.style)
    S.region = saved
  end
  if o.labels then
    local L = o.lstyle
    if S.region then
      -- an den Rahmenkanten
      local F = S.frame
      for _, l in ipairs(lonlist) do
        local m = meridianline(l)
        local pr = (S.kind == 'world') and world_line(m) or (S.kind == 'poly' and poly_line(m) or cap_line(m))
        for _, piece in ipairs(pr) do
          for i = 1, #piece - 1 do
            local p1, p2 = piece[i], piece[i + 1]
            if (p1[2] - F[2]) * (p2[2] - F[2]) <= 0 and p1[2] ~= p2[2] then
              local t = (F[2] - p1[2]) / (p2[2] - p1[2])
              local x = p1[1] + t * (p2[1] - p1[1])
              if x >= F[1] - 0.01 and x <= F[3] + 0.01 then
                node(x, F[2], L, degtext(wrap180(l), 'lon'), 'anchor=north')
              end
            end
          end
        end
      end
      for _, la in ipairs(latlist) do
        local m = parallelline(la)
        local pr = (S.kind == 'world') and world_line(m) or (S.kind == 'poly' and poly_line(m) or cap_line(m))
        for _, piece in ipairs(pr) do
          for i = 1, #piece - 1 do
            local p1, p2 = piece[i], piece[i + 1]
            if (p1[1] - F[1]) * (p2[1] - F[1]) <= 0 and p1[1] ~= p2[1] then
              local t = (F[1] - p1[1]) / (p2[1] - p1[1])
              local y = p1[2] + t * (p2[2] - p1[2])
              if y >= F[2] - 0.01 and y <= F[4] + 0.01 then
                node(F[1], y, L, degtext(la, 'lat'), 'anchor=east')
              end
            end
          end
        end
      end
    elseif S.kind == 'world' then
      local lat0 = tonumber(o.lonat)
      if not lat0 then
        -- Polgerade kurz (unecht zylindrisch): Beschriftung am Aequator
        local xa = finish_xy(G.pw(-180, S.latmin))
        local xb = finish_xy(G.pw(180, S.latmin))
        local xc = finish_xy(G.pw(-180, 0))
        local xd = finish_xy(G.pw(180, 0))
        if abs(xb - xa) > 0.9 * abs(xd - xc) and not S.P.conic then lat0 = S.latmin
        else lat0 = 0 o.lonat = 0 end
      end
      for _, l in ipairs(lonlist) do
        local lu = wrap180(l - S.lon0)
        if abs(l - S.lon0 - 180) < 1e-9 then lu = 180 end
        if abs(l - S.lon0 + 180) < 1e-9 then lu = -180 end
        local x, y = finish_xy(G.pw(lu, lat0))
        node(x, y, L, degtext(wrap180(l), 'lon'), tonumber(o.lonat) and 'anchor=north west' or 'anchor=north')
      end
      for _, la in ipairs(latlist) do
        if la >= S.latmin and la <= S.latmax then
          local lu = tonumber(o.latat) and wrap180(tonumber(o.latat) - S.lon0) or -180
          local x, y = finish_xy(G.pw(lu, la))
          node(x, y, L, degtext(la, 'lat'), tonumber(o.latat) and 'anchor=south west' or 'anchor=east')
        end
      end
    else
      local lat0 = tonumber(o.lonat) or 0
      local lon0 = tonumber(o.latat) or S.lon0
      for _, l in ipairs(lonlist) do
        local x, y, vis = projpoint(l, lat0)
        if vis then node(x, y, L, degtext(wrap180(l), 'lon'), 'anchor=north west, inner sep=1pt') end
      end
      for _, la in ipairs(latlist) do
        local x, y, vis = projpoint(lon0, la)
        if vis then node(x, y, L, degtext(la, 'lat'), 'anchor=south west, inner sep=1pt') end
      end
    end
  end
end
OPS.meridian = function(o)
  local m = meridianline(tonumber(o.lon))
  if o.from then
    local a, b = tonumber(o.from), tonumber(o.to)
    m = {}
    local n = math.ceil(abs(b - a) / (S.step / 2))
    for i = 0, n do m[#m + 1] = {tonumber(o.lon), a + (b - a) * i / n} end
  end
  lines({m}, o.style)
end
OPS.parallel = function(o)
  local la = tonumber(o.lat)
  local m = parallelline(la)
  if o.from then
    local a, b = tonumber(o.from), tonumber(o.to)
    m = {}
    local n = math.ceil(abs(b - a) / (S.step / 2))
    for i = 0, n do m[#m + 1] = {a + (b - a) * i / n, la} end
  end
  lines({m}, o.style)
end
OPS.circles = function(o)
  local eps = 23.44
  local list = {{0, o.eq}, {eps, o.tropic}, {-eps, o.tropic}, {90 - eps, o.polar}, {-90 + eps, o.polar}}
  for _, e in ipairs(list) do
    if e[2] and e[1] > S.latmin and e[1] < S.latmax then lines({parallelline(e[1])}, e[2]) end
  end
end

OPS.point = function(o)
  local q = getpoint(o.at)
  if not q then return end
  userpts[o.name] = {q[1], q[2], city = q.city}
  local x, y = projpoint(q[1], q[2])
  coordinate(o.name, x, y)
end
local function drawplace(q, o, text)
  local x, y, vis, backvis = projpoint(q[1], q[2])
  if o.name then coordinate(o.name, x, y) end
  if not vis and not (backvis and o.back) then return end
  if not inframe(x, y) then return end
  if o.dot then node(x, y, o.dot, '', backvis and 'map back dot' or nil) end
  if o.quiz then text = G.I.quiztext(o, text, text, q[1], q[2]) end
  if text and text ~= '' and o.lstyle then
    node(x, y, o.lstyle, text, 'anchor=west')
  end
end
OPS.city = function(o)
  for _, nm in ipairs(splitplaces(o.list or '')) do
    local q = getpoint(nm)
    if q then
      local text = o.text
      if not text then
        if q.name then text = q.name
        elseif q.city then text = cityname(q.city)
        elseif nm:find('[,()]') then text = ''
        else text = nm end
      end
      local cname = (not nm:find('[,()]')) and nm or nil
      local dot = o.dot
      if q.city and q.city[6] == 1 and o.capdot then dot = o.capdot end
      if o.nodot then dot = nil end
      drawplace(q, {name = cname, dot = dot, lstyle = o.lstyle,
        back = o.back, quiz = o.quiz, quizstart = o.quizstart}, text)
    end
  end
end
OPS.cities = function(o)
  local d = data('places').places or {}
  local minpop = tonumber(o.minpop) or 0
  local maxrank = tonumber(o.rank) or 10
  local list = {}
  for _, c in ipairs(d) do
    local ok = c[7] >= minpop and c[8] <= maxrank
    if o.capitals and c[6] ~= 1 then ok = false end
    if ok and o.country then
      ok = false
      for _, k in ipairs(splitnames(o.country)) do if lower(k) == lower(c[3]) then ok = true end end
    end
    if ok then list[#list + 1] = c end
  end
  table.sort(list, function(a, b) return a[7] > b[7] end)
  local maxn = tonumber(o.max) or #list
  for i = 1, math.min(maxn, #list) do
    local c = list[i]
    local dot = (c[6] == 1 and o.capdot) or o.dot
    if o.nodot then dot = nil end
    drawplace({c[4], c[5]}, {dot = dot, lstyle = o.labels and o.lstyle, quiz = o.quiz,
      quizstart = o.quizstart}, cityname(c))
  end
end
OPS.label = function(o)
  local q = getpoint(o.at)
  if not q then return end
  local x, y, vis = projpoint(q[1], q[2])
  if vis and inframe(x, y) then node(x, y, o.style, o.text) end
end
OPS.coord = function(o)
  local q = getpoint(o.at)
  if not q then return end
  local x, y = projpoint(q[1], q[2])
  coordinate(o.name, x, y)
end
OPS.route = function(o)
  local a, b = getpoint(o.a), getpoint(o.b)
  if not (a and b) then return end
  local pts
  if o.kind == 'rhumb' then pts = rhumb(a, b)
  else pts = greatarc(a, b, o.extend) end
  if o.extend and o.kind ~= 'rhumb' then lines({pts}, o.style, false)
  else lines({pts}, o.style) end
  if o.mid then
    local m = pts[floor(#pts / 2) + 1]
    local m2 = pts[math.min(#pts, floor(#pts / 2) + 2)]
    local x, y, vis = projpoint(m[1], m[2])
    if vis then node(x, y, o.mid, o.midtext or '') end
  end
end
local function parsedist(s)
  s = tostring(s)
  local v, u = s:match('^%s*([%-%d%.]+)%s*(%a*)%s*$')
  v = tonumber(v) or 0
  if u == 'km' then return deg(v / EARTH) end
  if u == 'm' then return deg(v / 1000 / EARTH) end
  if u == 'nm' or u == 'sm' then return v / 60 end
  return v
end
OPS.circle = function(o)
  local c = getpoint(o.c)
  if not c then return end
  local r = parsedist(o.r)
  local n = tonumber(o.waves) or 1
  for k = n, 1, -1 do
    local ring = smallcircle(c[1], c[2], r * k / n)
    if o.fill then polygons({{ring}}, o.fill) end
    lines({ring}, o.style, true)
  end
end
OPS.cap = function(o)
  local c = getpoint(o.c)
  if not c then return end
  polygons({{smallcircle(c[1], c[2], parsedist(o.r))}}, o.style)
end
local function sphericalarea(ring)
  -- vorzeichenbehaftete Flaeche (Steradiant), positiv = gegen Uhrzeigersinn
  local tot = 0
  local n = #ring
  for i = 1, n do
    local a, b = ring[i], ring[i % n + 1]
    local l1, l2 = rad(a[1]), rad(b[1])
    local p1, p2 = rad(a[2]), rad(b[2])
    local dl = l2 - l1
    while dl > pi do dl = dl - 2 * pi end
    while dl < -pi do dl = dl + 2 * pi end
    tot = tot + 2 * math.atan(tan(dl / 2) * (tan(p1 / 2) + tan(p2 / 2)) /
      (1 + tan(p1 / 2) * tan(p2 / 2)))
  end
  return tot
end
local function polypoints(o)
  local q = {}
  for _, nm in ipairs(splitplaces(o.pts or '')) do
    local p = getpoint(nm)
    if p then q[#q + 1] = p end
  end
  return q
end
OPS.polygon = function(o)
  local q = polypoints(o)
  if #q < 2 then return end
  local ring = {}
  local n = #q
  local last = o.closed and n or n - 1
  for i = 1, last do
    local a, b = q[i], q[i % n + 1]
    local seg
    if o.edges == 'straight' then
      seg = {}
      local dl = wrap180(b[1] - a[1])
      local k = math.max(1, math.ceil(math.max(abs(dl), abs(b[2] - a[2])) / (S.step / 2)))
      for j = 0, k do seg[#seg + 1] = {a[1] + dl * j / k, a[2] + (b[2] - a[2]) * j / k} end
    elseif o.edges == 'rhumb' then seg = rhumb(a, b)
    else seg = greatarc(a, b) end
    for j = 1, #seg - 1 do ring[#ring + 1] = seg[j] end
    if i == last and not o.closed then ring[#ring + 1] = seg[#seg] end
  end
  if o.closed then
    if sphericalarea(ring) < 0 then
      local r2 = {}
      for i = #ring, 1, -1 do r2[#r2 + 1] = ring[i] end
      ring = r2
    end
    if o.fill then polygons({{ring}}, o.fill) end
    lines({ring}, o.style, true)
  else
    lines({ring}, o.style)
  end
end
OPS.tissot = function(o)
  local st = tonumber(o.step) or 30
  local r = parsedist(o.r or 3)
  local rings = {}
  local lat = math.ceil((S.latmin + 1e-9) / st) * st
  for la = -90 + st, 90 - st + 1e-9, st do
    if la - r > S.latmin and la + r < S.latmax then
      for lo = S.lon0 - 180 + st / 2, S.lon0 + 180 - st / 2 + 1e-9, st do
        rings[#rings + 1] = {smallcircle(lo, la, r, 48)}
      end
    end
  end
  if o.equator ~= false then
    for lo = S.lon0 - 180 + st / 2, S.lon0 + 180 - st / 2 + 1e-9, st do
      rings[#rings + 1] = {smallcircle(lo, 0, r, 48)}
    end
  end
  polygons(rings, o.style)
end
OPS.night = function(o)
  local jd = parsedate(o.date or S.today, o.time)
  local lon, lat = subsolar(jd)
  local alon, alat = wrap180(lon + 180), -lat
  local tw = {90}
  if o.twilight then tw = {90, 84, 78, 72} end
  for _, r in ipairs(tw) do
    polygons({{smallcircle(alon, alat, r)}}, o.style)
  end
  if o.terminator then lines({smallcircle(alon, alat, 90)}, o.terminator, true) end
  if o.sun then
    local x, y, vis = projpoint(lon, lat)
    if vis then node(x, y, o.sun, '') end
  end
  userpts['subsolar'] = {lon, lat}
  setvalue(o.name or 'subsolar', degtext(lon, 'lon') .. ', ' .. degtext(lat, 'lat'),
    fmt('%.4f,%.4f', lon, lat))
end
OPS.distance = function(o)
  local a, b = getpoint(o.a), getpoint(o.b)
  if not (a and b) then return end
  local d, km, brg
  if o.kind == 'rhumb' then d, brg = rhumbdist(a, b)
  else d = gcdist(a, b) brg = bearing(a, b) end
  km = rad(d) * EARTH
  setvalue(o.name, numtext(km, tonumber(o.digits) or 0) .. '\\,km', fmt('%.6f', km))
  setvalue(o.name .. '-deg', numtext(d, 2) .. '$^\\circ$', fmt('%.6f', d))
  setvalue(o.name .. '-course', numtext(brg, 1) .. '$^\\circ$', fmt('%.6f', brg))
end
OPS.scalebar = function(o)
  -- Massstab in der Kartenmitte (Ost-West-Richtung)
  local lon, lat
  if o.at_point then
    local q = getpoint(o.at_point) lon, lat = q[1], q[2]
  elseif S.region then lon, lat = (S.region[1] + S.region[2]) / 2, (S.region[3] + S.region[4]) / 2
  else lon, lat = S.lon0, S.lat0 or 0 end
  local d = 0.05
  local x1, y1 = projpoint(lon - d, lat)
  local x2, y2 = projpoint(lon + d, lat)
  local kmdist = rad(2 * d) * cos(rad(lat)) * EARTH
  local ptperkm = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / kmdist
  local len = tonumber(o.length)
  if not len then
    -- runde Laenge, etwa 1/4 der Kartenbreite
    local target = (S.frame[3] - S.frame[1]) / 4 / ptperkm
    local e = 10 ^ floor(log(target, 10))
    for _, m in ipairs({1, 2, 5, 10}) do if m * e <= target then len = m * e end end
  end
  local L = len * ptperkm
  local x0, y0 = S.frame[1] + 10, S.frame[2] + 10
  local at = o.at and o.at ~= '' and o.at or fmt('(%spt,%spt)', num(x0), num(y0))
  emit('\\begin{scope}[shift={' .. at .. '}]\n')
  local segs = tonumber(o.segments) or 4
  for i = 0, segs - 1 do
    emit(fmt('\\path[%s%s] (%spt,0pt) rectangle (%spt,3pt);\n', stylename(o.style),
      (i % 2 == 0) and ',map scalebar dark' or ',map scalebar light', num(L * i / segs), num(L * (i + 1) / segs)))
  end
  emit(fmt('\\node[%s,anchor=north] at (0pt,0pt) {0};\n', stylename(o.lstyle)))
  emit(fmt('\\node[%s,anchor=north] at (%spt,0pt) {%s\\,km};\n', stylename(o.lstyle), num(L), numtext(len, 0)))
  emit('\\end{scope}\n')
end
OPS.tikz = function(o)
  emit('\\map@K{' .. o.id .. '}\n')
end
OPS.dot = function(o)
  for _, nm in ipairs(splitplaces(o.list or '')) do
    local q = getpoint(nm)
    if q then
      local x, y, vis, bv = projpoint(q[1], q[2])
      if (vis or (bv and o.back)) and inframe(x, y) then node(x, y, o.style, '', bv and 'map back dot' or nil) end
    end
  end
end

---------------------------------------------------------------------------
-- Zugang fuer die Zusatzmodule (Projektionen, Themenkarten, Physische Karten)
---------------------------------------------------------------------------
local I = {}
I.S = function() return S end
I.emit, I.emitpath, I.polygons, I.lines, I.node, I.coordinate = emit, emitpath, polygons, lines, node, coordinate
I.projpoint, I.getpoint, I.setvalue, I.numtext, I.degtext = projpoint, getpoint, setvalue, numtext, degtext
I.smallcircle, I.greatarc, I.rhumb, I.data, I.polys_of, I.lines_of = smallcircle, greatarc, rhumb, data, polys_of, lines_of
I.splitnames, I.splitplaces, I.lower, I.inframe, I.outline_rings = splitnames, splitplaces, lower, inframe, outline_rings
I.num, I.stylename, I.vec, I.lonlat, I.wrap180, I.clamp = num, stylename, vec, lonlat, wrap180, clamp
I.finish_xy, I.setup, I.trim, I.cityname, I.parsedist = finish_xy, function(p) return setup(p) end, trim, cityname, parsedist
I.drawplace, I.warn = drawplace, G.warn
I.parsedate, I.subsolar, I.Astro, I.EARTH, I.PT = parsedate, subsolar, Astro, EARTH, PT
I.meridianline, I.parallelline = meridianline, parallelline
I.shclip, I.unwrap, I.pathstr, I.gcdist, I.bearing, I.rhumbdist = shclip, unwrap, pathstr, gcdist, bearing, rhumbdist
I.matchcountry = matchcountry
I.cities = function() return data('places').places or {} end
-- Lage in Einheiten des Erdradius (vor Massstab und Drehung)
function I.unitxy(lon, lat)
  if S.kind == 'world' then return G.pw(wrap180(lon - S.lon0), clamp(lat, -90, 90)) end
  if S.kind == 'poly' then return G.polyproj(vec(lon, lat)) end
  local X, Y, Z = toview(vec(lon, lat))
  return S.P.g(X, Y, Z, S)
end
function I.bool(v) return v == true or v == 'true' end
-- Ringe einer Polygonliste (projiziert) ohne Ausgabe, z. B. fuer \clip
function I.collect(polys)
  local rings, eo = {}, false
  for _, poly in ipairs(polys) do
    if regionhit(poly[1]) then
      for _, ring in ipairs(poly) do
        local rs
        if S.kind == 'world' then rs = world_ring(ring)
        elseif S.kind == 'poly' then rs = poly_ring(ring)
        else
          local e
          rs, e = cap_ring(ring)
          eo = eo or e
        end
        for _, r in ipairs(rs) do rings[#rings + 1] = r end
      end
    end
  end
  return rings, eo
end
function I.clipframe() if cliprect then emit(cliprect .. '\n') end end
-- Quiz: Text einer Beschriftung (Nummer bzw. Loesung) und Eintrag in die Liste
local function dms(v, kind)
  local a = abs(v)
  local dd = floor(a)
  local mm = floor((a - dd) * 60 + 0.5)
  if mm == 60 then dd, mm = dd + 1, 0 end
  local h
  if kind == 'lon' then h = (v >= 0) and ((S.lang == 'de') and 'O' or 'E') or 'W'
  else h = (v >= 0) and 'N' or 'S' end
  return fmt('%d$^\\circ$\\,%02d$\'$\\,%s', dd, mm, h)
end
I.dms = dms
function I.quiztext(o, text, name, lon, lat)
  if not o.quiz or o.quiz == 'false' then return text end
  S.quizn = (S.quizn or (tonumber(o.quizstart) or 1) - 1) + 1
  local n = S.quizn
  local mark = tostring(n)
  if o.quiz == 'letters' then mark = string.char(64 + ((n - 1) % 26) + 1) end
  S.quiz = S.quiz or {}
  S.quiz[#S.quiz + 1] = {mark, name or text or '', dms(lat, 'lat') .. ', ' .. dms(lon, 'lon')}
  if S.solutions then
    return '\\mapQuizMark{' .. mark .. '}\\,\\mapQuizSolution{' .. (text or '') .. '}'
  end
  return '\\mapQuizMark{' .. mark .. '}'
end
-- Farbe {r,g,b} (0..1) als TikZ-Farbangabe
function I.rgb(c)
  return fmt('{rgb,255:red,%d;green,%d;blue,%d}', floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5),
    floor(c[3] * 255 + 0.5))
end
-- Liste von Zahlen aus Text
function I.numlist(s)
  local r = {}
  if type(s) == 'table' then return s end
  for v in tostring(s or ''):gmatch('[^,;%s{}]+') do
    local x = tonumber(v)
    if x then r[#r + 1] = x end
  end
  return r
end
-- Liste aus Text (Trenner , oder ;), Klammern auf oberster Ebene beachtet
function I.list(s)
  if type(s) == 'table' then return s end
  s = trim(tostring(s or ''))
  if s:sub(1, 1) == '{' and s:sub(-1) == '}' then s = s:sub(2, -2) end
  local sep = s:find(';') and ';' or ','
  local r = {}
  for _, v in ipairs(require('hhgym-base').splittop(s, sep)) do
    v = trim(v)
    if v ~= '' then r[#r + 1] = v end
  end
  return r
end
G.I = I
for _, m in ipairs({'hhgym-geo-proj', 'hhgym-geo-thematic', 'hhgym-geo-physical'}) do
  local ok, f = pcall(dofile, finddata(m))
  if ok and type(f) == 'function' then f(G, I, OPS)
  else G.warn('Modul ' .. m .. ' fehlt: ' .. tostring(f)) end
end
-- Bibliotheken (\usetikzgeolibrary): hhgym-geo-<name>.lua, erst bei Bedarf
local loaded = {}
local function loadlibs(p)
  for m in tostring(p.libs or ''):gmatch('[^,%s]+') do
    if not loaded[m] then
      loaded[m] = true
      local ok, f = pcall(dofile, finddata('hhgym-geo-' .. m))
      if ok and type(f) == 'function' then f(G, I, OPS)
      else G.warn('Bibliothek ' .. m .. ' fehlt: ' .. tostring(f)) end
    end
  end
end

---------------------------------------------------------------------------
-- Lauf
---------------------------------------------------------------------------
local function writefile(p, body)
  local f = io.open(p.outfile, 'w')
  f:write('\\hhgymcachedhash{' .. p.hash .. '}%\n')
  f:write(body)
  f:close()
end
function G.run(p)
  warnings = {}
  userpts = {}
  values = {}
  out = {}
  loadlibs(p)
  setup(p)
  S.texfile = p.outfile
  S.solutions = (p.solutions == true or p.solutions == 'true')
  local scene = S
  emit('\\begingroup\n')
  for _, o in ipairs(p.ops or {}) do
    local f = OPS[o[1]]
    if f then
      local places = Pl.read(o.pos, o.dist, G.warn)      -- Lage der Beschriftungen dieses Befehls
      local first = #out + 1
      local ok, err = pcall(f, o)
      if not ok then G.warn('Fehler in ' .. o[1] .. ': ' .. tostring(err)) end
      if places then
        local code = Pl.nodes(table.concat(out, '', first), places)
        for i = #out, first, -1 do out[i] = nil end
        out[first] = code
        for _, k in ipairs(places:unused()) do G.warn('pos/dist: keine Beschriftung ' .. k) end
      end
    else
      G.warn('unbekannte Operation ' .. tostring(o[1]))
    end
  end
  emit('\\endgroup\n')
  S = scene
  -- Rahmen fuer die Bounding Box
  local F = S.frame
  if not p.nobbox then
    emit(fmt('\\path[use as bounding box, draw=none] (%spt,%spt) rectangle (%spt,%spt);\n',
      num(F[1]), num(F[2]), num(F[3]), num(F[4])))
  end
  for _, q in ipairs(S.quiz or {}) do
    emit(fmt('\\map@quizitem{%s}{%s}{%s}%%\n', q[1], q[2], q[3]))
  end
  -- Werte
  for _, v in ipairs(values) do
    emit(fmt('\\map@setvalue{%s}{%s}{%s}%%\n', v[1], v[2], v[3]))
  end
  for _, w in ipairs(warnings) do
    emit('\\map@warn{' .. w:gsub('[{}\\]', '') .. '}%\n')
  end
  writefile(p, table.concat(out))
end
-- nur Werte (ausserhalb einer Karte)
function G.runvalues(p)
  warnings, userpts, values, out = {}, {}, {}, {}
  loadlibs(p)
  S = {lang = p.language or 'de', step = 1, today = p.today,
    solutions = (p.solutions == true or p.solutions == 'true')}
  for _, o in ipairs(p.ops or {}) do
    local f = OPS[o[1]]
    if f then
      local ok, err = pcall(f, o)
      if not ok then G.warn('Fehler: ' .. tostring(err)) end
    end
  end
  for _, v in ipairs(values) do
    emit(fmt('\\map@setvalue{%s}{%s}{%s}%%\n', v[1], v[2], v[3]))
  end
  for _, w in ipairs(warnings) do emit('\\map@warn{' .. w:gsub('[{}\\]', '') .. '}%\n') end
  writefile(p, table.concat(out))
end

return G
