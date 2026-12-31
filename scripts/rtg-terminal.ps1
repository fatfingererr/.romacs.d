param(
    [Parameter(Mandatory = $true)]
    [string]$Program
)

# Set this terminal's VT palette before RTG enters the alternate screen.
$escape = [char]27
$bell = [char]7
$palette = @{
    2 = '#81C995' # green
    4 = '#87B7FF' # blue
    6 = '#79D5DD' # cyan
    7 = '#D6DEE8' # white
    8 = '#AAB5C3' # bright black, used for dim metadata
    15 = '#F2F5FA' # bright white, used for message text
}
[Console]::Write("${escape}]10;#E3EAF3${bell}")
foreach ($index in $palette.Keys) {
    [Console]::Write("${escape}]4;$index;$($palette[$index])${bell}")
}

& $Program
exit $LASTEXITCODE
