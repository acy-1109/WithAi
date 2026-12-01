# 게임시스템설계(2A) 기말과제 보고서

- **학번 / 이름**: 2025391016 / 안찬영
- **출발 코드**: 선택 B (`lua_tuto/mvc/week05/examples/galaga_states`)

## 1. 출처 표
| 파일 / 기능 | 출처 (직접 / AI / 수업 코드 / 공개 예제) | 수정 정도 |
|---|---|---|
| `project/src/` 기본 골격 (`main.lua`, `SceneStack.lua`, `class.lua`) | 수업 코드 (`week05/examples/galaga_states`) | 출발 코드 (기반 확장) |
| `GameModel.lua`, `FormationPhase.lua`, `BossPhase.lua`, `InputController.lua` | 수업 코드 기반 + AI 협업 | 대폭 확장·리팩토링 (전투·충돌·AI 컨텍스트 분리, EMP, 아이템, 소행성) |
| `EnemyModel.lua`, `BossModel.lua`, `WaveParser.lua`, `waves.txt` | AI 협업 + 직접 설계·검증 | 신규/확장 (`Sprinter`/`Sniper`/`Weaver`, 4티어 보스, 12웨이브) |
| `ShipCatalog.lua`, `PlayerModel.lua`, `ItemModel.lua`, `AsteroidModel.lua` | AI 협업 + 직접 밸런스 결정 | 신규/확장 (3종 기체, 실드/EMP/성장 아이템, 소행성·캡슐) |
| `AchievementModel.lua`, `HighScoreModel.lua` | AI 협업 + 직접 검증 | 신규 구현 (업적 15종 Observer, 하이스코어 직렬화) |
| `AudioView.lua`, `AudioRecipes.lua`, `EffectsView.lua`, `SpaceBackgroundView.lua` | AI 협업 + 직접 청음·색상 조정 | 신규 구현 (프로시저럴 SFX/BGM, 충격파·네온 배경) |
| `tests/layer_check.lua` 및 `tests/*test*.lua` (34개) | 수업 도구 + AI 협업 | 계층 검사 + 34개 헤드리스 테스트 구축 |

## 2. Lua 문법 매핑표 (8행 이상)
| Lua 문법 요소 | 위치 (`파일:줄`) | 왜 이 문법을 썼나 (대안과 비교) |
|---|---|---|
| 메타테이블 `__index` / `__call` 기반 클래스 상속 | `project/src/models/class.lua:4-23` | `cls.__index = cls`와 `mt.__index = base`, `mt.__call`을 연결해 `Class(args)` 형태의 간결한 생성자와 단일 상속을 구현함. 매 인스턴스마다 메서드를 복사하는 대안 대비 메모리 절약. |
| 메타테이블 체인 순회 `isA` 타입 판별 | `project/src/models/EnemyModel.lua:53-63` | `getmetatable(self)`를 따라 올라가며 `targetClass`와 비교함. 문자열 `kind` 비교만 쓰는 대안보다 하위 클래스 다형성 검사가 안전함. |
| 테이블 기반 팩토리 디스패치 (`KIND_MAP`) | `project/src/models/EnemyModel.lua:490-505` | `if/elseif` 분기문 대신 `{ grunt = GruntEnemy, ... }` 해시 테이블 조회를 사용해 O(1) 생성과 신규 적 확장을 단순화함. |
| 순수 데이터 테이블 분리 (`RECIPES`, `BGM_TRACKS`) | `project/src/views/AudioRecipes.lua:8-231` | 오디오 파형·주파수·볼륨(`0.11~0.14`) 레시피를 로직(`AudioView`)과 분리된 선언적 테이블로 두어 밸런스 조정과 유지보수를 용이하게 함. |
| 인덱스 기반 줄 단위 문자열 파싱 루프 | `project/src/models/WaveParser.lua:70-83` | `string.gmatch`로 줄을 자르는 대안은 빈 줄이나 끝 줄 번호 추적에 취약하므로 `text:find("\n", pos, true)`로 `lineNo`를 1씩 증가시키며 정확히 오류 줄을 보고함. |
| 클로저(Closure)를 통한 콜백 캡처 | `project/src/models/GameModel.lua:107-118` | `_aiCtx.spawnEnemyBullet` 클로저가 `self.enemyBullets`를 캡처해 적/보스 AI가 `GameModel` 내부 배열 구조를 몰라도 탄환을 생성하게 함. |
| 가변 인자(`...`) 메서드 위임 | `project/src/scenes/SceneStack.lua:75-80` | `forwardTop(self, method, ...)`로 `update(dt)`, `keypressed(key)`, `mousemoved(x, y, dx, dy)` 등 인자 수가 다른 이벤트를 단일 헬퍼로 최상위 씬에 전달해 중복을 제거함. |
| 문자열 패턴 매칭(`string.match`) 기반 방어적 역직렬화 | `project/src/models/HighScoreModel.lua:36-46` | 외부 JSON 파서 의존 없이 `^%s*highscore%s*=%s*(%d+)%s*$` 패턴과 `tonumber` 검증으로 깨진 입력을 안전하게 걸러냄. |
| 경량 이벤트 큐(`events` 배열 + `drainEvents`) | `project/src/models/GameModel.lua:99, 184-190` | Model이 View(`AudioView`, `EffectsView`)를 직접 참조하지 않고 프레임당 발생한 이벤트를 테이블에 적재 후 소비자가 비우도록 해 MVC 경계를 유지함. |

