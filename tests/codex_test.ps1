$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$env:NO_COLOR = $null
$env:YAFP_METRICS_DISABLED = '1'
$env:COMPUTERNAME = 'quota-host'
$env:USERNAME = 'quota-user'
. (Join-Path $PSScriptRoot '../yafp-ps.ps1')
# Exercise the Codex-only frame regardless of the local Antigravity settings.
$global:YAFP_ANTIGRAVITY_CHECK_INTERVAL = 0
function Test-YafpAdministrator { return $false }
$temporary = Join-Path ([IO.Path]::GetTempPath()) ('yafp quota ' + [guid]::NewGuid())
$null = New-Item -ItemType Directory $temporary
$originalPath = $env:PATH
try {
    $peer = Join-Path $PSScriptRoot 'fixtures/codex_app_server.ps1'
    $pwsh = (Get-Process -Id $PID).Path
    if ($IsWindows) {
        Set-Content (Join-Path $temporary 'codex.cmd') "@echo off`r`n`"$pwsh`" -NoProfile -File `"$peer`""
    }
    else {
        $launcher = Join-Path $temporary 'codex'
        Set-Content $launcher "#!/bin/sh`nexec '$pwsh' -NoProfile -File '$peer'"
        & chmod 700 $launcher
    }
    $env:PATH = $temporary + [IO.Path]::PathSeparator + $originalPath
    $env:YAFP_CODEX_TEST_FIXTURE = Join-Path $temporary 'fixture.json'
    $env:YAFP_CODEX_TEST_LOG = Join-Path $temporary 'requests.jsonl'
    $collector = Join-Path $PSScriptRoot '../scripts/windows/codex/collect.ps1'
    $resetAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 464460
    $fixture = @{
        account = @{ type = 'chatgpt'; email = 'PRIVATE' }
        result = @{ rateLimits = @{ primary = @{ usedPercent = 99 } }; rateLimitsByLimitId = @{
            codex = @{
                primary = @{ usedPercent = 25; resetsAt = $resetAt + 3600; windowDurationMins = 10080 }
                secondary = @{ usedPercent = 40.1; resetsAt = $resetAt; windowDurationMins = 300 }
            }
            other = @{ primary = @{ usedPercent = 100 } }
        } }
    }
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $sample = & $collector
    if ($sample.State -ne 'ok' -or $sample.Primary -ne 75 -or $sample.Secondary -ne 59 -or
        $sample.Remaining -ne 59 -or $sample.ResetsAt -ne $resetAt) { throw "Wrong quota sample: $($sample | ConvertTo-Json)" }
    if ($sample.Diagnostic.Stage -ne 'parse-limits' -or $sample.Diagnostic.Reason -ne 'ok' -or
        $sample.Diagnostic.Duration -lt 0 -or $sample.Diagnostic.ServerPid -le 0 -or
        ($sample | ConvertTo-Json -Depth 4).Contains('PRIVATE')) { throw 'Invalid or sensitive diagnostic' }
    $requests = @(Get-Content $env:YAFP_CODEX_TEST_LOG | ConvertFrom-Json)
    if (($requests.method -join ',') -ne 'initialize,initialized,account/read,account/rateLimits/read' -or
        $requests[2].params.refreshToken -ne $false) { throw 'Unexpected RPC or interactive auth request' }
    foreach ($case in @(
        @{ Account = $null; State = 'logged-out' }
        @{ Account = @{ type = 'apiKey' }; State = 'unsupported-auth' }
    )) {
        $fixture.account = $case.Account
        $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
        Remove-Item $env:YAFP_CODEX_TEST_LOG
        $sample = & $collector
        if ($sample.State -ne $case.State -or $null -ne $sample.Remaining) { throw 'Invalid auth state' }
        if ((Get-Content -Raw $env:YAFP_CODEX_TEST_LOG).Contains('account/rateLimits/read')) {
            throw 'Quota read before checking ChatGPT authentication'
        }
    }
    $fixture.account = @{ type = 'chatgpt' }
    $fixture.delay = 3000
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $sample = & $collector -TimeoutMilliseconds 800
    if ($sample.State -ne 'timeout' -or $timer.ElapsedMilliseconds -gt 2500) { throw 'Unbounded quota request' }
    $fixture.Remove('delay')
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $originalResult = $fixture.result
    foreach ($case in @(
        @{ Limits = @{ primary = @{ usedPercent = 50; resetsAt = 2000000000 }; secondary = @{ usedPercent = 25; resetsAt = 2100000000 } }; Remaining = 50; Reset = 2000000000 }
        @{ Limits = @{ primary = @{ usedPercent = 50; resetsAt = 2000000000 }; secondary = @{ usedPercent = 50; resetsAt = 2100000000 } }; Remaining = 50; Reset = 2000000000 }
        @{ Limits = @{ secondary = @{ usedPercent = 25; resetsAt = 2100000000 } }; Remaining = 75; Reset = 2100000000 }
        @{ Limits = @{ primary = @{ usedPercent = 50 }; secondary = @{ usedPercent = 50; resetsAt = 2100000000 } }; Remaining = 50 }
        @{ Limits = @{ primary = @{ usedPercent = 100 } }; Remaining = 0 }
        @{ Limits = @{ secondary = @{ usedPercent = 0 } }; Remaining = 100 }
        @{ Limits = @{ primary = @{ usedPercent = $null } }; Remaining = $null }
        @{ Limits = @{ primary = @{ usedPercent = $true } }; Remaining = $null }
        @{ Limits = @{ primary = @{ usedPercent = '15' } }; Remaining = $null }
        @{ Limits = @{ primary = @{ usedPercent = -1 } }; Remaining = $null }
        @{ Limits = @{ primary = @{ usedPercent = 101 } }; Remaining = $null }
        @{ Limits = @{ limitId = 'other'; primary = @{ usedPercent = 0 } }; Remaining = $null }
    )) {
        $fixture.result = @{ rateLimits = $case.Limits }
        $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
        $sample = & $collector
        if ($sample.Remaining -ne $case.Remaining) { throw 'Malformed, zero, or legacy quota handled incorrectly' }
        $expectedReset = if ($case.ContainsKey('Reset')) { $case.Reset } else { $null }
        if ($sample.ResetsAt -ne $expectedReset) { throw 'Reset must follow the selected quota window' }

    }
    foreach ($reset in @($null, $true, '2000000000', -1, 0, 2000000000.5, 10000000000)) {
        $fixture.result = @{ rateLimits = @{ primary = @{ usedPercent = 25; resetsAt = $reset } } }
        $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
        $sample = & $collector
        if ($sample.Remaining -ne 75 -or $null -ne $sample.ResetsAt) { throw 'Invalid reset timestamp discarded valid quota' }
    }
    $fixture.result = @{ rateLimits = @{ primary = @{ usedPercent = 80; windowDurationMins = 10080 } } }
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $weeklyOnly = & $collector
    if ($weeklyOnly.Weekly -ne 20 -or $null -ne $weeklyOnly.FiveHours) { throw 'Weekly-only quota' }
    $fixture.result = $originalResult
    foreach ($method in @('initialize', 'account/read', 'account/rateLimits/read')) {
        $fixture.error = $method
        $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
        $sample = & $collector
        if ($sample.State -ne 'unavailable' -or $null -ne $sample.Remaining -or
            $sample.Diagnostic.Stage -ne $method -or $sample.Diagnostic.Reason -ne 'rpc-error' -or
            ($sample | ConvertTo-Json -Depth 4).Contains('PRIVATE')) { throw 'RPC error diagnostic is incorrect or sensitive' }
    }
    $fixture.Remove('error')
    foreach ($case in @(@{ Field = 'close'; Reason = 'server-closed' },
        @{ Field = 'invalid'; Reason = 'invalid-response' })) {
        $fixture[$case.Field] = 'account/rateLimits/read'
        $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
        $sample = & $collector
        if ($sample.Diagnostic.Stage -ne 'account/rateLimits/read' -or
            $sample.Diagnostic.Reason -ne $case.Reason) { throw 'Invalid response failure diagnostic' }
        $fixture.Remove($case.Field)
    }
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $env:PATH = Join-Path $temporary 'missing'
    $sample = & $collector
    $env:PATH = $temporary + [IO.Path]::PathSeparator + $originalPath
    if ($sample.State -ne 'missing-cli') { throw 'Missing Codex CLI not detected' }
    Write-Output 'ok - native PowerShell Codex protocol, quota bucket, authentication, and timeout'

    foreach ($line in Get-Content (Join-Path $PSScriptRoot 'codex_reset_cases.txt')) {
        $seconds, $expected = $line.Split('|')
        if ((Format-YafpCodexReset -Seconds ([long]$seconds)) -ne $expected) { throw "Wrong reset duration: $line" }
    }

    foreach ($line in Get-Content (Join-Path $PSScriptRoot 'codex_display_cases.txt')) {
        $value, $color, $cell = $line.Split('|')
        $number = if ($value -eq '-') { $null } else { [int]$value }
        foreach ($style in @('percent', 'symbols')) {
            $global:YAFP_CODEX_VALUE_STYLE = $style
            $segment = Format-YafpCodexSegment $number
            $expected = if ($style -eq 'percent' -and $null -ne $number) { "֍$value%" } else { "֍$cell" }
            if ($segment.Text -ne $expected -or $segment.Foreground -ne $color) { throw "Wrong display: $line/$style" }
        }
    }
    foreach ($line in Get-Content (Join-Path $PSScriptRoot 'codex_threshold_cases.txt')) {
        $style, $threshold, $value, $expected = $line.Split('|')
        $global:YAFP_CODEX_VALUE_STYLE = $style
        if ($threshold -eq 'unset') {
            Remove-Variable YAFP_CODEX_PERCENT_AT_OR_BELOW -Scope Global -ErrorAction Ignore
        }
        else { $global:YAFP_CODEX_PERCENT_AT_OR_BELOW = $threshold }
        $number = if ($value -eq '-') { $null } else { [int]$value }
        if ((Format-YafpCodexSegment $number).Text -cne "֍$expected") { throw "Wrong quota threshold: $line" }
    }
    Remove-Variable YAFP_CODEX_PERCENT_AT_OR_BELOW -Scope Global -ErrorAction Ignore
    Write-Output 'ok - Codex switches to percentage at the inclusive quota threshold'
    $global:YAFP_CODEX_VALUE_STYLE = 'bad'
    if ((Format-YafpCodexSegment 74).Text -ne '֍74%') { throw 'Invalid style fallback' }
    foreach ($interval in @('0', '-1', 'bad', '0008', '999999999999999')) {
        $global:YAFP_CODEX_CHECK_INTERVAL = $interval
        if ($null -ne (Get-YafpCodexContext) -or $null -ne $script:YafpCodexJob) { throw 'Disabled worker started' }
    }
    $global:YAFP_CODEX_CHECK_INTERVAL = 300
    $script:YafpCodexControl = [hashtable]::Synchronized(@{ Process = $null; Cancelled = $false })
    . (Join-Path $PSScriptRoot '../scripts/windows/codex/context.ps1')
    if (-not $script:YafpCodexControl.ContainsKey('Diagnostic')) { throw 'Old session control not upgraded' }
    $fixture.delay = 1500
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $timer.Restart()
    $context = Get-YafpCodexContext
    if ($context.Text -ne '֍⟳d⟳h' -or $context.Foreground -ne 'DarkGray') {
        throw 'Pending quota must show the loading symbol in gray'
    }
    if ($timer.ElapsedMilliseconds -gt 500) { throw 'Context blocked on quota request' }
    foreach ($theme in @('default', 'minimal', 'light')) {
        $global:YAFP_THEME = $theme
        Import-YafpTheme
        foreach ($style in @('percent', 'symbols')) {
            $global:YAFP_CODEX_VALUE_STYLE = $style
            $output = (@(Write-YafpAiQuota -Context ([pscustomobject]@{ Codex = $context }) 6>&1) |
                ForEach-Object { "$_" }) -join ''
            if ($output -ne '↤[֍⟳d⟳h]') { throw "Pending quota reset placeholders: $theme/$style/$output" }
        }
    }
    $job = $script:YafpCodexJob
    $liveDeadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($null -eq $script:YafpCodexControl.Diagnostic -or
        $script:YafpCodexControl.Diagnostic.Stage -ne 'account/rateLimits/read') {
        if ([DateTime]::UtcNow -gt $liveDeadline) { throw 'Live stage not published' }
        Start-Sleep -Milliseconds 20
    }
    $global:LASTEXITCODE = 7
    $out = (@(Show-YafpCodex --debug 6>&1) | ForEach-Object { "$_" }) -join "`n"
    foreach ($expected in @("Worker: running (job $($job.Id))", 'Stage: account/rateLimits/read',
        'Reason: in-progress', 'ms (running)')) {
        if (-not $out.Contains($expected)) { throw "Missing live diagnostic: $expected" }
    }
    if ($out.Contains('PRIVATE') -or $global:LASTEXITCODE -ne 7 -or
        $script:YafpCodexJob.Id -ne $job.Id) { throw 'Debug affected worker or exit status' }
    $fixture.Remove('delay')
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $null = Get-YafpCodexContext
    . (Join-Path $PSScriptRoot '../scripts/windows/codex/context.ps1')
    $null = Get-YafpCodexContext
    if ($script:YafpCodexJob.Id -ne $job.Id) { throw 'Duplicate worker after reload' }
    $null = Wait-Job $job -Timeout 15
    $context = Get-YafpCodexContext
    if ($null -ne $script:YafpCodexJob -or $context.Sample.Remaining -ne 59) { throw 'Worker not collected' }
    $out = (@(Show-YafpCodex -Diagnostics 6>&1) | ForEach-Object { "$_" }) -join "`n"
    foreach ($expected in @('Worker: idle', 'Stage: parse-limits', 'Reason: ok', 'Server PID:', 'Duration:')) {
        if (-not $out.Contains($expected)) { throw "Missing final diagnostic: $expected" }
    }
    $out = (@(Show-YafpCodex 6>&1) | ForEach-Object { "$_" }) -join "`n"
    $plain = $out -replace '\x1b\[[0-9;]*m', ''
    if (-not $plain.Contains('      5 Hours: 59%') -or -not $plain.Contains('       Weekly: 75%')) {
        throw 'Quota labels must follow window duration'
    }
    if ($out.Contains('Stage:')) { throw 'Default report changed' }
    $savedDiagnostic = $script:YafpCodexControl.Diagnostic
    $script:YafpCodexControl.Diagnostic = $null
    $out = (@(Show-YafpCodex --debug 6>&1) | ForEach-Object { "$_" }) -join "`n"
    if (-not $out.Contains('Reason: no-diagnostics')) { throw 'Legacy worker not supported' }
    $script:YafpCodexControl.Diagnostic = $savedDiagnostic

    $savedSample = $script:YafpCodexSample
    $savedAttempt = $script:YafpCodexAttempt
    try {
        $script:YafpCodexAttempt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        foreach ($theme in @('default', 'minimal', 'light')) {
            $global:YAFP_THEME = $theme
            Import-YafpTheme
            foreach ($style in @('percent', 'symbols')) {
                $global:YAFP_CODEX_VALUE_STYLE = $style
                foreach ($state in @('missing-cli', 'missing-python', 'logged-out', 'unsupported-auth', 'timeout', 'unavailable')) {
                    $script:YafpCodexSample = [pscustomobject]@{ State = $state; Remaining = $null }
                    $context = Get-YafpCodexContext
                    $output = (@(Write-YafpAiQuota -Context ([pscustomobject]@{ Codex = $context }) 6>&1) |
                        ForEach-Object { "$_" }) -join ''
                    if ($output -ne '↤[֍dh]' -or $context.Foreground -ne 'Red') {
                        throw "Incorrect unavailable quota frame: $theme/$style/$state/$output"
                    }
                }
            }
        }
        $global:YAFP_CODEX_VALUE_STYLE = 'symbols'
        foreach ($line in Get-Content (Join-Path $PSScriptRoot 'codex_report_cases.txt')) {
            $state, $icon, $color = $line.Split('|')
            $global:YAFP_CODEX_CHECK_INTERVAL = 300
            $script:YafpCodexJob = $null
            $script:YafpCodexSample = [pscustomobject]@{
                State = $state; Remaining = 74; Primary = 74; Secondary = $null
                CheckedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                ResetsAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 115230
            }
            if ($state -eq 'pending') {
                $script:YafpCodexSample = $null
                $script:YafpCodexJob = [pscustomobject]@{ State = 'Running' }
            }
            elseif ($state -eq 'disabled') { $global:YAFP_CODEX_CHECK_INTERVAL = 0 }
            $out = (@(Show-YafpCodex 6>&1) | ForEach-Object { "$_" }) -join "`n"
            if (-not $out.Contains("$([char]27)[$($color)m$icon $state")) { throw "Report state color/icon: $state" }
            $plain = $out -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
            if ($plain -notmatch '│ +֍ yafp-codex +│\r?\n├─+┤') { throw "Missing Codex title: $state" }
            if (-not $plain.Contains('┌') -or -not $plain.Contains('┘') -or
                -not $plain.Contains("        State: $icon $state")) { throw "Diagnostic framing/state: $state" }
            $body = $plain.Substring($plain.IndexOf('┤') + 1)
            if ($body -notmatch '\S │(?:\r?\n|$)') { throw "Codex frame did not fit its longest row: $state" }
            $remaining = if ($state -eq 'ok') { '74%' } else { '' }
            $reset = if ($state -eq 'ok') { '1d8h' } else { '' }
            if (-not $plain.Contains("    Remaining: $remaining") -or
                -not $plain.Contains("        Reset: $reset")) { throw "Diagnostic values: $state" }
        }
        $script:YafpCodexJob = $null
        $global:YAFP_CODEX_CHECK_INTERVAL = 300
        $script:YafpCodexSample = $savedSample
        $savedReportReset = $savedSample.ResetsAt
        foreach ($reset in @($null, 0)) {
            $script:YafpCodexSample.ResetsAt = $reset
            $out = (@(Show-YafpCodex 6>&1) | ForEach-Object { "$_" }) -join "`n"
            $plain = $out -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
            $expected = if ($null -eq $reset) { '' } else { '0d0h' }
            if (-not $plain.Contains("        Reset: $expected")) { throw 'Missing/expired diagnostic reset' }
        }
        $script:YafpCodexSample = [pscustomobject]@{ State = 'ok'; Remaining = 0; FiveHours = 0; Weekly = 35 }
        $out = (@(Show-YafpCodex -Diagnostics 6>&1) | ForEach-Object { "$_" }) -join "`n"
        if (-not $out.Contains("`e[91m0%") -or -not $out.Contains("`e[93m35%")) { throw 'Window colors' }
        $script:YafpCodexSample = $weeklyOnly
        $out = (@(Show-YafpCodex 6>&1) | ForEach-Object { "$_" }) -join "`n"
        $plain = $out -replace '\x1b\[[0-9;]*m', ''
        if (-not $plain.Contains('      5 Hours: ') -or -not $plain.Contains('       Weekly: 20%')) {
            throw 'Weekly-only report'
        }
        $savedSample.ResetsAt = $savedReportReset
    }
    finally {
        $script:YafpCodexSample = $savedSample; $script:YafpCodexAttempt = $savedAttempt
        $script:YafpCodexJob = $null; $global:YAFP_CODEX_CHECK_INTERVAL = 300
    }

    $global:YAFP_REPOS = 0; $global:YAFP_CLOCK = 0; $global:YAFP_RESOURCE_CHECK_INTERVAL = 0
    $global:YAFP_OSC133 = 0; $global:YAFP_ERROR = 0; $global:YAFP_TITLE = 0
    $writer = (Get-Command Write-YafpText).ScriptBlock
    $script:codexWrites = [Collections.Generic.List[object]]::new()
    foreach ($theme in @('default', 'minimal', 'light')) {
        $global:YAFP_THEME = $theme
        Import-YafpTheme
        foreach ($style in @('percent', 'symbols')) {
            $global:YAFP_CODEX_VALUE_STYLE = $style
            $global:LASTEXITCODE = 7
            $output = (@(prompt 6>&1) | ForEach-Object { "$_" }) -join ''
            $expected = if ($style -eq 'percent') { '֍59% 5d9h' } else { '֍⣦5d9h' }
            if (-not $output.Contains("quota-user↤[$expected]")) { throw "User quota missing: $theme/$style" }
            if ([regex]::Matches($output, '↤\[').Count -ne 1) { throw 'Quota duplicated' }
            if ($global:LASTEXITCODE -ne 7) { throw 'Previous exit code changed' }
        }
        function Write-YafpText {
            param([string]$Text, [string]$ForegroundColor, [object]$BackgroundColor, [switch]$NoNewline)
            $script:codexWrites.Add([pscustomobject]@{
                Text = $Text; Color = $ForegroundColor; Background = $BackgroundColor; NoNewline = $NoNewline
            })
        }
        try {
            $script:codexWrites.Clear()
            Write-YafpAiQuota -Context ([pscustomobject]@{ Codex = (Get-YafpCodexContext) })
            $foreground = if ($theme -eq 'default') { $script:grayColorForeground } else { 'White' }
            $background = if ($theme -eq 'default') { $script:grayColorBackground } else { $null }
            foreach ($index in @(0, 2)) {
                $write = $script:codexWrites[$index]
                if ($write.Color -ne $foreground -or $write.Background -ne $background -or -not $write.NoNewline) {
                    throw 'Frame must match Git colors'
                }
            }
            if ($script:codexWrites[1].Color -ne 'Green' -or $null -ne $script:codexWrites[1].Background) {
                throw 'Quota foreground color incorrect'
            }
        }
        finally { Set-Item Function:Write-YafpText -Value $writer }
    }
    $savedReset = $script:YafpCodexSample.ResetsAt
    $global:YAFP_CODEX_VALUE_STYLE = 'percent'
    $script:YafpCodexSample.ResetsAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - 1
    if ((Get-YafpCodexContext).Text -ne '֍59% 0s') { throw 'Expired reset did not stop at zero' }
    $script:YafpCodexSample.ResetsAt = $null
    if ((Get-YafpCodexContext).Text -ne '֍59%') { throw 'Missing reset must omit countdown' }
    $script:YafpCodexSample.ResetsAt = $savedReset
    $global:YAFP_CODEX_CHECK_INTERVAL = 0
    if ($null -ne (Get-YafpCodexContext)) { throw 'Disabled quota retained context' }
    # Exit cleanup must cancel a private CLI even if its quota request is blocked.
    $fixture.delay = 20000
    $fixture | ConvertTo-Json -Depth 10 | Set-Content $env:YAFP_CODEX_TEST_FIXTURE
    $global:YAFP_CODEX_CHECK_INTERVAL = 300
    $script:YafpCodexAttempt = $null
    $null = Get-YafpCodexContext
    $deadline = [Environment]::TickCount64 + 5000
    while ($null -eq $script:YafpCodexControl.Process -and [Environment]::TickCount64 -lt $deadline) {
        Start-Sleep -Milliseconds 20
    }
    $child = $script:YafpCodexControl.Process
    if ($null -eq $child) { throw 'Cleanup fixture did not start' }
    $childId = $child.Id
    Stop-YafpCodexWorker
    $null = Wait-Job $script:YafpCodexJob -Timeout 3
    if ($script:YafpCodexJob.State -ne 'Completed' -or (Get-Process -Id $childId -ErrorAction Ignore)) {
        throw 'Exit cleanup left a Codex app-server running'
    }
    $global:YAFP_CODEX_CHECK_INTERVAL = 0
    $null = Get-YafpCodexContext
    Write-Output 'ok - PowerShell quota lifecycle, all themes, Braille, inclusive colors, and exit status'
}
finally {
    $env:PATH = $originalPath
    if ($null -ne $script:YafpCodexJob) { Remove-Job $script:YafpCodexJob -Force -ErrorAction Ignore }
    Remove-Item -Recurse -Force $temporary
    Remove-Item Env:YAFP_CODEX_TEST_FIXTURE, Env:YAFP_CODEX_TEST_LOG -ErrorAction Ignore
}
