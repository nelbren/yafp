# This file runs only inside the background job. Never return account identifiers.
param([int]$TimeoutMilliseconds = 10000, [hashtable]$Control = $null, [long]$Attempt = 0)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Off
$sample = [pscustomobject]@{
    CheckedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    State = 'unavailable'; Groups = @{}
    Diagnostic = $null
}
$process = $null
$timer = [Diagnostics.Stopwatch]::StartNew()
$attemptAt = if ($Attempt -gt 0) { $Attempt } else { $sample.CheckedAt }
$diagnostic = @{ Stage = 'locate-cli'; Reason = 'in-progress'; CliPid = 0 }
function Publish-YafpAntigravityDiagnostic {
    $snapshot = [pscustomobject]@{
        CheckedAt = $attemptAt
        Stage = $diagnostic.Stage; Reason = $diagnostic.Reason
        Duration = $timer.ElapsedMilliseconds; CliPid = $diagnostic.CliPid
    }
    $sample.Diagnostic = $snapshot
    if ($null -ne $Control) { $Control.Diagnostic = $snapshot }
}
try {
    Publish-YafpAntigravityDiagnostic
    if ($null -ne $Control -and $Control.Cancelled) {
        $diagnostic.Reason = 'cancelled'; return $sample
    }
    $command = Get-Command agy -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if ($null -eq $command) {
        $diagnostic.Reason = 'missing-cli'; $sample.State = 'missing-cli'; return $sample
    }
    $diagnostic.Stage = 'start-cli'
    Publish-YafpAntigravityDiagnostic
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $command.Source
    $start.ArgumentList.Add('usage')
    $start.ArgumentList.Add('--json')
    # npm installs a .cmd launcher on Windows; native binaries run directly.
    if ($IsWindows -and [IO.Path]::GetExtension($command.Source) -in @('.cmd', '.bat')) {
        $start.FileName = $env:ComSpec
        $start.ArgumentList.Clear()
        $start.Arguments = '/d /s /c ""' + $command.Source + '" usage --json"'
    }
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    $null = $process.Start()
    $diagnostic.CliPid = $process.Id
    if ($null -ne $Control) {
        $Control.Process = $process
        if ($Control.Cancelled) { $diagnostic.Reason = 'cancelled'; throw 'Worker cancelled' }
    }
    # Drain stderr without logging it or letting a full pipe block the server.
    $stderr = $process.StandardError.ReadToEndAsync()
    $process.StandardInput.Close()
    $outputTask = $process.StandardOutput.ReadToEndAsync()
    $diagnostic.Stage = 'usage'
    Publish-YafpAntigravityDiagnostic
    if (-not $process.WaitForExit($TimeoutMilliseconds) -or -not $outputTask.Wait(500)) {
        throw [TimeoutException]::new()
    }
    if ($process.ExitCode -ne 0) {
        $diagnostic.Reason = 'cli-error'
        return $sample
    }
    $diagnostic.Reason = 'invalid-response'
    $payload = ConvertFrom-Json -InputObject $outputTask.Result -AsHashtable
    if ($payload.status -ne 'SUCCESS' -or $payload.command.name -ne 'usage') { return $sample }
    $limits = @{}
    foreach ($group in $payload.command.data.groups) {
        foreach ($bucket in $group.buckets) {
            if ($bucket.id -cnotin 'gemini-5h','gemini-weekly','3p-5h','3p-weekly') { continue }
            $fraction = $bucket.remaining_fraction
            if (($fraction -isnot [long] -and $fraction -isnot [double] -and $fraction -isnot [int]) -or
                [double]::IsNaN($fraction) -or $fraction -lt 0 -or $fraction -gt 1) { continue }
            $reset = $null
            $stamp = [DateTimeOffset]::MinValue
            $raw = $bucket.reset_time
            if ($raw -is [datetime] -and $raw.Kind -ne 'Unspecified') {
                $stamp = [DateTimeOffset]$raw
            }
            elseif ($raw -is [string] -and $raw -match '(Z|[+-]\d\d:\d\d)$') {
                $null = [DateTimeOffset]::TryParse($raw, [ref]$stamp)
            }
            $epoch = $stamp.ToUnixTimeSeconds()
            if ($epoch -gt 0 -and $epoch -le 9999999999) { $reset = $epoch }
            $limits[$bucket.id] = [pscustomobject]@{
                Remaining = [int][Math]::Floor([decimal]::Parse($fraction.ToString('R', [cultureinfo]::InvariantCulture), [Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture) * 100)
                ResetsAt = $reset
            }
        }
    }
    $diagnostic.Reason = 'no-valid-limits'
    foreach ($prefix in 'gemini','3p') {
        $short = $limits["$prefix-5h"]
        $weekly = $limits["$prefix-weekly"]
        $selected = $short
        if ($null -eq $short -or ($null -ne $weekly -and $weekly.Remaining -lt $short.Remaining)) {
            $selected = $weekly
        }
        if ($null -ne $selected) {
            $sample.Groups[$prefix] = [pscustomobject]@{
                Remaining = $selected.Remaining; ResetsAt = $selected.ResetsAt
                Primary = $short.Remaining; Secondary = $weekly.Remaining
            }
            $sample.State = 'ok'
            $diagnostic.Reason = 'ok'
        }
    }
}
catch [TimeoutException] { $diagnostic.Reason = 'timeout'; $sample.State = 'timeout' }
catch {
    if ($diagnostic.Reason -eq 'in-progress') {
        $diagnostic.Reason = if ($diagnostic.Stage -eq 'start-cli') { 'cli-start-failed' } else { 'io-error' }
    }
    $sample.State = 'unavailable'
}
finally {
    if ($null -ne $process) {
        try {
            if (-not $process.HasExited) { $process.Kill($true) }
            $null = $process.WaitForExit(1000)
            $null = $stderr
        }
        catch {
            if ($diagnostic.CliPid -gt 0) { $diagnostic.Reason = 'cleanup-failed' }
            $sample.State = 'unavailable'
        }
        $process.Dispose()
    }
    if ($null -ne $Control) { $Control.Process = $null }
    Publish-YafpAntigravityDiagnostic
}
$sample
