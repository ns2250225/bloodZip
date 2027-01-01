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

function Invoke-ExtractWithPrompt {
    param([string]$Archive, [string]$Destination)
    $output = & $cli x $Archive -o $Destination 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -and $output -match 'refusing to overwrite existing path') {
        Add-Type -AssemblyName System.Windows.Forms
        $answer = [System.Windows.Forms.MessageBox]::Show(
            "The destination already contains the same file name. Overwrite existing files with the archive contents? Choose No to keep existing files and stop extracting. Other files already extracted remain in place.",
            'BloodZip',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )
        if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
        $output = & $cli x $Archive -o $Destination -y 2>&1 | Out-String
    }
    if ($LASTEXITCODE -ne 0) { throw $output.Trim() }
}

try {
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "The selected path does not exist: $Path"
    }
    $item = Get-Item -LiteralPath $Path -Force
    $parent = Split-Path -Parent $Path

    if ($Action -eq 'ExtractHere') {
        Invoke-ExtractWithPrompt -Archive $Path -Destination $parent
    } elseif ($Action -eq 'ExtractToFolder') {
        if ($item.Name -match '\.\d{3,}$') {
            $base = $item.Name -replace '\.\d{3,}$', ''
            $base = [IO.Path]::GetFileNameWithoutExtension($base)
        } else {
            $base = [IO.Path]::GetFileNameWithoutExtension($item.Name)
        }
        if ([string]::IsNullOrWhiteSpace($base)) { $base = 'extracted' }
        $destination = Join-Path $parent $base
        Invoke-ExtractWithPrompt -Archive $Path -Destination $destination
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
