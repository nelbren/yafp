# Preserve the single worker and its cache when the prompt is reloaded.
foreach ($option in @{
    YAFP_ANTIGRAVITY_CHECK_INTERVAL = 0
    YAFP_ANTIGRAVITY_VALUE_STYLE = 'percent'
    YAFP_ANTIGRAVITY_GROUP = 'gemini'
}.GetEnumerator()) {
    if (-not (Get-Variable $option.Key -Scope Global -ErrorAction Ignore)) {
        Set-Variable -Name $option.Key -Value $option.Value -Scope Global
    }
}
foreach ($name in @('YafpAntigravityJob', 'YafpAntigravitySample', 'YafpAntigravityAttempt')) {
    if (-not (Get-Variable $name -Scope Script -ErrorAction Ignore)) {
        Set-Variable -Name $name -Scope Script -Value $null
    }
}
if (-not (Get-Variable YafpAntigravityControl -Scope Script -ErrorAction Ignore)) {
    $script:YafpAntigravityControl = [hashtable]::Synchronized(@{ Process = $null; Cancelled = $false })
}
if (-not $script:YafpAntigravityControl.ContainsKey('Diagnostic')) {
    $script:YafpAntigravityControl.Diagnostic = $null
}

function global:Stop-YafpAntigravityWorker {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSAvoidUsingEmptyCatchBlock', '',
        Justification = 'Exit cleanup tolerates an app-server that already terminated.'
    )]
    param()
    $script:YafpAntigravityControl.Cancelled = $true
    $process = $script:YafpAntigravityControl.Process
    if ($null -ne $process) {
        try { if (-not $process.HasExited) { $process.Kill($true) } }
        catch { }
    }
}

function global:Get-YafpAntigravityContext {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSAvoidUsingEmptyCatchBlock', '',
        Justification = 'Optional quota checks fail silently and retry at the next interval.'
    )]
    param()
    if ($null -ne $script:YafpAntigravityJob -and
        $script:YafpAntigravityJob.State -in @('Completed', 'Failed', 'Stopped')) {
        $script:YafpAntigravitySample = $null
        try {
            $result = @(Receive-Job -Job $script:YafpAntigravityJob -ErrorAction Stop)
            if ($result.Count -gt 0) { $script:YafpAntigravitySample = $result[-1] }
        }
        catch { }
        Remove-Job -Job $script:YafpAntigravityJob -Force -ErrorAction Ignore
        $script:YafpAntigravityJob = $null
    }
    $interval = 0
    if ("$global:YAFP_ANTIGRAVITY_CHECK_INTERVAL" -notmatch '^[1-9][0-9]{0,4}$' -or
        -not [int]::TryParse("$global:YAFP_ANTIGRAVITY_CHECK_INTERVAL", [ref]$interval) -or
        $interval -lt 1 -or $interval -gt 86400) { return $null }
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    if ($null -eq $script:YafpAntigravityJob -and
        ($null -eq $script:YafpAntigravityAttempt -or $now - $script:YafpAntigravityAttempt -ge $interval)) {
        $script:YafpAntigravityAttempt = $now
        try {
            $script:YafpAntigravityControl.Cancelled = $false
            $script:YafpAntigravityControl.Diagnostic = $null
            $script:YafpAntigravityJob = Start-ThreadJob -FilePath `
                (Join-Path $script:YafpRoot 'scripts/windows/antigravity/collect.ps1') `
                -ArgumentList 10000, $script:YafpAntigravityControl, $now -ErrorAction Stop
        }
        catch {
            $script:YafpAntigravityControl.Diagnostic = [pscustomobject]@{
                CheckedAt = $now; Stage = 'start-worker'; Reason = 'worker-start-failed'
                Duration = 0; CliPid = 0
            }
        }
    }
    $sample = $script:YafpAntigravitySample
    $state = if ($null -ne $sample) { $sample.State }
             elseif ($null -ne $script:YafpAntigravityJob) { 'pending' } else { 'unavailable' }
    $keys = switch -CaseSensitive ($global:YAFP_ANTIGRAVITY_GROUP) {
        'third-party' { '3p' }
        'all' { 'gemini'; '3p' }
        default { 'gemini' }
    }
    $segments = foreach ($key in $keys) {
        $icon = if ($key -eq 'gemini') { '✦' } else { '🤖' }
        $group = if ($state -eq 'ok') { $sample.Groups[$key] }
        $value = if ($null -ne $group) { $group.Remaining }
        $segment = Format-YafpCodexSegment -Value $value -Icon $icon `
            -Style $global:YAFP_ANTIGRAVITY_VALUE_STYLE -ThresholdName YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW
        $reset = '-'
        if ($state -eq 'pending') {
            $segment.Text = $icon + '⟳d⟳h'
            $segment.Foreground = 'DarkGray'
        }
        elseif ($null -ne $group -and $null -ne $group.ResetsAt) {
            $reset = Format-YafpCodexReset ($group.ResetsAt - $now)
            if ($segment.Text.EndsWith('%')) { $segment.Text += ' ' }
            $segment.Text += '' + $reset
        }
        [pscustomobject]@{
            Text = $segment.Text; Foreground = $segment.Foreground
            Key = $key; Group = $group; Reset = $reset
        }
    }
    [pscustomobject]@{ Segments = @($segments); Text = $segments.Text -join ' · '; State = $state }
}

function global:Show-YafpAntigravity {
    param([Alias('Debug')][switch]$Diagnostics)
    if ($args.Count -gt 0) {
        if ($args.Count -eq 1 -and $args[0] -eq '--debug') { $Diagnostics = $true }
        else { throw 'Usage: yafp-antigravity [--debug | -Diagnostics]' }
    }
    $quota = Get-YafpAntigravityContext
    $state = if ($null -eq $quota) { 'disabled' } else { $quota.State }
    $statusText = switch ($state) {
        'ok'        { "`e[92m $state" }
        'pending'   { "`e[93m $state" }
        'disabled'  { "`e[90m $state" }
        'timeout'   { "`e[91m $state" }
        'missing-cli' { "`e[93m $state" }
        default     { "`e[91m $state" }
    }
    $report = "        State: $statusText`e[0m"
    if ($null -ne $quota) {
        foreach ($part in $quota.Segments) {
            $label = if ($part.Key -eq 'gemini') { '✦ Gemini' } else { '🤖 Claude/GPT' }
            $report += "`n`e[96m$label`e[0m"
            $reset = if ($part.Reset -eq '-') { "`e[90m" } else { "`e[93m$($part.Reset)" }
            $report += "`n        Reset: $reset`e[0m"
            foreach ($field in ([ordered]@{
                '    Remaining' = 'Remaining'
                '      5 Hours' = 'Primary'
                '       Weekly' = 'Secondary'
            }).GetEnumerator()) {
                $value = if ($null -ne $part.Group) { $part.Group.($field.Value) }
                $report += "`n$($field.Key): " + (Format-YafpAiPercentage $value)
            }
        }
    }
    if ($Diagnostics) {
        $worker = if ($null -ne $script:YafpAntigravityJob) { 'running' } else { 'idle' }
        $report += "`n        Worker: $worker"
        $info = $script:YafpAntigravityControl.Diagnostic
        if ($null -ne $info -and $null -ne $quota) {
            $report += "`n         Stage: $($info.Stage)`n        Reason: $($info.Reason)"
            $report += "`n      Duration: $($info.Duration)ms"
        }
    }
    . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
    Write-YafpPreviewFrame -Text $report -FitContent -Title '✦ yafp-antigravity'
    if ($null -eq $quota) { Write-Output 'Antigravity quota disabled. Set $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL=300.' }
}
