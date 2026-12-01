-- test_audio_bgm.lua
-- AudioView 칩튠 BGM 생성, 루프 재생, 짧은 페이드 인/아웃 전환 및 보스전 연동 테스트.

package.path = ((arg[0] or ""):match("(.*/)") or "./") .. "?.lua;" .. package.path
local h = require("helper")
local app = arg[1] or "src"
h.setup(app)

local AudioView = require("AudioView")

local function makeFakeAudio()
  local soundDataCount = 0
  local sourceCount = 0
  local sources = {}

  local sound = {
    newSoundData = function(samples, rate, bits, ch)
      soundDataCount = soundDataCount + 1
      return {
        samples = samples,
        rate = rate,
        bits = bits,
        ch = ch,
        setSample = function() end,
      }
    end,
  }

  local function makeSource(data, mode)
    sourceCount = sourceCount + 1
    local src = {
      id = sourceCount,
      data = data,
      mode = mode,
      volume = 1,
      looping = false,
      playing = false,
      playCount = 0,
      stopCount = 0,
      setVolume = function(self, v)
        self.volume = v
      end,
      setLooping = function(self, loop)
        self.looping = loop
      end,
      play = function(self)
        self.playing = true
        self.playCount = self.playCount + 1
      end,
      stop = function(self)
        self.playing = false
        self.stopCount = self.stopCount + 1
      end,
      clone = function(self)
        return makeSource(self.data, self.mode)
      end,
    }
    sources[#sources + 1] = src
    return src
  end

  local audio = {
    newSource = function(data, mode)
      return makeSource(data, mode)
    end,
  }

  return {
    audio = audio,
    sound = sound,
    sources = sources,
    getCounts = function()
      return soundDataCount, sourceCount
    end,
  }
end

h.test("AudioView BGM: 헤드리스(audio/sound nil) 모드에서 BGM API 가 안전하게 no-op 동작한다", function()
  local av = AudioView()
  local ok1 = av:playBgm("stage")
  av:stopBgm()
  av:update(0.1, { enemies = {}, boss = { alive = true } })
  return ok1 == false and av:getCurrentBgm() == nil
end)

h.test("AudioView BGM: playBgm 호출 시 루프 설정과 페이드 인이 동작하고 동일 트랙은 재시작하지 않는다", function()
  local fake = makeFakeAudio()
  local av = AudioView({ audio = fake.audio, sound = fake.sound })

  local started = av:playBgm("stage")
  local src = av.bgmSources and av.bgmSources.stage
  local firstPlayCount = src and src.playCount or 0

  -- 동일 트랙 재호출 시 재시작하지 않아야 함
  local repeated = av:playBgm("stage")

  -- 페이드 인 진행
  for _ = 1, 10 do
    av:update(0.1, nil)
  end

  return started == true
    and repeated == false
    and src ~= nil
    and src.looping == true
    and src.playing == true
    and src.playCount == firstPlayCount
    and src.volume > 0
end)

h.test("AudioView BGM: 보스전 진입/종료 시 짧은 페이드 아웃 후 다음 트랙으로 전환된다", function()
  local fake = makeFakeAudio()
  local av = AudioView({ audio = fake.audio, sound = fake.sound })

  av:playBgm("stage")
  for _ = 1, 10 do
    av:update(0.1, { enemies = {}, boss = nil })
  end

  local stageSrc = av.bgmSources.stage
  local bossSrc = av.bgmSources.boss

  -- 보스 등장 감지 -> stage 페이드 아웃 시작
  av:update(0.05, { enemies = {}, boss = { alive = true, aiState = "idle" } })
  local fadingOut = (av.bgmFade and av.bgmFade.state == "out")

  -- 페이드 아웃 완료 및 boss 페이드 인 진행
  for _ = 1, 15 do
    av:update(0.05, { enemies = {}, boss = { alive = true, aiState = "idle" } })
  end

  local switchedToBoss = (av:getCurrentBgm() == "boss")
    and stageSrc.playing == false
    and bossSrc.playing == true
    and bossSrc.volume > 0

  -- 보스 처치 -> stage 복귀
  for _ = 1, 20 do
    av:update(0.05, { enemies = {}, boss = { alive = false } })
  end

  local returnedToStage = (av:getCurrentBgm() == "stage")
    and bossSrc.playing == false
    and stageSrc.playing == true

  return fadingOut and switchedToBoss and returnedToStage
end)

h.test("AudioView BGM: BGM 최대 볼륨이 주요 전투 SFX(fire)보다 낮아 SFX 가독성을 해치지 않는다", function()
  local fake = makeFakeAudio()
  local av = AudioView({ audio = fake.audio, sound = fake.sound })

  local maxBgmVol = 0
  for _, trackName in ipairs({ "title", "stage", "boss" }) do
    av:playBgm(trackName)
    for _ = 1, 15 do
      av:update(0.1, trackName == "boss" and { enemies = {}, boss = { alive = true } } or { enemies = {}, boss = nil })
    end
    local src = av.bgmSources[trackName]
    if src and src.volume > maxBgmVol then
      maxBgmVol = src.volume
    end
    av:stopBgm()
  end

  av:play("fire")
  local fireVol = 0
  for _, s in ipairs(fake.sources) do
    if s.playing and s.volume > fireVol and s ~= av.bgmSources.title and s ~= av.bgmSources.stage and s ~= av.bgmSources.boss then
      fireVol = s.volume
    end
  end

  return maxBgmVol > 0 and maxBgmVol <= 0.15 and fireVol > maxBgmVol
end)
