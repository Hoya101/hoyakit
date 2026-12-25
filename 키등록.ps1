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