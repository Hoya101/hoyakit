#!/bin/bash
# ─────────────────────────────────────────────────────────────
#  호야 설치기 (HoyaKit) — macOS 판
#  개발 도구 + Herdr 원격 작업 환경을 한 번에 설치한다.
#
#  실행 (터미널에 한 줄)
#    /bin/bash -c "$(curl -fsSL https://github.com/Hoya101/hoyakit/releases/latest/download/install.sh)"
#  옵션
#    --role 작업PC | 조종PC | 기본 | Herdr   메뉴 없이 바로 그 역할로 실행 (work / control / basic / herdr 도 됨)
#    --dry-run                      아무것도 설치·변경하지 않고 할 일만 보여 줌
#    --login                        설치는 건너뛰고 계정 로그인·계정 바꾸기 → 작동 확인 → 프로그램 열기만 함
#
#  하지 않는 것: 되돌릴 수 없는 시스템 설정 변경, 비밀번호·토큰 입력받기/저장(관리자 비밀번호는
#               macOS 의 sudo 가 직접 묻는다), 동의 없는 bypass 설정, 외부로 정보 전송.
#  macOS 기본 bash 3.2 에서 동작하도록 짠다 (연관 배열·mapfile 쓰지 않음).
# ─────────────────────────────────────────────────────────────

# ═══ 설치 목록 — Homebrew 이름은 2026-12-20 formulae.brew.sh 에서 확인함 ═══
BREW_INSTALL_URL='https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh'
CLAUDE_INSTALL_CMD='curl -fsSL --retry 3 https://claude.ai/install.sh | bash'                 # Claude Code 공식
HERDR_INSTALL_CMD='curl -fsSL --retry 3 https://releases.herdr.dev/app/install.sh | sh'      # herdr.dev/download
HERDR_CORE_CMD='curl -fsSL --retry 3 https://releases.herdr.dev/core/install.sh | HC_INSTALL_DIR="$HOME/.local/bin" sh'   # 본체(hc)만 — 앱 설치기가 본체 설치에 실패해도 그냥 끝나서 따로 채운다
F_GIT='git'; F_NODE='node'; F_GH='gh'; F_PYTHON='python@3.12'
F_SUPABASE='supabase/tap/supabase'                                                 # Supabase 공식 맥 설치 방법
C_VSCODE='visual-studio-code'; C_TAILSCALE='tailscale-app'; C_CODEX='codex'; C_ASIDE='aside'
VSCODE_KO='MS-CEINTL.vscode-language-pack-ko'
VSCODE_EXTS="$VSCODE_KO pkief.material-icon-theme openai.chatgpt anthropic.claude-code"   # 한국어·아이콘·Codex·Claude Code
CLAUDE_NPM='@anthropic-ai/claude-code'; CODEX_NPM='@openai/codex'                        # 공식 설치가 실패할 때만 쓰는 대안
LATEST_SH_URL='https://github.com/Hoya101/hoyakit/releases/latest/download/install.sh'
CLAUDE_RULE_TITLE='## 개발 서버 실행 규칙'
SB_RULE_TITLE='## Supabase 규칙'
SB_RULES='- Supabase 프로젝트를 새로 만들 때는 리전을 Northeast Asia (Seoul) 로 고른다.
- 표(table)와 저장 폴더(storage bucket) 이름 앞에 프로젝트 이름을 붙인다. 예) crm_customers, 폴더는 crm-photos
- 만들기 전에 같은 이름이 있는지 먼저 확인하고, 다른 프로젝트 이름이 붙은 표·폴더는 고치거나 지우지 않는다.'

KIT_HOME="$HOME/.hoyakit"
KEY_HELPER="$KIT_HOME/키등록.sh"
LOG_DIR="$HOME/Library/Logs/HoyaKit"
STAMP=$(date +%Y%m%d_%H%M%S)
LOG_FILE="$LOG_DIR/설치_$STAMP.log"
LOCAL_BIN="$HOME/.local/bin"

ROLE=''; DRYRUN=0; LOGIN_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --role) if [ $# -ge 2 ]; then ROLE="$2"; shift 2; else ROLE=''; shift; fi ;;
    --role=*) ROLE="${1#--role=}"; shift ;;
    --dry-run|-n) DRYRUN=1; shift ;;
    --login) LOGIN_ONLY=1; shift ;;
    -h|--help) sed -n '2,15p' "$0" 2>/dev/null; exit 0 ;;
    *) echo "모르는 옵션: $1"; exit 2 ;;
  esac
done
case "$ROLE" in
  ''|기본|작업PC|조종PC|Herdr) ;;
  basic) ROLE='기본' ;; work) ROLE='작업PC' ;; control) ROLE='조종PC' ;; herdr) ROLE='Herdr' ;;
  *) echo "--role 은 작업PC / 조종PC / 기본 / Herdr 중 하나입니다."; exit 2 ;;
esac

# ═══ 화면·기록 도우미 ═══
if [ -t 1 ]; then G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; C=$'\033[36m'; D=$'\033[90m'; N=$'\033[0m'; else G=''; Y=''; R=''; C=''; D=''; N=''; fi
log()  { [ "$DRYRUN" = 1 ] && return 0; mkdir -p "$LOG_DIR" 2>/dev/null; printf '[%s] %s\n' "$(date +%H:%M:%S)" "$*" >> "$LOG_FILE" 2>/dev/null; return 0; }
say()  { printf '%s\n' "$*"; log "$*"; }
ok()   { printf '    %s✔ %s%s\n' "$G" "$*" "$N"; log "OK $*"; }
skip() { printf '    %s→ %s%s\n' "$D" "$*" "$N"; log "SKIP $*"; }
warn() { printf '    %s! %s%s\n' "$Y" "$*" "$N"; log "WARN $*"; }
bad()  { printf '    %s✖ %s%s\n' "$R" "$*" "$N"; log "FAIL $*"; }
info() { printf '      %s\n' "$*"; log "$*"; }

RES_N=(); RES_S=(); RES_M=()
add_result() { RES_N+=("$1"); RES_S+=("$2"); RES_M+=("${3:-}"); log "결과: $1 = $2 ${3:-}"; }

# 대답은 항상 키보드(/dev/tty)에서 읽는다 — curl 로 받은 스크립트도 묻고 답할 수 있게
read_tty() {
  local __v
  if ! { IFS= read -r __v < /dev/tty; } 2>/dev/null; then
    echo >&2; echo "  키보드 입력을 읽을 수 없어 멈춥니다. 터미널 앱에서 직접 실행해 주세요." >&2
    exit 1
  fi
  printf '%s' "$__v"
}

ask_yn() {  # ask_yn "질문" y|n  → 예면 0
  local q="$1" def="$2" hint a
  if [ "$def" = y ]; then hint='Y/n'; else hint='y/N'; fi
  if [ "$DRYRUN" = 1 ]; then info "(물어봄) $q [$hint] — 미리보기에선 기본값 $([ "$def" = y ] && echo 예 || echo 아니오)"; [ "$def" = y ]; return; fi
  printf '    %s [%s] ' "$q" "$hint"; a=$(read_tty) || exit 1; log "질문: $q → '$a'"
  [ -z "$a" ] && { [ "$def" = y ]; return; }
  case "$a" in y|Y|yes|예|네|응|ㅛ|ㅇ) return 0 ;; *) return 1 ;; esac
}
wait_enter() { [ "$DRYRUN" = 1 ] && return 0; printf '    %s ' "${1:-준비되면 Enter 를 누르세요}"; read_tty >/dev/null; }
have() { command -v "$1" >/dev/null 2>&1; }

sudo_tips() {
  say "${Y}    ┌ 관리자 비밀번호 (Mac 로그인 비밀번호) ─────────────${N}"
  say "${Y}    │ · 입력해도 화면에 아무것도 안 보이는 게 정상입니다. 치고 Enter.${N}"
  say "${Y}    │ · 이 설치기는 비밀번호를 받지 않습니다. macOS 가 직접 묻습니다.${N}"
  say "${Y}    └──────────────────────────────────────────${N}"
}
ssh_tips() {
  say "${Y}    ┌ 비밀번호 입력 전에 꼭 읽어 주세요 ───────────────────${N}"
  say "${Y}    │ · 작업 PC 의 로그인 비밀번호를 칩니다. 화면에 안 보이는 게 정상입니다.${N}"
  say "${Y}    │ · 2분 안에 입력하고 Enter. 늦으면 접속이 끊깁니다.${N}"
  say "${Y}    │ · 한/영 입력이 영어인지 확인하세요 (Caps Lock 도).${N}"
  say "${Y}    └──────────────────────────────────────────${N}"
}

# 로그인 셸(zsh) 설정 파일에 한 줄 넣기 — 이미 있으면 그대로 둠
profile_file() {  # 새 터미널이 읽는 설정 파일 — zsh 는 .zprofile, bash 는 있는 것 중 먼저 읽는 것
  local f
  case "${SHELL:-}" in
    */bash) for f in .bash_profile .bash_login .profile; do [ -f "$HOME/$f" ] && { echo "$HOME/$f"; return; }; done
            echo "$HOME/.bash_profile" ;;
    *) echo "$HOME/.zprofile" ;;
  esac
}
ensure_profile_line() {
  local line="$1" f; f=$(profile_file)
  touch "$f"
  grep -qsF "$line" "$f" || { printf '\n# 호야 설치기\n%s\n' "$line" >> "$f"; info "${f/#$HOME/~} 에 추가: $line"; }
}
ensure_local_bin() {
  mkdir -p "$LOCAL_BIN"
  case ":$PATH:" in *":$LOCAL_BIN:"*) ;; *) export PATH="$LOCAL_BIN:$PATH" ;; esac
  ensure_profile_line 'export PATH="$HOME/.local/bin:$PATH"'
}
load_brew() {
  local b
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [ -x "$b" ] && { eval "$("$b" shellenv)"; return 0; }
  done
  return 1
}
brew_path_ok() {  # 새 터미널에서도 brew 를 찾는지 — 인텔 맥의 /usr/local/bin 은 기본 경로라 괜찮다
  [ -x /opt/homebrew/bin/brew ] || return 0
  grep -qs 'brew shellenv' "$(profile_file)" && return 0
  case "${SHELL:-}" in */bash) return 1 ;; *) grep -qs 'brew shellenv' "$HOME/.zshrc" ;; esac
}
brew_formula() { brew install "$1" || { ERR="brew install $1 실패"; return 1; }; }
brew_cask()    { brew install --cask "$1" || { ERR="brew install --cask $1 실패"; return 1; }; }
npm_global() {
  have npm || { ERR='npm 이 없어 대안 설치도 못 합니다. Node.js 를 먼저 설치하세요.'; return 1; }
  info "대안 설치: npm install -g $1"
  npm install -g "$1" || { ERR="npm 대안 설치도 실패했습니다: $1"; return 1; }
  hash -r 2>/dev/null; return 0
}
ts_cli() {
  if have tailscale; then echo tailscale
  elif [ -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ]; then echo /Applications/Tailscale.app/Contents/MacOS/Tailscale
  fi
}
ts_ip() { local t; t=$(ts_cli); [ -n "$t" ] || return 1; "$t" ip -4 2>/dev/null | grep -E '^100\.' | head -1; }

