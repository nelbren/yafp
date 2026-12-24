# Light PowerShell theme

. (Join-Path $PSScriptRoot 'default.ps1')

$script:YafpThemeName = 'light'
$script:YafpThemeVersion = '1.1'

$script:greenColorBackground = $null
$script:greenColorForeground = 'Green'
$script:redColorBackground = $null
$script:redColorForeground = 'Red'
$script:cyanColorBackground = $null
$script:cyanColorForeground = 'Cyan'
$script:magentaColorBackground = $null
$script:magentaColorForeground = 'Magenta'
$script:yellowColorBackground = $null
$script:yellowColorForeground = 'Yellow'
$script:grayColorBackground = $null
$script:grayColorForeground = 'White'
$script:blueColorBackground = $null
$script:blueColorForeground = 'Blue'

function script:Write-YafpTheme {
    param([Parameter(Mandatory)][object]$Context)

    if ($Context.Development) {
        Write-YafpDevelopmentMetrics -Development $Context.Development
    }
    Write-YafpStagedExpansionRow -Context $Context
    Write-YafpRemoteExpansionRow -Context $Context

    # Anterior: Write-YafpText -Text '🪟 ' -ForegroundColor White
    Write-YafpOsIcon -Context $Context
    Write-Host ' ' -ForegroundColor White -NoNewline
    $userColor = if ($Context.IsAdmin) { 'Red' } else { 'Cyan' }
    Write-YafpText -Text $Context.User -ForegroundColor $userColor `
        -BackgroundColor $null -NoNewline
    if ($Context.PSObject.Properties['Codex'] -or $Context.PSObject.Properties['Antigravity']) {
        Write-YafpAiQuota -Context $Context
    }
    Write-Host ' @ ' -ForegroundColor White -NoNewline
    $hostColor = if ($Context.IsDevelopment) { 'Green' } else { 'Magenta' }
    Write-YafpText -Text $Context.Computer -ForegroundColor $hostColor `
        -BackgroundColor $null -NoNewline
    Write-YafpResources -Context $Context
    # Anterior: Write-Host ' ⌂ ' -ForegroundColor White -NoNewline
    Write-Host '  ' -ForegroundColor White -NoNewline
    Write-YafpText -Text $Context.Path -ForegroundColor Yellow `
        -BackgroundColor $null -NoNewline

    if ($Context.Git) {
        # Anterior: Write-Host ' ' -ForegroundColor White -NoNewline
        # Anterior (cuadrado): Write-Host ' ' -ForegroundColor White -NoNewline
        Write-Host ' ' -ForegroundColor White -NoNewline
        if ($Context.Git.Remote -ne 'local') {
            Write-YafpGitRemoteStatus -Git $Context.Git
        }
        Write-YafpGitBranchIcon -Git $Context.Git
        Write-YafpText -Text $Context.Git.Branch -ForegroundColor Blue `
            -BackgroundColor $null -NoNewline
        $hasChanges = (
            $Context.Git.DeleteCount -gt 0 -or
            $Context.Git.ChangeCount -gt 0 -or
            $Context.Git.NewCount -gt 0 -or
            $Context.Git.StagedCount -gt 0
        )
        if ($hasChanges) {
            Write-YafpGitCounts -Git $Context.Git
        }
        else {
            Write-YafpText -Text '' -ForegroundColor Green `
                -BackgroundColor $null -NoNewline
        }
    }

    if ($Context.Venv) {
        Write-Host '  ' -ForegroundColor White -NoNewline
        Write-YafpText -Text $Context.Venv -ForegroundColor Magenta `
            -BackgroundColor $null -NoNewline
    }

    if ($Context.ClockEnabled) {
        # Anterior: Write-Host ' ⧖ ' -ForegroundColor White -NoNewline
        Write-Host '  ' -ForegroundColor White -NoNewline
        Write-YafpText -Text $Context.Timestamp -ForegroundColor White `
            -BackgroundColor $null -NoNewline
    }

    if ($Context.HadError) {
        $style = Get-YafpCommandErrorStyle
        Write-YafpText -Text "  $($Context.ExitCode)" `
            -ForegroundColor $style.Foreground -BackgroundColor $style.Background
    }
    else {
        Write-YafpText -Text ' ' -ForegroundColor Green `
            -BackgroundColor $null
    }

    if ($Context.IsAdmin) { return '#' }
    return '$'
}
