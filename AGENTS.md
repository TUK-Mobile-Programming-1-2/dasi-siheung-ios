# AGENTS.md — dasi-siheung-ios

## 프로젝트 개요

시흥시 유휴 상가를 팝업·전시·체험 등 단기 활동과 연결하는 **다시, 시흥**의 SwiftUI iOS 앱입니다. Android 앱(`dasi-siheung-android`)의 화면 흐름과 기능을 옮긴 프로젝트이며, 운영 Spring Boot 백엔드(`DasiSiheung/Core/Config/AppConfig.swift`, `DASI_API_BASE_URL` 환경변수로 재정의 가능)와 REST API로 통신합니다.

- **환경**: Swift 5.0 · SwiftUI · iOS 17.0+ (`DasiSiheung.xcodeproj`)
- **서드파티 의존성**: 없음(`SwiftUI`, `MapKit`, `PhotosUI`, `Foundation`, `Security`, `CoreLocation`, `Observation` 등 Apple 표준 프레임워크만 사용)
- **역할별 범위**: 이용자(창작자 — 공간 탐색·지도·신청·가격 협의·동네생활·내 활동), 공간 제공자(공간 등록·수정·받은 신청 검토·후기 답글), 공통(인증·1:1 채팅·알림함·신고·차단·문의·FAQ·설정)

## 구조와 의존 방향

```text
DasiSiheung/
├── App/                      # 진입점(DasiSiheungApp), RootView, AppServices(Composition Root), Routing/Router
├── Core/
│   ├── Config/               # AppConfig(서버 URL), LegalConfig(법적 문서 URL·문의 이메일 검증)
│   ├── Domain/               # 공용 도메인(AccountRole, Session)
│   ├── Infrastructure/       # Network(APIClient·Endpoints·HTTPTransport), Storage(KeychainStore·AccountStateCleaner), DTOs
│   └── DesignSystem/         # DsTheme, DsTypography, DsIcons, Components/Ds*
├── Features/                 # Auth · Explore · Community · Activity · Provider · Common
│   └── <Feature>/
│       ├── Domain/           # 엔티티·값 타입·규칙·검증·드래프트 (순수 Swift)
│       ├── Application/      # ViewModel·상태 모델·서비스 프로토콜 (SwiftUI import 금지)
│       ├── Infrastructure/   # Live*Service·저장소 (Auth, Activity, Community, Common에 존재)
│       └── Presentation/     # SwiftUI View
└── Resources/                # Assets.xcassets, AppIcon.icon
DasiSiheungTests/             # XCTest 단위 테스트 (152개, 실서버 요청 없음)
DasiSiheungUITests/           # XCUITest UI 스모크 테스트 (LiveSmokeTests 3개, 실서버 조회 전용)
```

- **목표 의존 방향**: `Presentation → Application → Domain`, `Infrastructure → Application`(프로토콜 구현). 서비스 구현체는 `DasiSiheung/App/AppServices.swift`에서 조립하고, 서비스는 `APIClient`를 주입받습니다.
- **현재 예외**: `Explore`와 `Provider`는 `Infrastructure/` 폴더 없이 `Application/` 및 일부 `Presentation/`에서 `APIClient`와 `Endpoints`를 직접 호출합니다. (`graphify` 코드 그래프 기준 순환 import는 없으며, 핵심 허브는 `Endpoint`·`Endpoints`·`APIClient`, `Ds*`, `AppState`·`ExploreState`·`ProviderModel`·`AccountRole`입니다.)

## 설치·빌드·테스트·린트 명령

별도 패키지 설치 단계는 없습니다.

### 실행해 확인한 명령