# ═══ 키 등록 — 윈도우 작업 PC 로 보낼 파워셸 코드 (install.ps1 의 RegisterCore 와 같은 내용) ═══
read -r -d '' PS_CORE <<'PSEOF'
function Add-HoyaKey([string]$Key, [string]$UserDir = $env:USERPROFILE, [string]$Kind = '') {
    $ErrorActionPreference = 'Stop'
    $Key = ($Key -replace '\s+', ' ').Trim().Trim('"').Trim("'")
    if ($Key -notmatch '^(ssh-ed25519|ssh-rsa) [A-Za-z0-9+/=]+( .*)?$') { return 'BADKEY' }
    if (-not $Kind) { $Kind = if ((& "$env:SystemRoot\System32\whoami.exe" /groups /fo csv /nh) -match 'S-1-5-32-544') { 'admin' } else { 'user' } }
    $paths = @(Join-Path $UserDir '.ssh\authorized_keys')
    if ($Kind -eq 'admin') { $paths = @(Join-Path $env:ProgramData 'ssh\administrators_authorized_keys') + $paths }
    $out = @(); $good = @()
    $body = ($Key -split ' ')[1]
    foreach ($p in $paths) {
        try {
            $dir = Split-Path $p
            if (-not (Test-Path -LiteralPath $dir)) { [void][IO.Directory]::CreateDirectory($dir) }
            $raw = ''
            if (Test-Path -LiteralPath $p) { $raw = [IO.File]::ReadAllText($p) }
            if ($raw.Contains($body)) { $out += "SKIP|$p" }
            else {
                $pre = if ($raw -and -not $raw.EndsWith("`n")) { "`r`n" } else { '' }
                [IO.File]::AppendAllText($p, $pre + $Key + "`r`n")
                $out += "ADD|$p"
            }
            if ($p -like '*administrators_authorized_keys') {
                $fs = New-Object Security.AccessControl.FileSecurity
                $fs.SetAccessRuleProtection($true, $false)
                foreach ($id in 'S-1-5-18', 'S-1-5-32-544') {
                    $sid = New-Object Security.Principal.SecurityIdentifier $id
                    $fs.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', 'Allow')))
                }
                $fs.SetOwner($sid)
                [IO.File]::SetAccessControl($p, $fs)
                $out += "ACL|$p"
            }
            $good += $p
        } catch { $out += "FAIL|$p|" + ($_.Exception.Message -replace '[;|\s]+', ' ') }
    }
    $res = if ($good -contains $paths[0]) { 'OK' } else { 'FAIL' }
    return ((@("RESULT|$res") + $out) -join ';')
}
PSEOF

# ═══ 맥 작업 PC 용 키 등록 도우미 (키등록.sh) ═══
read -r -d '' KEY_HELPER_SCRIPT <<'KHEOF'
#!/bin/bash
# 키등록.sh — 이 Mac(작업 PC)에 다른 기기(휴대폰 Herdr 앱, 조종 PC)의 공개 키를 등록한다
# 만든 곳: 호야 설치기(install.sh)
AK="$HOME/.ssh/authorized_keys"
echo ''
echo '  ═══ SSH 공개 키 등록 ═══'
echo '  휴대폰 Herdr 앱이나 조종 PC 에서 보여 준 공개 키 한 줄을 붙여 넣으세요.'
echo '  (ssh-ed25519 또는 ssh-rsa 로 시작합니다. 따옴표는 붙이지 않아도 됩니다.)'
echo ''
while true; do
  printf '  공개 키: '; IFS= read -r k
  [ -z "$k" ] && { echo '  아무것도 입력하지 않아 끝냅니다.'; break; }
  k=$(printf '%s' "$k" | tr -s ' \t' ' ' | sed -e 's/^[ "'"'"']*//' -e 's/[ "'"'"']*$//')
  if ! printf '%s' "$k" | grep -Eq '^(ssh-ed25519|ssh-rsa) [A-Za-z0-9+/=]+( .*)?$'; then
    echo '  공개 키 모양이 아닙니다. ssh-ed25519 또는 ssh-rsa 로 시작하는 한 줄 전체를 넣어 주세요.'; continue
  fi
  body=$(printf '%s' "$k" | cut -d' ' -f2)
  { mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh" && touch "$AK" && chmod 600 "$AK"; } || { echo "  [실패] $AK 을 준비하지 못했습니다 (권한 확인)"; continue; }
  if grep -qF "$body" "$AK"; then echo "  [이미 있음] $AK"
  else
    [ -s "$AK" ] && [ "$(tail -c1 "$AK" | od -An -c | tr -d ' ')" != '\n' ] && printf '\n' >> "$AK"
    if printf '%s\n' "$k" >> "$AK"; then echo "  [등록] $AK"; else echo "  [실패] $AK 에 쓰지 못했습니다 (권한·디스크 공간 확인)"; continue; fi
  fi
  echo ''; echo '  끝났습니다. 휴대폰이나 다른 PC 에서 다시 Connect 해 보세요.'
  printf '  키를 하나 더 등록할까요? (y/n) '; read -r more
  case "$more" in y|Y|yes|예|네|응) ;; *) break ;; esac
done
printf '  Enter 를 누르면 끝납니다'; read -r _
KHEOF

# ═══ 단계 정보 — meta 키 → "이름^설명^관리자(1/0)^선택(1/0)^기본값(y/n)^미리 물을 말" ═══
meta() {
  case "$1" in
    clt)       echo "Xcode 명령줄 도구^xcode-select --install — Git·컴파일러 등 기본 개발 도구 (Homebrew 에 필요)^0^0^y^" ;;
    brew)      echo "Homebrew^공식 설치 스크립트 — 맥용 설치 도구 (관리자 비밀번호를 macOS 가 물음)^1^0^y^" ;;
    git)       echo "Git^brew install $F_GIT (Xcode 명령줄 도구의 git 이 있으면 건너뜀)^0^0^y^" ;;
    node)      echo "Node.js^brew install $F_NODE — 웹 프로그램 실행 도구 (npm 포함)^0^0^y^" ;;
    gh)        echo "GitHub CLI^brew install $F_GH^0^0^y^" ;;
    vscode)    echo "VS Code + 확장·기본 설정^brew install --cask $C_VSCODE + 확장 $VSCODE_EXTS + 설정 파일이 없을 때만 기본 설정(한국어 등)^0^0^y^" ;;
    gitsetup)  echo "Git 기본 설정^처음 만드는 저장소의 기본 브랜치 이름이 비어 있으면 main 으로 (GitHub 기본값과 같게)^0^0^y^" ;;
    loginlink) echo "데스크탑 [호야 설치기 로그인]^더블클릭하면 최신 설치기를 받아 로그인 → 작동 확인 → 프로그램 열기만 함 (--login). 로그인마다 따로 물어봄^0^1^y^" ;;
    python)    echo "Python 3.12^brew install $F_PYTHON^0^1^y^" ;;
    vercel)    echo "Vercel CLI^npm i -g vercel — 웹사이트 배포 도구 (Node.js 필요)^0^1^y^" ;;
    supabase)  echo "Supabase CLI^brew install $F_SUPABASE (Supabase 공식 맥 설치 방법)^0^1^y^" ;;
    claude)    echo "Claude Code^공식 설치 명령: $CLAUDE_INSTALL_CMD^0^0^y^" ;;
    bypass)    echo "Claude·Codex 전역 bypass (묻지 않고 실행)^Claude: ~/.claude/settings.json 에 bypassPermissions, Codex: ~/.codex/config.toml 에 approval_policy=never · sandbox_mode=danger-full-access (주의: 확인 없이 파일 수정·명령 실행. 원래 파일은 백업)^0^1^n^" ;;
    sbrule)    echo "Supabase 이름·지역 규칙^~/.claude/CLAUDE.md 끝에 추가: 새 프로젝트는 서울, 표·저장 폴더 이름 앞에 프로젝트 이름 (예: crm_customers)^0^1^y^" ;;
    shortcuts) echo "cc·cx 바로가기 (묻지 않고 실행)^~/.zshrc 별칭: cc = claude --dangerously-skip-permissions, cx = codex --dangerously-bypass-approvals-and-sandbox (주의: 확인 없이 실행. 그 두 줄을 지우면 원래대로)^0^1^n^" ;;
    codex)     echo "Codex^brew install --cask $C_CODEX (OpenAI 공식) — 확인 없이 실행하는 설정은 하지 않음^0^1^n^" ;;
    herdr)     echo "Herdr^공식 설치 명령: $HERDR_INSTALL_CMD (관리자 필요 없음)^0^0^y^" ;;
    aside)     echo "Aside 브라우저^brew install --cask $C_ASIDE — AI 가 든 브라우저 (macOS 15 이상)^0^1^y^" ;;
    sleep)     echo "잠자기 끄기 (전원 연결 시)^sudo pmset -c sleep 0 (화면 끄기는 그대로)^1^0^y^작업 PC 가 잠들면 에이전트가 멈춥니다. 전원 연결 상태의 잠자기를 끌까요?" ;;
    remote)    echo "원격 로그인(SSH) 켜기^sudo systemsetup -setremotelogin on — 안 되면 설정 화면을 열어 안내^1^0^y^다른 기기가 이 Mac 에 SSH 로 접속할 수 있게 원격 로그인을 켤까요?" ;;
    tailscale) echo "Tailscale^brew install --cask $C_TAILSCALE — 집·회사·휴대폰을 하나의 사설망으로 연결^0^0^y^" ;;
    tslogin)   echo "Tailscale 로그인 + 100.x 주소^메뉴 막대 아이콘 → Log in 안내 → tailscale ip -4^0^0^y^" ;;
    keyhelper) echo "키 등록 도우미 만들기^$KEY_HELPER + 데스크탑 [SSH 키 등록.command]^0^0^y^" ;;
    sshkey)    echo "SSH 키 만들기^~/.ssh/id_ed25519 가 없을 때만 ssh-keygen (비밀문구 없음 → Herdr 자동 접속용)^0^0^y^" ;;
    pubkey)    echo "공개 키 보여주기 + 복사^id_ed25519.pub 를 화면에 보여 주고 클립보드(pbcopy)에 복사^0^0^y^" ;;
    remotekey) echo "작업 PC 에 키 자동 등록^작업 PC 주소(사용자@100.x.x.x) 입력 → 비밀번호 로그인 한 번으로 등록 (윈도우·맥 모두)^0^1^y^" ;;
    sshtest)   echo "비밀번호 없이 접속 테스트^ssh -o BatchMode=yes 사용자@주소 \"echo ok\"^0^0^y^" ;;
    herdrcore) echo "Herdr 서버 켜기^hc server status → 꺼져 있으면 hc server start (에이전트가 실제로 도는 Herdr 본체)^0^0^y^" ;;
    herdrmachine) echo "Herdr 에 작업 PC 연결^hc machine add 사용자@주소 --name work-pc → hc exec --on work-pc hostname 으로 확인^0^0^y^" ;;
  esac
}
field() { meta "$1" | cut -d'^' -f"$2"; }

