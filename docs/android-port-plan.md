# 다시시흥 Android → iOS 이식 계획

## Context

- **목표**: `dasi-siheung-android`의 최신 릴리스 상태를 SwiftUI iOS 앱(`dasi-siheung-ios`)으로 그대로 옮긴다.
- **기준 버전**: Android `main` HEAD `9c73ab9` (2026-11-23). GitHub 프리릴리스 `v0.1.0-dev-20261120` 이후 버그 수정 108커밋 포함 — 사용자 확정
- **진행 방식**: 단계별로 전부 이식, 단계마다 빌드·테스트 통과 후 커밋 — 사용자 확정
- **규모**: Android 9개 모듈 34,345줄(main), 단위 테스트 파일 102개. 화면 약 60개
- **iOS 현재 상태**: SwiftUI 스켈레톤(역할 선택 → 탭 → 플레이스홀더, ping). `project.pbxproj`는 수기 작성(objectVersion 56)이라 파일을 추가할 때마다 직접 등록해야 함. 미커밋 변경 `DEVELOPMENT_TEAM = L498W269AW`는 유지
- **결정 사항**

| 항목 | 결정 |
|---|---|
| 푸시(FCM/APNs) | 제외(기존 README 결정). 앱 내 알림함은 유지 |
| 지도 | 카카오맵 → MapKit |
| 설정의 알림 그룹·방해금지 | 숨김. '마케팅 정보 수신' 동의 토글만 유지 — 사용자 확정 |
| Android 버그 | 화면·문구·규칙은 그대로, 명백한 버그만 수정 — 사용자 확정 |
| 백엔드 없는 화면 | 이식 안 함: 휴대폰 번호 변경, OTP 로그인·비밀번호 찾기, 테마 화면, 전후 사진 캐러셀, 세션 만료/다른 기기 화면. 닉네임·소개는 읽기 전용 표시 — 사용자 확정 |
| 화면 흐름 | **Android와 똑같이** — 사용자 확정 |

---

## 작업 전에 알아둘 점

### 1. 화면 흐름은 Android와 똑같이 맞춘다

지금 iOS 스켈레톤은 역할 선택부터 시작하지만 Android는 **로그인이 첫 화면**이다. iOS도 Android 흐름을 그대로 따른다(P2에서 교체). 근거: `MainActivity.kt:115-228`, `AuthNavHost.kt`, `AuthHostLogic.kt`.

```mermaid
flowchart TD
    A[앱 실행] --> B[Splash 2초]
    B --> C{저장된 세션 복원}
    C -->|세션 없음| L[이메일 로그인 · 첫 화면]
    C -->|CREATOR| CR[크리에이터 5탭 · 홈]
    C -->|PROVIDER| PR[제공자 4탭 · 내 공간]
    L -->|회원가입 링크| R[역할 선택]
    R --> S1[회원가입 1/3 약관 동의]
    S1 -->|유형 바꾸기| R2[역할 다시 선택] --> S1
    S1 --> S2[회원가입 2/3 계정 정보]
    S2 --> S3[회원가입 3/3 완료]
    S3 -->|로그인 화면으로| L
    L -->|로그인 성공| C2{서버 역할}
    C2 -->|USER| CR
    C2 -->|PROVIDER| PR
    C2 -->|ADMIN| L
```

| 상황 | 동작 (Android와 동일) |
|---|---|
| 앱 실행 | Splash 2초 동안 세션 복원을 먼저 끝냄 → 로그인한 사용자는 로그인 화면을 한 번도 보지 않음 |
| 저장된 역할 읽기 실패(3초) | StartupError 화면 "저장된 정보를 불러오지 못했어요" / "다시 시도" |
| 비로그인 | 첫 화면은 **이메일 로그인**. 역할 선택은 "아직 회원이 아니신가요? 회원가입"을 눌렀을 때만 나옴 |
| 역할 선택 | 기기에만 저장되는 **가입 기본값 힌트**일 뿐, 권한이 아님. 기본 선택은 CREATOR(저장된 역할이 있으면 그 값) |
| 회원가입 | 약관 → 계정 정보 → 완료 3단계. 가입하면 토큰이 나오지 않으니 완료 후 반드시 로그인 화면으로 돌아감 |
| 로그인 성공 | 화면 이동 코드가 없고 **세션 상태가 호스트를 결정**: USER → 크리에이터, PROVIDER → 제공자, ADMIN → "이 앱에서 사용할 수 없는 계정이에요" |
| 계정이 바뀜 | 호스트를 새로 만듦(`signed-in:<memberId>:<role>`) → 이전 계정의 화면 상태가 남지 않음 |
| 토큰 만료 | refresh 실패 → 세션 삭제 → 로그인 화면 + 배너 "로그인이 만료되었어요. 다시 로그인해 주세요" |
| 탈퇴 | 로그인 화면 + 배너 "탈퇴가 완료됐어요. 개인정보는 삭제되었고 이 계정으로는 다시 로그인할 수 없어요" |
| 로그아웃 | 로그인 화면 |
| 계정 전환(설정) | 로그아웃 성공 시에만 반대 역할을 저장 → 로그인 화면. 회원가입으로 가면 그 역할이 미리 선택됨 |
| 공유 링크 `dasi-siheung://space/<id>` | 로그인을 거치는 동안 10분 대기 → 크리에이터면 공간 상세를 열고, 제공자면 "이용자 계정으로 전환한 뒤 공간 링크를 다시 열어 주세요." 토스트 |

