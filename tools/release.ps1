<#
    Publishes a new Notara version that every installed copy can update to from inside the app.

    1. Bump $AppVersion in Notara.ps1 (for example '1.0.0' -> '1.1.0') and commit it.
    2. Run:  powershell -ExecutionPolicy Bypass -File .\tools\release.ps1 -Notes "What changed"

    The script builds dist\notara-<version>.zip plus a .sha256 checksum, pushes the
    commit, and creates the GitHub release v<version> with both files attached.
    Running copies of Notara notice it within a few hours (or via "Check for updates").
#>
param(
    [string]$Notes = '',
    [switch]$DryRun     # only build the package, don't publish
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

$version = [regex]::Match((Get-Content -Raw 'Notara.ps1'), "\`$AppVersion\s*=\s*'([^']+)'").Groups[1].Value
if (-not $version) { throw 'Could not read $AppVersion from Notara.ps1' }
$tag = "v$version"
Write-Host "Releasing Notara $version" -ForegroundColor Yellow

if (-not $DryRun) {
    if (git status --porcelain) { throw 'You have uncommitted changes. Commit them first.' }
    if (git tag --list $tag) { throw "Tag $tag already exists. Bump `$AppVersion in Notara.ps1 first." }
}

# ---- build the package (forward slashes inside the zip so every tool can read it)
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
$zipName = "notara-$version.zip"
$zipPath = Join-Path $dist $zipName
Remove-Item $zipPath, "$zipPath.sha256" -ErrorAction SilentlyContinue

$include = @('Notara.ps1', 'Notara.vbs', 'install.ps1', 'uninstall.ps1', 'LICENSE', 'README.md', 'assets\notara.ico') +
           @(Get-ChildItem 'locales' -Filter *.json | ForEach-Object { "locales\$($_.Name)" })

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::Open($zipPath, 'Create')
foreach ($f in $include) {
    [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $root $f), ("notara/" + $f.Replace('\', '/')))
}
$zip.Dispose()

$hash = (Get-FileHash $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$zipPath.sha256", "$hash  $zipName`n")
Write-Host "Built $zipName ($hash)"
if ($DryRun) { return }

# ---- publish
git push
if ($LASTEXITCODE -ne 0) { throw 'git push failed. If git asks for a password, run "gh auth setup-git" once and try again.' }
$ghArgs = @('release', 'create', $tag, $zipPath, "$zipPath.sha256", '--title', "Notara $version")
if ($Notes) { $ghArgs += @('--notes', $Notes) } else { $ghArgs += '--generate-notes' }
gh @ghArgs
Write-Host "Published $tag - installed copies will offer the update." -ForegroundColor Green
