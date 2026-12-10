<#
    Installs Notara for the current user. No administrator rights needed.

    From a downloaded copy:
        powershell -ExecutionPolicy Bypass -File .\install.ps1

    Straight from GitHub (downloads and verifies the latest release):
        irm https://raw.githubusercontent.com/0x7839332f/Notara/main/install.ps1 | iex

    Options: -NoStartup (don't start with Windows), -NoLaunch (don't open Notara afterwards)
#>
param([switch]$NoStartup, [switch]$NoLaunch)

$ErrorActionPreference = 'Stop'
$repo   = '0x7839332f/Notara'
$target = Join-Path $env:LOCALAPPDATA 'Programs\Notara'
$files  = 'Notara.ps1', 'Notara.vbs', 'install.ps1', 'uninstall.ps1', 'LICENSE', 'locales', 'assets\notara.ico'

function Write-Step($text) { Write-Host "  > $text" -ForegroundColor DarkGray }

Write-Host ''
Write-Host '  Notara installer' -ForegroundColor Yellow

# ---- 1. find the files: next to this script, or download the latest release
$source = $null; $temp = $null
if ($PSScriptRoot -and (Test-Path (Join-Path $PSScriptRoot 'Notara.ps1'))) {
    $source = $PSScriptRoot
} else {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $wc = New-Object Net.WebClient
    $wc.Headers['User-Agent'] = 'Notara-Installer'
    Write-Step 'Looking up the latest release'
    $rel = $wc.DownloadString("https://api.github.com/repos/$repo/releases/latest") | ConvertFrom-Json
    $zip = @($rel.assets) | Where-Object { $_.name -like 'notara-*.zip' } | Select-Object -First 1
    $sha = @($rel.assets) | Where-Object { $_.name -eq "$($zip.name).sha256" } | Select-Object -First 1
    if (-not $zip -or -not $sha) { throw 'The latest release has no Notara package.' }

    $temp = Join-Path $env:TEMP ('notara-install-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp | Out-Null
    $zipPath = Join-Path $temp $zip.name
    Write-Step "Downloading $($zip.name)"
    $wc.Headers['User-Agent'] = 'Notara-Installer'
    $wc.DownloadFile($zip.browser_download_url, $zipPath)
    $expected = ($wc.DownloadString($sha.browser_download_url).Trim() -split '\s+')[0].ToLowerInvariant()
    $actual = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $expected) { throw 'Checksum mismatch - the download is incomplete or has been tampered with.' }
    Write-Step 'Checksum OK'

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zipPath, (Join-Path $temp 'files'))
    $source = (Get-ChildItem (Join-Path $temp 'files') -Recurse -Filter 'Notara.ps1' | Select-Object -First 1).DirectoryName
}

# ---- 2. stop a running copy
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*\Notara.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

# ---- 3. copy
Write-Step "Installing to $target"
New-Item -ItemType Directory -Force -Path $target, (Join-Path $target 'assets') | Out-Null
foreach ($f in $files) {
    $from = Join-Path $source $f
    $to   = Join-Path $target $f
    if (Test-Path $from -PathType Container) {
        New-Item -ItemType Directory -Force -Path $to | Out-Null
        Copy-Item -Path (Join-Path $from '*') -Destination $to -Recurse -Force
    } elseif (Test-Path $from) {
        Copy-Item -LiteralPath $from -Destination $to -Force
    }
}
Get-ChildItem $target -Recurse -File | Unblock-File

# ---- 4. shortcuts
$shell = New-Object -ComObject WScript.Shell
function New-Shortcut($path, $arguments) {
    $s = $shell.CreateShortcut($path)
    $s.TargetPath       = Join-Path $env:WINDIR 'System32\wscript.exe'
    $s.Arguments        = ("`"$target\Notara.vbs`" $arguments").Trim()
    $s.WorkingDirectory = $target
    $s.IconLocation     = "$target\assets\notara.ico,0"
    $s.Description      = 'Notara - quick notes'
    $s.Save()
}
New-Shortcut (Join-Path ([Environment]::GetFolderPath('Programs')) 'Notara.lnk') ''
Write-Step 'Start menu shortcut created'
$startupLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'Notara.lnk'
if ($NoStartup) { Remove-Item $startupLink -ErrorAction SilentlyContinue }
else { New-Shortcut $startupLink '-Startup'; Write-Step 'Notara will start with Windows' }

if ($temp) { Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue }

# ---- 5. launch
if (-not $NoLaunch) { Start-Process (Join-Path ([Environment]::GetFolderPath('Programs')) 'Notara.lnk') }

Write-Host ''
Write-Host '  Done! Press Ctrl+Enter anywhere to jot a note.' -ForegroundColor Green
Write-Host ''
