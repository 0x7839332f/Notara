<#
    Removes Notara. Your notes are kept unless you pass -RemoveData.

        powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\Notara\uninstall.ps1"
#>
param([switch]$RemoveData)

$target = Join-Path $env:LOCALAPPDATA 'Programs\Notara'
$data   = Join-Path $env:APPDATA 'Notara'

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*\Notara.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 500

Remove-Item (Join-Path ([Environment]::GetFolderPath('Programs')) 'Notara.lnk') -ErrorAction SilentlyContinue
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'Notara.lnk') -ErrorAction SilentlyContinue
Remove-Item $target -Recurse -Force -ErrorAction SilentlyContinue

if ($RemoveData) {
    Remove-Item $data -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host 'Notara and all notes were removed.'
} else {
    Write-Host "Notara was removed. Your notes are still in $data"
}
