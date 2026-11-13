param(
    [string]$OutputPath = "tool/preview.png",
    [int]$Size = 1024,
    [bool]$IsRound = $false,
    [bool]$IsAdaptiveForeground = $false
)

. "$PSScriptRoot\build_app_icons.ps1"

Render-AppIcon -Size $Size -IsRound $IsRound -IsAdaptiveForeground $IsAdaptiveForeground -OutputFile $OutputPath
Write-Host "Rendered preview icon to $OutputPath ($Size x $Size)"
