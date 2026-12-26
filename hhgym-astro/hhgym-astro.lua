-- hhgym-astro.lua -- Rechenkern von hhgym-astro (TeX-Schnittstelle)
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
--
-- Alle Funktionen bekommen Texte und geben TeX-Code als Text zurueck; sie
-- werden ueber \hhgym@luacall{hhgym-astro}{...} aufgerufen und sind zustandslos:
-- Objekte, Datensaetze und Anpassungen stehen in der Registry-Zeichenkette,
-- die TeX bei jedem Aufruf mitgibt ("kind:name=spec;;...").
local K  = require('hhgym-base')
local U  = require('hhgym-base-units')
local N  = require('hhgym-base-num')
local P  = require('hhgym-base-plot')
local Mo = require('hhgym-base-model')
local AP = require('hhgym-base-astrophys')
local RA = require('hhgym-base-radiation')
local A = {}

local num = P.num

local function err(msg) return "\\astroError{" .. msg .. "}" end
local function warn(msg) return "\\astroWarning{" .. msg .. "}" end
local function qty(v, tex)
  return "\\astroQty{" .. num(v) .. "}{" .. (tex or "") .. "}"
end
local function L(lang, de, en) return lang == "de" and de or en end
local function tr(t, lang) return t and (t[lang] or t.en or t.de) or "" end

-----------------------------------------------------------------------------
-- Registry
-----------------------------------------------------------------------------
local function registry(s)
  local R = { data = {}, fit = {}, obj = {}, spec = {}, orbit = {} }
  s = s or ""
  for entry in (s .. ";;"):gmatch("(.-);;") do
    local kind, name, spec = entry:match("^%s*(%a+):(.-)=(.*)$")
    if kind and R[kind] then R[kind][K.trim(name)] = spec end
  end
  return R
end

-- Objekte (SI-Tabellen); Vorgabeeinheiten nach Typ
local typeunits = {
  star = { mass = "Msun", radius = "Rsun", luminosity = "Lsun", temperature = "K", distance = "pc" },
  planet = { mass = "Mearth", radius = "Rearth", semimajor = "au", period = "d", distance = "au" },
  moon = { mass = "Mmoon", radius = "km", semimajor = "km", period = "d" },
  galaxy = { mass = "Msun", radius = "kpc", luminosity = "Lsun", distance = "Mpc" },
}
local function objunits(o)
  return typeunits[o.type or ""] or {}
end

local function buildobj(R, name, depth)
  depth = depth or 0
  local spec = R.obj[name]
  local ref = U.ref[name]
  if not spec then
    if ref then
      local o = {}
      for k, v in pairs(ref) do o[k] = v end
      return o
    end
    return nil, "Objekt '" .. name .. "' ist nicht definiert"
  end
  local O = K.parse(spec)
  local o = {}
  if O.map.like and depth < 5 then
    local base, e = buildobj(R, K.trim(O.map.like), depth + 1)
    if not base then return nil, e end
    for k, v in pairs(base) do o[k] = v end
    o.de, o.en = nil, nil
  end
  o.type = O.map.type or o.type
  o.label = O.map.label or O.map.name or name
  local tu = typeunits[o.type or ""] or {}
  for _, it in ipairs(O.order) do
    local q = AP.qname(it.k)
    local info = AP.quantities[q]
    if info and not info.derived and it.v then
      local x, e = U.quantity(it.v, tu[q] or info.unit, info.unit)
      if not x then return nil, "Objekt " .. name .. ", " .. it.k .. ": " .. e end
      o[q] = x
    end
  end
  AP.complete(o)
  return o
end

local function objects(R)
  local refs = {}
  for name in pairs(R.obj) do
    local o = buildobj(R, name)
    if o then refs[name] = o end
  end
  for name, o in pairs(U.ref) do if not refs[name] then refs[name] = o end end
  return refs
end

-----------------------------------------------------------------------------
-- Konstanten, Einheiten
-----------------------------------------------------------------------------
function A.constant(name, unit, raw)
  local cst = U.const[K.trim(name)]
  if not cst then return err("Konstante '" .. name .. "' unbekannt") end
  unit = K.trim(unit or "")
  if unit == "" then unit = cst.unit end
  local v, e = U.convert(cst.value, cst.unit, unit)
  if not v then return err(e) end
  if raw == "raw" then return num(v) end
  return qty(v, U.texunit(unit))
end

function A.constinfo(name, what, lang)
  local cst = U.const[K.trim(name)]
  if not cst then return err("Konstante '" .. name .. "' unbekannt") end
  if what == "symbol" then return cst.sym end
  if what == "name" then return lang == "de" and cst.de or cst.en end
  if what == "source" then return cst.src end
  return ""
end

function A.convert(value, from, to, raw)
  local x, u = U.quantity(value, from)
  if not x then return err(u) end
  to = K.trim(to or "")
  if to == "" then to = u.src end
  local v, e = U.convert(x, "", to)
  local tu = U.parse(to)
  if not tu then return err(e) end
  if not U.same(u.d, tu.d) then
    return err("'" .. value .. "' lässt sich nicht in " .. to .. " umrechnen (" ..
      U.dimname(u.d) .. " gegen " .. U.dimname(tu.d) .. ")")
  end
  v = x / tu.f
  if raw == "raw" then return num(v) end
  return qty(v, tu.tex)
end

function A.unit(u)
  local p, e = U.parse(u)
  if not p then return err(e) end
  return p.tex
end

-----------------------------------------------------------------------------
-- Objekte
-----------------------------------------------------------------------------
function A.object(reg, name, q, unit, raw, lang)
  local R = registry(reg)
  local o, e = buildobj(R, K.trim(name))
  if not o then return err(e) end
  q = AP.qname(K.trim(q))
  if q == "label" or q == "name" then
    return o.label or (lang == "de" and o.de or o.en) or name
  end
  local info = AP.quantities[q]
  if not info then return err("Größe '" .. q .. "' unbekannt") end
  local v = AP.derived(o, q)
  if not v then return err("Objekt " .. name .. ": " .. q .. " ist nicht bestimmbar") end
  unit = K.trim(unit or "")
  if unit == "" then unit = objunits(o)[q] or info.unit end
  local out, e2 = U.convert(v, info.unit, unit)
  if not out then return err(e2) end
  if raw == "raw" then return num(out) end
  return qty(out, U.texunit(unit))
end

