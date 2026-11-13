# Script to generate all Android APK launcher icons, adaptive icons, and web icons
Add-Type -AssemblyName System.Drawing

function Create-RoundedRectPath([float]$x, [float]$y, [float]$width, [float]$height, [float]$radius) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $diameter = [Math]::Max(1.0, ($radius * 2.0))
    $rect = New-Object System.Drawing.RectangleF $x, $y, $diameter, $diameter

    $path.AddArc($rect, 180, 90)
    $rect.X = $x + $width - $diameter
    $path.AddArc($rect, 270, 90)
    $rect.Y = $y + $height - $diameter
    $path.AddArc($rect, 0, 90)
    $rect.X = $x
    $path.AddArc($rect, 90, 90)
    $path.CloseFigure()
    return $path
}

function Draw-JotArtwork([System.Drawing.Graphics]$g, [float]$centerX, [float]$centerY, [float]$targetSize) {
    # targetSize is the width/height of the artwork bounding box
    $scale = $targetSize / 720.0

    # Ambient emerald glow behind pad
    $glowPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $glowPath.AddEllipse(($centerX - 280.0 * $scale), ($centerY - 280.0 * $scale), (560.0 * $scale), (560.0 * $scale))
    $pbr = New-Object System.Drawing.Drawing2D.PathGradientBrush $glowPath
    $pbr.CenterColor = [System.Drawing.Color]::FromArgb(45, 16, 185, 129)
    $pbr.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 0, 0, 0))
    $g.FillPath($pbr, $glowPath)
    $pbr.Dispose()
    $glowPath.Dispose()

    # Notepad coordinates (centered slightly to the left to balance stylus on right)
    $padW = 440.0 * $scale
    $padH = 550.0 * $scale
    $padX = $centerX - ($padW / 2.0) - (25.0 * $scale)
    $padY = $centerY - ($padH / 2.0) - (10.0 * $scale)
    $padRadius = [Math]::Max(2.0, (36.0 * $scale))

    # 1. Soft paper drop shadow
    $shadowBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(85, 0, 0, 0))
    $shadowPath = Create-RoundedRectPath ($padX + [Math]::Max(1.0, 4.0 * $scale)) ($padY + [Math]::Max(2.0, 16.0 * $scale)) $padW $padH $padRadius
    $g.FillPath($shadowBrush, $shadowPath)
    $shadowPath.Dispose()
    $shadowBrush.Dispose()

    # 2. Paper gradient: Clean crisp white with subtle cool undertone
    $paperPath = Create-RoundedRectPath $padX $padY $padW $padH $padRadius
    $paperTop = [System.Drawing.Color]::FromArgb(255, 255, 255, 255)
    $paperBtm = [System.Drawing.Color]::FromArgb(255, 236, 239, 245)
    $paperBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF $padX, $padY), (New-Object System.Drawing.PointF $padX, ($padY + $padH)), $paperTop, $paperBtm
    $g.FillPath($paperBrush, $paperPath)
    $paperBrush.Dispose()

    # 3. Notepad top header binding strip (dark charcoal/zinc)
    $headerH = [Math]::Max(3.0, (82.0 * $scale))
    $headerPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $padRadius * 2.0
    $headerPath.AddArc($padX, $padY, $d, $d, 180, 90)
    $headerPath.AddArc(($padX + $padW - $d), $padY, $d, $d, 270, 90)
    $headerPath.AddLine(($padX + $padW), ($padY + $headerH), $padX, ($padY + $headerH))
    $headerPath.CloseFigure()

    $headerBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 24, 24, 30))
    $g.FillPath($headerBrush, $headerPath)
    $headerBrush.Dispose()
    $headerPath.Dispose()

    # 4. Header binding staples (3 silver metallic pill stitches)
    if ($scale -ge 0.08) {
        $stitchBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(180, 255, 255, 255))
        $stitchY = $padY + (33.0 * $scale)
        $stitchW = [Math]::Max(2.0, (40.0 * $scale))
        $stitchH = [Math]::Max(1.0, (13.0 * $scale))
        $sRadius = [Math]::Max(1.0, (6.5 * $scale))

        $st1 = Create-RoundedRectPath ($padX + 70.0 * $scale) $stitchY $stitchW $stitchH $sRadius
        $st2 = Create-RoundedRectPath ($padX + ($padW / 2.0) - ($stitchW / 2.0)) $stitchY $stitchW $stitchH $sRadius
        $st3 = Create-RoundedRectPath ($padX + $padW - 70.0 * $scale - $stitchW) $stitchY $stitchW $stitchH $sRadius
        $g.FillPath($stitchBrush, $st1)
        $g.FillPath($stitchBrush, $st2)
        $g.FillPath($stitchBrush, $st3)
        $st1.Dispose(); $st2.Dispose(); $st3.Dispose(); $stitchBrush.Dispose()
    }

    # 5. Scratchpad content lines (Rounded horizontal jot lines)
    $lineBrush1 = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 148, 163, 184)) # Slate 400
    $lineBrush2 = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 203, 213, 225)) # Slate 300

    $lineX = $padX + (48.0 * $scale)
    $lineR = [Math]::Max(1.0, (8.0 * $scale))
    $lineH = [Math]::Max(1.5, (17.0 * $scale))

    $l1 = Create-RoundedRectPath $lineX ($padY + 132.0 * $scale) (260.0 * $scale) $lineH $lineR
    $g.FillPath($lineBrush1, $l1)
    $l1.Dispose()

    $l2 = Create-RoundedRectPath $lineX ($padY + 190.0 * $scale) (300.0 * $scale) $lineH $lineR
    $g.FillPath($lineBrush2, $l2)
    $l2.Dispose()

    $l3 = Create-RoundedRectPath $lineX ($padY + 248.0 * $scale) (225.0 * $scale) $lineH $lineR
    $g.FillPath($lineBrush2, $l3)
    $l3.Dispose()

    $l4 = Create-RoundedRectPath $lineX ($padY + 306.0 * $scale) (165.0 * $scale) $lineH $lineR
    $g.FillPath($lineBrush2, $l4)
    $l4.Dispose()

    $lineBrush1.Dispose()
    $lineBrush2.Dispose()
    $paperPath.Dispose()

    # 6. Vibrant Emerald Checkmark (Signifying completed task / verified idea)
    $checkPenWidth = [Math]::Max(2.0, (28.0 * $scale))
    $checkPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 16, 185, 129)), $checkPenWidth
    $checkPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $checkPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $checkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round

    $ck1 = New-Object System.Drawing.PointF ($padX + 74.0 * $scale), ($padY + 415.0 * $scale)
    $ck2 = New-Object System.Drawing.PointF ($padX + 150.0 * $scale), ($padY + 475.0 * $scale)
    $ck3 = New-Object System.Drawing.PointF ($padX + 312.0 * $scale), ($padY + 348.0 * $scale)

    $ckPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $ckPath.AddLine($ck1, $ck2)
    $ckPath.AddLine($ck2, $ck3)
    $g.DrawPath($checkPen, $ckPath)
    $ckPath.Dispose()
    $checkPen.Dispose()

    # 7. Modern Stylus / Pen (Angled at 42 degrees, actively drawing)
    $tipX = $padX + (326.0 * $scale)
    $tipY = $padY + (338.0 * $scale)

    $state = $g.Save()
    $g.TranslateTransform($tipX, $tipY)
    $g.RotateTransform(42.0)

    # Stylus shadow
    $penShadowBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(70, 0, 0, 0))
    $penShadowRect = New-Object System.Drawing.RectangleF (-15.0 * $scale), (16.0 * $scale), (40.0 * $scale), (350.0 * $scale)
    $g.FillRectangle($penShadowBrush, $penShadowRect)
    $penShadowBrush.Dispose()

    # Stylus Emerald Nib
    $tipPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $tipPath.AddPolygon(@(
        (New-Object System.Drawing.PointF 0, 0),
        (New-Object System.Drawing.PointF (-18.0 * $scale), (52.0 * $scale)),
        (New-Object System.Drawing.PointF (18.0 * $scale), (52.0 * $scale))
    ))
    $tipBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 16, 185, 129))
    $g.FillPath($tipBrush, $tipPath)
    $tipBrush.Dispose()
    $tipPath.Dispose()

    # Metallic Grip Cone
    $gripPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $gripPath.AddPolygon(@(
        (New-Object System.Drawing.PointF (-18.0 * $scale), (52.0 * $scale)),
        (New-Object System.Drawing.PointF (-24.0 * $scale), (112.0 * $scale)),
        (New-Object System.Drawing.PointF (24.0 * $scale), (112.0 * $scale)),
        (New-Object System.Drawing.PointF (18.0 * $scale), (52.0 * $scale))
    ))
    $gripTop = [System.Drawing.Color]::FromArgb(255, 241, 245, 249)
    $gripBtm = [System.Drawing.Color]::FromArgb(255, 148, 163, 184)
    $gripBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF (-24.0 * $scale), (52.0 * $scale)), (New-Object System.Drawing.PointF (24.0 * $scale), (112.0 * $scale)), $gripTop, $gripBtm
    $g.FillPath($gripBrush, $gripPath)
    $gripBrush.Dispose()
    $gripPath.Dispose()

    # Emerald Accent Ring
    $ringRect = New-Object System.Drawing.RectangleF (-24.0 * $scale), (112.0 * $scale), (48.0 * $scale), (16.0 * $scale)
    $ringBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 34, 197, 94))
    $g.FillRectangle($ringBrush, $ringRect)
    $ringBrush.Dispose()

    # Titanium Pen Body
    $barrelPath = Create-RoundedRectPath (-24.0 * $scale) (128.0 * $scale) (48.0 * $scale) (290.0 * $scale) (14.0 * $scale)
    $barrelTop = [System.Drawing.Color]::FromArgb(255, 39, 39, 46)
    $barrelBtm = [System.Drawing.Color]::FromArgb(255, 18, 18, 22)
    $barrelBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF (-24.0 * $scale), (128.0 * $scale)), (New-Object System.Drawing.PointF (24.0 * $scale), (418.0 * $scale)), $barrelTop, $barrelBtm
    $g.FillPath($barrelBrush, $barrelPath)
    $barrelBrush.Dispose()

    # Barrel highlight streak
    $streakW = [Math]::Max(1.0, (3.5 * $scale))
    $penStreakPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(60, 255, 255, 255)), $streakW
    $g.DrawLine($penStreakPen, (-10.0 * $scale), (134.0 * $scale), (-10.0 * $scale), (395.0 * $scale))
    $penStreakPen.Dispose()
    $barrelPath.Dispose()

    $g.Restore($state)
}

