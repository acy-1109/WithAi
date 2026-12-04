# 게임인공지능(3A) 기말과제 보고서

- **학번 / 이름**: 2025391016 / 안찬영
- **출발 코드**: 선택 B (`lua_tuto/mvc/week05/examples/galaga_states`)

## 1. 출처 표
| 파일 / 기능 | 출처 (직접 / AI / 수업 코드 / 공개 예제) | 수정 정도 |
|---|---|---|
| `project/src/` 기본 골격 (`main.lua`, `SceneStack.lua`, `class.lua`) | 수업 코드 (`week05/examples/galaga_states`) | 출발 코드 (기반 확장) |
| `DifficultyScene.lua`, `ShipCatalog.lua` (R1 기체 선택 씬) | AI 협업 + 직접 설계 | 신규 구현 (난이도/기체 선택 3종) |
| `WaveParser.lua`, `waves.txt` (R2 데이터 기반 웨이브) | AI 협업 + 직접 검증 | 신규 구현 (1~12웨이브 + 엄격 파서) |
| `EnemyModel.lua`, `EnemyView.lua` (R3/R4/R7 적 팩토리 & AI) | AI 협업 + 직접 밸런스 조정 | 대폭 확장 (`grunt`/`tank`/`sprinter`/`sniper`/`weaver`) |
| `BossModel.lua`, `BossPhase.lua`, `BossView.lua` | 수업 코드 기반 + AI 협업 | 대폭 확장 (5상태 FSM, 4티어 레이저/호위/서브 포탑) |
| `AchievementModel.lua`, `HighScoreModel.lua` (R5/R6) | AI 협업 + 직접 검증 | 신규 구현 (업적 15종 Observer, 하이스코어) |
| `GameModel.lua`, `ItemModel.lua`, `AsteroidModel.lua`, `AudioView.lua`/`AudioRecipes.lua` | AI 협업 + 직접 규칙 결정 | 리팩토링·전투/EMP/소행성/BGM 완성 |

## 2. 적 AI 상태 설계 (3점)

### 상태 전이표
| 대상 | 현재 상태 | 전이 조건 | 다음 상태 | 구현 위치 (`파일:줄`) |
|---|---|---|---|---|
| `SprinterEnemy` | `wait` (`WaitState`) | 편대 진입 완료 후 `attackTimer <= 0` | `charge` (`ChargeState`) | `EnemyModel.lua:218-226` |
| `SprinterEnemy` | `charge` (`ChargeState`) | 화면 하단 이탈(`y > height + 10`) 또는 플레이어 충돌 | `return` (`ReturnState`) | `EnemyModel.lua:249-257, 310-313` |
| `SprinterEnemy` | `return` (`ReturnState`) | 홈 좌표(`homeX, homeY`) 반경 내 복귀 | `wait` (`WaitState`) | `EnemyModel.lua:267-276` |
| `SniperEnemy` | `wait` (`SniperWaitState`) | 편대 진입 완료 후 `aimTimer <= 0` | `aim` (`SniperAimState`) | `EnemyModel.lua:336-343` |
| `SniperEnemy` | `aim` (`SniperAimState`) | 조준 고정 시간(`aimDuration`) 만료 | `fire` (`SniperFireState`) | `EnemyModel.lua:351-358` |
| `SniperEnemy` | `fire` (`SniperFireState`) | 조준 탄환 1발 발사 완료 즉시 | `wait` (`SniperWaitState`) | `EnemyModel.lua:386-390` |
| `WeaverEnemy` | `wait` (`WeaverWaitState`) | 편대 진입 완료 후 `laserTimer <= 0` | `charge` (`WeaverChargeState`) | `EnemyModel.lua:434-439` |
| `WeaverEnemy` | `charge` (`WeaverChargeState`) | 수직 레이저 차징 시간 만료 | `laser` (`WeaverLaserState`) | `EnemyModel.lua:446-451` |
| `WeaverEnemy` | `laser` (`WeaverLaserState`) | 레이저 지속 시간 만료 | `wait` (`WeaverWaitState`) | `EnemyModel.lua:459-463` |
| `BossModel` | `patrol` → `aimed` → `spiral` | 각 상태 `stateTimer <= 0` (tier 2+는 `spiral` 후 `laser_charge` → `laser` 경유) | 다음 보스 패턴 상태 | `BossModel.lua:62-169` |