aside_app() { [ -d /Applications/Aside.app ] || [ -d "$HOME/Applications/Aside.app" ]; }
herdr_app() { [ -d "$HOME/Applications/Herdr.app" ] || [ -d /Applications/Herdr.app ]; }

# ═══ 이미 있는지 확인 — 있으면 0 ═══
check() {
  case "$1" in
    clt)       xcode-select -p >/dev/null 2>&1 ;;
    brew)      { have brew || [ -x /opt/homebrew/bin/brew ] || [ -x /usr/local/bin/brew ]; } && brew_path_ok ;;
    git)       have git ;;
    node)      have node ;;
    gh)        have gh ;;
    vscode)    return 1 ;;
    gitsetup)  ! have git || [ -n "$(git config --global --get init.defaultBranch)" ] ;;
    loginlink) [ -f "$HOME/Desktop/호야 설치기 로그인.command" ] ;;   # 한국어 팩까지 보려고 실행 단계에서 나눠 확인
    python)    have python3.12 ;;
    vercel)    have vercel ;;
    supabase)  have supabase ;;
    claude)    have claude || [ -x "$LOCAL_BIN/claude" ] ;;
    codex)     have codex ;;
    bypass)    { claude_bypass_on || ! have claude; } && { codex_bypass_on || ! have codex; } ;;
    sbrule)    grep -qsF "$SB_RULE_TITLE" "$HOME/.claude/CLAUDE.md" ;;
    shortcuts) { grep -qs "^alias cc=" "$HOME/.zshrc" || ! have claude; } && { grep -qs "^alias cx=" "$HOME/.zshrc" || ! have codex; } ;;
    herdr)     herdr_app && { have hc || [ -x "$LOCAL_BIN/hc" ]; } ;;   # 앱과 본체(hc)가 둘 다 있어야 끝난 것
    herdrcore) have hc && hc server status --json </dev/null >/dev/null 2>&1 ;;
    aside)     aside_app ;;
    remote)    have nc && nc -z -G 2 127.0.0.1 22 >/dev/null 2>&1 ;;
    tailscale) [ -d /Applications/Tailscale.app ] ;;
    sshkey)    [ -f "$HOME/.ssh/id_ed25519" ] && [ -f "$HOME/.ssh/id_ed25519.pub" ] ;;
    *)         return 1 ;;
  esac
}

