function Add-HoyaKey([string]$Key) {
    $Key = ($Key -replace '\s+', ' ').Trim().Trim('"').Trim("'")
    if ($Key -notmatch '^(ssh-ed25519|ssh-rsa) [A-Za-z0-9+/=]+( .*)?$') { return 'BADKEY' }
    $out = @()
    $targets = @(
        @{ Path = (Join-Path $env:ProgramData 'ssh\administrators_authorized_keys'); Admin = $true },
        @{ Path = (Join-Path $env:USERPROFILE '.ssh\authorized_keys'); Admin = $false }
    )
    $body = ($Key -split ' ')[1]
    foreach ($t in $targets) {
        try {
            $dir = Split-Path $t.Path
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
            $lines = @()
            if (Test-Path $t.Path) { $lines = @(Get-Content -LiteralPath $t.Path -ErrorAction SilentlyContinue) }
            if ($lines | Where-Object { $_ -like "*$body*" }) { $out += "SKIP|$($t.Path)" }
            else {
                $enc = New-Object System.Text.UTF8Encoding $false
                $prefix = ''
                if ((Test-Path $t.Path) -and (Get-Item $t.Path).Length -gt 0) {
                    $raw = [IO.File]::ReadAllText($t.Path)
                    if (-not $raw.EndsWith("`n")) { $prefix = "`r`n" }
                }
                [IO.File]::AppendAllText($t.Path, $prefix + $Key + "`r`n", $enc)
                $out += "ADD|$($t.Path)"
            }
            if ($t.Admin) {
                & icacls.exe $t.Path /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F' | Out-Null
                if ($LASTEXITCODE -ne 0) { $out += "ACLFAIL|$($t.Path)" } else { $out += "ACL|$($t.Path)" }
            }
        } catch { $out += "FAIL|$($t.Path)|$($_.Exception.Message)" }
    }
    return ($out -join ';')
}
# ─────────────────────────────────────────────────────────────
#  키등록.ps1 — 작업 PC 에 다른 기기(휴대폰 Herdr 앱, 조종 PC)의 공개 키를 등록한다
#  관리자 권한이 필요하다. 아니면 스스로 관리자 권한으로 다시 실행을 요청한다.
#  만든 곳: 호야 설치기(install.ps1)
# ─────────────────────────────────────────────────────────────
$ErrorActionPreference = 'Stop'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host ''
    Write-Host '  관리자 권한이 필요합니다. 곧 뜨는 확인 창에서 [예] 를 눌러 주세요.' -ForegroundColor Yellow
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"')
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
Write-Host ''
while ($true) {
    $k = Read-Host '  공개 키'
    if (-not $k) { Write-Host '  아무것도 입력하지 않아 끝냅니다.'; break }
    $r = Add-HoyaKey $k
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
            'ACLFAIL' { Write-Host "  [권한 정리 실패] $($f[1])" -ForegroundColor Red }
            'FAIL'    { Write-Host "  [실패] $($f[1]) — $($f[2])" -ForegroundColor Red }
        }
    }
    Write-Host ''
    Write-Host '  끝났습니다. 휴대폰이나 다른 PC 에서 다시 Connect 해 보세요.' -ForegroundColor Green
    $more = Read-Host '  키를 하나 더 등록할까요? (y/n)'
    if ($more -notmatch '^(y|yes|ㅛ|예|네|응)$') { break }
}
Read-Host '  Enter 를 누르면 끝납니다' | Out-Null