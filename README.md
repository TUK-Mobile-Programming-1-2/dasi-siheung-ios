# 다시시흥 iOS 앱

> 시흥의 빈 상가를 팝업·전시·체험 같은 단기 활동과 연결하는 **다시, 시흥**의 iOS 앱

Android 앱([dasi-siheung-android](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-android))의 화면 흐름과 기능을 옮기기 위한 SwiftUI 기반 iOS 프로젝트입니다. 현재 역할 선택, 역할별 탭, 샘플 공간을 표시하는 MapKit 지도, 서버 상태 확인을 실행할 수 있습니다. 로그인, 공간 신청, 채팅 등 아래 기능 표는 구현 목표입니다.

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

```text
DasiSiheung/
├── App/                  # 앱 진입점 및 역할별 루트 내비게이션
├── Core/
│   ├── Config/           # 서버 Base URL 및 앱 환경 설정
│   ├── DesignSystem/     # Light/Dark 컬러·간격·모서리 토큰 (DsTheme)
│   ├── Models/           # 공용 도메인 모델 및 탭 정의
│   └── Network/          # URLSession async/await API 클라이언트
├── Features/
│   ├── Auth/             # 01 인증·온보딩
│   ├── Explore/          # 02~03 창작자 홈·탐색·MapKit 지도·공간 상세·신청
│   ├── Community/        # 04 동네생활
│   ├── Common/           # 05 채팅·07 마이·설정
│   ├── Activity/         # 06 내 활동
│   └── Provider/         # 08 내 공간·등록·09 받은 신청
└── Resources/            # Assets, 앱 아이콘
```

## 기술 스택

- **Swift / SwiftUI** (iOS 17.0+)
- **MapKit** (공간 지도 탐색 및 위치 선택)
- **URLSession (async/await) & Codable** (REST API 연동)
- **XCTest** (단위 테스트)

## 빌드·실행

1. `DasiSiheung.xcodeproj`를 Xcode에서 엽니다.
2. 시뮬레이터(예: iPhone)를 선택하고 `Cmd + R`로 실행합니다.

CLI 검증:

```sh
xcodebuild -project DasiSiheung.xcodeproj -scheme DasiSiheung -destination 'generic/platform=iOS Simulator' build
```

## 관련 저장소

- [dasi-siheung-android](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-android)
- [dasi-siheung-backend](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-backend)
- [dasi-siheung-web](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-web)
- [dasi-siheung-docs](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-docs)