### 적 종류별로 다른 점
- **`grunt`**: 기본 편대 적. 개별 AI 상태 없이 `FormationPhase`의 좌우 이동·하강 및 랜덤 기본 사격만 수행.
- **`tank`**: 높은 HP와 2단 사격을 수행하는 중장갑 편대 적.
- **`sprinter`**: 편대에서 이탈해 플레이어 방향으로 급강하 돌진(`charge`) 후 상단에서 홈 위치로 복귀(`return`)하는 근접 교란형.
- **`sniper`**: 이동하지 않고 플레이어 중심 좌표를 조준선으로 고정(`aim`)한 뒤 고속 탄환을 발사(`fire`)하는 원거리 저격형.
- **`weaver`**: 편대 내에서 수직 예고선 차징(`charge`) 후 폭이 있는 지속 레이저(`laser`)를 방사해 이동 공간을 제한하는 지역 장악형.

### 결정성 (`rng` 주입 및 테스트 이름)
- `GameModel:init`(`GameModel.lua:67`)은 `Rng(opts.seed or 1)`을 생성해 저장하고, `GameModel:_getAiCtx()`(`GameModel.lua:224-226`)가 이 `self.rng`를 모든 적 AI(`updateAI(dt, ctx)`)에 주입합니다. 전역 `math.random`을 직접 쓰지 않으므로 동일 시드에서 적의 행동·아이템 드랍·소행성 궤적이 100% 재현됩니다.
- 검증 테스트: `tests/r4_enemy_ai_test.lua` (Sprinter/Sniper 상태 전이·결정성), `tests/r7_weaver_enemy_test.lua` (Weaver 레이저 차징/발사 상태 전이), `tests/boss_fsm_test.lua` · `tests/boss_laser_test.lua` (보스 FSM 결정성).

## 3. 패턴 적용표 (4점, 4행 이상)
| 패턴 | 이 패턴이 없었다면 생기는 증상 | 참여 객체 (`파일:줄`) | 대안 패턴과 고르지 않은 이유 |
|---|---|---|---|
| **State (SceneStack)** | 타이틀·기체선택·플레이·일시정지·결과 분기가 `main.lua` 거대 `if/elseif`로 엉켜 씬 추가/보존이 어려움 | `SceneStack.lua:26-73`, `TitleScene.lua`, `DifficultyScene.lua:27-29`, `PlayScene.lua`, `PauseScene.lua:18-20`, `ResultScene.lua` | 단일 enum 상태 머신: 일시정지 시 아래 `PlayScene` 상태를 보존(`push`/`pop`)하기 위해 직접 변수 백업이 필요해져 스택 기반 State를 선택함. |
| **State (적/보스 AI)** | `EnemyModel:update` 내부에 적 종류 × 상태별 조건문이 중첩되어 상태 전이 버그와 변수 오염이 빈번함 | `EnemyModel.lua:136-152, 202-464`, `BossModel.lua:38-170, 227-231` | 행동 트리(Behavior Tree): 3~5단계 단순 전이 위주의 아케이드 슈팅에는 노드/블랙보드 보일러플레이트가 과해 경량 테이블 FSM을 선택함. |
| **Factory Method** | `FormationPhase`/`GameModel`/`ItemDrop`마다 `if kind == ...` 생성 분기가 중복되어 새 적/아이템 추가 시 여러 파일을 고쳐야 함 | `EnemyModel.lua:490-505` (`EnemyModel.create`), `ItemModel.lua:76-115` (`ItemModel.registerType`/`create`) | 추상 팩토리(Abstract Factory): 제품군 전체를 교체할 필요가 없고 단일 종(`kind`) 생성만 필요하므로 테이블 레지스트리 팩토리로 충분함. |
| **Observer (이벤트 큐)** | `GameModel`이 `AchievementModel`과 `AudioView`를 직접 `require`·호출해 MVC 계층 경계와 헤드리스 테스트가 깨짐 | `GameModel.lua:99, 184-190` (`drainEvents`), `AchievementModel.lua:183` (`onEvent`), `AudioView.lua` | 직접 콜백 리스트 등록: 콜백 등록/해제 순서 의존성과 순환 참조 위험을 피하기 위해 프레임 단위 단방향 이벤트 큐(`drainEvents`)를 선택함. |

## 4. 설명 문항 (각 3~6줄, 내 코드 줄 번호 인용)