```sh
# 사용 가능한 iOS 시뮬레이터 및 OS 런타임 확인
xcrun simctl list devices available

# Debug 시뮬레이터 빌드 (성공 확인)
xcodebuild -project DasiSiheung.xcodeproj -scheme DasiSiheung -destination 'generic/platform=iOS Simulator' build

# Release 시뮬레이터 빌드 (성공 확인, #if DEBUG 코드 제외 검증)
xcodebuild -project DasiSiheung.xcodeproj -scheme DasiSiheung -configuration Release -destination 'generic/platform=iOS Simulator' build

# 단위 테스트 — 실서버 요청 없음 (iOS 27.0 iPhone 18 Pro에서 152개 전원 통과 확인)
xcodebuild test -project DasiSiheung.xcodeproj -scheme DasiSiheung -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.0'

# 로컬 AST 기반 코드 지식그래프 생성·갱신 (유료 API 미사용)
graphify extract . --code-only
graphify update .
```

### 실행하지 못한 명령 및 미구성 도구

- **UI 스모크 테스트(실서버 조회 전용 — 운영 서버 호출 제약으로 미실행)**:
  `xcodebuild test -project DasiSiheung.xcodeproj -scheme DasiSiheungUITests -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.0'`
- **린트·포매터**: 저장소에 SwiftLint·SwiftFormat 설정 파일과 로컬 도구가 구성되어 있지 않습니다.

## 도메인 규칙과 주의사항

- 코드를 쓰거나 리뷰하기 전에 [docs/code-principles.md](docs/code-principles.md)를 읽고 참고합니다(아래 "이 프로젝트에 적용할 때"의 규칙 우선순위 확인).
- `Domain/`과 `Application/`에서는 `import SwiftUI`를 금지합니다. 화면 상태는 `@MainActor @Observable`, 공유 세션·네트워크는 `actor`(`APIClient`), 비즈니스 로직 시간은 `today: () -> Date` 또는 `now: Date`로 주입합니다.
- 원격 푸시 알림(FCM/APNs)은 iOS에서 의도적으로 제외합니다(설정 화면에서 푸시·방해금지 항목 숨김 유지). 지도는 Apple `MapKit`을 사용합니다.
- 기능 이름·규칙·오류 문구는 Android 앱(`dasi-siheung-android`)과 1:1 정합성을 유지하고, iOS 전용 차이는 `README.md`에 기록합니다.
- **보안·개인정보**: 인증, 세션, 로그아웃·회원탈퇴, 권한, 입력 검증, 로컬 영속 저장소(Keychain·파일·`UserDefaults`)를 변경할 때는 반드시 보안·개인정보 점검을 거칩니다. 자격증명·비밀값을 코드나 git에 넣지 않으며, 대용량 바이너리나 개인정보는 `UserDefaults`가 아닌 보호된 파일 저장소를 사용하고 로그아웃·탈퇴 시 로컬 데이터를 빠짐없이 정리합니다.

## 건드리면 안 되는 것

- **`DasiSiheung/` 폴더는 Xcode 동기화 폴더(`PBXFileSystemSynchronizedRootGroup`)**여서 안의 파일이 모두 앱 리소스에 포함됩니다. 도구 상태 파일이 생기지 않도록 셸 작업 폴더(`cd`)를 `DasiSiheung/` 안으로 옮기지 않습니다.
- **운영 서버(`AppConfig.defaultAPIBaseURL`)에 쓰기 요청(신청, 채팅 전송, 글쓰기 등)을 보내지 않습니다.** 테스트 대상 서버를 바꿀 때는 `DASI_API_BASE_URL` 환경변수를 사용합니다.
- `DasiSiheung/Info.plist`와 `DasiSiheung/PrivacyInfo.xcprivacy`를 수정할 때는 App Store 심사 요건(법적 문서 HTTPS URL, 수집 데이터 신고)과 충돌하지 않도록 확인합니다.

## 알려진 문제 (기능·빌드·구조)

