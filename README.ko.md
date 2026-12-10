![Sparekey: AI 에이전트가 Mac 잠금을 풀고 작업한 뒤 다시 잠급니다](docs/assets/banner.png)

Sparekey는 AI 에이전트가 이미 로그인된 본인 Mac의 잠금을 풀고, 작업하는 동안 화면을 가린 뒤, 작업이 끝나면 다시 잠그게 하는 macOS CLI입니다.

[English](README.md) · 한국어 · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [Español](README.es.md)

## 동작 방식

1. 에이전트가 `sparekey unlock`을 실행합니다. 본인 계정으로 실행되는 서명된 helper가 잠금 화면을 확인하고, 로그인 Keychain에 저장한 암호를 입력한 뒤 디스플레이를 가립니다.
2. 에이전트는 가림막 아래에서 작업합니다. 에이전트의 스크린샷에는 데스크톱이 보이고, Mac 앞의 사람에게는 가림막이 보입니다.
3. 에이전트는 잠금 해제 때 받은 토큰으로 `sparekey lock`을 실행합니다. 그 전에 돌아왔다면 **Take Control**을 누르고 Touch ID나 암호로 확인하세요. 화면이 돌아오고 에이전트는 더 이상 Mac을 다시 잠글 수 없습니다.

![에이전트가 작업할 때의 Sparekey 가림막](docs/assets/cover.png)

## 요구 사항

- macOS 13 이상, 본인 계정이 이미 로그인된 상태. 시동 시 FileVault 잠금 해제, 다른 사람 로그인, 다른 계정 잠금 해제는 할 수 없습니다.
- Swift 5.9 이상이 포함된 Xcode Command Line Tools. Homebrew는 소스에서 빌드합니다.
- 잠금이 풀린 Mac의 로컬 터미널. setup은 `sudo` 없이 일반 사용자로 실행합니다.

## 설치

```sh
brew install yoonpooh/tap/sparekey
sparekey setup
sparekey doctor
```

setup은 helper 사본에 서명하고, 로그인 암호를 로그인 Keychain에 저장하고, 사용자별 LaunchAgent를 시작한 뒤, 설치할 에이전트 스킬을 묻습니다. 질문 없이 진행하려면 `--skill codex`, `--skill claude`, `--skill claude,codex`, `--no-skill` 중 하나를 붙입니다.
암호는 setup의 숨김 입력에만 입력하세요. macOS가 서명 키 사용을 물으면 **항상 허용**이 아니라 **허용**을 고릅니다. setup이 안내하면 시스템 설정 > 개인정보 보호 및 보안 > 손쉬운 사용에서 helper를 켭니다.

`sparekey doctor`가 `All checks passed.`로 끝나면 에이전트가 Sparekey를 쓸 수 있습니다. 스킬을 불러오도록 새 에이전트 대화를 시작하세요.

소스에서 빌드하려면 이 저장소를 clone한 뒤 `swift build -c release`, `.build/release/sparekey setup`을 실행합니다. helper는 `~/Library/Application Support/sparekey/bin/sparekey`에 설치되므로, 이름만으로 실행하려면 `PATH`에 있는 디렉터리로 링크하세요.

## 0.3.17에서 업그레이드

```sh
brew upgrade sparekey
sparekey setup
sparekey doctor
sparekey --version
```

setup을 실행하기 전에는 백그라운드 helper가 아직 0.3.17이라 명령이 `helper_version_mismatch`로 실패합니다. setup은 이전과 같은 서명 ID로 helper를 교체합니다. 처음에 `--identity NAME`으로 설정했다면 같은 옵션을 다시 붙이세요.
helper가 저장된 암호를 계속 읽을 수 있으면 setup은 암호를 다시 묻지 않습니다. 손쉬운 사용이 꺼져 있다고 나오면 setup 안내를 따르세요.
0.3.17이 설치한 스킬은 묻지 않고 업데이트됩니다. 직접 수정한 스킬은 먼저 확인을 받고 `SKILL.md.bak`을 남깁니다.
doctor가 `All checks passed.`로 끝나고 버전이 `sparekey 2.0.0`이면 업그레이드가 끝난 것입니다. 그다음 새 에이전트 대화를 시작하세요.

## 사용

설치된 스킬이 에이전트에게 언제 잠금을 풀고 어떻게 정리할지 알려 줍니다. 잠긴 Mac에서 직접 실행하려면 다음과 같습니다.

```sh
sparekey probe --json
sparekey unlock --json
sparekey lock --lock-token "$TASK_LOCK_TOKEN" --json
```

`probe`는 화면을 깨우고 암호를 건드리지 않은 채 로그인 입력란을 확인합니다. `unlock`이 성공하면 `lockToken`을 돌려줍니다. 외부에 노출하지 말고 작업이 끝날 때 `lock`에 넘기세요. `probe`가 이미 토큰과 함께 `state: "unlocked"`를 돌려주면 `unlock`은 건너뜁니다.
`TASK_LOCK_TOKEN`은 그 토큰을 담는 자리표시자이며 설정값이 아닙니다. 처음부터 잠금이 풀려 있던 Mac은 다시 잠그지 말고, 작업 정리에 `--force`를 쓰지 말고, `relock_revoked`가 나오면 Mac을 그대로 두세요.

