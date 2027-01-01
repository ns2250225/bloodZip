[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('ExtractHere', 'ExtractToFolder', 'Compress7z', 'CompressZip')]
    [string]$Action,
    [Parameter(Mandatory = $true)]
    [string]$Path
)

$ErrorActionPreference = 'Stop'
$cli = Join-Path $PSScriptRoot 'bloodzip.exe'

function Show-BloodZipError {
    param([string]$Message)
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show(
            $Message,
            'BloodZip',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        )
    } catch {
        Write-Error $Message
    }
}

if (-not (Test-Path -LiteralPath $cli -PathType Leaf)) {
    Show-BloodZipError "bloodzip.exe was not found next to the context-menu helper."
    exit 1
}

try {
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "The selected path does not exist: $Path"
    }
    $item = Get-Item -LiteralPath $Path -Force
    $parent = Split-Path -Parent $Path

    if ($Action -eq 'ExtractHere') {
        $output = & $cli x $Path -o $parent 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw $output.Trim() }
    } elseif ($Action -eq 'ExtractToFolder') {
        if ($item.Name -match '(?i)\.7z\.\d{3,}$') {
            $base = $item.Name -replace '(?i)\.7z\.\d{3,}$', ''
        } else {
            $base = [IO.Path]::GetFileNameWithoutExtension($item.Name)
        }
        if ([string]::IsNullOrWhiteSpace($base)) { $base = 'extracted' }
        $destination = Join-Path $parent $base
        $output = & $cli x $Path -o $destination 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw $output.Trim() }
    } elseif ($Action -eq 'Compress7z' -or $Action -eq 'CompressZip') {
        $is7z = $Action -eq 'Compress7z'
        $extension = if ($is7z) { '.7z' } else { '.zip' }
        $flavor = if ($is7z) { '7z' } else { 'zip' }
        $base = if ($item.PSIsContainer) {
            $item.Name
        } else {
            [IO.Path]::GetFileNameWithoutExtension($item.Name)
        }
        if ([string]::IsNullOrWhiteSpace($base)) { $base = 'Archive' }
        $destination = Join-Path $parent ($base + $extension)
        if ($destination -ieq $Path) {
            $destination = Join-Path $parent ($base + '-archive' + $extension)
        }
        if (Test-Path -LiteralPath $destination) {
            throw "The output archive already exists: $destination"
        }
        $output = & $cli a $destination $Path "-t$flavor" '-mx=6' 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw $output.Trim() }
    }
} catch {
    Show-BloodZipError $_.Exception.Message
    exit 1
}
exit 0
