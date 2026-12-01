-- emp_asteroid_test.lua
-- EMP 폭탄 발동 시 소행성 피해 규칙(self.empDamage 적용) 및 파괴 이벤트/드랍 일관성 테스트.

package.path = ((arg[0] or ""):match("(.*/)") or "./") .. "?.lua;" .. package.path
local h = require("helper")
local app = arg[1] or "src"
h.setup(app)

local GameModel = require("GameModel")
local AsteroidModel = require("AsteroidModel")

h.test("EMP 폭탄: 고체력 소행성(hp=10)은 기본 기체(empDamage=5)로 즉사하지 않고 정확히 5 피해만 입는다", function()
  local g = GameModel({ width = 600, height = 800, seed = 10 })
  g.enemies = {}
  g.player.bombs = 1

  local highHp = AsteroidModel(200, 200, { hp = 10, hasCapsule = false, vx = 0, vy = 0 })
  local lowHp = AsteroidModel(350, 200, { hp = 4, hasCapsule = true, vx = 0, vy = 0, score = 150 })
  g.asteroids[#g.asteroids + 1] = highHp
  g.asteroids[#g.asteroids + 1] = lowHp

  g:update(0.016, { bomb = true })
  local events = g:drainEvents()
  local destroyedCount = 0
  for _, ev in ipairs(events) do
    if ev.type == "asteroid_destroyed" then
      destroyedCount = destroyedCount + 1
    end
  end

  return highHp.alive
    and highHp.hp == 5
    and not lowHp.alive
    and #g.asteroids == 1
    and #g.items == 1
    and destroyedCount == 1
end)

h.test("EMP 폭탄: EMP 특화 기체(empDamage=8)는 hp=7 소행성을 파괴하고 hp=10 소행성은 hp=2로 남긴다", function()
  local g = GameModel({ width = 600, height = 800, seed = 11, shipId = "emp" })
  g.enemies = {}
  g.player.bombs = 1

  local a7 = AsteroidModel(180, 220, { hp = 7, hasCapsule = false, vx = 0, vy = 0 })
  local a10 = AsteroidModel(360, 220, { hp = 10, hasCapsule = false, vx = 0, vy = 0 })
  g.asteroids[#g.asteroids + 1] = a7
  g.asteroids[#g.asteroids + 1] = a10

  g:update(0.016, { bomb = true })

  return (not a7.alive)
    and a10.alive
    and a10.hp == 2
    and #g.asteroids == 1
end)

h.finish()
