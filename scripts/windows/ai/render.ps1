function global:Get-YafpAiSeparator {
    $value = [string](Get-Variable YAFP_AI_SEPARATOR -Scope Global -ValueOnly -ErrorAction Ignore)
    if ($value -cmatch '\A(?:[^\p{Cc}\p{Cs}\\$`]|[\uD800-\uDBFF][\uDC00-\uDFFF])\z') {
        return $value
    }
    return '┊'
}

function global:Write-YafpAiQuota {
    param([Parameter(Mandatory)][object]$Context)
    $parts = @(
        if ($Context.PSObject.Properties['Codex'] -and $null -ne $Context.Codex) {
            $Context.Codex
        }
        if ($Context.PSObject.Properties['Antigravity'] -and $null -ne $Context.Antigravity) {
            $Context.Antigravity.Segments
        }
    )
    if (!$parts.Count) { return }
    $foreground = 'White'; $background = $null
    if ($script:YafpThemeName -eq 'default') {
        $foreground = $script:grayColorForeground
        $background = $script:grayColorBackground
    }
    $prefix = '↤['
    if ($parts.Count -gt 1) { $separator = Get-YafpAiSeparator }
    foreach ($part in $parts) {
        Write-YafpText -Text $prefix -ForegroundColor $foreground -BackgroundColor $background -NoNewline
        Write-YafpText -Text $part.Text -ForegroundColor $part.Foreground -BackgroundColor $null -NoNewline
        if ($parts.Count -gt 1) { $prefix = $separator }
    }
    Write-YafpText -Text ']' -ForegroundColor $foreground -BackgroundColor $background -NoNewline
}

function global:Format-YafpAiPercentage {
    param([AllowNull()][Nullable[int]]$Value)
    if ($null -eq $Value) { return "`e[90m`e[0m" }
    $color = if ($Value -ge 50) { 92 } elseif ($Value -ge 25) { 93 } else { 91 }
    "`e[$($color)m$Value%`e[0m"
}

function global:Test-YafpAiEnabled {
    param([string]$Interval)
    return $Interval -cmatch '\A[1-9][0-9]{0,4}\z' -and [int]$Interval -le 86400
}

function global:Write-YafpAiReports {
    param([string[]]$Left, [string[]]$Right, [int]$Columns)

    if ($Columns -le 0) { $Columns = 80 }
    # Measure the single-cell border characters without ANSI styling.
    $leftWidth = ($Left[0] -replace '\x1b\[[0-9;]*m', '').Length
    $rightWidth = ($Right[0] -replace '\x1b\[[0-9;]*m', '').Length
    if ($Columns -le ($leftWidth + $rightWidth + 2)) {
        foreach ($line in $Left + $Right) { Write-Host $line }
        return
    }
    # Align Reset and State when Gemini is the only group.
    if ($Right.Count -gt 6 -and $Right[4].Contains('✦ Gemini') -and
        -not ($Right -match 'Claude/GPT')) {
        $Right = $Right[0, 1, 2, 5, 3] + $Right[6..($Right.Count - 1)]
    }
    $pad = ' ' * $leftWidth
    for ($i = 0; $i -lt [Math]::Max($Left.Count, $Right.Count); $i++) {
        $line = if ($i -lt $Left.Count) { $Left[$i] } else { $pad }
        if ($i -lt $Right.Count) { $line += '  ' + $Right[$i] }
        Write-Host $line
    }
}

function global:Show-YafpIA {
    param([Alias('Debug')][switch]$Diagnostics)
    if ($args.Count -gt 0) {
        if ($args.Count -eq 1 -and $args[0] -eq '--debug') { $Diagnostics = $true }
        else { throw 'Usage: yafp-ia [--debug | -Diagnostics]' }
    }
    $codex = Test-YafpAiEnabled $global:YAFP_CODEX_CHECK_INTERVAL
    $antigravity = Test-YafpAiEnabled $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL
    if ($codex -and $antigravity) {
        try { $columns = $Host.UI.RawUI.WindowSize.Width }
        catch { $columns = 80 }
        $left = @(Show-YafpCodex -Diagnostics:$Diagnostics 6>&1)
        $right = @(Show-YafpAntigravity -Diagnostics:$Diagnostics 6>&1)
        Write-YafpAiReports -Left $left -Right $right -Columns $columns
    }
    elseif ($codex) { Show-YafpCodex -Diagnostics:$Diagnostics }
    elseif ($antigravity) { Show-YafpAntigravity -Diagnostics:$Diagnostics }
}
