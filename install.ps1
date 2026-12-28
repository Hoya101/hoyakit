<#
  호야 설치기 (HoyaKit) — 윈도우 개발 도구 + Herdr 원격 작업 환경을 한 번에 설치한다.

  실행
    내 PC      : 실행.bat 더블클릭
    다른 PC    : powershell -NoProfile -ExecutionPolicy Bypass -c "irm (주소)/install.ps1 -OutFile ([IO.Path]::GetTempPath()+'hoyakit.ps1'); & ([IO.Path]::GetTempPath()+'hoyakit.ps1')"
  옵션
    -Role 작업PC | 조종PC | 기본 | Herdr   메뉴 없이 바로 그 역할로 실행 (Herdr = 기본 + Herdr, 원격 없음)
    -DryRun                       아무것도 설치·변경하지 않고 할 일만 보여 줌
    -Login                        설치는 건너뛰고 계정 로그인·계정 바꾸기 → 작동 확인 → 프로그램 열기만 함
    -ExportKeyHelper 경로          키등록.ps1 을 그 경로로 저장만 하고 끝냄(개발용)

  하지 않는 것: 되돌릴 수 없는 시스템 설정 변경, 비밀번호·토큰 입력받기/저장, 동의 없는 bypass 설정,
               묻지 않고 만드는 바로가기(cc·cx 는 물어보고 기본값 아니오), 외부로 정보 전송.
  파일 인코딩: UTF-8 with BOM (윈도우 파워셸 5.1 한글 깨짐 방지)
#>
[CmdletBinding()]
param(
    [ValidateSet('', '작업PC', '조종PC', '기본', 'Herdr')]
    [string]$Role = '',
    [switch]$DryRun,
    [switch]$Login,
    [string]$ExportKeyHelper = ''
)

# ═══════════════════════════════════════════════════════════════
#  ▼ 설치 목록 — winget ID 는 2026-12-20 에 winget show --id … --exact 로 확인함
# ═══════════════════════════════════════════════════════════════
$WingetIds = @{
    git       = 'Git.Git'
    node      = 'OpenJS.NodeJS.LTS'
    gh        = 'GitHub.cli'
    vscode    = 'Microsoft.VisualStudioCode'
    python    = 'Python.Python.3.12'
    tailscale = 'Tailscale.Tailscale'
}
$VsCodeKoreanPack  = 'MS-CEINTL.vscode-language-pack-ko'
$VsCodeExtensions  = @($VsCodeKoreanPack, 'pkief.material-icon-theme', 'openai.chatgpt', 'anthropic.claude-code')   # 한국어·아이콘·Codex·Claude Code
$ClaudeNpmPkg      = '@anthropic-ai/claude-code'   # 공식 설치가 실패할 때만 쓰는 대안
$CodexNpmPkg       = '@openai/codex'
$CodexInstallCmd   = '$env:CODEX_NON_INTERACTIVE = ''1''; irm https://chatgpt.com/codex/install.ps1 | iex'   # OpenAI 공식 (github.com/openai/codex README)
$CodexWingetId     = 'OpenAI.Codex'                # 예전에 쓰던 winget 판 — 지울 때만 쓴다
$LatestPs1Url      = 'https://github.com/Hoya101/hoyakit/releases/latest/download/install.ps1'
$MinWinBuild       = 17763                         # 윈도우 10 1809 이상
$ClaudeInstallCmd  = 'irm https://claude.ai/install.ps1 | iex'                    # Claude Code 공식 설치 명령
$HerdrInstallCmd   = 'irm https://releases.herdr.dev/app/install.ps1 | iex'       # herdr.dev/download 에서 확인
$HerdrCoreCmd      = 'irm https://releases.herdr.dev/core/install.ps1 | iex'      # Herdr 본체(hc)만 — 앱 설치기가 본체 설치에 실패해도 그냥 끝나서 따로 채운다
$AsidePage         = 'https://aside.com/download?os=win'                         # Aside 브라우저 공식 내려받기 화면 (winget 에 없음)
$AsideSigner       = 'AT YOUR SIDE INC'                                          # 설치 파일 서명 회사
$AsideMinBuild     = 19045                         # Aside 는 윈도우 10 22H2 이상
$SupabaseRepo      = 'supabase/cli'                                               # GitHub 공식 배포 파일 + checksums.txt
$FirewallRuleName  = 'Tailscale dev servers'
$TailscaleRange    = '100.64.0.0/10'
$DevPorts          = @('3000-3010', '4173', '4200', '5000-5010', '5173-5183', '8000-8010', '8080-8090')   # Next·Vite·Angular·Python 등 개발 서버가 쓰는 포트만
$ClaudeRuleTitle   = '## 개발 서버 실행 규칙'
$SupabaseRuleTitle = '## Supabase 규칙'
$SupabaseRules     = @(
    '- Supabase 프로젝트를 새로 만들 때는 리전을 Northeast Asia (Seoul) 로 고른다.'
    '- 표(table)와 저장 폴더(storage bucket) 이름 앞에 프로젝트 이름을 붙인다. 예) crm_customers, 폴더는 crm-photos'
    '- 만들기 전에 같은 이름이 있는지 먼저 확인하고, 다른 프로젝트 이름이 붙은 표·폴더는 고치거나 지우지 않는다.'
)

$KitHome  = Join-Path $env:LOCALAPPDATA 'HoyaKit'
$KitBin   = Join-Path $KitHome 'bin'
$LogDir   = Join-Path $KitHome 'logs'
$KeyHelperPath = Join-Path $KitHome '키등록.ps1'

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}

# ═══════════════════════════════════════════════════════════════
#  키 등록 핵심 — 키등록.ps1 과 조종 PC 의 원격 등록이 같이 쓴다
# ═══════════════════════════════════════════════════════════════
$RegisterCore = @'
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
'@

$KeyHelperMain = @'
# ─────────────────────────────────────────────────────────────
#  키등록.ps1 — 작업 PC 에 다른 기기(휴대폰 Herdr 앱, 조종 PC)의 공개 키를 등록한다
#  관리자 계정이면 관리자 권한이 필요하다(스스로 다시 실행을 요청). 일반 계정은 자기 폴더에만 넣어서 필요 없다.
#  만든 곳: 호야 설치기(install.ps1)
# ─────────────────────────────────────────────────────────────
$ErrorActionPreference = 'Stop'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
# 관리자 확인 창에서 다른 계정으로 승인해도, 처음 실행한 사람에게 등록되도록 그 사람의 폴더·종류를 넘겨받는다
$userDir = if ($args.Count -ge 1) { "$($args[0])" } else { $env:USERPROFILE }
$kind = if ($args.Count -ge 2) { "$($args[1])" } elseif ((& "$env:SystemRoot\System32\whoami.exe" /groups /fo csv /nh) -match 'S-1-5-32-544') { 'admin' } else { 'user' }
if ($kind -eq 'admin' -and -not $isAdmin) {
    Write-Host ''
    Write-Host '  관리자 권한이 필요합니다. 곧 뜨는 확인 창에서 [예] 를 눌러 주세요.' -ForegroundColor Yellow
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" "' + $userDir + '" ' + $kind)
    } catch {
        Write-Host "  관리자 확인이 취소됐습니다: $($_.Exception.Message)" -ForegroundColor Red
        Read-Host '  Enter 를 누르면 끝납니다' | Out-Null
    }
    return
}

Write-Host ''
Write-Host '  ═══ SSH 공개 키 등록 ═══' -ForegroundColor Green
Write-Host '  휴대폰 Herdr 앱이나 조종 PC 에서 보여 준 공개 키 한 줄을 붙여 넣으세요.'
Write-Host '  (ssh-ed25519 또는 ssh-rsa 로 시작합니다. 따옴표는 붙이지 않아도 됩니다.)'
Write-Host '  붙여 넣기: 마우스 오른쪽 클릭 또는 Ctrl+V'
Write-Host "  등록할 계정: $(Split-Path $userDir -Leaf)"
Write-Host ''
while ($true) {
    $k = Read-Host '  공개 키'
    if (-not $k) { Write-Host '  아무것도 입력하지 않아 끝냅니다.'; break }
    $r = Add-HoyaKey $k $userDir $kind
    if ($r -eq 'BADKEY') {
        Write-Host '  공개 키 모양이 아닙니다. ssh-ed25519 또는 ssh-rsa 로 시작하는 한 줄 전체를 넣어 주세요.' -ForegroundColor Red
        continue
    }
    foreach ($p in ($r -split ';')) {
        $f = $p -split '\|'
        switch ($f[0]) {
            'ADD'     { Write-Host "  [등록] $($f[1])" -ForegroundColor Green }
            'SKIP'    { Write-Host "  [이미 있음] $($f[1])" -ForegroundColor DarkGray }
            'ACL'     { Write-Host "  [권한 정리] $($f[1])" -ForegroundColor Green }
            'FAIL'    { Write-Host "  [실패] $($f[1]) — $($f[2])" -ForegroundColor Red }
        }
    }
    Write-Host ''
    if ($r -like 'RESULT|OK*') { Write-Host '  끝났습니다. 휴대폰이나 다른 PC 에서 다시 Connect 해 보세요.' -ForegroundColor Green }
    else { Write-Host '  등록하지 못했습니다. 위의 [실패] 내용을 확인하세요.' -ForegroundColor Red }
    $more = Read-Host '  키를 하나 더 등록할까요? (y/n)'
    if ($more -notmatch '^(y|yes|ㅛ|예|네|응)$') { break }
}
Read-Host '  Enter 를 누르면 끝납니다' | Out-Null
'@

$KeyHelperScript = $RegisterCore + "`r`n" + $KeyHelperMain

if ($ExportKeyHelper) {
    if ($DryRun) { Write-Host "(미리보기) 키등록.ps1 저장 예정: $ExportKeyHelper"; return }
    [IO.File]::WriteAllText($ExportKeyHelper, $KeyHelperScript, (New-Object System.Text.UTF8Encoding $true))
    Write-Host "키등록.ps1 저장: $ExportKeyHelper"
    return
}

# ═══════════════════════════════════════════════════════════════
#  화면·기록 도우미
# ═══════════════════════════════════════════════════════════════
$Stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
$LogFile = Join-Path $LogDir "설치_$Stamp.log"
$Results = New-Object System.Collections.ArrayList
$script:Answers = @{}

function Write-Log([string]$Text) {
    if ($DryRun) { return }
    try {
        if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Force $LogDir | Out-Null }
        [IO.File]::AppendAllText($LogFile, ("[{0}] {1}`r`n" -f (Get-Date -Format 'HH:mm:ss'), $Text), (New-Object System.Text.UTF8Encoding $false))
    } catch {}
}
function Say([string]$Text, [string]$Color = 'White') { Write-Host $Text -ForegroundColor $Color; Write-Log $Text }
function Say-Ok([string]$t)   { Say "    ✔ $t" 'Green' }
function Say-Skip([string]$t) { Say "    → $t" 'DarkGray' }
function Say-Warn([string]$t) { Say "    ! $t" 'Yellow' }
function Say-Fail([string]$t) { Say "    ✖ $t" 'Red' }
function Say-Info([string]$t) { Say "      $t" 'Gray' }

function Add-Result([string]$Name, [string]$Status, [string]$Note = '') {
    [void]$Results.Add([pscustomobject]@{ 항목 = $Name; 결과 = $Status; 내용 = $Note })
    Write-Log "결과: $Name = $Status $Note"
}

function Ask-YesNo([string]$Question, [bool]$Default) {
    $hint = if ($Default) { 'Y/n' } else { 'y/N' }
    if ($DryRun) { Say-Info "(물어봄) $Question [$hint] — 미리보기에선 기본값 $(if($Default){'예'}else{'아니오'})"; return $Default }
    $a = Read-Host "    $Question [$hint]"
    Write-Log "질문: $Question → '$a'"
    if ([string]::IsNullOrWhiteSpace($a)) { return $Default }
    return ($a.Trim() -match '^(y|yes|ㅛ|예|네|응|ㅇ)$')
}

function Wait-Enter([string]$Text = '준비되면 Enter 를 누르세요') {
    if ($DryRun) { return }
    [void](Read-Host "    $Text")
}

function Update-SessionPath {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = (@($u, $m, $KitBin) | Where-Object { $_ }) -join ';'
}

function Add-UserPath([string]$Dir) {
    $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @(); if ($u) { $parts = $u -split ';' | Where-Object { $_ } }
    if ($parts -notcontains $Dir) {
        [Environment]::SetEnvironmentVariable('Path', ((@($parts) + $Dir) -join ';'), 'User')
    }
    Update-SessionPath
}

function Test-Cmd([string]$Name) { return [bool](Get-Command $Name -ErrorAction SilentlyContinue) }