탭 안의 흐름도 Android와 같게 한다.
- 크리에이터 탭: 홈 / 동네생활 / 채팅 / 내 활동 / 마이. 탭마다 히스토리를 따로 보존하고, 목록·지도에 있을 때 홈을 다시 누르면 홈 루트로 돌아감. 마이의 신청 내역·찜한 공간·내 후기는 탭을 바꾸지 않고 마이 위에 쌓음(뒤로 가면 마이)
- 제공자 탭: 내 공간 / 받은 신청 / 채팅 / 마이. 내 공간과 받은 신청은 같은 스택 안에서 루트만 바꿈. 제출 중에는 탭 전환을 막음
- 신청 3단계를 마치면 신청 화면들을 스택에서 빼고 신청 상세로 감(뒤로 가면 공간 상세)

### 2. 채팅 탭 배지 갱신을 따로 구현한다

Android에서 탭 배지를 갱신하는 코드가 **푸시 파일 `ChatNotifier.kt:71,87-95` 안에** 들어 있다. 푸시 파일을 통째로 빼면 배지 갱신도 같이 사라지므로 iOS에 따로 만든다(P1 `UnreadBadge`).
- 앱이 포그라운드일 때 **10초마다** `GET /api/v1/conversations/unread-count`
- 포그라운드로 돌아올 때 즉시 한 번 갱신
- 채팅 목록의 안 읽은 수 합계, 읽음 처리 후에도 갱신
- 로그아웃하면 0으로 초기화
- 표시: 99 초과는 "99+", VoiceOver "안읽은 메시지 N개"
- 빼는 것: 백그라운드 60초 폴링 + 로컬 알림(푸시 대체 기능)

### 3. 사진은 JPEG로 바꿔서 올린다

iOS 사진은 기본이 **HEIC**인데 서버는 **JPG·PNG·WEBP만** 받는다. 업로드하는 사진은 모두 JPEG로 다시 인코딩한다(P1 Multipart 빌더).
- 긴 변 2048px 이하로 줄이고 품질 0.88로 인코딩, 용량을 넘으면 0.75로 한 번 더(Android `RemoteApplications.kt:214-263` 규칙)
- 적용 대상: 프로필 사진(5MB), 게시글 사진(5장, 10MB), 전후 사진 기록(단계별 10장, 10MB), 신고 사진(5장), 문의 사진(3장, 10MB), 제공자 현장 사진(10장, 10MB)
- 제공자 **증빙 파일**은 예외: PDF·JPG·PNG 원본 그대로(20MB), 매직 바이트로 형식 확인
- 파일명은 익명화(`photo-<i>`, `profile`)

---

## 아키텍처 (iOS)

- **외부 의존성 없음**: URLSession, Keychain(Security), MapKit, CoreLocation(CLGeocoder), PhotosPicker, `.fileImporter`, ShareLink, AsyncImage + URLCache, XCTest
- **단일 타깃** 유지. 폴더는 Android 모듈과 1:1 대응

```text
DasiSiheung/
├── App/            # DasiSiheungApp, RootHost(세션 기반 호스트 전환), CreatorHost, ProviderHost, Splash, 배지 폴링, 딥링크
├── Core/
│   ├── Config/     # AppConfig(기존), LegalConfig
│   ├── DesignSystem/  # DsTheme(토큰 보강), DsTypography, 컴포넌트(Ds*.swift)
│   ├── Network/    # APIClient(actor), Envelope/Page/APIError, Multipart, Paging, Endpoints+*.swift(도메인별 extension)
│   ├── Session/    # KeychainStore, SessionManager(@Observable), AccountStateCleaner
│   ├── Models/     # DTO(Codable), 도메인 모델·enum, Mappers
│   └── Shared/     # LoadState, SearchConditions, UnreadBadge, ThemeMode, ServerBlockList, ApplicationDraftStore, 포맷터
└── Features/
    ├── Auth/  Explore/  Provider/  Community/  Activity/  Common/
```