-----------------------------------------------------------------------------
-- Modelle: Auswertung in Anzeigeeinheiten
-----------------------------------------------------------------------------
-- Funktion x (Anzeige) -> y (Anzeige)
local function displayfun(m, Pm, xu, yu)
  if m.generic then return function(x) return m.f(x, Pm) end end
  return function(x)
    local y = m.f(x * xu.f, Pm)
    return y / yu.f
  end
end

local function units_for(m, O)
  local xs = O.map["x unit"] or (m.x and m.x.unit) or "1"
  local ys = O.map["y unit"] or (m.y and m.y.unit) or "1"
  if m.generic then return { f = 1, d = { 0, 0, 0, 0, 0 }, tex = "", src = xs },
    { f = 1, d = { 0, 0, 0, 0, 0 }, tex = "", src = ys } end
  local xu, e1 = U.parse(xs)
  if not xu then return nil, e1 end
  local yu, e2 = U.parse(ys)
  if not yu then return nil, e2 end
  local mx, my = U.parse(m.x.unit), U.parse(m.y.unit)
  if not U.same(xu.d, mx.d) then return nil, "x unit=" .. xs .. " passt nicht zu " .. m.x.unit end
  if not U.same(yu.d, my.d) then return nil, "y unit=" .. ys .. " passt nicht zu " .. m.y.unit end
  return xu, yu
end

-- Bereichsgrenze: Zahl in x-Einheit oder Groesse mit Einheit
local function bound(s, xu, generic)
  if s == nil then return nil end
  local x, u = U.quantity(s, generic and "" or xu.src)
  if not x then return nil, u end
  if generic then return x end
  return x / xu.f
end

local function legendvalue(p, v, lang)
  local unit = p.unit or ""
  local disp = v
  if unit ~= "" then disp = v / U.parse(unit).f end
  return "$" .. p.sym .. " = \\astroQtyPlain{" .. string.format("%.6g", disp) .. "}{" .. U.texunit(unit) .. "}$"
end

-- Modell aus model= oder spectrum= (mit part=continuum|transmission|<Nummer>)
local function getmodel(R, O)
  if O.map.spectrum then
    local name = K.trim(O.map.spectrum)
    local spec = R.spec[name]
    if not spec then return nil, "Spektrum '" .. name .. "' ist nicht definiert" end
    local S, e = RA.spectrum(spec)
    if not S then return nil, "Spektrum " .. name .. ": " .. e end
    return RA.model(S, name, O.map.part or O.map.component, O.map.frame and K.trim(O.map.frame))
  end
  local m = Mo.get(K.trim(O.map.model or ""))
  if not m then return nil, "Modell '" .. tostring(O.map.model) .. "' unbekannt" end
  return m
end

