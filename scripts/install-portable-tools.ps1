[CmdletBinding()]
param([switch]$DryRun)

$ErrorActionPreference = 'Stop'
$bin = Join-Path (Split-Path -Parent $PSScriptRoot) 'bin'

function Get-VerifiedAsset([string]$Url, [string]$Destination, [string]$Sha256) {
    Write-Host "Downloading $Url"
    curl.exe --fail --location --silent --show-error --connect-timeout 15 --max-time 600 --retry 2 --output $Destination $Url
    if ($LASTEXITCODE -ne 0) {
        throw "Download failed (curl exit ${LASTEXITCODE}): $Url. Check the network or update the pinned URL and checksum in scripts/install-portable-tools.ps1, then rerun install.ps1."
    }
    if ($Sha256 -and (Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash -ne $Sha256) {
        throw "SHA-256 mismatch: $Url. Verify the release and checksum in scripts/install-portable-tools.ps1 before retrying."
    }
}

function Expand-ToolArchive([string]$Archive, [string]$Destination, [string[]]$Entries) {
    tar.exe -xf $Archive -C $Destination @Entries
    if ($LASTEXITCODE -ne 0) { throw "Could not extract $Archive (tar exit $LASTEXITCODE)." }
}

function Install-Clangd([string]$Stage, [string]$Payload) {
    $archive = Join-Path $Stage 'clangd.zip'
    Get-VerifiedAsset 'https://github.com/clangd/clangd/releases/download/23.1.0/clangd-windows-23.1.0.zip' $archive '23412A240756A162E7B98A282F36AA2A23A88DB5CE16A0CBC4FEF7253768C810'
    Expand-ToolArchive $archive $Stage
    Copy-Item -LiteralPath "$Stage/clangd_23.1.0/bin","$Stage/clangd_23.1.0/lib","$Stage/clangd_23.1.0/LICENSE.TXT" -Destination $Payload -Recurse
}

function Install-Etags([string]$Stage, [string]$Payload) {
    $archive = Join-Path $Stage 'emacs.zip'
    $sha256 = '414D3A1A21147AF257EBD98BDD15976FDCB5ED0563F6DE89F76D4A4B5DAD9C72'
    try {
        Get-VerifiedAsset 'https://ftp.gnu.org/gnu/emacs/windows/emacs-30/emacs-30.2.zip' $archive $sha256
    } catch {
        Write-Warning "$($_.Exception.Message) Trying the GNU mirror."
        Get-VerifiedAsset 'https://ftpmirror.gnu.org/emacs/windows/emacs-30/emacs-30.2.zip' $archive $sha256
    }
    Expand-ToolArchive $archive $Stage @('bin/etags.exe', 'share/emacs/30.2/etc/COPYING', 'share/emacs/30.2/etc/ETAGS.README')
    Copy-Item -LiteralPath "$Stage/bin/etags.exe","$Stage/share/emacs/30.2/etc/COPYING","$Stage/share/emacs/30.2/etc/ETAGS.README" -Destination $Payload
}

function Install-Hunspell([string]$Stage, [string]$Payload) {
    $archive = Join-Path $Stage 'hunspell.7z'
    Get-VerifiedAsset 'https://github.com/iquiw/hunspell-binary/releases/download/v1.7.3/hunspell-v1.7.3.7z' $archive 'B2BBDB6DC13A99B099B1EFEF966BE6BADCA4D197E8AB0537E2F07A645AA9562F'
    Expand-ToolArchive $archive $Stage
    $runtime = Get-ChildItem -LiteralPath "$Stage/Hunspell/bin" -Filter '*.dll' -File
    Copy-Item -LiteralPath (@("$Stage/Hunspell/bin/hunspell.exe") + $runtime.FullName) -Destination $Payload

    $dictionary = 'https://raw.githubusercontent.com/LibreOffice/dictionaries/79195b017e6d70151337856c59e7d13d311d6630/en'
    $dictionaryDirectory = Join-Path $Payload 'dictionaries'
    New-Item -ItemType Directory -Path $dictionaryDirectory | Out-Null
    Get-VerifiedAsset "$dictionary/en_US.aff" "$dictionaryDirectory/en_US.aff" 'E746C882DD6F303C2C46E7452804B9201115A6942CFEB15F18F8EDF774D2E24E'
    Get-VerifiedAsset "$dictionary/en_US.dic" "$dictionaryDirectory/en_US.dic" 'F0B1A234BD178BDD01875B2A392A9647F888B8FE879F79C52AAE62C2759B3647'
    Get-VerifiedAsset "$dictionary/README_en_US.txt" "$dictionaryDirectory/README_en_US.txt" '168B4C01CB841F766A72F310B065C04D09CFF46376C37A81D799593CE751C371'

    $source = 'https://raw.githubusercontent.com/hunspell/hunspell/c5f98152a274e25b5101104bef632b83a0cc9'
    $licenses = Join-Path $Payload 'licenses'
    New-Item -ItemType Directory -Path $licenses | Out-Null
    foreach ($name in @('COPYING', 'COPYING.LESSER', 'COPYING.MPL', 'license.hunspell', 'license.myspell')) {
        Get-VerifiedAsset "$source/$name" "$licenses/$name"
    }
}

function Test-ToolFiles([string]$Destination, [string[]]$Files) {
    foreach ($file in $Files) {
        if (-not (Test-Path -LiteralPath (Join-Path $Destination $file) -PathType Leaf)) { return $false }
    }
    return $true
}

$tools = @(
    @{ Name = 'clangd'; Version = '23.1.0'; Install = 'Install-Clangd'; Files = @('bin/clangd.exe', 'lib/clang/23/include/stddef.h', 'LICENSE.TXT') }
    @{ Name = 'etags'; Version = '30.2'; Install = 'Install-Etags'; Files = @('etags.exe', 'COPYING', 'ETAGS.README') }
    @{
        Name = 'hunspell'; Version = '1.7.3'; Install = 'Install-Hunspell'
        Files = @('hunspell.exe', 'libgcc_s_seh-1.dll', 'libhunspell-1.7-0.dll', 'libiconv-2.dll', 'libintl-8.dll',
                  'libstdc++-6.dll', 'libwinpthread-1.dll', 'dictionaries/en_US.aff', 'dictionaries/en_US.dic',
                  'dictionaries/README_en_US.txt', 'licenses/COPYING', 'licenses/COPYING.LESSER',
                  'licenses/COPYING.MPL', 'licenses/license.hunspell', 'licenses/license.myspell')
    }
)

foreach ($tool in $tools) {
    $destination = Join-Path $bin $tool.Name
    $versionFile = Join-Path $destination '.romacs-version'
    if ((Test-ToolFiles $destination $tool.Files) -and
        (Test-Path -LiteralPath $versionFile -PathType Leaf) -and
        ([string](Get-Content -LiteralPath $versionFile -Raw)).Trim() -eq $tool.Version) {
        Write-Host "$($tool.Name) $($tool.Version) is already installed."
        continue
    }
    if ($DryRun) {
        Write-Host "Would download and install $($tool.Name) $($tool.Version) to $destination"
        continue
    }
    foreach ($program in @('curl.exe', 'tar.exe')) {
        if (-not (Get-Command $program -CommandType Application -ErrorAction SilentlyContinue)) {
            throw "Windows $program is required to install the portable tools."
        }
    }
    $stage = Join-Path $bin ('.install-' + [guid]::NewGuid().ToString('N'))
    $payload = Join-Path $stage 'payload'
    New-Item -ItemType Directory -Path $payload -Force | Out-Null
    try {
        $install = $tool.Install
        & $install $stage $payload
        if (-not (Test-ToolFiles $payload $tool.Files)) { throw 'The extracted release is incomplete.' }
        New-Item -ItemType Directory -Force -Path $destination | Out-Null
        Get-ChildItem -LiteralPath $payload -Force | Copy-Item -Destination $destination -Recurse -Force
        Set-Content -LiteralPath $versionFile -Value $tool.Version -Encoding Ascii
        Write-Host "Installed $($tool.Name) $($tool.Version) to $destination"
    } catch {
        throw "Could not install $($tool.Name) $($tool.Version). $($_.Exception.Message)"
    } finally {
        $resolvedStage = (Resolve-Path -LiteralPath $stage -ErrorAction SilentlyContinue).Path
        $resolvedBin = (Resolve-Path -LiteralPath $bin).Path
        if ($resolvedStage -and (Split-Path -Parent $resolvedStage) -eq $resolvedBin -and
            (Split-Path -Leaf $resolvedStage) -match '^\.install-[0-9a-f]{32}$') {
            Remove-Item -LiteralPath $resolvedStage -Recurse -Force
        }
    }
}