- **화면 상태**: Android ViewModel → `@MainActor @Observable final class XxxModel` 1:1. 이름을 맞춰 추적 가능하게 유지
- **Repository**: Android는 interface + Fake + Remote. iOS는 **구체 타입 하나**(APIClient 사용). 테스트는 `URLProtocol` 스텁으로 HTTP 수준에서 검증(MockWebServer 대응). 구현이 하나뿐인 protocol은 만들지 않음
- **DTO vs 도메인**: DTO는 관대하게 디코드(`decodeIfPresent` + 기본값, enum 성격 필드는 `String`). Android `Mappers.kt`에 로직이 있는 곳만 도메인 모델로 매핑(Space, Application, 상태 계산 등)
- **내비게이션**: 탭마다 `NavigationStack(path:)` + `Hashable` route enum. 탭별 히스토리 보존, 홈 탭 재탭 시 루트로 복귀. 제공자는 Android처럼 Model이 스택을 소유(`NavigationStack(path: $model.stack)`)
- **폴링**: 뷰의 `.task {}` 안에서 루프 → 화면을 벗어나면 자동 취소(Android의 "화면이 보일 때만"과 동일). 탭 배지는 앱 수준 Task + `scenePhase`
- **프로젝트 파일**: pbxproj를 Xcode 16+ **동기화 폴더**(`PBXFileSystemSynchronizedRootGroup`, objectVersion 77)로 1회 변환 → 이후 파일 추가 시 pbxproj 수정 불필요(Xcode 27.2 설치 확인)

---

## 단계별 작업

모든 단계 공통: 브랜치 `refactor/android-port`(main에서 분기), 단계 끝마다 `xcodebuild build` + `xcodebuild test` 통과 후 커밋. 아직 이식하지 않은 화면으로 가는 링크는 해당 단계까지 플레이스홀더.

### P0. 프로젝트 정비
- pbxproj를 동기화 폴더로 변환(`DasiSiheung/`, `DasiSiheungTests/`). `DEVELOPMENT_TEAM`, 번들 ID, iOS 17 타깃 유지
- `Info.plist` 부분 파일 추가(GENERATE_INFOPLIST_FILE과 병합): `CFBundleURLTypes`에 `dasi-siheung` 스킴
- `INFOPLIST_KEY_NSLocationWhenInUseUsageDescription` 추가
- 확인: 기존 화면 그대로 빌드·테스트 통과

### P1. Core
**디자인 시스템** (`core-ui/Theme.kt` 기준)
- 색상: 기존 16개 일치. 누락 추가 — onDanger, toastBg/Text/Sub/Line, scrim(45%/55%), shade(30%), onMedia, onMediaSub(75%), warningPanel/Line/Text, skeleton/skeletonShine, category 8종(exhibit, workshop, photo, meetup, lecture, party, outdoor, map). `Color.dynamic`에 alpha 지원 추가
- radius 수정: sm 14, card 18, field 10, pill 999 (현재 iOS 8/12/16은 틀림)
- 타이포 17종 추가(displayL 26/34 Bold … captionBold 12/16 Bold, 일부 자간 −0.01em). 시스템 폰트
- 컴포넌트 약 45개 이식: DsPrimaryButton, DsButton(Primary/Secondary/Ghost/destructive), DsCompactButton, DsIconButton, DsBottomCta, DsTextField/DsInputField, DsChip, DsSegmented/DsPillSegmented, DsSwitch, DsSelectOption, DsRadio, DsCheckbox, DsTopBar/DsTopBarHome/DsTabHeader, DsSubScreen, DsStatusScreen/DsNotFoundScreen, DsSubmittingOverlay, DsBottomNavigation(배지 "99+"), DsDialog, DsBottomSheet, DsToast(1.5초, Success/Error), DsSheetOption, DsErrorState, DsSkeleton(1.2초 shine, Reduce Motion 대응), DsImage, DsChatBubble/DateDivider/SpaceBanner, DsBadge, DsListRow, DsInfoBox, DsHeroIcon, DsAvatar(그라데이션 `#FFB27A → point`), DsSearchBar, DsOfferHistory, 원화 입력(`"85,000원"`)
- 아이콘 drawable → SF Symbols 매핑 표 작성. `app_logo.png`는 Android에서 복사