모든 명령, 옵션, JSON 필드, 종료 코드는 [CLI 레퍼런스](docs/CLI.md)에 있습니다. 설정 파일 대신 옵션을 씁니다. `unlock --no-cover`는 한 번만 가림막을 생략하고, `setup --reset-password`는 저장된 암호를 바꾸며, `sparekey skill install --agent codex`는 나중에 스킬을 추가합니다.

## 안전

설치 전에 [보안 정책](SECURITY.md)을 읽어 주세요.

- 본인 계정으로 실행되는 모든 프로세스가 helper에 잠금 해제를 요청할 수 있으니, 신뢰하는 개인 계정에서만 쓰세요. helper는 네트워크가 아니라 비공개 로컬 소켓에서만 요청을 받습니다.
- helper는 암호를 읽기 전에 콘솔 세션, Apple이 서명한 `loginwindow`, 계정 이름, 보안 암호 입력란을 확인하고 시도당 최대 한 번만 제출합니다. 30초 제한과 차단기가 반복 시도를 막습니다.
- 가림막은 화면을 가릴 뿐 잠금이 아닙니다. Mac 앞의 사람은 보이지 않는 상태로 입력할 수 있습니다. 토큰은 60분 화면 유지가 끝나거나, Mac이 잠기거나, helper가 다시 시작되어도 만료됩니다.
- 로그인 암호를 채팅, 명령 인자, 환경 변수에 넣지 말고 잠금 토큰을 로그에 남기지 마세요.

## 문제 해결

먼저 `sparekey doctor`를 실행합니다. doctor는 설치와 권한을 확인하며, 현재 잠금 화면을 풀 수 있는지는 확인하지 않습니다.

| 코드 | 조치 |
| --- | --- |
| `not_set_up`, `helper_not_running`, `helper_version_mismatch` | 로컬 터미널에서 `sparekey setup`을 실행합니다. |
| `accessibility_missing` | 개인정보 보호 및 보안 > 손쉬운 사용에서 helper를 켭니다. 이미 켜져 있으면 제거 후 다시 추가하고 setup을 다시 실행합니다. |
| `credential_unavailable` | 로컬에서 setup을 다시 실행하고, 물으면 암호를 입력합니다. |
| `breaker_tripped`, `unlock_not_confirmed` | 시도를 멈춥니다. 암호가 바뀌었다면 로컬에서 `sparekey setup --reset-password`를 실행합니다. |
| `rate_limited` | 30초 기다립니다. 반복 재시도하지 마세요. |
| `login_account_mismatch`, `login_window_unsupported`, `field_not_ready` | 멈추고 오류를 읽습니다. 확인되지 않은 입력란에는 아무것도 입력하지 않습니다. |
| `relock_revoked` | 사용자가 제어권을 가져갔습니다. Mac을 그대로 둡니다. |
| `display_sleep_not_confirmed` | 이미 잠겼을 수 있습니다. 다른 조치 전에 `sparekey status`를 확인합니다. |

에이전트가 시도할 수 있는 제한적인 대화상자 복구는 [에이전트 스킬](skills/sparekey/SKILL.md)에 있습니다. probe가 실패해도 암호는 제출되지 않습니다.

## 제거

로컬 터미널에서 `sparekey uninstall`을 실행한 뒤 `brew uninstall sparekey`를 실행합니다. uninstall은 helper, 저장된 암호, LaunchAgent, 런타임 파일, Sparekey가 설치한 스킬을 지웁니다. 서명 ID, 손쉬운 사용 항목, 직접 수정한 스킬은 남깁니다.

## 개발

```sh
scripts/check.sh
python3 scripts/render-assets.py
```

`scripts/check.sh`는 설치된 helper나 잠금 상태를 건드리지 않고 CI 검사를 모두 실행합니다. 열쇠 마크, 가림막, 배너를 바꾼 뒤에는 `scripts/render-assets.py`를 다시 실행하세요. helper와 같은 코드로 `docs/assets`의 이미지를 다시 그립니다. [shimmer 렌더러](scripts/render-shimmer/README.md)는 가림막 애니메이션을 화면 밖에서 샘플링합니다. [서명 스파이크](scripts/spike/README.md)는 로컬 Keychain과 LaunchAgent 상태를 바꾸므로 의도할 때만 실행하세요.

릴리스 이력은 [변경 기록](CHANGELOG.md)에 있습니다. 잠금 화면 접근 방식은 [Cindy](https://github.com/makecindy/cindy)를 참고했으며, Sparekey는 독립적인 구현입니다.

## 라이선스

[MIT](LICENSE), copyright yoonpooh.
