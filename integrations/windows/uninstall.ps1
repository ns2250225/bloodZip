[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:LOCALAPPDATA 'Programs\BloodZip'),
    [switch]$KeepFiles
)

$ErrorActionPreference = 'Stop'
$classes = 'HKCU:\Software\Classes'

function Remove-RegTree {
    param([string]$Path)
    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
}

foreach ($extension in @('.7z', '.zip', '.tar', '.xz', '.gz', '.001')) {
    Remove-RegTree (Join-Path $classes "SystemFileAssociations\$extension\shell\BloodZip.ExtractHere")
    Remove-RegTree (Join-Path $classes "SystemFileAssociations\$extension\shell\BloodZip.ExtractToFolder")
    Remove-RegTree (Join-Path $classes "SystemFileAssociations\$extension\shell\BloodZip.Open")
}

foreach ($extension in @('.7z', '.zip', '.tar', '.xz', '.gz')) {
    $extensionKey = Join-Path $classes $extension
    if (Test-Path -LiteralPath $extensionKey) {
        try {
            $current = (Get-ItemProperty -LiteralPath $extensionKey -Name '(default)' -ErrorAction SilentlyContinue).'(default)'
            if ($current -eq 'BloodZip.Archive') {
                Remove-ItemProperty -LiteralPath $extensionKey -Name '(default)' -ErrorAction SilentlyContinue
            }
            Remove-ItemProperty -LiteralPath (Join-Path $extensionKey 'OpenWithProgids') -Name 'BloodZip.Archive' -ErrorAction SilentlyContinue
        } catch {}
    }
}

foreach ($verb in @('BloodZip.Compress7z', 'BloodZip.Compresszip', 'BloodZip.AddToArchive', 'BloodZip.Open')) {
    Remove-RegTree (Join-Path $classes "*\shell\$verb")
    Remove-RegTree (Join-Path $classes "Directory\shell\$verb")
}
Remove-RegTree (Join-Path $classes 'Directory\Background\shell\BloodZip.Compress7z')
Remove-RegTree (Join-Path $classes 'Directory\Background\shell\BloodZip.Compresszip')
Remove-RegTree (Join-Path $classes 'Directory\Background\shell\BloodZip.AddToArchive')
Remove-RegTree (Join-Path $classes 'BloodZip.Archive')

if (-not $KeepFiles -and (Test-Path -LiteralPath $InstallDir)) {
    $marker = Join-Path $InstallDir 'bloodzip-context.ps1'
    if (Test-Path -LiteralPath $marker) {
        Remove-Item -LiteralPath $InstallDir -Recurse -Force
        Write-Host "Removed $InstallDir"
    } else {
        Write-Warning "Did not remove $InstallDir because the BloodZip marker file is missing."
    }
}
Write-Host 'BloodZip per-user context-menu entries removed.'