**네트워크** (Retrofit 스택 3개 → `APIClient` 하나로 통합)
- Envelope `{success, data, error{code, message, fieldErrors[{field, reason}]}}`. 판정 규칙은 `ApiContract.kt:31-55` 그대로(SERVER / PROTOCOL / HTTP / NETWORK / `FILE_TOO_LARGE`)
- Page `{content, page(0부터), size, totalElements, totalPages, hasNext}`
- 헤더는 `Authorization: <tokenType> <accessToken>`만. JSON 인코딩 시 nil 키 생략
- **자동 재시도는 GET만**. POST/PUT/PATCH/DELETE는 절대 재전송하지 않음. 리다이렉트 따라가지 않음
- 타임아웃: 일반 요청 20초 / 업로드 60초 / 전체 120초(제공자 업로드 5분)
- `fetchAllPages`(100개씩, 최대 200페이지, id 기준 중복 제거, 각 페이지 3회 시도 400ms×n 백오프 — IOException/5xx/408만)
- Multipart 빌더: 파일명 익명화(`photo-<i>`, `profile`). 이미지는 **항상 JPEG로 재인코딩**(iOS 사진은 HEIC가 기본인데 서버는 JPG/PNG/WEBP만 받음), 긴 변 2048px 이하, 품질 0.88 → 0.75
- 엔드포인트 약 90개를 도메인별 extension으로(auth, members, spaces, applications, reviews, conversations, community, notifications, reports, inquiries, faqs, system, options, provider). 기준: Android Kotlin 인터페이스(`remote/DasiApi.kt`, `RemoteReports.kt`의 MobileRemote, `RemoteProvider*.kt`) + `docs/openapi3.yaml`(알림 4개 누락 — Kotlin 기준으로). `endpoint-registry.json`과 `backend-reference.*`는 오래돼서 쓰지 않음

**세션** (`Session.kt`, `ServerSession.kt`)
- 토큰: access + refresh(Bearer). 만료 시간은 쓰지 않고 401에만 반응
- 저장: Keychain, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, iCloud 동기화 없음
- 401 처리: single-flight refresh(actor). 다른 요청이 이미 갱신했으면 새 토큰 재사용. 갱신 결과의 memberId/role이 다르면 폐기하고 세션 삭제. refresh가 401/403/PROTOCOL이면 세션 삭제(`expired = true`), 네트워크/5xx면 유지. **GET만 1회 재실행**. 변경 요청은 백그라운드로 `/members/me` 갱신 후 401을 그대로 반환
- **세션 generation**: 요청 시작 시점의 계정 snapshot을 잡아 두고, 응답이 왔을 때 계정이 바뀌었으면 401로 취급
- 복원: 저장된 identity를 즉시 사용(오프라인 OK) → 백그라운드로 `/members/me` 확인 → `MEMBER_NOT_FOUND`, status ≠ ACTIVE, id/role 불일치면 로그아웃
- 역할: 서버 `USER`→CREATOR, `PROVIDER`→PROVIDER, `ADMIN`→refresh 폐기 후 `UNSUPPORTED_ACCOUNT`
- 로그아웃: 로컬 먼저 비우고 → `POST /auth/logout {refreshToken}`(취소 불가 Task). 푸시 토큰 해제 단계는 제외
- `AccountStateCleaner`: memberId가 바뀌면 계정 범위 캐시(찜·최근 검색어·채팅 ref·차단 목록·검색 조건·URLCache)를 비움. 만료가 아닐 때만 이전 계정의 임시저장 삭제. 로그인 때 다른 계정·만료된 임시저장 정리

**공용 상태**
- `LoadState { pending, skeleton, loaded, failed }` — 300ms 넘게 걸릴 때만 skeleton
- `SearchConditions`(앱 전역): 정렬 LATEST, 인원 20, 날짜 = 다음 토요일부터 3일, 필터, `mapFocusSpaceId`. 로그아웃 시 초기화. 검색 기간은 오늘~+90일일 때만 서버에 보냄
- `UnreadBadge`: 포그라운드 10초 폴링(`GET /conversations/unread-count`) + 포그라운드 복귀 시 갱신. Android에선 푸시 파일 `ChatNotifier.kt:87-95` 안에 있으니 빠뜨리지 말 것
- `ThemeMode`(SYSTEM/LIGHT/DARK, UserDefaults) → `.preferredColorScheme`
- `ServerBlockList`: 60초 재사용, 갱신 실패 시 이전 id 유지, 차단/해제는 서버 성공 후 반영
- `ApplicationDraftStore`: 키 `draft_<memberId>_<spaceId>`, JSON, 마지막 저장 후 30일. 불러올 때 시작일이 지났으면 기간만 비움
- `Options`(`GET /options`) 1시간 캐시

**매핑 규칙** (`remote/Mappers.kt`, 순수 함수로 옮기고 테스트)
- ActivityType 이름 차이: POPUP↔POPUP_STORE, EXHIBIT↔EXHIBITION, MEETUP↔MEETING. 모르는 지역은 BAEGOT으로
- 날짜: OffsetDateTime이면 Asia/Seoul로 변환, 아니면 LocalDateTime(서울 벽시계). `agoLabel`("방금 / N분 전 / N시간 전 / N일 전 / yyyy.MM.dd"). 채팅 시간은 문자열 잘라 쓰기(시간대 변환 없음)
- `appStatus`: PENDING→REVIEWING, APPROVED→CONFIRMED(종료일이 오늘 이전이면 COMPLETED), REJECTED, CANCELLED→CANCELED, CLOSED→AUTO_CLOSED
- 가격 0이면 "가격 문의". 상세 주소 = address + buildingName + unitNumber. 사진은 sortOrder 순
- `bookedDates` = 오늘~+365일 중 `availableDates`에 없는 날
- 검색: 지역 × 활동 조합마다 병렬 요청 → 합치고 중복 제거 → 클라이언트에서 재정렬. 주차 칩 = PARKING 시설. maxPrice는 50,000 미만일 때만
- 이미지 URL: 비어 있으면 nil, http(s)면 그대로, 아니면 baseURL + path. 서명 URL(10분)은 캐시·저장하지 않음

