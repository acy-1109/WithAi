-- GameModel.lua
-- 겔러그의 "상태 + 규칙"을 조율한다. love 비의존, 결정적.
-- 5주차: 단계마다 다른 규칙(편대 재생성, 보스 등장·피격·승리)은 진행 단계 State(self.phase)에 맡긴다.
-- 여기에는 모든 단계에 공통인 규칙만 남는다.

local class = require("class")
local Rng = require("rng")
local PlayerModel = require("PlayerModel")
local ShipCatalog = require("ShipCatalog")
local EnemyModel = require("EnemyModel")
local BulletModel = require("BulletModel")
local ItemModel = require("ItemModel")
local AsteroidModel = require("AsteroidModel")
local homing = require("homing")
local FormationPhase = require("FormationPhase")
local WaveParser = require("WaveParser")

local GameModel = class()

-- 규칙 상수(설정). love 와 무관한 월드 수치.
local BULLET_SPEED = 520
local ENEMY_BULLET_SPEED = 240
local SPEED_UP_COOLDOWN_MUL = 0.85
local BASE_PLAYER_DAMAGE = 1
local TRIPLE_SHOT_DURATION = 6.0
local TRIPLE_SHOT_SPLIT_AFTER = 0.45
local TRIPLE_SHOT_SPLIT_SPREAD = 0.32
local ENEMY_FIRE_INTERVAL = 0.6
local FORMATION_SPEED = 40
local FORMATION_DESCEND = 16
local FORMATION_DESCEND_DURATION = 0.30
local ENTRY_DURATION = 0.55
local ENTRY_STAGGER = 0.03
local ENTRY_START_OFFSET = 20
local MISSILE_SPEED = 520
local MISSILE_TURN = 0.16
local MISSILE_COOLDOWN = 0.6
local MAX_MISSILES = 3
local MISSILE_RECHARGE_SCORE = 500
local ITEM_DROP_CHANCE = 0.08
local DROP_KINDS = { "life", "speed_up", "triple_shot", "shield", "bomb" }
local SHIELD_INVINCIBLE_DURATION = 1.5
local SHIELD_CLEAR_RADIUS = 120
local EMP_COOLDOWN = 0.3
local ASTEROID_SPAWN_INTERVAL = 5.5
local ASTEROID_MAX_COUNT = 3
local ASTEROID_CAPSULE_CHANCE = 0.35

