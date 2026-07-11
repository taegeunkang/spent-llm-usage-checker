# Spent — Claude Code · Codex 메뉴 바 사용량 표시기 설계

## 목표

Spent는 macOS 메뉴 바 앱으로, 사용자가 이미 설치하고 로그인한 Claude Code와 Codex를 자동 탐색해 두 제품의 정확한 제한 사용량을 표시한다. 앱은 별도 로그인이나 API 키 입력을 요구하지 않으며, 사용량을 추정하지 않는다.

## 범위

- Claude Code의 5시간 및 7일 사용률과 reset 시각 표시
- Codex가 보고하는 제한 창의 사용률과 reset 시각 표시; 창 길이가 300분/10,080분이면 각각 5h/7d로 표시
- 로그인 셸의 PATH 및 알려진 설치 경로에서 CLI 자동 탐색
- 메뉴 바 표시, 상세 팝오버, 마지막 갱신 시각, 수동 새로고침
- 로그인 시 시작 옵션과 Claude 상태 줄 연동 안내

다음은 초기 버전 범위 밖이다: API 키 사용량, 팀·조직별 세부 분석, 사용량 추정, 원격 백엔드, 계정 토큰 읽기, 대화·프롬프트·프로젝트 내용 수집.

## 제품 원칙

1. 공급자가 보고한 값만 표시한다. 수치가 없거나 유효하지 않으면 `—` 또는 `확인 불가`로 표시한다.
2. 모든 처리는 로컬에서 수행한다. 앱은 외부 분석·동기화 서버로 통신하지 않는다.
3. 계정 토큰과 Claude 입력 전체를 보관하거나 전송하지 않는다.
4. Spent는 사용자의 Claude Code 설정 파일을 쓰거나 수정하지 않는다.
5. 각 수치에는 관측 시각을 연결해 현재 값이 아닌 마지막 공급자 보고 스냅샷임을 명확히 한다.

## 구성요소

### 메뉴 바 앱

SwiftUI `MenuBarExtra` 기반의 LSUIElement 앱이다. `UsageStore`가 두 공급자의 스냅샷을 보관하고, 메뉴 바와 팝오버 UI에 읽기 전용 상태를 제공한다.

### CLI 탐색기

`CLIResolver`는 사용자의 로그인 셸에서 `command -v codex`와 `command -v claude`를 실행하고, 실패하면 알려진 설치 위치를 검사한다. 얻은 경로는 검증된 절대 경로로 저장한다. 모든 후속 실행은 셸 문자열이 아니라 `Process`의 인수 배열로 수행한다.

탐색 결과는 제품별로 `missing`, `installed`, `signedOut`, `unsupported`, `available` 상태를 가진다. 실행 파일이 없거나 로그인되지 않은 경우 앱은 로그인·설치를 시도하지 않는다.

### Codex 공급자

`CodexUsageProvider`는 발견된 Codex CLI의 `app-server` stdio 프로토콜을 사용한다.

1. `codex app-server` 프로세스를 앱 내부에서 시작한다.
2. 프로토콜 초기화 후 `account/rateLimits/read`를 요청한다.
3. `primary`, `secondary` 각각의 `usedPercent`, `resetsAt`, `windowDurationMins`를 `UsageWindow`로 정규화한다.
4. 응답 검증 후 프로세스를 종료한다.

시작 시, 메뉴를 열 때, 수동 새로고침 시, 그리고 앱이 활성 상태인 동안 60초마다 읽는다. 프로토콜이 experimental이므로, 앱은 CLI 버전별 허용 프로토콜 범위를 갖고 예상 필드·값 범위를 통과할 때만 표시한다. 비호환 응답은 `지원되지 않는 Codex 버전`으로 처리한다.

### Claude Code 공급자

Claude Code의 공식 custom status line 입력에 포함되는 `rate_limits` 데이터를 사용한다. Claude.ai Pro/Max 구독자에게는 첫 API 응답 뒤 `five_hour`와 `seven_day`의 `used_percentage`, `resets_at`가 전달된다.

Spent는 Claude Code 설치와 기존 Spent relay 스냅샷만 자동 감지한다. 사용자가 안내에 따라 Claude status line에 직접 relay를 등록했을 때, helper는 stdin JSON에서 `rate_limits.five_hour`와 `rate_limits.seven_day`의 사용률·reset epoch만 추출하고 관측 시각은 기록 시점에 생성한다. 추출 결과만 `~/Library/Application Support/Spent/claude-usage.json`에 원자적으로 쓰고 권한을 `0600`으로 지정하며, 앱은 파일 감시로 스냅샷을 반영한다.

