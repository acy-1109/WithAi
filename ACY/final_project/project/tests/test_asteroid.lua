-- test_asteroid.lua
-- 파괴 가능한 소행성(AsteroidModel)과 보너스 캡슐 드롭·충돌·보스전 스폰·뷰 렌더링 헤드리스 테스트.

package.path = ((arg[0] or ""):match("(.*/)") or "./") .. "?.lua;" .. package.path
local h = require("helper")
local app = arg[1] or "src"
h.setup(app)

local GameModel = require("GameModel")
local AsteroidModel = require("AsteroidModel")
local AsteroidView = require("AsteroidView")

h.test("AsteroidModel: 이동/회전 및 화면 밖 이탈 판정", function()
  local a = AsteroidModel(100, 100, { vx = 20, vy = 80, rotSpeed = 1.5, w = 34, h = 34 })
  a:update(0.5)
  if math.abs(a.x - 110) > 1e-6 or math.abs(a.y - 140) > 1e-6 then
    return false
  end
  if math.abs(a.rotation - 0.75) > 1e-6 then
    return false
  end
  if a:isOffscreen(600, 800) then
    return false
  end
  a.y = 805
  return a:isOffscreen(600, 800) == true
end)

h.test("GameModel: 소행성이 좌우 화면 경계에 닿으면 반사되어 화면 밖으로 나가지 않는다", function()
  local g = GameModel({ width = 600, height = 800, seed = 1 })
  g.enemies = {}
  local a = AsteroidModel(2, 100, { vx = -60, vy = 50, w = 34, h = 34 })
  g.asteroids[#g.asteroids + 1] = a
  g:update(0.1, {})
  return a.alive and a.x >= 0 and a.vx > 0
end)

h.test("GameModel: 소행성이 상단 가로 전체 범위에 걸쳐 랜덤 스폰된다", function()
  local g = GameModel({ width = 600, height = 800, seed = 7 })
  local minX, maxX = math.huge, -math.huge
  for _ = 1, 10 do
    g:_spawnAsteroid()
    local a = g.asteroids[#g.asteroids]
    if a.x < minX then minX = a.x end
    if a.x > maxX then maxX = a.x end
  end
  return (maxX - minX) > 200
end)

h.test("AsteroidModel: 피격(takeDamage) 시 HP 감소 및 0 이하 파괴", function()
  local a = AsteroidModel(200, 200, { hp = 3 })
  if a:takeDamage(1) ~= true or a.hp ~= 2 or not a.alive then
    return false
  end
  if a:takeDamage(2) ~= false or a.hp ~= 0 or a.alive then
    return false
  end
  return true
end)

h.test("GameModel: 플레이어 탄환-소행성 충돌 시 파괴, 점수 증가, 이벤트 발행", function()
  local g = GameModel({ width = 600, height = 800, seed = 1 })
  g.enemies = {}
  local a = AsteroidModel(250, 300, { hp = 1, score = 150, hasCapsule = false, vx = 0, vy = 0 })
  g.asteroids[#g.asteroids + 1] = a
  g.bullets[#g.bullets + 1] = {
    x = 255,
    y = 305,
    w = 4,
    h = 12,
    damage = 1,
    update = function() end,
    isOffscreen = function() return false end,
  }
  g:update(0.016, {})

  if a.alive or g.score ~= 150 or #g.bullets ~= 0 then
    return false
  end
  local events = g:drainEvents()
  local foundDestroyed = false
  for _, ev in ipairs(events) do
    if ev.type == "asteroid_destroyed" then
      foundDestroyed = true
    end
  end
  return foundDestroyed
end)

h.test("GameModel: 보너스 캡슐 소행성 파괴 시 기존 아이템 드롭", function()
  local g = GameModel({ width = 600, height = 800, seed = 2 })
  g.enemies = {}
  local a = AsteroidModel(250, 300, { hp = 1, score = 200, hasCapsule = true, vx = 0, vy = 0 })
  g.asteroids[#g.asteroids + 1] = a
  g.bullets[#g.bullets + 1] = {
    x = 255,
    y = 305,
    w = 4,
    h = 12,
    damage = 1,
    update = function() end,
    isOffscreen = function() return false end,
  }
  g:update(0.016, {})

  if a.alive or #g.items ~= 1 then
    return false
  end
  local item = g.items[1]
  return item.kind ~= nil and item.vy > 0
end)

h.test("GameModel: 적 탄환은 소행성을 통과하고, 플레이어 충돌 시 피해 처리", function()
  local g = GameModel({ width = 600, height = 800, seed = 3 })
  g.enemies = {}
  local startLives = g.lives
  local a = AsteroidModel(100, 100, { hp = 3, vx = 0, vy = 0 })
  g.asteroids[#g.asteroids + 1] = a
  g.enemyBullets[#g.enemyBullets + 1] = {
    x = 105,
    y = 105,
    w = 4,
    h = 12,
    update = function() end,
    isOffscreen = function() return false end,
  }
  g:update(0.016, {})
  -- 적 탄환은 소행성과 충돌하지 않아야 함
  if not a.alive or #g.enemyBullets ~= 1 or g.lives ~= startLives then
    return false
  end

  -- 플레이어와 직접 충돌 시 플레이어 피해 + 소행성 파괴
  local p = g.player
  local a2 = AsteroidModel(p.x, p.y, { hp = 3, vx = 0, vy = 0 })
  g.asteroids[#g.asteroids + 1] = a2
  g:update(0.016, {})
  return (not a2.alive) and (g.lives < startLives or not p.hasShield)
end)

h.test("GameModel: 보스전 중에도 소행성이 스폰된다", function()
  local g = GameModel({ width = 600, height = 800, seed = 4 })
  for _ = 1, 10 do
    if g.phase and g.phase.name == "boss" then
      break
    end
    g:debugClearPhase()
  end
  if not (g.phase and g.phase.name == "boss") then
    return false
  end
  g.asteroids = {}
  g.asteroidSpawnTimer = 0.05
  g:update(0.1, {})
  return #g.asteroids >= 1
end)

h.test("GameModel: EMP 폭탄 사용 시 일반 소행성과 보너스 캡슐 소행성 모두 제거된다", function()
  local g = GameModel({ width = 600, height = 800, seed = 5 })
  g.enemies = {}
  g.player.bombs = 1
  local a1 = AsteroidModel(150, 200, { hp = 3, hasCapsule = false, vx = 0, vy = 0 })
  local a2 = AsteroidModel(300, 200, { hp = 2, hasCapsule = true, vx = 0, vy = 0 })
  g.asteroids[#g.asteroids + 1] = a1
  g.asteroids[#g.asteroids + 1] = a2

  g:update(0.016, { bomb = true })
  return (not a1.alive) and (not a2.alive) and #g.asteroids == 0 and #g.items == 1
end)

h.test("AsteroidView: draw 정상 동작 및 Model 비변경", function()
  local gfx = h.fakeGfx()
  local asteroids = {
    AsteroidModel(100, 120, { hasCapsule = false }),
    AsteroidModel(200, 220, { hasCapsule = true }),
  }
  local before = h.snapshot(asteroids)
  AsteroidView.draw(gfx, asteroids)
  local after = h.snapshot(asteroids)
  if not h.same(before, after) then
    return false
  end
  return h.count(gfx, "polygon") >= 2
end)

h.finish()