# ═══ 실행 — 0 완료 / 10 이미 있음 / 11 건너뜀 / 12 안내함 / 그 밖 실패(ERR 에 이유) ═══
run() {
  ERR=''
  case "$1" in
    clt)
      xcode-select --install >/dev/null 2>&1
      info '설치 창이 뜨면 [설치] 를 누르세요. 끝날 때까지 몇 분 걸립니다.'
      local i=0
      while ! xcode-select -p >/dev/null 2>&1; do
        i=$((i+1)); [ $i -gt 120 ] && { ERR='30분 안에 끝나지 않았습니다. 설치가 끝난 뒤 다시 실행하세요.'; return 1; }
        sleep 15
      done ;;
    brew)
      if ! load_brew; then
        sudo_tips
        /bin/bash -c "$(curl -fsSL "$BREW_INSTALL_URL")" < /dev/tty || { ERR='Homebrew 설치 스크립트가 오류로 끝났습니다.'; return 1; }
      else info 'Homebrew 는 이미 있어 새 터미널용 경로만 넣습니다.'; fi
      load_brew || { ERR='brew 명령을 찾지 못했습니다.'; return 1; }
      ensure_profile_line "eval \"\$($(command -v brew) shellenv)\"" ;;
    git)       brew_formula "$F_GIT" || return 1 ;;
    node)      brew_formula "$F_NODE" || return 1 ;;
    gh)        brew_formula "$F_GH" || return 1 ;;
    python)    brew_formula "$F_PYTHON" || return 1 ;;
    supabase)  brew_formula "$F_SUPABASE" || return 1 ;;
    vercel)    have npm || { ERR='npm 이 없습니다. Node.js 를 먼저 설치하세요.'; return 1; }
               npm install -g vercel || { ERR='npm install -g vercel 실패'; return 1; }
               hash -r 2>/dev/null; have vercel || { ERR='설치 뒤 vercel 명령을 찾지 못했습니다. 새 터미널에서 확인하세요.'; return 1; } ;;
    codex)     brew_cask "$C_CODEX" || { warn "brew 설치 실패 → npm 으로 대신 설치합니다."; npm_global "$CODEX_NPM" || return 1; } ;;
    bypass)
      have python3 || { ERR='python3 가 없어 설정 파일을 안전하게 고칠 수 없습니다.'; return 1; }
      local did=0
      if have claude && ! claude_bypass_on; then claude_bypass_file || return 1; did=1; fi
      if have codex && ! codex_bypass_on; then codex_bypass_file || return 1; did=1; fi
      [ $did = 1 ] || return 10
      info '이미 열려 있던 Claude·Codex 창은 닫고 새로 열어야 적용됩니다.' ;;
    sbrule)
      local cf="$HOME/.claude/CLAUDE.md"
      mkdir -p "$HOME/.claude"
      [ -s "$cf" ] && [ "$(tail -c1 "$cf" | od -An -c | tr -d ' ')" != '\n' ] && printf '\n' >> "$cf"
      { if [ -s "$cf" ]; then printf '\n'; fi; printf '%s\n%s\n' "$SB_RULE_TITLE" "$SB_RULES"; } >> "$cf" || { ERR="$cf 에 쓰지 못했습니다."; return 1; }
      ok "추가: $cf"
      info "되돌리기: 그 파일에서 '$SB_RULE_TITLE' 부분을 지우면 됩니다." ;;
    shortcuts)
      # 맥의 cc 는 C 컴파일러라 파일로 덮지 않는다 — 내가 치는 zsh 창에서만 통하는 별칭으로 만든다
      local made='' z="$HOME/.zshrc"
      touch "$z"
      if have claude && ! grep -qs '^alias cc=' "$z"; then printf '\n# 호야 설치기 — 묻지 않고 실행 (지우면 원래대로)\nalias cc='"'"'claude --dangerously-skip-permissions'"'"'\n' >> "$z"; made="$made cc"; fi
      if have codex && ! grep -qs '^alias cx=' "$z"; then printf '\n# 호야 설치기 — 묻지 않고 실행 (지우면 원래대로)\nalias cx='"'"'codex --dangerously-bypass-approvals-and-sandbox'"'"'\n' >> "$z"; made="$made cx"; fi
      [ -n "$made" ] || return 10
      ok "만들었습니다:$made (~/.zshrc)"
      info '새 터미널 창(VS Code 터미널 포함)부터 됩니다. 되돌리기: ~/.zshrc 에서 alias cc= · alias cx= 줄을 지우세요.' ;;
    tailscale) brew_cask "$C_TAILSCALE" || return 1 ;;
    vscode)
      local r=0 code e exts ud="$HOME/Library/Application Support/Code/User"
      if [ -d "/Applications/Visual Studio Code.app" ] || have code; then skip 'VS Code 는 이미 있습니다.'; r=10
      else brew_cask "$C_VSCODE" || return 1; fi
      # 기본 설정 — 파일이 없을 때만 만든다 (있으면 손대지 않음)
      if [ ! -f "$ud/settings.json" ]; then
        mkdir -p "$ud"
        printf '{\n  "terminal.integrated.enablePersistentSessions": false,\n  "workbench.iconTheme": "material-icon-theme"\n}\n' > "$ud/settings.json"
        ok '기본 설정: 터미널 이어쓰기 끔, 아이콘 테마'; r=0
      else skip 'VS Code 설정 파일이 이미 있어 그대로 둡니다.'; fi
      if [ ! -f "$HOME/.vscode/argv.json" ]; then
        mkdir -p "$HOME/.vscode"; printf '{\n  "locale": "ko"\n}\n' > "$HOME/.vscode/argv.json"; ok '화면 언어: 한국어'; r=0
      fi
      code=$(command -v code 2>/dev/null)
      [ -z "$code" ] && code="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
      if [ ! -x "$code" ]; then warn 'code 명령을 찾지 못해 확장은 건너뜁니다. VS Code 를 한 번 연 뒤 다시 실행하세요.'; return $r; fi
      exts=$("$code" --list-extensions 2>/dev/null)
      for e in $VSCODE_EXTS; do
        if printf '%s\n' "$exts" | grep -qix "$e"; then skip "확장 이미 있음: $e"; continue; fi
        if "$code" --install-extension "$e" --force >/dev/null 2>&1; then ok "확장 설치: $e"; r=0; else warn "확장 설치 실패: $e (나중에 VS Code 확장 탭에서 직접 설치)"; fi
      done
      return $r ;;
    gitsetup)
      have git || return 11
      git config --global init.defaultBranch main && ok '기본 브랜치: main' ;;
    loginlink)
      local lf="$HOME/Desktop/호야 설치기 로그인.command"
      printf '#!/bin/bash\n/bin/bash -c "$(curl -fsSL --retry 3 %s)" -- --login\n' "$LATEST_SH_URL" > "$lf" && chmod +x "$lf" || { ERR='데스크탑에 파일을 만들지 못했습니다.'; return 1; }
      ok '데스크탑에 [호야 설치기 로그인.command] 를 만들었습니다 (더블클릭).' ;;
    claude)
      bash -c "$CLAUDE_INSTALL_CMD" || warn 'Claude Code 공식 설치 명령이 오류로 끝났습니다.'
      ensure_local_bin
      local v
      if ! v=$(claude --version 2>&1); then
        warn '공식 설치 뒤 claude 가 실행되지 않습니다. npm 으로 대신 설치합니다.'
        npm_global "$CLAUDE_NPM" || return 1
        v=$(claude --version 2>&1) || { ERR="설치 후 claude --version 이 실행되지 않습니다. 새 창에서 확인하세요. $v"; return 1; }
      fi
      ok "claude --version → $v" ;;
    herdr)
      if ! herdr_app; then
        sh -c "$HERDR_INSTALL_CMD" || { ERR='Herdr 설치 명령이 오류로 끝났습니다.'; return 1; }
        herdr_app || { ERR='Herdr.app 이 생기지 않았습니다.'; return 1; }
      fi
      ensure_local_bin; hash -r 2>/dev/null
      if ! check herdr; then
        info 'Herdr 본체(hc)가 빠져 있어 따로 설치합니다.'
        sh -c "$HERDR_CORE_CMD"; hash -r 2>/dev/null
        check herdr || { ERR='Herdr 앱은 있지만 본체(hc)가 설치되지 않았습니다. 인터넷 연결을 확인하고 다시 실행하세요.'; return 1; }
      fi
      ok 'Herdr.app 설치 확인 (Launchpad·응용 프로그램에서 열 수 있어요)'
      if hc --help >/dev/null 2>&1; then ok 'hc --help 실행 확인'; else warn 'hc --help 가 아직 실행되지 않습니다. 새 터미널 창에서 다시 확인하세요.'; fi ;;
    aside)
      local osv; osv=$(sw_vers -productVersion 2>/dev/null | cut -d. -f1)
      if [ "${osv:-0}" -lt 15 ]; then warn 'Aside 는 macOS 15 이상에서만 됩니다. macOS 업데이트 뒤 다시 실행하세요.'; return 11; fi
      brew_cask "$C_ASIDE" || return 1
      aside_app || { ERR='Aside.app 이 생기지 않았습니다.'; return 1; }
      info '처음 열면 Aside 계정 로그인이 필요합니다 (무료 요금제 있음).' ;;
    sleep)
      sudo_tips
      sudo pmset -c sleep 0 || { ERR='pmset 이 실패했습니다.'; return 1; } ;;
    remote)
      sudo_tips
      if sudo systemsetup -setremotelogin on >/dev/null 2>&1 && check remote; then ok '원격 로그인이 켜졌습니다.'; return 0; fi
      warn '명령으로 켜지 못했습니다 (최근 macOS 는 터미널에 「전체 디스크 접근 권한」이 있어야 합니다).'
      info '설정 화면을 엽니다: 일반 → 공유 → 「원격 로그인」 켜기'
      open 'x-apple.systempreferences:com.apple.Sharing-Settings.extension' 2>/dev/null || open -b com.apple.systempreferences 2>/dev/null
      wait_enter '켰으면 Enter'
      check remote || { ERR='아직 원격 로그인(22번 포트)이 열려 있지 않습니다.'; return 1; } ;;
    tslogin)
      local ip; ip=$(ts_ip)
      if [ -z "$ip" ]; then
        open -a Tailscale 2>/dev/null
        local tsc; tsc=$(ts_cli)
        if [ -n "$tsc" ]; then
          sleep 3
          info '로그인 화면을 브라우저로 엽니다. 모든 기기(작업 PC·조종 PC·휴대폰)에서 같은 계정으로 로그인하세요.'
          "$tsc" login --timeout 10m 2>&1 | open_first_url
          ip=$(ts_ip)
        fi
      fi
      if [ -z "$ip" ]; then
        info '화면 위 메뉴 막대의 Tailscale 아이콘 → Log in 으로 로그인하세요.'
        info '모든 기기(작업 PC·조종 PC·휴대폰)에서 같은 계정으로 로그인해야 합니다.'
        wait_enter '로그인을 마쳤으면 Enter (건너뛰려면 그냥 Enter)'
        ip=$(ts_ip)
      fi
      if [ -n "$ip" ]; then TS_IP="$ip"; ok "이 Mac 의 Tailscale 주소: $ip  ← 메모해 두세요"; return 0; fi
      warn '아직 주소를 못 받았습니다. 로그인한 뒤 tailscale ip -4 로 확인하세요.'; return 12 ;;
    keyhelper)
      local cmdf="$HOME/Desktop/SSH 키 등록.command"
      { mkdir -p "$KIT_HOME" && printf '%s\n' "$KEY_HELPER_SCRIPT" > "$KEY_HELPER" && chmod +x "$KEY_HELPER"; } || { ERR="키 등록 도우미를 만들지 못했습니다: $KEY_HELPER"; return 1; }
      { printf '#!/bin/bash\n"%s"\n' "$KEY_HELPER" > "$cmdf" && chmod +x "$cmdf"; } || { ERR='데스크탑에 바로가기를 만들지 못했습니다 (데스크탑 접근 권한 확인).'; return 1; }
      ok '데스크탑에 [SSH 키 등록.command] 를 만들었습니다 (더블클릭).' ;;
    sshkey)
      have ssh-keygen || { ERR='ssh-keygen 이 없습니다.'; return 1; }
      mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"
      if [ -f "$HOME/.ssh/id_ed25519" ]; then
        # 개인 키는 그대로 두고 빠진 공개 키만 다시 만든다
        ssh-keygen -y -f "$HOME/.ssh/id_ed25519" > "$HOME/.ssh/id_ed25519.pub" && [ -s "$HOME/.ssh/id_ed25519.pub" ] || { ERR='개인 키에서 공개 키를 만들지 못했습니다 (비밀문구가 걸린 키일 수 있어요).'; return 1; }
        ok '빠진 공개 키를 다시 만들었습니다.'; return 0
      fi
      ssh-keygen -t ed25519 -N '' -f "$HOME/.ssh/id_ed25519" -C "$(id -un)@$(scutil --get LocalHostName 2>/dev/null || hostname -s)" -q || { ERR='SSH 키를 만들지 못했습니다.'; return 1; } ;;
    pubkey)
      [ -f "$HOME/.ssh/id_ed25519.pub" ] || { ERR='공개 키 파일이 없습니다.'; return 1; }
      PUBKEY=$(cat "$HOME/.ssh/id_ed25519.pub")
      say ''; say "    ${C}$PUBKEY${N}"; say ''
      if printf '%s' "$PUBKEY" | pbcopy 2>/dev/null; then ok '클립보드에 복사했습니다. 작업 PC 의 [SSH 키 등록] 에 붙여 넣어도 됩니다.'
      else warn '클립보드 복사는 실패했습니다. 위 줄을 직접 복사하세요.'; fi ;;
    remotekey)
      read_work_addr || return 11
      [ -n "${PUBKEY:-}" ] || PUBKEY=$(cat "$HOME/.ssh/id_ed25519.pub" 2>/dev/null)
      [ -n "$PUBKEY" ] || { ERR='공개 키가 없습니다.'; return 1; }
      local os out
      printf '    작업 PC 는 윈도우인가요, 맥인가요? (w = 윈도우 / m = 맥) '; os=$(read_tty) || exit 1
      ssh_tips
      case "$os" in
        m|M|맥)
          ssh-copy-id -i "$HOME/.ssh/id_ed25519.pub" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 "$WORK_ADDR" || { ERR='ssh-copy-id 가 실패했습니다. 주소·비밀번호·원격 로그인을 확인하세요.'; return 1; } ;;
        *)
          local q="'" enc
          enc=$(printf '%s\r\nWrite-Output (%sHOYA:%s + (Add-HoyaKey %s%s%s))' "$(printf '%s\n' "$PS_CORE" | sed 's/^[ ]*//')" "$q" "$q" "$q" "$(printf '%s' "$PUBKEY" | sed "s/'/''/g")" "$q" | iconv -f UTF-8 -t UTF-16LE | base64 | tr -d '\n')
          [ ${#enc} -le 8000 ] || { ERR='공개 키가 너무 길어 자동 등록을 못 합니다. 작업 PC 의 [SSH 키 등록] 으로 직접 등록하세요.'; return 1; }   # 윈도우 명령 한 줄은 8191자까지
          out=$(ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 "$WORK_ADDR" "powershell -NoProfile -NonInteractive -EncodedCommand $enc" 2>&1)
          log "$out"
          local res; res=$(printf '%s' "$out" | tr -d '\r' | LC_ALL=C grep -a '^HOYA:' | head -1 | LC_ALL=C sed 's/^HOYA://')
          [ -n "$res" ] || { ERR="등록 결과를 받지 못했습니다. 주소·비밀번호·작업 PC 의 sshd 를 확인하세요. $out"; return 1; }
          [ "$res" = BADKEY ] && { ERR='작업 PC 가 공개 키 모양을 알아보지 못했습니다.'; return 1; }
          local IFS=';' p
          for p in $res; do
            case "$p" in
              RESULT\|*) ;; ADD\|*) ok "등록: ${p#ADD|}" ;; SKIP\|*) skip "이미 있음: ${p#SKIP|}" ;; ACL\|*) ok "권한 정리: ${p#ACL|}" ;; *) warn "$p" ;;
            esac
          done
          case "$res" in 'RESULT|FAIL'*) ERR='작업 PC 에 키를 등록하지 못했습니다. 작업 PC 의 [SSH 키 등록] 으로 직접 등록하세요.'; return 1 ;; esac ;;
      esac ;;
    sshtest)
      read_work_addr || return 11
      local o; o=$(ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 "$WORK_ADDR" 'echo ok' 2>&1)
      log "$o"
      printf '%s' "$o" | grep -q '^ok' && { ok '비밀번호 없이 접속됩니다.'; return 0; }
      ERR="비밀번호 없이 접속되지 않습니다: $o"; return 1 ;;
    herdrcore)
      have hc || { ERR='hc 가 없습니다. Herdr 를 먼저 설치하세요.'; return 1; }
      local so; so=$(hc server start </dev/null 2>&1); log "$so"
      hc server status --json </dev/null >/dev/null 2>&1 || { ERR="Herdr 서버가 켜지지 않습니다. $so"; return 1; }
      ok 'Herdr 서버가 켜져 있습니다.' ;;
    herdrmachine)
      have hc || { ERR='hc 가 없습니다. Herdr 를 먼저 설치하세요.'; return 1; }
      read_work_addr || return 11
      local mname='work-pc' already=0 t
      local mjson; mjson=$(hc machine ls --json </dev/null 2>/dev/null | python3 -c 'import json,sys
n=sys.argv[1]
try: ms=json.load(sys.stdin).get("machines",[])
except Exception: ms=[]
for m in ms:
    if m.get("name")==n: print(json.dumps(m))' "$mname" 2>/dev/null)
      if [ -n "$mjson" ]; then
        already=1
        if ! same_machine "$mjson" "$WORK_ADDR"; then
             warn "Herdr 의 '$mname' 는 다른 주소나 다른 사용자로 등록돼 있습니다."
             if ask_yn "새 주소($WORK_ADDR)로 바꿀까요? (예전 등록은 지워져요. 그쪽 터미널은 계속 돌아요)" y; then
               hc machine rm "$mname" </dev/null >/dev/null 2>&1 || { ERR="예전 '$mname' 를 지우지 못했습니다."; return 1; }
               already=0
             fi
        fi
      fi
      if [ $already = 1 ]; then
        skip "Herdr 에 '$mname' 가 이미 있습니다."
      else
        info "Herdr 에 '$mname' ($WORK_ADDR) 를 추가합니다. 작업 PC 에 hc 가 없으면 복사할지 물어요 → y"
        hc machine add "$WORK_ADDR" --name "$mname" </dev/tty || { ERR='hc machine add 가 실패했습니다. 키 등록·접속 테스트가 먼저 성공해야 합니다.'; return 1; }
      fi
      t=$(hc exec --on "$mname" --timeout 30 hostname </dev/null 2>&1) || { log "$t"; ERR="작업 PC 에 명령이 전달되지 않습니다: $t"; return 1; }
      log "$t"
      ok "작업 PC 연결 확인 → $t"
      info "Herdr 앱 왼쪽 목록에 '$mname' 가 보이면 끝입니다."
      [ $already = 1 ] && return 10 ;;
  esac
  return 0
}

