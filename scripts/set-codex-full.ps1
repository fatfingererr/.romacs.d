$ErrorActionPreference = 'Stop'

$configDir = if ($env:CODEX_HOME) {
    $env:CODEX_HOME
} else {
    Join-Path $env:USERPROFILE '.codex'
}

New-Item -ItemType Directory -Path $configDir -Force | Out-Null
$configPath = Join-Path $configDir 'config.toml'

$configText = ''
if (Test-Path -LiteralPath $configPath) {
    $backupPath = "$configPath.bak-$([guid]::NewGuid().ToString('N'))"
    Copy-Item -LiteralPath $configPath -Destination $backupPath
    $configText = [System.IO.File]::ReadAllText($configPath)
    Write-Output "Backup: $backupPath"
}

$parts = $configText -split '(?m)(?=^[ \t]*\[)', 2
$root = $parts[0] -replace '(?m)^[ \t]*(?:"(?:sandbox_mode|approval_policy|default_permissions)"|''(?:sandbox_mode|approval_policy|default_permissions)''|sandbox_mode|approval_policy|default_permissions)[ \t]*=[^\r\n]*(?:\r?\n|$)', ''
$tables = if ($parts.Count -gt 1) { $parts[1] } else { '' }

$defaults = @'
sandbox_mode = "danger-full-access"
approval_policy = "never"

'@

[System.IO.File]::WriteAllText(
    $configPath,
    $defaults + "`r`n" + $root + $tables,
    [System.Text.UTF8Encoding]::new($false)
)
Write-Output "Updated: $configPath"
