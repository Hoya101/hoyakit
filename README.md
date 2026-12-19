# 호야 설치기 (HoyaKit)

윈도우 PC에 **개발 도구 + Herdr 원격 작업 환경**을 한 번에 깔아 주는 설치기.
Windows 10 / 11 (x64), 윈도우 파워셸 5.1 이상. **맥(macOS)은 아직 지원하지 않는다.**

## 실행

**내 PC** — `실행.bat` 더블클릭

**다른 PC (강의·직원)** — 파워셸에 한 줄 붙여 넣기

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -c "irm https://github.com/Hoya101/hoyakit/releases/latest/download/install.ps1 -OutFile $env:TEMP\hoyakit.ps1; & $env:TEMP\hoyakit.ps1"
```

> `irm … | iex` 형태를 쓰지 않는 이유: 윈도우 파워셸 5.1의 `irm` 은 GitHub 배포 파일을 서유럽 글자로 읽어서 한글 안내가 깨진다. 파일로 저장한 뒤 실행하면 한글이 그대로 나온다.

## 역할 메뉴

| 번호 | 역할 | 설치 내용 |
|---|---|---|
| 1 | 기본 개발 도구만 | Git, Node.js LTS, GitHub CLI, VS Code+한국어 팩, Claude Code / 선택: Python 3.12, Vercel CLI, Supabase CLI, Codex(기본 아니오) |
| 2 | 작업 PC | 1번 + Herdr, 절전 끄기, OpenSSH 서버, 비밀번호 안내, Tailscale, 방화벽 규칙(선택), 키 등록 도우미 + Claude 전역 설정(선택) |
| 3 | 조종 PC | Git, VS Code, Claude Code, Tailscale, Herdr, SSH 키, 공개 키 복사, 작업 PC에 키 등록(선택), 접속 테스트 |
| 4 | 직접 고르기 | 항목마다 y/n |

## 옵션

| 옵션 | 뜻 |
|---|---|
| `-Role 작업PC` / `조종PC` / `기본` | 메뉴 없이 바로 실행 (강의 때 빠르게) |
| `-DryRun` | 아무것도 설치·변경하지 않고 할 일만 보여 줌 |
| `-ExportKeyHelper 경로` | 키등록.ps1 만 저장 (개발용) |

예) `실행.bat -DryRun -Role 작업PC`

## 설치 방법 출처

| 프로그램 | 방법 |
|---|---|
| Git / Node.js LTS / GitHub CLI / VS Code / Python 3.12 / Tailscale / Codex | winget (`Git.Git`, `OpenJS.NodeJS.LTS`, `GitHub.cli`, `Microsoft.VisualStudioCode`, `Python.Python.3.12`, `Tailscale.Tailscale`, `OpenAI.Codex`) — 2026-12-20 확인 |
| VS Code 한국어 팩 | `code --install-extension MS-CEINTL.vscode-language-pack-ko` |
| Claude Code | 공식 `irm https://claude.ai/install.ps1 \| iex` |
| Herdr | 공식 `irm https://releases.herdr.dev/app/install.ps1 \| iex` (herdr.dev/download) |
| Vercel CLI | `npm i -g vercel` |
| Supabase CLI | GitHub `supabase/cli` 공식 배포 zip + `checksums.txt` 지문(SHA-256) 확인 → `%LOCALAPPDATA%\HoyaKit\bin` |

## 만드는 것·남기는 것

- 기록: `%LOCALAPPDATA%\HoyaKit\logs\설치_날짜시간.log`
- 작업 PC: `%LOCALAPPDATA%\HoyaKit\키등록.ps1` + 바탕화면 `SSH 키 등록` 바로가기
- 관리자 권한은 OpenSSH 서버·방화벽 규칙·키 등록 단계에서만 따로 요청

## 하지 않는 것

- 스마트 앱 컨트롤 끄기 같은 되돌릴 수 없는 시스템 설정 변경
- 비밀번호·토큰 입력받기나 저장
- 동의 없는 bypass 설정, 확인 없이 실행하는 바로가기
- 외부로 정보 전송

## 파일

| 파일 | 내용 |
|---|---|
| `install.ps1` | 설치기 본체 (한 파일로 완결, UTF-8 BOM) |
| `키등록.ps1` | 작업 PC용 키 등록 도우미 (`install.ps1 -ExportKeyHelper` 로 만든 것과 같음) |
| `실행.bat` | 더블클릭 실행 |
| `사용설명서.md` | 직원·강의용 사용법과 문제 해결 |
| `대화기록.md` | 오토프로그 분석 기록 (참고만, 코드는 가져오지 않음) |
| `_old\` | 예전 파일 보관 |