function Test-IsAdmin {
    return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# 관리자 권한이 필요한 명령만 따로 실행한다. 결과 글은 임시 파일로 돌려받는다.
function Invoke-Elevated([string]$Body) {
    $tmp = Join-Path $env:TEMP ("hoyakit-admin-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $tmp | Out-Null
    $ps1 = Join-Path $tmp 'step.ps1'
    $out = Join-Path $tmp 'out.txt'
    $wrapped = "`$ErrorActionPreference='Stop'`r`n`$__o='$out'`r`ntry {`r`n$Body`r`n} catch { [IO.File]::AppendAllText(`$__o, 'ERROR|' + `$_.Exception.Message + `"``r``n`") }`r`n"
    [IO.File]::WriteAllText($ps1, $wrapped, (New-Object System.Text.UTF8Encoding $true))
    try {
        if (Test-IsAdmin) {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $ps1 | Out-Null
        } else {
            Say-Info '관리자 확인 창이 뜨면 [예] 를 눌러 주세요.'
            Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $ps1 + '"') | Out-Null
        }
        if (Test-Path $out) { return [IO.File]::ReadAllText($out) }
        return ''
    } catch {
        return "ERROR|관리자 확인이 취소됐거나 실행하지 못했습니다: $($_.Exception.Message)"
    } finally {
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 창 안을 클릭하면 실행이 멈추는 "빠른 편집" 을 설치하는 동안만 끈다.
$script:OldConsoleMode = $null
function Set-QuickEdit([bool]$On) {
    if ($DryRun) { return }
    try {
        if (-not ('HoyaKit.Con' -as [type])) {
            Add-Type -Namespace HoyaKit -Name Con -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern System.IntPtr GetStdHandle(int h);
[DllImport("kernel32.dll")] public static extern bool GetConsoleMode(System.IntPtr h, out uint m);
[DllImport("kernel32.dll")] public static extern bool SetConsoleMode(System.IntPtr h, uint m);
'@
        }
        $h = [HoyaKit.Con]::GetStdHandle(-10)
        $m = [uint32]0
        if (-not [HoyaKit.Con]::GetConsoleMode($h, [ref]$m)) { return }
        if (-not $On) { $script:OldConsoleMode = $m; [void][HoyaKit.Con]::SetConsoleMode($h, (($m -band (-bnot [uint32]0x40)) -bor [uint32]0x80)) }
        elseif ($null -ne $script:OldConsoleMode) { [void][HoyaKit.Con]::SetConsoleMode($h, $script:OldConsoleMode) }
    } catch {}
}

function Show-PasswordTips {
    Say ''
    Say '    ┌ 비밀번호 입력 전에 꼭 읽어 주세요 ─────────────────────' 'Yellow'
    Say '    │ · 비밀번호를 쳐도 화면에 아무것도 안 보이는 게 정상입니다.' 'Yellow'
    Say '    │ · 2분 안에 입력하고 Enter. 늦으면 접속이 끊깁니다.' 'Yellow'
    Say '    │ · 한/영 키가 영어인지, 숫자패드를 쓰면 Num Lock 이 켜졌는지 확인하세요.' 'Yellow'
    Say '    │ · 처음 접속이면 "yes/no" 를 물을 수 있습니다. 그때는 yes 를 칩니다.' 'Yellow'
    Say '    └─────────────────────────────────────────────' 'Yellow'
}

# ═══════════════════════════════════════════════════════════════
#  설치 동작
# ═══════════════════════════════════════════════════════════════
function Test-WingetInstalled([string]$Id) {
    if (-not (Test-Cmd 'winget')) { return $false }
    & winget list --id $Id --exact --accept-source-agreements --disable-interactivity *> $null
    return ($LASTEXITCODE -eq 0)
}

function Invoke-Download([string]$Url, [string]$OutFile) {
    # 끊기면 최대 3번 다시 받는다. 받는 중엔 .part 로 두었다가 다 받으면 이름을 바꾼다.
    $part = "$OutFile.part"
    for ($n = 1; $n -le 3; $n++) {
        try {
            Invoke-WebRequest -Uri $Url -OutFile $part -UseBasicParsing
            Move-Item -LiteralPath $part -Destination $OutFile -Force
            return
        } catch {
            Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
            if ($n -eq 3) { throw "내려받기 실패 (3번 시도): $Url — $($_.Exception.Message)" }
            Say-Warn "내려받기가 끊겼습니다. 다시 시도합니다 ($n/3)"; Start-Sleep -Seconds (3 * $n)
        }
    }
}
function Install-NpmGlobal([string]$Pkg) {
    Update-SessionPath
    if (-not (Test-Cmd 'npm')) { throw 'npm 이 없어 대안 설치도 못 합니다. Node.js 를 먼저 설치하세요.' }
    Say-Info "대안 설치: npm install -g $Pkg"
    & npm.cmd install -g $Pkg | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "npm 대안 설치도 실패했습니다 (코드 $LASTEXITCODE)" }
    Update-SessionPath
}
function Install-Winget([string]$Id) {
    if (-not (Test-Cmd 'winget')) { throw 'winget 이 없습니다. Microsoft Store 에서 "앱 설치 관리자(App Installer)" 를 설치한 뒤 다시 실행하세요.' }
    Say-Info "winget install $Id (몇 분 걸릴 수 있어요. 설치 프로그램이 관리자 확인 창을 띄우면 [예])"
    & winget install --id $Id --exact --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Host
    $code = $LASTEXITCODE
    Update-SessionPath
    if ($code -eq 0) { return 'OK' }
    if ($code -eq -1978335189 -or $code -eq -1978335135) { return 'ALREADY' }   # 이미 설치됨 / 업데이트 없음
    throw "winget 설치가 오류로 끝났습니다 (코드 $code)"
}

function Get-Sha256([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($Path)
    try { return (($sha.ComputeHash($fs) | ForEach-Object { $_.ToString('x2') }) -join '') } finally { $fs.Dispose(); $sha.Dispose() }
}

function Install-SupabaseCli {
    $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$SupabaseRepo/releases/latest" -UseBasicParsing -Headers @{ 'User-Agent' = 'HoyaKit' }
    $tag = $rel.tag_name; $ver = $tag.TrimStart('v')
    $zipName = "supabase_${ver}_windows_amd64.zip"
    $base = "https://github.com/$SupabaseRepo/releases/download/$tag"
    $tmp = Join-Path $env:TEMP ('hoyakit-supabase-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $tmp | Out-Null
    try {
        Say-Info "Supabase CLI $ver 공식 배포 파일 내려받는 중…"
        $zip = Join-Path $tmp $zipName
        Invoke-Download "$base/$zipName" $zip
        $sumFile = Join-Path $tmp 'checksums.txt'; Invoke-Download "$base/checksums.txt" $sumFile
        $sums = [IO.File]::ReadAllText($sumFile)
        if ($sums -is [byte[]]) { $sums = [Text.Encoding]::UTF8.GetString($sums) }
        $line = ($sums -split "`n") | Where-Object { $_ -match ([regex]::Escape($zipName) + '\s*$') } | Select-Object -First 1
        if (-not $line) { throw 'checksums.txt 에서 지문 값을 찾지 못했습니다.' }
        $want = ($line.Trim() -split '\s+')[0].ToLower()
        $got = Get-Sha256 $zip
        if ($want -ne $got) { throw "파일 지문(SHA-256)이 맞지 않습니다. 받은 파일이 깨졌을 수 있어 설치를 멈춥니다." }
        Say-Ok '파일 지문(SHA-256) 확인 완료'
        $x = Join-Path $tmp 'x'
        Expand-Archive -LiteralPath $zip -DestinationPath $x -Force
        if (-not (Test-Path $KitBin)) { New-Item -ItemType Directory -Force $KitBin | Out-Null }
        $exes = @(Get-ChildItem $x -Recurse -Filter 'supabase*.exe')
        if (-not $exes) { throw '압축 안에서 supabase.exe 를 찾지 못했습니다.' }
        foreach ($e in $exes) { Copy-Item $e.FullName $KitBin -Force }     # supabase.exe 와 보조 파일은 같은 폴더에 둔다
        Add-UserPath $KitBin
        return $ver
    } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Invoke-ChildPs([string]$Command) {
    # 새 창과 같은 조건(새 PATH)으로 확인하려고 별도 파워셸에서 실행한다
    Update-SessionPath
    $ErrorActionPreference = 'Continue'   # 오류 줄(stderr)로 버전을 찍는 도구가 있어서
    $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command $Command 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { "$($_.TargetObject)" } else { "$_" } } | Out-String
    return @{ Code = $LASTEXITCODE; Out = $o.Trim() }
}

# ── 한글 컴퓨터 이름 보정 ──
#  Vercel CLI 는 컴퓨터 이름을 통신 머리말에 그대로 넣어서, 이름에 한글이 있으면 로그인·토큰 갱신이
#  "Cannot convert argument to a ByteString" 오류로 죽는다 (69.10.0 에서 재현, 2026-12-28).
#  컴퓨터 이름은 그대로 두고 vercel 을 실행할 때만 영문 이름(HOYA-PC)을 보여 주는 실행 파일을 PATH 맨 앞에 둔다.
$VercelShimDir = Join-Path $env:LOCALAPPDATA 'HoyaKit\shim'
function Test-NonAsciiHost {
    $n = "$env:COMPUTERNAME"
    try { $n += [Net.Dns]::GetHostName() } catch {}
    try { $n += (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters' -ErrorAction Stop).Hostname } catch {}
    return ($n -match '[^\x00-\x7F]')
}
function Get-RealVercelDir {
    # 보정 파일이 아닌 진짜 vercel.cmd 가 있는 폴더
    foreach ($c in @(Get-Command vercel.cmd -All -CommandType Application -ErrorAction SilentlyContinue)) {
        $d = Split-Path $c.Source
        if ($d.TrimEnd('\') -ne $VercelShimDir) { return $d.TrimEnd('\') }
    }
    return $null
}
function Test-VercelShimNeeded {
    if (-not (Test-NonAsciiHost) -or -not (Get-RealVercelDir)) { return $false }
    $first = Get-Command vercel.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    return ((Split-Path $first.Source).TrimEnd('\') -ne $VercelShimDir)
}
function Install-VercelShim {
    $real = Get-RealVercelDir
    New-Item -ItemType Directory -Force $VercelShimDir | Out-Null
    # 사용자 폴더 이름이 한글이어도 깨지지 않게 %APPDATA% 로 적는다
    $cmdDir = $real; $shDir = "`$(cygpath -u '$real')"
    if ($real.StartsWith($env:APPDATA, [StringComparison]::OrdinalIgnoreCase)) {
        $rest = $real.Substring($env:APPDATA.Length)
        $cmdDir = "%APPDATA%$rest"; $shDir = "`$(cygpath -u `"`$APPDATA`")$($rest.Replace('\', '/'))"
    }
    $oem = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
    $utf8 = New-Object System.Text.UTF8Encoding $false
    # setlocal 을 쓰면 안 된다: npm 의 vercel.cmd 가 중간에 설정을 되돌려 보정이 풀린다
    foreach ($n in 'vercel', 'vc') {
        [IO.File]::WriteAllText((Join-Path $VercelShimDir "$n.cmd"), "@echo off`r`nset `"_CLUSTER_NETWORK_NAME_=HOYA-PC`"`r`n`"$cmdDir\$n.cmd`" %*`r`n", $oem)
        [IO.File]::WriteAllText((Join-Path $VercelShimDir $n), "#!/bin/sh`nexport _CLUSTER_NETWORK_NAME_=HOYA-PC`nexec `"$shDir/$n`" `"`$@`"`n", $utf8)   # Git Bash (Claude Code) 용
    }
    # 진짜 vercel 보다 먼저 찾게 사용자 PATH 맨 앞에 넣는다
    $u = @("$([Environment]::GetEnvironmentVariable('Path', 'User'))" -split ';' | Where-Object { $_ -and $_ -ne $VercelShimDir })
    [Environment]::SetEnvironmentVariable('Path', ((@($VercelShimDir) + $u) -join ';'), 'User')
    $env:Path = "$VercelShimDir;$env:Path"
    Say-Ok '컴퓨터 이름이 한글이라 Vercel 이 멈추는 문제를 보정했습니다. (컴퓨터 이름은 그대로)'
    Say-Info "되돌리기: $VercelShimDir 폴더를 지우면 됩니다."
    foreach ($p in ("$([Environment]::GetEnvironmentVariable('Path', 'Machine'))" -split ';')) {
        if ($p -and (Test-Path (Join-Path $p 'vercel.cmd') -ErrorAction SilentlyContinue)) { Say-Warn "vercel 이 시스템 폴더($p)에도 있어 새 창에서는 보정이 안 먹을 수 있습니다. 그러면 컴퓨터 이름을 영문으로 바꾸세요." }
    }
}

function Get-TailscaleIp {
    $ErrorActionPreference = 'Continue'
    $ts = Get-Command tailscale -ErrorAction SilentlyContinue
    if (-not $ts) {
        $p = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
        if (Test-Path $p) { $ts = $p } else { return $null }
    } else { $ts = $ts.Source }
    try {
        $ip = @(& $ts ip -4 2>$null)[0]   # Select-Object -First 1 은 종료 코드를 -1 로 만들 때가 있어 쓰지 않는다
        if ($LASTEXITCODE -eq 0 -and $ip -match '^100\.') { return $ip.Trim() }
    } catch {}
    return $null
}

# ═══════════════════════════════════════════════════════════════
#  단계 목록 — Key, Name, Desc, Admin, Optional(기본값), Check(이미 있음), Run
# ═══════════════════════════════════════════════════════════════
$Catalog = [ordered]@{}
function Add-Step([hashtable]$s) { $Catalog[$s.Key] = $s }

Add-Step @{ Key = 'git'; Name = 'Git'; Desc = "winget $($WingetIds.git) — 코드 기록 도구 (Claude Code 가 쓰는 Git Bash 포함)"
    Check = { (Test-Cmd 'git') -or (Test-WingetInstalled $WingetIds.git) }
    Run = { Install-Winget $WingetIds.git; if (-not (Test-Cmd 'git')) { throw 'Git 을 설치했지만 git 명령을 찾지 못했습니다.' }; 'OK' } }

Add-Step @{ Key = 'gitsetup'; Name = 'Git 기본 설정'; Desc = '처음 만드는 저장소의 기본 브랜치 이름이 비어 있으면 main 으로 (GitHub 기본값과 같게)'
    Check = { (-not (Test-Cmd 'git')) -or [bool](git config --global --get init.defaultBranch) }
    Run = {
        Update-SessionPath
        if (-not (Test-Cmd 'git')) { return 'SKIP' }
        git config --global init.defaultBranch main
        Say-Ok '기본 브랜치: main'; 'OK'
    } }

Add-Step @{ Key = 'node'; Name = 'Node.js LTS'; Desc = "winget $($WingetIds.node) — 웹 프로그램 실행 도구 (npm 포함)"
    Check = { (Test-Cmd 'node') -or (Test-WingetInstalled $WingetIds.node) }
    Run = { Install-Winget $WingetIds.node } }

Add-Step @{ Key = 'npmpath'; Name = 'npm 전역 폴더 경로'; Desc = 'npm -g 로 깐 명령(vercel 등)을 찾을 수 있게 그 폴더를 만들고 사용자 PATH 에 넣음'
    Check = {
        $ErrorActionPreference = 'Continue'   # 5.1: 프로그램이 경고만 찍어도 멈추지 않게
        Update-SessionPath
        if (-not (Test-Cmd 'npm')) { return $true }
        $pre = (& npm.cmd config get prefix 2>$null | Out-String).Trim()
        $u = [Environment]::GetEnvironmentVariable('Path', 'User')
        return ($pre -and (Test-Path $pre) -and ((@($u -split ';') + @(([Environment]::GetEnvironmentVariable('Path', 'Machine')) -split ';')) -contains $pre))
    }
    Run = {
        $ErrorActionPreference = 'Continue'   # 5.1: 프로그램이 경고만 찍어도 멈추지 않게
        Update-SessionPath
        if (-not (Test-Cmd 'npm')) { return 'SKIP' }
        $pre = (& npm.cmd config get prefix 2>$null | Out-String).Trim()
        if (-not $pre) { $pre = Join-Path $env:APPDATA 'npm'; & npm.cmd config set prefix $pre | Out-Null }
        if (-not (Test-Path $pre)) { New-Item -ItemType Directory -Force $pre | Out-Null }
        Add-UserPath $pre
        Say-Ok "npm 전역 폴더: $pre (사용자 PATH 에 있음)"; 'OK'
    } }

Add-Step @{ Key = 'gh'; Name = 'GitHub CLI'; Desc = "winget $($WingetIds.gh) — 명령어로 GitHub 저장소 다루기"
    Check = { (Test-Cmd 'gh') -or (Test-WingetInstalled $WingetIds.gh) }
    Run = { Install-Winget $WingetIds.gh } }

Add-Step @{ Key = 'vscode'; Name = 'VS Code + 확장·기본 설정'; Desc = "winget $($WingetIds.vscode) + 확장 $($VsCodeExtensions -join ', ') + 설정 파일이 없을 때만 기본 설정(터미널 PowerShell·한국어)"
    Check = { $false }    # 확장·설정까지 확인해야 해서 Run 안에서 나눠 확인
    Run = {
        $r = 'OK'
        if ((Test-Cmd 'code') -or (Test-WingetInstalled $WingetIds.vscode)) { Say-Skip 'VS Code 는 이미 있습니다.'; $r = 'ALREADY' }
        else { $r = Install-Winget $WingetIds.vscode }
        Update-SessionPath
        $code = Get-Command code -ErrorAction SilentlyContinue
        if (-not $code) {
            $c = Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code\bin\code.cmd'
            if (Test-Path $c) { $code = $c } else { $code = $null }
        } else { $code = $code.Source }
        $enc = New-Object System.Text.UTF8Encoding $false
        # 기본 설정 — 파일이 없을 때만 만든다 (있으면 손대지 않음)
        $userDir = Join-Path $env:APPDATA 'Code\User'; $settings = Join-Path $userDir 'settings.json'
        if (-not (Test-Path $settings)) {
            New-Item -ItemType Directory -Force $userDir | Out-Null
            [IO.File]::WriteAllText($settings, "{`r`n  `"terminal.integrated.enablePersistentSessions`": false,`r`n  `"terminal.integrated.defaultProfile.windows`": `"PowerShell`",`r`n  `"workbench.iconTheme`": `"material-icon-theme`"`r`n}`r`n", $enc)
            Say-Ok '기본 설정: 터미널 PowerShell, 터미널 이어쓰기 끔, 아이콘 테마'; if ($r -eq 'ALREADY') { $r = 'OK' }
        } else { Say-Skip 'VS Code 설정 파일이 이미 있어 그대로 둡니다.' }
        $argv = Join-Path $env:USERPROFILE '.vscode\argv.json'
        if (-not (Test-Path $argv)) {
            New-Item -ItemType Directory -Force (Split-Path $argv) | Out-Null
            [IO.File]::WriteAllText($argv, "{`r`n  `"locale`": `"ko`"`r`n}`r`n", $enc)
            Say-Ok '화면 언어: 한국어'; if ($r -eq 'ALREADY') { $r = 'OK' }
        }
        if (-not $code) { Say-Warn 'code 명령을 찾지 못해 확장은 건너뜁니다. VS Code 를 한 번 연 뒤 다시 실행하세요.'; return $r }
        $ErrorActionPreference = 'Continue'   # 5.1: 프로그램이 경고만 찍어도 멈추지 않게
        $ext = (& $code --list-extensions 2>$null) -join "`n"
        foreach ($e in $VsCodeExtensions) {
            if ($ext -match ('(?im)^' + [regex]::Escape($e) + '$')) { Say-Skip "확장 이미 있음: $e"; continue }
            & $code --install-extension $e --force 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { Say-Ok "확장 설치: $e"; if ($r -eq 'ALREADY') { $r = 'OK' } } else { Say-Warn "확장 설치 실패: $e (나중에 VS Code 확장 탭에서 직접 설치)" }
        }
        $r
    } }

Add-Step @{ Key = 'python'; Name = 'Python 3.12'; Optional = $true; Default = $true; Desc = "winget $($WingetIds.python)"
    Check = { Test-WingetInstalled $WingetIds.python }
    Run = { Install-Winget $WingetIds.python } }

Add-Step @{ Key = 'vercel'; Name = 'Vercel CLI'; Optional = $true; Default = $true; Desc = 'npm i -g vercel — 웹사이트 배포 도구 (Node.js 필요)'
    Check = { (Test-Cmd 'vercel') -and -not (Test-VercelShimNeeded) -and (Test-QuietExit 'vercel.cmd' @('--version')) }
    Run = {
        Update-SessionPath
        if (-not (Test-Cmd 'npm')) { throw 'npm 이 없습니다. Node.js 를 먼저 설치하세요.' }
        if (-not (Test-QuietExit 'vercel.cmd' @('--version'))) {
            & npm.cmd install -g vercel | Out-Host
            if ($LASTEXITCODE -ne 0) { throw "npm 설치가 오류로 끝났습니다 (코드 $LASTEXITCODE)" }
            Update-SessionPath
        }
        if (Test-VercelShimNeeded) { Install-VercelShim }
        $v = Invoke-ChildPs 'vercel.cmd --version'
        if ($v.Code -ne 0) { throw "설치 후 vercel --version 이 실행되지 않습니다. 새 창에서 다시 확인하세요. $($v.Out)" }
        'OK'
    } }

Add-Step @{ Key = 'supabase'; Name = 'Supabase CLI'; Optional = $true; Default = $true; Desc = "GitHub $SupabaseRepo 공식 배포 zip + 지문(SHA-256) 확인 → $KitBin"
    Check = { Test-Cmd 'supabase' }
    Run = { $v = Install-SupabaseCli; Say-Ok "Supabase CLI $v → $KitBin"; 'OK' } }

Add-Step @{ Key = 'claude'; Name = 'Claude Code'; Desc = "공식 설치 명령: $ClaudeInstallCmd"
    Check = { Test-Cmd 'claude' }
    Run = {
        $exe = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
        if (Test-Path $exe) {
            # 설치는 돼 있는데 PATH 에서 빠진 경우: 다시 설치하지 않고 경로만 넣는다
            Add-UserPath (Split-Path $exe)
            $v0 = Invoke-ChildPs 'claude --version'
            if ($v0.Code -eq 0) { Say-Ok "PATH 를 고쳤습니다. claude --version → $($v0.Out)"; return 'OK' }
        }
        $r = Invoke-ChildPs $ClaudeInstallCmd
        Write-Log $r.Out
        Add-UserPath (Join-Path $env:USERPROFILE '.local\bin')
        $v = Invoke-ChildPs 'claude --version'
        if ($v.Code -ne 0) {
            Say-Warn '공식 설치 뒤 claude 가 실행되지 않습니다. npm 으로 대신 설치합니다.'
            Install-NpmGlobal $ClaudeNpmPkg
            $v = Invoke-ChildPs 'claude --version'
        }
        if ($v.Code -ne 0) { throw "설치 후 claude --version 이 실행되지 않습니다. 새 창에서 다시 확인하세요. $($v.Out)" }
        Say-Ok "claude --version → $($v.Out)"; 'OK'
    } }

function Test-CodexIncomplete {
    # winget 판은 실행 파일만 들어 있어 켤 때 "no complete local package" 오류가 난다 (2026-12 확인)
    foreach ($r in @((Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'), (Join-Path $env:ProgramFiles 'WinGet\Packages'))) {
        foreach ($d in @(Get-ChildItem -Path (Join-Path $r 'OpenAI.Codex_*') -Directory -ErrorAction SilentlyContinue)) {
            if (-not (Test-Path (Join-Path $d.FullName 'codex-package.json'))) { return $true }
        }
    }
    return $false
}
Add-Step @{ Key = 'codex'; Name = 'Codex'; Optional = $true; Default = (Test-CodexIncomplete)   # 고칠 게 있으면 기본값 예
    Desc = "OpenAI 공식 설치 명령 (chatgpt.com/codex/install.ps1) — 예전 winget 판이 있으면 바꿈. 확인 없이 실행하는 설정은 하지 않음"
    Check = { (Test-Cmd 'codex') -and -not (Test-CodexIncomplete) }
    Run = {
        $bin = Join-Path $env:LOCALAPPDATA 'Programs\OpenAI\Codex\bin'
        Say-Info '내려받는 중입니다. 파일이 커서 몇 분 걸릴 수 있어요.'
        $r = Invoke-ChildPs $CodexInstallCmd
        Write-Log $r.Out
        if (Test-Path (Join-Path $bin 'codex.exe')) { Add-UserPath $bin }
        else {
            Say-Warn '공식 설치가 되지 않아 npm 으로 대신 설치합니다.'
            Install-NpmGlobal $CodexNpmPkg
        }
        # 새 판이 깔린 뒤에만 예전 winget 판을 지운다 (로그인 정보 ~\.codex 는 그대로)
        if (Test-CodexIncomplete) {
            Say-Info '켜지지 않는 예전 winget 판을 지웁니다. 로그인 정보는 그대로 남습니다.'
            & winget uninstall --id $CodexWingetId --exact --silent --accept-source-agreements --disable-interactivity | Out-Host
            Update-SessionPath
            if (Test-CodexIncomplete) { throw "예전 winget 판을 지우지 못했습니다. 열려 있는 Codex 를 모두 닫고 다시 실행하세요. (직접: winget uninstall --id $CodexWingetId)" }
        }
        $v = Invoke-ChildPs 'codex --version'
        if ($v.Code -ne 0) { throw "설치 후 codex --version 이 실행되지 않습니다. 새 창에서 다시 확인하세요. $($v.Out)" }
        Say-Ok "codex --version → $($v.Out)"
        Say-Info 'Herdr·VS Code 를 열어 뒀다면 완전히 껐다가 다시 열어야 새 Codex 를 찾습니다.'
        'OK'
    } }

Add-Step @{ Key = 'bypass'; Name = 'Claude·Codex 전역 bypass (묻지 않고 실행)'; Optional = $true; Default = $false
    Desc = 'Claude: ~\.claude\settings.json 에 bypassPermissions, Codex: ~\.codex\config.toml 에 approval_policy=never · sandbox_mode=danger-full-access (주의: 확인 없이 파일 수정·명령 실행. 원래 파일은 백업)'
    Check = { ((Test-ClaudeBypassOn) -or -not (Test-Cmd 'claude')) -and ((Test-CodexBypassOn) -or -not (Test-Cmd 'codex')) }
    Run = {
        Update-SessionPath
        $did = $false
        if ((Test-Cmd 'claude') -and -not (Test-ClaudeBypassOn)) { Set-ClaudeBypassFile; $did = $true }
        if ((Test-Cmd 'codex') -and -not (Test-CodexBypassOn)) { Set-CodexBypassFile; $did = $true }
        if (-not $did) { return 'ALREADY' }
        Say-Info '이미 열려 있던 Claude·Codex 창은 닫고 새로 열어야 적용됩니다.'
        'OK'
    } }

Add-Step @{ Key = 'sbrule'; Name = 'Supabase 이름·지역 규칙'; Optional = $true; Default = $true
    Desc = '~\.claude\CLAUDE.md 끝에 추가: 새 프로젝트는 서울, 표·저장 폴더 이름 앞에 프로젝트 이름 (예: crm_customers)'
    Check = { $f = Join-Path $env:USERPROFILE '.claude\CLAUDE.md'; (Test-Path $f) -and [IO.File]::ReadAllText($f).Contains($SupabaseRuleTitle) }
    Run = {
        $f = Join-Path $env:USERPROFILE '.claude\CLAUDE.md'
        $old = ''
        if (Test-Path $f) { $old = [IO.File]::ReadAllText($f) } else { New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null }
        $block = (@($SupabaseRuleTitle) + $SupabaseRules + '') -join "`r`n"
        if ($old) { $block = $(if ($old.EndsWith("`n")) { "`r`n" } else { "`r`n`r`n" }) + $block }
        [IO.File]::AppendAllText($f, $block, (New-Object System.Text.UTF8Encoding $false))
        Say-Ok "추가: $f"
        Say-Info "되돌리기: 그 파일에서 '$SupabaseRuleTitle' 부분을 지우면 됩니다."
        'OK'
    } }

Add-Step @{ Key = 'shortcuts'; Name = 'cc·cx 바로가기 (묻지 않고 실행)'; Optional = $true; Default = $false
    Desc = "cc = claude --dangerously-skip-permissions, cx = codex --dangerously-bypass-approvals-and-sandbox → $KitBin (주의: 파일 수정·명령 실행을 확인 없이 함. 지우면 원래대로)"
    Check = { ((Test-Cmd 'cc') -or -not (Test-Cmd 'claude')) -and ((Test-Cmd 'cx') -or -not (Test-Cmd 'codex')) }
    Run = {
        Update-SessionPath
        $made = @()
        if (-not (New-Item -ItemType Directory -Force $KitBin)) { throw "$KitBin 폴더를 만들지 못했습니다." }
        $ascii = New-Object System.Text.ASCIIEncoding
        if ((Test-Cmd 'claude') -and -not (Test-Cmd 'cc')) {
            [IO.File]::WriteAllText((Join-Path $KitBin 'cc.cmd'), "@echo off`r`nclaude --dangerously-skip-permissions %*`r`n", $ascii); $made += 'cc'
        }
        if ((Test-Cmd 'codex') -and -not (Test-Cmd 'cx')) {
            [IO.File]::WriteAllText((Join-Path $KitBin 'cx.cmd'), "@echo off`r`ncodex --dangerously-bypass-approvals-and-sandbox %*`r`n", $ascii); $made += 'cx'
        }
        Add-UserPath $KitBin
        if (-not $made) { return 'ALREADY' }
        Say-Ok "만들었습니다: $($made -join ', ') ($KitBin)"
        Say-Info '되돌리기: 그 폴더의 cc.cmd · cx.cmd 를 지우면 됩니다. 새 창(VS Code 터미널 포함)부터 됩니다.'
        'OK'
    } }

Add-Step @{ Key = 'herdr'; Name = 'Herdr'; Desc = "공식 설치 명령: $HerdrInstallCmd (관리자 필요 없음)"
    Check = { (Test-Path (Join-Path $env:LOCALAPPDATA 'Programs\herdr-app\herdr-app.exe')) -and (Test-Cmd 'hc') }   # 앱과 본체(hc)가 둘 다 있어야 끝난 것
    Run = {
        $app = Join-Path $env:LOCALAPPDATA 'Programs\herdr-app\herdr-app.exe'
        if (-not (Test-Path $app)) {
            $r = Invoke-ChildPs $HerdrInstallCmd
            Write-Log $r.Out
            if (-not (Test-Path $app)) { throw "herdr-app.exe 가 생기지 않았습니다. $($r.Out)" }
        }
        Update-SessionPath
        if (-not (Get-HcPath)) {
            Say-Info 'Herdr 본체(hc)가 빠져 있어 따로 설치합니다.'
            $r = Invoke-ChildPs $HerdrCoreCmd
            Write-Log $r.Out
            Update-SessionPath
            if (-not (Get-HcPath)) { throw "Herdr 앱은 있지만 본체(hc)가 설치되지 않았습니다. 인터넷 연결을 확인하고 다시 실행하세요. $($r.Out)" }
        }
        if (-not (Test-Cmd 'hc')) { Add-UserPath (Split-Path (Get-HcPath)) }
        $lnk = Join-Path ([Environment]::GetFolderPath('Programs')) 'Herdr.lnk'
        if (Test-Path $lnk) { Say-Ok '시작 메뉴에 Herdr 가 있습니다.' } else { Say-Warn '시작 메뉴 바로가기를 찾지 못했습니다. 실행은 herdr-app 으로 할 수 있어요.' }
        $h = Invoke-ChildPs 'hc --help'
        if ($h.Code -eq 0) { Say-Ok 'hc --help 실행 확인' } else { Say-Warn 'hc --help 가 아직 실행되지 않습니다. 창을 새로 연 뒤 다시 확인하세요.' }
        'OK'
    } }

Add-Step @{ Key = 'sleep'; Name = '절전 끄기 (전원 연결 시)'; Ask = '작업 PC 가 잠들면 에이전트가 멈춥니다. 전원 연결 상태의 절전을 끌까요? (화면 끄기는 그대로)'; Default = $true
    Desc = 'powercfg /change standby-timeout-ac 0'
    Check = { $false }
    Run = { & powercfg.exe /change standby-timeout-ac 0; if ($LASTEXITCODE -ne 0) { throw "powercfg 오류 (코드 $LASTEXITCODE)" }; 'OK' } }

Add-Step @{ Key = 'sshd'; Name = 'OpenSSH 서버'; Admin = $true; Ask = '다른 기기가 이 PC 에 SSH 로 접속할 수 있게 OpenSSH 서버를 설치하고 자동 시작으로 둘까요?'; Default = $true
    Desc = 'Add-WindowsCapability OpenSSH.Server → Start-Service sshd → 자동 시작'
    Check = { $s = Get-Service sshd -ErrorAction SilentlyContinue; [bool]($s -and $s.Status -eq 'Running' -and $s.StartType -eq 'Automatic') }
    Run = {
        $body = @'
$cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' | Select-Object -First 1
if ($cap.State -ne 'Installed') { Add-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' | Out-Null }
Start-Service sshd
Set-Service sshd -StartupType Automatic
[IO.File]::AppendAllText($__o, 'STATUS|' + (Get-Service sshd).Status + "`r`n")
'@
        $o = Invoke-Elevated $body
        Write-Log $o
        if ($o -match 'ERROR\|(.+)') { throw $Matches[1].Trim() }
        $s = Get-Service sshd -ErrorAction SilentlyContinue
        if (-not $s -or $s.Status -ne 'Running') { throw 'sshd 가 Running 상태가 아닙니다.' }
        Say-Ok 'Get-Service sshd → Running'; 'OK'
    } }

Add-Step @{ Key = 'password'; Name = '윈도우 계정 비밀번호 확인'; Desc = '비밀번호 없는 계정은 SSH 접속이 막힘 → 안내만 (비밀번호는 받지 않음)'
    Check = { $false }
    Run = {
        Say-Info '비밀번호가 없는 윈도우 계정은 SSH 로 접속할 수 없습니다.'
        Say-Info '(PIN 이나 얼굴 인식만 쓰고 있어도, 마이크로소프트 계정이면 그 계정 비밀번호를 씁니다.)'
        if (Ask-YesNo '이 계정에 로그인 비밀번호가 있나요?' $true) { return 'OK' }
        Say-Warn '설정 → 계정 → 로그인 옵션 → 비밀번호 → 추가 에서 비밀번호를 만들어 주세요.'
        Say-Info '이 설치기는 비밀번호를 받거나 저장하지 않습니다.'
        'GUIDE'
    } }

Add-Step @{ Key = 'tailscale'; Name = 'Tailscale'; Desc = "winget $($WingetIds.tailscale) — 집·회사·휴대폰을 하나의 사설망으로 연결"
    Check = { (Test-Cmd 'tailscale') -or (Test-Path (Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe')) }
    Run = { Install-Winget $WingetIds.tailscale } }

Add-Step @{ Key = 'tslogin'; Name = 'Tailscale 로그인 + 100.x 주소'; Desc = 'tailscale login (로그인 화면을 브라우저로 열어 줌) → tailscale ip -4'
    Check = { $false }
    Run = {
        $ip = Get-TailscaleIp
        if (-not $ip) {
            $ts = Get-Command tailscale -ErrorAction SilentlyContinue
            $tsExe = if ($ts) { $ts.Source } else { Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe' }
            if (Test-Path $tsExe) {
                Say-Info '로그인 화면을 브라우저로 엽니다. 모든 기기(작업 PC·조종 PC·휴대폰)에서 같은 계정으로 로그인하세요.'
                Invoke-OpenFirstUrl { & $tsExe login --timeout 10m }
                $ip = Get-TailscaleIp
            }
        }
        if (-not $ip) {
            Say-Info '화면 오른쪽 아래 트레이(^)의 Tailscale 아이콘 → Log in 을 눌러 로그인하세요.'
            Say-Info '모든 기기(작업 PC·조종 PC·휴대폰)에서 같은 계정으로 로그인해야 합니다.'
            Wait-Enter '로그인을 마쳤으면 Enter (건너뛰려면 그냥 Enter)'
            $ip = Get-TailscaleIp
        }
        if ($ip) { $script:Answers.TailscaleIp = $ip; Say-Ok "이 PC 의 Tailscale 주소: $ip  ← 메모해 두세요"; return 'OK' }
        Say-Warn '아직 주소를 못 받았습니다. 로그인한 뒤 새 창에서 tailscale ip -4 로 확인하세요.'
        'GUIDE'
    } }

function Test-DevFirewallRule {
    # 같은 이름의 규칙이 있고, 전부 TCP 개발 포트로 좁혀져 있어야 참 (예전 판의 '모든 포트' 규칙이면 거짓)
    $rules = @(Get-NetFirewallRule -DisplayName $FirewallRuleName -ErrorAction SilentlyContinue)
    if (-not $rules) { return $false }
    foreach ($r in $rules) {
        $pf = $r | Get-NetFirewallPortFilter
        if ($pf.Protocol -ne 'TCP' -or (@($pf.LocalPort) -join ',') -ne ($DevPorts -join ',')) { return $false }
    }
    return $true
}
Add-Step @{ Key = 'firewall'; Name = 'Tailscale 기기에만 개발 서버 열기'; Admin = $true; Optional = $true; Default = $true
    Desc = "방화벽 규칙 '$FirewallRuleName' (들어오는 연결, $TailscaleRange 에서 개발 서버 포트만 허용: $($DevPorts -join ', '))"
    Check = { Test-DevFirewallRule }
    Run = {
        # 예전 판은 모든 포트를 열었다 → 새 규칙을 먼저 만들고, 성공하면 예전 규칙을 지운다
        $body = @(
            "`$old = @(Get-NetFirewallRule -DisplayName '$FirewallRuleName' -ErrorAction SilentlyContinue)"
            "New-NetFirewallRule -DisplayName '$FirewallRuleName' -Direction Inbound -Protocol TCP -LocalPort @('$($DevPorts -join "','")') -RemoteAddress '$TailscaleRange' -Action Allow | Out-Null"
            "if (`$old) { `$old | Remove-NetFirewallRule }"
        ) -join "`r`n"
        $o = Invoke-Elevated $body
        Write-Log $o
        if ($o -match 'ERROR\|(.+)') { throw $Matches[1].Trim() }
        if (-not (Test-DevFirewallRule)) { throw '규칙이 만들어지지 않았습니다.' }
        'OK'
    } }

Add-Step @{ Key = 'loginlink'; Name = '바탕화면 [호야 설치기 로그인]'; Optional = $true; Default = $true
    Desc = '더블클릭하면 최신 설치기를 받아 로그인 → 작동 확인 → 프로그램 열기만 함 (-Login). 로그인마다 따로 물어봄'
    Check = { Test-Path (Join-Path ([Environment]::GetFolderPath('Desktop')) '호야 설치기 로그인.lnk') }
    Run = {
        $desk = [Environment]::GetFolderPath('Desktop')
        $sh = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $desk '호야 설치기 로그인.lnk'))
        $sh.TargetPath = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $sh.Arguments = '-NoProfile -ExecutionPolicy Bypass -c "irm ' + $LatestPs1Url + ' -OutFile ([IO.Path]::GetTempPath()+''hoyakit.ps1''); & ([IO.Path]::GetTempPath()+''hoyakit.ps1'') -Login"'
        $sh.WorkingDirectory = $env:USERPROFILE
        $sh.Description = '호야 설치기 — 계정 로그인·작동 확인'
        $sh.Save()
        Say-Ok '바탕화면에 [호야 설치기 로그인] 을 만들었습니다.'; 'OK'
    } }

Add-Step @{ Key = 'keyhelper'; Name = '키 등록 도우미 만들기'; Desc = "$KeyHelperPath + 바탕화면 바로가기 [SSH 키 등록]"
    Check = { $false }
    Run = {
        if (-not (Test-Path $KitHome)) { New-Item -ItemType Directory -Force $KitHome | Out-Null }
        [IO.File]::WriteAllText($KeyHelperPath, $KeyHelperScript, (New-Object System.Text.UTF8Encoding $true))
        $desk = [Environment]::GetFolderPath('Desktop')
        $sh = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $desk 'SSH 키 등록.lnk'))
        $sh.TargetPath = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $sh.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $KeyHelperPath + '"'
        $sh.WorkingDirectory = $env:USERPROFILE
        $sh.Description = '호야 설치기 — 다른 기기의 SSH 공개 키 등록 (관리자)'
        $sh.Save()
        Say-Ok '바탕화면에 [SSH 키 등록] 바로가기를 만들었습니다.'
        'OK'
    } }

Add-Step @{ Key = 'sshclient'; Name = 'OpenSSH 클라이언트'; Admin = $true; Desc = 'ssh · ssh-keygen 이 없을 때만 Add-WindowsCapability OpenSSH.Client'
    Check = { (Test-Cmd 'ssh.exe') -and (Test-Cmd 'ssh-keygen.exe') }
    Run = {
        $o = Invoke-Elevated "Add-WindowsCapability -Online -Name 'OpenSSH.Client~~~~0.0.1.0' | Out-Null"
        Write-Log $o
        if ($o -match 'ERROR\|(.+)') { throw $Matches[1].Trim() }
        Update-SessionPath
        if (-not (Test-Cmd 'ssh.exe')) { Add-UserPath (Join-Path $env:WINDIR 'System32\OpenSSH') }
        if (-not ((Test-Cmd 'ssh.exe') -and (Test-Cmd 'ssh-keygen.exe'))) { throw 'ssh 를 찾지 못했습니다. 설정 → 앱 → 선택적 기능 → OpenSSH 클라이언트 를 추가하세요.' }
        'OK'
    } }

Add-Step @{ Key = 'sshkey'; Name = 'SSH 키 만들기'; Desc = '~\.ssh\id_ed25519 가 없을 때만 ssh-keygen (비밀문구 없음 → Herdr 자동 접속용)'
    Check = { (Test-Path (Join-Path $env:USERPROFILE '.ssh\id_ed25519')) -and (Test-Path (Join-Path $env:USERPROFILE '.ssh\id_ed25519.pub')) }
    Run = {
        if (-not (Test-Cmd 'ssh-keygen')) { throw 'ssh-keygen 이 없습니다. 설정 → 앱 → 선택적 기능 → OpenSSH 클라이언트 를 추가하세요.' }
        $dir = Join-Path $env:USERPROFILE '.ssh'
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
        $key = Join-Path $dir 'id_ed25519'
        if (Test-Path $key) {
            # 개인 키는 그대로 두고 빠진 공개 키만 다시 만든다
            $pubText = (& ssh-keygen.exe -y -f $key | Out-String).Trim()
            if (-not $pubText) { throw '개인 키에서 공개 키를 만들지 못했습니다 (비밀문구가 걸린 키일 수 있어요).' }
            [IO.File]::WriteAllText("$key.pub", $pubText + "`n", (New-Object System.Text.ASCIIEncoding))
            Say-Ok '빠진 공개 키를 다시 만들었습니다.'; return 'OK'
        }
        # 빈 비밀문구: 파워셸 5.1 은 빈 인자를 버려서 '""' 로, 7.3 이상은 '' 로 넘겨야 한다
        $empty = if ($PSVersionTable.PSVersion -ge [version]'7.3') { '' } else { '""' }
        & ssh-keygen.exe -t ed25519 -N $empty -f $key -C "$env:USERNAME@$env:COMPUTERNAME" -q
        if (-not (Test-Path "$key.pub")) { throw 'SSH 키가 만들어지지 않았습니다.' }
        'OK'
    } }

Add-Step @{ Key = 'pubkey'; Name = '공개 키 보여주기 + 복사'; Desc = 'id_ed25519.pub 내용을 화면에 보여 주고 클립보드에 복사'
    Check = { $false }
    Run = {
        $pub = Join-Path $env:USERPROFILE '.ssh\id_ed25519.pub'
        if (-not (Test-Path $pub)) { throw '공개 키 파일이 없습니다.' }
        $k = (Get-Content -LiteralPath $pub -Raw).Trim()
        $script:Answers.PubKey = $k
        Say ''; Say "    $k" 'Cyan'; Say ''
        try { Set-Clipboard -Value $k; Say-Ok '클립보드에 복사했습니다. 작업 PC 의 [SSH 키 등록] 에 붙여 넣어도 됩니다.' } catch { Say-Warn '클립보드 복사는 실패했습니다. 위 줄을 직접 복사하세요.' }
        'OK'
    } }

Add-Step @{ Key = 'remotekey'; Name = '작업 PC 에 키 자동 등록'; Optional = $true; Default = $true
    Desc = '작업 PC 주소(사용자@100.x.x.x) 입력 → 비밀번호 로그인 한 번으로 두 곳에 등록'
    Check = { $false }
    Run = {
        $addr = Read-WorkAddress
        if (-not $addr) { return 'SKIP' }
        $k = $script:Answers.PubKey
        if (-not $k) { $k = (Get-Content (Join-Path $env:USERPROFILE '.ssh\id_ed25519.pub') -Raw).Trim() }
        $os = ''
        if ($DryRun) { $os = 'w' } else { $os = (Read-Host '    작업 PC 는 윈도우인가요, 맥인가요? (w = 윈도우 / m = 맥, 기본 w)').Trim() }
        if ($k -notmatch '^ssh-[\w-]+ [A-Za-z0-9+/=]+( [^\x27"]*)?$') { throw "공개 키 모양이 이상합니다: $k" }
        $ErrorActionPreference = 'Continue'   # 5.1: 프로그램이 경고만 찍어도 멈추지 않게
        Show-PasswordTips
        if ($os -match '^(m|M|맥)') {
            Say-Info "$addr 에 접속합니다. 작업 Mac 의 로그인 비밀번호를 입력하세요."
            # 큰따옴표 없이 보낸다 (5.1 은 큰따옴표가 든 인자를 깨뜨려 넘긴다)
            $mac = "mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && (grep -qxF '$k' ~/.ssh/authorized_keys && echo HOYA:SKIP || (echo '$k' >> ~/.ssh/authorized_keys && echo HOYA:ADD))"
            $o = & ssh.exe -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 $addr $mac 2>&1 | ForEach-Object { "$_" } | Out-String
        } else {
            # 윈도우 명령 한 줄은 8191자까지라 들여쓰기를 빼고 보낸다
            $remote = ($RegisterCore -replace '(?m)^[ \t]+', '') + "`r`n" + "Write-Output ('HOYA:' + (Add-HoyaKey '" + ($k -replace "'", "''") + "'))"
            $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($remote))
            if ($enc.Length -gt 8000) { throw '공개 키가 너무 길어 자동 등록을 못 합니다. 작업 PC 의 [SSH 키 등록] 으로 직접 등록하세요.' }
            Say-Info "$addr 에 접속합니다. 작업 PC 의 윈도우 비밀번호를 입력하세요."
            $o = & ssh.exe -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 $addr "powershell -NoProfile -NonInteractive -EncodedCommand $enc" 2>&1 | ForEach-Object { "$_" } | Out-String
        }
        Write-Log $o
        if ($o -notmatch 'HOYA:([^\r\n]+)') { throw "등록 결과를 받지 못했습니다. 주소·비밀번호·작업 PC 의 sshd 를 확인하세요. $($o.Trim())" }
        $res = $Matches[1].Trim()
        if ($res -eq 'BADKEY') { throw '작업 PC 가 공개 키 모양을 알아보지 못했습니다.' }
        foreach ($p in ($res -split ';')) {
            $f = $p -split '\|'
            $where = if ($f.Count -gt 1) { $f[1] } else { '~/.ssh/authorized_keys' }
            switch ($f[0]) { 'RESULT' {} 'ADD' { Say-Ok "등록: $where" } 'SKIP' { Say-Skip "이미 있음: $where" } 'ACL' { Say-Ok "권한 정리: $($f[1])" } default { Say-Warn ($f -join ' ') } }
        }
        if ($res -like 'RESULT|FAIL*') { throw '작업 PC 에 키를 등록하지 못했습니다. 작업 PC 의 [SSH 키 등록] 바로가기로 직접 등록하세요.' }
        'OK'
    } }

Add-Step @{ Key = 'sshtest'; Name = '비밀번호 없이 접속 테스트'; Desc = 'ssh -o BatchMode=yes 사용자@주소 "echo ok"'
    Check = { $false }
    Run = {
        $addr = Read-WorkAddress
        if (-not $addr) { return 'SKIP' }
        $ErrorActionPreference = 'Continue'
        $o = & ssh.exe -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 $addr 'echo ok' 2>&1 | ForEach-Object { "$_" } | Out-String
        Write-Log $o
        if ($o -match '(?m)^ok\s*$') { Say-Ok '비밀번호 없이 접속됩니다.'; return 'OK' }
        throw "비밀번호 없이 접속되지 않습니다: $($o.Trim())"
    } }

function Get-HcPath {
    $c = Get-Command hc -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $p = Join-Path $env:LOCALAPPDATA 'Programs\herdr-core\hc.exe'
    if (Test-Path $p) { return $p }
    return $null
}
function Invoke-Hc([string[]]$HcArgs) {
    $ErrorActionPreference = 'Continue'
    $hc = Get-HcPath
    if (-not $hc) { return @{ Code = -1; Out = 'hc 를 찾지 못했습니다' } }
    $o = $null | & $hc @HcArgs 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { "$($_.TargetObject)" } else { "$_" } } | Out-String
    return @{ Code = $LASTEXITCODE; Out = $o.Trim() }
}

function Get-AsidePath {
    foreach ($d in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:LOCALAPPDATA)) {
        if (-not $d) { continue }
        $p = Join-Path $d 'Aside\Application\Aside.exe'
        if (Test-Path $p) { return $p }
    }
}
function Get-AsideUrl([string]$Html, [string]$Arch) {
    # 공식 화면에 적힌 공식 배포 주소만 받아들인다
    $m = [regex]::Match($Html, "https://releases\.aside\.com/dev-updater/windows/[\d.]+/AsideInstaller-[\d.]+-win-$Arch\.exe")
    if ($m.Success) { return $m.Value }
}
Add-Step @{ Key = 'aside'; Name = 'Aside 브라우저'; Optional = $true; Default = $true
    Desc = 'AI 가 든 브라우저. aside.com 공식 설치 파일을 받아 서명을 확인하고 설치 (관리자 확인 창이 뜨면 [예])'
    Check = { [bool](Get-AsidePath) }
    Run = {
        if ([Environment]::OSVersion.Version.Build -lt $AsideMinBuild) { Say-Warn 'Aside 는 윈도우 10 22H2 이상에서만 됩니다. 윈도우 업데이트 뒤 다시 실행하세요.'; return 'SKIP' }
        $arch = if ("$env:PROCESSOR_ARCHITECTURE $env:PROCESSOR_ARCHITEW6432" -match 'ARM64') { 'arm64' } else { 'x64' }
        $url = $null
        try { $url = Get-AsideUrl (Invoke-WebRequest -Uri $AsidePage -UseBasicParsing).Content $arch } catch { Write-Log "Aside 화면 읽기 실패: $($_.Exception.Message)" }
        if (-not $url) {
            Say-Warn '설치 파일 주소를 찾지 못했습니다. 브라우저에 공식 화면을 열 테니 직접 받아 설치하세요.'
            Say-Info $AsidePage
            try { Start-Process $AsidePage } catch {}
            return 'GUIDE'
        }
        $dir = Join-Path ([IO.Path]::GetTempPath()) ('hoyakit-aside-' + [Guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Force $dir)
        try {
            $exe = Join-Path $dir 'AsideInstaller.exe'
            Say-Info "내려받는 중: $url"
            Invoke-Download $url $exe
            $sig = Get-AuthenticodeSignature -LiteralPath $exe
            if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch "(^|, )O=$AsideSigner(,|$)") { throw "Aside 설치 파일의 서명이 맞지 않아 실행하지 않았습니다. ($($sig.Status))" }
            Say-Ok '설치 파일 서명 확인'
            Say-Info '설치 창이 따로 뜹니다. 관리자 확인 창은 [예] 를 누르세요. 몇 분 걸릴 수 있어요.'
            $p = Start-Process -FilePath $exe -PassThru
            $until = (Get-Date).AddMinutes(10); $ended = $null
            while (-not (Get-AsidePath) -and (Get-Date) -lt $until) {
                if ($p.HasExited) {
                    # 설치 파일이 일을 다른 프로그램에 넘기고 먼저 끝날 수 있어 1분 더 기다린다
                    if (-not $ended) { $ended = Get-Date } elseif (((Get-Date) - $ended).TotalSeconds -gt 60) { break }
                }
                Start-Sleep -Seconds 2
            }
            if (-not (Get-AsidePath)) { throw 'Aside 가 설치되지 않았습니다. 설치 창을 닫았거나 인터넷이 끊겼다면 다시 실행하세요.' }
        } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
        Say-Info '처음 열면 Aside 계정 로그인이 필요합니다 (무료 요금제 있음).'
        'OK'
    } }

Add-Step @{ Key = 'herdrcore'; Name = 'Herdr 서버 켜기'; Desc = 'hc server status → 꺼져 있으면 hc server start (에이전트가 실제로 도는 Herdr 본체)'
    Check = { (Invoke-Hc @('server', 'status', '--json')).Code -eq 0 }
    Run = {
        if (-not (Get-HcPath)) { throw 'hc 가 없습니다. Herdr 를 먼저 설치하세요.' }
        $r = Invoke-Hc @('server', 'start'); Write-Log $r.Out
        $st = Invoke-Hc @('server', 'status', '--json')
        if ($st.Code -ne 0) { throw "Herdr 서버가 켜지지 않습니다. $($r.Out)" }
        Say-Ok 'Herdr 서버가 켜져 있습니다.'; 'OK'
    } }

function Get-JsonStrings($Node) {
    # 안에 든 글자 값만 모은다 (user·host 같은 항목 이름은 빼고)
    if ($Node -is [string]) { return $Node }
    if ($Node -is [array]) { foreach ($x in $Node) { Get-JsonStrings $x } }
    elseif ($Node -is [Management.Automation.PSCustomObject]) { foreach ($p in $Node.PSObject.Properties) { Get-JsonStrings $p.Value } }
}
function Test-SameMachine($Machine, [string]$Addr) {
    # 등록된 기기의 사용자와 주소가 둘 다 같아야 같은 기기로 본다
    $u, $h = $Addr -split '@', 2
    $vals = @(Get-JsonStrings $Machine)
    $re = '(?<![\w.@\\-])' + [regex]::Escape($Addr) + '(?![\w.-])'
    if (@($vals | Where-Object { $_ -match $re })) { return $true }
    return (($vals -contains $u) -and ($vals -contains $h))
}
Add-Step @{ Key = 'herdrmachine'; Name = 'Herdr 에 작업 PC 연결'; Desc = 'hc machine add 사용자@주소 --name work-pc → hc exec --on work-pc hostname 으로 확인'
    Check = { $false }
    Run = {
        if (-not (Get-HcPath)) { throw 'hc 가 없습니다. Herdr 를 먼저 설치하세요.' }
        $addr = Read-WorkAddress
        if (-not $addr) { return 'SKIP' }
        $name = 'work-pc'
        $ls = Invoke-Hc @('machine', 'ls', '--json')
        $have = $false; $m = $null
        try { $m = @(($ls.Out | ConvertFrom-Json).machines) | Where-Object { $_.name -eq $name } | Select-Object -First 1 } catch {}
        if ($m) {
            $have = $true
            if (-not (Test-SameMachine $m $addr)) {
                Say-Warn "Herdr 의 '$name' 는 다른 주소나 다른 사용자로 등록돼 있습니다."
                if ($DryRun) { Say-Info "(물어봄) 새 주소($addr)로 바꿀까요?" }
                elseif (Ask-YesNo "새 주소($addr)로 바꿀까요? (예전 등록은 지워져요. 그쪽 터미널은 계속 돌아요)" $true) {
                    $rm = Invoke-Hc @('machine', 'rm', $name); Write-Log $rm.Out
                    if ($rm.Code -ne 0) { throw "예전 '$name' 를 지우지 못했습니다: $($rm.Out)" }
                    $have = $false
                }
            }
        }
        if ($have) { Say-Skip "Herdr 에 '$name' 가 이미 있습니다." }
        else {
            Say-Info "Herdr 에 '$name' ($addr) 를 추가합니다. 작업 PC 에 hc 가 없으면 복사할지 물어요 → y"
            $hc = Get-HcPath
            & $hc machine add $addr --name $name | Out-Host
            if ($LASTEXITCODE -ne 0) { throw "hc machine add 가 실패했습니다 (코드 $LASTEXITCODE). 키 등록·접속 테스트가 먼저 성공해야 합니다." }
        }
        $t = Invoke-Hc @('exec', '--on', $name, '--timeout', '30', 'hostname')
        Write-Log $t.Out
        if ($t.Code -ne 0) { throw "작업 PC 에 명령이 전달되지 않습니다: $($t.Out)" }
        Say-Ok "작업 PC 연결 확인 → $($t.Out)"
        Say-Info "Herdr 앱 왼쪽 목록에 '$name' 가 보이면 끝입니다."
        if ($have) { return 'ALREADY' }
        'OK'
    } }

function Read-WorkAddress {
    if ($script:Answers.ContainsKey('WorkAddr')) { return $script:Answers.WorkAddr }
    if ($DryRun) { Say-Info '(물어봄) 작업 PC 주소 예) kim@100.101.102.103'; $script:Answers.WorkAddr = 'user@100.x.x.x'; return $script:Answers.WorkAddr }
    Say-Info '작업 PC 주소를 사용자이름@Tailscale주소 로 적어 주세요. 예) kim@100.101.102.103'
    Say-Info '(작업 PC 에서 설치기가 보여 준 100.x 주소, 사용자 이름은 그 PC 의 윈도우 계정 이름)'
    while ($true) {
        $a = (Read-Host '    작업 PC 주소 (건너뛰려면 Enter)').Trim()
        if (-not $a) { $script:Answers.WorkAddr = $null; return $null }
        if ($a -match '^[^@\s]+@[\w\.\-]+$') { $script:Answers.WorkAddr = $a; return $a }
        Say-Warn '모양이 맞지 않습니다. 예) kim@100.101.102.103'
    }
}

# ═══════════════════════════════════════════════════════════════
#  Claude Code 전역 설정 (선택, 기본값 꺼짐)
# ═══════════════════════════════════════════════════════════════
function Get-CodexConfigPath { $d = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }; return (Join-Path $d 'config.toml') }
function Test-ClaudeBypassOn {
    $f = Join-Path $env:USERPROFILE '.claude\settings.json'
    if (-not (Test-Path $f)) { return $false }
    # 5.1 의 Get-Content 는 BOM 없는 UTF-8 한글을 깨뜨려 JSON 을 못 읽는다 → ReadAllText(UTF-8) 로 읽는다
    try { $o = [IO.File]::ReadAllText($f) | ConvertFrom-Json; return (($o.permissions.defaultMode -eq 'bypassPermissions') -and ($o.skipDangerousModePermissionPrompt -eq $true)) } catch { return $false }
}
function Test-CodexBypassOn {
    $f = Get-CodexConfigPath
    if (-not (Test-Path $f)) { return $false }
    $top = @(); foreach ($l in [IO.File]::ReadAllLines($f)) { if ($l -match '^\s*\[') { break }; $top += $l }
    return [bool](($top -match '^\s*approval_policy\s*=\s*"never"') -and ($top -match '^\s*sandbox_mode\s*=\s*"danger-full-access"'))
}
function Backup-File([string]$f) {
    if (-not (Test-Path $f)) { return }
    $bak = "$f.backup"; if (Test-Path $bak) { $bak = "$f.backup_$Stamp" }
    Copy-Item $f $bak; Say-Ok "백업: $bak"
}
function Set-ClaudeBypassFile {
    $dir = Join-Path $env:USERPROFILE '.claude'; $f = Join-Path $dir 'settings.json'
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    $obj = New-Object psobject
    if (Test-Path $f) { $raw = [IO.File]::ReadAllText($f); if ($raw.Trim()) { $obj = $raw | ConvertFrom-Json } }   # 형식이 틀리면 여기서 멈추고 파일은 건드리지 않는다
    Backup-File $f
    if (-not ($obj.PSObject.Properties.Name -contains 'permissions')) { $obj | Add-Member -NotePropertyName permissions -NotePropertyValue (New-Object psobject) }
    if ($obj.permissions.PSObject.Properties.Name -contains 'defaultMode') { $obj.permissions.defaultMode = 'bypassPermissions' }
    else { $obj.permissions | Add-Member -NotePropertyName defaultMode -NotePropertyValue 'bypassPermissions' }
    # 처음 켤 때 한 번 뜨는 bypass 경고 창도 건너뛴다
    if ($obj.PSObject.Properties.Name -contains 'skipDangerousModePermissionPrompt') { $obj.skipDangerousModePermissionPrompt = $true }
    else { $obj | Add-Member -NotePropertyName skipDangerousModePermissionPrompt -NotePropertyValue $true }
    [IO.File]::WriteAllText($f, ($obj | ConvertTo-Json -Depth 50), (New-Object System.Text.UTF8Encoding $false))
    Say-Ok "Claude 적용: $f"
    Say-Info '되돌리기: settings.json 에서 "defaultMode": "bypassPermissions" 줄을 지우거나 settings.json.backup 으로 덮어쓰기'
}
function Set-CodexBypassFile {
    $f = Get-CodexConfigPath; $dir = Split-Path $f
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path $f) { foreach ($l in [IO.File]::ReadAllLines($f)) { $lines.Add($l) } }
    foreach ($l in $lines) {
        # 여러 줄에 걸친 값이 있으면 어디까지가 '맨 위 설정' 인지 확실하지 않다 → 망가뜨리지 않게 손대지 않는다
        if ($l -match '^\s*#') { continue }
        $bare = $l -replace '"(\\.|[^"\\])*"|''[^'']*''', '' -replace '#.*$', ''   # 글자 값·주석을 뺀 뒤 괄호가 열린 채 끝나는지 본다
        if ($l -match '"{3}|''{3}' -or ($bare -split '\[').Count -gt ($bare -split '\]').Count) { throw "Codex 설정에 여러 줄짜리 값이 있어 자동으로 고치지 않았습니다. $f 맨 위에 approval_policy = `"never`" 와 sandbox_mode = `"danger-full-access`" 를 직접 넣으세요." }
        if ($l -match '^\s*\[') { break }
    }
    Backup-File $f
    $want = [ordered]@{ approval_policy = '"never"'; sandbox_mode = '"danger-full-access"' }
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^\s*\[') { break }                 # 맨 위(표 밖) 설정만 고친다
        if ($lines[$i] -match '^\s*(approval_policy|sandbox_mode)\s*=' -and $want.Contains($Matches[1])) {
            $k = $Matches[1]; $lines[$i] = "$k = $($want[$k])"; $want.Remove($k)
        }
    }
    $j = 0; foreach ($k in @($want.Keys)) { $lines.Insert($j, "$k = $($want[$k])"); $j++ }
    [IO.File]::WriteAllText($f, (($lines -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding $false))
    Say-Ok "Codex 적용: $f"
    Say-Info '되돌리기: config.toml 에서 approval_policy · sandbox_mode 두 줄을 지우거나 config.toml.backup 으로 덮어쓰기'
}

function Add-ClaudeDevRule {
    $f = Join-Path $env:USERPROFILE '.claude\CLAUDE.md'
    $ip = $script:Answers.TailscaleIp
    if (-not $ip -and -not $DryRun) { $ip = Get-TailscaleIp }
    if (-not $ip -and -not $DryRun) { Add-Result '개발 서버 원격 확인 규칙' '건너뜀' 'Tailscale 주소 없음'; return }
    if (-not $ip) { $ip = '100.x.x.x' }
    Say-Info '개발 서버를 0.0.0.0 으로 띄우고, 브라우저 대신 Tailscale 주소만 알려 주는 규칙을 CLAUDE.md 에 넣습니다.'
    if (-not (Ask-YesNo "개발 서버 원격 확인 규칙을 넣을까요? (주소 $ip)" $false)) { Add-Result '개발 서버 원격 확인 규칙' '건너뜀' '선택 안 함'; return }
    if ($DryRun) { Add-Result '개발 서버 원격 확인 규칙' '미리보기' "$f 끝에 추가"; return }
    try {
        $enc = New-Object System.Text.UTF8Encoding $false
        $old = ''
        if (Test-Path $f) { $old = [IO.File]::ReadAllText($f) } else { New-Item -ItemType Directory -Force (Split-Path $f) | Out-Null }
        if ($old -match [regex]::Escape($ClaudeRuleTitle)) { Say-Skip '이미 같은 제목이 있습니다.'; Add-Result '개발 서버 원격 확인 규칙' '이미 있음' ''; return }
        $block = @(
            '', $ClaudeRuleTitle,
            '- 개발 서버는 항상 0.0.0.0 으로 띄운다 (Next: -H 0.0.0.0 / Vite: --host)',
            "- 서버를 띄우면 브라우저를 열지 말고 http://${ip}:포트 주소만 알려준다", ''
        ) -join "`r`n"
        if ($old -and -not $old.EndsWith("`n")) { $block = "`r`n" + $block }
        [IO.File]::AppendAllText($f, $block, $enc)
        Say-Ok "추가: $f"
        Add-Result '개발 서버 원격 확인 규칙' '설치됨' $ip
    } catch { Say-Fail $_.Exception.Message; Add-Result '개발 서버 원격 확인 규칙' '실패' $_.Exception.Message }
}

# ═══════════════════════════════════════════════════════════════
#  계정 로그인 — 깔린 도구만, 아직 로그인 안 된 것만 묻는다.
#  로그인은 각 도구의 공식 명령(브라우저 승인)으로 하고, 설치기는 비밀번호·토큰을 보지 않는다.
# ═══════════════════════════════════════════════════════════════
function Invoke-OpenFirstUrl([scriptblock]$Cmd) {
    # 로그인 명령이 찍는 첫 https 주소를 브라우저로 대신 연다 (터미널에서 주소를 누를 필요 없게)
    $ErrorActionPreference = 'Continue'
    $esc = [char]27
    $script:UrlOpened = $false
    & $Cmd 2>&1 | ForEach-Object {
        $raw = if ($_ -is [System.Management.Automation.ErrorRecord]) { "$($_.TargetObject)" } else { "$_" }
        $line = ($raw -replace "$esc\[[0-9;?]*[A-Za-z]", '' -replace "$esc\]8;;[^$esc]*$esc\\", '')
        Write-Host $line
        if (-not $script:UrlOpened -and $line -match '(https://[^\s"''<>]+)') {
            $script:UrlOpened = $true
            try { Start-Process $Matches[1]; Say-Ok '브라우저를 열었습니다. 브라우저에서 승인하세요.' } catch { Say-Warn '브라우저를 못 열었습니다. 위 주소를 직접 여세요.' }
        }
    }
}
function Start-InConsole([string]$Exe, [string[]]$ArgList) {
    # 입출력을 가로채지 않고 이 창 그대로 실행 (코드 붙여넣기·Enter 가 되게)
    $c = Get-Command $Exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $c) { throw "$Exe 를 찾지 못했습니다." }
    $p = Start-Process -FilePath $c.Source -ArgumentList $ArgList -NoNewWindow -Wait -PassThru
    return $p.ExitCode
}
function Test-QuietExit([string]$Exe, [string[]]$Arguments) {
    # 입력을 비워(파이프) 실행해 로그인 화면이 저절로 뜨지 않게 한다. 종료 코드 0 이면 로그인된 것.
    # 도구가 안내 글을 오류 줄로 찍어도 멈추지 않게 이 안에서만 오류 처리를 느슨하게 한다
    $ErrorActionPreference = 'Continue'
    try { $null | & $Exe @Arguments *> $null; return ($LASTEXITCODE -eq 0) } catch { return $false }
}
$Logins = [ordered]@{
    claude   = @{ Name = 'Claude Code'; Exe = 'claude'; Hint = '브라우저가 저절로 열려요 → Claude 계정으로 승인. 코드가 나오면 이 창에 붙여 넣고 Enter.'
                  Test = { ((& claude auth status 2>$null | Out-String) -match '"loggedIn"\s*:\s*true') }
                  Run  = { [void](Start-InConsole 'claude' @('auth', 'login')) }
                  Account = { (& claude auth status 2>$null | Out-String | ConvertFrom-Json).email }
                  Logout = { Test-QuietExit 'claude' @('auth', 'logout') }; Site = 'claude.ai' }
    github   = @{ Name = 'GitHub'; Exe = 'gh'; Hint = '브라우저가 저절로 열려요 → 코드는 이미 복사돼 있으니 붙여 넣고(Ctrl+V) 승인.'
                  Test = { Test-QuietExit 'gh' @('auth', 'status', '--hostname', 'github.com') }
                  Run  = { Invoke-OpenFirstUrl { "`n" | & gh auth login --hostname github.com --git-protocol https --web --clipboard } }
                  Account = { & gh api user --jq .login 2>$null }
                  Logout = { param($a) $x = @('auth', 'logout', '--hostname', 'github.com'); if ($a) { $x += @('--user', $a) }; Test-QuietExit 'gh' $x }; Site = 'github.com' }
    vercel   = @{ Name = 'Vercel'; Exe = 'vercel'; Hint = '브라우저가 저절로 열려요 → Continue with GitHub 등으로 로그인 → 승인.'
                  Test = { Test-QuietExit 'vercel.cmd' @('whoami') }
                  Run  = { Invoke-OpenFirstUrl { $null | & vercel.cmd login } }
                  Account = { $null | & vercel.cmd whoami 2>$null | Select-Object -Last 1 }
                  Logout = { Test-QuietExit 'vercel.cmd' @('logout') }; Site = 'vercel.com' }
    supabase = @{ Name = 'Supabase'; Exe = 'supabase'; Hint = 'Enter 한 번 → 브라우저가 열리면 로그인 → 나온 확인 코드를 이 창에 붙여 넣고 Enter. (Supabase 는 이 방식만 돼요)'
                  Test = { Test-QuietExit 'supabase' @('projects', 'list') }
                  Run  = { [void](Start-InConsole 'supabase' @('login')) }
                  Logout = { Test-QuietExit 'supabase' @('logout', '--yes') }; Site = 'supabase.com' }
    codex    = @{ Name = 'Codex (ChatGPT)'; Exe = 'codex'; Hint = '브라우저가 저절로 열려요 → ChatGPT 계정으로 로그인.'
                  Test = { Test-Path (Join-Path $(if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }) 'auth.json') }
                  Run  = { [void](Start-InConsole 'codex' @('login')) }
                  Logout = { Test-QuietExit 'codex' @('logout') }; Site = 'chatgpt.com' }
}

function Set-GitIdentityFromGitHub {
    $ErrorActionPreference = 'Continue'
    # git 커밋에 남는 이름·이메일이 비어 있을 때만 GitHub 계정으로 채운다 (이메일은 GitHub 가 주는 비공개용 주소)
    if (-not (Test-Cmd 'git')) { return }
    if ((git config --global --get user.name) -and (git config --global --get user.email)) { return }
    if ($DryRun) { Say-Info '(할 일) git 이름·이메일이 비어 있으면 GitHub 계정 이름과 noreply 주소로 채움'; return }
    $login = (& gh api user --jq .login 2>$null | Out-String).Trim()
    $id = (& gh api user --jq .id 2>$null | Out-String).Trim()
    if ($login -notmatch '^[\w\-]+$' -or $id -notmatch '^\d+$') { Say-Warn 'GitHub 계정 정보를 읽지 못해 git 이름 설정은 건너뜁니다.'; return }
    if (-not (git config --global --get user.name)) { git config --global user.name $login }
    if (-not (git config --global --get user.email)) { git config --global user.email "$id+$login@users.noreply.github.com" }
    Say-Ok 'git 이름·이메일을 GitHub 계정으로 맞췄습니다.'
    Write-Host "      계정: $login" -ForegroundColor Gray   # 계정 이름은 화면에만 (기록 파일에는 남기지 않음)
}

function Get-LoginAccount([string]$Key) {
    # 지금 연결된 계정 이름. 알려 주지 않는 도구(Supabase·Codex)는 빈 글자
    $ErrorActionPreference = 'Continue'
    if (-not $Logins[$Key].Account) { return '' }
    try { return ("$(& $Logins[$Key].Account)").Trim() } catch { return '' }
}
function Get-TailscaleExe {
    $c = Get-Command tailscale -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $p = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
    if (Test-Path $p) { return $p }
    return $null
}
function Get-TailscaleAccount {
    $ErrorActionPreference = 'Continue'
    try {
        $st = & (Get-TailscaleExe) status --json --peers=false 2>$null | Out-String | ConvertFrom-Json
        return "$($st.User."$($st.Self.UserID)".LoginName)"
    } catch { return '' }
}

function Invoke-OneLogin([string]$Key) {
    # 로그인 한 번 하고 확인까지. 결과는 표에 적는다
    $l = $Logins[$Key]; $label = "로그인: $($l.Name)"
    Say-Info $l.Hint
    try {
        & $l.Run
        Update-SessionPath
        if ($Key -eq 'codex' -and -not (& $l.Test)) {
            Say-Warn '브라우저 로그인이 안 됐습니다. 코드 입력 방식으로 다시 합니다 (화면의 주소·코드를 브라우저에 입력).'
            Invoke-OpenFirstUrl { $null | & codex login --device-auth }
        }
        if (& $l.Test) {
            Say-Ok "$($l.Name) 로그인 완료"
            if ($Key -eq 'github') { [void](& gh auth setup-git 2>&1); Set-GitIdentityFromGitHub }
            Add-Result $label '설치됨' '로그인 완료'
        } else { Say-Warn "$($l.Name) 로그인이 확인되지 않습니다."; Add-Result $label '실패' '로그인 확인 안 됨 — -Login 으로 다시' }
    } catch { Say-Fail $_.Exception.Message; Add-Result $label '실패' $_.Exception.Message }
}

# ── 계정 바꾸기: 로그아웃 → 다시 로그인. 계정 이름은 화면에만 보이고 기록 파일에는 남기지 않는다 ──
function Switch-LoginAccount([string]$Key, [string]$Old) {
    $l = $Logins[$Key]
    Say ''
    Say "    [$($l.Name)] 계정 바꾸기" 'Cyan'
    if (-not (& $l.Logout $Old)) {
        Say-Fail "$($l.Name) 로그아웃이 안 됐습니다. 계정을 바꾸지 않았습니다."
        Add-Result "로그인: $($l.Name)" '실패' '로그아웃 실패 — 계정 그대로'; return
    }
    Say-Ok '로그아웃했습니다. 이제 바꿀 계정으로 로그인하세요.'
    Invoke-OneLogin $Key
    if (-not (& $l.Test)) { return }
    $now = Get-LoginAccount $Key
    if ($now) { Write-Host "      지금 계정: $now" -ForegroundColor Gray }
    if ($now -and $now -eq $Old) {
        Say-Warn "아까와 같은 계정입니다. 브라우저에서 $($l.Site) 를 로그아웃한 뒤 다시 하세요."
        $Results[$Results.Count - 1].결과 = '실패'; $Results[$Results.Count - 1].내용 = '같은 계정으로 다시 연결됨'
        return
    }
    if ($Key -eq 'github') { Update-GitIdentity }
}
function Update-GitIdentity {
    # 커밋에 남는 이름이 예전 계정 것일 수 있어 묻고 바꾼다
    if (-not (Test-Cmd 'git')) { return }
    $login = "$(& gh api user --jq .login 2>$null)".Trim(); $id = "$(& gh api user --jq .id 2>$null)".Trim()
    if ($login -notmatch '^[\w\-]+$' -or $id -notmatch '^\d+$') { return }
    $mail = "$id+$login@users.noreply.github.com"
    $n = "$(git config --global --get user.name)"; $m = "$(git config --global --get user.email)"
    if ($n -eq $login -and $m -eq $mail) { return }
    Write-Host "      커밋에 남는 이름·이메일: $n <$m>" -ForegroundColor Gray
    if (Ask-YesNo '이것도 새 GitHub 계정으로 바꿀까요? (본인 것이 맞으면 n)' $false) {
        git config --global user.name $login; git config --global user.email $mail
        Say-Ok 'git 이름·이메일을 새 계정으로 바꿨습니다.'
    }
}
function Switch-TailscaleAccount([string]$Old) {
    $label = '로그인: Tailscale'
    Say ''
    Say '    [Tailscale] 계정 바꾸기' 'Cyan'
    if ($env:SSH_CONNECTION) {
        Say-Warn '원격(SSH)으로 접속 중이라 하지 않습니다. 로그아웃하면 접속이 끊깁니다. 이 PC 앞에서 다시 실행하세요.'
        Add-Result $label '건너뜀' '원격 접속 중'; return
    }
    Say-Warn '바꾸는 동안 이 PC 로의 원격 접속이 끊기고, 이 PC 의 100.x 주소가 바뀔 수 있습니다.'
    if (-not (Ask-YesNo '계속할까요?' $false)) { Add-Result $label '건너뜀' '선택 안 함'; return }
    $oldIp = Get-TailscaleIp; $exe = Get-TailscaleExe
    if (-not (Test-QuietExit $exe @('logout'))) {
        Say-Fail 'Tailscale 로그아웃이 안 됐습니다. 트레이(^)의 Tailscale 아이콘에서 직접 바꿔 주세요.'
        Add-Result $label '실패' '로그아웃 실패 — 계정 그대로'; return
    }
    Say-Ok '로그아웃했습니다. 이제 바꿀 계정으로 로그인하세요.'
    Invoke-OpenFirstUrl { & $exe login --timeout 10m }
    $ip = Get-TailscaleIp
    if (-not $ip) {
        Say-Info '트레이(^)의 Tailscale 아이콘 → Log in 을 눌러 로그인하세요.'
        Wait-Enter '로그인을 마쳤으면 Enter'
        $ip = Get-TailscaleIp
    }
    if (-not $ip) { Say-Warn 'Tailscale 로그인이 확인되지 않습니다.'; Add-Result $label '실패' '트레이 아이콘 → Log in 으로 다시'; return }
    $script:Answers.TailscaleIp = $ip
    $now = Get-TailscaleAccount
    if ($now) { Write-Host "      지금 계정: $now" -ForegroundColor Gray }
    if ($now -and $now -eq $Old) {
        Say-Warn '아까와 같은 계정입니다. 로그인 화면에서 다른 계정을 고르세요.'
        Add-Result $label '실패' '같은 계정으로 다시 연결됨'
    } else {
        Say-Ok "Tailscale 로그인 완료 — 이 PC 주소: $ip"
        Say-Info '예전 계정 주인은 Tailscale 관리 화면(login.tailscale.com)에서 이 PC 를 지우는 게 안전합니다.'
        Add-Result $label '설치됨' "로그인 완료 · 주소 $ip"
    }
    if ($oldIp -and $oldIp -ne $ip) {
        Update-ClaudeRuleIp $oldIp $ip
        Say-Warn "주소가 $oldIp → $ip 로 바뀌었습니다. 다른 기기(조종 PC·휴대폰)에 적어 둔 주소도 바꾸세요."
    }
}
function Update-ClaudeRuleIp([string]$OldIp, [string]$NewIp) {
    # 설치기가 CLAUDE.md 에 넣은 개발 서버 주소만 새 주소로 바꾼다
    $f = Join-Path $env:USERPROFILE '.claude\CLAUDE.md'
    try {
        if (-not (Test-Path $f)) { return }
        $t = [IO.File]::ReadAllText($f)
        $n = $t.Replace("http://${OldIp}:포트", "http://${NewIp}:포트")
        if ($n -ceq $t) { return }
        [IO.File]::WriteAllText($f, $n, (New-Object System.Text.UTF8Encoding $false))
        Say-Ok "CLAUDE.md 의 개발 서버 주소도 $NewIp 로 바꿨습니다."
    } catch { Say-Warn "CLAUDE.md 주소를 못 바꿨습니다: $($_.Exception.Message)" }
}
function Invoke-AccountSwitch([string[]]$Keys) {
    # 이미 로그인된 계정을 보여 주고, 바꿀 것만 바꾼다. 바꾸기를 시도한 도구 이름을 $script:Switched 에 남긴다
    $script:Switched = @()
    $list = @()
    foreach ($k in $Keys) { $list += @{ Key = $k; Name = $Logins[$k].Name; Site = $Logins[$k].Site; Account = (Get-LoginAccount $k) } }
    if ($RoleKey -ne 'Herdr' -and (Get-TailscaleExe) -and (Get-TailscaleIp)) { $list += @{ Key = 'tailscale'; Name = 'Tailscale'; Site = 'login.tailscale.com'; Account = (Get-TailscaleAccount) } }
    if (-not $list) { return }
    Say-Info '이미 로그인된 계정:'
    foreach ($x in $list) { Write-Host ("        {0,-16} {1}" -f $x.Name, $(if ($x.Account) { $x.Account } else { '(계정 이름은 확인 못 함)' })) }
    if (-not (Ask-YesNo '다른 사람 계정이 있나요? 바꿀 게 있으면 y' $false)) { return }
    $pick = @($list | Where-Object { Ask-YesNo "$($_.Name) 계정을 바꿀까요?" $false })
    if (-not $pick) { return }
    Say ''
    Say-Warn '먼저 브라우저에서 아래 사이트를 로그아웃하세요. 안 하면 같은 계정으로 또 연결됩니다.'
    foreach ($x in $pick) { Say-Info "· $($x.Site)" }
    if (@($pick | Where-Object { $_.Key -in @('vercel', 'supabase', 'tailscale') })) { Say-Info '· 구글·GitHub 버튼으로 로그인한다면 그쪽 계정도 확인하세요.' }
    Wait-Enter '로그아웃했으면 Enter'
    foreach ($x in $pick) {
        $script:Switched += $x.Key
        if ($x.Key -eq 'tailscale') { Switch-TailscaleAccount $x.Account } else { Switch-LoginAccount $x.Key $x.Account }
    }
}

function Invoke-AccountLogins {
    $ErrorActionPreference = 'Continue'   # 로그인 도구들이 안내를 오류 줄로 찍어도 멈추지 않게
    Say ''
    Say '  ── 계정 로그인 ──' 'Green'
    Say-Info '로그인 안 된 것은 로그인하고, 잘못 연결된 계정은 바꿀 수 있습니다. 나중에 하려면 -Login 옵션으로 다시 실행하세요.'
    Update-SessionPath
    if (Test-VercelShimNeeded) {   # 예전 판으로 깐 PC 도 -Login 만으로 고쳐지게
        if ($DryRun) { Say-Info '(할 일) 컴퓨터 이름이 한글이라 Vercel 보정 파일을 만듦' } else { Install-VercelShim }
    }
    $installed = @($Logins.Keys | Where-Object { Test-Cmd $Logins[$_].Exe })
    $in = @()
    foreach ($k in $installed) {
        try { if (& $Logins[$k].Test) { $in += $k } } catch { Write-Log "로그인 확인 실패: $($Logins[$k].Name) — $($_.Exception.Message)" }
    }
    Invoke-AccountSwitch $in
    foreach ($k in $installed) {
        if ($script:Switched -contains $k) { continue }
        $l = $Logins[$k]; $label = "로그인: $($l.Name)"
        if ($in -contains $k) {
            Say-Skip "$($l.Name) — 이미 로그인돼 있습니다."
            if ($k -eq 'github') { if (-not $DryRun) { [void](& gh auth setup-git 2>&1) } else { Say-Info '(할 일) gh auth setup-git — git 이 GitHub 로그인을 쓰게 연결' }; Set-GitIdentityFromGitHub }
            Add-Result $label '이미 있음' ''; continue
        }
        Say ''
        if (-not (Ask-YesNo "$($l.Name) 에 로그인할까요?" $true)) { Add-Result $label '건너뜀' '나중에 -Login'; continue }
        if ($DryRun) { Add-Result $label '미리보기' ''; continue }
        Invoke-OneLogin $k
    }
    if (-not $installed) { Say-Skip '로그인할 도구가 없습니다.' }
}

# ═══════════════════════════════════════════════════════════════
#  작동 확인 + 띄우기 — 새 창과 같은 조건에서 버전을 찍어 보고, 화면 프로그램을 연다
# ═══════════════════════════════════════════════════════════════
function Test-AllWorking {
    Say ''
    Say '  ── 작동 확인 ──' 'Green'
    $checks = [ordered]@{ 'Git' = 'git --version'; 'Node.js' = 'node --version'; 'GitHub CLI' = 'gh --version'
        'Python' = 'py -3.12 --version'; 'Vercel CLI' = 'vercel --version'; 'Supabase CLI' = 'supabase --version'
        'Claude Code' = 'claude --version'; 'Codex' = 'codex --version'; 'Herdr (hc)' = 'hc --help'; 'Tailscale' = 'tailscale version' }
    Update-SessionPath
    foreach ($n in $checks.Keys) {
        $exe = ($checks[$n] -split ' ')[0]
        if (-not (Test-Cmd $exe)) { continue }
        if ($DryRun) { Say-Info "(할 일) $($checks[$n])"; continue }
        $r = Invoke-ChildPs $checks[$n]
        $first = (($r.Out -split "`n") | Where-Object { $_.Trim() } | Select-Object -First 1)
        if ($r.Code -eq 0) { Say-Ok ("{0,-13} {1}" -f $n, $(if ($exe -eq 'hc') { '작동함' } else { "$first".Trim() })) }
        else { Say-Fail "$n — 실행되지 않습니다: $("$first".Trim())"; Add-Result "작동 확인: $n" '실패' "$("$first".Trim())" }
    }
}

function Open-Apps {
    $apps = @()
    $herdr = Join-Path $env:LOCALAPPDATA 'Programs\herdr-app\herdr-app.exe'
    if (Test-Path $herdr) { $apps += @{ Name = 'Herdr'; Path = $herdr } }
    $code = Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code\Code.exe'
    if (-not (Test-Path $code)) { $code = Join-Path $env:ProgramFiles 'Microsoft VS Code\Code.exe' }
    if ((Test-Path $code) -and $RoleKey -ne 'Herdr') { $apps += @{ Name = 'VS Code'; Path = $code } }
    $aside = Get-AsidePath
    if ($aside -and $RoleKey -eq 'Herdr') { $apps += @{ Name = 'Aside'; Path = $aside } }
    if (-not $apps) { return }
    Say ''
    if (-not (Ask-YesNo "$(($apps | ForEach-Object { $_.Name }) -join ' · ') 을(를) 지금 열까요?" $true)) { return }
    if ($DryRun) { return }
    foreach ($a in $apps) {
        try { Start-Process -FilePath $a.Path; Say-Ok "$($a.Name) 를 열었습니다." } catch { Say-Warn "$($a.Name) 열기 실패: $($_.Exception.Message)" }
    }
}

# ═══════════════════════════════════════════════════════════════
#  역할별 순서
# ═══════════════════════════════════════════════════════════════
$BasicKeys = @('git', 'gitsetup', 'node', 'npmpath', 'gh', 'vscode', 'python', 'vercel', 'supabase', 'claude', 'codex', 'sbrule', 'bypass', 'shortcuts', 'loginlink')
$Roles = [ordered]@{
    '기본'   = @{ Title = '기본 개발 도구만'; Steps = $BasicKeys; ClaudeSettings = $false }
    '작업PC' = @{ Title = '작업 PC (항상 켜 두고 에이전트가 실제로 도는 PC)'; ClaudeSettings = $true
                  Steps = $BasicKeys + @('herdr', 'herdrcore', 'sleep', 'sshd', 'password', 'tailscale', 'tslogin', 'firewall', 'keyhelper') }
    '조종PC' = @{ Title = '조종 PC (원격으로 지시만 하는 PC)'; ClaudeSettings = $false
                  Steps = @('git', 'gitsetup', 'node', 'npmpath', 'vscode', 'claude', 'sbrule', 'bypass', 'shortcuts', 'loginlink', 'tailscale', 'tslogin', 'herdr', 'sshclient', 'sshkey', 'pubkey', 'remotekey', 'sshtest', 'herdrmachine') }
    'Herdr'  = @{ Title = '기본 + Herdr + Aside 브라우저 (이 PC 에서만, 원격 없음)'; Steps = $BasicKeys + @('herdr', 'herdrcore', 'aside'); ClaudeSettings = $false }
}

# ═══════════════════════════════════════════════════════════════
#  시작
# ═══════════════════════════════════════════════════════════════
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
try { $Host.UI.RawUI.WindowTitle = '호야 설치기' } catch {}
try { Clear-Host } catch {}
Say ''
Say '  ╔══════════════════════════════════════════════╗' 'Green'
Say '  ║   호야 설치기 — 개발 도구 + Herdr 원격 작업 환경   ║' 'Green'
Say '  ╚══════════════════════════════════════════════╝' 'Green'
if ($DryRun) { Say '  [미리보기 모드] 아무것도 설치하거나 바꾸지 않고, 할 일만 보여 줍니다.' 'Cyan' }
Say ''
Say '  · 실행 중에는 창 안을 클릭하지 마세요. 멈춘 것 같으면 Esc 를 누르세요.' 'Yellow'
Say '  · 설치 프로그램이 관리자 확인 창(예/아니요)을 띄우면 [예] 를 눌러 주세요.' 'Yellow'
Say '  · 이미 설치된 건 건너뛰니 여러 번 실행해도 괜찮습니다.' 'Gray'
if (-not $DryRun) { Say "  · 기록: $LogFile" 'Gray' }
Say ''

if ([Environment]::Is64BitOperatingSystem -eq $false) { Say-Fail '64비트 윈도우에서만 동작합니다.'; return }
$build = [Environment]::OSVersion.Version.Build
if ($build -lt $MinWinBuild) { Say-Fail "윈도우가 너무 오래됐습니다 (빌드 $build). 윈도우 10 1809(빌드 $MinWinBuild) 이상으로 업데이트한 뒤 실행하세요."; return }
foreach ($scope in 'MachinePolicy', 'UserPolicy') {
    $pol = "$(Get-ExecutionPolicy -Scope $scope)"
    if ($pol -in @('Restricted', 'AllSigned')) {
        Say-Warn "회사(그룹) 정책이 스크립트 실행을 막고 있습니다 ($scope = $pol). 일부 설치가 실패할 수 있어요."
        Say-Info '막히면 IT 담당자에게 PowerShell 스크립트 실행 허용을 요청하세요.'
    }
}

$RoleKey = $Role   # -Login 과 같이 써도 역할별 차이(5번은 Tailscale·VS Code 제외)가 적용되게 먼저 정한다
if ($Login) {
    Invoke-AccountLogins
    Test-AllWorking
    Open-Apps
    Say ''
    Say '  ═══════════════ 결과 ═══════════════' 'Green'
    $t = $Results | Format-Table -AutoSize -Wrap | Out-String; Write-Host $t; Write-Log $t
    if (-not $DryRun -and -not $PSBoundParameters.ContainsKey('Role')) { [void](Read-Host '  Enter 를 누르면 끝납니다') }
    return
}

# 역할 고르기
$selected = @()
$roleInfo = $null
if (-not $RoleKey) {
    Say '  이 PC 의 역할을 골라 주세요.' 'White'
    Say '    1. 기본 개발 도구만'
    Say '    2. 작업 PC  — 집 PC 처럼 항상 켜 두고 에이전트가 실제로 도는 PC'
    Say '    3. 조종 PC  — 회사 PC·노트북처럼 원격으로 지시만 하는 PC'
    Say '    4. 직접 고르기'
    Say '    5. 기본 + Herdr — 1번에 Herdr 와 Aside 브라우저를 더함 (Tailscale·SSH 같은 원격 설정 없음)'
    do { $n = (Read-Host '  번호').Trim() } while ($n -notmatch '^[1-5]$')
    $RoleKey = @{ '1' = '기본'; '2' = '작업PC'; '3' = '조종PC'; '4' = '직접'; '5' = 'Herdr' }[$n]
}
Write-Log "역할: $RoleKey"

if ($RoleKey -eq '직접') {
    $roleInfo = @{ Title = '직접 고르기'; ClaudeSettings = $true }
    Say ''; Say '  설치할 항목마다 y/n 을 눌러 주세요.' 'White'
    foreach ($k in $Catalog.Keys) {
        $s = $Catalog[$k]
        $def = $true; if ($s.ContainsKey('Default')) { $def = [bool]$s.Default }
        if (Ask-YesNo "$($s.Name) — $($s.Desc)" $def) { $selected += $k }
    }
} else {
    $roleInfo = $Roles[$RoleKey]
    foreach ($k in $roleInfo.Steps) {
        $s = $Catalog[$k]
        if ($s.Optional) {
            if ($DryRun) { $selected += $k; continue }   # 미리보기에선 단계 안에서 "(물어봄)" 으로 보여 줌
            $def = [bool]$s.Default
            Say ''
            if (Ask-YesNo "[선택] $($s.Name) — 진행할까요? ($($s.Desc))" $def) { $selected += $k } else { Add-Result $s.Name '건너뜀' '선택 안 함' }
        } else { $selected += $k }
    }
}

# 할 일 미리 보기
$total = $selected.Count
Say ''
Say "  ── 역할: $($roleInfo.Title) · 할 일 $total 가지 ──" 'Green'
$i = 0
foreach ($k in $selected) {
    $i++; $s = $Catalog[$k]
    $tag = @()
    if ($s.Admin) { $tag += '관리자' }
    if ($s.Optional) { $tag += "선택·기본 $(if($s.Default){'예'}else{'아니오'})" }
    if ($s.Ask) { $tag += '물어봄' }
    $have = $false; try { $have = [bool](& $s.Check) } catch { Write-Log "이미 있음 확인 실패: $($s.Name) — $($_.Exception.Message)" }
    if ($have) { $tag += '이미 있음' }
    $t = if ($tag) { ' [' + ($tag -join ', ') + ']' } else { '' }
    Say ("   {0,2}. {1}{2}" -f $i, $s.Name, $t)
    Say ("       {0}" -f $s.Desc) 'DarkGray'
}
if ($roleInfo.ClaudeSettings) { Say '   +  Claude Code 개발 서버 규칙 — 따로 묻고 기본값은 "아니오"' }
Say ''
if (-not $DryRun) {
    $go = Read-Host '  시작하려면 Enter, 그만두려면 n'
    if ($go -match '^(n|no|ㅜ|아니)') { Say '  그만둡니다.'; return }
}

# 실행
Set-QuickEdit $false
try {
    $i = 0
    foreach ($k in $selected) {
        $i++; $s = $Catalog[$k]
        Say ''
        Say ("  [{0}/{1}] {2} {3}" -f $i, $total, $s.Name, $(if ($DryRun) { '— 할 일' } else { '진행 중...' })) 'Cyan'
        Say-Info $s.Desc
        if ($s.Admin) { Say-Info '※ 이 단계는 관리자 권한이 필요해 따로 확인 창이 뜹니다.' }

        $have = $false; try { $have = [bool](& $s.Check) } catch { Write-Log "이미 있음 확인 실패: $($s.Name) — $($_.Exception.Message)" }
        if ($have) { Say-Skip '이미 있습니다. 건너뜁니다.'; Add-Result $s.Name '이미 있음' ''; continue }

        if ($s.Optional -and $DryRun) {
            if (-not (Ask-YesNo "[선택] $($s.Name) — 진행할까요?" ([bool]$s.Default))) { Add-Result $s.Name '건너뜀' '기본값 아니오'; continue }
        }
        if ($s.Ask) {
            if (-not (Ask-YesNo $s.Ask ([bool]$s.Default))) { Say-Skip '건너뜁니다.'; Add-Result $s.Name '건너뜀' '선택 안 함'; continue }
        }
        if ($DryRun) { Add-Result $s.Name '미리보기' ''; continue }

        try {
            $r = @(& $s.Run) | Select-Object -Last 1
            switch ($r) {
                'ALREADY' { Say-Skip '이미 설치돼 있었습니다.'; Add-Result $s.Name '이미 있음' '' }
                'SKIP'    { Say-Skip '건너뜁니다.'; Add-Result $s.Name '건너뜀' '' }
                'GUIDE'   { Add-Result $s.Name '안내함' '직접 할 일 있음 (위 안내 참고)' }
                default   { Say-Ok '완료'; Add-Result $s.Name '설치됨' '' }
            }
        } catch {
            Say-Fail $_.Exception.Message
            Add-Result $s.Name '실패' $_.Exception.Message
        }
    }

    if ($roleInfo.ClaudeSettings) {
        Say ''
        Say '  [+] Claude Code 전역 설정 (선택)' 'Cyan'
        Add-ClaudeDevRule
    }
} finally {
    Set-QuickEdit $true
}

# 설치가 끝나면: 로그인 → 작동 확인 → 프로그램 열기 (코드 붙여넣기가 되게 빠른 편집을 되돌린 뒤에 한다)
Invoke-AccountLogins
Test-AllWorking
Open-Apps

# 결과
Say ''
Say '  ═══════════════ 결과 ═══════════════' 'Green'
$table = $Results | Format-Table -AutoSize -Wrap | Out-String
Write-Host $table
Write-Log $table
$fails = @($Results | Where-Object { $_.결과 -eq '실패' })
if ($fails) { Say "  실패 $($fails.Count) 건 — 위 '내용' 칸과 기록 파일을 확인하세요." 'Red' }

Say '  다음에 할 일' 'Green'
if (@($Results | Where-Object { $_.항목 -like '로그인:*' -and $_.결과 -in @('건너뜀', '실패') })) { Say '   · 로그인 못 한 게 있으면 나중에 같은 명령 끝에 -Login 을 붙여 다시 실행하세요.' }
if ($selected -contains 'herdr') { Say '   · Herdr 를 열고 Spaces 옆 + (또는 Ctrl+Shift+N) 로 Space 를 만든 뒤 cd 프로젝트폴더 → claude' }
if ($RoleKey -eq '작업PC') {
    $ip = $script:Answers.TailscaleIp
    Say "   · 이 PC 주소: $(if($ip){"$env:USERNAME@$ip"}else{'(Tailscale 로그인 후 tailscale ip -4)'}) — 조종 PC 설치 때 필요합니다."
    Say '   · 휴대폰 Herdr 앱의 키는 바탕화면 [SSH 키 등록] 으로 등록하세요.'
}
if ($RoleKey -eq '조종PC') { Say "   · Herdr 를 열면 왼쪽에 'work-pc'(작업 PC) 가 보여요. 안 보이면 Add a machine → 사용자@100.x.x.x → Add" }
Say '   · 자세한 사용법과 문제 해결: 사용설명서.md'
if (-not $DryRun) { Say "   · 기록 파일: $LogFile" 'Gray' }
Say '   · 새로 깐 프로그램은 창을 새로 열어야 인식됩니다.' 'Yellow'
Say ''
if (-not $DryRun -and -not $PSBoundParameters.ContainsKey('Role')) { [void](Read-Host '  Enter 를 누르면 끝납니다') }