function Render-AppIcon([int]$Size, [bool]$IsRound, [bool]$IsAdaptiveForeground, [string]$OutputFile) {
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $g.Clear([System.Drawing.Color]::Transparent)

    $cx = $Size / 2.0
    $cy = $Size / 2.0

    if ($IsAdaptiveForeground) {
        # Android Adaptive Foreground: Canvas is 108dp, safe area is central 66dp (~61% diameter)
        # Using 56% targetSize ensures full artwork and stylus remain safely within round/squircle masks
        $targetArtSize = $Size * 0.56
        Draw-JotArtwork $g $cx $cy $targetArtSize
    } else {
        # Full Legacy / Store / Web Icon
        $scale = $Size / 1024.0
        $padding = 24.0 * $scale
        $tileSize = $Size - ($padding * 2.0)

        $tilePath = New-Object System.Drawing.Drawing2D.GraphicsPath
        if ($IsRound) {
            $tilePath.AddEllipse($padding, $padding, $tileSize, $tileSize)
        } else {
            $radius = 216.0 * $scale
            $tilePath = Create-RoundedRectPath $padding $padding $tileSize $tileSize $radius
        }

        # Rich obsidian to deep charcoal background gradient
        $bgTop = [System.Drawing.Color]::FromArgb(255, 26, 26, 32)
        $bgBottom = [System.Drawing.Color]::FromArgb(255, 10, 10, 13)
        $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF 0, $padding), (New-Object System.Drawing.PointF 0, ($padding + $tileSize)), $bgTop, $bgBottom
        $g.FillPath($bgBrush, $tilePath)
        $bgBrush.Dispose()

        # Inset subtle border stroke
        $borderW = [Math]::Max(1.0, (4.0 * $scale))
        $borderPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 52, 52, 64)), $borderW
        $g.DrawPath($borderPen, $tilePath)
        $borderPen.Dispose()
        $tilePath.Dispose()

        # Draw Jot artwork
        $targetArtSize = $Size * 0.72
        Draw-JotArtwork $g $cx $cy $targetArtSize
    }

    $g.Dispose()

    $dir = Split-Path -Parent $OutputFile
    if ($dir -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }

    $bmp.Save($OutputFile, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Host "Wrote: $OutputFile ($Size x $Size)"
}

