[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\BloodZip'),
    [switch]$Associate
)

$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot

foreach ($name in @('bloodzip.exe', 'bloodzip-gui.exe', 'bloodzip-context.ps1', 'uninstall.ps1')) {
    $source = Join-Path $here $name
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "Missing required file: $source. Extract the complete BloodZip Windows package first."
    }
}

New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
foreach ($name in @('bloodzip.exe', 'bloodzip-gui.exe', 'bloodzip-context.ps1', 'uninstall.ps1')) {
    Copy-Item -LiteralPath (Join-Path $here $name) -Destination (Join-Path $InstallDir $name) -Force
}

function Set-RegDefault {
    param([string]$Key, [string]$Value)
    if (-not (Test-Path -LiteralPath $Key)) { New-Item -Path $Key -Force | Out-Null }
    Set-ItemProperty -LiteralPath $Key -Name '(default)' -Value $Value
}

function Set-BloodZipVerb {
    param([string]$ParentKey, [string]$VerbKey, [string]$Label, [string]$HelperAction, [string]$ArgumentToken)
    $key = Join-Path $ParentKey $VerbKey
    Set-RegDefault -Key $key -Value $Label
    Set-ItemProperty -LiteralPath $key -Name 'MultiSelectModel' -Value 'Single'
    $command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script:helper`" -Action $HelperAction -Path `"$ArgumentToken`""
    Set-RegDefault -Key (Join-Path $key 'command') -Value $command
}

function Set-BloodZipGuiVerb {
    param([string]$ParentKey, [string]$VerbKey, [string]$Label, [string]$ArgumentToken)
    $key = Join-Path $ParentKey $VerbKey
    Set-RegDefault -Key $key -Value $Label
    Set-ItemProperty -LiteralPath $key -Name 'MultiSelectModel' -Value 'Single'
    Set-RegDefault -Key (Join-Path $key 'command') -Value "`"$script:gui`" --add-to-archive `"$ArgumentToken`""
}

$script:helper = Join-Path $InstallDir 'bloodzip-context.ps1'
$script:gui = Join-Path $InstallDir 'bloodzip-gui.exe'
$gui = $script:gui
$classes = 'HKCU:\Software\Classes'

# Archive-only extraction verbs. SystemFileAssociations keys apply regardless of which app owns the
# file association, and do not overwrite the user's default archive application.
foreach ($extension in @('.7z', '.zip', '.tar', '.xz', '.gz', '.001')) {
    $parent = Join-Path $classes "SystemFileAssociations\$extension\shell"
    Set-BloodZipVerb -ParentKey $parent -VerbKey 'BloodZip.ExtractHere' -Label 'Extract Here with BloodZip' `
        -HelperAction 'ExtractHere' -ArgumentToken '%1'
    Set-BloodZipVerb -ParentKey $parent -VerbKey 'BloodZip.ExtractToFolder' -Label 'Extract to Folder with BloodZip' `
        -HelperAction 'ExtractToFolder' -ArgumentToken '%1'
    Set-RegDefault -Key (Join-Path $classes "SystemFileAssociations\$extension\shell\BloodZip.Open") -Value 'Open with BloodZip'
    Set-ItemProperty -LiteralPath (Join-Path $classes "SystemFileAssociations\$extension\shell\BloodZip.Open") -Name 'MultiSelectModel' -Value 'Single'
    Set-RegDefault -Key (Join-Path $classes "SystemFileAssociations\$extension\shell\BloodZip.Open\command") -Value "`"$gui`" `"%1`""
}

