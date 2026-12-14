# 스도쿠

Flutter로 만든 한국어 오프라인 스도쿠 앱입니다. 6개 난이도에서 10,000문제를 풀 수 있고, 진행 중인 게임과 메모는 기기에 저장됩니다.

## 플레이 방법

빈칸을 누르고 숫자를 입력합니다. 직접 입력한 숫자를 다시 누르면 지워집니다. 같은 숫자를 여러 칸에 넣을 때는 홈 또는 게임 설정에서 **숫자 우선 입력**을 켜세요.

| 키패드 배치 | 메모 | 숫자 |
| --- | --- | --- |
| 9×1 두 줄 | 위 | 아래 |
| 3×3 나란히 | 왼쪽 | 오른쪽 |

- **여러 칸 메모** — 빈칸을 드래그한 뒤 메모 숫자를 누릅니다. 선택을 유지한 채 다른 후보도 추가할 수 있습니다. 입력 가능한 칸에 해당 후보가 모두 있으면 한 번에 지웁니다. 다른 칸을 탭하면 선택이 풀립니다.
- **충돌 확인** — 같은 행·열·박스에 이미 있는 숫자는 해당 칸의 메모에서 제외합니다. 메모 충돌은 실수로 세지 않습니다.
- **풀이 도구** — 실행 취소, 다시 실행, 지우기, 후보 채우기, 힌트를 제공합니다. 설정에서 다크 모드, 햅틱, 애니메이션, 타이머 표시, 메모 자동 제거를 조정할 수 있습니다.

## 힌트

현재 메모에서 이미 처리한 후보 제거는 건너뜁니다. 일부 후보만 적어 둔 경우를 고려해 메모에 없는 숫자도 논리적으로 제외할 수 있는지 확인합니다.

단일 후보와 부분집합, X-Wing, Swordfish, Jellyfish, Skyscraper, 색칠 기법 등을 검사합니다. 빌드 6에서는 W-Wing, X-Chain, XY-Chain, AIC, ALS-XZ, Cell Forcing Chain을 추가했습니다. 체인 설명에서 R은 행, C는 열이며, R2C3≠5는 2행 3열의 후보 5를 제외한다는 뜻입니다.

지원하는 기법으로 진행하기 어려우면 모순 추론을 시도하고, 마지막에는 한 칸 정답 공개를 제안합니다. **적용**을 눌러야 풀이가 바뀝니다.

## 개발과 검증

Dart SDK 요구 버전은 [pubspec.yaml](pubspec.yaml)에서 확인할 수 있습니다. iOS 빌드에는 macOS와 Xcode가 필요합니다.

```sh
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run -d <기기-ID>
```

[게임 화면](lib/screens/game_page.dart)에서 입력과 피드백을 처리합니다. [기본 힌트 엔진](lib/game/sudoku_logic.dart)과 [체인 및 집합 추론](lib/game/chain_hints.dart)은 화면과 분리되어 있습니다. [개발 인수인계 문서](PROJECT_HANDOFF.md)에 플랫폼별 작업 기록이 있습니다.

## iPhone용 Release 파일 만들기

프로젝트 루트에서 실행합니다. 아래 숫자 7은 다음 빌드 예시이며 배포할 때마다 올립니다. 패키징에는 Python 3가 필요합니다.

```sh
flutter build ios --release --no-codesign --build-number=7
python3 tool/package_ios.py
```

[패키징 스크립트](tool/package_ios.py)는 `build/ios/ipa/`에 한국 시간 기준 날짜·시각과 빌드 번호를 붙여 IPA와 전송용 ZIP을 만듭니다.

1. `sudoku-YYYYMMDD-HHMMSS-bN-AirDrop.zip`을 아이폰으로 전송합니다.
2. 파일 앱에서 ZIP을 한 번 풀어 안에 있는 `.ipa`를 꺼냅니다.
3. 이 IPA는 서명 전 파일입니다. SideStore의 **My Apps**에서 IPA를 선택해 서명하고 설치합니다.

## 퍼즐 출처

[Sudoku Exchange Puzzle Bank](https://github.com/grantm/sudoku-exchange-puzzle-bank)의 퍼블릭 도메인 문제를 사용합니다. 입문·쉬움·보통·어려움은 각각 2,000문제, 전문가는 1,530문제, 마스터는 470문제입니다. 난이도 분류 기준은 [퍼즐 목록 정보](assets/puzzles/manifest.json)에 있습니다.
