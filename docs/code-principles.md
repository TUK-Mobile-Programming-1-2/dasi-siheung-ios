# iOS 코드 원칙

새 코드와 리뷰의 기준입니다. 일반론 목록(SOLID, 객체지향 생활 체조 등)을 전부 적용하지 않고, Apple의 Swift·SwiftUI 관용구를 기준으로 이 프로젝트에 맞는 것만 골랐습니다.

기준 문서: [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/), SwiftUI 데이터 흐름(`@Observable`, 상태의 단일 출처), Swift Concurrency.

## 1. 공통 원칙

- **KISS · YAGNI**: 지금 필요한 것만 만듭니다. 서드파티 의존성을 추가하지 않고 표준 기능(`URLSession`, `MapKit`, `PhotosPicker`)을 먼저 씁니다.
- **관심사 분리**: 화면은 서버를 직접 부르지 않습니다. 서비스 프로토콜을 거칩니다.
- **불변성**: 기본은 `let`과 `struct`입니다. 바뀌어야 하는 상태만 `var`로 둡니다.
- **순수 함수로 규칙 분리**: 검증, 상태 판정, 날짜·가격 계산은 `Domain/`의 순수 함수로 두고 단위 테스트합니다. 예: `ExploreRules`, `ProviderRules`, `AuthValidation`.
- **Fail-Fast는 경계에서만**: 사용자 입력과 프로그래머 실수는 즉시 막습니다. 서버 응답은 관대하게 받습니다. 필드 하나가 이상하다고 앱이 죽으면 안 됩니다.

## 2. 계층 구조

```text
Features/<Feature>/
  Domain/          엔티티, 값 타입, 규칙, 검증 (순수 Swift)
  Application/     ViewModel, 상태 모델, 서비스 프로토콜 (SwiftUI import 금지)
  Infrastructure/  Live*Service, 저장소, 서버 호출
  Presentation/    SwiftUI View
App/AppServices.swift   구현체를 만드는 곳 (Composition Root)
```

- 의존 방향: `Presentation → Application → Domain`, `Infrastructure → Application`(프로토콜 구현).
- **`Application/`은 SwiftUI를 import하지 않습니다.** 화면 컴포넌트는 `Presentation/`에 둡니다. 네비게이션처럼 화면 상태가 필요하면 `Binding` 대신 클로저를 받습니다(`ExploreState.RouteStack`).
- **구현체는 `AppServices`에서만 만듭니다.** View와 ViewModel은 프로토콜을 기본값 인자로 받고, 테스트는 가짜 구현을 넣습니다.
- **서비스는 `APIClient`를 주입받습니다**: `init(client: APIClient = .shared)`. 서비스 안에서 `APIClient.shared`를 직접 부르지 않습니다.
- 계층은 폴더로만 나눕니다. Swift Package로 강제하지 않습니다(`public`이 대량으로 필요해서 이득보다 비용이 큽니다).

## 3. Swift 규칙

### 값 타입 우선
모델은 `struct`, 여러 화면이 공유하는 상태만 `@Observable class`, 동시 접근이 있는 상태는 `actor`로 둡니다.

### Swift Concurrency
- 화면 상태는 `@MainActor @Observable`로 둡니다.
- 공유 자원(세션, 토큰)은 `actor`로 직렬화합니다. 예: `APIClient`.
- 경계를 넘는 타입은 `Sendable`을 지킵니다.
- 늦게 도착한 응답이 화면을 덮지 않도록 요청마다 `Task`를 취소하거나 세대(generation)를 확인합니다.

### ID는 타입으로 감싸기
공간 ID와 신청 ID를 서로 바꿔 넘기는 실수를 컴파일러가 잡게 합니다.

```swift
struct SpaceID: Hashable, Codable, Sendable { let rawValue: Int64 }
struct ApplicationID: Hashable, Codable, Sendable { let rawValue: Int64 }
```

새 코드부터 적용하고, 기존 `Int64` ID는 기능을 손볼 때 바꿉니다.

### 조기 리턴
분기가 깊어지면 `guard ... else { return }`로 먼저 빠져나갑니다.