**테스트**: 매핑, 판정 규칙, refresh single-flight, GET만 재시도, generation 폐기, Keychain 왕복

### P2. 앱 셸 + 인증
- **실행 흐름을 Android에 맞춰 바꿈**: 지금 iOS는 역할 선택부터 시작하지만 Android는 **로그인이 첫 화면**. 역할 선택은 회원가입 링크에서만 나오고, 저장된 역할은 가입 시 기본값 힌트일 뿐
- Splash 2초 애니메이션(`LaunchSplash.kt:70-102` 타임라인·이징 그대로) → 세션 복원이 끝난 뒤 호스트 결정: 비로그인 → AuthHost / CREATOR → CreatorHost(5탭) / PROVIDER → ProviderHost(4탭). 계정이 바뀌면 호스트를 새로 생성(`.id("signed-in:\(memberId):\(role)")`)
- 저장된 역할 읽기 3초 실패 시 StartupError 화면("저장된 정보를 불러오지 못했어요" / "다시 시도")
- 이메일 로그인: 빈 값만 검사. 만료 배너 "로그인이 만료되었어요. 다시 로그인해 주세요", 탈퇴 배너, 오류 문구 표(`AuthViewModels.kt:90-103`)
- 역할 선택 화면(`AuthScreens.kt:115-182` 문구)
- 회원가입 3단계(약관 → 계정 정보 → 완료): 필수 약관 4개 + 선택 1개, 종료 확인 다이얼로그. 검증 규칙(`Auth.kt:87-113`):
  - 이메일 `^[^\s@]+@[^\s@.]+(\.[^\s@.]+)*$`, 254자 이하
  - 비밀번호 `^(?=.*[A-Za-z])(?=.*\d).{8,64}$`
  - 이름 1~30자
  - 휴대폰 `^01[016789]-?\d{3,4}-?\d{4}$`, 숫자만 저장, 하이픈 표시
  - 가입 성공 시 토큰 없음 → 로그인 화면으로
- 약관 문서 화면(이용약관 / 개인정보 처리방침 / 위치기반서비스) — Android·FCM·카카오 언급을 iOS에 맞게 고침
- 탭 셸: 크리에이터 홈 / 동네생활 / 채팅(배지) / 내 활동 / 마이, 제공자 내 공간 / 받은 신청 / 채팅(배지) / 마이. 전환 애니메이션(탭 fade 300ms, push 슬라이드)
- 딥링크 `dasi-siheung://space/<id>`(`.onOpenURL`): id 규칙 `[1-9][0-9]{0,18}`, 쿼리·해시·끝 `/` 제거, 로그인을 거치는 동안 10분 대기, 제공자면 "이용자 계정으로 전환한 뒤 공간 링크를 다시 열어 주세요." 토스트
- 마이 탭은 P6 전까지 로그아웃만 있는 임시 화면
- 기존 `RoleSelectionView` 우선 흐름과 ping 화면 제거
- 테스트: 가입 검증, 딥링크 파싱, 호스트 결정 로직