same_machine() {  # same_machine JSON 사용자@주소 — 사용자와 주소가 둘 다 같아야 같은 기기
  printf '%s' "$1" | python3 -c 'import json,re,sys
a=sys.argv[1]; u,h=a.split("@",1)
def vals(n):   # 안에 든 글자 값만 모은다 (user·host 같은 항목 이름은 빼고)
    if isinstance(n,str): return [n]
    if isinstance(n,dict): n=list(n.values())
    return [v for x in n for v in vals(x)] if isinstance(n,list) else []
v=vals(json.load(sys.stdin))
ok=any(re.search(r"(?<![\w.@\\-])"+re.escape(a)+r"(?![\w.-])",x) for x in v) or (u in v and h in v)
sys.exit(0 if ok else 1)' "$2"
}
WORK_ADDR=''; WORK_ASKED=0
read_work_addr() {
  [ "$WORK_ASKED" = 1 ] && { [ -n "$WORK_ADDR" ]; return; }
  WORK_ASKED=1
  info '작업 PC 주소를 사용자이름@Tailscale주소 로 적어 주세요. 예) kim@100.101.102.103'
  while true; do
    printf '    작업 PC 주소 (건너뛰려면 Enter) '; WORK_ADDR=$(read_tty) || exit 1
    [ -z "$WORK_ADDR" ] && return 1
    printf '%s' "$WORK_ADDR" | grep -Eq '^[^@[:space:]]+@[A-Za-z0-9._-]+$' && return 0
    warn '모양이 맞지 않습니다. 예) kim@100.101.102.103'
  done
}

