# Spent 네이티브 앱 번들 설계

## 목표

Xcode가 단일 `Spent` 실행 파일 대신 `Spent.app`을 빌드·실행하게 하여, Dock·Finder·앱 전환기에 정식 `AppIcon`을 표시한다.

## 구조

- `Spent.xcodeproj`에 macOS Application 타깃 `Spent`와 Command Line Tool 타깃 `SpentRelay`를 둔다.
- 두 타깃은 기존 `Sources/SpentCore` 소스를 각각 컴파일한다. 앱 타깃은 `Sources/Spent/App` 중 SwiftPM 전용 진입점 `SpentApp.swift`를 제외하고, `Native/SpentNativeApp.swift`를 진입점으로 사용한다.
- 앱 타깃은 기존 제품 로고와 AppIcon 자산을 `Spent.app/Contents/Resources`에 복사한다.
- 앱 타깃은 `SpentRelay`를 `Spent.app/Contents/MacOS/SpentRelay`로 복사한다. 기존 앱의 sibling 실행 파일 탐색이 그대로 동작한다.
- `CFBundleIconName=AppIcon`, `LSUIElement=true`를 Info.plist에 지정한다. 네이티브 앱일 때는 커스텀 Dock 타일을 사용하지 않고 번들 AppIcon을 사용한다.

## AppIcon

- `spent_logo.png`를 AppIcon의 각 macOS 해상도로 리사이즈해 `Native/Assets.xcassets/AppIcon.appiconset`에 넣는다.
- Xcode Asset Catalog 컴파일러가 `Assets.car`와 앱 아이콘 메타데이터를 앱 번들에 생성한다.
- 기본 아이콘은 투명 전경 레이어를 유지하고, macOS의 정식 앱 아이콘 파이프라인이 Dock 표시를 관리한다.

## 검증

- `xcodebuild -project Spent.xcodeproj -scheme Spent -configuration Debug build CODE_SIGNING_ALLOWED=NO`가 `build/Debug/Spent.app`을 생성한다.
- `plutil`로 `CFBundleIconName`, `LSUIElement`을 확인한다.
- 번들에 `Contents/MacOS/SpentRelay`, `Contents/Resources/spent_logo.png`, `Contents/Resources/Assets.car`가 있는지 확인한다.
- 기존 SwiftPM 테스트와 Release 빌드도 계속 통과해야 한다.
