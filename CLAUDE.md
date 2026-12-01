# CLAUDE.md

코드를 쓰거나 리뷰하기 전에 [docs/code-principles.md](docs/code-principles.md)를 읽고 따릅니다.

- 빌드·테스트: `xcodebuild test -project DasiSiheung.xcodeproj -scheme DasiSiheung -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`
- UI 스모크 테스트(실서버, 조회 전용): 같은 명령에서 `-scheme DasiSiheungUITests`
- `DasiSiheung/` 폴더는 Xcode 동기화 폴더라 안의 파일이 모두 앱 리소스가 됩니다. 도구 상태 파일이 생기지 않도록 셸 작업 폴더를 `DasiSiheung/` 안으로 옮기지 않습니다.
- 운영 서버에 쓰기 요청(신청, 채팅 전송, 글쓰기)을 보내지 않습니다.
