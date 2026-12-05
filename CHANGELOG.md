# Changelog

## [Unreleased] — Capture Studio, Seasons, Weather, Journal

### Changed
- **Ambient 기본 렌더러를 비트맵으로** 바꿨습니다. M2 실측 CPU 0.93–0.95%(SKView 3.21%). 움직임이 아트픽셀 단위로 바뀝니다. `defaults write <bundle id> OTAmbientRenderer skview`로 되돌릴 수 있습니다.

### Added
- 첫 실행 Welcome 창: 활동 감지(마을 테마)와 로그인 시 자동 실행을 체크된 상태로 보여주고, 무엇을 저장하는지 설명합니다. **Start the Town**을 누를 때만 적용되며, 그 전에는 아무것도 기록하지 않습니다. 이전 베타 사용자에게도 한 번 보입니다(`AppSettings.welcomeSeen`). Developer 메뉴 → Show Welcome….
- 후원 링크: 메뉴 막대 → **Support Oddly Town on Ko-fi…**(브라우저로 열기만 하고 앱은 여전히 아무것도 보내지 않습니다), README·설치 안내, 저장소 Sponsor 버튼(`.github/FUNDING.yml`). 소개 페이지 [abovemin.com/oddly-town](https://www.abovemin.com/oddly-town) 링크(README, 설치 안내, 릴리스 노트).
- **첫 공개 베타 준비**: `v*` 태그를 올리면 Release 워크플로가 유니버설(arm64 + x86_64) 앱을 빌드해 GitHub Release에 zip으로 올립니다(ad-hoc 서명, 공증 없음). 설치 안내 [docs/INSTALL.md](docs/INSTALL.md)(영어·한국어). README 최신화, 버전 0.3.0.
- **다음 건물 테마 고르기** (설계 G-4): Settings → Activity → Next buildings. 활동 추적 없이도 원하는 테마로 마을을 키울 수 있습니다. 이미 지은 블록과 일지는 그대로이고, 고른 블록은 활동 기록을 지워도 남습니다. 테스트 총 151개.
- 길 끝 장소가 한 장면에서도 읽히게: 샛길이 큰길에서 넓게 갈라지고 소품 앞에 작은 마당이 생깁니다. 항구에 등불 기둥·갈매기, Garden Town에 콩 지지대 아치.
- **봄·여름 소품** (4d): 길 아래 앞쪽 땅에 그 계절에만 보이는 작은 소품. 봄은 튤립, 여름은 해바라기와 데이지. 정적이고 높이 4px 이하.
- 길 끝 장소와 Art Garden 이젤이 겹치지 않게: 장소가 있으면 이젤은 왼쪽으로, 장소 소품은 오른쪽으로 비킵니다(항구·Artist Hill 제외).
- **테마 경계의 측백나무** (설계 G-3): 뒷줄에서 서로 다른 테마가 맞닿는 곳마다 가는 측백나무 두 그루를 세워, 섞인 마을이 한 마을로 읽히게 했습니다. render-check에 섞인 마을 하나 추가. 테스트 총 149개.
- **테마마다 길 끝의 장소** (설계 G-2): 항구 선착장을 일반화했습니다. 앞서는 테마(블록이 가장 많은 테마) 하나의 장소가 샛길 끝에 생기고, 주민이 가끔 걸어가 머뭅니다. 11개 테마 모두 장소가 있습니다(버스 정류장, 책 노점, 닭장 …). Town Mode 문구, 일지 한 줄, Demo "Residents: Go to the Theme Spot". 항구 선착장은 이제 항구가 앞설 때만 보입니다. 테스트 총 148개.
- **마을 테마 그리기**: 성장 규칙을 10레벨(`GrowthRules.themed`)로 바꾸고, Level 4–10 블록과 테마 배경을 마을 뒷줄에 그립니다(`ThemeArt`, `scripts/render-theme-preview.py`를 옮긴 것). 다음 레벨 진행률이 50%를 넘으면 공사장이 보입니다. 밤 불빛과 겨울 눈이 적용됩니다. Town Status에 다음 건물 예고, Developer → Demo에 Theme 메뉴, `--render-check`에 테마 마을 17개를 추가했습니다. 블록이 생기면 일지에 한 줄(테마별 첫 건물·이후·랜드마크 문구)을 남기고, 활동 기록을 지우면 그 줄도 지웁니다.
- **마을 테마 Core** (설계: docs/DESIGN-TOWN-THEMES.md, #20): `ActivityKind`(12종) 분류표, `TownTheme`(11종), `ThemePlanner`(테마 결정·배치·배경 순서), `GrowthRules.themed`(10레벨, 280시간). 앱은 지금부터 종류별 시간을 기록하지만, 기본 규칙은 아직 3레벨이라 화면은 바뀌지 않습니다. `settings.json`에 `kindOverrides`를 추가했습니다(스키마 버전 유지). 활동 기록을 지우면 블록 테마도 농촌으로 돌아갑니다. 테스트 23개 추가(총 139개).
- 비트맵 Ambient 렌더러(실험): 프레임을 재사용하는 IOSurface에 바로 써서 프레임마다 CGImage를 만들지 않습니다(`ODDLY_BITMAP_UPLOAD=image`로 이전 방식). 스프라이트 목록은 해시 대신 직접 비교하고, `--measure`에 `Draw steps`(compose/upload/overlay/commit) 줄을 추가했습니다.
- **Capture Studio** (Developer → Capture Studio…): 홍보 영상 촬영 전용 창. Ambient Mode와 별개이고, Demo 상태만 씁니다(저장 안 됨).
  - 테두리·UI 없음, 창 위에서 포인터 숨김, 모든 조작은 단축키.
  - 정수 배율 2×/3×/4×(화면에 맞게 자동 선택)와 클로즈업 1–4×. 화면비 9:16·1:1·16:9.
  - 기기 픽셀에 스냅하는 따라가기 카메라.
  - 배경: 시간대를 따라가는 하늘, 키 컬러 #FF00FF, 스튜디오.
  - 프리셋 5종(마을, 주민, 밤, 장식, 다 자란 마을). 레벨·시간·주민 행동·이벤트·장식 세트·활동 시설을 키 하나로 전환.
  - 촬영 가이드: [docs/CAPTURE.md](docs/CAPTURE.md).
- 밤 조명: 문 앞·가로등·랜턴 아래 땅 조명, 달무리, 반딧불이.
- `CaptureLayout`·`CapturePreset` 테스트 10개 (총 80개).
- **계절** (설계: [docs/DESIGN-SEASONS-JOURNAL.md](docs/DESIGN-SEASONS-JOURNAL.md) 4a): 실제 달력의 기상학적 계절을 따릅니다.
  - 봄: 분홍 꽃 핀 나무, 새싹색 풀. 가을: 단풍, 마른 풀. 겨울: 눈 덮인 땅, 지붕·굴뚝·나무·우물·울타리 위 2px 눈, 상록수 색.
  - 팔레트 교체와 생성된 눈 덮개(`PixelArt.snowCapped`)라 같은 ASCII 아트에서 나옵니다. 텍스처는 계절별로 캐시하고, 계절이 바뀔 때 텍스처만 바꿉니다.
  - PNG 오버라이드: `<이름>@<계절>.png`. 여름은 기존 이름 그대로입니다.
  - 반구는 시간대로 추정하고, Settings → Seasons(Follow the calendar / Northern / Southern / Off)로 바꿀 수 있습니다. `settings.json`에 `seasons` 필드가 추가되고, 없으면 자동입니다(스키마 버전 유지).
  - 계절이 Town Status, Town Mode 패널, 설정에 표시됩니다.
  - Demo: Season 메뉴. Capture Studio: **E** 키 계절 순환, 프리셋 6 "Winter night".
  - 계절 프리뷰: `scripts/render-art-preview.py … docs/season-preview.png`.
  - 계절 테스트 8개 (총 88개): 월 경계, 남반구, 현지 자정 기준 경계, 시간대 추정, 설정, 스냅샷, 관대한 디코딩, 프리셋.
- **날씨** (설계 4b): 비와 눈.
  - **결정 방식:** 날짜, 계절, 마을 시드(`createdAt`)로 그날의 소나기 1회를 정합니다. 저장하지 않고, 재실행이나 모드 전환에도 같은 날씨가 나옵니다.
  - **빈도:** 소나기 날은 봄 25%, 여름 15%, 가을·겨울 22%입니다. 06–19시 사이에 시작해서 2–5시간 내립니다. 겨울에는 눈, 나머지 계절에는 비입니다.
  - **화면:**
    - 미리 만든 입자 28개가 떨어집니다. 비는 기울어진 빗줄기, 눈은 좌우로 흔들리며 떨어집니다. 시작·끝은 1.5초 페이드입니다.
    - 낮에는 흐린 회청색 색조가 들고, 해는 숨고, Town Mode 하늘이 회색이 됩니다.
    - 비가 오면 밖에 있는 주민이 노란 우산을 씁니다.
  - **주민:** 비에는 산책·벤치·꽃 구경·축하가 크게 줄고, 집에 머무는 비중이 늘어납니다. 눈은 비보다 덜하고, 겨울 해질녘에는 귀가 가중치가 2배입니다.
  - **이벤트:** 비에는 시작하지 않습니다. 눈에는 여행자와 모임만 시작합니다(고양이는 나오지 않음).
  - **동작 줄이기:** 입자는 숨기고, 색조와 우산은 유지합니다.
  - Demo에 Weather 메뉴를 추가했고, Capture Studio는 **W** 키로 날씨를 순환합니다. Town Status와 Town Mode 패널에 비·눈이 표시됩니다.
  - 날씨 테스트 13개 (총 101개): 결정성, 마을별 차이, 계절별 빈도(3000일), 하루 안에 끝남, 눈·비·맑음 경계, 서머타임, 스냅샷 일치, 행동 보정, 이벤트 조건.
- **마을 일지** (설계 4c): 안 보는 동안 있었던 일을 하루 몇 줄로 남깁니다.
  - **기록하는 것:**
    - 이벤트(고양이, 여행자, 모임 또는 축제)
    - 주민 대화(같은 짝은 하루 한 번)
    - 비·눈, 그리고 겨울마다 한 번 "First snow of the winter!"
    - 레벨업, 새 건물·주민
    - 새 계절(앱을 껐다 켜도 감지)
  - **규칙:**
    - 같은 일은 하루 한 번만 씁니다. 평범한 일은 하루 6줄까지이고, 이정표는 항상 남깁니다.
    - 60일만 보관합니다.
    - 문장은 날짜별로 정해져서 같은 날에는 같은 문장이 나옵니다.
  - **저장:** `journal.json`에 저장하고 `town.json`과 분리합니다. 손상되면 백업 후 새로 시작합니다.
  - **개인정보:**
    - 앱 이름이나 카테고리를 쓰지 않습니다.
    - 활동 기록을 초기화하면 활동으로 생긴 건물의 일지 줄도 지웁니다.
    - 마을을 초기화하면 일지 전체를 지웁니다(확인 문구에도 명시).
  - **보는 곳:**
    - Town Status의 Journal: 최근 3일
    - Town Mode에서 아무것도 선택하지 않았을 때 "Today in town": 최신 3줄
    - Ambient 마을을 4초 안에 두 번 클릭하면 말풍선에 "Today: …". 긴 문장은 글자를 조금 줄이고, 그래도 넘치면 "…"로 자릅니다.
  - Demo Mode에서는 기록하지 않고, 일지를 보여주지도 않습니다.
  - 스모크 실행이 `journal.json` 저장도 확인합니다.
  - 일지 테스트 11개 (총 112개): 하루 1번, 상한과 이정표, 60일 보관, 문장(이름 포함, 앱 단어 없음), 같은 날 같은 문장, 계절 감지, 첫눈, 변화 감지, 활동 줄 삭제, 저장과 손상 허용.
- **로그인 시 열기** (Settings → Startup, 메뉴 "Open at Login"): `SMAppService.mainApp`을 씁니다.
  - 상태는 시스템이 관리하므로 `settings.json`에 저장하지 않고, 매번 시스템에서 읽습니다. 시스템 설정에서 바꿔도 앱으로 돌아오면 반영됩니다.
  - macOS 승인이 필요하면 안내 후 시스템 설정 → 로그인 항목을 엽니다.
  - `.app` 번들로 실행할 때만 켤 수 있습니다(`swift run`에서는 비활성).
- **동작 줄이기 존중**: 시스템 설정 → 손쉬운 사용 → 디스플레이 → 동작 줄이기를 따릅니다. 실행 중 변경도 바로 반영됩니다.
  - 켜져 있으면 끝없이 반복되는 장식 움직임을 멈춥니다: 구름, 나무 흔들림, 굴뚝 연기, 축제 깃발, 별 반짝임, 반딧불이, 선택 화살표.
  - 새 시설은 아래에서 올라오지 않고 제자리에서 나타납니다.
  - 주민·방문자의 움직임과 낮밤 페이드는 그대로입니다(마을의 생활 자체). 완전히 멈추려면 Pause Animation을 씁니다.
  - Capture Studio는 움직임을 녹화하는 도구라 이 설정을 따르지 않습니다.
- **CI** (`.github/workflows/ci.yml`): 푸시·PR마다 macOS에서 앱 타깃까지 빌드하고 `swift test`, `.app` 번들링, 스모크 실행을 합니다. Linux(`swift:6.0`)에서는 코어 테스트를 돌립니다.
  - Swift 컴파일러 경고를 PR에 주석으로 달고 요약에 개수를 적습니다(빌드는 실패시키지 않음).
  - 빌드한 `.app`(zip), 스모크 로그, 리소스 샘플을 아티팩트로 14일 보관합니다.
- `scripts/smoke-run.sh`: 번들 앱을 실행해 계속 살아 있는지 확인하고, CPU·메모리를 샘플링한 뒤 SIGTERM으로 끄고 `town.json`이 저장됐는지 확인합니다.
- `scripts/measure-resources.sh`: 실행 중인 앱의 CPU(누적 CPU 시간 기준 실제 평균)와 메모리(RSS, macOS에서는 Activity Monitor와 같은 physical footprint)를 CSV로 기록합니다. `--max-cpu`/`--max-mem`으로 목표 미달을 판정합니다.
- 성능 자가 측정: `OddlyTown --measure [초]`가 자기 CPU·메모리를 재서 요약을 출력하고 종료합니다(`ps`가 막힌 셸에서도 동작, #14 9번). `ODDLY_AMBIENT_FPS=<0–60>`으로 Ambient FPS를 바꿔 렌더링 몫을 나눠 볼 수 있고, CI가 12 FPS와 정지 상태를 30초씩 잽니다.
- `ODDLY_RENDER_STATS=1`: Ambient 마을에 SpriteKit 렌더 통계(FPS, 노드, draw call, quad)를 표시합니다. CPU가 어디서 드는지 진단하는 용도입니다.

### Fixed
- Town Mode "Today in town"에서 레벨업 줄이 빠지던 문제(#14 실기기 5번). 레벨업은 그에 따른 새 건물보다 먼저 기록되는데, 패널이 최근 3줄만 보여 줘서 Level 2 직후에는 들꽃·가로등·입주 줄만 남았습니다. 이제 짧은 목록(`JournalDay.highlights`)은 레벨업 → 다른 이정표 → 일상 순으로 고르고, 일어난 순서대로 보여 줍니다. Town Status 목록도 같은 규칙을 씁니다. 테스트 1개 추가(총 114개).
- `scripts/measure-resources.sh`: 샌드박스 셸처럼 프로세스 목록을 못 읽는 환경에서 "앱이 실행 중이 아님" 대신 그 이유를 알려 줍니다(#14 9번).
- 새 마을의 날씨가 첫 재실행 후 한 번 바뀌던 문제: `town.json`의 `createdAt`은 초 단위(ISO 8601)로 저장되는데 날씨 시드는 반올림을 써서, 생성 시각의 소수부가 0.5 이상이면 시드가 1 달라졌습니다. 시드를 내림으로 바꾸고 저장·복원 테스트를 추가했습니다(총 113개). main CI가 간헐적으로 실패하던 원인입니다.
- SIGTERM(`kill`, launchd, 스크립트)으로 종료하면 `applicationWillTerminate`를 건너뛰어 마지막 저장이 빠지던 문제. 이제 SIGTERM은 일반 종료(`NSApp.terminate`)로 처리합니다.
- `TownScene.buildDecorSlots`의 사용하지 않는 변수 경고.

### Changed
- 첫 공개 베타 준비: `v*` 태그를 올리면 Release 워크플로가 유니버설(arm64 + x86_64) 앱을 빌드해 GitHub Release에 zip으로 올립니다(ad-hoc 서명, 공증 없음). 설치 안내 [docs/INSTALL.md](docs/INSTALL.md)(영어·한국어). README 최신화, 버전 0.3.0.
- **Ambient 비트맵 렌더러 (실험, `ODDLY_AMBIENT_RENDERER=bitmap`):** 타이머 렌더러와 같은 12Hz 타이머에서 SpriteKit은 애니메이션(액션)만 진행하고, 그림은 Metal 대신 CPU가 140 × 60 아트 해상도로 합성해 `CALayer`에 nearest로 확대해 붙입니다(`ArtCompositor`). 말풍선과 태그 글자는 바뀔 때만 기기 해상도로 따로 그립니다. 실기기 비교(#14, 12-01)에서 Metal 프레임 하나당 메인 스레드 밖 비용이 약 1.1ms로 일정해서, 그 경로를 아예 빼 보는 시도입니다. 아트픽셀 단위로 그리므로 움직임은 Snap처럼 보입니다. 실기기 측정 전까지 기본값은 SKView입니다. 타이머 렌더러 코드는 시간 루프(`AmbientRenderView`)와 출력(`MetalFrameOutput`, `BitmapFrameOutput`)으로 나눴습니다.
- **`--render-check <폴더>`:** 정해진 마을 6개를 SpriteKit과 비트맵 합성기로 그려 픽셀 단위로 비교하고, 비교 PNG와 요약, 합성기 프레임당 시간을 남깁니다. CI가 매번 실행합니다.
- **Ambient 타이머 렌더러 (실험, `ODDLY_AMBIENT_RENDERER=timer`):** SpriteKit 자체 루프(`SKView`) 대신 자체 12Hz 타이머로 `SKRenderer`를 돌리고, 보이는 상태(노드 위치·텍스처·색·투명도·글자)가 직전 프레임과 같으면 그리지 않습니다. 실기기 진단(#14)에서 SKView의 디스플레이 링크가 FPS와 관계없이 화면 주사율(60Hz)마다 깨어나 약 0.8% CPU를 쓰는 것을 확인해서 만들었습니다. CI 가상 머신에서는 SKView보다 싸지 않아서, 실기기 측정 전까지 기본값은 SKView입니다. 장면·주민 행동·애니메이션 코드는 그대로입니다. `ODDLY_AMBIENT_SNAP=1`로 아트픽셀 맞춤도 시험할 수 있고, `--measure` 요약에 그린 프레임 수, 건너뛴 비율, 단계별 메인 스레드 시간이 나옵니다.
- 주민에게 1px 외곽선과 눈을 추가했습니다. Pip 셔츠는 세이지 → 청록, Juno 셔츠는 모래 → 자두색으로 바꿨습니다(잔디·길과 구분되지 않던 문제).
- 땅: 길 가장자리 자국과 잔디 하이라이트.
- CI: `actions/checkout` v4 → v7, `actions/upload-artifact` v4 → v7 (Node 20 지원 종료 경고 제거). 아티팩트 이름과 zip 형식은 그대로라 `scripts/install-ci-build.sh`는 바뀌지 않습니다.

### Verified (2026-11-26, CI run 45816224203, macOS 15 · Xcode 16.4 · Swift 6.1.2)
- Capture Studio를 포함한 앱 타깃이 Mac에서 수정 없이 빌드됩니다. Swift 컴파일러 경고 0개.
- `swift test` 80개 통과 (macOS, Linux `swift:6.0` 모두).
- 스모크 실행(일반·`--dev` 각 60초): 실행 유지, SIGTERM으로 정상 종료, `town.json` 저장 확인.
  - GitHub VM 수치(참고용): 평균 CPU 약 2.0%, physical footprint 13 MB, 60초 동안 증가 +0.2 MB 이하.

### Not verified
- Capture Studio 화면과 단축키 동작, 실기기 성능 수치(위 수치는 GPU가 없는 VM 기준).

## [0.2.0-alpha] — 2026-10-21 — Ambient Living World

### Added
- **Town Mode**: 6× 마을을 보여주는 별도 창.
  - 패널: 레벨과 진행률, 선택 정보(주민의 현재 행동, 시설 내력, 장식 자리), 장식 배치, 장식 기능 표시 여부, Back to Ambient(Esc).
  - 여는 방법: 메뉴 또는 Ambient 마을 더블클릭.
  - 열려 있는 동안 Ambient 마을은 숨고 렌더링을 멈춥니다. 닫으면 장면과 렌더러를 해제합니다.
- **장식 슬롯 4개**와 장식 8종(벤치, 화분, 표지판, 묘목, 랜턴, 새 물통, 호박밭, 버섯).
  - 장식마다 레벨 잠금이 있습니다.
  - 벤치는 주민이 앉는 자리가 되고, 랜턴은 밤에 빛납니다.
  - 어린 나무, 울타리, 들꽃, 가로등, 축제 깃발은 숨길 수 있습니다.
- **주민 행동 시스템** (`TownLife`, `ResidentBehaviorRules`).
  - 행동 9종: 산책, 둘러보기, 앉기, 일하기, 대화, 귀가, 독서, 꽃 구경, 축하.
  - 가중치 기반 결정에 시간대별 규칙, 최소 지속 시간, 연속 반복 방지가 들어 있습니다.
  - 행동이 끝날 때만 결정합니다.
- **활동 → 주민 생활 연결**: 공방에서 일하기, 꽃밭 구경, 도서관 독서, 축제 축하. 공방이 없으면 집 앞에서 일합니다.
- **세 번째 주민**(Juno, Level 3, 파란 집). 주민마다 다른 색입니다.
- **작은 이벤트 3종** (`EventScheduler`): 길고양이, 여행자(주민이 인사), 이웃 모임(축제 깃발이 있으면 축하).
  - 한 번에 하나만 일어나고, 끝난 뒤 최소 25분은 쉽니다.
  - 밤이나 마을이 보이지 않을 때는 시작하지 않습니다.
- **아트**:
  - 오두막에 굴뚝, 기와 무늬, 창가 화분, 문고리.
  - 파란 집에 다락 창과 덧창.
  - 창가 불빛 후광, 주민 프레임 11종, 고양이, 여행자, 작은 "…" 말풍선.
- **Demo Mode**:
  - 이벤트 3종과 주민 행동 8종을 즉시 실행할 수 있습니다.
  - Town Mode에서도 동작하고, Demo 중의 장식 변경은 저장하지 않습니다.
  - 화면에 `DEMO` 표시, 개발자 모드 시간 가속 중에는 `DEV ×60` 표시가 붙습니다.
- 테스트 34개 추가 (총 70개): 주민 행동, 이벤트, 장식, v0.1 데이터 마이그레이션, 두 모드의 스냅샷 일치.

### Changed
- **Ambient 기본 크기 420×180 → 280×120** (2배 정수 배율). 크기 설정은 2×~6× 정수 단계로만 바꿀 수 있습니다.
- Ambient 렌더링 15 → 12 FPS.
- 텍스처를 공유 캐시에서 한 번만 생성합니다 (`TownArt.cached`).
- `TownState` 스키마 v2(`decor` 추가), `AppSettings` 스키마 v2.
- 마을 초기화(Reset Town) 시 장식 배치는 유지합니다.

### Migration
- v0.1 `town.json`은 그대로 읽힙니다. 기본 장식(벤치, 화분)이 추가되고, 다음 저장 때 v2로 기록됩니다.
- v0.1 `settings.json`의 너비가 v0.1 기본값 420이면 280으로 바뀝니다. 다른 너비는 가장 가까운 정수 배율로 맞춰지고, 나머지 설정은 그대로 유지됩니다.

### Fixed
- (테스트로 발견) 대화 상대가 없을 때 "대화"를 고르면 `idle`로 대체되면서 연속 반복 방지 규칙을 우회하던 문제.

### Not yet verified
- **v0.2 macOS 앱 타깃의 컴파일과 실행** (Linux에서 작성됨).
- Mac에서의 `swift test`, 수동 시나리오 7개, CPU·메모리 측정.

## [0.1.0-alpha] — 2026-10-21

### Fixed
- macOS에서 `CGRect` 기하 속성(`minX` 등)을 찾지 못하던 문제: `OverlayLayout`에 `import CoreGraphics` 추가 (Linux Foundation과의 차이).
- Demo 낮·밤 순환 토글의 배타적 접근(Exclusivity) 위반 컴파일 오류.
- Command Line Tools 환경에서 `swift test`가 XCTest를 찾지 못하던 문제: 테스트를 Swift Testing으로 이전.

### Verified
- Apple Silicon Mac (Command Line Tools, macOS 27 SDK)에서 `swift run OddlyTown` 빌드 및 실행.
- 같은 환경에서 `swift test` 36개 통과 (7개 스위트).

### Added
- Swift Package: `OddlyTownCore` (Foundation 전용) + `OddlyTown` macOS 앱 타깃(macOS에서만 활성).
- `scripts/build-app.sh`: `build/Oddly Town.app` 생성, ad-hoc 서명.
- `scripts/test-core-docker.sh`: 공식 Swift 이미지로 Linux에서 코어 테스트.
- `scripts/render-art-preview.py`: Xcode 없이 픽셀아트·배치 미리보기.
- 투명 오버레이 패널 (non-activating, 클릭 통과, 창 레벨, Spaces/전체 화면 옵션, 드래그 이동).
- 메뉴 막대 메뉴: Show/Hide, Pause/Resume, Click-through, Activity Tracking, Town Status, Reset Window Position, Settings, Quit, (개발자) Developer.
- SpriteKit 마을: ASCII 픽셀맵 원본 아트, 주민 2명, 구름, 나무 흔들림, 연기, 깃발, 별, 해/달.
- 낮·밤 4단계 색조와 조명, 23~5시 집 소등.
- 성장 엔진: 3단계(2h/6h), 하루 3시간 상한, 레벨별 시설.
- 활동 감지(옵트인, 동의 대화상자): 번들 ID → 5개 카테고리, 이벤트 기반, 자리 비움 5분 제외, 구간 상한 180초.
- 카테고리별 시설: 공방(Development), 꽃밭·이젤(Creative), 도서관(Productivity), 축제 깃발(Entertainment).
- 로컬 JSON 저장/복원, 손상 파일 백업 후 복구, 관대한 필드 디코딩.
- SwiftUI 상태 창·설정 창, 활동 기록/마을 초기화.
- 개발자 모드(`--dev` / `ODDLY_DEV=1`): 별도 데이터 폴더, 5초 틱, 시간 배속, Demo Mode(저장 안 됨).
- 테스트 36개: 성장, 일일 상한, 카테고리 규칙, 분류기, 누적기, 저장/복구, 설정, 레이아웃, 낮·밤, 통합 시뮬레이션.

### Not yet verified
- 수동 테스트 체크리스트, `.app` 번들 빌드.
- 성능 목표 수치.
