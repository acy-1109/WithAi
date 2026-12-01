# MVC Galaga 기말과제 프로젝트

- **학번 / 이름**: 2025391016 / 안찬영
- **출발 코드**: 선택 B (`lua_tuto/mvc/week05/examples/galaga_states`)
- **과목**: 게임알고리즘(3A) / 게임최적화기법(2A)

## 의존성 및 실행 환경

- **게임 실행**: [LÖVE 11.5](https://love2d.org/) (`love` 또는 `lovec`)
- **헤드리스 테스트 실행**: Lua 5.1 / LuaJIT (`lua` 또는 `luajit` CLI)
- **OS 지원**: Windows (`run.bat`), macOS/Linux (`run.sh`)

## 실행 방법

### 1. 게임 실행
- **Windows**: `run.bat` 더블클릭 또는 터미널에서:
```bat
run.bat
```
- **macOS / Linux**:
```sh
./run.sh
```
- **직접 실행** (LÖVE 11.5가 PATH에 등록된 환경):
```sh
love project/src
```

### 2. 테스트 및 계층 경계 검사 실행
`ACY/final_project/project` 폴더에서 실행합니다.

- **MVC 계층 경계 검사** (`models/`의 `love.*` 비의존 검증):
```sh
lua tests/layer_check.lua src
```
- **전체 헤드리스 테스트 일괄 실행 (Windows PowerShell)**:
```powershell
cd project
lua tests/layer_check.lua src
Get-ChildItem tests\*test*.lua | Sort-Object Name | ForEach-Object {
    lua ("tests/" + $_.Name) src
    if ($LASTEXITCODE -ne 0) { throw "FAIL: $($_.Name)" }
}
```
- **전체 헤드리스 테스트 일괄 실행 (macOS / Linux)**:
```sh
cd project
lua tests/layer_check.lua src
for t in tests/*test*.lua; do lua "$t" src || exit 1; done
```

### 3. 최종 테스트 결과 (2026-12-01 기준)
- `tests/layer_check.lua src`: **41개 파일 검사, 계층 위반 0건 통과**
- `tests/*test*.lua` 전체 헤드리스 테스트: **34 / 34개 파일 전부 통과**
  - 씬/UI: `scene_test.lua`, `title_buttons_test.lua`, `r1_difficulty_scene_test.lua`, `hud_view_test.lua`, `space_background_test.lua`
  - 적/보스/전투: `r2_wave_parser_test.lua`, `r3_enemy_factory_test.lua`, `r4_enemy_ai_test.lua`, `r7_weaver_enemy_test.lua`, `test_wave_entry.lua`, `test_formation_descent.lua`, `boss_fsm_test.lua`, `boss_laser_test.lua`, `boss_escort_test.lua`, `boss_turret_test.lua`, `boss_view_test.lua`, `enemy_view_test.lua`, `bullet_view_test.lua`, `player_view_test.lua`
  - 기체/아이템/특수기/환경: `test_ships.lua`, `missile_ammo_test.lua`, `item_model_test.lua`, `item_growth_test.lua`, `item_view_test.lua`, `shield_test.lua`, `emp_bomb_test.lua`, `emp_asteroid_test.lua`, `test_asteroid.lua`
  - 업적/점수/사운드: `r5_achievement_test.lua`, `achievement_catalog_test.lua`, `achievement_overlay_test.lua`, `r6_highscore_test.lua`, `audio_view_test.lua`, `test_audio_bgm.lua`

## 조작법
- **타이틀**: 마우스 클릭 — `START`(기체 선택 이동), `ACHIEVEMENTS`(업적 조회), `QUIT`(종료)
- **업적 창**: 마우스 휠 / 스크롤바 드래그 스크롤, `CLOSE` 버튼 클릭 또는 `Esc` 닫기
- **기체 선택** (`DifficultyScene` / `ShipCatalog`): `↑`/`↓` 또는 `1`~`3` 선택 (`AEGIS-V`, `VIPER-R`, `PULSE-X`), `Enter`/`Space` 시작, `Esc` 타이틀
- **플레이**:
  - `←`/`→` (`A`/`D`): 좌우 이동
  - `Space`: 기본 탄환 발사
  - `X`: 유도 미사일 발사
  - `Q`: EMP 스마트 폭탄 발사 (화면 내 적 탄환 소거 + 적·보스·소행성 광역 피해)
  - `P` / `Esc`: 일시정지
  - `F1`: *(디버그)* 현재 편대전/보스전 페이즈 즉시 클리어
- **일시정지**: `P`/`Esc` 재개, `Q` 타이틀
- **결과**: `R` 재도전, `Enter`/`Esc` 타이틀

## 주요 구현 기능
- **MVC + SceneStack 아키텍처**: `models/`는 `love.*`에 비의존(헤드리스 테스트 가능), `views/`는 렌더링/오디오 담당, `scenes/`는 `push`/`pop`/`switch` 기반 상태 전환.
- **기체 선택 (3종)**: `ShipCatalog` 기반 `AEGIS-V`(균형·실드/EMP), `VIPER-R`(고속·연사), `PULSE-X`(화력·EMP 강화 `empDamage=8`).
- **데이터 기반 웨이브 & 5종 적 AI**: `waves.txt` 파서(`WaveParser`), 팩토리(`EnemyModel.create`), 5종 적(`grunt`, `tank`, `sprinter`, `sniper`, `weaver`).
- **다단계 보스전 (4티어)**: 5웨이브마다 등장하며 티어에 따라 레이저 차징/발사(`tier 2`), 호위 적 소환(`tier 3`), 좌우 분리 서브 포탑 파괴(`tier 4`) 기믹 해금.
- **전투 시스템 & 전장 기믹**: 5종 아이템(`life`, `attack_up`, `speed_up`, `triple_shot`, `shield`, `bomb`), 파괴 가능한 소행성/보너스 캡슐, 업적 15종, 하이스코어 직렬화.
- **프로시저럴 칩튠 사운드**: `AudioRecipes.lua` + `AudioView.lua` 기반 SFX 및 `TitleScene`/`PlayScene` 씬별 루프 BGM 전환(볼륨 `0.11~0.14` 대역).

## 문서 및 보고서 위치
- **게임인공지능(3A) 보고서**: [docs/report_게임인공지능.md](docs/report_게임인공지능.md)
- **게임시스템설계(2A) 보고서**: [docs/report_게임시스템설계.md](docs/report_게임시스템설계.md)
- **게임 고도화 로드맵**: [docs/roadmap_게임고도화.md](docs/roadmap_게임고도화.md)
- **웨이브 데이터 포맷 명세**: [docs/waves_format.md](docs/waves_format.md)
- **작업 로그 및 최종 회고**: [worklogs/](worklogs/) (`001`~`020`, `999_retrospective.md`)
- **Git 커밋 이력**: [git_log.txt](git_log.txt)

## 데모 영상
- **제출 전 필수 작업**: 데모 영상(권장 3~7분)을 업로드한 뒤 이곳에 공개 링크를 기입해야 합니다.
- **현재 상태**: 저장소에는 아직 데모 영상 파일 또는 영상 링크가 없습니다.
- **권장 시연 순서**: 기체 선택 → 기본 슈팅 플레이 → 업적 해금/조회 → 아이템·EMP·소행성 상호작용 → 보스전(레이저·호위·포탑) → 잘못된 웨이브 문자열 또는 깨진 하이스코어와 같은 예외 처리

## 제출 압축 전 점검
- [ ] 데모 영상 또는 공개 링크 포함
- [ ] 최신 Git 커밋 로그와 제출물의 코드 상태 일치
- [ ] `project/src/`, `project/tests/`, `docs/`, `worklogs/` 폴더 누락 여부 확인
- [ ] 보고서 2개와 `999_retrospective.md` 내용 작성 완료
- [ ] 게임 실행 및 `34 / 34` 헤드리스 테스트, 계층 검사 결과 재확인
- [ ] 알려진 이슈를 보고서와 README에서 서로 모순 없이 기록

## 알려진 이슈 및 제한사항
- **BGM/SFX 밸런스 실게임 청음**: 프로시저럴 BGM 볼륨을 `0.11~0.14` 대역으로 조정하고 스모크 구동을 확인했으나, 플레이 중 보스전·다중 폭발 상황에서의 최종 체감 밸런스 청음 검증은 추가 확인이 필요합니다.
- **12웨이브 이후 구성**: `waves.txt`에 정의된 1~12웨이브 이후에는 `FormationPhase`가 기존 웨이브 구성을 기반으로 반복/스케일링됩니다.
- **디버그 키 포함**: 시연 및 테스트 편의를 위해 `PlayScene`에 `F1`(현재 페이즈 즉시 클리어) 디버그 키가 활성화되어 있습니다.