# ═══ Claude Code 전역 설정 (선택, 기본값 꺼짐) ═══
# ═══ 전역 bypass (선택 단계 bypass 에서 씀) ═══
claude_bypass_on() { grep -qs '"defaultMode": *"bypassPermissions"' "$HOME/.claude/settings.json" && grep -qs '"skipDangerousModePermissionPrompt": *true' "$HOME/.claude/settings.json"; }
codex_bypass_on() {
  local f="${CODEX_HOME:-$HOME/.codex}/config.toml" top
  top=$(awk '/^[[:space:]]*\[/{exit} {print}' "$f" 2>/dev/null)
  printf '%s\n' "$top" | grep -qE '^[[:space:]]*approval_policy[[:space:]]*=[[:space:]]*"never"' &&
  printf '%s\n' "$top" | grep -qE '^[[:space:]]*sandbox_mode[[:space:]]*=[[:space:]]*"danger-full-access"'
}
backup_file() { local f="$1" bak; [ -f "$f" ] || return 0; bak="$f.backup"; [ -e "$bak" ] && bak="$f.backup_$STAMP"; cp "$f" "$bak" || { ERR="백업을 만들지 못해 $f 는 건드리지 않았습니다."; return 1; }; ok "백업: $bak"; }
claude_bypass_file() {
  local f="$HOME/.claude/settings.json"
  mkdir -p "$HOME/.claude"; backup_file "$f" || return 1
  python3 - "$f" <<'PY' || { ERR='Claude settings.json 을 고치지 못했습니다 (JSON 형식 확인).'; return 1; }
import json, os, sys
p = sys.argv[1]
d = {}
if os.path.exists(p):
    s = open(p, encoding='utf-8').read()
    if s.strip():
        d = json.loads(s)          # 형식이 틀리면 여기서 멈추고 파일은 건드리지 않는다
perm = d.setdefault('permissions', {})
if not isinstance(perm, dict):
    sys.exit('permissions 형식이 예상과 다릅니다')
perm['defaultMode'] = 'bypassPermissions'
d['skipDangerousModePermissionPrompt'] = True   # 처음 켤 때 한 번 뜨는 bypass 경고 창도 건너뛴다
open(p, 'w', encoding='utf-8').write(json.dumps(d, ensure_ascii=False, indent=2) + '\n')
PY
  ok "Claude 적용: $f"
  info '되돌리기: settings.json 에서 "defaultMode": "bypassPermissions" 줄을 지우거나 settings.json.backup 으로 덮어쓰기'
}
codex_bypass_file() {
  local d="${CODEX_HOME:-$HOME/.codex}" f rc
  f="$d/config.toml"; mkdir -p "$d"
  python3 - "$f" <<'PY'
import os, re, sys
p = sys.argv[1]
for l in (open(p, encoding='utf-8').read().splitlines() if os.path.exists(p) else []):
    # 여러 줄에 걸친 값이 있으면 어디까지가 '맨 위 설정' 인지 확실하지 않다 → 망가뜨리지 않게 손대지 않는다
    if re.match(r'\s*#', l): continue
    bare = re.sub(r'#.*$', '', re.sub(r'"(\\.|[^"\\])*"|\'[^\']*\'', '', l))   # 글자 값·주석을 뺀 뒤 괄호가 열린 채 끝나는지 본다
    if '"""' in l or "'''" in l or bare.count('[') > bare.count(']'): sys.exit(3)
    if re.match(r'\s*\[', l): break
PY
  rc=$?
  [ $rc = 3 ] && { ERR="Codex 설정에 여러 줄짜리 값이 있어 자동으로 고치지 않았습니다. $f 맨 위에 approval_policy = \"never\" 와 sandbox_mode = \"danger-full-access\" 를 직접 넣으세요."; return 1; }
  [ $rc = 0 ] || { ERR='Codex config.toml 을 읽지 못했습니다.'; return 1; }
  backup_file "$f" || return 1
  python3 - "$f" <<'PY' || { ERR='Codex config.toml 을 고치지 못했습니다.'; return 1; }
import os, re, sys
p = sys.argv[1]
lines = open(p, encoding='utf-8').read().splitlines() if os.path.exists(p) else []
want = {'approval_policy': '"never"', 'sandbox_mode': '"danger-full-access"'}
end = next((i for i, l in enumerate(lines) if re.match(r'\s*\[', l)), len(lines))   # 맨 위(표 밖) 설정만 고친다
for i in range(end):
    m = re.match(r'\s*(approval_policy|sandbox_mode)\s*=', lines[i])
    if m and m.group(1) in want:
        lines[i] = '%s = %s' % (m.group(1), want.pop(m.group(1)))
lines = ['%s = %s' % kv for kv in want.items()] + lines
open(p, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
PY
  ok "Codex 적용: $f"
  info '되돌리기: config.toml 에서 approval_policy · sandbox_mode 두 줄을 지우거나 config.toml.backup 으로 덮어쓰기'
}
dev_rule_line() { echo "- 개발 서버는 이 Mac 의 Tailscale 주소로만 띄운다 (Next: -H $1 / Vite: --host $1). 0.0.0.0 은 같은 와이파이에도 열리니 쓰지 않는다"; }
claude_dev_rule() {
  local f="$HOME/.claude/CLAUDE.md" ip="${TS_IP:-}"
  [ -z "$ip" ] && [ "$DRYRUN" = 0 ] && ip=$(ts_ip)
  if [ -z "$ip" ]; then
    [ "$DRYRUN" = 1 ] && ip='100.x.x.x' || { add_result '개발 서버 원격 확인 규칙' '건너뜀' 'Tailscale 주소 없음'; return; }
  fi
  info '개발 서버를 이 Mac 의 Tailscale 주소로만 띄우고, 브라우저 대신 그 주소만 알려 주는 규칙을 CLAUDE.md 에 넣습니다.'
  ask_yn "개발 서버 원격 확인 규칙을 넣을까요? (주소 $ip)" n || { add_result '개발 서버 원격 확인 규칙' '건너뜀' '선택 안 함'; return; }
  [ "$DRYRUN" = 1 ] && { add_result '개발 서버 원격 확인 규칙' '미리보기' "$f 끝에 추가"; return; }
  mkdir -p "$HOME/.claude"; touch "$f"
  if grep -qF "$CLAUDE_RULE_TITLE" "$f"; then
    local oldl='- 개발 서버는 항상 0.0.0.0 으로 띄운다 (Next: -H 0.0.0.0 / Vite: --host)' t
    if grep -qxF -e "$oldl" "$f" && t=$(mktemp); then
      # 예전 판이 넣은 줄만 새 규칙으로 바꾼다 (0.0.0.0 은 같은 와이파이의 다른 기기에도 열린다)
      if awk -v o="$oldl" -v n="$(dev_rule_line "$ip")" -v ip="$ip" '$0==o{print n;next} /^- 서버를 띄우면 브라우저를 열지 말고 http:\/\/100\.[0-9.]+:포트 주소만 알려준다$/{sub(/100\.[0-9.]+/,ip)} {print}' "$f" > "$t" && cat "$t" > "$f"; then
        rm -f "$t"; ok "예전 규칙(0.0.0.0)을 Tailscale 주소로 바꿨습니다: $f"; add_result '개발 서버 원격 확인 규칙' '설치됨' "$ip"; return
      fi
      rm -f "$t"; warn "예전 규칙(0.0.0.0)을 못 바꿨습니다. $f 를 확인하세요."
    fi
    skip '이미 같은 제목이 있습니다.'
    add_result '개발 서버 원격 확인 규칙' '이미 있음' ''; return; fi
  [ -s "$f" ] && [ "$(tail -c1 "$f" | od -An -c | tr -d ' ')" != '\n' ] && printf '\n' >> "$f"
  printf '\n%s\n%s\n- 서버를 띄우면 브라우저를 열지 말고 http://%s:포트 주소만 알려준다\n' "$CLAUDE_RULE_TITLE" "$(dev_rule_line "$ip")" "$ip" >> "$f"
  ok "추가: $f"; add_result '개발 서버 원격 확인 규칙' '설치됨' "$ip"
}

# ═══ 계정 로그인 — 깔린 도구만, 아직 로그인 안 된 것만 묻는다 ═══
#  로그인은 각 도구의 공식 명령(브라우저 승인)으로 하고, 설치기는 비밀번호·토큰을 보지 않는다.
LOGIN_KEYS='claude github vercel supabase codex'
login_name() { case "$1" in claude) echo 'Claude Code' ;; github) echo 'GitHub' ;; vercel) echo 'Vercel' ;; supabase) echo 'Supabase' ;; codex) echo 'Codex (ChatGPT)' ;; esac; }
login_exe()  { case "$1" in github) echo gh ;; *) echo "$1" ;; esac; }
login_hint() {
  case "$1" in
    claude)   echo '브라우저가 저절로 열려요 → Claude 계정으로 승인. 코드가 나오면 이 창에 붙여 넣고 Enter.' ;;
    github)   echo '브라우저가 저절로 열려요 → 코드는 이미 복사돼 있으니 붙여 넣고(⌘+V) 승인.' ;;
    vercel)   echo '브라우저가 저절로 열려요 → Continue with GitHub 등으로 로그인 → 승인.' ;;
    supabase) echo 'Enter 한 번 → 브라우저가 열리면 로그인 → 나온 확인 코드를 이 창에 붙여 넣고 Enter. (Supabase 는 이 방식만 돼요)' ;;
    codex)    echo '브라우저가 저절로 열려요 → ChatGPT 계정으로 로그인.' ;;
  esac
}
# 로그인 명령이 찍는 첫 https 주소를 브라우저로 대신 연다 (터미널에서 주소를 누를 필요 없게)
open_first_url() {
  local line u opened=0
  while IFS= read -r line; do
    line=$(printf '%s' "$line" | sed $'s/\x1b\\[[0-9;?]*[A-Za-z]//g')
    printf '%s\n' "$line"
    if [ $opened = 0 ]; then
      u=$(printf '%s' "$line" | grep -oE 'https://[^[:space:]"<>]+' | head -1)
      if [ -n "$u" ]; then
        opened=1
        if open "$u" >/dev/null 2>&1; then ok '브라우저를 열었습니다. 브라우저에서 승인하세요.'; else warn '브라우저를 못 열었습니다. 위 주소를 직접 여세요.'; fi
      fi
    fi
  done
  return 0
}
# 로그인돼 있으면 0 — 입력을 비워(</dev/null) 로그인 화면이 저절로 뜨지 않게 한다
login_test() {
  case "$1" in
    claude)   claude auth status </dev/null 2>/dev/null | grep -q '"loggedIn": *true' ;;
    github)   gh auth status --hostname github.com </dev/null >/dev/null 2>&1 ;;
    vercel)   vercel whoami </dev/null >/dev/null 2>&1 ;;
    supabase) supabase projects list </dev/null >/dev/null 2>&1 ;;
    codex)    [ -f "${CODEX_HOME:-$HOME/.codex}/auth.json" ] ;;
  esac
}
login_run() {
  case "$1" in
    claude)   claude auth login </dev/tty ;;
    github)   printf '\n' | gh auth login --hostname github.com --git-protocol https --web --clipboard 2>&1 | open_first_url ;;
    vercel)   vercel login </dev/null 2>&1 | open_first_url ;;
    supabase) supabase login </dev/tty ;;
    codex)    codex login </dev/tty ;;
  esac
}
git_identity_from_github() {
  # git 커밋에 남는 이름·이메일이 비어 있을 때만 GitHub 계정으로 채운다 (이메일은 GitHub 가 주는 비공개용 주소)
  have git || return 0
  [ -n "$(git config --global --get user.name)" ] && [ -n "$(git config --global --get user.email)" ] && return 0
  [ "$DRYRUN" = 1 ] && { info '(할 일) git 이름·이메일이 비어 있으면 GitHub 계정 이름과 noreply 주소로 채움'; return 0; }
  local login id
  login=$(gh api user --jq .login 2>/dev/null); id=$(gh api user --jq .id 2>/dev/null)
  case "$login" in ''|*[!A-Za-z0-9-]*) warn 'GitHub 계정 정보를 읽지 못해 git 이름 설정은 건너뜁니다.'; return 0 ;; esac
  case "$id" in ''|*[!0-9]*) warn 'GitHub 계정 정보를 읽지 못해 git 이름 설정은 건너뜁니다.'; return 0 ;; esac
  [ -n "$(git config --global --get user.name)" ] || git config --global user.name "$login"
  [ -n "$(git config --global --get user.email)" ] || git config --global user.email "$id+$login@users.noreply.github.com"
  ok 'git 이름·이메일을 GitHub 계정으로 맞췄습니다.'
  printf '      계정: %s\n' "$login"   # 계정 이름은 화면에만 (기록 파일에는 남기지 않음)
}
# 지금 연결된 계정 이름. 알려 주지 않는 도구(Supabase·Codex)는 빈 글자
login_account() {
  case "$1" in
    claude)    claude auth status </dev/null 2>/dev/null | sed -n 's/.*"email": *"\([^"]*\)".*/\1/p' | head -1 ;;
    github)    gh api user --jq .login 2>/dev/null ;;
    vercel)    vercel whoami </dev/null 2>/dev/null | tail -1 ;;
    tailscale) "$(ts_cli)" status --peers=false 2>/dev/null | awk '/^100\./ {print $3; exit}' ;;
  esac
}
login_site() { case "$1" in claude) echo claude.ai ;; github) echo github.com ;; vercel) echo vercel.com ;; supabase) echo supabase.com ;; codex) echo chatgpt.com ;; tailscale) echo login.tailscale.com ;; esac; }
login_logout() {  # login_logout 도구 지금계정
  case "$1" in
    claude)   claude auth logout ;;
    github)   if [ -n "$2" ]; then gh auth logout --hostname github.com --user "$2"; else gh auth logout --hostname github.com; fi ;;
    vercel)   vercel logout ;;
    supabase) supabase logout --yes ;;
    codex)    codex logout ;;
  esac </dev/null >/dev/null 2>&1
}
# 로그인 한 번 하고 확인까지. 되면 0. 결과는 표에 적는다
one_login() {
  local k="$1" name label
  name=$(login_name $k); label="로그인: $name"
  info "$(login_hint $k)"
  login_run $k
  if [ $k = codex ] && ! login_test codex; then
    warn '브라우저 로그인이 안 됐습니다. 코드 입력 방식으로 다시 합니다 (화면의 주소·코드를 브라우저에 입력).'
    codex login --device-auth </dev/null 2>&1 | open_first_url
  fi
  if login_test $k; then
    ok "$name 로그인 완료"
    [ $k = github ] && { gh auth setup-git >/dev/null 2>&1; git_identity_from_github; }
    add_result "$label" '설치됨' '로그인 완료'; return 0
  fi
  warn "$name 로그인이 확인되지 않습니다."; add_result "$label" '실패' '로그인 확인 안 됨 — --login 으로 다시'; return 1
}