### P3. 탐색·신청 (크리에이터)
화면별 문구·상태는 `feature-explore`를 그대로 따른다.
- **홈**: 날짜(+90일) / 인원(최대 50) 선택, 카테고리 3×2, 인기 공간(POPULAR 4개), 우리 동네 공간(지역 칩, 3개). 헤더 "배곧동"은 Android처럼 고정
- **목록**: 검색(50자, 최근 검색어 메모리에만 10개), 빠른 칩(주차 가능 / 금액 협의), 조건 칩, 정렬 시트, 20개씩 페이지(남은 3개에서 다음 로드, 빈 페이지 5번이면 중단)
- **필터**: 복사본을 편집하고 개수를 실시간 조회, "초기화"는 키워드만 남김
- **지도(MapKit)**: 가격 알약 Annotation(`priceMarkerText`: "3만원" / "3.5만원" / "9,000원" / "요금 문의"), 선택 시 포인트 색, 지역 프리셋(전체 37.3517,126.7250 z12 / 배곧 37.3685,126.7270 / 정왕 37.3485,126.7410 / 거북섬 37.3235,126.6850 z14), 좌표 유효 범위(위도 33~43, 경도 124~132), 하단 카드 → 팝업 시트, "현 지도에서 검색"(Android처럼 같은 필터 재조회 + 중심에서 가장 가까운 공간 선택), 현재 위치(CLLocationManager, 거부 시 권한 안내). 결과 100개, 클러스터링 없음
- **공간 상세**: 사진 페이저 + 확대 뷰어(최대 4배, 더블탭 2.5배), 찜, 공유(`ShareLink`, 문구의 "Android"는 iOS에 맞게), 신고, 날짜 변경(6개월, 예약 불가일 회색), 요금 × 일수, 시설·비품 화면, 후기 화면(요약은 전체 페이지로 계산), "채팅하기" → `space-<id>` ref
- **신청 3단계**(드래프트 하나를 공유, "임시저장"은 수동만):
  - 1단계: 기간 최대 30일, 예약 불가일 포함 금지, 인원 1~min(수용 인원, 200). 공간 로드 실패·없음·일시중지 처리
  - 2단계: 안내 확인 체크, 목적 40자, 방문 인원 40자, 비품 100자, 계획서 **전송 기준 2,000자**(계획 + "\n예상 방문객: …" + 제안이 없을 때만 "\n필요 비품: …"), 오류 문구 4종, 협의 가능 공간이면 희망가 ≤ 정가 합계. 오류는 "다음"을 누른 뒤에만 표시
  - 3단계: 요약 → 전송 중 → 실패 시 재전송 / 성공 시 신청 상세로(신청 화면은 스택에서 제거)
  - 서버 오류 코드 → 문구 매핑(`ApplyViewModel.kt:223-238`). 요청은 최신 공간 정보로 다시 조립(`buildApplicationRequest`)
- **신청 상세**: 상태 6종별 화면, 진행 단계, 가격 제안 내역, 제안 수락 / 다시 제안 / 거절(사유 300자), 신청 취소, 예약 취소(시작 3일 전 미만이면 API 호출 없이 "제공자와 협의가 필요해요"), 완료 화면 3종
- **크리에이터 채팅방**(`feature-explore/ChatRoomScreen.kt`): 5초 폴링, 읽음 표시, 1000자, 차단 / 신고, 공간 배너, 합의 배너("제안 동의하고 신청서 고치기"), "+" 가격 제안 시트(금액 9자리, 조건 100자)
- **알림함**: 낙관적 읽음 처리 + 실패 시 되돌림, "모두 읽음"
- **공용 컴포넌트**: 기간 달력(iOS 17엔 기간 선택기가 없어서 직접 구현: 비활성 날짜·범위 강조·최대 일수), 인원 Stepper 시트, 사진 뷰어
- 버그 수정: 찜 해제 실패 시 "추가했어요" 토스트 → 실제 결과로 표시. 취소 실패 시 오류 토스트
- 테스트: 계획서 길이 규칙, 신청 폼 검증, 확인 화면 행, 검색 조건(90일·지난 날짜), 3일 규칙, 제안 판정(`awaitingMyAnswer` / `canCounterOffer`), 마커 텍스트, 포맷 함수, 공유 링크

### P4. 공간 제공자
- Model이 스택을 소유(Home, Requests, SpaceInfo, Review, Register(0~4단계), Reviews, Reply). 뒤로가기 규칙은 `ProviderViewModel.kt:227-263`. 같은 화면 두 번 push 무시
- **내 공간**: 통계 필터(공개 중 / 검수 중 / 대기 신청), 공간 카드(상태 배지, 보완 사유, 공개 중단 / 재개 / 재검수 요청), 대기 신청 묶음 보기(인원 수를 상세 4개씩 병렬로 조회), 받은 후기 배지
- **공간 상세**(제공자용): 이용 가능 날짜를 연속 구간으로 표시
- **등록·수정 5단계**: 기본 정보(+ 주소 → 좌표: `CLGeocoder` ko_KR, 10초 타임아웃, 실패 3종 문구, 직접 입력 패널) / 시설·활동(옵션 API, 비품 20줄) / 일정·요금(기간으로 날짜 교체, 최대 366일, 가격 협의) / 첨부(증빙 종류, 증빙 파일 `.fileImporter` PDF/JPG/PNG 20MB, 현장 사진 `PhotosPicker` 10장 10MB, 매직 바이트 검사, 수정 시 저장된 사진 순서 바꾸기·삭제) / 확인
  - 한도·정규식·문구는 `ProviderData.kt`, `SpaceDraftLimits.kt` 그대로. 입력을 **자르지 않고 거부**(예: "1520"이 "152"가 되지 않음)
  - 기타 건축물 용도 인코딩: 설명 앞에 "[건축물 용도(기타): …]\n"
  - 제출: 생성(또는 수정은 바뀐 필드만, 날짜만 바뀌면 날짜 API) → 증빙 업로드 → 사진 한 장씩 올리며 진행률 "n/N"
  - **결과 불명 보호**: 변경 요청 전에 `outcomeUnknown = true`로 저장하고 확정 응답에서만 해제 → 자동 재전송 차단, 사용자에게 "반영되지 않았어요 / 반영됐어요" 선택
  - 작성 중 나가기 문구 3종. 드래프트는 Codable 파일로 저장(파일 바이트 제외)
