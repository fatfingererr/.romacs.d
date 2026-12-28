<#
.SYNOPSIS
    Install the Windows tools and make Romacs load this repository's init.el.

.DESCRIPTION
    Finds the init file Romacs reads, the way Romacs finds it:
      1. %XDG_CONFIG_HOME%\romacs\init.el, when XDG_CONFIG_HOME is an absolute path;
      2. else %HOME%\.config\romacs\init.el, when HOME is set;
      3. else %USERPROFILE%\.config\romacs\init.el (Romacs's HOME on Windows).

    If that file is missing, creates it with one line that loads this
    repository's init.el. If it exists, appends that line at the end.
    If the file already loads this repository's init.el, changes nothing,
    so running the script again is safe.

    Downloads and verifies the pinned portable tools under bin/.

.PARAMETER DryRun
    Print what would change without writing anything.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install.ps1

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\install.ps1 -DryRun
#>
[CmdletBinding()]
param([switch]$DryRun)

$ErrorActionPreference = 'Stop'

function Test-AbsolutePath([string]$Path) {
    # As Romacs reads XDG_CONFIG_HOME: a drive and a separator, or a UNC name.
    return $Path -match '^(?:[A-Za-z]:[\\/]|[\\/]{2})'
}

function Get-RomacsInitFile {
    $xdg = $env:XDG_CONFIG_HOME
    if ($xdg -and (Test-AbsolutePath $xdg)) { return Join-Path $xdg 'romacs\init.el' }
    $home_ = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
    if (-not $home_) { throw 'Neither HOME nor USERPROFILE is set: cannot find the Romacs init file.' }
    return Join-Path $home_ '.config\romacs\init.el'
}

function ConvertTo-LispPath([string]$Path) {
    # Forward slashes, as Lisp writes Windows file names.
    return ($Path -replace '\\', '/')
}

$repoInit = Join-Path $PSScriptRoot 'init.el'
if (-not (Test-Path -LiteralPath $repoInit -PathType Leaf)) {
    throw "No init.el beside this script: $repoInit"
}
& (Join-Path $PSScriptRoot 'scripts/install-portable-tools.ps1') -DryRun:$DryRun

$repoInitLisp = ConvertTo-LispPath ((Resolve-Path -LiteralPath $repoInit).Path)
$target = Get-RomacsInitFile
$loadLine = "(load `"$repoInitLisp`" nil t)"
$comment = ';; Load the git-managed configuration (added by .romacs.d/install.ps1).'
$utf8 = New-Object System.Text.UTF8Encoding($false)

Write-Host "Romacs init file: $target"
Write-Host "Loads:            $repoInitLisp"

if (Test-Path -LiteralPath $target -PathType Leaf) {
    $text = [System.IO.File]::ReadAllText($target, $utf8)
    if ($text.IndexOf($repoInitLisp, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
        Write-Host 'The init file already loads this configuration. Reload or restart Romacs to use the tools.'
        return
    }
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lead = if ($text.Length -eq 0) { '' } elseif ($text.EndsWith("`n")) { $nl } else { $nl + $nl }
    $addition = $lead + $comment + $nl + $loadLine + $nl
    if ($DryRun) { Write-Host "Would append:$nl$addition"; return }
    [System.IO.File]::AppendAllText($target, $addition, $utf8)
    Write-Host 'Appended the load line.'
} else {
    $content = ";;; init.el --- Load the git-managed Romacs configuration  -*- lexical-binding: t; -*-`n`n" +
               $comment + "`n" + $loadLine + "`n"
    if ($DryRun) { Write-Host "Would create:`n$content"; return }
    $dir = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($target, $content, $utf8)
    Write-Host 'Created the init file.'
}
Write-Host 'Restart Romacs to load the configuration.'
