# Minimal PowerShell theme

. (Join-Path $PSScriptRoot 'default.ps1')

$script:YafpThemeName = 'minimal'
$script:YafpThemeVersion = '2.3'

function script:Write-YafpTheme {
    param([Parameter(Mandatory)][object]$Context)

    if ($Context.Development) {
        Write-YafpDevelopmentMetrics -Development $Context.Development
    }
    Write-YafpStagedExpansionRow -Context $Context
    Write-YafpRemoteExpansionRow -Context $Context

    $userIcon = if ($Context.IsAdmin) { '' } else { '' }
    # Anterior: Write-Host "🪟 $userIcon " -ForegroundColor White -NoNewline
    Write-YafpOsIcon -Context $Context
    Write-Host " $userIcon " -ForegroundColor White -NoNewline
    $userColor = if ($Context.IsAdmin) { $redColorForeground } else { $cyanColorForeground }
    $userBackground = if ($Context.IsAdmin) { $redColorBackground } else { $cyanColorBackground }
    Write-YafpText -Text $Context.User -ForegroundColor $userColor `
        -BackgroundColor $userBackground -NoNewline
    if ($Context.PSObject.Properties['Codex'] -or $Context.PSObject.Properties['Antigravity']) {
        Write-YafpAiQuota -Context $Context
    }
    Write-Host ' @ ' -ForegroundColor White -NoNewline
    $hostColor = if ($Context.IsDevelopment) { $greenColorForeground } else { $magentaColorForeground }
    $hostBackground = if ($Context.IsDevelopment) { $greenColorBackground } else { $magentaColorBackground }
    Write-YafpText -Text $Context.Computer -ForegroundColor $hostColor `
        -BackgroundColor $hostBackground -NoNewline
    Write-YafpResources -Context $Context
    # Anterior: Write-Host ' ← 🖥️ LOCAL ◎ 🏠 ⌂ ' -ForegroundColor White -NoNewline
    Write-Host ' ←  LOCAL ◎   ' -ForegroundColor White -NoNewline
    Write-YafpText -Text $Context.Path -ForegroundColor $yellowColorForeground `
        -BackgroundColor $yellowColorBackground -NoNewline

    if ($Context.Git) {
        Write-Host ' on ' -ForegroundColor White -NoNewline
        # Anterior: Write-YafpText -Text ''
        # Anterior (cuadrado): Write-YafpText -Text ''
        if ($Context.Git.Remote -ne 'local') {
            Write-YafpGitRemoteStatus -Git $Context.Git
        }
        Write-YafpGitBranchIcon -Git $Context.Git
        Write-YafpText -Text $Context.Git.Branch `
            -ForegroundColor $blueColorForeground `
            -BackgroundColor $blueColorBackground -NoNewline
        $hasChanges = (
            $Context.Git.DeleteCount -gt 0 -or
            $Context.Git.ChangeCount -gt 0 -or
            $Context.Git.NewCount -gt 0 -or
            $Context.Git.StagedCount -gt 0
        )
        if ($hasChanges) {
            Write-YafpGitCounts -Git $Context.Git
        }
    }

    if ($Context.Venv) {
        Write-Host '  ' -ForegroundColor White -NoNewline
        Write-YafpText -Text $Context.Venv -ForegroundColor $magentaColorForeground `
            -BackgroundColor $magentaColorBackground -NoNewline
    }

    if ($Context.ClockEnabled) {
        # Anterior: Write-Host ' ⧖ ' -ForegroundColor White -NoNewline
        Write-Host '  ' -ForegroundColor White -NoNewline
        Write-YafpText -Text $Context.Timestamp -ForegroundColor White `
            -BackgroundColor $null -NoNewline
        Write-Host " $($Context.DaySymbol)" -ForegroundColor White -NoNewline
    }
    if ($Context.HadError) {
        $style = Get-YafpCommandErrorStyle
        Write-Host ' → ' -ForegroundColor White -NoNewline
        Write-YafpText -Text " $($Context.ExitCode)" `
            -ForegroundColor $style.Foreground -BackgroundColor $style.Background
    }
    else {
        Write-YafpText -Text ' →  0' -ForegroundColor Green `
            -BackgroundColor $null
    }

    if ($Context.IsAdmin) { return '#' }
    return '$'
}