- **받은 신청**: 상태 탭 5개와 개수, 공간별로 좁혀 보기, 목록이 오래됐을 때 배너
- **신청 검토**: 활동 계획서, 제안 내역, 겹침 / 차단 표시, 제안 수락 / 역제안(≤ 정가 합계, 한마디 300자) / 제안 거절(300자) / 승인(겹치는 신청 자동 마감) / 거절(사유 1~500자). 결정 요청은 **재전송 금지**, 실패하면 다시 읽기. 채팅 열기(없으면 서버에서 생성)
- **받은 후기·답글**(500자, 결과 불명 처리)
- 오래된 응답 방지: Android의 revision / ticket 카운터 → 기능별 generation 카운터 + Task 취소
- 오류 매핑: `RemoteProviderRepository.kt:215-261,355-388`
- 테스트: 단계별 검증과 한도, 좌표·면적 정규식, 비품 중복, 첨부 매직 바이트·용량, 제안 금액 검증, 승인 차단 / 겹침 계산, 이용 가능 날짜 구간

### P5. 동네생활 + 내 활동
- **피드**: 카테고리 칩 6개, 검색 50자, 20개씩 페이지, 글쓰기 버튼(스크롤하면 아이콘으로 접힘), 차단한 작성자 숨김
- **게시글 상세**: 내 글이면 수정 / 삭제, 남의 글이면 신고. 댓글 페이지는 이전 페이지를 다시 받아 id로 합침(누락·중복 방지), 댓글 수정 "(수정됨)", 1000자, 길게 눌러 신고. 상세를 열 때마다 조회수가 오르니 미리 불러오지 않음
- **글쓰기**: 공지 제외 카테고리, 제목 2~100자, 내용 5000자 이하, 사진 5장(JPEG 변환), 나가기 확인, 게시 완료 화면
- **내 활동**:
  - 신청 내역: 필터 6개와 개수, 상태별 카드 문구표
  - 찜한 공간: 편집 모드로 일괄 해제, 비공개 공간 표시, 비슷한 공간 카드
  - 내 후기: 수정 / 삭제, 작성 가능한 후기 목록
  - 돌아올 때마다 조용히 새로고침
- **후기 쓰기**: 별점 문구 5종, 10~1000자, 사진 5장(+ 전후 사진 기록에서 불러오기), 기한 = 이용 완료 후 14일
- 버그 수정: 게시글·후기 삭제 실패 시 오류 토스트, 후기 수정 폼이 비는 문제(내 후기를 불러온 뒤 채움), 수정할 때 기존 사진 자리표시가 깨지는 문제
- 테스트: 후기 기한·제출 조건, 피드 필터·페이지, 댓글 병합, 글쓰기 필수 항목

### P6. 공통 (채팅·마이·설정·고객지원)
- **채팅 목록**: 5초 폴링, 로컬 검색, 상대 역할 칩, 역할별 빈 화면 문구
- **제공자 채팅방**(`feature-common/ChatRoomScreen.kt`): 이전 메시지 50개씩(`before`), 보이는 가장 최신 메시지로 읽음 처리(앞으로만), 전송은 서버 응답 후 추가. 크리에이터 채팅방(P3)과 말풍선·입력창 컴포넌트는 공유하고, 각자의 로직은 따로 둠
- **마이**: 프로필 헤더, 역할별 빠른 메뉴 타일, 메뉴
- **설정**: 계정(프로필 / 계정 정보 / 계정 전환) · 마케팅 정보 수신 · 앱 설정(테마, 캐시 삭제) · 개인정보·보안(앱 권한 / 차단한 사용자 / 내 신고 내역) · 고객 지원 · 앱 정보 · 로그아웃 · 회원 탈퇴. **알림 그룹과 방해금지는 숨김**
- **계정 정보**: 비밀번호 변경(오류 코드 문구), 탈퇴(`PASSWORD_MISMATCH` / `WITHDRAWAL_BLOCKED_BY_APPLICATION` / `MEMBER_NOT_FOUND`는 성공으로 처리)
- **프로필**: 사진 변경·삭제(5MB, JPEG 변환), 닉네임·소개 읽기 전용
- **신고**: 사유 6개, 내용 필수 1000자, 채팅은 신고 불가. 내 신고 내역 / 상세
- **전후 사진 기록**: 이용 전 / 후 각각 10장, 업로드 기간 오류 문구
- **차단한 사용자**, **공지**(커뮤니티 NOTICE 글), **FAQ** 아코디언, **1:1 문의**(2단계 전송: 접수 → 사진 3장, 접수증을 먼저 저장해 중복 생성 방지) + 문의 내역, **앱 권한 안내**(iOS 문구로, 설정 앱으로 이동)
- 오픈소스 라이선스: 서드파티 의존성이 없으니 행을 뺌
- 테스트: 채팅 읽음 위치(앞으로만), 페이지 중단 조건, 문의 2단계 재시도, 신고 검증