# ── 계정 바꾸기: 로그아웃 → 다시 로그인. 계정 이름은 화면에만 보이고 기록 파일에는 남기지 않는다 ──
switch_login() {  # switch_login 도구 예전계정
  local k="$1" old="$2" name now last
  name=$(login_name $k)
  say ''; say "${C}    [$name] 계정 바꾸기${N}"
  if ! login_logout $k "$old"; then
    bad "$name 로그아웃이 안 됐습니다. 계정을 바꾸지 않았습니다."; add_result "로그인: $name" '실패' '로그아웃 실패 — 계정 그대로'; return
  fi
  ok '로그아웃했습니다. 이제 바꿀 계정으로 로그인하세요.'
  one_login $k || return
  now=$(login_account $k)
  [ -n "$now" ] && printf '      지금 계정: %s\n' "$now"
  if [ -n "$now" ] && [ "$now" = "$old" ]; then
    warn "아까와 같은 계정입니다. 브라우저에서 $(login_site $k) 를 로그아웃한 뒤 다시 하세요."
    last=$((${#RES_N[@]}-1)); RES_S[$last]='실패'; RES_M[$last]='같은 계정으로 다시 연결됨'; return
  fi
  [ $k = github ] && update_git_identity
  return 0
}
update_git_identity() {
  # 커밋에 남는 이름이 예전 계정 것일 수 있어 묻고 바꾼다
  local login id mail n m
  have git || return 0
  login=$(gh api user --jq .login 2>/dev/null); id=$(gh api user --jq .id 2>/dev/null)
  case "$login" in ''|*[!A-Za-z0-9-]*) return 0 ;; esac
  case "$id" in ''|*[!0-9]*) return 0 ;; esac
  mail="$id+$login@users.noreply.github.com"
  n=$(git config --global --get user.name); m=$(git config --global --get user.email)
  [ "$n" = "$login" ] && [ "$m" = "$mail" ] && return 0
  printf '      커밋에 남는 이름·이메일: %s <%s>\n' "$n" "$m"
  ask_yn '이것도 새 GitHub 계정으로 바꿀까요? (본인 것이 맞으면 n)' n || return 0
  git config --global user.name "$login"; git config --global user.email "$mail"
  ok 'git 이름·이메일을 새 계정으로 바꿨습니다.'
}
switch_tailscale() {  # switch_tailscale 예전계정
  local old="$1" label='로그인: Tailscale' tsc oldip ip now
  say ''; say "${C}    [Tailscale] 계정 바꾸기${N}"
  if [ -n "${SSH_CONNECTION:-}" ]; then
    warn '원격(SSH)으로 접속 중이라 하지 않습니다. 로그아웃하면 접속이 끊깁니다. 이 Mac 앞에서 다시 실행하세요.'
    add_result "$label" '건너뜀' '원격 접속 중'; return
  fi
  warn '바꾸는 동안 이 Mac 으로의 원격 접속이 끊기고, 이 Mac 의 100.x 주소가 바뀔 수 있습니다.'
  ask_yn '계속할까요?' n || { add_result "$label" '건너뜀' '선택 안 함'; return; }
  tsc=$(ts_cli); oldip=$(ts_ip)
  if ! "$tsc" logout </dev/null >/dev/null 2>&1; then
    bad 'Tailscale 로그아웃이 안 됐습니다. 메뉴 막대의 Tailscale 아이콘에서 직접 바꿔 주세요.'
    add_result "$label" '실패' '로그아웃 실패 — 계정 그대로'; return
  fi
  ok '로그아웃했습니다. 이제 바꿀 계정으로 로그인하세요.'
  "$tsc" login --timeout 10m 2>&1 | open_first_url
  ip=$(ts_ip)
  if [ -z "$ip" ]; then
    info '메뉴 막대의 Tailscale 아이콘 → Log in 으로 로그인하세요.'
    wait_enter '로그인을 마쳤으면 Enter'
    ip=$(ts_ip)
  fi
  [ -n "$ip" ] || { warn 'Tailscale 로그인이 확인되지 않습니다.'; add_result "$label" '실패' '메뉴 막대 아이콘 → Log in 으로 다시'; return; }
  TS_IP="$ip"; now=$(login_account tailscale)
  [ -n "$now" ] && printf '      지금 계정: %s\n' "$now"
  if [ -n "$now" ] && [ "$now" = "$old" ]; then
    warn '아까와 같은 계정으로 보입니다. 로그인 화면에서 다른 계정을 고르세요.'
    add_result "$label" '실패' '같은 계정으로 다시 연결됨'
  else
    ok "Tailscale 로그인 완료 — 이 Mac 주소: $ip"
    info '예전 계정 주인은 Tailscale 관리 화면(login.tailscale.com)에서 이 Mac 을 지우는 게 안전합니다.'
    add_result "$label" '설치됨' "로그인 완료 · 주소 $ip"
  fi
  if [ -n "$oldip" ] && [ "$oldip" != "$ip" ]; then
    update_rule_ip "$oldip" "$ip"
    warn "주소가 $oldip → $ip 로 바뀌었습니다. 다른 기기(조종 PC·휴대폰)에 적어 둔 주소도 바꾸세요."
  fi
}
update_rule_ip() {
  # 설치기가 CLAUDE.md 에 넣은 개발 서버 주소만 새 주소로 바꾼다
  local f="$HOME/.claude/CLAUDE.md" t
  grep -qsF "http://$1:포트" "$f" || return 0
  t=$(mktemp) || return 0
  if sed -e "s#http://${1//./\\.}:포트#http://$2:포트#g" -e "s#(Next: -H ${1//./\\.} / Vite: --host ${1//./\\.})#(Next: -H $2 / Vite: --host $2)#g" "$f" > "$t" && cat "$t" > "$f"; then ok "CLAUDE.md 의 개발 서버 주소도 $2 로 바꿨습니다."; else warn 'CLAUDE.md 주소를 못 바꿨습니다.'; fi
  rm -f "$t"
}
SWITCHED=''
account_switch() {  # account_switch 로그인된도구들… — 계정을 보여 주고 바꿀 것만 바꾼다
  local k i keys=() names=() accts=() pick=()
  for k in "$@"; do keys+=("$k"); names+=("$(login_name $k)"); accts+=("$(login_account $k)"); done
  if [ "$ROLE" != Herdr ] && [ -n "$(ts_ip)" ]; then keys+=(tailscale); names+=(Tailscale); accts+=("$(login_account tailscale)"); fi
  [ ${#keys[@]} -gt 0 ] || return 0
  info '이미 로그인된 계정:'
  for i in "${!keys[@]}"; do printf '        %-16s %s\n' "${names[$i]}" "${accts[$i]:-(계정 이름은 확인 못 함)}"; done
  ask_yn '다른 사람 계정이 있나요? 바꿀 게 있으면 y' n || return 0
  for i in "${!keys[@]}"; do ask_yn "${names[$i]} 계정을 바꿀까요?" n && pick+=("$i"); done
  [ ${#pick[@]} -gt 0 ] || return 0
  say ''
  warn '먼저 브라우저에서 아래 사이트를 로그아웃하세요. 안 하면 같은 계정으로 또 연결됩니다.'
  for i in "${pick[@]}"; do info "· $(login_site ${keys[$i]})"; done
  for i in "${pick[@]}"; do case "${keys[$i]}" in vercel|supabase|tailscale) info '· 구글·GitHub 버튼으로 로그인한다면 그쪽 계정도 확인하세요.'; break ;; esac; done
  wait_enter '로그아웃했으면 Enter'
  for i in "${pick[@]}"; do
    SWITCHED="$SWITCHED ${keys[$i]} "
    if [ "${keys[$i]}" = tailscale ]; then switch_tailscale "${accts[$i]}"; else switch_login "${keys[$i]}" "${accts[$i]}"; fi
  done
}
account_logins() {
  local k name label any=0 in=' '
  say ''; say "${G}  ── 계정 로그인 ──${N}"
  info '로그인 안 된 것은 로그인하고, 잘못 연결된 계정은 바꿀 수 있습니다. 나중에 하려면 --login 옵션으로 다시 실행하세요.'
  load_brew >/dev/null 2>&1
  for k in $LOGIN_KEYS; do have "$(login_exe $k)" && login_test $k && in="$in$k "; done
  account_switch $in
  for k in $LOGIN_KEYS; do
    have "$(login_exe $k)" || continue
    any=1; name=$(login_name $k); label="로그인: $name"
    case "$SWITCHED" in *" $k "*) continue ;; esac
    case "$in" in *" $k "*)
      skip "$name — 이미 로그인돼 있습니다."
      if [ $k = github ]; then
        if [ "$DRYRUN" = 1 ]; then info '(할 일) gh auth setup-git — git 이 GitHub 로그인을 쓰게 연결'; else gh auth setup-git >/dev/null 2>&1; fi
        git_identity_from_github
      fi
      add_result "$label" '이미 있음'; continue ;;
    esac
    say ''
    ask_yn "$name 에 로그인할까요?" y || { add_result "$label" '건너뜀' '나중에 --login'; continue; }
    [ "$DRYRUN" = 1 ] && { add_result "$label" '미리보기'; continue; }
    one_login $k
  done
  [ $any = 1 ] || skip '로그인할 도구가 없습니다.'
}

# ═══ 작동 확인 + 띄우기 ═══
test_all_working() {
  local line n cmd exe out
  say ''; say "${G}  ── 작동 확인 ──${N}"
  load_brew >/dev/null 2>&1
  while IFS='^' read -r n cmd; do
    [ -n "$n" ] || continue
    exe=${cmd%% *}
    have "$exe" || continue
    [ "$DRYRUN" = 1 ] && { info "(할 일) $cmd"; continue; }
    if out=$($cmd </dev/null 2>&1); then
      [ "$exe" = hc ] && out='작동함'
      ok "$(printf '%-13s %s' "$n" "$(printf '%s\n' "$out" | sed '/^[[:space:]]*$/d' | head -1)")"
    else
      bad "$n — 실행되지 않습니다: $(printf '%s\n' "$out" | head -1)"; add_result "작동 확인: $n" '실패' "$(printf '%s\n' "$out" | head -1)"
    fi
  done <<'LIST'
Git^git --version
Node.js^node --version
GitHub CLI^gh --version
Python^python3.12 --version
Vercel CLI^vercel --version
Supabase CLI^supabase --version
Claude Code^claude --version
Codex^codex --version
Herdr (hc)^hc --help
LIST
  local t; t=$(ts_cli)
  if [ -n "$t" ]; then
    [ "$DRYRUN" = 1 ] && info '(할 일) tailscale version' || ok "$(printf '%-13s %s' Tailscale "$("$t" version 2>/dev/null | head -1)")"
  fi
}
open_apps() {
  local names='' herdr='' code='' aside=''
  [ -d "$HOME/Applications/Herdr.app" ] && herdr="$HOME/Applications/Herdr.app"
  [ -z "$herdr" ] && [ -d /Applications/Herdr.app ] && herdr=/Applications/Herdr.app
  [ "$ROLE" != Herdr ] && [ -d '/Applications/Visual Studio Code.app' ] && code='/Applications/Visual Studio Code.app'
  [ -n "$herdr" ] && names='Herdr'
  [ -n "$code" ] && names="${names:+$names · }VS Code"
  if [ "$ROLE" = Herdr ]; then
    [ -d "$HOME/Applications/Aside.app" ] && aside="$HOME/Applications/Aside.app"
    [ -d /Applications/Aside.app ] && aside=/Applications/Aside.app
  fi
  [ -n "$aside" ] && names="${names:+$names · }Aside"
  [ -n "$names" ] || return 0
  say ''
  ask_yn "$names 을(를) 지금 열까요?" y || return 0
  [ "$DRYRUN" = 1 ] && return 0
  [ -n "$herdr" ] && { open "$herdr" && ok 'Herdr 를 열었습니다.' || warn 'Herdr 열기 실패'; }
  [ -n "$code" ] && { open "$code" && ok 'VS Code 를 열었습니다.' || warn 'VS Code 열기 실패'; }
  [ -n "$aside" ] && { open "$aside" && ok 'Aside 를 열었습니다.' || warn 'Aside 열기 실패'; }
  return 0
}
show_results() {
  say ''
  say "${G}  ═══════════════ 결과 ═══════════════${N}"
  fails=0
  for idx in "${!RES_N[@]}"; do
    printf '   %-30s %-8s %s\n' "${RES_N[$idx]}" "${RES_S[$idx]}" "${RES_M[$idx]}"
    log "표: ${RES_N[$idx]} | ${RES_S[$idx]} | ${RES_M[$idx]}"
    [ "${RES_S[$idx]}" = '실패' ] && fails=$((fails+1))
  done
  [ $fails -gt 0 ] && say "${R}  실패 $fails 건 — 위 내용과 기록 파일을 확인하세요.${N}"
  return 0
}

# ═══ 역할별 순서 ═══
BASIC='clt brew git gitsetup node gh vscode python vercel supabase claude codex sbrule bypass shortcuts loginlink'
STEPS_BASIC="$BASIC"
STEPS_HERDR="$BASIC herdr herdrcore aside"
STEPS_WORK="$BASIC herdr herdrcore sleep remote tailscale tslogin keyhelper"
STEPS_CONTROL='clt brew git gitsetup node vscode claude sbrule bypass shortcuts loginlink tailscale tslogin herdr sshkey pubkey remotekey sshtest herdrmachine'
ALL_KEYS="$BASIC herdr herdrcore aside sleep remote tailscale tslogin keyhelper sshkey pubkey remotekey sshtest herdrmachine"

# ═══ 시작 ═══
clear 2>/dev/null
say ''
say "${G}  ╔══════════════════════════════════════════════╗${N}"
say "${G}  ║   호야 설치기 (Mac) — 개발 도구 + Herdr 원격 작업 환경 ║${N}"
say "${G}  ╚══════════════════════════════════════════════╝${N}"
[ "$DRYRUN" = 1 ] && say "${C}  [미리보기 모드] 아무것도 설치하거나 바꾸지 않고, 할 일만 보여 줍니다.${N}"
if [ "$(uname -s)" != Darwin ]; then
  if [ "$DRYRUN" = 1 ]; then say "${Y}  (macOS 가 아니지만 미리보기라 계속합니다)${N}"; else say "${R}  이 설치기는 macOS 전용입니다. 윈도우는 install.ps1 을 쓰세요.${N}"; exit 1; fi
fi
say ''
say "${Y}  · 설치 중 관리자 비밀번호(Mac 로그인 비밀번호)를 물을 수 있습니다. 안 보여도 정상입니다.${N}"
say "${D}  · 이미 설치된 건 건너뛰니 여러 번 실행해도 괜찮습니다.${N}"
[ "$DRYRUN" = 0 ] && say "${D}  · 기록: $LOG_FILE${N}"
say ''
load_brew >/dev/null 2>&1
case ":$PATH:" in *":$LOCAL_BIN:"*) ;; *) [ -d "$LOCAL_BIN" ] && export PATH="$LOCAL_BIN:$PATH" ;; esac