1. **일시정지가 `switch`가 아닌 `push`인 이유와 R1(`DifficultyScene`)의 전환 방식**
   - `PauseScene`(`PauseScene.lua:18`)은 `PlayScene`을 스택 아래에 멈춘 채(`SceneStack:push`, `SceneStack.lua:26-36`) 위에 얹히고, 재개 시 `pop()`(`SceneStack.lua:39-49`)만으로 진행 중이던 웨이브·점수·탄환 상태를 손실 없이 복원하기 위해 `push`를 사용합니다.
   - 반면 R1에서 추가한 `DifficultyScene`(`DifficultyScene.lua:3, 27-29`)은 `TitleScene`에서 `switch`로 진입하고, 기체 선택 완료 시 `PlayScene`으로 `switch`(`27줄`), 취소(`Esc`) 시 `TitleScene`으로 `switch`(`29줄`)합니다.
   - 기체 선택 화면은 이전 씬(`TitleScene`)의 실행 상태를 스택에 보존할 필요가 없는 선형 메뉴 흐름이므로 `switch`(`SceneStack.lua:52-62`)로 교체하는 것이 스택 누적 없이 깔끔합니다.

2. **씬 상태와 적 AI 상태가 섞이지 않도록 나눈 구조**
   - 씬 상태는 `src/scenes/SceneStack.lua`가 화면 흐름(`Title` → `Difficulty` → `Play` ↔ `Pause` → `Result`)만 관리하며, 게임 로직이나 적 내부 상태를 직접 알지 못합니다.
   - 적 AI 상태는 `src/models/EnemyModel.lua:136-152` (`changeAIState`, `updateAI`)와 `BossModel.lua:227-231` (`changeState`)가 `models/` 계층 내부에서 `dt`와 `_aiCtx`만 받아 순수 수치 시뮬레이션으로 처리합니다.
   - `PlayScene`은 `GameModel:update(dt)`를 호출할 뿐 적의 `wait`/`charge`/`laser` 상태를 분기하지 않고, 일시정지 중에는 `PlayScene:update` 자체가 호출되지 않아 두 층의 상태가 완전히 격리됩니다.

3. **R7에서 새 적 1종(`WeaverEnemy`) 추가 시 변경 파일과 Factory·MVC의 격리 효과**
   - R7 커밋(`a2ae021`)에서 실제로 바뀐 파일은 `EnemyModel.lua`, `EnemyView.lua`, `waves.txt`, `tests/r7_weaver_enemy_test.lua` 총 4개뿐입니다.
   - `EnemyModel.create` 팩토리(`EnemyModel.lua:490-505`)가 없었더라면 `GameModel:_spawnEnemy`(`GameModel.lua:124`)와 `FormationPhase` 생성 로직까지 수정해야 했습니다.
   - MVC 경계가 없었더라면 씬(`PlayScene`), 충돌/웨이브 파서(`WaveParser`), 사운드/이펙트 코드까지 `weaver` 분기가 번졌겠지만, 팩토리와 이벤트 큐 덕분에 View 1줄 추가 외에는 모델과 데이터·테스트만으로 완결되었습니다.

## 5. 번짐 실측 (R7)

커밋 `a2ae021` (*R7 새 적 종류 WeaverEnemy 추가*) 기준 `git show --stat a2ae021` 실측 결과:

| 계층 | 변경 파일 | 추가 / 삭제 줄 수 | 비고 |
|---|---|---|---|
| **Model** | `project/src/models/EnemyModel.lua` | `+24 / -0` | `WeaverEnemy` 클래스 및 `KIND_MAP` 등록 |
| **View** | `project/src/views/EnemyView.lua` | `+1 / -0` | `weaver` 색상/외형 매핑 1줄 추가 |
| **Controller / Scene** | *(변경 없음)* | `0 / 0` | `PlayScene`, `InputController`, `GameModel` 무수정 |
| **Data** | `project/src/waves.txt` | `+4 / -2` | 웨이브 데이터에 `weaver` 배치 추가 |
| **Test** | `project/tests/r7_weaver_enemy_test.lua` | `+49 / -0` | 신규 AI 단위 테스트 |
| **합계** | **4개 파일** | **`+76 / -2`** | — |

### 계층별 변경 덩어리(hunk) 실측
- 기준 태그: `before-r7` = 커밋 `5ca8947`
- 신규 적 커밋: `a2ae021`
- 측정 명령: `git diff -U0 before-r7 a2ae021 -- ACY/final_project/project/src/<계층>`

| 계층 | hunk 수 | 해석 |
|---|---:|---|
| `models/` | 3 | `WeaverEnemy` 모델 및 팩토리 등록에 집중 |
| `views/` | 1 | `weaver` 표시만 추가 |
| `controllers/` | 0 | 입력 책임은 기존 인터페이스를 재사용 |
| `scenes/` | 0 | 씬 전환 흐름 변경 없이 기존 씬을 유지 |