-- Daten eines Datensatzes in dessen Einheiten: rows {x,y,exm,exp,eym,eyp}, Einheiten, Art
local function dataset(R, name, refs)
  local spec = R.data[name]
  if not spec then return nil, "Datensatz '" .. name .. "' ist nicht definiert" end
  local O = K.parse(spec)
  local rows = {}
  local xunit, yunit = O.map["x unit"] or "1", O.map["y unit"] or "1"
  local kind
  if O.map.file then
    kind = "real"
    local T, e = P.readcsv(O.map.file, { sep = O.map.sep, comment = O.map.comment,
      header = O.map.header and K.bool(O.map.header) or nil, decimal = O.map.decimal,
      skip = tonumber(O.map.skip) })
    if not T then return nil, e end
    local function col(key)
      local c = O.map[key]
      if not c then return nil end
      return T.cols[c] or T.cols[tonumber(c) or -1]
    end
    local cx, cy = col("x") or T.cols[1], col("y") or T.cols[2]
    if not cx or not cy then return nil, "Spalten x/y in " .. O.map.file .. " nicht gefunden" end
    local cex, cey = col("ex"), col("ey")
    local cexm, cexp, ceym, ceyp = col("ex-"), col("ex+"), col("ey-"), col("ey+")
    for i = 1, T.n do
      local x, y = cx[i], cy[i]
      if type(x) == "number" and type(y) == "number" then
        local function g(c, alt) local v = c and c[i] or (alt and alt[i]) return type(v) == "number" and math.abs(v) or 0 end
        rows[#rows + 1] = { x, y, g(cexm, cex), g(cexp, cex), g(ceym, cey), g(ceyp, cey) }
      end
    end
  elseif O.map.model or O.map.spectrum then
    kind = "synthetic"
    local m, em = getmodel(R, O)
    if not m then return nil, em end
    xunit = O.map["x unit"] or m.x.unit
    yunit = O.map["y unit"] or m.y.unit
    local xu, yu = units_for(m, O)
    if not xu then return nil, yu end
    local Pm, e = Mo.params(m, O.map, refs)
    if not Pm then return nil, e end
    local f = displayfun(m, Pm, xu, yu)
    local a = bound(O.map.from or "1", xu, m.generic)
    local b = bound(O.map.to or "10", xu, m.generic)
    local n = tonumber(O.map.n or O.map.points) or 10
    local rng = N.rng(tonumber(O.map.seed) or 1)
    -- noise=3\% (oder 3 percent) relativ, relative noise=0.03 ebenso
    local noise = O.map.noise or "5%"
    if O.map["relative noise"] then noise = (tonumber(O.map["relative noise"]) or 0.05) * 100 .. "%" end
    noise = tostring(noise):gsub("\\%%", "%%"):gsub("%s*percent%s*$", "%%")
    -- noise: "5%" relativ, "2 km/s" absolut (Einheit), "0.3" absolut in y-Anzeigeeinheit
    local rel, abs_
    noise = K.trim(tostring(noise))
    if noise:match("%%$") then
      rel = tonumber(K.trim(noise:sub(1, -2)))
      if not rel then return nil, "noise=" .. noise .. " nicht lesbar" end
      rel = rel / 100
    elseif m.generic or not noise:match("%a") then
      abs_ = tonumber(noise)
      if not abs_ then return nil, "noise=" .. noise .. " nicht lesbar" end
    else
      local nv, nu = U.quantity(noise, yunit, yunit)
      if not nv then return nil, "noise: " .. nu end
      abs_ = nv / yu.f
    end
    local xlog = K.bool(O.map.xlog, false)
    local xnoise = O.map["x noise"]
    local xrel = xnoise and tonumber((tostring(xnoise):gsub("%%%s*$", ""))) / 100 or 0
    for i = 1, n do
      local t = n == 1 and 0.5 or (i - 1) / (n - 1)
      local x = xlog and math.exp(math.log(a) + t * (math.log(b) - math.log(a))) or a + t * (b - a)
      local y = f(x)
      local s = rel and rel * math.abs(y) or abs_
      local yo = y + rng.normal(0, s)
      local xo = x
      local sx = xrel * math.abs(x)
      if sx > 0 then xo = x + rng.normal(0, sx) end
      local showerr = K.bool(O.map.errors, true)
      rows[#rows + 1] = { xo, yo, showerr and sx or 0, showerr and sx or 0,
        showerr and s or 0, showerr and s or 0 }
    end
  else
    return nil, "Datensatz '" .. name .. "': file= oder model= fehlt"
  end
  return { rows = rows, xunit = xunit, yunit = yunit, kind = kind, label = O.map.label,
    generic = O.map.model and Mo.get(K.trim(O.map.model)) and Mo.get(K.trim(O.map.model)).generic }
end

-- Anpassung ausfuehren; Rueckgabe: Tabelle mit Modell, Parametern (SI) und Kennzahlen
local function runfit(R, name, refs)
  local spec = R.fit[name]
  if not spec then return nil, "Anpassung '" .. name .. "' ist nicht definiert" end
  local O = K.parse(spec)
  local m = Mo.get(K.trim(O.map.model or ""))
  if not m then return nil, "Anpassung " .. name .. ": Modell fehlt oder unbekannt" end
  local D, e = dataset(R, K.trim(O.map.data or ""), refs)
  if not D then return nil, e end
  local Pm, e2 = Mo.params(m, O.map, refs)
  if not Pm then return nil, e2 end
  local free = {}
  for _, s in ipairs(K.splittop(O.map.free or "")) do
    s = K.trim(s)
    if s ~= "" then
      if not m.pindex[s] then return nil, "Anpassung " .. name .. ": Parameter '" .. s .. "' gibt es nicht" end
      free[#free + 1] = s
    end
  end
  if #free == 0 then
    for _, p in ipairs(m.params) do free[#free + 1] = p.name end
  end
  -- Daten nach SI (bei allgemeinen Modellen unveraendert)
  local xs, ys, sig = {}, {}, {}
  local xf, yf = 1, 1
  if not m.generic then
    local xu, ex = U.parse(D.xunit)
    local yu, ey = U.parse(D.yunit)
    if not xu then return nil, ex end
    if not yu then return nil, ey end
    if not U.same(xu.d, U.parse(m.x.unit).d) then return nil, "Datensatz passt nicht zu " .. m.name .. " (x)" end
    if not U.same(yu.d, U.parse(m.y.unit).d) then return nil, "Datensatz passt nicht zu " .. m.name .. " (y)" end
    xf, yf = xu.f, yu.f
  end
  local useerr = true
  for i, r in ipairs(D.rows) do
    xs[i], ys[i] = r[1] * xf, r[2] * yf
    local s = 0.5 * (r[5] + r[6]) * yf
    sig[i] = s
    if s <= 0 then useerr = false end
  end
  if K.bool(O.map.weights, true) == false then useerr = false end
  local p0, scale = {}, {}
  for i, n in ipairs(free) do
    local v = Pm[n]
    -- Skala: Startwert, bei 0 die Einheit des Parameters (z. B. 1 d fuer t0 = 0 d)
    local pu = m.params[m.pindex[n]] and m.params[m.pindex[n]].unit
    local uf = pu and U.parse(pu) and U.parse(pu).f or 1
    scale[i] = (v ~= 0) and math.abs(v) or uf
    p0[i] = v / scale[i]
  end
  local f = function(x, q)
    local Q = {}
    for k, v in pairs(Pm) do Q[k] = v end
    for i, n in ipairs(free) do Q[n] = q[i] * scale[i] end
    return m.f(x, Q)
  end
  local res = N.lmfit(f, xs, ys, useerr and sig or nil, p0, { hfloor = 1e-2 })
  local out = { model = m, P = {}, err = {}, chi2 = res.chi2, redchi2 = res.redchi2,
    dof = res.dof, n = #xs, converged = res.converged, weighted = useerr }
  for k, v in pairs(Pm) do out.P[k] = v end
  for i, n in ipairs(free) do
    out.P[n] = res.p[i] * scale[i]
    out.err[n] = res.sp[i] * scale[i]
  end
  -- Bestimmtheitsmass
  local my = 0
  for i = 1, #ys do my = my + ys[i] end
  my = my / #ys
  local sst, sse = 0, 0
  for i = 1, #ys do
    sst = sst + (ys[i] - my) ^ 2
    sse = sse + (ys[i] - m.f(xs[i], out.P)) ^ 2
  end
  out.r2 = sst > 0 and 1 - sse / sst or 1
  return out
end

-- legend=true|false|Text vereinheitlichen
local function legopt(v)
  if v == nil or v == true then return v end
  local t = K.trim(tostring(v))
  if t == "true" or t == "" then return true end
  if t == "false" or t == "none" then return false end
  return t
end

-----------------------------------------------------------------------------
-- Kurven
-----------------------------------------------------------------------------
-- spec: model=, fit=, from=, to=, x unit=, y unit=, samples=, xlog, ylog,
--       vary=, values=, legend=, extrapolate=, Parameter
function A.plot(reg, spec, style, lang)
  local R = registry(reg)
  local O = K.parse(spec)
  local refs = objects(R)
  local m, Pm, out = nil, nil, {}
  local fitres
  if O.map.fit then
    local res, e = runfit(R, K.trim(O.map.fit), refs)
    if not res then return err(e) end
    fitres = res
    m = res.model
  else
    local e
    m, e = getmodel(R, O)
    if not m then return err(e) end
  end
  local xu, yu = units_for(m, O)
  if not xu then return err(yu) end
  local a, ea = bound(O.map.from, xu, m.generic)
  local b, eb = bound(O.map.to, xu, m.generic)
  if not a then return err(ea or "from= fehlt") end
  if not b then return err(eb or "to= fehlt") end
  local n = tonumber(O.map.samples) or 200
  local xlog = O.map.xlog ~= nil and K.bool(O.map.xlog) or (a > 0 and b / a >= 100)
  local ylog = K.bool(O.map.ylog, false)
  local scalefac = K.eval(O.map["y scale"] or "1") or 1
  -- Parameterscharen
  local variants = {}
  local base = {}
  for k, v in pairs(O.map) do base[k] = v end
  if O.map.vary then
    local pname = K.trim(O.map.vary)
    if not m.pindex[pname] then return err("vary=" .. pname .. ": Parameter gibt es nicht") end
    for _, v in ipairs(K.splittop(O.map.values or "")) do
      v = K.trim(v)
      if v ~= "" then
        local mm = {}
        for k, w in pairs(base) do mm[k] = w end
        mm[pname] = v
        variants[#variants + 1] = { map = mm, vary = pname }
      end
    end
    if #variants == 0 then return err("values= fehlt") end
  else
    variants[1] = { map = base }
  end
  local legend = legopt(O.map.legend)
  for _, var in ipairs(variants) do
    local Pv, e
    if fitres then
      Pv = {}
      for k, v in pairs(fitres.P) do Pv[k] = v end
    else
      Pv, e = Mo.params(m, var.map, refs)
      if not Pv then return err(e) end
    end
    local f0 = displayfun(m, Pv, xu, yu)
    local ycut = tonumber(O.map["y max"] or "")
    local f = function(x)
      local y = scalefac * f0(x)
      if ycut and y > ycut then return 0 / 0 end
      return y
    end
    local leg
    if type(legend) == "string" then leg = legend
    elseif legend == true or (legend == nil and var.vary) then
      if var.vary then leg = legendvalue(m.params[m.pindex[var.vary]], Pv[var.vary], lang)
      elseif fitres then leg = L(lang, "Anpassung", "fit")
      else leg = m.label or tr(m, lang) end
    end
    if legend == nil and not leg and m.label then leg = m.label end
    if legend == nil and not leg and m.spectrum and #m.spectrum.comps > 1 and not m.label then
      leg = L(lang, "Summe", "total")
    end
    if var.vary and type(legend) == "string" then
      leg = legend .. " " .. legendvalue(m.params[m.pindex[var.vary]], Pv[var.vary], lang)
    end
    -- Zusatz: Farbe des Schwarzkoerpers, sichtbarer Bereich, Maximum
    local vstyle = style
    if O.map["blackbody color"] and Pv.T then
      local col = RA.rgbspec(RA.blackbody_rgb(Pv.T))
      vstyle = "color=" .. col .. ((style or "") ~= "" and "," .. style or "")
    end
    if O.map["visible fill"] then
      local lf = xu.f / 1e-9            -- Anzeige-x -> nm
      if not RA.spectral_kind(xu.d) or RA.spectral_kind(xu.d) ~= "length" then
        return err("visible fill braucht eine Wellenlängenachse")
      end
      local op = tonumber(O.map["visible fill"]) or 1
      local l1, l2 = math.max(380, a * lf), math.min(780, b * lf)
      local step = 2
      local l = l1
      while l < l2 do
        local lb = math.min(l + step, l2)
        local xa, xb = l / lf, lb / lf
        local col = RA.rgbspec(RA.wl_rgb(0.5 * (l + lb)))
        out[#out + 1] = string.format(
          "\\addplot[draw=none,fill=%s,fill opacity=%s,forget plot] coordinates {(%s,0) (%s,%s) (%s,%s) (%s,0)} \\closedcycle;",
          col, num(op), num(xa), num(xa), num(f(xa)), num(xb), num(f(xb)), num(xb))
        l = lb
      end
    end
    local markmax = O.map["mark max"]
    local mmark
    if markmax then
      local xm, ym
      if xlog and a > 0 then
        local t; t, ym = N.argmax(function(u) return f(math.exp(u)) end, math.log(a), math.log(b), 800)
        xm = math.exp(t)
      else xm, ym = N.argmax(f, a, b, 600) end
      local lab = ""
      if O.map["max label"] then
        local ml = K.trim(O.map["max label"])
        local mu = (ml == "true" or ml == "x") and xu.src or ml
        local uu = U.parse(mu)
        if not uu or not U.same(uu.d, xu.d) then
          -- Umrechnung ueber Wellenlaenge/Frequenz/Energie
          local v2, e2 = RA.spectral(xm, xu.src, mu)
          if not v2 then return err(e2) end
          local ks = ({ frequency = "\\nu", length = "\\lambda", energy = "E", wavenumber = "\\tilde\\nu" })[RA.spectral_kind(U.parse(mu).d)]
          lab = string.format("node[astro max label]{$%s_\\mathrm{max} = \\astroQtyPlain{%s}{%s}$}",
            ks or "x", string.format("%.4g", v2), U.texunit(mu))
        else
          lab = string.format("node[astro max label]{$%s_\\mathrm{max} = \\astroQtyPlain{%s}{%s}$}",
            m.x.sym or "x", string.format("%.4g", xm * xu.f / uu.f), U.texunit(mu))
        end
      end
      mmark = { x = xm, y = ym }
      if lab ~= "" then
        out[#out + 1] = string.format("\\path (axis cs:%s,%s) %s;", num(xm), num(ym), lab)
      end
      if O.map["max line"] then
        out[#out + 1] = string.format("\\draw[astro max line] (axis cs:%s,%s) -- ({axis cs:%s,%s} |- {rel axis cs:0,0});",
          num(xm), num(ym), num(xm), num(ym))
      end
    end
    local style = vstyle
    if m.valid then
      -- gueltiger Teil normal, ausserhalb gestrichelt (oder weggelassen)
      local okf = function(x)
        local xs = m.generic and x or x * xu.f
        return m.valid(xs, Pv)
      end
      local pts = P.sample(f, a, b, { n = n, xlog = xlog, ylog = ylog })
      local good, bad = {}, {}
      local prev
      for _, p in ipairs(pts) do
        if p == false then
          good[#good + 1] = false; bad[#bad + 1] = false; prev = nil
        else
          local ok = okf(p[1])
          if prev and prev.ok ~= ok then
            -- Grenze durch Bisektion, Punkt in beide Teile
            local lo, hi = prev.x, p[1]
            for _ = 1, 50 do
              local mid = 0.5 * (lo + hi)
              if okf(mid) == prev.ok then lo = mid else hi = mid end
            end
            local xb = 0.5 * (lo + hi)
            local yb = f(xb)
            if prev.ok then good[#good + 1] = { xb, yb }; good[#good + 1] = false
            else bad[#bad + 1] = { xb, yb }; bad[#bad + 1] = false end
            if ok then good[#good + 1] = { xb, yb } else bad[#bad + 1] = { xb, yb } end
          end
          if ok then good[#good + 1] = p else bad[#bad + 1] = p end
          prev = { x = p[1], ok = ok }
        end
      end
      local function clean(t)
        local r = {}
        for _, p in ipairs(t) do
          if p ~= false or (#r > 0 and r[#r] ~= false) then r[#r + 1] = p end
        end
        while r[#r] == false do r[#r] = nil end
        return r
      end
      good, bad = clean(good), clean(bad)
      if #bad > 0 then
        if K.bool(O.map.extrapolate, true) then
          out[#out + 1] = P.addplot("forget plot,astro extrapolated" .. ((style or "") ~= "" and "," .. style or ""), bad)
        end
        out[#out + 1] = warn(L(lang, "Modell ", "model ") .. m.name .. ": " ..
          L(lang, "Teil der Kurve ausserhalb des Gueltigkeitsbereichs", "part of the curve outside the range of validity"))
      end
      out[#out + 1] = P.addplot(style, good, leg)
      if mmark then
        out[#out + 1] = string.format("\\addplot[astro max,forget plot] coordinates {(%s,%s)};", num(mmark.x), num(mmark.y))
      end
    else
      local pts = P.sample(f, a, b, { n = n, xlog = xlog, ylog = ylog })
      local st = style
      if mmark then
        local k = #pts + 1
        for i, p in ipairs(pts) do if p and p[1] > mmark.x then k = i break end end
        table.insert(pts, k, { mmark.x, mmark.y })
        st = ((style or "") ~= "" and style .. "," or "") .. "astro max,mark indices={" .. k .. "}"
      end
      out[#out + 1] = P.addplot(st, pts, leg)
    end
  end
  return table.concat(out)
end

-- Datensatz zeichnen; spec: x unit=, y unit=, legend=
function A.data(reg, name, spec, style, lang)
  local R = registry(reg)
  local O = K.parse(spec)
  local D, e = dataset(R, K.trim(name), objects(R))
  if not D then return err(e) end
  local xf, yf = 1, 1
  if not D.generic then
    local xs, ys = O.map["x unit"], O.map["y unit"]
    if xs then
      local v, e2 = U.convert(1, D.xunit, xs)
      if not v then return err(e2) end
      xf = v
    end
    if ys then
      local v, e2 = U.convert(1, D.yunit, ys)
      if not v then return err(e2) end
      yf = v
    end
  end
  local rows = {}
  for i, r in ipairs(D.rows) do
    rows[i] = { r[1] * xf, r[2] * yf, r[3] * xf, r[4] * xf, r[5] * yf, r[6] * yf }
  end
  if K.bool(O.map.errors, true) == false then
    for _, r in ipairs(rows) do r[3], r[4], r[5], r[6] = 0, 0, 0, 0 end
  end
  if O.map.z then
    local zf = 1 + (K.eval(O.map.z) or 0)
    for _, r in ipairs(rows) do r[1], r[3], r[4] = r[1] / zf, r[3] / zf, r[4] / zf end
  end
  local leg = legopt(O.map.legend)
  if leg == true or leg == nil then
    if D.kind == "synthetic" then
      leg = (D.label and D.label .. " " or "") .. L(lang, "(synthetische Daten)", "(synthetic data)")
    else leg = D.label or (leg == true and K.trim(name) or nil) end
  elseif leg == false then leg = nil end
  return P.errorplot(style, rows, leg)
end

-- Residuen (Daten minus Anpassung) in den Einheiten des Datensatzes
function A.residuals(reg, fitname, spec, style, lang)
  local R = registry(reg)
  local O = K.parse(spec)
  local refs = objects(R)
  local res, e = runfit(R, K.trim(fitname), refs)
  if not res then return err(e) end
  local FO = K.parse(R.fit[K.trim(fitname)])
  local D = dataset(R, K.trim(FO.map.data), refs)
  local m = res.model
  local xf, yf = 1, 1
  if not m.generic then xf, yf = U.parse(D.xunit).f, U.parse(D.yunit).f end
  local rows = {}
  for i, r in ipairs(D.rows) do
    local yfit = m.f(r[1] * xf, res.P) / yf
    rows[i] = { r[1], r[2] - yfit, r[3], r[4], r[5], r[6] }
  end
  local leg = legopt(O.map.legend)
  if leg == true then leg = L(lang, "Residuen", "residuals") elseif leg == false then leg = nil end
  return P.errorplot(style, rows, leg)
end

function A.fitvalue(reg, fitname, what, unit, raw)
  local R = registry(reg)
  local res, e = runfit(R, K.trim(fitname), objects(R))
  if not res then return err(e) end
  what = K.trim(what)
  local stat = { chi2 = res.chi2, redchi2 = res.redchi2, dof = res.dof, n = res.n, r2 = res.r2 }
  if stat[what] then return raw == "raw" and num(stat[what]) or "\\astroQty{" .. num(stat[what]) .. "}{}" end
  local pname, iserr = what, false
  if what:match("^error%s+") then pname, iserr = K.trim(what:gsub("^error%s+", "")), true end
  local m = res.model
  local p = m.params[m.pindex[pname] or -1]
  if not p then return err("Parameter '" .. pname .. "' gibt es in " .. m.name .. " nicht") end
  local v = iserr and (res.err[pname] or 0) or res.P[pname]
  unit = K.trim(unit or "")
  if unit == "" then unit = p.unit or "" end
  local uu, e2 = U.parse(unit)
  if not uu then return err(e2) end
  if not m.generic and p.dim and not U.same(uu.d, p.dim) then
    return err("Einheit " .. unit .. " passt nicht zu Parameter " .. pname)
  end
  local out = v / uu.f
  if raw == "raw" then return num(out) end
  if raw == "pm" and not iserr then
    return "\\astroQtyPm{" .. num(out) .. "}{" .. num((res.err[pname] or 0) / uu.f) .. "}{" .. uu.tex .. "}"
  end
  return qty(out, uu.tex)
end

-- Kurve als CSV-Datei schreiben (gleiche Schluessel wie A.plot, ohne vary)
function A.export(reg, file, spec)
  local R = registry(reg)
  local O = K.parse(spec)
  local refs = objects(R)
  local m, em = getmodel(R, O)
  if not m then return err(em) end
  local xu, yu = units_for(m, O)
  if not xu then return err(yu) end
  local Pv, e = Mo.params(m, O.map, refs)
  if not Pv then return err(e) end
  local a, b = bound(O.map.from, xu, m.generic), bound(O.map.to, xu, m.generic)
  if not (a and b) then return err("from=/to= fehlen") end
  local pts = P.sample(displayfun(m, Pv, xu, yu), a, b,
    { n = tonumber(O.map.samples) or 100, xlog = K.bool(O.map.xlog, false), refine = false })
  local rows = {}
  for _, p in ipairs(pts) do if p then rows[#rows + 1] = { p[1], p[2] } end end
  local xn = (m.x.sym or "x") .. " [" .. xu.src .. "]"
  local yn = (m.y.sym or "y") .. " [" .. yu.src .. "]"
  local ok, e2 = P.writecsv(K.trim(file), { (xn:gsub("\\", "")), (yn:gsub("\\", "")) }, rows)
  if not ok then return err(e2) end
  return ""
end

-----------------------------------------------------------------------------
-- Beschriftungen und Modellinformationen
-----------------------------------------------------------------------------
function A.label(model, axis, unit, form, lang)
  local m = Mo.get(K.trim(model))
  if not m then return err("Modell '" .. model .. "' unbekannt") end
  local ax = m[K.trim(axis)]
  if not ax then return err("Achse '" .. axis .. "': x oder y") end
  unit = K.trim(unit or "")
  if unit == "" then unit = ax.unit or "1" end
  local tex = U.texunit(unit)
  local name = tr(ax, lang)
  local s = "$" .. ax.sym .. "$"
  if form ~= "short" and name ~= "" and name ~= ax.sym then s = name .. " " .. s end
  if tex ~= "" then s = s .. " " .. L(lang, "in", "in") .. " \\unit{" .. tex .. "}" end
  return s
end

function A.info(model, what, lang)
  local m = Mo.get(K.trim(model))
  if not m then return err("Modell '" .. model .. "' unbekannt") end
  what = K.trim(what)
  if what == "name" then return tr(m, lang) end
  if what == "formula" then return m.formula or "" end
  if what == "kind" then return tr(Mo.kinds[m.kind], lang) end
  if what == "reference" then return m.ref or "" end
  if what == "validity" then return (lang == "de" and m.validtext_de or m.validtext_en) or "" end
  if what == "parameters" then
    local t = {}
    for _, p in ipairs(m.params) do
      local x = U.quantity(p.default)
      local u = U.parse(p.unit or "")
      t[#t + 1] = "$" .. p.sym .. "$" .. ((p.de or p.en) and " (" .. (lang == "de" and (p.de or p.en) or (p.en or p.de)) .. ")" or "") ..
        " = " .. qty(x / u.f, u.tex)
    end
    return table.concat(t, ", ")
  end
  if what == "all" then
    local t = { "\\astroInfoLine{" .. L(lang, "Modell", "Model") .. "}{" .. tr(m, lang) .. " (\\texttt{" .. m.name .. "})}",
      "\\astroInfoLine{" .. L(lang, "Art", "Type") .. "}{" .. tr(Mo.kinds[m.kind], lang) .. "}" }
    if m.formula then t[#t + 1] = "\\astroInfoLine{" .. L(lang, "Formel", "Formula") .. "}{$" .. m.formula .. "$}" end
    t[#t + 1] = "\\astroInfoLine{" .. L(lang, "Parameter", "Parameters") .. "}{" .. A.info(model, "parameters", lang) .. "}"
    local v = A.info(model, "validity", lang)
    if v ~= "" then t[#t + 1] = "\\astroInfoLine{" .. L(lang, "Gültigkeit", "Validity") .. "}{" .. v .. "}" end
    if m.ref and m.ref ~= "" then t[#t + 1] = "\\astroInfoLine{" .. L(lang, "Quelle", "Reference") .. "}{" .. m.ref .. "}" end
    return "\\astroInfoBegin" .. table.concat(t) .. "\\astroInfoEnd"
  end
  return err("Angabe '" .. what .. "' unbekannt")
end

-----------------------------------------------------------------------------
-- Strahlung: Werte, Farbband, Farben, zweite Achse
-----------------------------------------------------------------------------
-- y-Wert eines Modells/Spektrums an der Stelle x (Text mit Einheit)
function A.eval(reg, spec, x, unit, raw)
  local R = registry(reg)
  local O = K.parse(spec)
  local m, e = getmodel(R, O)
  if not m then return err(e) end
  local Pv, e2 = Mo.params(m, O.map, objects(R))
  if not Pv then return err(e2) end
  local xs, ex = U.quantity(x, m.generic and "" or m.x.unit)
  if not xs then return err(ex) end
  local y = m.f(xs, Pv)
  unit = K.trim(unit or "")
  if unit == "" then unit = m.y.unit or "1" end
  if m.generic then return raw == "raw" and num(y) or qty(y, "") end
  local uu, eu = U.parse(unit)
  if not uu then return err(eu) end
  if not U.same(uu.d, U.parse(m.y.unit).d) then return err("Einheit " .. unit .. " passt nicht zu " .. m.y.unit) end
  if raw == "raw" then return num(y / uu.f) end
  return qty(y / uu.f, uu.tex)
end

-- Lage (what=x) oder Hoehe (what=y) des Maximums im Bereich from..to
function A.peak(reg, spec, what, unit, raw)
  local R = registry(reg)
  local O = K.parse(spec)
  local m, e = getmodel(R, O)
  if not m then return err(e) end
  local Pv, e2 = Mo.params(m, O.map, objects(R))
  if not Pv then return err(e2) end
  local xm, ym
  if m.peak and not O.map.from then
    xm = m.peak(Pv); ym = m.f(xm, Pv)
  else
    local a = U.quantity(O.map.from or "", m.x.unit)
    local b = U.quantity(O.map.to or "", m.x.unit)
    if not (a and b) then return err("from= und to= fehlen") end
    local f = function(x) return m.f(x, Pv) end
    if a > 0 and b / a > 50 then
      local g = function(t) return m.f(math.exp(t), Pv) end
      local t; t, ym = N.argmax(g, math.log(a), math.log(b), 800)
      xm = math.exp(t)
    else xm, ym = N.argmax(f, a, b, 800) end
  end
  what = K.trim(what)
  local v, base = xm, m.x.unit
  if what == "y" then v, base = ym, m.y.unit end
  unit = K.trim(unit or "")
  if unit == "" then unit = base or "1" end
  local uu, eu = U.parse(unit)
  if not uu then return err(eu) end
  local out
  if U.same(uu.d, U.parse(base).d) then out = v / uu.f
  else
    local w, ew = RA.spectral(v, "m", unit)
    if what ~= "x" or not w then return err(ew or ("Einheit " .. unit .. " passt nicht")) end
    out = RA.spectral(v / U.parse(base).f, base, unit)
  end
  if raw == "raw" then return num(out) end
  return qty(out, uu.tex)
end

-- Farbband eines Spektrums (Koordinaten 0..1 in x und y)
function A.band(reg, name, spec)
  local R = registry(reg)
  local O = K.parse(spec)
  local s = R.spec[K.trim(name)]
  local S
  if s then
    local e
    S, e = RA.spectrum(s)
    if not S then return err(e) end
  else
    -- Element direkt: \astrospectrumband{H}{emission}
    local mode = O.map.absorption and "absorption" or "emission"
    local rest = {}
    for _, it in ipairs(O.order) do
      if not ((it.k == "absorption" or it.k == "emission") and it.v == nil) then rest[#rest + 1] = it.raw end
    end
    local e
    S, e = RA.spectrum((mode == "emission" and "continuum=none, emission={" or "continuum=flat, absorption={") ..
      K.trim(name) .. "}," .. table.concat(rest, ","))
    if not S then return err(e) end
  end
  local a = U.quantity(O.map.from or "380 nm", "nm")
  local b = U.quantity(O.map.to or "750 nm", "nm")
  local n = tonumber(O.map.steps) or 600
  local mode = O.map.brightness
  if not mode then mode = (#S.absl > 0 and not S.nocont) and "transmission" or "intensity" end
  local vals, vmax = {}, 0
  for i = 0, n - 1 do
    -- jeder Streifen: Extremwert aus 7 Stuetzstellen, damit schmale Linien nicht fehlen
    local v
    if mode == "flat" then v = 1
    else
      for j = 0, 6 do
        local l = a + (i + j / 6) * (b - a) / n
        local w = mode == "transmission" and S.transmission(l) or S.f(l)
        if v == nil then v = w
        elseif mode == "transmission" then v = math.min(v, w) else v = math.max(v, w) end
      end
    end
    vals[i] = v
    if v > vmax then vmax = v end
  end
  local g = K.eval(O.map.gamma or "1") or 1
  local out = {}
  for i = 0, n - 1 do
    local l = a + (i + 0.5) * (b - a) / n
    local r, gg, bb = RA.wl_rgb(l * 1e9)
    local k = vmax > 0 and (vals[i] / vmax) ^ g or 0
    if k > 1 then k = 1 end
    out[#out + 1] = string.format("\\fill[color=%s] (%s,0) rectangle (%s,1);",
      RA.rgbspec(r * k, gg * k, bb * k), num(i / n), num((i + 1.02) / n))
  end
  -- schmale Linien zusaetzlich als Striche (sonst schmaler als ein Streifen)
  local lg = K.eval(O.map["line gamma"] or "0") or 0
  if K.bool(O.map.lines, true) then
    for _, l in ipairs(S.emil) do
      if l[1] >= a and l[1] <= b then
        local x = (l[1] - a) / (b - a)
        local r, gg, bb = RA.wl_rgb(l[1] * 1e9)
        local k = math.min(1, (l[2] or 1) ^ lg)
        if S.nocont then
          out[#out + 1] = string.format("\\draw[astro band line,color=%s] (%s,0) -- (%s,1);",
            RA.rgbspec(r * k, gg * k, bb * k), num(x), num(x))
        end
      end
    end
    if mode == "transmission" then
      for _, l in ipairs(S.absl) do
        if l[1] >= a and l[1] <= b then
          local x = (l[1] - a) / (b - a)
          local d = 1 - S.transmission(l[1])
          if O.map["line gamma"] then d = math.min(1, (l[2] or 1) ^ lg) end
          out[#out + 1] = string.format("\\draw[astro band line,black,opacity=%s] (%s,0) -- (%s,1);",
            num(d), num(x), num(x))
        end
      end
    end
  end
  -- Skala
  if O.map.ticks then
    for _, t in ipairs(K.splittop(O.map.ticks)) do
      local tv = tonumber(K.trim(t))
      if tv then
        local x = (tv * 1e-9 - a) / (b - a)
        out[#out + 1] = string.format("\\draw[astro band tick] (%s,0) -- (%s,-0.12) node[below,astro band label]{%s};",
          num(x), num(x), K.trim(t))
      end
    end
  end
  if O.map["mark lines"] then
    for _, list in ipairs({ S.absl, S.emil }) do
      for _, l in ipairs(list) do
        if l[1] >= a and l[1] <= b and (l[3] or "") ~= "" then
          local x = (l[1] - a) / (b - a)
          out[#out + 1] = string.format("\\draw[astro band mark] (%s,1) -- (%s,1.12) node[above,astro band label]{%s};",
            num(x), num(x), l[3])
        end
      end
    end
  end
  return table.concat(out, "")
end

-- Liniendaten eines Elements als Text: Wellenlaengen (nm) mit relativer Intensitaet
function A.lines(el, spec, what)
  local O = K.parse(spec)
  local L, e = RA.element_lines(K.trim(el), { data = O.map.data, charge = O.map.charge or "0",
    imin = K.eval(O.map.Imin or "0") or 0,
    from = O.map.from and U.quantity(O.map.from, "nm") * 1e9 or 380,
    to = O.map.to and U.quantity(O.map.to, "nm") * 1e9 or 750 })
  if not L then return err(e) end
  if what == "count" then return tostring(#L) end
  local t = {}
  for _, l in ipairs(L) do t[#t + 1] = "\\astroLineEntry{" .. string.format("%.2f", l[1]) .. "}{" .. string.format("%.2f", l[2]) .. "}" end
  return table.concat(t, "")
end

-- Beschriftung der Absorptionssysteme eines Spektrums in einem pgfplots-Achsensystem
-- spec: which=all|ism|intervening|bal|dib, frame=rest, y=0.97, length=0.05,
--       min sep=4 (nm), levels=3, show z, from=, to=
local AT = require('hhgym-base-atomic')
function A.abslabels(reg, name, spec)
  local R = registry(reg)
  local s = R.spec[K.trim(name)]
  if not s then return err("Spektrum '" .. name .. "' unbekannt") end
  local S, e = RA.spectrum(s)
  if not S then return err(e) end
  local O = K.parse(spec)
  local mm = O.map
  local which = mm.which and K.trim(mm.which) or "all"
  local rest = mm.frame and K.trim(mm.frame) == "rest"
  local y = K.eval(mm.y or "0.97") or 0.97
  local len = K.eval(mm.length or "0.05") or 0.05
  local sep = K.eval(mm["min sep"] or "4") or 4
  local nlev = tonumber(mm.levels) or 3
  local showz = K.bool(mm["show z"], false)
  local a = mm.from and U.quantity(mm.from, "nm") * 1e9 or -1e99
  local b = mm.to and U.quantity(mm.to, "nm") * 1e9 or 1e99
  local L = {}
  for _, l in ipairs(S.syslabels) do
    local kind = l[4] == "DIB" and "dib" or (l[2]:match("^BAL") and "bal") or (l[3] == 0 and "ism") or "intervening"
    if which == "all" or which == kind or (which == "ism" and kind == "dib") then
      local x = l[1] * 1e9
      if rest then x = x / (1 + S.z) end
      if x >= a and x <= b then L[#L + 1] = { x, l[2], l[3], kind } end
    end
  end
  table.sort(L, function(p, q) return p[1] < q[1] end)
  local out, lev, last = {}, 0, -1e99
  for _, l in ipairs(L) do
    if l[1] - last < sep then lev = (lev + 1) % nlev else lev = 0 end
    last = l[1]
    local y1 = y - lev * 2.2 * len
    local lab = l[2]
    if showz and l[4] == "intervening" then lab = lab .. "\\,{\\scriptsize($z=" .. num(l[3]) .. "$)}" end
    out[#out + 1] = string.format("\\draw[astro absorber tick,astro absorber %s] ({axis cs:%s,0}|-{rel axis cs:0,%s}) -- ({axis cs:%s,0}|-{rel axis cs:0,%s}) node[astro absorber label]{%s};",
      l[4], num(l[1]), num(y1 - len), num(l[1]), num(y1), lab)
  end
  return table.concat(out, "")
end
-- Tabelle der Resonanzlinien (Zeilen fuer tabular): Ion & lambda & f & Gamma
function A.iontable(list)
  local names = AT.ion_order
  if list and K.trim(list) ~= "" then
    names = {}
    for _, n in ipairs(K.splittop(list)) do names[#names + 1] = AT.ionname(n) end
  end
  local rows = {}
  for _, n in ipairs(names) do
    local Ls = AT.ions[n]
    if not Ls then return err("Ion '" .. n .. "' unbekannt") end
    for i, l in ipairs(Ls) do
      rows[#rows + 1] = (i == 1 and AT.ionlabel(n) or "") .. " & \\num{" .. string.format("%.2f", l[1]) ..
        "} & \\num{" .. string.format("%.4g", l[2]) .. "} & \\num{" .. string.format("%.3e", l[3]) .. "}\\\\"
    end
  end
  return table.concat(rows, "")
end

-- Farben als r,g,b (0..1) fuer \\definecolor
function A.rgb(kind, v)
  local r, g, b
  if kind == "blackbody" then
    local x, e = U.quantity(v, "K")
    if not x then return err(e) end
    r, g, b = RA.blackbody_rgb(x)
  else
    local x, e = U.quantity(v, "nm")
    if not x then return err(e) end
    r, g, b = RA.wl_rgb(x * 1e9)
  end
  return string.format("%.4f,%.4f,%.4f", r, g, b)
end
function A.bbcolor(T)
  local x, e = U.quantity(T, "K")
  if not x then return err(e) end
  return RA.rgbspec(RA.blackbody_rgb(x))
end
function A.wlcolor(l)
  local x, e = U.quantity(l, "nm")
  if not x then return err(e) end
  return RA.rgbspec(RA.wl_rgb(x * 1e9))
end

-- Teilstriche im Ruhesystem: Werte (Ruhewellenlaenge) an Positionen (1+z)*Wert
function A.restticks(z, list)
  local zf = 1 + (K.eval(z) or 0)
  local pos, lab = {}, {}
  for _, t in ipairs(K.splittop(list)) do
    t = K.trim(t)
    local v = tonumber(t)
    if v then pos[#pos + 1] = num(v * zf); lab[#lab + 1] = "\\num{" .. t .. "}" end
  end
  return "xtick={" .. table.concat(pos, ",") .. "},xticklabels={" .. table.concat(lab, ",") .. "}"
end

-- Teilstriche einer zweiten Achse: Werte in 'to' an Positionen in 'from'
function A.ticks(from, to, list)
  local pos, lab = {}, {}
  for _, t in ipairs(K.splittop(list)) do
    t = K.trim(t)
    local v = tonumber(t)
    if v then
      local x, e = RA.spectral(v, to, from)
      if not x then
        local uf, ut = U.parse(from), U.parse(to)
        if uf and ut and U.same(uf.d, ut.d) then x = v * ut.f / uf.f
        else return err(e) end
      end
      pos[#pos + 1] = num(x)
      lab[#lab + 1] = "\\num{" .. t .. "}"
    end
  end
  return "xtick={" .. table.concat(pos, ",") .. "},xticklabels={" .. table.concat(lab, ",") .. "}"
end

-- Bibliothek orbits (Bahnen, Hohmann, Lagrange, Probekoerper)
require('hhgym-astro-orbits')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-ephem')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-observe')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-sun')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-stars')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry, buildobj = buildobj })
require('hhgym-astro-lightcurves')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-galaxies')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-cosmology')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-compact')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-solar')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-sundial')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-calendar')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })
require('hhgym-astro-coordinates')(A, { err = err, warn = warn, num = num, qty = qty, registry = registry })

-- pos und dist: Lage der Beschriftungen in allen Bildern. Die Namen sind die Texte
local Pl = require('hhgym-base-place')
local log = K.warner("hhgym-astro")
for _, name in ipairs(K.splittop("orbitdraw,orbitpoint,orbitsectors,orbitarea,hohmann,lagrange,trajectory,jupitermoons,"
  .. "jupiterchart,saturnview,saturnchart,saturnmoons,moonorbit,eclipsescene,seasons,staralt,startrack,skychart,starobs,"
  .. "observable,sunpath,equationoftime,analemma,daylength,suntimes,hrd,ppdot,transit,transitsketch,eclipsingbinary,"
  .. "rvcurve,pulsation,planetmr,transmission,rotationcurve,densityprofiles,sersic,bpt,jeans,scalefactor,distances,"
  .. "hubblediagram,densities,deceleration,lensimages,lensgeometry,microlensing,chirp,massradius,effpotential,sunspots,"
  .. "sundial,sundialview,coordsphere,coordmap,siderealclock,siderealday,gnomon,shadowstick,yearcircle,butterfly,diffrotation,diffrotationdisk,limbdarkening,limbdisk,parker,parkerspiral")) do
  local f = A[name]
  A[name] = function(...)
    local arg, pos, dist = { ... }, nil, nil
    for i, v in ipairs(arg) do
      if type(v) == "string" then
        local rest, p, d = Pl.split(v)
        arg[i], pos, dist = rest, pos or p, dist or d
      end
    end
    local places = Pl.read(pos, dist, log)
    if not places then return f(...) end
    local r = Pl.nodes(f(table.unpack(arg, 1, select("#", ...))), places)
    for _, k in ipairs(places:unused()) do log("pos/dist: keine Beschriftung " .. k) end
    return r
  end
end

function A.models()
  return table.concat(Mo.names(), ", ")
end

return A