스냅샷이 없으면 화면은 `Claude 연동하기`를 제공한다. 이 버튼은 status line 명령을 복사하고 Claude 설정 파일을 열어, 사용자가 직접 추가하도록 안내한다. Spent는 `~/.claude/settings.json`을 쓰거나 복원·제거하지 않는다. 기존 custom status line이 있으면 이를 보존한 채 relay를 함께 호출하도록 안내한다.

Claude 제공 값은 이벤트 기반이다. 따라서 앱은 해당 값이 마지막 Claude API 응답 당시 정확했던 스냅샷임을 표시하며, 일정 시간 뒤에는 `갱신 필요` 상태로 바꾼다. 추정하거나 오래된 숫자를 최신 값처럼 표시하지 않는다.

## 공통 데이터 모델

`UsageSnapshot`은 provider, CLI version, observedAt, windows, freshness, availability를 가진다. `UsageWindow`는 durationMinutes, usedPercent, resetsAt를 가진다. 화면은 기간 문자열을 값에서 계산한다. 300분은 `5h`, 10,080분은 `7d`, 그 외는 `N분` 또는 `N시간`으로 표현한다. 제품별 기간을 하드코딩하지 않는다.

## UI

메뉴 바에는 제품별 공식 마크를 작은 monochrome template 이미지로 표시하고, 그 오른쪽에 짧은 사용률을 둔다. 예시는 다음과 같다.

`[Codex mark] 5h 38% · 7d 61%   [Claude mark] 5h 22% · 7d 47%`

- 두 제품 마크는 공식 배포 자산을 벡터 PDF asset으로 포함한다. 배포 전 각 브랜드 사용 조건을 검토한다.
- 메뉴 바 공간이 부족하면 마크와 가장 가까운 제한 창 한 개만 보이고, 전체 값은 팝오버에 유지한다.
- 값이 없으면 마크와 `—`를 표시한다. 오류 아이콘이나 색만으로 상태를 전달하지 않는다.
- 팝오버는 제품별 섹션에 두 제한 창, 사용률, reset 로컬 시각, 마지막 보고 시각, 상태 문구를 표시한다.
- 아이콘에는 `Codex 사용량`, `Claude Code 사용량` 접근성 레이블을 제공한다.

## 오류 및 신선도 정책

- CLI 없음: `설치되지 않음`
- 로그인 없음: `CLI 로그인 필요`
- 지원하지 않는 인증 방식/API 키: `이 계정 유형의 제한 정보 없음`
- Claude 첫 응답 전: `Claude에서 첫 요청 후 표시`
- Claude relay 미연동: `Claude 연동하기`
- 기존 Claude status line 존재: `기존 status line 유지 — 안내에 따라 relay 추가`
- Codex 프로토콜 오류 또는 예상 밖 응답: `지원되지 않는 Codex 버전`
- 마지막 보고가 신선도 TTL을 초과: 수치 대신 `갱신 필요`; 원래 관측 시각은 팝오버에 남김

모든 오류는 제품별로 격리한다. Codex 오류가 Claude 표시에 영향을 주지 않으며 그 반대도 마찬가지다.

## 보안 및 배포

- 앱과 status-line helper는 Developer ID 서명·notarization한다.
- helper의 경로는 업데이트 후에도 유지되는 Application Support 내부의 고정 경로를 사용한다.
- helper 파일과 사용량 스냅샷은 사용자 소유·0600 권한으로 유지한다.
- 로그에는 오류 코드와 CLI 버전만 남기고 사용률·reset 시각·입력 JSON은 기록하지 않는다.

## 검증 전략

- CLIResolver: PATH, zsh 로그인 셸, 누락, 잘못된 실행 파일 케이스
- CodexUsageProvider: app-server JSON-RPC 정상 응답, 로그인 없음, 필드 누락, 지원하지 않는 프로토콜, primary/secondary 기간 변형
- Claude relay: 입력 JSON에서 허용 세 필드만 기록하는지, rate_limits 누락, 원자적 파일 교체, 0600 권한, 설정 파일을 전혀 수정하지 않는지
- UsageStore/UI: TTL 전후, 부분 실패, 기간 라벨, reset 시각·로케일, 좁은 메뉴 바 레이아웃, VoiceOver 레이블
- 수동 검증: 두 CLI가 로그인된 Mac에서 앱 시작·메뉴 열기·새로고침·CLI 업데이트·Claude 연동 안내를 확인

## 결정 및 위험

Codex app-server는 experimental이므로 CLI 업데이트에 따라 호환성이 깨질 수 있다. 버전 게이트와 스키마 검증으로 잘못된 값을 표시하는 대신 `지원되지 않음`으로 실패한다.

Claude Code는 공식 status line 데이터가 API 응답 뒤에야 생기며, 다른 장치나 웹의 사용을 즉시 관측하지 못할 수 있다. 따라서 마지막 보고 시각과 신선도 상태를 제품의 정확성 약속 일부로 취급한다.
