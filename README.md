# 호야 설치기 (HoyaKit)

윈도우 PC에 **개발 도구 + Herdr 원격 작업 환경**을 한 번에 깔아 주는 설치기.
Windows 10 / 11 (x64, `install.ps1`) · macOS (`install.sh`, 기본 bash 3.2 에서 동작).

## 실행

**내 PC** — `실행.bat` 더블클릭

**다른 PC (강의·직원)** — 파워셸에 한 줄 붙여 넣기

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -c "irm https://github.com/Hoya101/hoyakit/releases/latest/download/install.ps1 -OutFile ([IO.Path]::GetTempPath()+'hoyakit.ps1'); & ([IO.Path]::GetTempPath()+'hoyakit.ps1')"
```

**맥** — 터미널에 한 줄 붙여 넣기

```bash
/bin/bash -c "$(curl -fsSL https://github.com/Hoya101/hoyakit/releases/latest/download/install.sh)"
```

맥판은 Homebrew(맥용 설치 도구)로 깔고, 역할 메뉴·`--role`·`--dry-run`은 윈도우판과 같다. 차이는 아래 「맥판 차이」 참고.

> `irm … | iex` 형태를 쓰지 않는 이유: 윈도우 파워셸 5.1의 `irm` 은 GitHub 배포 파일을 서유럽 글자로 읽어서 한글 안내가 깨진다. 파일로 저장한 뒤 실행하면 한글이 그대로 나온다.

## 역할 메뉴

| 번호 | 역할 | 설치 내용 |
|---|---|---|
| 1 | 기본 개발 도구만 | Git, Node.js LTS, GitHub CLI, VS Code+한국어 팩, Claude Code / 선택: Python 3.12, Vercel CLI, Supabase CLI, Codex(기본 아니오) |
| 2 | 작업 PC | 1번 + Herdr, 절전 끄기, OpenSSH 서버, 비밀번호 안내, Tailscale, 방화벽 규칙(선택), 키 등록 도우미 + Claude 전역 설정(선택) |
| 3 | 조종 PC | Git, Node.js, VS Code, Claude Code, Tailscale, Herdr, OpenSSH 클라이언트(없을 때만), SSH 키, 공개 키 복사, 작업 PC에 키 등록(선택), 접속 테스트 |
| 4 | 직접 고르기 | 항목마다 y/n |
| 5 | 기본 + Herdr | 1번 + Herdr + Aside 브라우저(선택, 기본 예). Tailscale·SSH·방화벽·절전 설정 없음 (`실행_Herdr.bat` 더블클릭도 같음) |

## 옵션

| 옵션 | 뜻 |
|---|---|
| `-Role 작업PC` / `조종PC` / `기본` / `Herdr` | 메뉴 없이 바로 실행 (강의 때 빠르게) |
| `-DryRun` | 아무것도 설치·변경하지 않고 할 일만 보여 줌 |
| `-Login` (맥 `--login`) | 설치는 건너뛰고 계정 로그인·**계정 바꾸기** → 작동 확인 → Herdr·VS Code 열기만 함 |
| `-ExportKeyHelper 경로` | 키등록.ps1 만 저장 (개발용) |

예) `실행.bat -DryRun -Role 작업PC`

설치가 끝나면 자동으로 이어서 한다:
1. **계정 로그인** — 깔린 도구 중 로그인 안 된 것만 묻는다 (Claude Code, GitHub, Vercel, Supabase, Codex). 각 도구의 공식 로그인 명령(브라우저 승인)을 쓰고, 설치기는 비밀번호·토큰을 보지 않는다. GitHub 로그인 뒤 git 이름·이메일이 비어 있으면 GitHub 계정 이름과 noreply 주소로 채운다.
   - **계정 바꾸기** — 이미 로그인된 계정을 보여 주고 다른 사람 계정이면 로그아웃 → 다시 로그인한다 (위 5개 + Tailscale, 기본값 아니오). Tailscale 주소가 바뀌면 CLAUDE.md 의 개발 서버 주소도 고친다. 계정 이름은 기록 파일에 남기지 않는다.
2. **작동 확인** — 새 창과 같은 조건에서 도구마다 버전을 찍어 본다.
3. **프로그램 열기** — Herdr·VS Code 를 열지 묻는다. 5번(기본 + Herdr)은 Herdr·Aside 만 열고, 계정 바꾸기에서 Tailscale 도 뺀다.

## 설치 방법 출처

| 프로그램 | 방법 |
|---|---|
| Git / Node.js LTS / GitHub CLI / VS Code / Python 3.12 / Tailscale | winget (`Git.Git`, `OpenJS.NodeJS.LTS`, `GitHub.cli`, `Microsoft.VisualStudioCode`, `Python.Python.3.12`, `Tailscale.Tailscale`) — 2026-12-20 확인 |
| VS Code 한국어 팩 | `code --install-extension MS-CEINTL.vscode-language-pack-ko` |
| Claude Code | 공식 `irm https://claude.ai/install.ps1 \| iex` |
| Herdr | 공식 `irm https://releases.herdr.dev/app/install.ps1 \| iex` (herdr.dev/download) |
| Aside 브라우저 (5번·직접 고르기) | winget 에 없어 공식 aside.com/download 의 설치 파일 → 서명(At Your Side Inc) 확인 후 실행. 윈도우 10 22H2 이상 |
| Codex | 공식 `irm https://chatgpt.com/codex/install.ps1 \| iex`. winget 판(`OpenAI.Codex`)은 실행 파일만 있어 "no complete local package" 오류가 나서 쓰지 않음 (있으면 바꿈) |
| Vercel CLI | `npm i -g vercel` |
| Supabase CLI | GitHub `supabase/cli` 공식 배포 zip + `checksums.txt` 지문(SHA-256) 확인 → `%LOCALAPPDATA%\HoyaKit\bin` |