## 3. 설명 문항 (각 3~6줄, 내 코드 줄 번호 인용)

1. **적 클래스(`SprinterEnemy`)에서 `enemy:updateAI(dt, ctx)` 호출 시 `__index` 탐색 경로**
   - `SprinterEnemy` 인스턴스 `e`는 `class.lua:10`의 `setmetatable({}, SprinterEnemy)`로 생성됩니다.
   - `e:updateAI(dt, ctx)` 호출 시 먼저 인스턴스 테이블 `e`에서 `updateAI`를 찾고, 없으므로 `e`의 메타테이블인 `SprinterEnemy.__index`(= `SprinterEnemy`, `class.lua:6`)를 탐색합니다.
   - `SprinterEnemy`(`EnemyModel.lua:283-315`)에도 `updateAI`가 정의되어 있지 않으므로, `SprinterEnemy`의 메타테이블 `mt.__index`(= `EnemyModel`, `class.lua:18-20`)로 올라가 `EnemyModel:updateAI`(`EnemyModel.lua:147-152`)를 찾아 실행합니다.
   - `EnemyModel:updateAI` 내부에서는 `self.stateObj.update(self, dt, ctx)`를 호출해 현재 상태 객체(`WaitState`/`ChargeState`/`ReturnState`)의 로직으로 위임합니다.

2. **웨이브 파서의 오류 검출 방식과 `gmatch` 단독 사용 시의 한계**
   - `WaveParser.parse`(`WaveParser.lua:59-95`)는 `text:find("\n", pos, true)`로 한 줄씩 잘라내며 `lineNo`를 증가시키고 `parseLine(raw, lineNo, waves, current)`(`WaveParser.lua:15-56`)로 각 줄을 검증합니다.
   - 만약 `text:gmatch("enemy%s+(%S+)%s+(%d+)%s+(%d+)")`처럼 패턴에 맞는 줄만 추출했다면, 오타가 난 명령, `wave` 선언 전에 나온 `enemy`, 음수·문자열 좌표, 알 수 없는 키워드 줄을 오류 없이 조용히 무시하게 됩니다.
   - 본 파서는 `wave` 선행 여부(`36-38줄`), 토큰 개수(`40-41줄`), 숫자 변환(`47-50줄`), 빈 웨이브(`88-92줄`)를 모두 `error("line %d: ...")`로 즉시 중단시키며, 이는 `tests/r2_wave_parser_test.lua`에서 잘못된 입력 케이스별로 검증합니다.

3. **깨진 하이스코어 문자열 입력 시 오류 방지 및 기본값 복구 흐름**
   - 문항에서는 `pcall` 사용을 예로 들었으나, 실제 `HighScoreModel.deserialize`(`HighScoreModel.lua:36-46`)는 `pcall`을 호출하기 전에 입력 자체를 단계적으로 방어해 런타임 오류가 발생하지 않도록 설계했습니다.
   - 먼저 `type(str) ~= "string"`(`37-39줄`)이면 즉시 `HighScoreModel(0)`을 반환해 `nil`이나 숫자 입력에 의한 메서드 호출 오류를 막습니다.
   - 다음으로 `str:match("^%s*highscore%s*=%s*(%d+)%s*$")`(`40줄`)로 형식을 검증해 음수·문자열·임의 텍스트를 차단하고, `tonumber(digits)`가 `nil`이거나 `0` 미만이면(`41-44줄`) `HighScoreModel(0)`으로 안전하게 복구합니다. (검증: `tests/r6_highscore_test.lua`)

