# Oddly Town

[![CI](https://github.com/aquariusmin/oddly-town/actions/workflows/ci.yml/badge.svg)](https://github.com/aquariusmin/oddly-town/actions/workflows/ci.yml)

> 컴퓨터를 쓰는 동안 화면 한쪽에서 작은 마을이 조용히 살아 움직이고, 시간과 사용 패턴에 따라 조금씩 자라는 macOS 메뉴 막대 앱.
> **Less Distraction, More Life.**

**버전:** 0.3.0-beta · **플랫폼:** macOS 14+ (Apple Silicon·Intel) · **상태:** 베타. 실기기(M2)에서 CPU 평균 0.93–0.95%·메모리 약 18MB 확인, macOS CI에서 테스트 151개·스모크 실행 통과 ([알려진 문제](#알려진-문제--미검증-사항))

**[⬇ 내려받기 (최신 릴리스)](https://github.com/aquariusmin/oddly-town/releases)** · [설치 안내 / Install guide](docs/INSTALL.md) · [소개 페이지](https://www.abovemin.com/oddly-town)

아직 Apple 공증 전 베타라서, 처음 한 번은 "그래도 열기"를 눌러 주셔야 해요.

**[☕ Ko-fi로 후원하기](https://ko-fi.com/oddlytown)**

후원해 주시면 먼저 Apple 개발자 등록($99/년)에 쓸게요. 등록이 되면 "그래도 열기" 없이 바로 열리는 공증된 정식 앱을 낼 수 있습니다(공개 베타 → Apple 개발자 등록 → 정식 앱 출시).

![에셋 프리뷰](docs/art-preview.png)

*위 이미지는 `scripts/render-art-preview.py`로 픽셀맵을 렌더링한 **에셋 프리뷰**(Ambient Mode 기본 크기 280×120)이며 실제 앱 스크린샷이 아닙니다. 좌상: Level 1 / 우상: Level 3 + 모든 활동 시설 / 좌하: 밤 / 우하: Level 3 (활동 시설 없음).*

![계절 프리뷰](docs/season-preview.png)

*계절 프리뷰(같은 스크립트): 위 봄·여름·가을 / 아래 겨울·겨울 밤·겨울 Level 1.*

![테마 프리뷰](docs/theme-preview.png)

*마을 테마 프리뷰(`scripts/render-theme-preview.py`): Level 4–10에서 마을 뒤에 서는 테마 블록, 섞인 마을, 11개 테마의 Level 10.*

---

## 두 가지 모드

| | **Ambient Mode** (기본) | **Town Mode** |
|---|---|---|
| 모습 | 화면 모서리의 작은 투명 마을 (기본 280×120pt, 2배 픽셀) | 일반 macOS 창 (840×360 마을, 6배 픽셀) + 아래 정보 패널 |
| 여는 방법 | 앱 실행 시 자동 | 메뉴 막대 **Open Town Mode…** 또는 마을 **더블클릭** |
| 조작 | 필요 없음. 클릭 → 레벨 말풍선, 드래그 → 이동 | 주민·건물·장식 자리 클릭 → 정보, 장식 배치, 장식 표시 여부 |
| 포커스 | 다른 앱의 키보드 포커스를 가져가지 않음 | 일반 창처럼 활성화됨 |
| 리소스 | 12 FPS, 가려지거나 숨기면 렌더링 정지 | 20 FPS, **열려 있는 동안만** 존재. 닫으면 장면과 렌더러를 해제 |

Town Mode가 열려 있는 동안 Ambient 마을은 잠깐 숨고 렌더링도 멈춰요. 같은 마을을 두 번 그릴 필요는 없으니까요. **Back to Ambient**(또는 창 닫기, Esc)로 돌아갑니다. 두 모드는 같은 스냅샷(`TownSnapshot.make`)을 그리므로 레벨·시설·장식이 항상 같습니다. 다만 주민이 그 순간 어디 있었는지는 저장하지 않아요. 그래서 모드를 바꾸면 주민은 자연스러운 행동부터 다시 시작합니다.

## 주요 기능

- **살아 있는 주민 (최대 3명: Mori, Pip, Juno)**
  - 행동: 산책, 둘러보기, 벤치에 앉기, 일하기, 대화, 귀가.
  - 시설이 있으면 행동이 더 생깁니다: 공방 → 일하기, 꽃밭 → 꽃 구경, 도서관 → 독서, 축제 깃발 → 축하.
  - 행동은 가중치 기반 상태 머신(`TownLife`)이 정합니다. 결정은 행동이 끝날 때만 내려서 10~60초 간격이고, 같은 행동을 연달아 하지 않습니다.
  - 저녁에는 집으로 돌아가고, 밤에는 대부분 집 안에 있으며, 23시 이후에는 모두 집에 있습니다.
- **작은 이벤트 3종**: 길고양이, 여행자(주민 한 명이 인사하러 감), 이웃 모임.
  - 한 번에 하나만 일어나고, 끝난 뒤 최소 25분은 아무 일도 없습니다. 평균 약 30분에 한 번입니다.
  - 밤이나 마을이 안 보일 때는 시작하지 않습니다. 놓쳐도 손해 보는 건 없어요.
- **마을 일지**: 마을을 보고 있지 않을 때 있었던 일을 하루 몇 줄로 남깁니다.
  - 예: "A stray cat napped by the mailbox for a while." / "Pip and Juno stopped to talk." / "First snow of the winter!"
  - 기록하는 것: 이벤트, 주민 대화(같은 짝은 하루 한 번), 비·눈, 레벨업, 새 건물·주민, 새 계절.
  - 평범한 일은 하루 6줄까지만 남기고, 레벨업 같은 이정표는 항상 남깁니다. 최근 60일만 보관합니다.
  - 보는 곳: Town Status의 Journal, Town Mode에서 아무것도 선택하지 않았을 때의 "Today in town", Ambient 마을을 4초 안에 두 번 클릭할 때의 말풍선.
  - Demo Mode에서는 기록하지 않습니다.
- **Town Mode 꾸미기**: 앞줄 장식 자리 4곳에 벤치, 화분, 표지판, 묘목, 랜턴, 새 물통, 호박밭, 버섯을 배치합니다.
  - 장식마다 필요한 레벨이 있습니다(Lv 1~3).
  - 벤치를 놓으면 주민이 그곳에 앉고, 랜턴은 밤에 빛납니다.
  - 울타리, 들꽃, 가로등, 어린 나무, 축제 깃발은 숨길 수 있습니다. 어린 나무를 숨기고 묘목을 다른 자리에 두면 "나무를 옮긴" 효과가 납니다.
  - 배치는 저장돼서 다시 켜도 그대로 있습니다.
- **10단계 성장**: 앱 실행 시간 기준입니다.
  - Level 2(누적 2시간): 나무·울타리·꽃·가로등·이웃.
  - Level 3(누적 6시간): 파란 지붕 집·우물·세 번째 이웃.
  - Level 4–10(누적 15–280시간): 레벨마다 마을 뒤편에 건물 블록이 하나씩 섭니다. 설계: [docs/DESIGN-TOWN-THEMES.md](docs/DESIGN-TOWN-THEMES.md).
    - **테마:** 그 레벨 동안 가장 많이 쓴 앱 종류로 정해집니다. 업무 앱은 메트로폴리스(Level 10에는 맨해튼 같은 스카이라인), 메신저는 항구, 게임은 해변 유원지 등 11가지입니다. 브라우저는 세지 않고, 뚜렷한 앞선 종류가 없거나 활동 감지가 꺼져 있으면 농촌입니다.
    - **직접 고르기:** Settings → Activity → **Next buildings**에서 테마를 고르면 다음 블록부터 그 테마로 짓습니다. 이미 지은 블록은 그대로입니다.
    - **랜드마크:** 같은 테마 블록이 5개가 되면 그 테마의 랜드마크(등대, 관람차, 풍차 …)가 가운데 섭니다.
    - **길 끝의 장소:** 블록이 가장 많은 테마의 장소(버스 정류장, 선착장, 닭장 …)가 큰길에서 갈라지는 샛길 끝에 생기고, 주민이 가끔 걸어가 머뭅니다.
    - **경계:** 다른 테마끼리 맞닿는 곳에는 측백나무가 섭니다. 그래서 테마가 섞여도 한 마을처럼 보여요.
    - **공사장:** 다음 레벨이 절반쯤 되면 다음 블록 자리에 공사장이 서고, Town Status가 어디에 무엇이 생길지 알려줍니다.
  - 하루 최대 3시간까지만 반영합니다. 오래 켜두라고 부추기고 싶지는 않았어요.
- **활동 기반 변화 (선택, 기본 꺼짐)**: 전면 앱을 5개 카테고리와 12개 종류(개발, 디자인, 영상, 음악, 메신저, 게임 …)로 분류하고 추정 시간을 누적합니다. 종류는 Level 4부터의 테마를 정하고, 카테고리는 아래 시설을 엽니다. 건물만 생기는 게 아니라 주민 생활도 같이 달라져요.
  | 카테고리 | 마을 변화 (각 45분, 최소 레벨) | 주민 행동 |
  |---|---|---|
  | Development | 굴뚝 연기 나는 공방 (Lv 2) | 공방에서 망치질 (공방이 없으면 집 앞에서) |
  | Creative | 꽃밭과 이젤 (Lv 1) | 꽃밭에 쪼그려 앉아 구경 |
  | Productivity | 작은 도서관 (Lv 2) | 도서관 앞에서 독서 |
  | Entertainment | 마을을 가로지르는 축제 깃발 (Lv 1) | 광장에서 축하, 모임 이벤트가 축제로 |
  | Other | 일반 성장에만 반영 | — |
- **계절**: 실제 달력을 따릅니다(봄 3–5월, 여름 6–8월, 가을 9–11월, 겨울 12–2월).
  - 봄에는 나무에 분홍 꽃과 길가의 튤립, 여름에는 해바라기와 데이지, 가을에는 단풍과 마른 풀, 겨울에는 눈 덮인 땅과 지붕·나무 위의 눈이 보입니다.
  - 남반구는 시간대로 추정합니다. Settings → Seasons에서 북반구·남반구를 고르거나 끌 수 있습니다(끄면 늘 여름).
  - 계절은 날짜로 계산하니까 따로 저장하지 않습니다.
- **날씨**: 대략 5일에 하루, 2–5시간 동안 비가 옵니다(겨울에는 눈).
  - 비가 오면 마을이 흐려지고, 밖에 있는 주민은 노란 우산을 씁니다. 집 안에도 더 오래 있어요.
  - 눈이 오는 날은 비보다 덜 들어가고, 겨울 저녁에는 일찍 귀가합니다.
  - 비에는 이벤트가 시작되지 않고, 눈에는 길고양이만 나오지 않습니다.
  - 날씨는 날짜·계절·마을마다 다른 시드로 정해지고 저장하지 않습니다. 같은 시각이면 두 모드가 같은 날씨를 보여줍니다.
  - 동작 줄이기가 켜져 있으면 빗방울·눈송이는 숨기고, 흐린 색조와 우산만 남깁니다.
- **낮·밤**: 새벽/낮/해질녘/밤 색조가 있고, 저녁에 창문·창가 불빛·가로등·랜턴이 켜집니다. 23시 이후에는 집 불이 꺼집니다. Town Mode에서는 하늘색도 함께 바뀝니다.
- **로그인 시 열기**: Settings → Startup 또는 메뉴의 **Open at Login**. 깜빡하고 안 켜도 마을은 계속 자랍니다. 기본은 꺼짐이고, 상태는 macOS 로그인 항목에 있습니다.
- **동작 줄이기 존중**: 시스템의 "동작 줄이기"가 켜져 있으면 구름·나무·연기·깃발·별·반딧불이의 반복 움직임을 멈춥니다. 주민은 계속 생활합니다.
- **Capture Studio (개발자 전용)**: 홍보 영상 녹화용 창. UI 없이 정수 배율(2×/3×/4×, 클로즈업 1–4×)로 마을만 보여주고, 레벨·낮밤·주민 행동·장식을 단축키로 즉시 바꿉니다. 사용법은 [docs/CAPTURE.md](docs/CAPTURE.md).
- **Demo Mode (개발자 전용)**: Town Mode, 레벨, 낮·밤, 활동 시설, 이벤트, 주민 행동을 즉시 전환합니다.
  - 메모리에서만 동작하고 저장되지 않습니다. Demo 중의 장식 변경도 저장되지 않습니다.
  - 화면 모서리에 **DEMO** 표시가 붙습니다. 개발자 모드의 시간 가속 중에는 **DEV ×60** 표시가 붙어서 녹화 영상이 실제 진행과 구분됩니다.

## 조작 방법

| 하고 싶은 것 | 방법 |
|---|---|
| 레벨 확인 | 마을 클릭 → 말풍선 / 메뉴 막대 첫 줄 / Town Status… |
| 자세히 보기·꾸미기 | 마을 더블클릭 또는 **Open Town Mode…** |
| 창 옮기기 | 마을 드래그 (클릭 통과 중에는 메뉴의 Reset Window Position 또는 설정 사용) |
| 크기 바꾸기 | Settings → Size (2×~6×, 280~840pt. 픽셀이 흐려지지 않도록 정수 배율만) |
| 마우스가 마을을 지나 아래 앱을 클릭 | **Click-through** 켜기 (메뉴/설정) |
| 잠시 멈추기 / 숨기기 | Pause Animation / Hide Town |
| 로그인할 때 자동 실행 | Settings → Startup → Open at login / 메뉴 **Open at Login** (`.app`으로 실행할 때만) |
| 전체 화면 앱 위에도 표시 | Settings → "Also show over full-screen apps" (기본 꺼짐) |

투명한 영역의 클릭만 아래 앱으로 넘기는 기능은 v0.2에서 만들지 않았습니다. 그러려면 마우스 위치를 계속 확인하는 폴링이나 전역 이벤트 모니터가 필요한데요. 그건 "가볍게 켜두는 앱"이라는 원칙이랑 안 맞더라구요. 대신 기본 창을 280×120으로 줄였고, 원래 있던 **Click-through** 모드는 그대로 뒀습니다. macOS가 투명 픽셀 클릭을 알아서 통과시키는지는 실기기에서 확인해 봐야 합니다([docs/TESTING.md](docs/TESTING.md)).

## 리소스 사용

오래 켜두는 앱이라서 아래 원칙을 지키면서 만들었어요. 측정 방법은 [docs/TESTING.md](docs/TESTING.md)에 있습니다.

**실측 (Apple M2, macOS 27.2, 기본 크기·12 FPS, 180초 평균, 2026-12-05):** CPU **0.93%**(낮) / **0.95%**(겨울 밤), 메모리 약 **18MB**. 같은 장면을 SpriteKit 자체 루프로 그렸을 때는 3.21%였어요.

- **렌더링:** Ambient 12 FPS, Town Mode 20 FPS. Ambient는 Metal 없이 CPU가 140×60 아트 해상도로 합성해 확대하는 **비트맵 렌더러**로 그리고, 직전 프레임과 같으면 그리지 않습니다. 문제가 있으면 `defaults write com.oddlytown.OddlyTown OTAmbientRenderer skview`로 예전 방식으로 돌아갑니다. 숨김·일시정지·가려짐·디스플레이 잠자기·Town Mode 열림 상태에서는 Ambient 렌더 루프가 멈춥니다.
- **노드와 텍스처:** 노드는 시작할 때 한 번만 만듭니다(주민, 고양이, 여행자, 장식 32개 포함). 텍스처는 공유 캐시에서 한 번만 생성하므로 Town Mode를 열어도 다시 만들지 않습니다.
- **행동 결정:** 주민 행동은 행동이 끝날 때만 결정합니다. 매 프레임 실행하는 로직(`update(_:)`)이 없습니다.
- **타이머:** 성장·이벤트 틱은 60초 1개입니다. Town Mode 선택 정보 갱신(2초)과 Demo 순환(5초)은 해당 기능을 쓰는 동안만 돕니다.
- **활동 감지:** 이벤트 기반으로, 폴링하지 않습니다.

## 개인정보

- 활동 감지는 사용자가 동의해야만 켜집니다. 처음 실행하면 Welcome 창에서 무엇을 수집하는지 설명하고, 활동 감지와 로그인 시 자동 실행은 체크된 상태로 보여 줘요. **Start the Town**을 누르기 전에는 아무것도 기록하지 않습니다. 체크를 풀고 시작하면 그 기능은 꺼진 채로 시작하고, 나중에 Settings에서 언제든 바꿀 수 있어요.
- 저장하는 건 카테고리·종류별 총 시간뿐입니다. 앱 이름·창 제목·URL·문서·키 입력·화면은 읽지도, 저장하지도 않아요.
- 쓰는 API는 두 가지뿐이고, Accessibility·Screen Recording·Input Monitoring 권한은 요청하지 않습니다.
  - `NSWorkspace` 전면 앱 알림
  - "마지막 입력 후 경과 초"(`CGEventSource.secondsSinceLastEventType`): 5분 이상 자리 비움을 판정하는 데만 씁니다.
- 네트워크 코드는 없어요. 데이터는 `~/Library/Application Support/OddlyTown/`에만 저장합니다.
- 설정 창에서 활동 기록 초기화와 마을 초기화를 할 수 있습니다. 마을을 초기화해도 장식 배치는 유지됩니다.
- 마을 일지(`journal.json`)에는 앱 이름이나 활동 카테고리를 적지 않습니다. 활동으로 생긴 건물도 "A workshop opened."처럼 마을 안에서 일어난 일로만 써요. 활동 기록을 초기화하면 그 건물에 대한 일지 줄도 지워지고, 마을을 초기화하면 일지 전체가 지워집니다.

## v0.1에서 업그레이드

- v0.1의 `town.json`(성장·활동 기록)은 그대로 읽힙니다. 처음 저장할 때 스키마 v2로 바뀌고, 기본 장식(벤치, 화분)이 추가됩니다.
- `settings.json`의 다른 선택(위치, 클릭 통과, 활동 감지 등)은 그대로 유지됩니다. 단, v0.1 기본값이던 창 너비 420은 새 기본값 280으로 바뀝니다. 다른 너비는 가장 가까운 정수 배율(280/420/560/700/840)로 맞춰집니다.
- 이 두 가지는 회귀 테스트(`MigrationTests`)로 고정되어 있습니다.

## 기술 스택

Swift 5.9+ · AppKit(오버레이 패널, 메뉴 막대, Town Mode 창) · SpriteKit(렌더링) · SwiftUI(상태·설정·Town Mode 패널) · Foundation `Codable` + JSON 파일 저장. 외부 의존성 없음.

Xcode 프로젝트 대신 Swift Package를 씁니다. Command Line Tools만 있어도 빌드되고, Xcode에서 `Package.swift`를 바로 열어도 됩니다.

## 설치

**내려받기:** [릴리스](https://github.com/aquariusmin/oddly-town/releases)에서 zip을 받아 응용 프로그램 폴더로 옮기고, [설치 안내](docs/INSTALL.md)대로 처음 한 번 "그래도 열기"를 누릅니다. 릴리스는 `v*` 태그를 올리면 [Release 워크플로](.github/workflows/release.yml)가 GitHub 서버에서 빌드합니다(arm64 + x86_64, ad-hoc 서명, 공증 없음).

## 소스에서 빌드하고 실행 (Mac)

요구 사항: macOS 14 이상, Xcode 15 이상 **또는** Command Line Tools(Swift 6 툴체인 권장: 테스트가 Swift Testing을 사용).

```bash
git clone https://github.com/aquariusmin/oddly-town.git && cd oddly-town

swift run OddlyTown                  # 바로 실행 (Dock 아이콘 없음)
scripts/build-app.sh                 # → build/Oddly Town.app
open "build/Oddly Town.app"

# 개발자 모드 (Developer 메뉴 + Demo Mode, 별도 데이터 폴더, 5초 틱, 시간 60배속)
swift run OddlyTown --dev
ODDLY_DEV=1 ODDLY_TIME_SCALE=120 swift run OddlyTown
```

메뉴 막대의 집 아이콘으로 모든 기능을 제어합니다. 종료는 **Quit Oddly Town**.

## 테스트

```bash
swift test                       # Mac
scripts/test-core-docker.sh      # Linux/Docker (공식 swift:6.0 이미지, 코어만)

scripts/build-app.sh && scripts/smoke-run.sh -l dev -- --dev   # 실행 → 60초 샘플링 → 종료 → 저장 확인
scripts/measure-resources.sh -d 1800 -o ambient.csv            # 실행 중인 앱의 CPU·메모리 기록
scripts/install-ci-build.sh                                    # Mac: CI가 빌드한 최신 main 앱을 /Applications에 설치
```

실기기에서 새 기능을 확인하려면 [docs/TESTING.md의 "빠른 확인"](docs/TESTING.md#실기기-빠른-확인--unreleased-약-15분) 표를 따르세요.

**CI** (GitHub Actions)는 푸시와 PR마다 다음을 실행합니다.
- macOS: 앱 타깃까지 빌드, `swift test`, `.app` 번들링, 스모크 실행(일반·개발자 모드 각 60초), 렌더러별 `--measure`, `--render-check`(비트맵 합성 vs SpriteKit 픽셀 비교).
- Linux: 코어 테스트.

덕분에 Linux에서 쓴 앱 코드가 Mac에서 컴파일되는지 바로 알 수 있어요. 빌드한 `.app`은 실행 결과의 아티팩트에서 받을 수 있습니다. 스모크 실행의 CPU·메모리 수치는 GitHub VM에서 잰 거라서 회귀를 찾을 때만 봅니다.

`OddlyTownCore`는 Foundation만 사용하므로 Linux에서도 테스트됩니다. 대상은 성장 엔진, 분류기, 누적기, 주민 행동, 이벤트, 장식, 저장·마이그레이션, 레이아웃입니다. 테스트는 XCTest 말고 **Swift Testing**으로 썼습니다. XCTest는 Xcode 앱에만 들어 있어서 Command Line Tools 환경에서는 못 쓰거든요. UI·시스템 통합은 [docs/TESTING.md](docs/TESTING.md)의 수동 체크리스트로 확인합니다.

## 개발 환경

| 환경 | v0.1 | v0.2 | Unreleased |
|---|---|---|---|
| Apple Silicon Mac, Command Line Tools (macOS 27 SDK) | 빌드·실행 확인, `swift test` 36개 통과 | `swift build` 성공, `swift test` **70개 통과** (12개 스위트) | — |
| GitHub macOS CI (Xcode 16.4, Swift 6.1) | — | — | 앱 빌드 경고 0, `swift test` **151개 통과**, 스모크 실행 통과 |
| Linux (WSL2) + Docker `swift:6.0-jammy` | 코어 테스트 36개 통과 | 코어 테스트 **70개 통과** | 코어 테스트 **151개 통과** |
| Apple M2, macOS 27.2.1 (실기기) | — | — | CPU 0.93–0.95%, 메모리 약 18MB, 테마·계절·일지 화면 확인 ([#14](https://github.com/aquariusmin/oddly-town/issues/14)) |

v0.2 코드는 Linux에서 썼는데, Mac에서 하나도 안 고치고 첫 빌드에 성공했어요. 그때 컴파일러 경고는 안 쓰는 변수 1건(`TownScene.swift`의 `index`)뿐이었고 지금은 고쳤습니다. 그 뒤로 나오는 경고는 CI가 PR에 표시해 줍니다.

빌드 중에 `ld: warning: search path ... not found` 경고가 뜰 수 있는데요. Command Line Tools 환경이라 나오는 거라 무시하셔도 됩니다.

## 알려진 문제 / 미검증 사항

- 아직 Apple 공증 전입니다. 처음 열 때 "그래도 열기"를 눌러야 해요([설치 안내](docs/INSTALL.md)). 유료 Apple Developer 계정이 생기면 Developer ID 서명·공증으로 바꿀 거예요.
- 실기기로 확인한 건 Apple M2 한 대뿐입니다. Intel Mac, 외장 모니터, 장시간(며칠) 켜두기는 아직 못 해 봤어요. 실기기 결과는 [#14](https://github.com/aquariusmin/oddly-town/issues/14)에 모읍니다.
- 비트맵 렌더러는 아트픽셀 단위로 그려서 주민 움직임이 한 픽셀씩 끊겨 보여요. 비트맵 합성과 SpriteKit 결과는 주민 위치 1px 차이(최대 0.48% 픽셀)를 빼면 같습니다.
- 다음 블록 예고와 실제 공사장이 같은 상태로 이어지는지, 실행 중에 동작 줄이기를 바꾸면 바로 반영되는지는 아직 실기기에서 못 봤습니다.
- 투명 영역만 클릭 통과하는 기능 없음 (위 "조작 방법" 참고).
- 모드를 바꾸면 주민 위치가 이어지지 않습니다 (의도된 단순화).
- 앱별 분류를 고치는 UI는 없습니다. `settings.json`의 `kindOverrides`·`categoryOverrides`를 직접 수정해야 해요.
- 번들 ID `com.oddlytown.OddlyTown`은 임시값입니다.

## 향후 계획

[ROADMAP.md](ROADMAP.md) 참고. 구조와 데이터 흐름은 [ARCHITECTURE.md](ARCHITECTURE.md), 변경 내역은 [CHANGELOG.md](CHANGELOG.md).