-- AABB 겹침
local function overlaps(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

--- @param opts table  { width=number, height=number, seed=number, wavesText=string|nil }
function GameModel:init(opts)
  opts = opts or {}
  self.width = opts.width or 600
  self.height = opts.height or 800
  local ship = ShipCatalog.get(opts.shipId)
  self.ship = ship
  self.shipId = ship.id
  self.shipName = ship.name
  self.playerSpeed = ship.speed
  self.minFireCooldown = ship.minFireCooldown
  self.empDamage = ship.empDamage
  self.maxLives = opts.maxLives or ship.lives
  self.rng = Rng(opts.seed or 1)
  self.waves = opts.wavesText and WaveParser.parse(opts.wavesText) or nil
  self:reset()
end

function GameModel:reset()
  local ship = self.ship or ShipCatalog.get(nil)
  self.player = PlayerModel(self.width * 0.5 - 20, self.height - 60, {
    shipId = ship.id,
    hasShield = ship.hasShield,
    bombs = ship.bombs,
    maxBombs = ship.maxBombs,
  })
  self.bullets = {}
  self.enemyBullets = {}
  self.enemies = {}
  self.asteroids = {}
  self.asteroidSpawnTimer = ASTEROID_SPAWN_INTERVAL
  self.items = {}
  self.score = 0
  self.lives = self.maxLives
  self.state = "playing" -- 결과: "playing" | "gameover" | "won"
  self.formationDir = 1
  self.descendTotal = 0
  self.descendApplied = 0
  self.descendElapsed = 0
  self.enemyFireTimer = ENEMY_FIRE_INTERVAL
  self.missileCooldown = 0
  self.maxMissiles = MAX_MISSILES
  self.missiles = MAX_MISSILES
  self.nextMissileScore = MISSILE_RECHARGE_SCORE
  self.boss = nil -- BossPhase 가 채운다 (View 가 읽는다)
  self.events = {} -- 스텝마다 쌓이고, 소비자(View)가 drainEvents() 로 비운다
  self.wave = 0
  self.waveIndex = 0
  self.bossDefeatedCount = 0
  self.playerDamage = BASE_PLAYER_DAMAGE
  self.fireCooldown = ship.fireCooldown
  self.tripleShotTimer = 0
  self.bombCooldown = 0
  if not self._aiCtx then
    self._aiCtx = {
      rng = self.rng,
      player = self.player,
      width = self.width,
      height = self.height,
      spawnEnemyBullet = function(x, y, vx, vy, w, h, opts)
        self.enemyBullets[#self.enemyBullets + 1] =
          BulletModel(x, y, vx, vy, w or 4, h or 12, (opts and opts.kind) or "enemy", opts)
      end,
    }
  end
  self:spawnFormation()
  self.phase = nil
  self:changePhase(FormationPhase())
end

function GameModel:_spawnEnemy(kind, x, y)
  local e = EnemyModel.create(kind, x, y)
  if e.kind ~= "tank" then
    local scaledHp = 1 + (self.bossDefeatedCount or 0)
    e.hp = scaledHp
    e.maxHp = scaledHp
  end
  self.enemies[#self.enemies + 1] = e
  return e
end

--- 진행 단계를 바꾼다. 새 단계의 enter 가 곧바로 호출된다.
function GameModel:changePhase(phase)
  self.phase = phase
  phase:enter(self)
end

function GameModel:spawnFormation()
  self.wave = (self.wave or 0) + 1
  local startIdx = #self.enemies + 1
  if self.waves and #self.waves > 0 then
    local nWaves = #self.waves
    if self.wave == 1 or nWaves == 1 then
      self.waveIndex = 1
    elseif nWaves == 2 then
      self.waveIndex = 2
    else
      local candidates = {}
      for i = 2, nWaves do
        if i ~= self.waveIndex then
          candidates[#candidates + 1] = i
        end
      end
      self.waveIndex = candidates[self.rng:range(#candidates)]
    end
    local wave = self.waves[self.waveIndex]
    for i = 1, #wave.enemies do
      local spec = wave.enemies[i]
      self:_spawnEnemy(spec.kind, spec.x, spec.y)
    end
  else
    for row = 0, 3 do
      for col = 0, 7 do
        self:_spawnEnemy("grunt", 60 + col * 60, 60 + row * 50)
      end
    end
  end

  for idx = startIdx, #self.enemies do
    local e = self.enemies[idx]
    local delay = (idx - startIdx) * ENTRY_STAGGER
    e:startEntry(e.x, -e.h - ENTRY_START_OFFSET, e.x, e.y, ENTRY_DURATION, delay)
  end
end

function GameModel:_emit(evt)
  self.events[#self.events + 1] = evt
end

--- 쌓인 이벤트를 넘기고 비운다. 프레임당 1회(모든 고정 스텝이 끝난 뒤) 호출한다.
function GameModel:drainEvents()
  local out = self.events
  self.events = {}
  return out
end

--- 고정 스텝 1회. 모든 상태 변경은 여기서(그리고 여기서 부르는 단계 State 에서)만.
-- @param input table  { move = -1|0|1, fire = boolean, missile = boolean }
--
-- 이벤트 계약 (GameModel → View):
--   { type = "fire" }
--   { type = "missile_fired" }
--   { type = "score_changed", score = number, delta = number }
--   { type = "enemy_destroyed", x = number, y = number }
--   { type = "bullet_split", x = number, y = number, kind = string }
--   { type = "player_hit" }
--   { type = "game_over" }
--   { type = "formation_cleared" }
--   { type = "boss_appeared" }
--   { type = "boss_hit", x = number, y = number }
--   { type = "boss_destroyed", x = number, y = number }
--   { type = "asteroid_destroyed", x = number, y = number, hasCapsule = boolean }
-- 탄환 배열을 이동·분열(Sniper/트리플샷)·화면 밖 제거까지 일괄 갱신한다.
local function updateBulletList(list, dt, width, height, game)
  for i = #list, 1, -1 do
    local b = list[i]
    b:update(dt)
    if b.shouldSplit and b:shouldSplit() then
      game:_emit({ type = "bullet_split", x = b.x + b.w * 0.5, y = b.y + b.h * 0.5, kind = b.kind })
      local children = b:spawnSplitBullets()
      table.remove(list, i)
      for j = 1, #children do
        list[#list + 1] = children[j]
      end
    elseif b:isOffscreen(width, height) then
      table.remove(list, i)
    end
  end
end

function GameModel:_getAiCtx()
  local ctx = self._aiCtx
  ctx.rng = self.rng
  ctx.player = self.player
  ctx.width = self.width
  ctx.height = self.height
  return ctx
end

function GameModel:_updatePlayerCombat(dt, input)
  if self.tripleShotTimer > 0 then
    self.tripleShotTimer = math.max(0, self.tripleShotTimer - dt)
  end

  local move = input.move or 0
  local fire = input.fire or false

  self.player:move(dt, move, self.playerSpeed)
  self.player:clamp(0, self.width)
  self.player:tickCooldown(dt)
  self.player:tickInvincibility(dt)
  self.bombCooldown = math.max(0, self.bombCooldown - dt)
  if input.bomb and self.bombCooldown <= 0 and self.player:useBomb() then
    self:_detonateEmpBomb()
  end
  if fire and self.player:canFire() then
    local p = self.player
    local bulletOpts = { damage = self.playerDamage }
    if self.tripleShotTimer > 0 then
      bulletOpts.splitAfter = TRIPLE_SHOT_SPLIT_AFTER
      bulletOpts.splitSpread = TRIPLE_SHOT_SPLIT_SPREAD
    end
    self.bullets[#self.bullets + 1] =
      BulletModel(p.x + p.w * 0.5 - 2, p.y, 0, -BULLET_SPEED, 4, 12, "player", bulletOpts)
    self.player:resetCooldown(self.fireCooldown)
    self:_emit({ type = "fire" })
  end

  -- 유도 미사일 발사(별도 쿨다운 + 탄수 제한). 기존 BulletModel 을 kind="missile" 로 재사용한다.
  self.missileCooldown = self.missileCooldown - dt
  if input.missile and self.missileCooldown <= 0 and self.missiles > 0 then
    local p = self.player
    self.bullets[#self.bullets + 1] =
      BulletModel(p.x + p.w * 0.5 - 3, p.y, 0, -MISSILE_SPEED, 6, 14, "missile")
    self.missiles = self.missiles - 1
    self.missileCooldown = MISSILE_COOLDOWN
    self:_emit({ type = "fire" })
    self:_emit({ type = "missile_fired" })
  end
end

function GameModel:_updateEnemiesAI(dt)
  local aiCtx = self:_getAiCtx()
  for _, e in ipairs(self.enemies) do
    if e.alive then
      if e.entering then
        e:updateEntry(dt)
      else
        e:updateAI(dt, aiCtx)
      end
    end
  end
end

function GameModel:update(dt, input)
  if self.state ~= "playing" then
    return
  end

  self:_updatePlayerCombat(dt, input)
  self:_steerMissiles()

  -- 플레이어 총알 이동/분열/제거
  updateBulletList(self.bullets, dt, self.width, self.height, self)

  self:_updateFormation(dt)
  self:_updateEnemiesAI(dt)
  self:_updateEnemyFire(dt)
  self.phase:update(self, dt)

  -- 적 총알 이동/분열/제거
  updateBulletList(self.enemyBullets, dt, self.width, self.height, self)

  self:_updateAsteroids(dt)
  self:_resolveCollisions()
  self:_updateItems(dt)
  self.phase:resolveCollisions(self)
  self.phase:afterStep(self)
end

function GameModel:_updateFormation(dt)
  if self.descendTotal > 0 then
    self.descendElapsed = self.descendElapsed + dt
    local t = FORMATION_DESCEND_DURATION > 0 and (self.descendElapsed / FORMATION_DESCEND_DURATION) or 1
    local nextOffset
    if t >= 1 then
      nextOffset = self.descendTotal
    else
      local inv = 1 - t
      nextOffset = self.descendTotal * (1 - inv * inv * inv)
    end
    local dy = nextOffset - self.descendApplied
    self.descendApplied = nextOffset
    if dy ~= 0 then
      for _, e in ipairs(self.enemies) do
        if e:inFormation() then
          e.y = e.y + dy
        else
          e:shiftHome(0, dy)
        end
      end
    end
    if t >= 1 then
      self.descendTotal = 0
      self.descendApplied = 0
      self.descendElapsed = 0
    end
    return
  end

  local minx, maxx = math.huge, -math.huge
  for _, e in ipairs(self.enemies) do
    if e.alive and e:inFormation() then
      minx = math.min(minx, e.x)
      maxx = math.max(maxx, e.x + e.w)
    end
  end
  if minx == math.huge then
    return
  end
  local dx = self.formationDir * FORMATION_SPEED * dt
  local prevDir = self.formationDir
  if maxx + dx > self.width - 10 then
    self.formationDir = -1
  elseif minx + dx < 10 then
    self.formationDir = 1
  end
  if self.formationDir ~= prevDir then
    self.descendTotal = FORMATION_DESCEND
    self.descendApplied = 0
    self.descendElapsed = 0
    self:_updateFormation(dt)
  else
    local moveDx = self.formationDir * FORMATION_SPEED * dt
    for _, e in ipairs(self.enemies) do
      if e:inFormation() then
        e.x = e.x + moveDx
      else
        e:shiftHome(moveDx, 0)
      end
    end
  end
end

function GameModel:_updateEnemyFire(dt)
  self.enemyFireTimer = self.enemyFireTimer - dt
  if self.enemyFireTimer > 0 then
    return
  end

  local alive = {}
  for _, e in ipairs(self.enemies) do
    if e.alive and not e.entering and e.kind ~= "sniper" and e.kind ~= "weaver" then
      alive[#alive + 1] = e
    end
  end
  if #alive == 0 then
    self.enemyFireTimer = ENEMY_FIRE_INTERVAL
    return
  end
  local e = alive[self.rng:range(#alive)]
  self.enemyFireTimer = ENEMY_FIRE_INTERVAL * (e.fireCooldownMul or 1)
  local bulletSpeed = ENEMY_BULLET_SPEED * (e.bulletSpeedMul or 1)
  self.enemyBullets[#self.enemyBullets + 1] =
    BulletModel(e:centerX() - 2, e.y + e.h, 0, bulletSpeed, 4, 12, "enemy")
end

function GameModel:_damageEnemy(e, amount)
  local stillAlive = e:takeDamage(amount)
  if not stillAlive then
    self:addScore(e.score or 100)
    self:_emit({ type = "enemy_destroyed", x = e:centerX(), y = e:centerY() })
    self:_tryDropItem(e:centerX(), e:centerY())
  end
  return stillAlive
end

function GameModel:_damageAsteroid(a, amount)
  local stillAlive = a:takeDamage(amount)
  if not stillAlive then
    self:addScore(a.score or 150)
    self:_emit({
      type = "asteroid_destroyed",
      x = a:centerX(),
      y = a:centerY(),
      hasCapsule = a.hasCapsule,
    })
    if a.hasCapsule then
      local kind = DROP_KINDS[self.rng:range(#DROP_KINDS)]
      self:_spawnItem(kind, a:centerX(), a:centerY())
    end
  end
  return stillAlive
end

function GameModel:_spawnAsteroid()
  local hasCapsule = self.rng:nextFloat() < ASTEROID_CAPSULE_CHANCE
  local margin = 24
  local maxX = math.max(margin + 1, self.width - margin - 34)
  local x = margin + self.rng:nextFloat() * (maxX - margin)
  local vx = (self.rng:nextFloat() - 0.5) * 50
  local vy = 75 + self.rng:nextFloat() * 45
  local rotSpeed = (self.rng:nextFloat() - 0.5) * 3.0
  self.asteroids[#self.asteroids + 1] = AsteroidModel(x, -40, {
    vx = vx,
    vy = vy,
    rotSpeed = rotSpeed,
    hasCapsule = hasCapsule,
  })
end

function GameModel:_updateAsteroids(dt)
  self.asteroidSpawnTimer = self.asteroidSpawnTimer - dt
  if self.asteroidSpawnTimer <= 0 then
    self.asteroidSpawnTimer = ASTEROID_SPAWN_INTERVAL
    if #self.asteroids < ASTEROID_MAX_COUNT then
      self:_spawnAsteroid()
    end
  end

  for i = #self.asteroids, 1, -1 do
    local a = self.asteroids[i]
    a:update(dt)
    if a.x < 0 then
      a.x = 0
      a.vx = math.abs(a.vx)
    elseif a.x + a.w > self.width then
      a.x = self.width - a.w
      a.vx = -math.abs(a.vx)
    end
    if not a.alive or a:isOffscreen(self.width, self.height) then
      table.remove(self.asteroids, i)
    end
  end
end

function GameModel:_detonateEmpBomb()
  self.bombCooldown = EMP_COOLDOWN
  local cleared = #self.enemyBullets
  self.enemyBullets = {}

  for i = 1, #self.enemies do
    local e = self.enemies[i]
    if e.alive and not e.entering then
      self:_damageEnemy(e, self.empDamage)
    end
  end

  for i = #self.asteroids, 1, -1 do
    local a = self.asteroids[i]
    if a.alive then
      self:_damageAsteroid(a, self.empDamage)
      if not a.alive then
        table.remove(self.asteroids, i)
      end
    end
  end

  if self.boss and self.boss.alive and self.phase and self.phase.damageBoss then
    self.phase:damageBoss(self, self.empDamage)
  end

  local p = self.player
  self:_emit({
    type = "emp_detonated",
    x = p.x + p.w * 0.5,
    y = p.y + p.h * 0.5,
    clearedBullets = cleared,
  })
end

function GameModel:_clearBulletsAroundPlayer(radius)
  local p = self.player
  local px = p.x + p.w * 0.5
  local py = p.y + p.h * 0.5
  local r2 = radius * radius
  for i = #self.enemyBullets, 1, -1 do
    local b = self.enemyBullets[i]
    local bx = b.x + b.w * 0.5
    local by = b.y + b.h * 0.5
    local dx, dy = bx - px, by - py
    if dx * dx + dy * dy <= r2 then
      table.remove(self.enemyBullets, i)
    end
  end
end

function GameModel:_damagePlayer()
  if self.player:isInvincible() then
    return false
  end
  if self.player.hasShield then
    local p = self.player
    local cx = p.x + p.w * 0.5
    local cy = p.y + p.h * 0.5
    p:consumeShield(SHIELD_INVINCIBLE_DURATION)
    self:_clearBulletsAroundPlayer(SHIELD_CLEAR_RADIUS)
    self:_emit({
      type = "shield_broken",
      x = cx,
      y = cy,
      radius = SHIELD_CLEAR_RADIUS,
    })
    return true
  end
  self.lives = self.lives - 1
  self:_emit({ type = "player_hit" })
  if self.lives <= 0 then
    self.state = "gameover"
    self:_emit({ type = "game_over" })
  end
  return true
end

function GameModel:_resolvePlayerBulletCollisions()
  for bi = #self.bullets, 1, -1 do
    local b = self.bullets[bi]
    local hit = false
    for _, e in ipairs(self.enemies) do
      if e.alive and not e.entering and overlaps(b, e) then
        self:_damageEnemy(e, b.damage or 1)
        table.remove(self.bullets, bi)
        hit = true
        break
      end
    end
    if not hit then
      for _, a in ipairs(self.asteroids) do
        if a.alive and overlaps(b, a) then
          self:_damageAsteroid(a, b.damage or 1)
          table.remove(self.bullets, bi)
          break
        end
      end
    end
  end
end

function GameModel:_resolveAsteroidPlayerCollisions()
  for _, a in ipairs(self.asteroids) do
    if a.alive and overlaps(a, self.player) then
      a.alive = false
      self:_emit({
        type = "asteroid_destroyed",
        x = a:centerX(),
        y = a:centerY(),
        hasCapsule = false,
      })
      self:_damagePlayer()
      if self.lives <= 0 then
        break
      end
    end
  end
end

function GameModel:_resolveEnemyPlayerCollisions()
  local aiCtx = self:_getAiCtx()
  for _, e in ipairs(self.enemies) do
    if e.alive and e.aiState == "charge" and overlaps(e, self.player) then
      self:_damagePlayer()
      e:onPlayerCollision(aiCtx)
      if self.lives <= 0 then
        break
      end
    end
  end
end

function GameModel:_resolveEnemyBulletCollisions()
  for i = #self.enemyBullets, 1, -1 do
    local eb = self.enemyBullets[i]
    if eb and overlaps(eb, self.player) then
      table.remove(self.enemyBullets, i)
      self:_damagePlayer()
      if self.player:isInvincible() or self.lives <= 0 then
        break
      end
    end
  end
end

function GameModel:_resolveWeaverLaserCollisions()
  for _, e in ipairs(self.enemies) do
    if e.alive and e.kind == "weaver" and e.aiState == "laser" and not e.laserHit then
      local lw = e.laserWidth or 8
      local laserBox = {
        x = e:centerX() - lw * 0.5,
        y = e.y + e.h,
        w = lw,
        h = self.height - (e.y + e.h),
      }
      if overlaps(laserBox, self.player) then
        e.laserHit = true
        self:_damagePlayer()
      end
    end
  end
end

-- 모든 단계에 공통인 충돌. 단계 고유 충돌(보스)은 phase:resolveCollisions 가 맡는다.
function GameModel:_resolveCollisions()
  self:_resolvePlayerBulletCollisions()
  self:_resolveAsteroidPlayerCollisions()
  self:_resolveEnemyPlayerCollisions()
  self:_resolveEnemyBulletCollisions()
  self:_resolveWeaverLaserCollisions()
end

--- 점수를 더하고 500점 단위를 넘길 때마다 유도탄을 1발 충전한다(상한 maxMissiles).
function GameModel:addScore(points)
  local delta = points or 0
  self.score = self.score + delta
  while self.score >= self.nextMissileScore do
    if self.missiles < self.maxMissiles then
      self.missiles = self.missiles + 1
    end
    self.nextMissileScore = self.nextMissileScore + MISSILE_RECHARGE_SCORE
  end
  self:_emit({ type = "score_changed", score = self.score, delta = delta })
end

function GameModel:applySpeedUp()
  self.fireCooldown = math.max(self.minFireCooldown, self.fireCooldown * SPEED_UP_COOLDOWN_MUL)
end

function GameModel:activateTripleShot(duration)
  self.tripleShotTimer = duration or TRIPLE_SHOT_DURATION
end

function GameModel:_spawnItem(kind, cx, cy)
  local item = ItemModel.create(kind, cx, cy)
  self.items[#self.items + 1] = item
  self:_emit({ type = "item_spawned", kind = item.kind, x = cx, y = cy })
  return item
end

--- 보스 처치 시 처치 횟수를 증가시키고 attack_up 을 확정 드랍한다.
function GameModel:onBossDefeated(bx, by)
  self.bossDefeatedCount = (self.bossDefeatedCount or 0) + 1
  self:_spawnItem("attack_up", bx, by)
end

-- 적 처치 시 8% 확률로 일반 드랍 풀(life, speed_up, triple_shot)에서 균등 드랍한다.
function GameModel:_tryDropItem(cx, cy)
  if self.rng:nextFloat() < ITEM_DROP_CHANCE then
    local kind = DROP_KINDS[self.rng:range(#DROP_KINDS)]
    self:_spawnItem(kind, cx, cy)
  end
end

-- 아이템 수직 이동, 화면 밖 이탈 제거, 플레이어 획득 처리
function GameModel:_updateItems(dt)
  for i = #self.items, 1, -1 do
    local item = self.items[i]
    item:update(dt)
    if item:isOffscreen(self.width, self.height) then
      table.remove(self.items, i)
    elseif overlaps(item, self.player) and item:canCollect(self) then
      item:apply(self)
      self:_emit({
        type = "item_collected",
        kind = item.kind,
        x = item.x + item.w * 0.5,
        y = item.y + item.h * 0.5,
      })
      table.remove(self.items, i)
    end
  end
end

-- 살아있는 적·보스 중 가장 가까운 쪽으로 미사일을 꺾는다.
function GameModel:_steerMissiles()
  local targets
  for i = 1, #self.bullets do
    local b = self.bullets[i]
    if b.kind == "missile" then
      if not targets then
        targets = {}
        for _, e in ipairs(self.enemies) do
          if e.alive and not e.entering then
            targets[#targets + 1] = { x = e:centerX(), y = e:centerY() }
          end
        end
        if self.boss and self.boss.alive then
          targets[#targets + 1] = { x = self.boss:centerX(), y = self.boss:centerY() }
        end
      end
      local tx, ty = homing.nearest(targets, b.x, b.y)
      if tx then
        homing.steer(b, tx, ty, MISSILE_SPEED, MISSILE_TURN)
      end
    end
  end
end

--- 디버그용 치트: 현재 페이즈(편대전 또는 보스전)를 즉시 클리어하고 다음 단계로 넘긴다.
function GameModel:debugClearPhase()
  if self.state ~= "playing" then
    return
  end
  self.enemyBullets = {}
  if self.phase and self.phase.name == "boss" and self.boss and self.boss.alive then
    self.phase:damageBoss(self, self.boss.hp)
    return
  end
  for _, e in ipairs(self.enemies) do
    e.alive = false
  end
  if self.phase and self.phase.afterStep then
    self.phase:afterStep(self)
  end
end

return GameModel
