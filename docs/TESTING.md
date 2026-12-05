# Testing

## 실기기 빠른 확인 — Unreleased (약 15분)

계절·날씨·일지·로그인 실행·동작 줄이기는 CI에서 빌드·테스트·스모크 실행만 통과했습니다. **화면은 아직 아무도 보지 않았습니다.** 아래 순서대로 보면 각 기능을 한 번씩 볼 수 있습니다. 자세한 항목은 아래 섹션에 있습니다.

```bash
scripts/install-ci-build.sh        # main의 최신 CI 빌드를 /Applications에 설치하고 실행 (로컬 빌드 불필요)
"/Applications/Oddly Town.app/Contents/MacOS/OddlyTown" --dev    # 개발자 모드로 다시 실행
```

| # | 확인 | 방법 | 기대 |
|---|---|---|---|
| 1 | 가을 모습 (오늘 날짜) | 실행 직후 Ambient | 단풍, 마른 풀. Town Status에 "Autumn" |
| 2 | 계절 4종 | Developer → Demo Mode → Season: … | 즉시 바뀜, 겨울 지붕 눈이 보임, 나무 흔들림 유지 |
| 3 | 비·눈 | Demo → Weather: Rain / Snow | 빗줄기·눈송이, 흐린 색조, 노란 우산 |
| 4 | Town Mode | 마을 더블클릭 | 계절·날씨 동일, 패널 문구가 잘리지 않음 |
| 5 | 일지 | Demo 끄기 → Developer → Grow +1 hour ×2 → Town Mode | "Today in town" 첫 줄이 "The town grew to Level 2.", 이어서 새 건물 2줄. 모두 굵게, 196pt 안에 들어감 |
| 6 | 말풍선 | Ambient 마을 클릭 → 4초 안에 다시 클릭 | "Today: …"가 280pt 창 안에 들어감 |
| 7 | 동작 줄이기 | 시스템 설정 → 손쉬운 사용 → 디스플레이 → 동작 줄이기 (macOS 27: 손쉬운 사용 → 동작) | 구름·나무·연기·빗줄기 멈춤/숨김, 주민은 걸음 |
| 8 | 로그인 시 열기 | Settings → Startup (개발자 모드가 아닌 `/Applications` 앱) | 로그인 항목에 등장, 로그아웃→로그인 후 자동 실행 |
| 10 | 마을 테마 | Developer → Demo Mode → Level 10 → Theme: … (11종), Time: Night, Season: Winter | 마을 뒤편에 테마 건물, 랜드마크가 가운데. 밤 창문 불빛, 겨울 지붕 눈. 앞줄 마을은 그대로 |
| 11 | 다음 건물 예고 | Demo 끄기 → Town Status | "Next building: …" 줄. 활동 기록이 꺼져 있으면 Countryside |
| 9 | 성능 | 실행 중인 앱을 끄고 `"/Applications/Oddly Town.app/Contents/MacOS/OddlyTown" --measure 300` ([자가 측정](#자가-측정---measure), 샌드박스 셸에서도 됨) | 평균 CPU 1% 이하, 메모리 150MB 이하 (출력 붙여넣기) |

문제가 있으면 번호와 함께 스크린샷이나 한 줄 설명을 남겨 주세요. 9번 출력은 그대로 붙여 주시면 됩니다.

## 자동 테스트

| 명령 | 환경 | 범위 |
|---|---|---|
| `swift test` | Mac | `OddlyTownCore` 전체 |
| `scripts/test-core-docker.sh` | Linux + Docker | 동일 (macOS 타깃은 자동 제외) |
| `scripts/smoke-run.sh` | Mac (`scripts/build-app.sh` 후) | 번들 앱 실행 → 살아 있는지 확인 → CPU·메모리 샘플링 → SIGTERM 종료 → `town.json` 저장 확인 |
| CI (`.github/workflows/ci.yml`) | GitHub macOS + Linux | 위 전부: 앱 타깃 빌드, 테스트, 번들링, 스모크 실행(일반·`--dev`), 컴파일러 경고 주석 |

| 버전 | Mac (CLT, macOS 27 SDK) | Linux Docker (`swift:6.0-jammy`) |
|---|---|---|
| v0.1.0 | 36개 통과 | 36개 통과 |
| v0.2.0 | 70개 통과 | 70개 통과 |
| Unreleased (Capture Studio) | 80개 통과 (CI, Xcode 16.4) | 80개 통과 |
| Unreleased (계절·날씨·일지) | **114개 통과** (CI, Xcode 16.4) | **114개 통과** |

### 검증 항목

**v0.1부터 유지:**
- 성장 엔진, 일일 상한, 진행률
- 카테고리 → 시설 규칙
- 활동 감지가 꺼져 있어도 정상 성장
- 분류기, 활동 누적기
- 저장·손상 복구, 레이아웃
- 3일 통합 시뮬레이션

**v0.2 추가 (34개):**

| 요구사항 | 테스트 |
|---|---|
| 주민 행동 상태 전환 | `dayHasVarietyAndNoImmediateRepeats`, `eveningSendsPeopleHome`, `socializingPairsTwoResidents`, `gatheringBringsEveryoneToThePlaza`, `residentCountChangesWithGrowth` |
| 행동별 최소 지속 시간 | `everyPlanRespectsItsMinimumDuration` (모든 시간대 × 400회 결정) |
| 활동 카테고리에 따른 주민 행동 | `workshopTurnsWorkIntoWorkshopTime`, `creativeAndProductivityBuildingsAddTheirOwnBehaviour`, `noFeatureBehaviourAtNight` |
| 이벤트 간격·동시 발생 제한 | `nothingHappensDuringTheFirstQuietPeriod`, `neverTwoAtOnceAndAlwaysEnds`, `eventsAreRareAndSpacedOut`, `eventsEndAfterTheirDuration`, `longerTicksScaleTheChance`, `respectsConditions`, `forceReplacesTheRunningEvent` |
| 장식 배치 저장·복원 | `decorSurvivesRestart`, `placeAndRemove`, `lockedItemsStaySavedButHidden`, `lenientDecoding`, `badDecorFallsBackToStandardWithoutLosingProgress` |
| 기존 v0.1 저장 데이터 로딩 | `v1TownLoadsWithProgressKeptAndDefaultDecor`, `v1SettingsKeepChoicesAndMoveToCompactDefault`, `v1CustomWidthIsKeptAndSnapped`, `v2SettingsWith420StayAt420` |
| Ambient/Town Mode 상태 일치 | `bothModesSeeTheSameTownAfterEditing`, `snapshotAppliesHiddenFeaturesAndLockedDecor` |
| 활동 추적 비활성화 시 정상 성장 | `growthWorksWithTrackingDisabled` (v0.1) + 행동 테스트는 시설 없이도 기본 행동 6종 확인 |

화면 동작(애니메이션, 창, 클릭)은 자동 테스트하지 않습니다. 아래 수동 시나리오로 확인합니다.

## 필수 수동 시나리오 (Mac) — v0.2

빌드: `scripts/build-app.sh && open "build/Oddly Town.app"`. 빠른 확인은 `swift run OddlyTown --dev`(Developer 메뉴 → Demo Mode).
결과는 날짜와 함께 CHANGELOG의 "Verified"에 적습니다. **아래 항목은 아직 하나도 확인되지 않았습니다.**

1. **장시간 방치**
   - [ ] 1시간 이상 아무것도 하지 않음 → 주민이 계속 다양한 행동을 함, 이벤트가 가끔 일어남
   - [ ] 메모리 증가가 없음 (아래 샘플링 명령)
2. **여러 앱 번갈아 사용** (활동 감지 켬, `--dev`)
   - [ ] 터미널/Xcode → Level 2 이후 공방 등장, 주민이 공방에서 망치질
   - [ ] Figma/사진 → 꽃밭, 주민이 쪼그려 앉아 구경
3. **클릭 통과**
   - [ ] Click-through 켠 상태로 마을 아래 앱을 클릭·스크롤할 수 있음, 드래그·더블클릭은 동작하지 않음
   - [ ] Click-through 끈 상태에서 투명 영역(하늘 부분) 클릭이 아래 앱으로 가는지 기록 (macOS 기본 동작 확인용)
4. **Town Mode에서 장식 변경**
   - [ ] 더블클릭과 메뉴 양쪽으로 열림, Ambient 마을은 숨음
   - [ ] 주민·건물·장식 자리 클릭 → 화살표와 설명
   - [ ] 장식 자리에 랜턴 배치 → 밤(Demo: Time: Night)에 빛남
   - [ ] 벤치를 다른 자리로 옮김 → 주민이 새 벤치에 앉음
   - [ ] 들꽃 숨기기 → 양쪽 모드에서 사라짐
   - [ ] Back to Ambient / Esc / 창 닫기 → Ambient 마을이 다시 나타나고 같은 장식
5. **종료 후 재실행**
   - [ ] 레벨, 장식, 숨긴 기능, 창 위치, 크기 유지
   - [ ] v0.1 데이터 폴더를 그대로 두고 v0.2 실행 → 레벨 유지, 창이 280×120으로 바뀜, `town.json`에 `"schemaVersion" : 2`
6. **잠자기 → 복귀**
   - [ ] 잠잔 시간만큼 갑자기 성장하지 않음
   - [ ] 복귀 후 주민이 정상적으로 움직임 (멈춘 채로 남지 않음)
   - [ ] 디스플레이 잠자기 중 CPU ≈ 0
7. **외부 모니터 연결/해제**
   - [ ] 마을이 화면 밖으로 사라지지 않음
   - [ ] Town Mode 창 위치가 다음에 열 때 유지

### 로그인 시 열기 · 동작 줄이기 (Unreleased)
`scripts/build-app.sh` 후 `.app`으로 실행합니다(`swift run`에서는 Open at Login이 비활성이어야 정상).
- [ ] 처음 실행(또는 데이터 폴더를 지운 뒤): Welcome 창이 뜨고 두 항목이 체크돼 있음. 닫기 버튼이 없음. **Start the Town** → 창이 닫히고 Settings에서 활동 감지가 켜짐, 로그인 항목에 Oddly Town 추가(macOS 알림 한 번). 다시 실행하면 Welcome이 안 뜸
- [ ] Welcome에서 두 체크를 모두 풀고 시작 → 활동 감지 꺼짐, 로그인 항목 없음. Developer → Show Welcome…으로 다시 볼 수 있음
- [ ] Settings → Startup → Open at login 켬 → 시스템 설정 → 일반 → 로그인 항목에 Oddly Town이 보임 (승인이 필요하면 안내 창 → "Open Login Items"로 이동)
- [ ] 로그아웃 → 로그인 후 마을이 자동으로 뜸
- [ ] 시스템 설정에서 항목을 끄고 앱으로 돌아옴 → Settings 토글과 메뉴 체크가 꺼짐으로 바뀜
- [ ] 끄기 → 로그인 항목에서 사라짐
- [ ] 손쉬운 사용 → 디스플레이 → 동작 줄이기(macOS 27: 손쉬운 사용 → 동작) 켬(앱 실행 중) → 구름·나무·연기·깃발·별·반딧불이가 멈추고 주민은 계속 걸음, Settings에 안내 문구
- [ ] 동작 줄이기 켠 상태로 Town Mode 열기 → 같은 상태. 시설 등장은 제자리 페이드
- [ ] 동작 줄이기 끔 → 장식 움직임이 다시 시작됨
- [ ] Capture Studio는 동작 줄이기와 관계없이 모든 움직임 유지

### 계절 (Unreleased, 4a)
`swift run OddlyTown --dev` → Developer → Demo Mode.
- [ ] Season: Spring/Summer/Autumn/Winter → 땅, 나무, 지붕 눈이 즉시 바뀜. Ambient와 Town Mode가 같은 계절
- [ ] Winter + Time: Night → 눈 위에 밤 색조, 창문 불빛이 눈에 가려지지 않음
- [ ] Season: Real Calendar → 실제 계절로 돌아옴 (11월 = 가을, 12월 1일 0시부터 겨울)
- [ ] Settings → Seasons: Off → 여름 모습, Southern → 12월에 여름. 설정 문구의 "Now:"가 맞음
- [ ] Town Status와 Town Mode 패널에 계절 표시
- [ ] Capture Studio: E로 계절 순환, 6 = Winter night, 1–5는 실제 계절
- [ ] 나무 흔들림이 계절이 바뀐 뒤에도 계속됨. 동작 줄이기가 켜져 있으면 계절을 바꿔도 멈춘 채로 있음
- [ ] 메모리: 계절을 여러 번 바꿔도 증가가 멈춤 (계절 텍스처는 계절당 한 번만 생성)

### 날씨 (Unreleased, 4b)
`--dev` → Demo Mode.
- [ ] Weather: Rain → 1.5초 동안 빗줄기가 나타나고, 마을이 흐려지고, 해가 사라짐. 밖에 있는 주민에게 노란 우산. 선택 화살표가 우산 위에 표시됨
- [ ] Weather: Snow → 눈송이가 천천히 흔들리며 떨어짐, 우산 없음
- [ ] Weather: Clear → 입자가 페이드아웃 후 멈춤(CPU가 비 오기 전 수준으로 돌아옴)
- [ ] Rain + Time: Night → 밤 색조 위에 빗줄기, 창문 불빛 정상
- [ ] 비 오는 동안 주민 대부분이 집에 있다가 가끔 나옴 (Town Mode에서 몇 분 관찰)
- [ ] 동작 줄이기 켬 → 입자 사라짐, 흐린 색조·우산은 유지. 끄면 다시 내림
- [ ] Capture Studio: W로 날씨 순환, Ambient 투명 영역(하늘)에도 빗줄기가 보임
- [ ] 성능: 비 오는 동안 CPU를 `scripts/measure-resources.sh`로 측정해 맑은 날과 비교

### 마을 일지 (Unreleased, 4c)
일반 실행(Demo 끔). 빨리 보려면 `--dev`(5초 틱, 60배속)에서 Developer → Grow +1 hour / Add 45 min ….
- [ ] Grow +1 hour 두 번 → 일지에 "The town grew to Level 2."와 새 건물·주민 줄이 굵게 표시됨
- [ ] Town Mode에서 아무것도 선택하지 않으면 "Today in town"과 최신 3줄. 무언가를 클릭하면 원래 설명으로 바뀜
- [ ] Ambient 마을 클릭 → 레벨 말풍선, 4초 안에 다시 클릭 → "Today: …" (긴 문장이 280pt 창 안에 들어감)
- [ ] 몇 분 두면 주민 대화 줄이 생김. 같은 두 사람은 하루 한 번만
- [ ] Demo Mode를 켜면 일지가 숨고 기록되지 않음. 끄면 다시 보임
- [ ] 재실행 후에도 일지가 남아 있음. `journal.json`에 앱 이름이 없음
- [ ] Settings → Reset Activity History… → 공방 등 활동 건물 줄만 사라짐. Reset Town… → 일지가 비워짐
- [ ] `journal.json`을 깨뜨리고 실행 → 마을 진행은 그대로, 일지만 새로 시작, `journal.corrupt-*.json` 생성

### 기타 확인
- [ ] 실행 시 Dock 아이콘 없음. Ambient 마을 클릭 시 다른 앱의 키보드 포커스 유지
- [ ] Settings → Size: 2×~6× 단계로만 바뀌고 픽셀이 흐려지지 않음
- [ ] 늦은 밤(23시 이후) 모든 주민이 집 안, 집 불 꺼짐, 가로등·랜턴은 켜짐
- [ ] Demo: 이벤트 3종, 주민 행동 8종, Level/Time 전환, 화면 모서리 "DEMO" 표시
- [ ] Demo 중 장식 변경 → Demo를 끄면 원래 장식으로 돌아옴 (실제 데이터 미변경)
- [ ] 전체 화면 앱, Spaces 전환, 다중 모니터 (v0.1 항목 유지)

## 성능 측정 방법

목표: 대기 메모리 150MB 이하, 평균 CPU 약 1% 이하, Ambient 10~15 FPS(현재 설정 12). **아래 측정을 하기 전에는 목표를 달성했다고 주장하지 않습니다.**

측정할 상태:
- Ambient 애니메이션 중
- 일시정지
- 숨김
- Town Mode 열림
- Town Mode를 닫은 직후 (자원 해제 확인)
- 다른 앱 전체 화면

### Activity Monitor
1. Release로 빌드한 `.app`을 실행합니다. `swift run`의 Debug 빌드는 수치가 높게 나옵니다.
2. CPU 탭에서 "OddlyTown"을 찾고 업데이트 빈도를 2초로 맞춥니다.
3. 상태마다 5분씩 % CPU 평균과 메모리를 기록합니다. Energy 탭의 "에너지 영향"도 기록합니다.

### 자가 측정 (`--measure`)
앱이 자기 CPU 시간(`getrusage`, 모든 스레드)과 physical footprint(`task_info`)를 직접 재고, 요약을 출력한 뒤 종료합니다. `ps`를 쓰지 않으므로 프로세스 목록을 못 읽는 샌드박스 셸에서도 됩니다. 처음 15초(실행, 텍스처 생성)는 빼고 잽니다. 요약은 데이터 폴더의 `measure-<시각>.txt`에도 저장됩니다.

```bash
APP="/Applications/Oddly Town.app/Contents/MacOS/OddlyTown"   # 실행 중인 Oddly Town은 먼저 종료
"$APP" --measure 300                                           # 일반 모드, 12 FPS, 5분
```

**어디에 CPU를 쓰는지 나눠 보기:** `ODDLY_AMBIENT_FPS`로 Ambient FPS만 바꿔 같은 측정을 반복합니다. `0`은 렌더링을 아예 멈춘 상태라, 그때 남는 CPU는 렌더링 밖(타이머, 이벤트, UI)에서 쓰는 몫입니다.

```bash
for fps in 12 8 6 0; do ODDLY_AMBIENT_FPS=$fps "$APP" --measure 180; done   # 약 13분
```

측정 중에는 마을이 화면에 보이게 두세요. 다른 창이나 전체 화면 앱에 완전히 가려지면 렌더링이 멈춰서 수치가 낮게 나옵니다.

**렌더러 비교 (실험):** `ODDLY_AMBIENT_RENDERER=timer`는 SpriteKit 자체 루프 대신 자체 타이머로 `SKRenderer`를 돌립니다. 화면 주사율마다 깨어나지 않고, 직전 프레임과 같아 보이면 그리지 않습니다. `ODDLY_AMBIENT_RENDERER=bitmap`은 같은 타이머에서 SpriteKit으로 애니메이션만 진행하고, 그림은 Metal 없이 CPU가 140 × 60 아트 해상도로 합성해 레이어에 nearest로 확대해 붙입니다. 말풍선 글자만 기기 해상도로 따로 그립니다. 아트픽셀 단위로 그리므로 움직임은 Snap처럼 한 아트픽셀씩 바뀝니다. 2026-12-05 M2 실측(낮 0.93%, 겨울 밤 0.95%, SKView 3.21%, #14)에 따라 **기본값은 비트맵 렌더러**입니다. 문제가 있으면 `ODDLY_AMBIENT_RENDERER=skview`(개발용) 또는 `defaults write <bundle id> OTAmbientRenderer skview`(일반 실행, 되돌리기는 `defaults delete <bundle id> OTAmbientRenderer`)로 SpriteKit 루프로 돌아갑니다. 환경 변수가 defaults보다 우선합니다. 타이머·비트맵 렌더러로 `--measure`하면 `Frames` 줄(틱 수, 그린 프레임 수, 건너뛴 비율)과 `Main thread` 줄(단계별 시간)이 추가됩니다.

```bash
"$APP" --measure 180                                                    # 기본: SpriteKit 자체 루프
ODDLY_AMBIENT_RENDERER=timer "$APP" --measure 180                       # 타이머 렌더러
ODDLY_AMBIENT_RENDERER=timer ODDLY_AMBIENT_SNAP=1 "$APP" --measure 180  # 타이머 렌더러 + 아트픽셀 맞춤
"$APP" --measure 180                                                    # 기본(비트맵 렌더러)
ODDLY_AMBIENT_RENDERER=skview "$APP" --measure 180                      # SpriteKit 루프(이전 기본값)
ODDLY_AMBIENT_RENDERER=bitmap ODDLY_BITMAP_UPLOAD=image "$APP" --measure 180  # 비트맵, 프레임마다 CGImage(#19 방식)
```

비트맵 렌더러는 `Draw steps` 줄도 남깁니다. 그린 프레임당 `compose`(CPU 합성), `upload`(IOSurface에 쓰기 또는 CGImage 만들기), `overlay`(말풍선 다시 그리기), `commit`(Core Animation에 넘기기) 시간입니다. 기본은 재사용하는 IOSurface 3장에 바로 쓰는 방식이고, `ODDLY_BITMAP_UPLOAD=image`는 #19의 프레임마다 CGImage를 만드는 방식입니다. 낮과 밤 장면을 각각 재 주세요. 밤에는 별과 반딧불 때문에 거의 매 틱 다시 그립니다.

**비트맵 렌더러 그림 확인:** `"$APP" --render-check ~/Desktop/render-check`는 정해진 마을 6개(시간대·계절·날씨·레벨)를 SpriteKit과 비트맵 합성기로 각각 그려 픽셀 단위로 비교하고 종료합니다. 마을마다 PNG 한 장(위: SpriteKit, 가운데: 비트맵, 아래: 차이. 자홍 = 32 넘게 다름, 노랑 = 3–32)과 `summary.txt`를 씁니다. CI도 매번 실행해서 아티팩트의 `smoke/render-check/`에 남깁니다. 실제 화면에서는 투명 배경 위 합성, 색감, 말풍선 글자 위치를 SKView와 나란히 봐 주세요.

**렌더 통계:** `ODDLY_RENDER_STATS=1 "$APP"`으로 실행하면 Ambient 마을 오른쪽 아래에 SpriteKit의 FPS, 노드 수, draw call 수, quad 수가 표시됩니다(SKView 렌더러에서만).

**CPU 샘플:** 활성 상태 보기 → OddlyTown 선택 → 상단 ⋯ 메뉴 → "프로세스 샘플링"을 누르면 10초 동안의 호출 트리가 텍스트로 나옵니다. "다른 이름으로 저장"한 파일을 그대로 첨부하면 됩니다.

#### 기록 · 2026-11-30, macOS 27.2.1, M2, Retina 2×, `2fcb465` (#14)

| Ambient FPS | CPU 평균 | footprint 최대 |
|---:|---:|---:|
| 12 | 3.27% | 20.8 MB |
| 8 | 2.45% | 20.2 MB |
| 6 | 2.02% | 20.2 MB |
| 0 (정지) | 0.01% | 16.8 MB |

CPU ≈ 0.78% + 0.21% × FPS. FPS와 상관없는 고정 비용(약 0.8%)과 프레임당 약 1.7ms가 있어서, FPS를 낮추는 것만으로는 1% 목표에 닿지 않습니다(1 FPS여도 약 1%).

같은 날 렌더 진단(`c7c7111`, `ODDLY_RENDER_STATS=1`): nodes 100, draws 15, quads 33, 실제 15 FPS(설정 12, 60Hz ÷ 4). 프로세스 샘플에서 `CVDisplayLink` 스레드가 매 vsync 깨어나 메인 스레드로 넘기는 것이 보여서, 고정 비용은 SpriteKit 디스플레이 링크로 판단했습니다. draw call은 이미 적어서 텍스처 아틀라스는 효과가 작다고 봤습니다.

#### 기록 · 2026-12-01, macOS 27.2.1, M2, Retina 2×, `64e6ab2` (#14)

| 렌더러 (12 FPS) | CPU 평균 | 그린 프레임 | 메인 스레드 (update · signature · draw) |
|---|---:|---:|---|
| SKView (기본) | 2.92% | — | — |
| Timer | 2.17% | 11.3/s (6% 건너뜀) | 0.11 · 0.11 ms/틱 · 0.58 ms/프레임 |
| Timer + Snap | 1.75% | 7.3/s (39% 건너뜀) | 0.12 · 0.29 ms/틱 · 0.59 ms/프레임 |

메인 스레드에서 잰 시간은 두 경우 모두 초당 약 9ms(0.9%)입니다. 나머지(Timer 약 12.5ms/s, Snap 약 8.3ms/s)를 그린 프레임 수로 나누면 프레임당 약 1.1ms로 같습니다. 그래서 Metal로 한 프레임을 내보낼 때마다 메인 스레드 밖(Metal·Core Animation)에서 약 1.1ms, 인코딩까지 합쳐 약 1.7ms가 든다고 봤습니다. FPS 스윕의 프레임당 1.7ms와 맞습니다. 이 비용을 없애려고 비트맵 렌더러를 만들었습니다.

### 터미널 샘플링 (기록용)
`scripts/measure-resources.sh`를 씁니다.
- CPU: ps의 감쇠 평균(`%cpu`) 대신 누적 CPU 시간의 변화로 계산하므로 실제 평균입니다.
- 메모리: RSS와, macOS에서는 Activity Monitor의 "메모리"와 같은 physical footprint(`vmmap --summary`)를 기록합니다.

```bash
open "build/Oddly Town.app"
scripts/measure-resources.sh -d 300 -i 5 -o ambient.csv                 # 상태 하나당 5분
scripts/measure-resources.sh -d 300 --max-cpu 1 --max-mem 150          # 목표 미달이면 exit 2
```

결과 요약(평균·최대 CPU, 메모리 시작/끝/최대/변화량)을 상태별로 이 문서나 CHANGELOG의 "Verified"에 날짜와 함께 적습니다. 장시간 방치 시나리오에서는 `-d 3600 -i 30`처럼 쓰고 메모리 "change"가 0 근처인지 봅니다.

### Instruments
- **Allocations**: Town Mode를 5번 열고 닫으며 "Mark Generation"을 찍어 세대 사이 증가가 0에 가까운지 확인합니다. 장시간 방치 중에도 1분 간격으로 확인합니다.
- **Time Profiler**: 10분 기록해서 SpriteKit 렌더 외 핫스팟이 없는지(특히 `TownLife`, `EventScheduler`) 확인합니다.
- **Leaks**: 30분 실행 후 확인합니다.
- **powermetrics**: `sudo powermetrics --samplers tasks -i 5000 | grep -i oddly`로 wakeup 횟수를 봅니다.

### 목표 미달 시 조치 순서
1. Ambient FPS 12 → 10
2. 별·연기·구름 노드 수 축소
3. 주민 행동 지속 시간 늘리기 (`ResidentActivity.durationRange`)
4. 낮·밤 색조를 노드별 colorize 대신 사전 생성 텍스처로 교체
