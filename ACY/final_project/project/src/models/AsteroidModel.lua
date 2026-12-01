-- AsteroidModel.lua
-- 파괴 가능한 소행성과 보너스 캡슐 보유 상태를 관리한다. love 비의존.

local class = require("class")

local AsteroidModel = class()

local DEFAULT_SIZE = 34
local CAPSULE_SIZE = 30
local DEFAULT_HP = 3
local CAPSULE_HP = 2
local DEFAULT_SCORE = 150
local CAPSULE_SCORE = 200
local DEFAULT_VY = 85

function AsteroidModel:init(x, y, opts)
  opts = opts or {}
  self.hasCapsule = opts.hasCapsule == true
  local defaultSize = self.hasCapsule and CAPSULE_SIZE or DEFAULT_SIZE
  self.x = x
  self.y = y
  self.w = opts.w or defaultSize
  self.h = opts.h or defaultSize
  self.vx = opts.vx or 0
  self.vy = opts.vy or DEFAULT_VY
  self.maxHp = opts.hp or (self.hasCapsule and CAPSULE_HP or DEFAULT_HP)
  self.hp = self.maxHp
  self.score = opts.score or (self.hasCapsule and CAPSULE_SCORE or DEFAULT_SCORE)
  self.rotation = opts.rotation or 0
  self.rotSpeed = opts.rotSpeed or 1.2
  self.alive = true
end

function AsteroidModel:update(dt)
  self.x = self.x + self.vx * dt
  self.y = self.y + self.vy * dt
  self.rotation = self.rotation + self.rotSpeed * dt
end

function AsteroidModel:takeDamage(amount)
  if not self.alive then
    return false
  end
  self.hp = math.max(0, self.hp - (amount or 1))
  if self.hp <= 0 then
    self.alive = false
  end
  return self.alive
end

function AsteroidModel:centerX()
  return self.x + self.w * 0.5
end

function AsteroidModel:centerY()
  return self.y + self.h * 0.5
end

function AsteroidModel:isOffscreen(width, height)
  return self.x + self.w < -40 or self.x > width + 40 or self.y + self.h < -80 or self.y > height
end

return AsteroidModel