# Compress files and folders. The static registry verbs are intentionally single-selection verbs;
# Explorer's multi-selection menu needs a signed COM IExplorerCommand shell extension, which this
# package does not install.
foreach ($flavor in @(
    @{ Name = '7z'; Label = 'Compress to 7z with BloodZip'; Zip = $false },
    @{ Name = 'zip'; Label = 'Compress to ZIP with BloodZip'; Zip = $true }
)) {
    $action = if ($flavor.Zip) { 'CompressZip' } else { 'Compress7z' }
    $verb = "BloodZip.Compress$($flavor.Name)"
    Set-BloodZipVerb -ParentKey (Join-Path $classes '*\shell') -VerbKey $verb -Label $flavor.Label `
        -HelperAction $action -ArgumentToken '%1'
    Set-BloodZipVerb -ParentKey (Join-Path $classes 'Directory\shell') -VerbKey $verb -Label $flavor.Label `
        -HelperAction $action -ArgumentToken '%1'
    Set-BloodZipVerb -ParentKey (Join-Path $classes 'Directory\Background\shell') -VerbKey $verb `
        -Label "Compress Current Folder to $($flavor.Name) with BloodZip" -HelperAction $action -ArgumentToken '%V'
}

# Opens the GUI Add dialog (name, format, 7z AES-256 password, encrypted header, split volume size).
Set-BloodZipGuiVerb -ParentKey (Join-Path $classes '*\shell') -VerbKey 'BloodZip.AddToArchive' `
    -Label 'Add to Archive with BloodZip...' -ArgumentToken '%1'
Set-BloodZipGuiVerb -ParentKey (Join-Path $classes 'Directory\shell') -VerbKey 'BloodZip.AddToArchive' `
    -Label 'Add to Archive with BloodZip...' -ArgumentToken '%1'
Set-BloodZipGuiVerb -ParentKey (Join-Path $classes 'Directory\Background\shell') -VerbKey 'BloodZip.AddToArchive' `
    -Label 'Add Current Folder to Archive with BloodZip...' -ArgumentToken '%V'

Set-RegDefault -Key (Join-Path $classes '*\shell\BloodZip.Open') -Value 'Open with BloodZip'
Set-ItemProperty -LiteralPath (Join-Path $classes '*\shell\BloodZip.Open') -Name 'MultiSelectModel' -Value 'Single'
Set-RegDefault -Key (Join-Path $classes '*\shell\BloodZip.Open\command') -Value "`"$gui`" `"%1`""
Set-RegDefault -Key (Join-Path $classes 'Directory\shell\BloodZip.Open') -Value 'Open with BloodZip'
Set-ItemProperty -LiteralPath (Join-Path $classes 'Directory\shell\BloodZip.Open') -Name 'MultiSelectModel' -Value 'Single'
Set-RegDefault -Key (Join-Path $classes 'Directory\shell\BloodZip.Open\command') -Value "`"$gui`" `"%1`""

if ($Associate) {
    Set-RegDefault -Key (Join-Path $classes 'BloodZip.Archive') -Value 'BloodZip Archive'
    Set-RegDefault -Key (Join-Path $classes 'BloodZip.Archive\DefaultIcon') -Value "$gui,0"
    Set-RegDefault -Key (Join-Path $classes 'BloodZip.Archive\shell\open') -Value '&Open'
    Set-RegDefault -Key (Join-Path $classes 'BloodZip.Archive\shell\open\command') -Value "`"$gui`" `"%1`""
    foreach ($extension in @('.7z', '.zip', '.tar', '.xz', '.gz')) {
        Set-RegDefault -Key (Join-Path $classes $extension) -Value 'BloodZip.Archive'
        New-Item -Path (Join-Path $classes "$extension\OpenWithProgids") -Force | Out-Null
        Set-ItemProperty -LiteralPath (Join-Path $classes "$extension\OpenWithProgids") -Name 'BloodZip.Archive' -Value ''
    }
}

Write-Host "BloodZip installed to $InstallDir"
Write-Host 'Registered per-user Explorer context-menu entries:'
Write-Host '  Extract Here / Extract to Folder (for .7z, .zip, .tar, .xz, .gz and their .001 split volumes)'
Write-Host '  Compress to 7z / Compress to ZIP (file, folder, folder background; single selection)'
Write-Host '  Add to Archive (opens the BloodZip dialog for format, split volumes and 7z encryption/header options)'
Write-Host '  Open with BloodZip (single selection)'
Write-Host 'Windows 11 shows classic registry verbs under "Show more options".'
if ($Associate) {
    Write-Host 'Registered the BloodZip.Archive ProgID and OpenWithProgids. Windows may still ask you to confirm the default app.'
} else {
    Write-Host 'Run with -Associate to also register the BloodZip archive ProgID and Open With entries.'
}
Write-Host "Uninstall with: powershell -ExecutionPolicy Bypass -File `"$InstallDir\uninstall.ps1`""
