<#
.SYNOPSIS
    在 Windows 上生成 authorized_keys，供 setup_ssh_key.sh 配置 SSH 免密登录（可选）。

.DESCRIPTION
    复用本机已有的 SSH 密钥；没有则新建 ed25519 密钥。
    只把公钥追加到本脚本同目录的 authorized_keys，私钥留在本机。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\gen_ssh_key.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\gen_ssh_key.ps1 -WithPassphrase

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\gen_ssh_key.ps1 -KeyPath ~\.ssh\id_ed25519_ubuntu
#>
param(
    # 指定要使用的密钥（私钥或 .pub 路径均可）
    [string]$KeyPath,
    # 输出文件，默认为本脚本同目录的 authorized_keys
    [string]$OutputPath,
    # 新建密钥时设置口令（默认不设口令）
    [switch]$WithPassphrase
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$keyPattern = '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)\s+([A-Za-z0-9+/]+={0,2})(\s.*)?$'

function Stop-WithError([string]$Message) {
    Write-Host "[错误] $Message" -ForegroundColor Red
    exit 1
}

function Resolve-FullPath([string]$Path) {
    return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
}

# 用“类型 + 公钥内容”判断是否为同一把公钥，忽略末尾备注
function Get-KeyId([string]$Line) {
    $parts = $Line -split '\s+'
    return "$($parts[0]) $($parts[1])"
}

function Read-KeyLines([string]$Path) {
    $text = [System.IO.File]::ReadAllText($Path, $utf8)
    if ($text -match 'PRIVATE KEY') { Stop-WithError "$Path 中包含私钥，这里只能放公钥。" }
    foreach ($line in ($text -split "`r?`n")) {
        $line = $line.Trim()
        if ($line -eq '' -or $line.StartsWith('#')) { continue }
        if ($line -cnotmatch $keyPattern) { Stop-WithError "$Path 中有无法识别的内容：$line" }
        $line
    }
}

$sshKeygen = Get-Command ssh-keygen -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $sshKeygen) {
    Stop-WithError '找不到 ssh-keygen。请在“设置 > 系统 > 可选功能”中添加“OpenSSH 客户端”。'
}
$sshKeygen = $sshKeygen.Source

$sshDir = Join-Path $env:USERPROFILE '.ssh'
$defaultNames = @('id_ed25519', 'id_ecdsa', 'id_rsa')

if ($KeyPath) {
    $KeyPath = (Resolve-FullPath $KeyPath) -replace '\.pub$', ''
} else {
    $KeyPath = Join-Path $sshDir 'id_ed25519'
    foreach ($name in $defaultNames) {
        $candidate = Join-Path $sshDir $name
        if (Test-Path -LiteralPath $candidate) { $KeyPath = $candidate; break }
    }
}
if ($OutputPath) { $OutputPath = Resolve-FullPath $OutputPath }
else { $OutputPath = Join-Path $PSScriptRoot 'authorized_keys' }
$pubPath = "$KeyPath.pub"

# 先检查已有输出文件，避免生成密钥后才发现输出文件有问题
$lines = New-Object System.Collections.Generic.List[string]
$ids = New-Object 'System.Collections.Generic.HashSet[string]'
if (Test-Path -LiteralPath $OutputPath) {
    foreach ($line in @(Read-KeyLines $OutputPath)) {
        if ($ids.Add((Get-KeyId $line))) { $lines.Add($line) }
    }
}

if (Test-Path -LiteralPath $KeyPath) {
    Write-Host "[信息] 复用已有密钥：$KeyPath"
    if ($WithPassphrase) { Write-Host '[提示] -WithPassphrase 只对新建密钥生效，已有密钥的口令不变。' -ForegroundColor Yellow }
    if (Test-Path -LiteralPath $pubPath) {
        $newKey = @(Read-KeyLines $pubPath)[0]
    } else {
        Write-Host '[信息] 缺少 .pub 文件，正在从私钥导出公钥...'
        $newKey = (& $sshKeygen -y -f $KeyPath | Out-String).Trim()
        if ($LASTEXITCODE -ne 0) { Stop-WithError '导出公钥失败。' }
    }
} elseif (Test-Path -LiteralPath $pubPath) {
    Stop-WithError "只找到公钥 $pubPath，缺少对应的私钥 $KeyPath。请找回私钥，或用 -KeyPath 指定其他密钥。"
} else {
    $keyDir = Split-Path -Parent $KeyPath
    if (-not (Test-Path -LiteralPath $keyDir)) { New-Item -ItemType Directory -Path $keyDir -Force | Out-Null }
    $comment = "$env:USERNAME@$env:COMPUTERNAME" -replace '[^A-Za-z0-9_.@-]', '_'
    Write-Host "[信息] 新建 ed25519 密钥：$KeyPath"
    if ($WithPassphrase) {
        Write-Host '[信息] 请按提示输入两次口令（输入时不显示）。'
        & $sshKeygen -q -t ed25519 -f $KeyPath -C $comment
        $code = $LASTEXITCODE
    } else {
        # 直接传命令行，保证各版本 PowerShell 都能传入空口令
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $sshKeygen
        $psi.Arguments = "-q -t ed25519 -f `"$KeyPath`" -C `"$comment`" -N `"`""
        $psi.UseShellExecute = $false
        $proc = [System.Diagnostics.Process]::Start($psi)
        $proc.WaitForExit()
        $code = $proc.ExitCode
    }
    if ($code -ne 0 -or -not (Test-Path -LiteralPath $pubPath)) { Stop-WithError '生成密钥失败。' }
    $newKey = @(Read-KeyLines $pubPath)[0]
}

if (-not $newKey -or $newKey -cnotmatch $keyPattern) { Stop-WithError '没有读到有效的公钥。' }

$isNew = $ids.Add((Get-KeyId $newKey))
if ($isNew) { $lines.Add($newKey) }

# UTF-8 无 BOM + LF，先写临时文件并校验，再替换目标文件
$tmpPath = "$OutputPath.tmp"
try {
    [System.IO.File]::WriteAllText($tmpPath, (($lines -join "`n") + "`n"), $utf8)
    $fingerprints = @(& $sshKeygen -l -f $tmpPath)
    if ($LASTEXITCODE -ne 0 -or $fingerprints.Count -ne $lines.Count) {
        Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue
        Stop-WithError '公钥校验失败，未写入输出文件。'
    }
    Move-Item -LiteralPath $tmpPath -Destination $OutputPath -Force
} finally {
    if (Test-Path -LiteralPath $tmpPath) { Remove-Item -LiteralPath $tmpPath -Force }
}

if ($isNew) { Write-Host "[完成] 已写入公钥：$OutputPath（共 $($lines.Count) 条）" -ForegroundColor Green }
else { Write-Host "[完成] 该公钥已存在：$OutputPath（共 $($lines.Count) 条）" -ForegroundColor Green }
Write-Host "       私钥保留在本机：$KeyPath，请勿拷贝或外传。"
Write-Host '       把 authorized_keys 和 setup_ssh_key.sh 放在同一目录，setup_all.sh 会自动导入，也可单独运行 setup_ssh_key.sh。'

$isDefault = ($defaultNames | ForEach-Object { Join-Path $sshDir $_ }) -contains $KeyPath
if ($isDefault) {
    Write-Host '       安装后连接：ssh 用户名@IP'
} else {
    Write-Host "       这是自定义密钥，连接时需指定：ssh -i `"$KeyPath`" 用户名@IP" -ForegroundColor Yellow
    Write-Host '       或在 ~/.ssh/config 中为对应主机配置 IdentityFile。' -ForegroundColor Yellow
}
