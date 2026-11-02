# Script to create multi-resolution Windows .ico file for TaDa
Add-Type -AssemblyName System.Drawing

# Source the Render-AppIcon function from build_app_icons.ps1
. "$PSScriptRoot\build_app_icons.ps1"

function Convert-PngsToIco([string[]]$pngPaths, [string]$icoPath) {
    $fs = [System.IO.File]::Create($icoPath)
    $bw = New-Object System.IO.BinaryWriter $fs

    # ICONDIR structure
    # Reserved (2 bytes) = 0
    # Type (2 bytes) = 1 (Icon)
    # Count (2 bytes) = number of images
    $bw.Write([uint16]0)
    $bw.Write([uint16]1)
    $bw.Write([uint16]$pngPaths.Count)

    $offset = 6 + (16 * $pngPaths.Count)
    $pngDataList = @()

    foreach ($pngPath in $pngPaths) {
        $bmp = [System.Drawing.Bitmap]::FromFile($pngPath)
        $w = $bmp.Width
        $h = $bmp.Height
        $bmp.Dispose()

        $rawBytes = [System.IO.File]::ReadAllBytes($pngPath)
        $pngDataList += ,$rawBytes

        # ICONDIRENTRY structure (16 bytes)
        # Width (1 byte, 0 = 256)
        # Height (1 byte, 0 = 256)
        # ColorCount (1 byte) = 0
        # Reserved (1 byte) = 0
        # Planes (2 bytes) = 1
        # BitCount (2 bytes) = 32
        # BytesInRes (4 bytes) = length of image data
        # ImageOffset (4 bytes) = offset from start of file
        $bw.Write([byte]$(if ($w -ge 256) { 0 } else { $w }))
        $bw.Write([byte]$(if ($h -ge 256) { 0 } else { $h }))
        $bw.Write([byte]0)
        $bw.Write([byte]0)
        $bw.Write([uint16]1)
        $bw.Write([uint16]32)
        $bw.Write([uint32]$rawBytes.Length)
        $bw.Write([uint32]$offset)

        $offset += $rawBytes.Length
    }

    # Write actual image data (PNG format is standard for Windows Vista/7/8/10/11 icon entries)
    foreach ($data in $pngDataList) {
        $bw.Write($data)
    }

    $bw.Flush()
    $bw.Close()
    $fs.Close()
}

$tempDir = Join-Path $PSScriptRoot "temp_ico"
if (-not (Test-Path $tempDir)) {
    New-Item -ItemType Directory -Path $tempDir | Out-Null
}

$sizes = @(256, 128, 64, 48, 32, 16)
$tempPngs = @()

try {
    foreach ($sz in $sizes) {
        $p = Join-Path $tempDir "icon_${sz}.png"
        Render-AppIcon -Size $sz -IsRound $false -IsAdaptiveForeground $false -OutputFile $p
        $tempPngs += $p
    }

    $outIco = "C:\Users\HP\projects\TaDa\windows\runner\resources\app_icon.ico"
    Convert-PngsToIco -pngPaths $tempPngs -icoPath $outIco
    Write-Host "Successfully generated Windows app_icon.ico at $outIco"
}
finally {
    if (Test-Path $tempDir) {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
