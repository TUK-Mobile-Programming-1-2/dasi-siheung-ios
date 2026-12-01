# 다시시흥 iOS 앱

> 시흥의 빈 상가를 팝업·전시·체험 같은 단기 활동과 연결하는 **다시, 시흥**의 iOS 앱

Android 앱([dasi-siheung-android](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-android))의 화면 흐름과 기능을 옮긴 SwiftUI 기반 iOS 프로젝트입니다. 운영 Spring Boot 백엔드(`Core/Config/AppConfig.swift`, 환경 변수 `DASI_API_BASE_URL`로 변경 가능)에 연결되며, 아래 기능 표의 항목은 대부분 구현되어 있습니다.

**남은 작업**: 출시용 법적 문서 URL(`PRIVACY_POLICY_URL`, `TERMS_OF_SERVICE_URL`, `LOCATION_TERMS_URL`, `ACCOUNT_DELETION_URL`)을 Info.plist에 추가. 지금은 링크를 누르면 "아직 승인된 문서가 연결되지 않았어요" 안내만 보입니다.

## Android 대비 변경·제외 사항

- **푸시 알림(FCM/APNs) 제외**: 원격 푸시 토큰 등록 및 푸시 수신 기능은 구현하지 않습니다. (앱 내 알림함 조회 등 REST API 기반 기능만 유지)
- **지도(MapKit)**: Android의 카카오맵 SDK 대신 Apple `MapKit`을 사용합니다.

## 주요 기능 범위

| 구분 | 기능 |
| --- | --- |
| 공통·인증 | 역할 선택(창작자/제공자), 이메일 로그인·회원가입, 1:1 채팅, 알림함, 신고·차단, 1:1 문의, FAQ, 마이·설정 |
| 이용자(창작자) | 공간 탐색·검색·MapKit 지도, 공간 상세, 이용 신청·가격 협의, 동네생활 커뮤니티, 내 활동(신청 내역·찜·후기) |
| 공간 제공자 | 공간 등록·수정(사진·권한 증빙·주소 좌표), 내 공간, 받은 신청 검토·가격 제안, 받은 후기·답글 |

## 프로젝트 구조

기능(Feature)별로 나누고, 각 기능 안을 DDD식 4개 계층으로 나눕니다. 의존 방향은 `Presentation → Application → Domain ← Infrastructure`입니다.

```text
DasiSiheung/
├── App/                      # 앱 진입점·루트 내비게이션(Composition Root)
├── Core/
│   ├── Config/               # 서버 Base URL, 법적 URL 설정
│   ├── Domain/               # 공용 도메인 모델(AccountRole, Session)
│   ├── Infrastructure/       # APIClient·Endpoints·DTOs, Keychain 등 저장소
│   └── DesignSystem/         # 컬러·타이포·아이콘 토큰, Ds* 컴포넌트
├── Features/                 # Auth · Explore · Community · Activity · Provider · Common
│   └── <Feature>/
│       ├── Domain/           # 엔티티·값 객체·규칙·검증·드래프트
│       ├── Application/      # ViewModel·상태 모델(유스케이스 조합)
│       ├── Infrastructure/   # 서비스(API 호출)·로컬 저장소
│       └── Presentation/     # SwiftUI View
└── Resources/                # Assets, 앱 아이콘
```

## 기술 스택

- **Swift / SwiftUI** (iOS 17.0+)
- **MapKit** (공간 지도 탐색 및 위치 선택)
- **URLSession (async/await) & Codable** (REST API 연동, `APIClient` actor로 토큰 갱신·세션 관리)
- **XCTest** (단위 테스트 140여 개, XCUITest UI 스모크 테스트)

## 빌드·실행

1. `DasiSiheung.xcodeproj`를 Xcode에서 엽니다.
2. 시뮬레이터(예: iPhone)를 선택하고 `Cmd + R`로 실행합니다.

CLI 검증:

```sh
xcodebuild -project DasiSiheung.xcodeproj -scheme DasiSiheung -destination 'generic/platform=iOS Simulator' build
xcodebuild test -project DasiSiheung.xcodeproj -scheme DasiSiheung -destination 'platform=iOS Simulator,name=iPhone 17 Pro'   # 단위 테스트
```

UI 스모크 테스트(실서버, 조회 전용):

```sh
xcodebuild test -project DasiSiheung.xcodeproj -scheme DasiSiheungUITests -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

DEBUG 데모 계정으로 로그인해 탭 이동과 서버 데이터 표시를 접근성 트리로 확인합니다. 데이터를 쓰지 않으며, 기본 스킴의 단위 테스트와는 분리되어 있습니다.

## 현재 상태 (2026-12-01)

- 실서버 연동: 이용자·제공자 데모 계정으로 홈, 지도, 채팅, 내 활동, 마이(FAQ), 내 공간, 받은 신청을 확인
- 단위 테스트 143개, UI 스모크 테스트 3개 통과
- 설정에서 푸시 알림·방해금지는 숨김(iOS는 푸시 제외), 마케팅 수신 동의와 문의 이메일은 표시
- 스토어 미배포. 출시 전 법적 문서 URL 4개가 남아 있음

## 관련 저장소

- [dasi-siheung-android](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-android)
- [dasi-siheung-backend](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-backend)
- [dasi-siheung-web](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-web)
- [dasi-siheung-docs](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-docs) · [dasi-siheung-infra](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-infra) (초기 인계 문서 보관)