---

## 이식하지 않는 것 (Android 파일)

- 푸시 전용: `ChatActionReceiver`, `ChatNotificationCenter`, `ChatNotificationReplyRead`, `ChatPushLoader`, `DasiMessagingService`, `GeneralPushLoader`, `NotificationTapActivity`, `PushTokenRegistrar`, `NotificationTargets`의 푸시 탭 처리, 알림 권한 요청
- 플랫폼 전용 / DI: `ExploreDataModule`, Hilt 모듈, `KakaoMapStartup`, Coil 설정, debug 빌드 Fake 저장소·데모 로그인
- 백엔드 없음 / 도달 불가: `PhoneLoginScreen`, `PasswordRecovery*`, `Otp*`, `PhoneChangeScreen`, `DndScreen`, `ThemeScreen`, 전후 사진 캐러셀, `SessionExpiredScreen` / `OtherDeviceLoginScreen`

## 참고: 서버 enum 값 (`/options`)

| 그룹 | 값 |
|---|---|
| regions | JEONGWANG(정왕), GEOBUKSEOM(거북섬), BAEGOT(배곧) |
| activityTypes | POPUP_STORE, EXHIBITION, EXPERIENCE, CLASS, MEETING |
| facilities | WIFI, ELECTRICITY, WATER, RESTROOM, AIR_CONDITIONER, HEATING, PARKING, TABLE_CHAIR, DISPLAY_SHELF, SINK, SIGNBOARD |
| buildingUses | NEIGHBORHOOD_1, NEIGHBORHOOD_2, SALES, BUSINESS, CULTURE, ETC |
| commercialThemes | FOOD_ALLEY, CHICKEN_ALLEY, CAFE_STREET, CAMPUS_TOWN, WATERFRONT, RESIDENTIAL, INDUSTRIAL |
| proofTypes | REGISTRY_CERTIFICATE, LEASE_CONTRACT, SUBLEASE_CONSENT, POWER_OF_ATTORNEY, BUSINESS_REGISTRATION, OTHER |
| spaceStatuses | PENDING_REVIEW, REVISION_REQUESTED, ON_HOLD, PUBLISHED, PAUSED, HIDDEN |
| applicationStatuses | PENDING, APPROVED, REJECTED, CANCELLED, CLOSED |
| negotiationStatuses | NONE, WAITING_PROVIDER, WAITING_APPLICANT, AGREED (+ OFFER_REJECTED) |
| postCategories | NOTICE, LOCAL_NEWS, SPACE_STORY, RECRUIT, QUESTION |
| report targetType / reason | SPACE, POST, COMMENT, MEMBER / FRAUD, FALSE_INFORMATION, ABUSIVE, SPAM, INAPPROPRIATE, OTHER |
| inquiry category | APPLICATION, PAYMENT, ACCOUNT, SPACE, ETC |
| notification type | PRICE_OFFER_RECEIVED/ACCEPTED/REJECTED, APPLICATION_APPROVED/REJECTED/CLOSED, REVIEW_REQUEST, CHAT_MESSAGE |

## 검증

- 단계마다:
  - `xcodebuild -project DasiSiheung.xcodeproj -scheme DasiSiheung -destination 'platform=iOS Simulator,name=iPhone 17' build test`
  - 시뮬레이터에서 운영 서버(Cloudtype) 실연동 확인. Android `docs/integration/TEST_ACCOUNTS.md`의 테스트 계정 사용. Cloudtype 무료 플랜이라 서버가 하루 한 번 멈출 수 있음 → 첫 요청 전에 `/system/ping`으로 깨우기
  - 같은 계정으로 Android 앱과 화면·문구 대조
- 최종 E2E:
  1. 크리에이터: 가입 → 로그인 → 검색·지도 → 상세 → 신청 → 제공자 제안 수락 → 채팅
  2. 제공자: 로그인 → 공간 등록(사진·증빙) → 받은 신청 승인 → 후기 답글
  3. 공통: 계정 전환, 로그아웃, 토큰 만료 후 재로그인 배너, 딥링크 `xcrun simctl openurl booted dasi-siheung://space/<id>`, 다크 모드