if [ "$LOGIN_ONLY" = 1 ]; then
  account_logins; test_all_working; open_apps; show_results; say ''; exit 0
fi

SELECTED=''
CLAUDE_SETTINGS=0
if [ -z "$ROLE" ]; then
  say '  이 Mac 의 역할을 골라 주세요.'
  say '    1. 기본 개발 도구만'
  say '    2. 작업 PC  — 항상 켜 두고 에이전트가 실제로 도는 Mac (맥미니 등)'
  say '    3. 조종 PC  — 원격으로 지시만 하는 Mac (노트북 등)'
  say '    4. 직접 고르기'
  say '    5. 기본 + Herdr — 1번에 Herdr 와 Aside 브라우저를 더함 (Tailscale·SSH 같은 원격 설정 없음)'
  while true; do printf '  번호: '; n=$(read_tty) || exit 1; case "$n" in 1) ROLE='기본'; break ;; 2) ROLE='작업PC'; break ;; 3) ROLE='조종PC'; break ;; 4) ROLE='직접'; break ;; 5) ROLE='Herdr'; break ;; esac; done
fi
log "역할: $ROLE"

case "$ROLE" in
  기본)   TITLE='기본 개발 도구만'; LIST="$STEPS_BASIC" ;;
  Herdr)  TITLE='기본 + Herdr + Aside 브라우저 (이 Mac 에서만, 원격 없음)'; LIST="$STEPS_HERDR" ;;
  작업PC) TITLE='작업 PC (항상 켜 두고 에이전트가 실제로 도는 Mac)'; LIST="$STEPS_WORK"; CLAUDE_SETTINGS=1 ;;
  조종PC) TITLE='조종 PC (원격으로 지시만 하는 Mac)'; LIST="$STEPS_CONTROL" ;;
  직접)   TITLE='직접 고르기'; LIST=''; CLAUDE_SETTINGS=1
          say ''; say '  설치할 항목마다 y/n 을 눌러 주세요.'
          for k in $ALL_KEYS; do ask_yn "$(field $k 1) — $(field $k 2)" "$(field $k 5)" && LIST="$LIST $k"; done ;;
esac

for k in $LIST; do
  if [ "$(field $k 4)" = 1 ] && [ "$ROLE" != 직접 ] && [ "$DRYRUN" = 0 ]; then
    say ''
    if ask_yn "[선택] $(field $k 1) — 진행할까요? ($(field $k 2))" "$(field $k 5)"; then SELECTED="$SELECTED $k"; else add_result "$(field $k 1)" '건너뜀' '선택 안 함'; fi
  else SELECTED="$SELECTED $k"; fi
done

TOTAL=0; for k in $SELECTED; do TOTAL=$((TOTAL+1)); done
say ''
say "${G}  ── 역할: $TITLE · 할 일 $TOTAL 가지 ──${N}"
i=0
for k in $SELECTED; do
  i=$((i+1)); tags=''
  [ "$(field $k 3)" = 1 ] && tags="$tags, 관리자 비밀번호"
  [ "$(field $k 4)" = 1 ] && tags="$tags, 선택·기본 $([ "$(field $k 5)" = y ] && echo 예 || echo 아니오)"
  [ -n "$(field $k 6)" ] && tags="$tags, 물어봄"
  check "$k" && tags="$tags, 이미 있음"
  [ -n "$tags" ] && tags=" [${tags#, }]"
  printf '   %2d. %s%s\n' "$i" "$(field $k 1)" "$tags"
  printf '       %s%s%s\n' "$D" "$(field $k 2)" "$N"
done
[ "$CLAUDE_SETTINGS" = 1 ] && say '   +  Claude Code 개발 서버 규칙 — 따로 묻고 기본값은 "아니오"'
say ''
if [ "$DRYRUN" = 0 ]; then
  printf '  시작하려면 Enter, 그만두려면 n '; go=$(read_tty) || exit 1
  case "$go" in n|N|no|아니*) say '  그만둡니다.'; exit 0 ;; esac
fi

i=0
for k in $SELECTED; do
  i=$((i+1)); name=$(field $k 1)
  say ''
  say "${C}  [$i/$TOTAL] $name $([ "$DRYRUN" = 1 ] && echo '— 할 일' || echo '진행 중...')${N}"
  info "$(field $k 2)"
  [ "$(field $k 3)" = 1 ] && info '※ 이 단계는 관리자 비밀번호(Mac 로그인 비밀번호)가 필요할 수 있습니다.'
  if check "$k"; then skip '이미 있습니다. 건너뜁니다.'; add_result "$name" '이미 있음'; continue; fi
  if [ "$(field $k 4)" = 1 ] && [ "$DRYRUN" = 1 ]; then
    ask_yn "[선택] $name — 진행할까요?" "$(field $k 5)" || { add_result "$name" '건너뜀' '기본값 아니오'; continue; }
  fi
  q=$(field $k 6)
  if [ -n "$q" ]; then ask_yn "$q" "$(field $k 5)" || { skip '건너뜁니다.'; add_result "$name" '건너뜀' '선택 안 함'; continue; }; fi
  [ "$DRYRUN" = 1 ] && { add_result "$name" '미리보기'; continue; }
  run "$k"; rc=$?
  case $rc in
    0)  ok '완료'; add_result "$name" '설치됨' ;;
    10) skip '이미 설치돼 있었습니다.'; add_result "$name" '이미 있음' ;;
    11) skip '건너뜁니다.'; add_result "$name" '건너뜀' ;;
    12) add_result "$name" '안내함' '직접 할 일 있음 (위 안내 참고)' ;;
    *)  bad "${ERR:-알 수 없는 오류}"; add_result "$name" '실패' "${ERR:-}" ;;
  esac
done

# 이미 있어서 설치를 건너뛴 도구도 새 터미널에서 찾을 수 있게 경로를 확인한다
if [ "$DRYRUN" = 0 ] && { [ -x "$LOCAL_BIN/claude" ] || [ -x "$LOCAL_BIN/hc" ]; }; then ensure_local_bin; fi

if [ "$CLAUDE_SETTINGS" = 1 ]; then
  say ''; say "${C}  [+] Claude Code 전역 설정 (선택)${N}"
  claude_dev_rule
fi

account_logins
test_all_working
open_apps
show_results
say ''
say "${G}  다음에 할 일${N}"
for idx in "${!RES_N[@]}"; do case "${RES_N[$idx]}|${RES_S[$idx]}" in '로그인:'*'|건너뜀'|'로그인:'*'|실패') say '   · 로그인 못 한 게 있으면 나중에 같은 명령 끝에 -- --login 을 붙여 다시 실행하세요.'; break ;; esac; done
case " $SELECTED " in *' herdr '*) say '   · Herdr 를 열고 Spaces 옆 + (또는 단축키) 로 Space 를 만든 뒤 cd 프로젝트폴더 → claude' ;; esac
if [ "$ROLE" = 작업PC ]; then
  say "   · 이 Mac 주소: $([ -n "${TS_IP:-}" ] && echo "$(id -un)@$TS_IP" || echo '(Tailscale 로그인 후 tailscale ip -4)') — 조종 PC 설치 때 필요합니다."
  say '   · 휴대폰 Herdr 앱의 키는 데스크탑 [SSH 키 등록.command] 로 등록하세요.'
  say '   · macOS 방화벽이 켜져 있으면, 개발 서버를 처음 띄울 때 뜨는 「들어오는 연결 허용」 창에서 [허용].'
fi
[ "$ROLE" = 조종PC ] && say "   · Herdr 를 열면 왼쪽에 'work-pc'(작업 PC) 가 보여요. 안 보이면 Add a machine → 사용자@100.x.x.x → Add"
say '   · 자세한 사용법과 문제 해결: 사용설명서.md (github.com/Hoya101/hoyakit)'
[ "$DRYRUN" = 0 ] && say "${D}   · 기록 파일: $LOG_FILE${N}"
say "${Y}   · 새로 깐 프로그램은 터미널 창을 새로 열어야 인식됩니다.${N}"
say ''
