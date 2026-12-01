-- AsteroidView.lua
-- 파괴 가능한 소행성과 보너스 캡슐 소행성을 그린다. Model 을 읽기만 하며, 주입받은 gfx 만 사용한다.

local AsteroidView = {}

local ROCK_FILL = { 0.45, 0.40, 0.36 }
local ROCK_LINE = { 0.72, 0.66, 0.60 }
local CAPSULE_FILL = { 0.35, 0.48, 0.55 }
local CAPSULE_LINE = { 0.95, 0.82, 0.28 }
local CAPSULE_CORE = { 0.35, 0.95, 1.0 }

local function drawOne(gfx, a)
  local cx = a.x + a.w * 0.5
  local cy = a.y + a.h * 0.5
  local rx = a.w * 0.5
  local ry = a.h * 0.5

  gfx.push()
  gfx.translate(cx, cy)
  gfx.rotate(a.rotation or 0)

  local fill = a.hasCapsule and CAPSULE_FILL or ROCK_FILL
  local line = a.hasCapsule and CAPSULE_LINE or ROCK_LINE

  local pts = {
    -rx * 0.85, -ry * 0.35,
    -rx * 0.30, -ry * 0.92,
     rx * 0.45, -ry * 0.80,
     rx * 0.92, -ry * 0.15,
     rx * 0.70,  ry * 0.72,
    -rx * 0.15,  ry * 0.90,
    -rx * 0.88,  ry * 0.45,
  }

  gfx.setColor(fill[1], fill[2], fill[3])
  gfx.polygon("fill", pts)

  gfx.setColor(line[1], line[2], line[3])
  gfx.polygon("line", pts)

  if a.hasCapsule then
    gfx.setColor(CAPSULE_CORE[1], CAPSULE_CORE[2], CAPSULE_CORE[3])
    gfx.circle("fill", 0, 0, math.min(rx, ry) * 0.32)
  end

  gfx.pop()
end

function AsteroidView.draw(gfx, asteroids)
  if not asteroids then
    return
  end
  for i = 1, #asteroids do
    local a = asteroids[i]
    if a.alive then
      drawOne(gfx, a)
    end
  end
end

return AsteroidView
