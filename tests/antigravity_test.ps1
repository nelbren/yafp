$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$env:NO_COLOR = $null
$env:YAFP_METRICS_DISABLED = '1'
. (Join-Path $PSScriptRoot '../yafp-ps.ps1')
$temporary = Join-Path ([IO.Path]::GetTempPath()) ('yafp agy ' + [guid]::NewGuid())
$null = New-Item -ItemType Directory $temporary
$originalPath = $env:PATH
try {
    $fixture = Join-Path $temporary 'usage.json'
    Copy-Item (Join-Path $PSScriptRoot 'fixtures/antigravity.json') $fixture
    if ($IsWindows) {
        Set-Content (Join-Path $temporary 'agy.cmd') '@echo off', 'if not "%*"=="usage --json" exit /b 1', 'type "%~dp0usage.json"'
    }
    else {
        $launcher = Join-Path $temporary 'agy'
        Set-Content $launcher "#!/bin/sh`ncat '$fixture'"
        & chmod 700 $launcher
    }
    $env:PATH = $temporary + [IO.Path]::PathSeparator + $originalPath
    $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 0
    if ($null -ne (Get-YafpAntigravityContext)) { throw 'Disabled quota rendered' }
    $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 300
    $global:YAFP_ANTIGRAVITY_GROUP = 'all'
    $global:YAFP_ANTIGRAVITY_VALUE_STYLE = 'percent'
    $first = Get-YafpAntigravityContext
    if ($first.State -ne 'pending') { throw 'Expected pending worker' }
    $null = Wait-Job $script:YafpAntigravityJob -Timeout 15
    $quota = Get-YafpAntigravityContext
    if ($quota.Text -notlike '✦29% * · 🤖0%' -or $quota.Segments[1].Group.Primary -ne 72) {
        throw "Invalid quota $($quota.Text) $($script:YafpAntigravityControl.Diagnostic)"
    }
    $combined = [pscustomobject]@{
        Codex = [pscustomobject]@{ Text = '֍70%'; Foreground = 'Green' }
        Antigravity = $quota
    }
    $writer = (Get-Command Write-YafpText).ScriptBlock
    try {
        function Write-YafpText {
            param($Text, $ForegroundColor, $BackgroundColor, [switch]$NoNewline)
            if (-not $NoNewline) { throw 'AI frame must stay on the prompt line' }
            [pscustomobject]@{ Text = $Text; Color = "$ForegroundColor/$BackgroundColor" }
        }
        foreach ($theme in 'default', 'minimal', 'light') {
            $global:YAFP_THEME = $theme
            Import-YafpTheme
            foreach ($setting in '', '┊', '│', '%', 'bad', [char]10) {
                $global:YAFP_AI_SEPARATOR = $setting
                $sep = if ($setting -in '│', '%') { $setting } else { '┊' }
                $writes = @(Write-YafpAiQuota -Context $combined)
                $expected = "↤[֍70%$sep$($quota.Segments[0].Text)$($sep)🤖0%]"
                if (($writes.Text -join '') -ne $expected) { throw "Invalid AI frame: $theme" }
                foreach ($i in 2, 4, 6) {
                    if ($writes[$i].Color -ne $writes[0].Color) { throw 'AI separator color mismatch' }
                }
                if ($writes[1].Color -ne 'Green/' -or $writes[3].Color -ne 'Yellow/' -or
                    $writes[5].Color -ne 'Red/') { throw 'Incorrect quota colors' }
            }
        }
        $global:YAFP_AI_SEPARATOR = '│'
        $combined.Codex = $null
        $solo = @(Write-YafpAiQuota -Context $combined)
        if (($solo.Text -join '') -ne "↤[$($quota.Segments[0].Text)│🤖0%]") { throw 'Antigravity only' }
        $combined.Antigravity = $null
        if (@(Write-YafpAiQuota -Context $combined).Count) { throw 'Empty AI frame' }
    }
    finally { Set-Item Function:Write-YafpText -Value $writer }
    $command = Get-Alias -Name yafp-antigravity
    $report = (@(& $command 6>&1) | ForEach-Object { "$_" }) -join "`n"
    foreach ($styled in "`e[92m ok", "`e[93m29%", "`e[91m0%", "`e[92m72%") {
        if (-not $report.Contains($styled)) { throw "Missing report color: $styled" }
    }
    $plain = $report -replace '\x1b\[[0-9;]*m', ''
    foreach ($item in '✦ Gemini', '🤖 Claude/GPT', '        Reset: ', '    Remaining: 0%',
             '      5 Hours: 72%', '       Weekly: 29%') {
        if (-not $plain.Contains($item)) { throw "Missing report field: $item" }
    }
    if ($plain -match 'Worker|Duration') { throw 'Unexpected diagnostics' }
    $report = & $command --debug 6>&1 | Out-String
    if ($report -notmatch 'Duration' -or $report -match 'PRIVATE') { throw 'Invalid debug report' }
    $ia = Get-Alias -Name yafp-ia
    $script:YafpCodexAttempt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $global:YAFP_CODEX_CHECK_INTERVAL = 86400
    $both = & $ia --debug 6>&1 | Out-String
    if ($both -notmatch '(?s)yafp-codex.*yafp-antigravity' -or
        [regex]::Matches($both, 'Duration').Count -ne 2 -or
        $both -notmatch 'Gemini' -or $both -notmatch 'Claude/GPT') {
        throw 'Combined AI report order or diagnostics'
    }
    $global:YAFP_ANTIGRAVITY_GROUP = 'gemini'
    $left = @(Show-YafpCodex 6>&1)
    $right = @(Show-YafpAntigravity 6>&1)
    $width = (("$($left[0])  $($right[0])") -replace '\x1b\[[0-9;]*m', '').Length
    $wide = Write-YafpAiReports $left $right ($width + 1) 6>&1 | Out-String
    if ($wide -notmatch 'yafp-codex.*yafp-antigravity' -or $wide -match 'Gemini' -or
        $wide -notmatch 'Reset:.*Reset:' -or $wide -notmatch 'State:.*State:') {
        throw 'Side-by-side reports at exact fit'
    }
    $stack = Write-YafpAiReports $left $right $width 6>&1 | Out-String
    if ($stack -match 'yafp-codex.*yafp-antigravity' -or $stack -notmatch 'Gemini') {
        throw 'Stacked reports below threshold'
    }
    $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 86401
    if ((Show-YafpIA 6>&1 | Out-String) -ne (Show-YafpCodex 6>&1 | Out-String)) { throw 'Codex only' }
    $global:YAFP_CODEX_CHECK_INTERVAL = 'bad'
    $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 300
    if ((Show-YafpIA 6>&1 | Out-String) -ne (Show-YafpAntigravity 6>&1 | Out-String)) { throw 'Antigravity only' }
    $global:YAFP_CODEX_CHECK_INTERVAL = 0
    $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 0
    if (@(Show-YafpIA 6>&1).Count) { throw 'Disabled AI reports' }
    $global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 300
    $global:YAFP_ANTIGRAVITY_GROUP = 'third-party'
    $global:YAFP_ANTIGRAVITY_VALUE_STYLE = 'symbols'
    $global:YAFP_ANTIGRAVITY_PERCENT_AT_OR_BELOW = 0
    if ((Get-YafpAntigravityContext).Text -ne '🤖0%') { throw 'Invalid threshold' }
    $global:YAFP_ANTIGRAVITY_GROUP = 'gemini'
    if ((Get-YafpAntigravityContext).Text -notlike '✦⣄*') { throw 'Invalid symbols' }
    Set-Content $fixture 'invalid'
    $bad = & (Join-Path $PSScriptRoot '../scripts/windows/antigravity/collect.ps1')
    if ($bad.State -ne 'unavailable') { throw 'Malformed response accepted' }
    Write-Output 'ok - Antigravity groups and cached quota'
}
finally {
    Stop-YafpAntigravityWorker
    $env:PATH = $originalPath
    Remove-Item -LiteralPath $temporary -Recurse -Force
}
