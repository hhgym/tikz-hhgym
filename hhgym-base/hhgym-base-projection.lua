-- hhgym-base-projection.lua -- Netzentwuerfe der ganzen Kugel fuer mehrere Pakete
-- Copyright (C) 2026. LPPL 1.3c oder spaeter.
--
--   local Pr = require('hhgym-base-projection')
--   x, y = Pr.hammer(l, p), Pr.mollweide(l, p), Pr.plate(l, p)
--                      l: Laenge ab der Mitte (-pi..pi), p: Breite (rad); Kugelradius 1
local Pr = {}
local sqrt, sin, cos, abs, pi = math.sqrt, math.sin, math.cos, math.abs, math.pi
local SQ2 = sqrt(2)

function Pr.plate(l, p) return l, p end
-- Mollweide: Newton fuer theta (nicht 2 theta)
function Pr.mollweide(l, p)
  local t = p
  if abs(abs(p) - pi / 2) > 1e-9 then
    local rhs = pi * sin(p)
    for _ = 1, 40 do
      local d = (2 * t + sin(2 * t) - rhs) / (2 + 2 * cos(2 * t))
      t = t - d
      if abs(d) < 1e-12 then break end
    end
  end
  return 2 * SQ2 / pi * l * cos(t), SQ2 * sin(t)
end
function Pr.hammer(l, p)
  local d = sqrt(1 + cos(p) * cos(l / 2))
  return 2 * SQ2 * cos(p) * sin(l / 2) / d, SQ2 * sin(p) / d
end

return Pr
