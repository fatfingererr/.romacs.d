param(
    [Parameter(Mandatory = $true)]
    [string] $Editor
)

$ErrorActionPreference = 'Stop'
$editorPath = (Get-Item -LiteralPath $Editor).FullName
$logDirectory = Join-Path $env:LOCALAPPDATA 'romacs\exit-reports'
New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
$run = '{0}-{1}-{2}' -f [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmssfff'), $PID, [guid]::NewGuid().ToString('N')
$log = Join-Path $logDirectory "$run.log"
$status = Join-Path $logDirectory "$run.status"

# Redirect at process launch so diagnostics survive a Romacs evaluator failure.
# Start-Process with separate files preserves the native output bytes.
$stdout = Join-Path $logDirectory "$run.stdout"
$process = Start-Process -FilePath $editorPath -ArgumentList '--loadup' -RedirectStandardError $log -RedirectStandardOutput $stdout -WindowStyle Normal -PassThru
$null = $process.Handle
$process.WaitForExit()
$code = $process.ExitCode
if ($code -ne 0) {
    Set-Content -LiteralPath "$status.tmp" -Value $code -Encoding Ascii
    Move-Item -LiteralPath "$status.tmp" -Destination $status
} else {
    Remove-Item -LiteralPath $log, $stdout
}
exit $code