- **테스트 destination**: `README.md`의 `-destination 'platform=iOS Simulator,name=iPhone 17 Pro'`는 `OS`를 생략해 최신 Xcode 런타임(iOS 27.0)에서 기기 미탐지로 실패할 수 있으므로 설치된 기기와 OS 버전을 함께 지정해야 합니다.
- **채팅방 이중 구현**: `ExploreChatModel`·`ExploreChatRoom`과 `ChatViewModels`·`ChatRoomView`가 공존합니다. 제공자가 받은 신청에서 연 채팅(`ProviderChatRoom`)의 '신고하기'가 창작자 전용 `appState.homePath`로 라우팅되어 무응답이고, `ExploreChatRoom` 차단 시 `ServerBlockListStore` 인메모리 캐시가 갱신되지 않습니다.
- **UI·동시성·상태 결함**: `ExploreChatRoom`·`CreatorApplicationDetail`·`ApplyFlow`의 일부 오류 토스트가 기본 `.success` 톤으로 표시됨; `SettingsView`의 `.onAppear`/`.task` 중복 호출로 알림 설정 API 중복 요청 및 메인 스레드 동기 캐시 크기 계산 발생; `ActivityViewModel` 단일 `mutationTask` 덮어쓰기 경합; `ExploreSpaceDetail`의 값 기반 `NavigationStack`과 뷰 기반 `NavigationLink` 혼용; `ChatRoomViewModel` 읽음 워터마크(`acknowledgedMessageId`) 미초기화; 저장된 세션 디코딩 실패 시 `StartupErrorView`에서 재시도 외 복구 경로 없음.
- **구조·출시 잔여 과제**: `Router.swift`에 미사용 `AuthDestination` 인증 라우팅 코드가 남아 있고, `ApplicationDraftStore.load`·일부 Provider 뷰·`LiveChatService`·`LiveCommunityService`에 시계 주입이 미완료입니다. 출시용 법적 문서 웹 URL 4개(`PRIVACY_POLICY_URL`, `TERMS_OF_SERVICE_URL`, `LOCATION_TERMS_URL`, `ACCOUNT_DELETION_URL`)가 `Info.plist`에 아직 없으며(앱 내 `LegalDocument.swift` 조항은 내장됨), `PrivacyInfo.xcprivacy`의 `NSPrivacyCollectedDataTypes`가 비어 있습니다.

## 작업 규칙

1. 구현, 개선, 수정 등 작업 진행은 로컬과 원격에 브랜치/워크트리(반드시 프로젝트 폴더 `.worktrees` 밑에 만들 것) 개설 후 진행.
2. 모든 코드는 '클린아키텍처'와 'SOLID' 원칙을 절대 준수할 것. (아키텍처는 일류적 구성이어야 함.)
3. 설계상 필요한(타당한) 경우를 제외하고 중복구현을 절대 금지함.
4. advisor 및 code-review를 적극 활용해 2번 원칙과 코드 품질을 유지할 것. 리뷰는 변경 전체를 한 번에 하고, 지적 사항을 모두 고친 뒤 고친 부분만 다시 확인할 것. (600줄이 넘어가는 파일은 미준수 의심해볼 것.)
5. 작업 범위를 축소하거나 미루지 말 것. 발견한 결함은 모두 근본 수정. 새 기능은 추가하지 말고 보고.
6. 규칙은 메모리가 아닌 구조(테스트·훅·검사)로 강제할 것.
7. 해당 브랜치를 각 단계별로 커밋(커밋은 항상 원격도 함께)/푸시. (원격 레포가 없는 경우 private 레포 생성)
8. 끝나면, 전체 CI를 통과시킨 뒤 PR로 묶어 메인으로 머지 후 배포·검증. (배포 설정이 되어 있지 않으면 무시) 테스트 합격 여부를 시간·속도나 재실행에 기대지 말 것.
9. 마무리로 해당 브랜치와 워크트리를 로컬·원격 모두 제거(로컬 브랜치 폴더 포함). graphify 지식그래프 갱신.
10. 작업은 의존관계를 파악해 워크플로우 및 다중 에이전트를 활용할 것. (의미없는 대기 시간 최소화)
11. 스킬을 적절하게 활용할 것. (필수: graphify[`graphify-out`은 `.gitignore`에 추가] / 선택: hallmark, Impeccable, unslop, cloudflare/security-audit-skill)
12. 깃허브 CI 사용 금지. (배포를 위한 Caddy 정도만 허용)
13. Paseo Advisor(/paseo-advisor, [Advisor])는 사용자가 별도로 지정하지 않으면 Advisor(Claude)를 우선 사용한다. Claude 사용 불가·한도 초과·서비스 오류일 때만 동일한 요청으로 Advisor Fallback(GPT)을 한 번 호출하고 전환 사실을 알린다. 거절·취소·권한 대기 시에는 전환하지 않는다.