- **해석**: 신규 적 1종을 추가할 때 로직 변경이 `EnemyModel.lua`에 집중되었고, `GameModel`·`FormationPhase`·`Scene`·`Controller`에는 불필요한 번짐이 발생하지 않았습니다. 이는 `EnemyModel.create` 팩토리와 `updateAI` 다형성, MVC 경계(`layer_check.lua`)가 신규 기능의 변경 반경을 성공적으로 격리했음을 보여줍니다.

## 6. 알려진 문제와 한계
- **BGM/SFX 실게임 체감 밸런스**: `AudioRecipes.lua`에서 BGM 볼륨을 `0.11~0.14` 대역으로 조정했고, 보스전 중첩 탄막과 EMP 폭발이 동시에 발생하는 상황을 포함해 실제 청음 확인을 완료했습니다.
- **고웨이브 확장 한계**: 1~12웨이브 이후에는 `GameModel.lua:157`에서 기존 웨이브를 랜덤 재사용하므로, 13웨이브 이후 전용 패턴 다양성은 제한적입니다.
- **디버그 단축키 잔존**: 발표/시연 및 테스트 편의를 위해 `PlayScene`에 `F1`(페이즈 즉시 클리어) 키가 남아 있습니다.

---

## 7. 요구사항 매핑표 및 아키텍처·품질 개선 요약 (게임인공지능 3A 관점)

### 7-1. 핵심 요구사항 매핑표
| 요구사항 | 구현 모듈 | 검증 테스트 (`project/tests/`) | 상태 |
|---|---|---|---|
| R1. 기체/난이도 선택 씬 전환 | `DifficultyScene.lua`, `ShipCatalog.lua` | `r1_difficulty_scene_test.lua`, `test_ships.lua` | 완료 |
| R2. 데이터 기반 웨이브 파싱 & 오류 검출 | `WaveParser.lua`, `waves.txt` | `r2_wave_parser_test.lua`, `test_wave_entry.lua` | 완료 |
| R3. 테이블 팩토리 기반 적 생성 | `EnemyModel.lua` (`create`) | `r3_enemy_factory_test.lua` | 완료 |
| R4. 결정적 적 AI FSM (`Sprinter`, `Sniper`) | `EnemyModel.lua`, `rng.lua` | `r4_enemy_ai_test.lua` | 완료 |
| R5. Observer 업적 시스템 (15종) | `AchievementModel.lua`, `GameModel.lua` | `r5_achievement_test.lua`, `achievement_catalog_test.lua`, `achievement_overlay_test.lua` | 완료 |
| R6. 하이스코어 직렬화 및 방어 복구 | `HighScoreModel.lua` | `r6_highscore_test.lua` | 완료 |
| R7. 신규 적(`WeaverEnemy`) 확장성 검증 | `EnemyModel.lua`, `EnemyView.lua` | `r7_weaver_enemy_test.lua` | 완료 |
| 확장: 4티어 보스전 (레이저/호위/포탑) | `BossModel.lua`, `BossPhase.lua`, `BossView.lua` | `boss_fsm_test.lua`, `boss_laser_test.lua`, `boss_escort_test.lua`, `boss_turret_test.lua` | 완료 |
| 확장: 실드·EMP·소행성·프로시저럴 오디오 | `ItemModel.lua`, `AsteroidModel.lua`, `AudioView.lua`, `AudioRecipes.lua` | `shield_test.lua`, `emp_bomb_test.lua`, `emp_asteroid_test.lua`, `test_asteroid.lua`, `audio_view_test.lua`, `test_audio_bgm.lua` | 완료 |

### 7-2. 아키텍처 및 최종 품질 개선 내용
- **엄격한 MVC 경계 유지**: `tests/layer_check.lua`로 `src/models/` 41개 전체 검사 시 `love.*` 참조 0건을 유지하며, 34개 헤드리스 테스트 전부 통과(`34/34`)로 실행 재현성을 확보했습니다.
- **최종 리팩토링(`020` 세션)**:
  - `GameModel.lua`의 비대한 `update` 루프를 `_updatePlayerCombat`, `_updateEnemiesAI`, `_resolveCollisions`, `_getAiCtx`, `_detonateEmpBomb`로 분할해 응집도를 높였습니다.
  - `EnemyModel.lua`(`changeAIState`, `updateAI`)와 `BossModel.lua`(`spawnRadialBullet`)의 중복 상태 전이·탄막 생성 코드를 공통 메서드로 통합했습니다.
  - `AudioView.lua`에서 순수 레시피 데이터를 `AudioRecipes.lua`로 분리하고, EMP 폭탄의 광역 피해(`self.empDamage`, 기체별 `5` 또는 `8`)가 적·보스뿐 아니라 소행성에도 일관 적용되도록 통일했습니다.