### Fail-Fast는 디버그에서
"있을 수 없는 상태"는 `assert`/`assertionFailure`로 개발 중에 드러냅니다. 출시 빌드에서는 크래시 대신 기본값으로 처리합니다. `fatalError`, `try!`는 쓰지 않습니다(정규식 리터럴처럼 컴파일 시점에 확정된 값은 예외).

### View는 작게
한 파일이 500줄을 넘거나 `@State`가 많아지면 하위 View로 나눕니다. 작은 View일수록 다시 그려지는 범위가 줄고 읽기 쉽습니다.

### 이름
Swift API Design Guidelines를 따릅니다. 축약하지 않고, 쓰는 쪽에서 문장처럼 읽히게 짓습니다.

### 시간 · 날짜
비즈니스 로직(`Domain/`·`Application/`·`Infrastructure/`)은 `Date()` / `ExploreDate.today`를 직접 호출하지 않고 `today: () -> Date` 또는 `now: Date` 기본값 인자로 주입받습니다. 테스트는 고정 날짜를 주입해 실행 시점과 무관하게 항상 같은 결과가 나오게 합니다.

## 4. 하지 않을 것

- **VIPER·완전한 클린 아키텍처**(유스케이스, Presenter, Router를 모두 둔 구조): SwiftUI와 맞지 않고 코드량만 늘어납니다.
- **CQRS**
- **객체지향 생활 체조 대부분**: 들여쓰기 한 단계, 한 줄에 점 하나, 인스턴스 변수 3개 이하, 일급 컬렉션, Getter 금지는 선언형 UI와 부딪힙니다. 조기 리턴과 ID 타입 감싸기만 가져옵니다.
- **DTO와 도메인 모델 분리**: 지금은 두 모양이 거의 같아 매핑 코드만 늘어납니다. 서버 응답 형식이 자주 바뀌기 시작하면 합니다.

## 5. Android와 구조 맞추기

iOS는 [Android 앱](https://github.com/TUK-Mobile-Programming-1-2/dasi-siheung-android)의 화면 흐름을 옮긴 앱입니다. 기능 이름, 규칙 이름, 오류 문구를 Android와 1:1로 맞춥니다. 한쪽에서 버그를 고치면 다른 쪽의 같은 위치를 바로 찾을 수 있어야 합니다.

| iOS | Android |
| --- | --- |
| `Explore/Domain/ExploreRules.swift` | `core-data/.../remote/Mappers.kt` |
| `Provider/Domain/ProviderRules.swift` | `feature-provider/.../ProviderData.kt`, `SpaceDraftLimits.kt` |
| `Auth/Domain/AuthValidation.swift` | `core-data/.../Auth.kt` |

Android와 다르게 동작해야 하면(푸시 제외, MapKit 사용 등) README의 "Android 대비 변경·제외 사항"에 적습니다.

## 6. 기존 코드에 적용하는 방식

이 문서 때문에 기존 코드를 한 번에 고치지 않습니다. **새 코드는 처음부터 따르고, 기존 코드는 기능을 고칠 때 그 범위에서 맞춥니다**(보이스카우트 규칙).

- 기능을 고치면서 그 기능의 ID를 타입으로 감싸고, 500줄 넘는 View를 나누고, 필요한 곳에 `assert`를 넣습니다.
- 리팩토링만 하는 변경은 기능 변경과 PR을 나눕니다. 리뷰하는 사람이 "동작이 바뀌었는지"를 따로 볼 수 있게 합니다.
- 구조 규칙(2장)은 이미 지켜지고 있으니, 어기는 변경은 리뷰에서 막습니다.

## 7. PR 체크리스트

- [ ] `Application/`에 `import SwiftUI`가 없다
- [ ] 화면이 `Live*Service`나 `APIClient`를 직접 만들지 않는다
- [ ] 새 규칙·검증 로직에 단위 테스트가 있다
- [ ] 비즈니스 로직에서 Date() / ExploreDate.today를 직접 호출하지 않고 주입받으며, 날짜 의존 테스트는 고정 날짜를 넘긴다
- [ ] `xcodebuild test -scheme DasiSiheung` 통과
- [ ] 화면 흐름을 바꿨다면 `DasiSiheungUITests` 스킴의 UI 스모크 테스트 통과
- [ ] Android와 동작이 달라졌다면 README에 적었다
