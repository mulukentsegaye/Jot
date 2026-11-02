param(
    [string]$OutputPath = "tool/preview2.png",
    [int]$Size = 1024,
    [string]$Style = "badge_t", # "badge_t", "integrated_check", "adaptive_fg"
    [switch]$CircleCrop = $false
)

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

$bmp = New-Object System.Drawing.Bitmap $Size, $Size
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$g.Clear([System.Drawing.Color]::Transparent)

$scale = $Size / 1024.0

if ($Style -eq "adaptive_fg") {
    # --------------------------------------------------------------------------
    # Adaptive Icon Foreground Layer (Centered in 264px safe circle of 432px canvas)
    # Scaled to current canvas size
    # --------------------------------------------------------------------------
    $cx = $Size / 2.0
    $cy = $Size / 2.0

    # Draw the bold modern 'T'
    $tWidth = 380.0 * $scale
    $tBarHeight = 76.0 * $scale
    $tBarX = $cx - ($tWidth / 2.0)
    $tBarY = $cy - (180.0 * $scale)
    $tBarPath = Create-RoundedRectPath $tBarX $tBarY $tWidth $tBarHeight (20.0 * $scale)

    $stemWidth = 84.0 * $scale
    $stemHeight = 360.0 * $scale
    $stemX = $cx - ($stemWidth / 2.0)
    $stemY = $tBarY
    $stemPath = Create-RoundedRectPath $stemX $stemY $stemWidth $stemHeight (20.0 * $scale)

    $whiteBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 255, 255))
    $g.FillPath($whiteBrush, $tBarPath)
    $g.FillPath($whiteBrush, $stemPath)

    # Radiant emerald checkmark badge in bottom-right safe zone
    $badgeRadius = 92.0 * $scale
    $badgeCx = $cx + (110.0 * $scale)
    $badgeCy = $cy + (95.0 * $scale)
    $badgeRect = New-Object System.Drawing.RectangleF ($badgeCx - $badgeRadius), ($badgeCy - $badgeRadius), ($badgeRadius * 2.0), ($badgeRadius * 2.0)

    # Soft dark knockout halo behind badge so it separates from the T stem
    $haloPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 12, 12, 15)), (18.0 * $scale)
    $g.DrawEllipse($haloPen, $badgeRect)

    # Emerald badge fill
    $badgeTop = [System.Drawing.Color]::FromArgb(255, 34, 197, 94)   # Emerald 500
    $badgeBtm = [System.Drawing.Color]::FromArgb(255, 16, 185, 129)  # Emerald 600
    $badgeBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $badgeRect, $badgeTop, $badgeBtm, 45.0
    $g.FillEllipse($badgeBrush, $badgeRect)

    # White checkmark inside badge
    $checkPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), (24.0 * $scale)
    $checkPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $checkPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $checkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round

    $cp1 = New-Object System.Drawing.PointF ($badgeCx - (38.0 * $scale)), ($badgeCy - (4.0 * $scale))
    $cp2 = New-Object System.Drawing.PointF ($badgeCx - (10.0 * $scale)), ($badgeCy + (26.0 * $scale))
    $cp3 = New-Object System.Drawing.PointF ($badgeCx + (42.0 * $scale)), ($badgeCy - (28.0 * $scale))

    $checkPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $checkPath.AddLine($cp1, $cp2)
    $checkPath.AddLine($cp2, $cp3)
    $g.DrawPath($checkPen, $checkPath)

    $checkPath.Dispose()
    $checkPen.Dispose()
    $badgeBrush.Dispose()
    $haloPen.Dispose()
    $whiteBrush.Dispose()
    $stemPath.Dispose()
    $tBarPath.Dispose()

} elseif ($Style -eq "badge_t") {
    # --------------------------------------------------------------------------
    # Full App Launcher Icon (Squircle or Circular)
    # --------------------------------------------------------------------------
    $padding = 32.0 * $scale
    $tileSize = $Size - ($padding * 2.0)

    $tilePath = New-Object System.Drawing.Drawing2D.GraphicsPath
    if ($CircleCrop) {
        $tilePath.AddEllipse($padding, $padding, $tileSize, $tileSize)
    } else {
        $radius = 216.0 * $scale
        $tilePath = Create-RoundedRectPath $padding $padding $tileSize $tileSize $radius
    }

    # Background gradient: Rich Obsidian to Deep Charcoal
    $bgTop = [System.Drawing.Color]::FromArgb(255, 26, 26, 32)      # Zinc 900
    $bgBottom = [System.Drawing.Color]::FromArgb(255, 10, 10, 13)   # Obsidian
    $bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.PointF 0, $padding), (New-Object System.Drawing.PointF 0, ($padding + $tileSize)), $bgTop, $bgBottom
    $g.FillPath($bgBrush, $tilePath)

    # Inset subtle border stroke
    $borderPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 48, 48, 58)), (4.0 * $scale)
    $g.DrawPath($borderPen, $tilePath)

    # Ambient subtle center glow
    $glowPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $glowPath.AddEllipse(($Size * 0.2), ($Size * 0.2), ($Size * 0.6), ($Size * 0.6))
    $pbr = New-Object System.Drawing.Drawing2D.PathGradientBrush $glowPath
    $pbr.CenterColor = [System.Drawing.Color]::FromArgb(40, 16, 185, 129) # Subtle emerald glow
    $pbr.SurroundColors = @([System.Drawing.Color]::FromArgb(0, 0, 0, 0))
    $g.FillPath($pbr, $glowPath)
    $pbr.Dispose()
    $glowPath.Dispose()

    # Center coordinates
    $cx = $Size / 2.0
    $cy = ($Size / 2.0) - (10.0 * $scale)

    # Draw the bold, geometric monogram 'T'
    $tWidth = 450.0 * $scale
    $tBarHeight = 96.0 * $scale
    $tBarX = $cx - ($tWidth / 2.0)
    $tBarY = $cy - (215.0 * $scale)
    $tBarPath = Create-RoundedRectPath $tBarX $tBarY $tWidth $tBarHeight (24.0 * $scale)

    $stemWidth = 100.0 * $scale
    $stemHeight = 430.0 * $scale
    $stemX = $cx - ($stemWidth / 2.0)
    $stemY = $tBarY
    $stemPath = Create-RoundedRectPath $stemX $stemY $stemWidth $stemHeight (24.0 * $scale)

    # Soft subtle drop shadow behind 'T'
    $tShadowBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(60, 0, 0, 0))
    $tShadowBarPath = Create-RoundedRectPath $tBarX ($tBarY + (12.0 * $scale)) $tWidth $tBarHeight (24.0 * $scale)
    $tShadowStemPath = Create-RoundedRectPath $stemX ($stemY + (12.0 * $scale)) $stemWidth $stemHeight (24.0 * $scale)
    $g.FillPath($tShadowBrush, $tShadowBarPath)
    $g.FillPath($tShadowBrush, $tShadowStemPath)
    $tShadowStemPath.Dispose()
    $tShadowBarPath.Dispose()
    $tShadowBrush.Dispose()

    $whiteBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 255, 255, 255))
    $g.FillPath($whiteBrush, $tBarPath)
    $g.FillPath($whiteBrush, $stemPath)

    # Radiant emerald checkmark badge in bottom-right
    $badgeRadius = 116.0 * $scale
    $badgeCx = $cx + (118.0 * $scale)
    $badgeCy = $cy + (118.0 * $scale)
    $badgeRect = New-Object System.Drawing.RectangleF ($badgeCx - $badgeRadius), ($badgeCy - $badgeRadius), ($badgeRadius * 2.0), ($badgeRadius * 2.0)

    # Soft dark knockout halo around badge
    $haloPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 14, 14, 18)), (26.0 * $scale)
    $g.DrawEllipse($haloPen, $badgeRect)

    # Subtle badge shadow
    $badgeShadowRect = New-Object System.Drawing.RectangleF ($badgeCx - $badgeRadius), ($badgeCy - $badgeRadius + (12.0 * $scale)), ($badgeRadius * 2.0), ($badgeRadius * 2.0)
    $badgeShadowBrush = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(80, 0, 0, 0))
    $g.FillEllipse($badgeShadowBrush, $badgeShadowRect)
    $badgeShadowBrush.Dispose()

    # Emerald badge fill with gradient
    $badgeTop = [System.Drawing.Color]::FromArgb(255, 34, 197, 94)   # Emerald 500
    $badgeBtm = [System.Drawing.Color]::FromArgb(255, 16, 185, 129)  # Emerald 600
    $badgeBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush $badgeRect, $badgeTop, $badgeBtm, 45.0
    $g.FillEllipse($badgeBrush, $badgeRect)

    # Badge inner subtle highlight ring
    $badgeHighlightPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(100, 255, 255, 255)), (2.5 * $scale)
    $innerHighlightRect = New-Object System.Drawing.RectangleF ($badgeRect.X + (2.0 * $scale)), ($badgeRect.Y + (2.0 * $scale)), ($badgeRect.Width - (4.0 * $scale)), ($badgeRect.Height - (4.0 * $scale))
    $g.DrawEllipse($badgeHighlightPen, $innerHighlightRect)
    $badgeHighlightPen.Dispose()

    # White checkmark inside badge
    $checkPen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), (30.0 * $scale)
    $checkPen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $checkPen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $checkPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round

    $cp1 = New-Object System.Drawing.PointF ($badgeCx - (46.0 * $scale)), ($badgeCy - (5.0 * $scale))
    $cp2 = New-Object System.Drawing.PointF ($badgeCx - (12.0 * $scale)), ($badgeCy + (30.0 * $scale))
    $cp3 = New-Object System.Drawing.PointF ($badgeCx + (50.0 * $scale)), ($badgeCy - (32.0 * $scale))

    $checkPath = New-Object System.Drawing.Drawing2D.GraphicsPath
    $checkPath.AddLine($cp1, $cp2)
    $checkPath.AddLine($cp2, $cp3)
    $g.DrawPath($checkPen, $checkPath)

    # Clean up
    $checkPath.Dispose()
    $checkPen.Dispose()
    $badgeBrush.Dispose()
    $haloPen.Dispose()
    $whiteBrush.Dispose()
    $stemPath.Dispose()
    $tBarPath.Dispose()
    $borderPen.Dispose()
    $bgBrush.Dispose()
    $tilePath.Dispose()
}

$g.Dispose()

$dir = Split-Path -Parent $OutputPath
if ($dir -and -not (Test-Path $dir)) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
}

$bmp.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "Generated $OutputPath"