Write-Host "Generating Android launcher icons, adaptive icons, and web icons for Jot..."

# Android density maps
$densities = @{
    "mdpi" = @{ "legacy" = 48; "adaptive" = 108 };
    "hdpi" = @{ "legacy" = 72; "adaptive" = 162 };
    "xhdpi" = @{ "legacy" = 96; "adaptive" = 216 };
    "xxhdpi" = @{ "legacy" = 144; "adaptive" = 324 };
    "xxxhdpi" = @{ "legacy" = 192; "adaptive" = 432 };
}

foreach ($d in $densities.Keys) {
    $legSize = $densities[$d]["legacy"]
    $adpSize = $densities[$d]["adaptive"]

    # 1. Standard / Legacy launcher icon
    $outFile = "android/app/src/main/res/mipmap-$d/ic_launcher.png"
    Render-AppIcon -Size $legSize -IsRound $false -IsAdaptiveForeground $false -OutputFile $outFile

    # 2. Round launcher icon
    $outRound = "android/app/src/main/res/mipmap-$d/ic_launcher_round.png"
    Render-AppIcon -Size $legSize -IsRound $true -IsAdaptiveForeground $false -OutputFile $outRound

    # 3. Adaptive foreground layer
    $outFg = "android/app/src/main/res/mipmap-$d/ic_launcher_foreground.png"
    Render-AppIcon -Size $adpSize -IsRound $false -IsAdaptiveForeground $true -OutputFile $outFg
}

# Master 512x512 preview and web icons
Render-AppIcon -Size 512 -IsRound $false -IsAdaptiveForeground $false -OutputFile "android/app/src/main/res/drawable/ic_launcher_master.png"
Render-AppIcon -Size 512 -IsRound $false -IsAdaptiveForeground $false -OutputFile "web/icons/Icon-512.png"
Render-AppIcon -Size 192 -IsRound $false -IsAdaptiveForeground $false -OutputFile "web/icons/Icon-192.png"
Render-AppIcon -Size 512 -IsRound $true -IsAdaptiveForeground $false -OutputFile "web/icons/Icon-maskable-512.png"
Render-AppIcon -Size 192 -IsRound $true -IsAdaptiveForeground $false -OutputFile "web/icons/Icon-maskable-192.png"
Render-AppIcon -Size 48 -IsRound $false -IsAdaptiveForeground $false -OutputFile "web/favicon.png"

Write-Host "All Android and Web icons generated successfully!"