## 이 프로젝트에 적용할 때

- **규칙 2 (아키텍처·SOLID)**: 계층 폴더는 `DasiSiheung/Features/<Feature>/{Domain,Application,Infrastructure,Presentation}`과 `DasiSiheung/App/AppServices.swift`입니다. 기존 `docs/code-principles.md` 4장(완전한 클린 아키텍처·DTO 분리 비적용) 및 `Explore`·`Provider`의 `Infrastructure/` 미분리 상태와 일부 긴장이 있으므로, 새 코드와 수정 범위에서 의존 역전과 계층 경계를 우선 지킵니다.
- **규칙 3 (중복 금지)**: 채팅방 이중 구현(`ExploreChat*` vs `Chat*`), 포맷터 중복(`ExploreRules.swift` vs `CommonShared.swift`), 커스텀 async lock 3중 구현을 우선 정리 대상으로 봅니다.
- **규칙 4 (600줄 초과 파일)**: 프로덕션 11개(`ProviderRegisterView.swift` 1,179, `CreatorApplicationDetail.swift` 980, `SupportViewModels.swift` 901, `MyActivityView.swift` 877, `ProviderSpacesView.swift` 848, `ExploreSpaceDetail.swift` 817, `ProviderRequestReviewView.swift` 741, `SignupFlowViews.swift` 691, `CommunityViewModels.swift` 658, `SpaceListView.swift` 634, `DsInputs.swift` 618)와 테스트 3개(`CommunityAndActivityTests.swift` 1,314, `CommonFeatureTests.swift` 1,235, `AuthTests.swift` 730)가 600줄을 넘습니다(`docs/code-principles.md`는 View 500줄 기준).
- **규칙 5 vs 보이스카우트 규칙**: `docs/code-principles.md` 6장은 기존 코드를 점진 수정하도록 두지만, 작업 중 발견한 결함은 미루지 않고 근본 수정합니다.
- **규칙 6 (구조적 강제)**: 현재 로컬 자동 검사는 `xcodebuild` 빌드와 XCTest 152개뿐입니다. SwiftLint/SwiftFormat, pre-commit 훅, `Application/`의 `import SwiftUI` 차단, 파일 길이(600줄) 검사, `Date()` 직접 호출 검사, 시크릿 스캔은 아직 없습니다.
- **규칙 8 (전체 로컬 검증·병합·배포)**: 이 저장소의 "전체 CI"는 Debug 빌드 + Release 빌드 + `DasiSiheung` 단위 테스트(152개)입니다(화면 흐름 변경 시 조회 전용 `DasiSiheungUITests` 추가). 배포 파이프라인은 없으며, 여러 사람이 쓰는 조직 저장소이므로 PR 리뷰 후 병합 방침을 따릅니다.
- **규칙 11 (선택 스킬)**: SwiftUI 화면 앱이므로 UI 작업 시 `hallmark`, `Impeccable`, `unslop`이 해당합니다. 인증·세션·개인정보·네트워크 경계 변경 시 `cloudflare/security-audit-skill`을 사용합니다.
- **규칙 12 (깃허브 CI 금지)**: `.github/workflows/`가 없으므로 충돌하는 워크플로는 없습니다. 검증은 모두 로컬 `xcodebuild`로 실행합니다.