## 4. 알려진 문제와 한계
- **BGM/SFX 실게임 체감 밸런스**: 프로시저럴 BGM 볼륨을 SFX 가독성을 위해 `0.11~0.14` 대역으로 조정하고 스모크 구동을 마쳤으나, 보스전 다중 탄막·EMP 연속 발동 상황에서의 실게임 청음 미세조정은 추가 확인이 필요합니다.
- **웨이브 데이터 상한**: `waves.txt`는 1~12웨이브를 정의하며, 그 이후 웨이브는 `GameModel.lua:157`에서 기존 웨이브를 무작위 선택해 순환합니다.
- **저장 데이터 보안**: `HighScoreModel`은 평문 키-값(`highscore=<n>`) 형식을 사용하므로 파일 변조 방지(체크섬/암호화)는 포함되어 있지 않습니다.

---

## 5. AI 협업 전략 및 검증 요약 (게임최적화기법 2A 관점)

### 5-1. 에이전트 환경 설계
- **프로젝트 규칙(`.agents/rules/`)**: `project-core.md`, `lua-expert.md`, `lua-love2d.md`를 통해 전역 변수 금지, `update`/`draw` 책임 분리, Lua 5.1/LuaJIT 호환성, 변경 파일·검증 명령 보고를 상시 강제했습니다.
- **전용 스킬·에이전트 활용**: 세션 시작/종료를 `start-session`/`end-session`으로 표준화하고, 구현 전 `planner`로 수정 범위를 먼저 확정하며, `test-runner`·`lua-reviewer`·`headless-test-writer`로 검증을 분리했습니다.
- **자동 가드레일(`tests/layer_check.lua`)**: `src/models/`가 `love.*`를 참조하면 즉시 실패하는 정적 검사기를 두어 AI가 뷰/오디오 의존성을 모델에 섞는 실수를 원천 차단했습니다.

### 5-2. 효과적이었던 프롬프트 및 지시 전략
- **역할·파일 범위 선확정**: 최종 리팩토링 세션(`worklogs/020_2026-12-01_session.md`)에서는 수정 허용 파일과 읽기 전용 파일을 먼저 합의해 의도하지 않은 범위 확장을 줄였습니다. 다만 초반 세션부터 매번 이 방식이 일관되게 적용된 것은 아니며, 세션마다 프롬프트와 로그를 통해 실제 수정 범위를 확인해야 합니다.
- **결정 사항의 선질문(`grill-me`)**: EMP 피해 통일(`self.empDamage` 5 또는 8), BGM 볼륨 대역(`0.11~0.14`), `AudioRecipes.lua` 분리 등 트레이드오프가 있는 설계를 구현 전에 질문으로 확정해 재작업을 줄였습니다.
- **헤드리스 테스트 선행**: LÖVE 창을 띄우기 전에 `luajit`/`lua` CLI로 모델·파서·뷰 목(Mock) 테스트를 먼저 통과시켜 검증 속도를 높였습니다.

### 5-3. 시행착오 및 개선 포인트
- **오디오 데이터와 로직 혼재 → 분리**: 초기 `AudioView.lua`에 사운드 레시피와 재생 로직이 함께 커졌으나, 최종 리팩토링에서 순수 데이터 테이블을 `AudioRecipes.lua`로 분리해 가독성과 테스트성을 확보했습니다 (`worklogs/020_2026-12-01_session.md`).
- **신규 기믹(소행성)과 기존 무기(EMP) 규칙 누락**: 소행성 추가 직후 EMP 폭탄이 소행성에 피해를 주지 않는 불일치가 있었으나, `GameModel:_detonateEmpBomb`에서 기체별 `self.empDamage`를 소행성에도 일괄 적용하도록 통일하고 `emp_asteroid_test.lua`로 회귀를 막았습니다.
- **향후 개선점**: 코드 변경과 동시에 문서(`README.md`, `docs/`) 동기화 체크를 세션 종료 루틴에 포함하면 마감 직전 문서 불일치를 크게 줄일 수 있습니다.