## 맥판 차이 (`install.sh`)

| 항목 | 맥에서는 |
|---|---|
| 설치 도구 | Xcode 명령줄 도구 → Homebrew (공식 설치 스크립트) |
| 프로그램 | `brew install git node gh python@3.12 supabase/tap/supabase`, `brew install --cask visual-studio-code tailscale-app codex` — 2026-12-20 formulae.brew.sh 확인 |
| Claude Code / Herdr (Herdr 는 애플 실리콘 맥만) | 공식 `curl -fsSL https://claude.ai/install.sh \| bash` / `curl -fsSL https://releases.herdr.dev/app/install.sh \| sh` |
| Aside 브라우저 | `brew install --cask aside` (macOS 15 이상) |
| 절전 끄기 | `sudo pmset -c sleep 0` (전원 연결 시 잠자기만, 화면 끄기는 그대로) |
| SSH 서버 | 「원격 로그인」 켜기. 명령이 막히면 설정 → 일반 → 공유 화면을 열어 안내 |
| Node.js | LTS 가 아니라 Homebrew 의 최신판 (`brew install node`) |
| 개발 서버 규칙 | `0.0.0.0` 대신 이 Mac 의 Tailscale 주소로만 띄움 (같은 와이파이에 열리지 않게) |
| 방화벽 규칙 | 맥 방화벽은 앱 단위라 규칙을 만들지 않음. 개발 서버 첫 실행 때 「허용」 안내 |
| 키 등록 도우미 | `~/.hoyakit/키등록.sh` + 데스크탑 `SSH 키 등록.command` (`~/.ssh/authorized_keys` 만 사용) |
| 조종 Mac → 작업 PC 키 등록 | 작업 PC 가 윈도우면 파워셸 원격 등록(두 곳 + 권한 정리), 맥이면 `ssh-copy-id` |
| 기록 | `~/Library/Logs/HoyaKit/설치_날짜시간.log` |
| 관리자 비밀번호 | macOS 의 sudo·Homebrew 가 직접 묻는다. 설치기는 받지 않는다 |

## 만드는 것·남기는 것

- 기록: `%LOCALAPPDATA%\HoyaKit\logs\설치_날짜시간.log`
- 작업 PC: `%LOCALAPPDATA%\HoyaKit\키등록.ps1` + 바탕화면 `SSH 키 등록` 바로가기
- Supabase 규칙(선택, 기본값 예): `~/.claude/CLAUDE.md` 끝에 「새 프로젝트는 서울, 표·저장 폴더 이름 앞에 프로젝트 이름」을 추가. 모든 역할에서 묻고, 이미 있으면 건너뜀
- 방화벽 규칙: Tailscale 주소(`100.64.0.0/10`)에서 개발 서버 포트(TCP 3000-3010, 4173, 4200, 5000-5010, 5173-5183, 8000-8010, 8080-8090)만 허용. 예전 판이 만든 「모든 포트」 규칙은 다시 실행하면 이걸로 바뀜
- 관리자 권한은 OpenSSH 서버·클라이언트, 방화벽 규칙, 키 등록 단계에서만 따로 요청

## 하지 않는 것

- 스마트 앱 컨트롤 끄기 같은 되돌릴 수 없는 시스템 설정 변경
- 비밀번호·토큰 입력받기나 저장
- 동의 없는 bypass 설정, 묻지 않고 만드는 바로가기 (전역 bypass·cc·cx 는 설치 중에 묻고 기본값은 「아니오」)
- 외부로 정보 전송

## 파일

| 파일 | 내용 |
|---|---|
| `install.ps1` | 설치기 본체 — 윈도우 (한 파일로 완결, UTF-8 BOM) |
| `install.sh` | 설치기 본체 — 맥 (한 파일로 완결, 키등록 도우미 포함) |
| `키등록.ps1` | 작업 PC용 키 등록 도우미 (`install.ps1 -ExportKeyHelper` 로 만든 것과 같음) |
| `실행.bat` | 더블클릭 실행 |
| `실행_Herdr.bat` | 더블클릭하면 메뉴 없이 5번(기본 + Herdr) 실행 |
| `사용설명서.md` | 직원·강의용 사용법과 문제 해결 |
| `대화기록.md` | 오토프로그 분석 기록 (참고만, 코드는 가져오지 않음) |
| `_old\` | 예전 파일 보관 |
