# Roadmap

## v0.1.0-alpha

- [x] Swift Package 구조 (Core 라이브러리 + macOS 앱 타깃), `.app` 번들 스크립트
- [x] 투명 non-activating 오버레이, 메뉴 막대 전용 실행
- [x] 창 크기·위치·클릭 통과·창 레벨·전체 화면 표시 옵션
- [x] 픽셀아트 마을, 기본 애니메이션, 낮·밤
- [x] 3단계 시간 기반 성장 + 일일 상한(3시간), 저장/복원/손상 복구
- [x] 전면 앱 감지(옵트인) → 5개 카테고리 → 4개 카테고리별 시설
- [x] 개발자 모드 + Demo Mode
- [x] Mac에서 빌드·실행, `swift test` 36개 통과

## v0.2.0-alpha — Ambient Living World (현재)

- [x] Compact Ambient Mode: 기본 280×120, 정수 배율(2~6×), 12 FPS
- [x] Town Mode: 별도 창(6×), 성장 정보, 선택 정보, 메뉴·더블클릭으로 열기, 닫으면 자원 해제
- [x] 장식 슬롯 4개 + 장식 8종(레벨 잠금) + 장식 기능 숨기기, 저장·복원
- [x] 주민 행동 FSM: 산책, 둘러보기, 앉기, 일하기, 대화, 귀가 + 독서, 꽃 구경, 축하
- [x] 시간대별 행동(저녁 귀가, 밤 실내), 최소 지속 시간, 연속 반복 방지
- [x] 활동 카테고리 → 시설 → 주민 행동 연결 (4개 카테고리 모두)
- [x] 작은 이벤트 3종(고양이, 여행자, 모임), 동시 발생·빈도 제한
- [x] 집 디테일, 파란 집 개성, 창가 불빛, 랜턴, 주민 3명(서로 다른 색)
- [x] 텍스처 캐시, 스키마 v2 + v1 마이그레이션
- [x] Demo Mode: Town Mode, 이벤트, 주민 행동 즉시 전환, DEMO/DEV 표시
- [x] Core 테스트 70개 (Linux Docker 통과)
- [x] Mac에서 v0.2 빌드 (수정 없이 첫 빌드 성공, 경고 1건 수정)
- [x] Mac에서 `swift test` 70개 통과 확인
- [ ] 수동 시나리오 7개 확인 ([docs/TESTING.md](docs/TESTING.md))
- [ ] CPU·메모리 측정 및 기록

## 다음 (Capture Studio + 검증 기반)

- [x] macOS CI: 앱 타깃 빌드, 테스트, 번들링, 스모크 실행, 경고 주석 (`.github/workflows/ci.yml`)
- [x] 스모크 실행·리소스 측정 스크립트 (`scripts/smoke-run.sh`, `scripts/measure-resources.sh`)
- [x] 첫 CI 실행으로 Capture Studio 포함 앱 타깃의 Mac 빌드 확인 (경고 0, 테스트 80개, 스모크 통과)
- [ ] 실기기에서 상태별 CPU·메모리 측정 후 기록 (`scripts/measure-resources.sh`)
- [x] 로그인 시 자동 실행 (`SMAppService.mainApp`)
- [x] 접근성: "동작 줄이기" 설정 존중 (장식 반복 움직임 정지)
- [ ] 위 두 기능 실기기 확인 ([docs/TESTING.md](docs/TESTING.md))

## v0.3 — 계절·날씨·마을 일지 ([설계](docs/DESIGN-SEASONS-JOURNAL.md))

- [x] 4a 계절: 달력·반구·설정, 가을·겨울(+봄) 아트, Demo/Capture 전환, 테스트
- [ ] 4a 실기기 확인
- [x] 4b 날씨(비·눈), 입자, 주민 행동 보정
- [ ] 4b 실기기 확인
- [x] 4c 마을 일지 (`journal.json`, Town Mode 패널, Town Status, 말풍선)
- [ ] 4c 실기기 확인
- [ ] 4d 봄·여름 아트 다듬기

## v0.3 후보

- 지형 높이 축소 (잔디/흙 17px → 12px 수준, 좌표 재배치 필요)
- 투명 영역 클릭 통과 (실기기에서 macOS 기본 동작 확인 후, 필요하면 저비용 방식 검토)
- 모드 전환 시 주민 위치·행동 이어받기
- 장식 자리 늘리기 또는 시설 위치 선택(제한된 후보 위치 중에서)
- 앱별 분류 수정 UI
- 이벤트 추가(새 떼, 우편 배달부)
- 접근성: VoiceOver 상태 설명
- 마을 스냅샷 이미지 내보내기 (릴스/공유용, Demo 표시 유지)
- 정식 픽셀아트 에셋 교체 (PNG 오버라이드 경로 활용)
- Level 4 이상

## 출시 전 해결해야 할 문제

- 실제 기기 성능 수치 확보 및 목표 미달 시 단순화
- 장시간(24시간+) 실행 안정성, 메모리 증가 여부
- 잠자기/깨우기, 사용자 전환, 디스플레이 연결 변경 시 동작
- 전체 화면·Stage Manager·Mission Control과의 상호작용
- 코드 서명(Developer ID) + 공증, 정식 번들 ID, 앱 아이콘
- Intel Mac 확인 (`UNIVERSAL=1 scripts/build-app.sh`)
- 유료 꾸미기 콘텐츠를 위한 아이템 데이터 구조 (`DecorItem` 확장 방향 검토, 인앱결제 자체는 범위 밖)
