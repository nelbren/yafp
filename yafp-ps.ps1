# Yet Another Fancy Prompt for PowerShell
#
# v0.9.2 - 2026-12-26 - nelbren@nelbren.com
#
# Provides a themed prompt with Git and Python virtual environment information.

Set-StrictMode -Version Latest

$script:YafpRemoteExpansionRow = $null
$script:YafpScriptPath = $PSCommandPath
$script:YafpRoot = Split-Path -Parent $script:YafpScriptPath
$cfg = Join-Path $script:YafpRoot 'yafp-cfg.ps1'
if (Test-Path -LiteralPath $cfg -PathType Leaf) {
    . $cfg
}

if (-not (Get-Variable DEV -Scope Global -ErrorAction Ignore)) {
    $global:DEV = 'ndev-'
}
if (-not (Get-Variable PRO -Scope Global -ErrorAction Ignore)) {
    $global:PRO = 'npro-'
}
if (-not (Get-Variable YAFP_REPOS -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_REPOS = 1
}
if (-not (Get-Variable YAFP_PVENV -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_PVENV = 1
}
if (-not (Get-Variable YAFP_ERROR -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_ERROR = 1
}
if (-not (Get-Variable YAFP_TITLE -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_TITLE = 1
}
if (-not (Get-Variable YAFP_DARKC -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_DARKC = 1
}
if (-not (Get-Variable YAFP_CLOCK -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_CLOCK = 1
}
if (-not (Get-Variable YAFP_OSC133 -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_OSC133 = 1
}
if (-not (Get-Variable YAFP_THEME -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_THEME = 'default'
}
if (-not (Get-Variable YAFP_REMOTE_CHECK_INTERVAL -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_REMOTE_CHECK_INTERVAL = 300
}
if (-not (Get-Variable YAFP_REMOTE_COUNTDOWN_STYLE -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_REMOTE_COUNTDOWN_STYLE = 'numeric'
}
if (-not (Get-Variable YAFP_STATUS_PROGRESS_STYLE -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_STATUS_PROGRESS_STYLE = 'blocks'
}
if (-not (Get-Variable YAFP_DEVEL -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_DEVEL = 0
}
if (-not (Get-Variable YAFP_AUTO_RELOAD -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_AUTO_RELOAD = 1
}
if (-not (Get-Variable YAFP_STATS_ON_EXIT -Scope Global -ErrorAction Ignore)) {
    $global:YAFP_STATS_ON_EXIT = 1
}
if (-not (Get-Variable YafpSessionStartedAt -Scope Script `
        -ErrorAction Ignore)) {
    $script:YafpSessionStartedAt = `
        [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
}
if (-not (Get-Variable YafpRemoteConnectivityState -Scope Script `
        -ErrorAction Ignore)) {
    $script:YafpRemoteConnectivityState = 'unknown'
}

. (Join-Path $script:YafpRoot 'scripts/windows/resources/context.ps1')
if (Test-Path (Join-Path $script:YafpRoot 'scripts/windows/ai/render.ps1')) {
    . (Join-Path $script:YafpRoot 'scripts/windows/ai/render.ps1')
}
if (Test-Path (Join-Path $script:YafpRoot 'scripts/windows/codex/context.ps1')) {
    . (Join-Path $script:YafpRoot 'scripts/windows/codex/context.ps1')
}
if (Test-Path (Join-Path $script:YafpRoot 'scripts/windows/antigravity/context.ps1')) {
    . (Join-Path $script:YafpRoot 'scripts/windows/antigravity/context.ps1')
}
if (Test-Path (Join-Path $script:YafpRoot 'scripts/windows/update/context.ps1')) {
    . (Join-Path $script:YafpRoot 'scripts/windows/update/context.ps1')
}
if (-not (Get-Variable YafpRemoteOfflineAcknowledged -Scope Script `
        -ErrorAction Ignore)) {
    $script:YafpRemoteOfflineAcknowledged = $false
}

function Write-YafpText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,
        [Parameter(Mandatory)]
        [string]$ForegroundColor,
        [AllowNull()]
        [object]$BackgroundColor,
        [switch]$NoNewline
    )

    # Keep unspecified backgrounds null. Write-Host fills them from RawUI on
    # Windows, which would turn a transparent diagnostic into an explicit color.
    $message = [Management.Automation.HostInformationMessage]::new()
    $message.Message = $Text
    $message.ForegroundColor = [ConsoleColor]$ForegroundColor
    $message.NoNewLine = $true
    if (-not [string]::IsNullOrEmpty($BackgroundColor)) {
        $message.BackgroundColor = [ConsoleColor]$BackgroundColor
    }
    # ConsoleColor names use the terminal palette; banner colors must be exact.
    $rgb = if ($ForegroundColor -eq 'White' -and $BackgroundColor -eq 'DarkGreen') {
        "$([char]27)[0;48;2;0;128;0;38;2;255;255;255m"
    }
    elseif ($ForegroundColor -eq 'Black' -and $BackgroundColor -eq 'Yellow') {
        "$([char]27)[0;48;2;255;255;0;38;2;0;0;0m"
    }
    else { '' }
    if ($rgb) {
        $message.Message = "$rgb$Text$([char]27)[0m"
    }
    $PSCmdlet.WriteInformation($message, [string[]]@('PSHOST'))
    if (-not $NoNewline) {
        # Reset the colors before scrolling creates a new terminal row.
        $newline = [Management.Automation.HostInformationMessage]::new()
        $newline.Message = ''
        $newline.NoNewLine = $false
        $PSCmdlet.WriteInformation($newline, [string[]]@('PSHOST'))
    }
}

function Get-YafpOsc133Sequence {
    param([Parameter(Mandatory)][string]$Payload)

    if ($global:YAFP_OSC133 -ne 1) {
        return ''
    }

    return "$([char]27)]133;$Payload$([char]7)"
}

function Write-YafpOsc133Sequence {
    param([Parameter(Mandatory)][string]$Payload)

    $sequence = Get-YafpOsc133Sequence -Payload $Payload
    if ($sequence) {
        Write-Host $sequence -NoNewline
    }
}

function Get-YafpDisplayPath {
    $currentPath = "$(Get-Location)"
    $homePath = "$HOME".TrimEnd('\', '/')
    $comparison = [StringComparison]::OrdinalIgnoreCase

    if ($currentPath.Equals($homePath, $comparison)) {
        return '~'
    }

    if ($currentPath.Length -gt $homePath.Length -and
        $currentPath.StartsWith($homePath, $comparison)) {
        $separator = $currentPath[$homePath.Length]
        if ($separator -eq '\' -or $separator -eq '/') {
            return "~$($currentPath.Substring($homePath.Length))"
        }
    }

    return $currentPath
}

function Import-YafpTheme {
    $themeFile = Join-Path $script:YafpRoot `
        "themes/$($global:YAFP_THEME).ps1"
    if (-not (Test-Path -LiteralPath $themeFile -PathType Leaf)) {
        $themeFile = Join-Path $script:YafpRoot 'themes/default.ps1'
    }
    if (-not (Test-Path -LiteralPath $themeFile -PathType Leaf)) {
        throw "YAFP theme file not found: $themeFile"
    }

    . $themeFile
}

if (-not (Get-Variable prevHistCount -Scope Script -ErrorAction Ignore)) {
    try {
        $script:prevHistCount = @(Get-History).Count
    }
    catch {
        $script:prevHistCount = 0
    }
}
if (-not (Get-Variable promptRan -Scope Script -ErrorAction Ignore)) {
    $script:promptRan = $false
}
if (-not (Get-Variable previous_timestamp -Scope Script -ErrorAction Ignore)) {
    $script:previous_timestamp = ''
}
if (-not (Get-Variable YafpInitialRemoteCheckPending `
        -Scope Script -ErrorAction Ignore)) {
    $script:YafpInitialRemoteCheckPending = $true
}
if (-not (Get-Variable YafpCommandsTotal -Scope Script -ErrorAction Ignore)) {
    $script:YafpCommandsTotal = 0
    $script:YafpCommandsSucceeded = 0
    $script:YafpCommandsFailed = 0
}
if (-not (Get-Variable YafpCommandStatsLastHistoryId `
        -Scope Script -ErrorAction Ignore)) {
    $lastHistory = Get-History -Count 1 -ErrorAction Ignore
    $script:YafpCommandStatsLastHistoryId = if ($lastHistory) {
        $lastHistory.Id
    }
    else {
        0
    }
}
if (-not (Get-Variable YafpExitEventRegistered `
        -Scope Script -ErrorAction Ignore)) {
    $script:YafpExitEventRegistered = $false
}

function Update-YafpCommandStats {
    param(
        [int]$HistoryId,
        [bool]$WasEmpty,
        [bool]$HadError
    )

    if ($WasEmpty -or $HistoryId -le 0 -or
        $HistoryId -eq $script:YafpCommandStatsLastHistoryId) {
        return $false
    }

    $script:YafpCommandStatsLastHistoryId = $HistoryId
    $script:YafpCommandsTotal++
    if ($HadError) {
        $script:YafpCommandsFailed++
    }
    else {
        $script:YafpCommandsSucceeded++
    }
    return $true
}

function Write-YafpDevelopmentMetrics {
    param(
        [Parameter(Mandatory)]
        [object]$Development
    )

    if ($Development.Total -lt 50) {
        $icon = ''
        $style = [pscustomobject]@{
            Foreground = 'Green'
            Background = $null
        }
    }
    elseif ($Development.Total -lt 200) {
        $icon = ''
        $style = Get-YafpSeverityStyle -Severity warning
    }
    else {
        $icon = ''
        $style = Get-YafpSeverityStyle -Severity error
    }

    $text = "$icon$($Development.Total)ms | " +
        "$($Development.General) " +
        "$($Development.Git) " +
        "$($Development.Venv) " +
        "$($Development.Error) " +
        "$($Development.Timer)"
    Write-YafpText -Text $text -ForegroundColor $style.Foreground `
        -BackgroundColor $style.Background
}
if (-not (Get-Variable YafpRemoteJobs -Scope Script -ErrorAction Ignore)) {
    $script:YafpRemoteJobs = @{}
}
if (-not (Get-Variable YafpRemoteCountdownColorIndex `
        -Scope Script -ErrorAction Ignore)) {
    $script:YafpRemoteCountdownColorIndex = 0
}

function Get-VarSafe {
    param($Name, $Scope, $Default)

    $variable = Get-Variable -Name $Name -Scope $Scope -ErrorAction Ignore
    if ($variable) {
        return $variable.Value
    }
    return $Default
}

function Test-LastInputWasEmpty {
    $cur = 0
    try {
        $cur = @(Get-History).Count
    }
    catch {
        $cur = 0
    }

    $justEnter = $script:promptRan -and ($cur -eq $script:prevHistCount)
    $script:prevHistCount = $cur
    $script:promptRan = $true
    return $justEnter
}

function Get-LastCommandStatus {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSAvoidUsingEmptyCatchBlock',
        '',
        Justification = 'YAFP is an interactive prompt: unavailable history is optional context and must degrade silently instead of interrupting or adding noise to the console.'
    )]
    param(
        [bool]$PreviousSucceeded,
        [int]$NativeExitCode,
        [bool]$WasEmpty,
        [int]$DefaultInternalCode = 1
    )

    if ($WasEmpty) {
        return [pscustomobject]@{ HadError = $false; Code = 0 }
    }

    $lastId = $null
    try {
        $history = Get-History -Count 1 -ErrorAction Stop
        if ($history) {
            $lastId = $history.Id
        }
    }
    catch {}

    $errorForLastCommand = $null
    if ($lastId -and $Error.Count -gt 0) {
        foreach ($record in @($Error)) {
            if ($record -isnot [System.Management.Automation.ErrorRecord]) {
                continue
            }
            if ($record.InvocationInfo -and
                $record.InvocationInfo.HistoryId -ge 0 -and
                $record.InvocationInfo.HistoryId -eq $lastId) {
                $errorForLastCommand = $record
                break
            }
        }
    }

    if (-not $PreviousSucceeded) {
        $code = if ($NativeExitCode -ne 0) {
            $NativeExitCode
        }
        else {
            $DefaultInternalCode
        }
        return [pscustomobject]@{ HadError = $true; Code = $code }
    }
    if ($errorForLastCommand) {
        return [pscustomobject]@{ HadError = $true; Code = $DefaultInternalCode }
    }

    return [pscustomobject]@{ HadError = $false; Code = 0 }
}

function Get-YafpVenvContext {
    if ($global:YAFP_PVENV -ne 1 -or -not $env:VIRTUAL_ENV) {
        return $null
    }
    return Split-Path $env:VIRTUAL_ENV -Leaf
}

function Clear-YafpRemoteJobs {
    foreach ($key in @($script:YafpRemoteJobs.Keys)) {
        $knownJob = $script:YafpRemoteJobs[$key]
        if ($knownJob.State -in @('Completed', 'Failed', 'Stopped')) {
            Remove-Job -Job $knownJob -Force -ErrorAction Ignore
            $script:YafpRemoteJobs.Remove($key)
        }
    }
}

function Start-YafpRemoteCheck {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSAvoidUsingEmptyCatchBlock',
        '',
        Justification = 'YAFP remote status is a best-effort background feature by design; worker failures must not block or write into the interactive prompt, and cleanup is handled by finally.'
    )]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [Parameter(Mandatory)][string]$LocalRef,
        [Parameter(Mandatory)][string]$Upstream,
        [Parameter(Mandatory)][string]$RemoteName,
        [Parameter(Mandatory)][string]$CacheFile
    )

    Clear-YafpRemoteJobs

    if ($script:YafpRemoteJobs.ContainsKey($CacheFile)) {
        return 'pending'
    }

    $lockDir = "$CacheFile.lock"
    if (Test-Path -LiteralPath $lockDir -PathType Container) {
        $staleAfter = [Math]::Max(
            [int]$global:YAFP_REMOTE_CHECK_INTERVAL * 2,
            600
        )
        $lockAge = ([DateTime]::UtcNow -
            (Get-Item -LiteralPath $lockDir).LastWriteTimeUtc).TotalSeconds
        if ($lockAge -lt $staleAfter) {
            return 'pending'
        }
        Remove-Item -LiteralPath $lockDir -Force -ErrorAction Ignore
        if (Test-Path -LiteralPath $lockDir) {
            return
        }
    }

    $job = Start-Job -ScriptBlock {
        param($repoRoot, $localRef, $upstream, $remoteName, $cacheFile)

        $lockDir = "$cacheFile.lock"
        $hasLock = $false
        $tempFile = $null
        try {
            $null = New-Item -ItemType Directory -Path $lockDir `
                -ErrorAction Stop
            $hasLock = $true

            $env:GIT_TERMINAL_PROMPT = '0'
            $env:GIT_ASKPASS = ''
            $null = & git -C $repoRoot -c credential.interactive=never `
                fetch --quiet --no-tags -- $remoteName 2>$null
            $fetchSucceeded = $LASTEXITCODE -eq 0

            $ahead = 0
            $behind = 0
            $state = 'error'
            if ($fetchSucceeded) {
                $rawCounts = & git -C $repoRoot rev-list --left-right `
                    --count "$localRef...$upstream" 2>$null
                if ($LASTEXITCODE -eq 0 -and
                    "$rawCounts" -match '^\s*(\d+)\s+(\d+)\s*$') {
                    $ahead = [int]$Matches[1]
                    $behind = [int]$Matches[2]
                    if ($ahead -gt 0 -and $behind -gt 0) {
                        $state = 'diverged'
                    }
                    elseif ($behind -gt 0) {
                        $state = 'behind'
                    }
                    elseif ($ahead -gt 0) {
                        $state = 'ahead'
                    }
                    else {
                        $state = 'current'
                    }
                }
            }

            $currentOid = & git -C $repoRoot rev-parse $localRef 2>$null
            $currentUpstreamOid = & git -C $repoRoot rev-parse `
                $upstream 2>$null
            $checkedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
            $line = @(
                $checkedAt
                $state
                $ahead
                $behind
                $localRef
                $upstream
                "$currentOid"
                "$currentUpstreamOid"
            ) -join "`t"

            $tempFile = "$cacheFile.$([guid]::NewGuid().ToString('N')).tmp"
            $encoding = [Text.UTF8Encoding]::new($false)
            [IO.File]::WriteAllText($tempFile, "$line`n", $encoding)
            Move-Item -LiteralPath $tempFile -Destination $cacheFile -Force
            $tempFile = $null
        }
        catch {}
        finally {
            if ($tempFile -and (Test-Path -LiteralPath $tempFile)) {
                Remove-Item -LiteralPath $tempFile -Force -ErrorAction Ignore
            }
            if ($hasLock) {
                Remove-Item -LiteralPath $lockDir -Force -ErrorAction Ignore
            }
        }
    } -ArgumentList $RepoRoot, $LocalRef, $Upstream, $RemoteName, $CacheFile

    $script:YafpRemoteJobs[$CacheFile] = $job
    return 'requested'
}

function Test-YafpGitCommand {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSAvoidUsingEmptyCatchBlock',
        '',
        Justification = 'YAFP treats command-history text that PowerShell cannot parse as a non-Git command by design, without surfacing parser noise in the prompt.'
    )]
    param(
        [AllowEmptyString()][string]$CommandLine,
        [Parameter(Mandatory)][string[]]$Actions
    )

    if ([string]::IsNullOrWhiteSpace($CommandLine)) {
        return $false
    }

    try {
        $tokens = $null
        $parseErrors = $null
        $ast = [Management.Automation.Language.Parser]::ParseInput(
            $CommandLine,
            [ref]$tokens,
            [ref]$parseErrors
        )
        if ($parseErrors.Count -gt 0) {
            return $false
        }

        $commands = $ast.FindAll({
            param($node)
            $node -is [Management.Automation.Language.CommandAst]
        }, $true)

        foreach ($command in $commands) {
            if ($command.GetCommandName() -notin @('git', 'git.exe')) {
                continue
            }

            $elements = @($command.CommandElements | Select-Object -Skip 1)
            for ($index = 0; $index -lt $elements.Count; $index++) {
                $argument = $elements[$index].Extent.Text.Trim("'`"")
                if ($argument -in @(
                    '-C', '-c', '--git-dir', '--work-tree',
                    '--namespace', '--exec-path'
                )) {
                    $index++
                    continue
                }
                if ($argument.StartsWith('-')) {
                    continue
                }
                return $argument -in $Actions
            }
        }
    }
    catch {}

    return $false
}

function Test-YafpGitSyncCommand {
    param([AllowEmptyString()][string]$CommandLine)

    return Test-YafpGitCommand -CommandLine $CommandLine `
        -Actions @('push', 'fetch', 'pull')
}

function Test-YafpGitPullCommand {
    param([AllowEmptyString()][string]$CommandLine)

    return Test-YafpGitCommand -CommandLine $CommandLine -Actions @('pull')
}

function Get-YafpCurrentCommit {
    $gitCommand = Get-Command git -ErrorAction Ignore
    if (-not $gitCommand) {
        return ''
    }

    $commit = & $gitCommand -C $script:YafpRoot `
        rev-parse --verify HEAD 2>$null
    if ($LASTEXITCODE -ne 0) {
        return ''
    }
    return "$commit".Trim()
}

function Invoke-YafpReload {
    param([switch]$Quiet)

    $tokens = $null
    $parseErrors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile(
        $script:YafpScriptPath,
        [ref]$tokens,
        [ref]$parseErrors
    )
    if ($parseErrors.Count -gt 0) {
        throw "Cannot reload YAFP because its PowerShell file does not parse"
    }
    $functionNames = @(
        $ast.FindAll({
            param($node)
            $node -is [Management.Automation.Language.FunctionDefinitionAst]
        }, $true) | ForEach-Object Name | Sort-Object -Unique
    )

    . $script:YafpScriptPath

    foreach ($functionName in $functionNames) {
        $unscopedName = $functionName -replace '^(global|script|local):', ''
        $function = Get-Item -LiteralPath "Function:$unscopedName" `
            -ErrorAction Ignore
        if ($function) {
            Set-Item -LiteralPath "Function:global:$unscopedName" `
                -Value $function.ScriptBlock -Force
        }
    }
    if (-not $Quiet) {
        . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
        Write-YafpPreviewFrame -Text "`e[92m YAFP reloaded in the current shell.`e[0m" -FitContent -Title ' yafp-reload'
    }
}

function Invoke-YafpAutoReload {
    param(
        [AllowEmptyString()][string]$CommandLine,
        [bool]$CommandSucceeded
    )

    if ($global:YAFP_AUTO_RELOAD -ne 1 -or
        -not $CommandSucceeded -or
        [string]::IsNullOrEmpty($script:YafpLoadedCommit) -or
        -not (Test-YafpGitPullCommand -CommandLine $CommandLine)) {
        return $false
    }

    $currentCommit = Get-YafpCurrentCommit
    if ([string]::IsNullOrEmpty($currentCommit) -or
        $currentCommit -eq $script:YafpLoadedCommit) {
        return $false
    }

    Invoke-YafpReload -Quiet
    return $true
}

function Get-YafpRemoteContext {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSAvoidUsingEmptyCatchBlock',
        '',
        Justification = 'YAFP is designed to keep rendering when optional remote cache reads or background checks fail; the remote state falls back to unavailable or error without polluting the console.'
    )]
    param(
        [Parameter(Mandatory)][string]$RepoRoot,
        [Parameter(Mandatory)][string]$Branch,
        [switch]$ForceRefresh
    )

    Clear-YafpRemoteJobs

    $interval = 0
    if (-not [int]::TryParse(
        "$global:YAFP_REMOTE_CHECK_INTERVAL",
        [ref]$interval
    ) -or $interval -le 0) {
        return $null
    }

    $localRef = git -C $RepoRoot symbolic-ref -q HEAD 2>$null
    $upstream = git -C $RepoRoot rev-parse --abbrev-ref `
        --symbolic-full-name '@{upstream}' 2>$null
    $remoteName = git -C $RepoRoot config --get `
        "branch.$Branch.remote" 2>$null
    if (-not $localRef) {
        return $null
    }
    if (-not $upstream) {
        $null = git -C $RepoRoot rev-parse --verify -q HEAD 2>$null
        if ($LASTEXITCODE -ne 0) {
            return [pscustomobject]@{
                State = 'no-commits'
                Ahead = 0
                Behind = 0
                Upstream = ''
                CheckedAt = 0L
                Refreshing = $false
                RefreshIn = $null
                ConnectionAnnouncement = $false
            }
        }
        # A local-only repository has no publishing destination to warn about.
        $remotes = @(git -C $RepoRoot remote 2>$null)
        if ($remotes.Count -gt 0) {
            return [pscustomobject]@{
                State = 'no-upstream'
                Ahead = 0
                Behind = 0
                Upstream = ''
                CheckedAt = 0L
                Refreshing = $false
                RefreshIn = $null
                ConnectionAnnouncement = $false
            }
        }
        return $null
    }
    if (-not $remoteName -or $remoteName -eq '.') {
        return $null
    }

    $gitDir = git -C $RepoRoot rev-parse --absolute-git-dir 2>$null
    $currentOids = @(git -C $RepoRoot rev-parse $localRef $upstream 2>$null)
    $currentOid = $currentOids | Select-Object -First 1
    $currentUpstreamOid = $currentOids | Select-Object -Skip 1 -First 1
    if (-not $gitDir -or -not $currentOid -or -not $currentUpstreamOid) {
        return $null
    }

    $cacheFile = Join-Path "$gitDir" 'yafp-remote-status'
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $checkedAt = 0L
    $remoteContext = $null

    if (Test-Path -LiteralPath $cacheFile -PathType Leaf) {
        try {
            $fields = ([IO.File]::ReadAllText($cacheFile).TrimEnd()) -split "`t", 8
            if ($fields.Count -eq 8 -and
                [long]::TryParse($fields[0], [ref]$checkedAt) -and
                $fields[2] -match '^\d+$' -and $fields[3] -match '^\d+$' -and
                $fields[4] -eq "$localRef" -and
                $fields[5] -eq "$upstream" -and
                $fields[6] -eq "$currentOid" -and
                $fields[7] -eq "$currentUpstreamOid") {
                $cacheAge = [Math]::Max(0L, $now - $checkedAt)
                $remoteContext = [pscustomobject]@{
                    State = $fields[1]
                    Ahead = [int]$fields[2]
                    Behind = [int]$fields[3]
                    Upstream = $fields[5]
                    CheckedAt = $checkedAt
                    Refreshing = $false
                    RefreshIn = [Math]::Max(
                        0L,
                        [long]$interval - $cacheAge
                    )
                }
            }
        }
        catch {}
    }

    if ($ForceRefresh -or -not $remoteContext -or
        ($now - $checkedAt) -ge $interval) {
        $requestState = $null
        $checkRequested = $false
        try {
            $requestState = Start-YafpRemoteCheck -RepoRoot $RepoRoot -LocalRef "$localRef" `
                -Upstream "$upstream" -RemoteName "$remoteName" `
                -CacheFile $cacheFile
            $checkRequested = [bool]$requestState
        }
        catch {}

        if (-not $remoteContext) {
            $remoteContext = [pscustomobject]@{
                State = if ($checkRequested) { 'checking' } else { 'error' }
                Ahead = 0
                Behind = 0
                Upstream = "$upstream"
                CheckedAt = 0L
                Refreshing = $false
                RefreshIn = $null
            }
        }
        elseif ($checkRequested) {
            $remoteContext.Refreshing = $true
            $remoteContext.RefreshIn = 0L
        }
    }


    if ($ForceRefresh -and $remoteContext) {
        $remoteContext | Add-Member -NotePropertyName RequestState -NotePropertyValue $requestState -Force
    }
    $jobIsRunning = $script:YafpRemoteJobs.ContainsKey($cacheFile) -and
        $script:YafpRemoteJobs[$cacheFile].State -notin @(
            'Completed', 'Failed', 'Stopped'
        )
    $lockExists = Test-Path -LiteralPath "$cacheFile.lock" `
        -PathType Container
    if ($remoteContext -and ($jobIsRunning -or $lockExists)) {
        $remoteContext.Refreshing = $true
        $remoteContext.RefreshIn = 0L
    }

    $announceConnection = $false
    if ($remoteContext -and $remoteContext.State -eq 'error') {
        $script:YafpRemoteConnectivityState = 'offline'
    }
    elseif ($remoteContext -and
        -not $remoteContext.Refreshing -and
        $remoteContext.CheckedAt -ge $script:YafpSessionStartedAt -and
        $remoteContext.State -in @('current', 'ahead', 'behind', 'diverged')) {
        $announceConnection = `
            $script:YafpRemoteConnectivityState -ne 'online'
        if ($announceConnection) { $script:YafpCodexAttempt = $null; $script:YafpAntigravityAttempt = $null }
        $script:YafpRemoteConnectivityState = 'online'
        $script:YafpRemoteOfflineAcknowledged = $false
    }
    if ($remoteContext) {
        $remoteContext | Add-Member -NotePropertyName ConnectionAnnouncement `
            -NotePropertyValue $announceConnection -Force
    }

    return $remoteContext
}

function Format-YafpRemoteStateLabel {
    param(
        [AllowEmptyString()][string]$State,
        [int]$Ahead = 0,
        [int]$Behind = 0
    )

    switch ($State) {
        'no-commits' { '○0 No commits' }
        'no-upstream' { '⇡? No upstream' }
        'current' { ' Up to date' }
        'ahead' { "⇡$Ahead Ahead" }
        'behind' { "⇣$Behind Behind" }
        'diverged' { "⇡$Ahead⇣$Behind Diverged" }
        'checking' { '… Checking' }
        # Anterior: ☒🌐︎ Remote check failed
        'error' { ' Remote check failed' }
        default { '— unavailable' }
    }
}

function Get-YafpRemoteStateColor {
    param(
        [AllowEmptyString()][string]$State,
        [bool]$Refreshing = $false
    )

    if ($Refreshing) {
        return 'Yellow'
    }

    switch ($State) {
        'current' { 'Green' }
        { $_ -in @('no-commits', 'no-upstream', 'ahead', 'checking') } { 'Yellow' }
        { $_ -in @('behind', 'diverged', 'error') } { 'Red' }
        default { $null }
    }
}

function Get-YafpRemoteTimerStyle {
    param(
        [Parameter(Mandatory)][long]$Remaining,
        [Parameter(Mandatory)][int]$Interval
    )

    $remainingPercent = ([double]$Remaining * 100) / $Interval
    if ($remainingPercent -ge 66) {
        return [pscustomobject]@{ Emoji = ''; Color = 'Green' }
    }
    if ($remainingPercent -ge 33) {
        return [pscustomobject]@{ Emoji = ''; Color = 'Yellow' }
    }
    return [pscustomobject]@{ Emoji = ''; Color = 'Red' }
}

function Get-YafpBrailleProgressSymbol {
    param([ValidateRange(1, 8)][int]$Level)

    return @('', '⡀', '⣀', '⣄', '⣤', '⣦', '⣶', '⣷', '⣿')[$Level]
}

function Get-YafpNextCheckColor {
    return 'Yellow'
}

function Get-YafpCurrentTimeColor {
    return 'White'
}

function Format-YafpRemoteStatusReport {
    param(
        [AllowEmptyString()][string]$State,
        [int]$Ahead = 0,
        [int]$Behind = 0,
        [bool]$Refreshing = $false,
        [AllowNull()][object]$Remaining,
        [int]$Interval,
        [long]$Now
    )

    $stateLabel = Format-YafpRemoteStateLabel -State $State `
        -Ahead $Ahead -Behind $Behind
    if ($Refreshing) {
        $stateLabel = " Refreshing · last: $stateLabel"
    }
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add("       Remote: $stateLabel")

    $remainingSeconds = 0L
    if ($Interval -le 0 -or $null -eq $Remaining -or
        -not [long]::TryParse("$Remaining", [ref]$remainingSeconds) -or
        $remainingSeconds -lt 0 -or $Now -lt 0) {
        $lines.Add('        Timer: unavailable')
        $lines.Add(' Current time: unavailable')
        $lines.Add('   Next check: unavailable')
        return $lines.ToArray()
    }

    $remainingSeconds = [Math]::Min($remainingSeconds, [long]$Interval)
    $timerStyle = Get-YafpRemoteTimerStyle `
        -Remaining $remainingSeconds -Interval $Interval
    $elapsed = [long]$Interval - $remainingSeconds
    $percent = [int][Math]::Round(
        ([double]$elapsed * 100) / $Interval,
        [MidpointRounding]::AwayFromZero
    )
    if ($global:YAFP_STATUS_PROGRESS_STYLE -eq 'symbols') {
        $progressUnits = [int][Math]::Round(
            ([double]$percent * 80) / 100,
            [MidpointRounding]::AwayFromZero
        )
        $filled = [Math]::Floor($progressUnits / 8)
        $partial = $progressUnits % 8
        $progress = '⣿' * $filled
        if ($partial -gt 0) {
            $progress += Get-YafpBrailleProgressSymbol -Level $partial
        }
        $progress += ' ' * (10 - $filled - [int]($partial -gt 0))
    }
    else {
        $filled = [int][Math]::Round(
            ([double]$percent * 10) / 100,
            [MidpointRounding]::AwayFromZero
        )
        $progress = ('█' * $filled) + ('░' * (10 - $filled))
    }
    $nextCheck = [DateTimeOffset]::FromUnixTimeSeconds(
        $Now + $remainingSeconds
    ).ToLocalTime().ToString('HH:mm:ss')
    $currentTime = [DateTimeOffset]::FromUnixTimeSeconds(
        $Now
    ).ToLocalTime().ToString('HH:mm:ss')

    $lines.Add(
        "$($timerStyle.Emoji)        Timer: $progress $percent% · " +
        "$elapsed/$($Interval)s elapsed · " +
        "$($remainingSeconds)s remaining"
    )
    $lines.Add(" Current time: $currentTime")
    $lines.Add("   Next check: $nextCheck")
    return $lines.ToArray()
}

function Write-YafpStatusReport {
    param(
        [AllowEmptyString()][string]$State,
        [int]$Ahead = 0,
        [int]$Behind = 0,
        [bool]$Refreshing = $false,
        [AllowNull()][object]$Remaining,
        [int]$Interval,
        [long]$Now,
        [switch]$Framed
    )

    if ($Framed) {
        . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
        $plainParameters = @{} + $PSBoundParameters
        $null = $plainParameters.Remove('Framed')
        $records = @(Write-YafpStatusReport @plainParameters 6>&1)
        Write-YafpPreviewFrame -Text (ConvertTo-YafpPreviewText -Records $records) -FitContent -Title ' yafp-status'
        return
    }

    $report = @(Format-YafpRemoteStatusReport -State $State `
        -Ahead $Ahead -Behind $Behind -Refreshing $Refreshing `
        -Remaining $Remaining -Interval $Interval -Now $Now)
    $stateLabel = Format-YafpRemoteStateLabel -State $State `
        -Ahead $Ahead -Behind $Behind
    if ($Refreshing) {
        $stateLabel = " Refreshing · last: $stateLabel"
    }
    $stateColor = Get-YafpRemoteStateColor -State $State `
        -Refreshing $Refreshing

    Write-Host '       Remote: ' -NoNewline
    if ($stateColor) {
        Write-Host $stateLabel -ForegroundColor $stateColor
    }
    else {
        Write-Host $stateLabel
    }

    if ($report.Count -lt 4 -or $report[1] -notmatch '^(.+? Timer: )(.*)$') {
        $report | Select-Object -Skip 1 | Write-Host
        return
    }

    $timerPrefix = $Matches[1]
    $timerDetails = $Matches[2]
    Write-Host $timerPrefix -NoNewline
    $remainingSeconds = 0L
    if ($Interval -gt 0 -and $null -ne $Remaining -and
        [long]::TryParse("$Remaining", [ref]$remainingSeconds) -and
        $remainingSeconds -ge 0) {
        $remainingSeconds = [Math]::Min($remainingSeconds, [long]$Interval)
        $timerStyle = Get-YafpRemoteTimerStyle `
            -Remaining $remainingSeconds -Interval $Interval
        Write-Host $timerDetails -ForegroundColor $timerStyle.Color
    }
    else {
        Write-Host $timerDetails
    }
    if ($report[2] -match '^( Current time: )(\d{2}:\d{2}:\d{2})$') {
        Write-Host $Matches[1] -NoNewline
        Write-Host $Matches[2] -ForegroundColor (Get-YafpCurrentTimeColor)
    }
    else {
        Write-Host $report[2]
    }
    if ($report[3] -match '^(   Next check: )(\d{2}:\d{2}:\d{2})$') {
        Write-Host $Matches[1] -NoNewline
        Write-Host $Matches[2] -ForegroundColor (Get-YafpNextCheckColor)
    }
    else {
        Write-Host $report[3]
    }
}

function Show-YafpStatus {
    $interval = 0
    $null = [int]::TryParse(
        "$global:YAFP_REMOTE_CHECK_INTERVAL",
        [ref]$interval
    )
    if (-not (Get-Command git -ErrorAction Ignore)) {
        Write-YafpStatusReport -State '' -Remaining $null `
            -Interval $interval -Now 0 -Framed
        return
    }

    $top = git rev-parse --show-toplevel 2>$null
    $branch = git symbolic-ref --short HEAD 2>$null
    if (-not $top -or -not $branch) {
        Write-YafpStatusReport -State '' -Remaining $null `
            -Interval $interval -Now 0 -Framed
        return
    }

    $remote = Get-YafpRemoteContext -RepoRoot "$top" -Branch "$branch"
    if (-not $remote) {
        Write-YafpStatusReport -State '' -Remaining $null `
            -Interval $interval -Now 0 -Framed
        return
    }

    Write-YafpStatusReport -State $remote.State `
        -Ahead $remote.Ahead -Behind $remote.Behind `
        -Refreshing $remote.Refreshing -Remaining $remote.RefreshIn `
        -Interval $interval `
        -Now ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) -Framed
}

function Invoke-YafpRefresh {
    $message = "`e[93m Remote refresh unavailable.`e[0m"
    if (Get-Command git -ErrorAction Ignore) {
        $top = git rev-parse --show-toplevel 2>$null
        $branch = git symbolic-ref --short HEAD 2>$null
        if ($top -and $branch) {
            $remote = Get-YafpRemoteContext -RepoRoot "$top" -Branch "$branch" -ForceRefresh
            if ($remote -and $remote.PSObject.Properties['RequestState']) {
                switch ($remote.RequestState) {
                    pending { $message = "`e[96m Remote refresh already in progress.`e[0m" }
                    requested { $message = "`e[92m Background remote refresh requested.`e[0m" }
                }
            }
        }
    }

    . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
    Write-YafpPreviewFrame -Text $message -FitContent -Title ' yafp-refresh'
}

function Confirm-YafpRemoteAlert {
    $message = "`e[96m No remote error alert to acknowledge.`e[0m"
    if (Get-Command git -ErrorAction Ignore) {
        $top = git rev-parse --show-toplevel 2>$null
        $branch = git symbolic-ref --short HEAD 2>$null
        if ($top -and $branch) {
            $remote = Get-YafpRemoteContext -RepoRoot "$top" -Branch "$branch"
            if ($remote -and $remote.State -eq 'error') {
                $script:YafpRemoteOfflineAcknowledged = $true
                $message = "`e[92m Remote error alert acknowledged.`e[0m"
            }
        }
    }

    . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
    Write-YafpPreviewFrame -Text $message -FitContent -Title ' yafp-ack'
}

function Show-YafpMessages {
    param([switch]$Plain)

    if (-not $Plain) {
        . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
        $records = @(Show-YafpMessages -Plain 6>&1)
        Write-YafpPreviewFrame -Text (ConvertTo-YafpPreviewText -Records $records) -FitContent -Title ' yafp-msgs'
        return
    }
    foreach ($group in @(
        @{ Foreground = 'White'; Background = 'DarkGreen'; Messages = @(
            ' INTERNET CONNECTION'
        ) }
        @{ Foreground = 'Black'; Background = 'Yellow'; Messages = @(
            ' REMOTE NOT UPDATED: 1 local commit has not been pushed to origin/main'
            ' PUSH PENDING: 1'
            ' COMMIT PENDING: 1 staged file is ready to commit'
            ' COMMIT PENDING: 1'
        ) }
        @{ Foreground = 'White'; Background = (Get-YafpSeverityStyle -Severity error).Background; Messages = @(
            ' OUTDATED REPOSITORY: 1 commit is missing from origin/main'
            ' PULL PENDING: 1'
            ' DIVERGED REPOSITORY: local +1 / remote +1 relative to origin/main'
            ' DIVERGED: ⇡1 ⇣1'
            ' REMOTE CHECK FAILED'
        ) }
    )) {
        foreach ($message in $group.Messages) {
            Write-YafpText -Text "( $message )" `
                -ForegroundColor $group.Foreground `
                -BackgroundColor $group.Background
        }
    }
}

function Show-YafpGit {
    . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')

    $report = if (-not (Get-Command git -ErrorAction Ignore)) {
        "`e[91m Git is unavailable.`e[0m"
    }
    else {
        try {
            $lines = git --no-optional-locks -c core.quotePath=false status --porcelain=v1 2>$null
            if ($LASTEXITCODE -ne 0) { throw 'Git status failed.' }
            if (-not $lines) {
                "`e[92m Working tree clean.`e[0m"
            }
            else {
                $deleted = ''
                $changed = ''
                $new = ''
                $staged = ''
                $conflict = ''
                $reset = ''
                if (-not $env:NO_COLOR) {
                    $esc = [char]27
                    $reset = "$esc[0m"
                    $deleted = "$esc[91m$deleted"
                    $changed = "$esc[93m$changed"
                    $new = "$esc[96m$new"
                    $staged = "$esc[0;48;2;255;255;0;38;2;0;0;0m$staged"
                    $conflict = "$esc[93m$conflict"
                }
                $rows = foreach ($line in $lines) {
                    $xy = $line.Substring(0, 2)
                    $path = $line.Substring(3)
                    if ($xy -eq '??') {
                        "$new $path$reset"
                        continue
                    }
                    if ($xy -in @('DD', 'AU', 'UD', 'UA', 'DU', 'AA', 'UU')) {
                        "$conflict $path$reset (conflict)"
                        continue
                    }
                    if ($xy[1] -eq 'D') {
                        "$deleted $path$reset"
                    }
                    elseif ($xy[1] -in @('M', 'T')) {
                        "$changed $path$reset"
                    }
                    if ($xy[0] -in @('A', 'C', 'D', 'M', 'R', 'T')) {
                        "$staged $path$reset"
                    }
                }
                $rows -join "`n"
            }
        }
        catch {
            "`e[93m Git status unavailable in this directory.`e[0m"
        }
    }
    Write-YafpPreviewFrame -Text $report -FitContent -Title ' yafp-git'
}

function Show-YafpHelp {
    param([switch]$Plain)

    if (-not $Plain) {
        . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
        $records = @(Show-YafpHelp -Plain 6>&1)
        Write-YafpPreviewFrame -Text (ConvertTo-YafpPreviewText -Records $records) -FitContent -Title ' yafp-help'
        return
    }
    $tone = '97'
    $skip = $false
    $catalog = @(Get-Content -LiteralPath (Join-Path $script:YafpRoot 'scripts/common/preview/help.txt') -Encoding utf8)
    for ($i = 0; $i -lt $catalog.Count; $i++) {
        $code, $icon, $name, $description = $catalog[$i].Split('|')
        if ($code) {
            $skip = $description -eq 'macOS'
            $tone = $code
            if (-not $skip) {
                $heading = if ($env:NO_COLOR) { "$icon  $name" } else { "`e[1;${tone}m$icon  $name`e[0m" }
                Write-YafpText -Text $heading -ForegroundColor White -BackgroundColor $null
            }
            continue
        }
        if ($skip) { continue }
        $branch = if ($i + 1 -lt $catalog.Count -and $catalog[$i + 1].StartsWith('|')) { '├──' } else { '└──' }
        Write-YafpText -Text "   $branch " -ForegroundColor DarkGray -BackgroundColor $null -NoNewline
        $prefix = if ($env:NO_COLOR) { "$icon " } else { "`e[${tone}m$icon`e[0m " }
        Write-YafpText -Text $prefix -ForegroundColor White -BackgroundColor $null -NoNewline
        Write-YafpText -Text $name -ForegroundColor Yellow -BackgroundColor $null -NoNewline
        Write-YafpText -Text ' • ' -ForegroundColor Gray -BackgroundColor $null -NoNewline
        Write-YafpText -Text $description -ForegroundColor White -BackgroundColor $null
    }
}

function Show-YafpStats {
    param([switch]$DirectConsole)

    $succeededPercent = 0
    $failedPercent = 0
    if ($script:YafpCommandsTotal -gt 0) {
        $succeededPercent = [int][Math]::Round(
            $script:YafpCommandsSucceeded * 100 / $script:YafpCommandsTotal,
            [MidpointRounding]::AwayFromZero
        )
        $failedPercent = 100 - $succeededPercent
    }
    $countWidth = "$script:YafpCommandsTotal".Length
    $succeededCount = "$script:YafpCommandsSucceeded".PadLeft($countWidth)
    $failedCount = "$script:YafpCommandsFailed".PadLeft($countWidth)
    $totalCount = "$script:YafpCommandsTotal".PadLeft($countWidth)
    $succeededRate = $succeededPercent.ToString('000')
    $failedRate = $failedPercent.ToString('000')
    $separator = '━' * (20 + $countWidth)
    $succeededText = " $('Succeeded:'.PadRight(10)) " +
        "$succeededCount ($succeededRate%)"
    $failedText = " $('Failed:'.PadRight(10)) " +
        "$failedCount ($failedRate%)"
    $totalText = " $('Total:'.PadRight(10)) $totalCount (100%)"
    . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')

    if ($DirectConsole) {
        $originalColor = [Console]::ForegroundColor
        $originalBackground = [Console]::BackgroundColor
        try {
            $escape = [char]27
            $report = "$escape[92m$succeededText$escape[0m`n$escape[91m$failedText$escape[0m`n" +
                "$escape[37m$separator$escape[0m`n$escape[97m$totalText$escape[0m"
            Write-YafpPreviewFrame -Text $report -DirectConsole -FitContent -Title ' yafp-stats'
        }
        finally {
            if ([int]$originalColor -ge 0) { [Console]::ForegroundColor = $originalColor }
            if ([int]$originalBackground -ge 0) { [Console]::BackgroundColor = $originalBackground }
        }
        return
    }

    $records = @(& {
        Write-YafpText -Text $succeededText `
            -ForegroundColor Green -BackgroundColor $null
        Write-YafpText -Text $failedText `
            -ForegroundColor Red -BackgroundColor $null
        Write-YafpText -Text $separator -ForegroundColor Gray `
            -BackgroundColor $null
        Write-YafpText -Text $totalText `
            -ForegroundColor White -BackgroundColor $null
    } 6>&1)
    Write-YafpPreviewFrame -Text (ConvertTo-YafpPreviewText -Records $records) -FitContent -Title ' yafp-stats'
}

function Install-YafpExitEvent {
    if ($script:YafpExitEventRegistered -or
        $Host.Name -ne 'ConsoleHost' -or
        [Console]::IsInputRedirected) {
        return
    }

    $null = Register-EngineEvent -SourceIdentifier PowerShell.Exiting -Action {
        if (Get-Command Stop-YafpCodexWorker -ErrorAction Ignore) {
            Stop-YafpCodexWorker
        }
        if (Get-Command Stop-YafpAntigravityWorker -ErrorAction Ignore) {
            Stop-YafpAntigravityWorker
        }
        if ($global:YAFP_STATS_ON_EXIT -eq 1) {
            Show-YafpStats -DirectConsole
        }
    }
    $script:YafpExitEventRegistered = $true
}

function Show-YafpDemo {
    $sleepSecs = 4
    . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
    while ($true) {
        Show-YafpStatus
        Write-Host ''
        $previewRecords = @(Show-YafpPromptPreview 6>&1)
        Write-YafpPreviewFrame -Text (ConvertTo-YafpPreviewText -Records $previewRecords) `
            -FitContent -Title ' yafp-demo · Prompt preview'
        Write-Host "`nControl+C to break this  loop  ($($sleepSecs)s)`n"
        Start-Sleep -Seconds $sleepSecs
    }
}

function Show-YafpPromptPreview {
    $osc133Enabled = $global:YAFP_OSC133
    $promptRan = $script:promptRan
    $previousTimestamp = $script:previous_timestamp
    $previousHistoryCount = $script:prevHistCount
    $commandsTotal = $script:YafpCommandsTotal
    $commandsSucceeded = $script:YafpCommandsSucceeded
    $commandsFailed = $script:YafpCommandsFailed
    $commandStatsLastHistoryId = $script:YafpCommandStatsLastHistoryId
    $lastExitCodeVariable = Get-Variable LASTEXITCODE -Scope Global `
        -ErrorAction Ignore
    $nativeExitCode = if ($lastExitCodeVariable) {
        $lastExitCodeVariable.Value
    }
    else {
        0
    }

    try {
        $global:YAFP_OSC133 = 0
        $promptText = prompt
        Write-Host $promptText
    }
    finally {
        $global:YAFP_OSC133 = $osc133Enabled
        $script:promptRan = $promptRan
        $script:previous_timestamp = $previousTimestamp
        $script:prevHistCount = $previousHistoryCount
        $script:YafpCommandsTotal = $commandsTotal
        $script:YafpCommandsSucceeded = $commandsSucceeded
        $script:YafpCommandsFailed = $commandsFailed
        $script:YafpCommandStatsLastHistoryId = $commandStatsLastHistoryId
        if ($lastExitCodeVariable) {
            $global:LASTEXITCODE = $nativeExitCode
        }
        else {
            Remove-Variable LASTEXITCODE -Scope Global -ErrorAction Ignore
        }
    }
}

function Write-YafpGitRemoteStatus {
    param([Parameter(Mandatory)][object]$Git)

    $remote = $Git.RemoteStatus
    if (-not $remote) {
        return
    }
    $text = switch ($remote.State) {
        'no-commits' { '○0' }
        'no-upstream' { '⇡?' }
        # Anterior: 'current' { '✓🌐︎' }
        'current' { '' }
        'ahead' { "⇡$($remote.Ahead)" }
        'behind' { "⇣$($remote.Behind)" }
        'diverged' { "⇡$($remote.Ahead)⇣$($remote.Behind)" }
        'checking' { '⟳' }
        # Anterior: 'error' { '☒🌐︎' }
        'error' { '' }
        default { '' }
    }

    $countdown = ''
    if ($null -ne $remote.RefreshIn) {
        $countdown = Get-YafpRemoteCountdownIndicator `
            -Remaining $remote.RefreshIn
    }
    if (-not $text -and -not $countdown -and -not $remote.Refreshing) { return }
    $frameForeground = 'White'
    $frameBackground = $null
    if ($script:YafpThemeName -eq 'default') {
        $frameForeground = $script:grayColorForeground
        $frameBackground = $script:grayColorBackground
    }
    Write-YafpText -Text '[' -ForegroundColor $frameForeground `
        -BackgroundColor $frameBackground -NoNewline
    if ($countdown) {
        Write-YafpText -Text $countdown `
            -ForegroundColor $script:YafpRemoteCountdownColor `
            -BackgroundColor $null -NoNewline
    }

    if ($remote.Refreshing) {
        $warningStyle = Get-YafpSeverityStyle -Severity warning
        Write-YafpText -Text '' `
            -ForegroundColor $warningStyle.Foreground `
            -BackgroundColor $warningStyle.Background -NoNewline
    }

    if (-not $text) {
        Write-YafpText -Text ']↤' -ForegroundColor $frameForeground `
            -BackgroundColor $frameBackground -NoNewline
        return
    }

    $connectionStyle = $null
    Write-YafpRemoteExpansion -Remote $remote -IndicatorText $text -ConnectionStyle ([ref]$connectionStyle)

    if ($remote.State -eq 'current') {
        $foreground = if ($connectionStyle) { $connectionStyle.Foreground } else { 'Green' }
        $background = if ($connectionStyle) { $connectionStyle.Background } else { $null }
        Write-YafpText -Text $text -ForegroundColor $foreground -BackgroundColor $background -NoNewline
    }
    elseif ($remote.State -eq 'checking') {
        Write-YafpText -Text $text -ForegroundColor DarkGray -BackgroundColor $null -NoNewline
    }
    elseif ($remote.State -in @('no-commits', 'no-upstream', 'ahead')) {
        $style = Get-YafpSeverityStyle -Severity warning
        Write-YafpText -Text $text -ForegroundColor $style.Foreground `
            -BackgroundColor $style.Background -NoNewline
    }
    elseif ($remote.State -eq 'error' -and $script:YafpRemoteOfflineAcknowledged) {
        Write-YafpText -Text $text -ForegroundColor Red `
            -BackgroundColor $null -NoNewline
    }
    else {
        $style = Get-YafpSeverityStyle -Severity error
        Write-YafpText -Text $text -ForegroundColor $style.Foreground `
            -BackgroundColor $style.Background -NoNewline
    }
    Write-YafpText -Text ']↤' -ForegroundColor $frameForeground `
        -BackgroundColor $frameBackground -NoNewline
}

function Write-YafpGitBranchIcon {
    param([Parameter(Mandatory)][object]$Git)

    $icon = ''
    $color = 'Yellow'
    if ($Git.Remote -eq 'local') {
        $icon = ''
    }
    elseif ($Git.RemoteStatus) {
        switch ($Git.RemoteStatus.State) {
            { $_ -in @('current', 'ahead', 'behind', 'diverged') } { $color = 'Green' }
            'error' { $color = 'Red' }
        }
    }
    Write-YafpText -Text $icon -ForegroundColor $color -BackgroundColor $null -NoNewline
}

function Get-YafpRemoteCountdownIndicator {
    param([Parameter(Mandatory)][long]$Remaining)

    $script:YafpRemoteCountdownColor = 'DarkGray'

    if ($global:YAFP_REMOTE_COUNTDOWN_STYLE -ne 'symbols') {
        return "($Remaining)"
    }

    $interval = 0
    if ($Remaining -lt 0 -or -not [int]::TryParse(
        "$global:YAFP_REMOTE_CHECK_INTERVAL",
        [ref]$interval
    ) -or $interval -le 0) {
        return "($Remaining)"
    }

    if ($Remaining -eq 0) {
        return ''
    }

    $level = [int][Math]::Min(
        8,
        [Math]::Ceiling(([double]$Remaining * 8) / $interval)
    )
    $script:YafpRemoteCountdownColor = switch (
        $script:YafpRemoteCountdownColorIndex
    ) {
        0 { 'White' }
        1 { 'Gray' }
        default { 'DarkGray' }
    }
    $script:YafpRemoteCountdownColorIndex = (
        $script:YafpRemoteCountdownColorIndex + 1
    ) % 3
    return @('', '⡀', '⣀', '⣄', '⣤', '⣦', '⣶', '⣷', '⣿')[$level]
}

function Write-YafpRemoteExpansionRow {
    param([Parameter(Mandatory)][object]$Context)

    $script:YafpRemoteExpansionRow = $null
    if (-not $Context.Git -or -not $Context.Git.RemoteStatus) {
        return
    }
    if ($Context.Git.PSObject.Properties['Remote'] -and $Context.Git.Remote -eq 'local') {
        return
    }

    if (Test-YafpRemoteExpansion -Remote $Context.Git.RemoteStatus) {
        try { $script:YafpRemoteExpansionRow = $Host.UI.RawUI.CursorPosition.Y }
        catch { $script:YafpRemoteExpansionRow = $null }
        Write-Host
    }
}

function Test-YafpRemoteExpansion {
    param([Parameter(Mandatory)][object]$Remote)

    $announceConnection = $Remote.PSObject.Properties[
        'ConnectionAnnouncement'
    ] -and $Remote.ConnectionAnnouncement
    return $announceConnection -or $Remote.State -in @(
        'no-commits', 'no-upstream', 'ahead', 'behind', 'diverged'
    ) -or ($Remote.State -eq 'error' -and
        -not $script:YafpRemoteOfflineAcknowledged)
}

function Get-YafpExpansionMessage {
    param(
        [Parameter(Mandatory)][string]$LongMessage,
        [Parameter(Mandatory)][string]$ShortMessage,
        [int]$TerminalWidth = 0,
        [int]$IndicatorColumn = 0,
        [int]$IndicatorWidth = 1
    )

    if ($TerminalWidth -le 0) {
        $TerminalWidth = 80
        try {
            $detectedWidth = $Host.UI.RawUI.WindowSize.Width
            if ($detectedWidth -gt 0) {
                $TerminalWidth = $detectedWidth
            }
        }
        catch {
            $TerminalWidth = 80
        }
    }

    foreach ($candidate in @($LongMessage, $ShortMessage)) {
        $bannerWidth = $candidate.Length + 4
        $left = [Math]::Max(
            0,
            [Math]::Floor(($bannerWidth - $IndicatorWidth) / 2)
        )
        $start = [Math]::Max(1, $IndicatorColumn - $left)
        if (($start + $bannerWidth - 1) -le $TerminalWidth) {
            return $candidate
        }
    }
    return ''
}

function Get-YafpCursorColumn {
    try {
        return [int]$Host.UI.RawUI.CursorPosition.X + 1
    }
    catch {
        return 0
    }
}

function Write-YafpRemoteExpansion {
    param(
        [Parameter(Mandatory)][object]$Remote,
        [Parameter(Mandatory)][string]$IndicatorText,
        [ref]$ConnectionStyle
    )

    $announceConnection = $Remote.PSObject.Properties[
        'ConnectionAnnouncement'
    ] -and $Remote.ConnectionAnnouncement
    $indicatorColumn = Get-YafpCursorColumn
    $indicatorWidth = $IndicatorText.Length
    $style = Get-YafpSeverityStyle -Severity error
    if ($announceConnection) {
        $message = ' INTERNET CONNECTION'
        $style = [pscustomobject]@{
            Foreground = 'White'
            Background = 'DarkGreen'
        }
    }
    elseif ($Remote.State -eq 'no-commits') {
        $message = Get-YafpExpansionMessage `
            -LongMessage ' NO COMMITS: create the initial commit' `
            -ShortMessage ' NO COMMITS' `
            -IndicatorColumn $indicatorColumn -IndicatorWidth $indicatorWidth
        $style = Get-YafpSeverityStyle -Severity warning
    }
    elseif ($Remote.State -eq 'no-upstream') {
        $message = Get-YafpExpansionMessage `
            -LongMessage ' NO UPSTREAM: configure tracking before pushing' `
            -ShortMessage ' NO UPSTREAM' `
            -IndicatorColumn $indicatorColumn -IndicatorWidth $indicatorWidth
        $style = Get-YafpSeverityStyle -Severity warning
    }
    elseif ($Remote.State -eq 'ahead') {
        $unit = if ($Remote.Ahead -eq 1) { 'commit' } else { 'commits' }
        $verb = if ($Remote.Ahead -eq 1) { 'has' } else { 'have' }
        $message = Get-YafpExpansionMessage `
            -LongMessage " REMOTE NOT UPDATED: $($Remote.Ahead) local $unit $verb not been pushed to $($Remote.Upstream)" `
            -ShortMessage " PUSH PENDING: $($Remote.Ahead)" `
            -IndicatorColumn $indicatorColumn -IndicatorWidth $indicatorWidth
        $style = Get-YafpSeverityStyle -Severity warning
    }
    elseif ($Remote.State -eq 'behind') {
        $unit = if ($Remote.Behind -eq 1) { 'commit' } else { 'commits' }
        $verb = if ($Remote.Behind -eq 1) { 'is missing' } else { 'are missing' }
        $message = Get-YafpExpansionMessage `
            -LongMessage " OUTDATED REPOSITORY: $($Remote.Behind) $unit $verb from $($Remote.Upstream)" `
            -ShortMessage " PULL PENDING: $($Remote.Behind)" `
            -IndicatorColumn $indicatorColumn -IndicatorWidth $indicatorWidth
    }
    elseif ($Remote.State -eq 'diverged') {
        $message = Get-YafpExpansionMessage `
            -LongMessage " DIVERGED REPOSITORY: local +$($Remote.Ahead) / remote +$($Remote.Behind) relative to $($Remote.Upstream)" `
            -ShortMessage " DIVERGED: ⇡$($Remote.Ahead) ⇣$($Remote.Behind)" `
            -IndicatorColumn $indicatorColumn -IndicatorWidth $indicatorWidth
    }
    elseif ($Remote.State -eq 'error') {
        if ($script:YafpRemoteOfflineAcknowledged) {
            return
        }
        $message = ' REMOTE CHECK FAILED'
    }
    else {
        return
    }

    if ([string]::IsNullOrEmpty($message)) { return }
    $banner = "( $message )"
    $left = [Math]::Max(0, [Math]::Floor(($banner.Length - $indicatorWidth) / 2))
    $terminalWidth = 80
    $rows = 1
    try {
        $width = $Host.UI.RawUI.WindowSize.Width
        if ($width -gt 0) { $terminalWidth = $width }
        if ($null -ne $script:YafpRemoteExpansionRow) {
            $rows = [Math]::Max(1, $Host.UI.RawUI.CursorPosition.Y - $script:YafpRemoteExpansionRow)
        }
    }
    catch { $rows = 1 }
    if ($banner.Length -ge $terminalWidth) { return }
    $left = [Math]::Max($left, $indicatorColumn - ($terminalWidth - $banner.Length))
    $escape = [char]27
    $moveLeft = if ($left -gt 0) { "$escape[$($left)D" } else { '' }
    Write-Host "$escape[s$escape[$($rows)A$moveLeft" -NoNewline
    Write-YafpText -Text $banner -ForegroundColor $style.Foreground `
        -BackgroundColor $style.Background -NoNewline
    Write-Host "$escape[u" -NoNewline
    if ($announceConnection -and $null -ne $ConnectionStyle) {
        $ConnectionStyle.Value = $style
    }
}

function Get-YafpSeverityStyle {
    param([ValidateSet('warning', 'error')][string]$Severity)

    if ($Severity -eq 'warning') {
        return [pscustomobject]@{
            Foreground = 'Black'
            Background = 'Yellow'
        }
    }

    $useDarkColors = $global:YAFP_DARKC -eq 1
    $background = if ($useDarkColors) { 'DarkRed' } else { 'Red' }
    return [pscustomobject]@{
        Foreground = 'White'
        Background = $background
    }
}

function Get-YafpCommandErrorStyle {
    return [pscustomobject]@{
        Foreground = 'Red'
        Background = $null
    }
}

function Write-YafpStagedExpansionRow {
    param([Parameter(Mandatory)][object]$Context)

    if ($Context.Git -and $Context.Git.StagedCount -gt 0) {
        Write-Host
    }
}

function Write-YafpStagedExpansion {
    param([Parameter(Mandatory)][object]$Git)

    if ($Git.StagedCount -le 0) {
        return
    }

    $count = $Git.StagedCount
    $unit = if ($count -eq 1) { 'file' } else { 'files' }
    $verb = if ($count -eq 1) { 'is' } else { 'are' }
    $style = Get-YafpSeverityStyle -Severity warning
    $indicatorColumn = Get-YafpCursorColumn
    $indicatorWidth = 2 + "$count".Length
    $message = Get-YafpExpansionMessage `
        -LongMessage " COMMIT PENDING: $count staged $unit $verb ready to commit" `
        -ShortMessage " COMMIT PENDING: $count" `
        -IndicatorColumn $indicatorColumn -IndicatorWidth $indicatorWidth
    if ([string]::IsNullOrEmpty($message)) { return }
    $message = Get-YafpExpansionMessage `
        -LongMessage $message -ShortMessage $message `
        -IndicatorColumn $indicatorColumn -IndicatorWidth $indicatorWidth
    if ([string]::IsNullOrEmpty($message)) { return }
    $banner = "( $message )"
    $left = [Math]::Max(
        0,
        [Math]::Floor(($banner.Length - $indicatorWidth) / 2)
    )
    $rows = if ($Git.RemoteStatus -and
        (Test-YafpRemoteExpansion -Remote $Git.RemoteStatus)) { 2 } else { 1 }
    $escape = [char]27
    $moveLeft = if ($left -gt 0) { "$escape[$($left)D" } else { '' }
    Write-Host "$escape[s$escape[$($rows)A$moveLeft" -NoNewline
    Write-YafpText -Text $banner -ForegroundColor $style.Foreground `
        -BackgroundColor $style.Background -NoNewline
    Write-Host "$escape[u" -NoNewline
}

function Get-YafpGitStatusCounts {
    param([AllowEmptyCollection()][object[]]$Lines)

    $delete = 0
    $change = 0
    $new = 0
    $staged = 0
    foreach ($raw in @($Lines)) {
        $line = "$raw".TrimEnd()
        if ($line.Length -lt 2) {
            continue
        }
        $xy = $line.Substring(0, 2)
        if ($xy -eq '??') {
            $new++
            continue
        }
        if ($xy -in @('DD', 'AU', 'UD', 'UA', 'DU', 'AA', 'UU')) {
            continue
        }

        $indexState = $line[0]
        $workTreeState = $line[1]
        if ($indexState -in @('A', 'C', 'D', 'M', 'R', 'T')) {
            $staged++
        }
        if ($workTreeState -eq 'D') {
            $delete++
        }
        elseif ($workTreeState -in @('M', 'T')) {
            $change++
        }
    }

    return [pscustomobject]@{
        Delete = $delete
        Change = $change
        New = $new
        Staged = $staged
    }
}

function Get-YafpGitContext {
    param([switch]$ForceRemoteRefresh)

    if ($global:YAFP_REPOS -ne 1) {
        return $null
    }

    try {
        $null = git rev-parse --is-inside-work-tree 2>$null
        if ($LASTEXITCODE -ne 0) {
            return $null
        }

        $effectiveForceRefresh = (
            $ForceRemoteRefresh -or $script:YafpInitialRemoteCheckPending
        )
        $script:YafpInitialRemoteCheckPending = $false

        $top = git rev-parse --show-toplevel 2>$null
        $gitRepoUrl = git remote get-url origin 2>$null
        if ([string]::IsNullOrWhiteSpace($gitRepoUrl)) {
            $repo = Split-Path $top -Leaf
            $remoteNames = git remote 2>$null
            $remote = if ($remoteNames) { 'remote' } else { 'local' }
        }
        else {
            $lastPart = $gitRepoUrl -split '[\\/]' | Select-Object -Last 1
            $repo = $lastPart -replace '\.git$', ''
            if (-not $repo) {
                $repo = 'unknown'
            }
            $remote = 'remote'
        }

        $branch = git symbolic-ref --short HEAD 2>$null
        if (-not $branch) {
            $branch = git rev-parse --short HEAD 2>$null
        }

        $lastGitTimestamp = git log -1 `
            --date=format:'%Y-%m-%d %H:%M:%S' `
            --pretty=format:%cd 2>$null

        $gitStatus = git status --porcelain 2>$null
        if ($LASTEXITCODE -ne 0) {
            return $null
        }

        $remoteStatus = Get-YafpRemoteContext -RepoRoot "$top" `
            -Branch "$branch" -ForceRefresh:$effectiveForceRefresh

        $counts = Get-YafpGitStatusCounts -Lines @($gitStatus)

        return [pscustomobject]@{
            Repository = $repo
            Branch = $branch
            Remote = $remote
            LastTimestamp = $lastGitTimestamp
            DeleteCount = $counts.Delete
            ChangeCount = $counts.Change
            NewCount = $counts.New
            StagedCount = $counts.Staged
            RemoteStatus = $remoteStatus
        }
    }
    catch {
        return $null
    }
}

function Get-YafpDaySymbol {
    param([int]$Hour)

    if ($Hour -gt 6 -and $Hour -lt 12) {
        return '🌅'
    }
    if ($Hour -ge 12 -and $Hour -lt 18) {
        return '🌇'
    }
    return '🌃'
}

function Test-YafpAdministrator {
    return ([Security.Principal.WindowsPrincipal] `
        [Security.Principal.WindowsIdentity]::GetCurrent() `
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function global:Show-YafpScreen {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSAvoidUsingWriteHost', '',
        Justification = 'The interactive screen writes terminal control sequences directly to an already validated console.'
    )]
    param([string]$View)
    $options = @($args)
    if ($View) { $options = @($View) + $options }
    $View = ''
    $layout = ''
    foreach ($option in $options) {
        if (!$layout -and $option -in '--fill', '--center') {
            $layout = $option.Substring(2).ToLowerInvariant()
        } elseif (!$View -and $option -in 'all', 'resources', 'ia', 'codex', 'antigravity', 'git', 'themes') {
            $View = $option.ToLowerInvariant()
        } else {
            throw 'Usage: yafp-screen [all|resources|ia|codex|antigravity|git|themes] [--fill|--center]'
        }
    }
    if (!$View) { $View = 'all' }
    if (!$layout) {
        $configuredLayout = Get-Variable YAFP_SCREEN_LAYOUT -Scope Global -ValueOnly -ErrorAction Ignore
        $layout = if (($configuredLayout ?? $env:YAFP_SCREEN_LAYOUT) -eq 'fill') { 'fill' } else { 'center' }
    }
    if ($View -ne 'themes' -and ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected)) {
        Write-Error 'yafp-screen requires an interactive terminal.' -ErrorAction Continue
        return
    }
    if ($View -ne 'themes' -and $env:TERM -eq 'dumb') {
        Write-Error 'yafp-screen requires a terminal that supports the alternate screen.' -ErrorAction Continue
        return
    }
    $python = $null
    foreach ($candidate in Get-Command python, python3, py -CommandType Application -ErrorAction Ignore) {
        $major = & $candidate.Source -c 'import sys; print(sys.version_info[0])' 2>$null
        if ($LASTEXITCODE -eq 0 -and "$major" -eq '3') {
            $python = $candidate
            break
        }
    }
    if ($null -eq $python) {
        Write-Error 'yafp-screen requires Python 3.' -ErrorAction Continue
        return
    }
    $renderer = Join-Path $script:YafpRoot 'scripts/unix/screen/render.py'
    if ($View -eq 'themes') {
        $configured = Get-Variable YAFP_SCREEN_BACKGROUND -Scope Global -ValueOnly -ErrorAction Ignore
        $themes = & $python.Source -X utf8 $renderer --theme-table "--background=$configured"
        if ($LASTEXITCODE -ne 0) { return }
        . (Join-Path $script:YafpRoot 'scripts/windows/preview/lib/frame.ps1')
        Write-YafpPreviewFrame -Text ($themes -join "`n") -FitContent -Title ' yafp-screen-themes'
        return
    }
    $shine = Get-Variable YAFP_SCREEN_SHINE -Scope Global -ValueOnly -ErrorAction Ignore
    $background = Get-Variable YAFP_SCREEN_BACKGROUND -Scope Global -ValueOnly -ErrorAction Ignore
    $matrixDensity = Get-Variable YAFP_SCREEN_MATRIX_DENSITY -Scope Global -ValueOnly -ErrorAction Ignore
    $matrixSpeed = Get-Variable YAFP_SCREEN_MATRIX_SPEED -Scope Global -ValueOnly -ErrorAction Ignore
    $matrixColor = Get-Variable YAFP_SCREEN_MATRIX_COLOR -Scope Global -ValueOnly -ErrorAction Ignore
    $matrixText = Get-Variable YAFP_SCREEN_MATRIX_TEXT -Scope Global -ValueOnly -ErrorAction Ignore
    $backgroundSeed = Get-Random
    $sampleNumber = 0
    $layoutUntil = 'off'
    $showBackground = $false
    $sweepState = ':0'
    $step = 0
    $oldColors = [Console]::ForegroundColor
    try {
        $Host.UI.Write("`e7`e[?1049h`e[?25l")
        :refreshScreen while ($true) {
            $arguments = @($renderer, '--view', $View, "--$layout", '--columns', [Console]::WindowWidth,
                '--lines', [Console]::WindowHeight)
            if ($View -in 'all', 'ia', 'antigravity') {
                $agyQuota = Get-YafpAntigravityContext
                if ($null -ne $agyQuota) {
                    foreach ($part in $agyQuota.Segments) {
                        $shade = switch ($part.Foreground) { Green { 92 }; Yellow { 93 }; Red { 91 }; default { 90 } }
                        $arguments += @('--antigravity', $part.Text, "$shade")
                    }
                }
            }
            $codexColor = '90'
            if ($View -in 'all', 'ia', 'codex') {
                $codex = Get-YafpCodexContext
                $codexText = '֍OFF'
                if ($null -ne $codex) {
                    $codexText = $codex.Text
                    $codexColor = switch ($codex.Foreground) {
                        Green { '92' }; Yellow { '93' }; Red { '91' }; default { '90' }
                    }
                }
                $arguments += @('--codex', $codexText)
            }
            $resourceColors = @('90', '90', '90', '90')
            if ($View -in 'all', 'resources') {
                $resources = Get-YafpResourceContext
                $values = @('OFF', 'OFF', 'OFF', 'OFF')
                if ($null -ne $resources -and $resources.Segments.Count -eq 4) {
                    $values = @($resources.Segments | ForEach-Object { $_.Text })
                    $resourceColors = @($resources.Segments | ForEach-Object {
                        switch ($_.Foreground) {
                            Green { '92' }; Yellow { '93' }; Red { '91' }; default { '90' }
                        }
                    })
                }
                $arguments += @('--resources') + $values
            }
            $arguments += @('--colors', $codexColor) + $resourceColors
            $arguments += @("--background=$background", "--matrix-density=$matrixDensity", "--matrix-color=$matrixColor")
            $arguments += "--matrix-text=$matrixText"
            $arguments += "--matrix-speed=$matrixSpeed"
            $arguments += @('--background-seed', $backgroundSeed, '--background-turn', [Math]::Floor($sampleNumber / 15))
            if ($layoutUntil -ne 'off') { $arguments += @('--layout-until', $layoutUntil) }
            if ($showBackground) { $arguments += '--show-background' }
            $sampleNumber++
            $batch = & $python.Source @arguments --frames json "--shine=$shine" --step $step "--sweep-state=$sweepState"
            if ($LASTEXITCODE -ne 0) {
                throw "yafp-screen: the renderer exited with code $LASTEXITCODE."
            }
            $frames = @(ConvertFrom-Json -InputObject $batch)
            if ($shine -ceq 'random') {
                $sweepState = $frames[0]
                $frames = @($frames[1..($frames.Count - 1)])
            }
            if ($layoutUntil -ne 'off') {
                $layoutUntil = $frames[0]
                $frames = @($frames[1..($frames.Count - 1)])
            }
            $wait = [Diagnostics.Stopwatch]::StartNew()
            $deadline = 0
            foreach ($frame in $frames) {
                [Console]::Write($frame)
                $step++
                $deadline += 1000 / $frames.Count
                do {
                    while ([Console]::KeyAvailable) {
                        $key = [Console]::ReadKey($true)
                        if ($key.KeyChar -in @('f', 'F')) {
                            $layout = if ($layout -eq 'fill') { 'center' } else { 'fill' }
                            $layoutUntil = '0'
                            continue refreshScreen
                        }
                        if ($key.KeyChar -in @('b', 'B')) { $showBackground = -not $showBackground }
                        if ($key.KeyChar -in @('q', 'Q', [char]27, [char]3) -or
                            $key.Key -in @('Q', 'Escape')) { return }
                    }
                    [Threading.Thread]::Sleep(20)
                } while ($wait.ElapsedMilliseconds -lt $deadline)
            }
        }
    }
    finally {
        $Host.UI.Write("`e[0m`e[?25h`e[?1049l`e8")
        [Console]::ForegroundColor = $oldColors
    }
}

function global:Show-YafpScreenIA {
    Show-YafpScreen -View ia @args
}

function global:Show-YafpScreenCodex {
    Show-YafpScreen -View codex @args
}
function global:Show-YafpScreenAntigravity {
    Show-YafpScreen -View antigravity @args
}

function global:Show-YafpScreenGit {
    Show-YafpScreen -View git @args
}

function global:Show-YafpScreenThemes {
    Show-YafpScreen -View themes @args
}

function global:Show-YafpScreenResources {
    Show-YafpScreen -View resources @args
}

Set-Alias -Name yafp-status -Value Show-YafpStatus -Scope Global -Force
Set-Alias -Name yafp-git -Value Show-YafpGit -Scope Global -Force
Set-Alias -Name yafp-refresh -Value Invoke-YafpRefresh -Scope Global -Force
Set-Alias -Name yafp-ack -Value Confirm-YafpRemoteAlert -Scope Global -Force
Set-Alias -Name yafp-demo -Value Show-YafpDemo -Scope Global -Force
Set-Alias -Name yafp-reload -Value Invoke-YafpReload -Scope Global -Force
Set-Alias -Name yafp-help -Value Show-YafpHelp -Scope Global -Force
Set-Alias -Name yafp-stats -Value Show-YafpStats -Scope Global -Force
Set-Alias -Name yafp-msgs -Value Show-YafpMessages -Scope Global -Force
Set-Alias -Name yafp-ia -Value Show-YafpIA -Scope Global -Force
Set-Alias -Name yafp-codex -Value Show-YafpCodex -Scope Global -Force
Set-Alias -Name yafp-antigravity -Value Show-YafpAntigravity -Scope Global -Force
Set-Alias -Name yafp-resources -Value Show-YafpResources -Scope Global -Force
Set-Alias -Name yafp-resources-fix -Value Show-YafpResourcesFix -Scope Global -Force
Set-Alias -Name yafp-demo-resources -Value Show-YafpDemoResources -Scope Global -Force
Set-Alias -Name yafp-screen -Value Show-YafpScreen -Scope Global -Force
Set-Alias -Name yafp-screen-ia -Value Show-YafpScreenIA -Scope Global -Force
Set-Alias -Name yafp-screen-codex -Value Show-YafpScreenCodex -Scope Global -Force
Set-Alias -Name yafp-screen-antigravity -Value Show-YafpScreenAntigravity -Scope Global -Force
Set-Alias -Name yafp-screen-themes -Value Show-YafpScreenThemes -Scope Global -Force
Set-Alias -Name yafp-screen-git -Value Show-YafpScreenGit -Scope Global -Force
Set-Alias -Name yafp-screen-resources -Value Show-YafpScreenResources -Scope Global -Force

Import-YafpTheme
$script:YafpLoadedCommit = Get-YafpCurrentCommit
Install-YafpExitEvent

function prompt {
    $previousSucceeded = $?
    $nativeExitCode = [int](Get-VarSafe 'LASTEXITCODE' 'Global' 0)
    $hadPreviousPrompt = $script:promptRan

    $developmentEnabled = $global:YAFP_DEVEL -eq 1
    if ($developmentEnabled) {
        $totalTimer = [Diagnostics.Stopwatch]::StartNew()
        $errorTimer = [Diagnostics.Stopwatch]::StartNew()
    }
    $wasEmpty = Test-LastInputWasEmpty
    $status = Get-LastCommandStatus `
        -PreviousSucceeded $previousSucceeded `
        -NativeExitCode $nativeExitCode `
        -WasEmpty $wasEmpty
    if ($developmentEnabled) {
        $errorTimer.Stop()
        $generalTimer = [Diagnostics.Stopwatch]::StartNew()
    }

    $clockEnabled = $global:YAFP_CLOCK -eq 1
    if ($clockEnabled) {
        $now = Get-Date
        $timestamp = $now.ToString('yyyy-MM-dd HH:mm:ss')
        $daySymbol = Get-YafpDaySymbol -Hour $now.Hour
    }
    else {
        $timestamp = ''
        $daySymbol = ''
    }
    $previousCommand = ''
    $historyId = 0
    $lastHistory = Get-History -Count 1 -ErrorAction Ignore
    if ($lastHistory) {
        $previousCommand = $lastHistory.CommandLine
        $historyId = $lastHistory.Id
    }
    $null = Update-YafpCommandStats -HistoryId $historyId `
        -WasEmpty $wasEmpty -HadError $status.HadError
    $forceRemoteRefresh = (
        -not $wasEmpty -and
        -not $status.HadError -and
        (Test-YafpGitSyncCommand -CommandLine $previousCommand)
    )

    $computerName = $env:COMPUTERNAME
    $displayPath = Get-YafpDisplayPath
    $isAdmin = Test-YafpAdministrator
    if ($developmentEnabled) {
        $generalTimer.Stop()
        $gitTimer = [Diagnostics.Stopwatch]::StartNew()
    }
    $gitContext = Get-YafpGitContext -ForceRemoteRefresh:$forceRemoteRefresh
    if ($developmentEnabled) {
        $gitTimer.Stop()
        $venvTimer = [Diagnostics.Stopwatch]::StartNew()
    }
    $venvContext = Get-YafpVenvContext
    $resourceContext = Get-YafpResourceContext
    $codexContext = if (Get-Command Get-YafpCodexContext -ErrorAction Ignore) { Get-YafpCodexContext } else { $null }
    $antigravityContext = if (Get-Command Get-YafpAntigravityContext -ErrorAction Ignore) { Get-YafpAntigravityContext } else { $null }
    if ($developmentEnabled) {
        $venvTimer.Stop()
        $totalTimer.Stop()

        $totalMilliseconds = [int]$totalTimer.Elapsed.TotalMilliseconds
        $generalMilliseconds = [int]$generalTimer.Elapsed.TotalMilliseconds
        $gitMilliseconds = [int]$gitTimer.Elapsed.TotalMilliseconds
        $venvMilliseconds = [int]$venvTimer.Elapsed.TotalMilliseconds
        $errorMilliseconds = [int]$errorTimer.Elapsed.TotalMilliseconds
        $timerMilliseconds = [Math]::Max(
            0,
            $totalMilliseconds - $generalMilliseconds - $gitMilliseconds -
                $venvMilliseconds - $errorMilliseconds
        )
        $development = [pscustomobject]@{
            Total = $totalMilliseconds
            General = $generalMilliseconds
            Git = $gitMilliseconds
            Venv = $venvMilliseconds
            Error = $errorMilliseconds
            Timer = $timerMilliseconds
        }
    }
    else {
        $development = $null
    }

    $context = [pscustomobject]@{
        User = $env:USERNAME
        Computer = $computerName
        Path = $displayPath
        IsAdmin = $isAdmin
        IsDevelopment = -not $computerName.StartsWith($global:PRO)
        Timestamp = $timestamp
        PreviousTimestamp = $script:previous_timestamp
        PreviousCommand = $previousCommand
        ExitCode = $status.Code
        HadError = $status.HadError
        ClockEnabled = $clockEnabled
        DaySymbol = $daySymbol
        Git = $gitContext
        Venv = $venvContext
        Resources = $resourceContext
        Codex = $codexContext
        Antigravity = $antigravityContext
        Development = $development
    }

    if ($global:YAFP_OSC133 -eq 1) {
        if ($hadPreviousPrompt) {
            if ($wasEmpty) {
                Write-YafpOsc133Sequence -Payload 'D'
            }
            else {
                Write-YafpOsc133Sequence -Payload "D;$($status.Code)"
            }
        }
        Write-YafpOsc133Sequence -Payload 'A'
    }

    $promptMark = Write-YafpTheme -Context $context
    $script:previous_timestamp = if ($clockEnabled) { $timestamp } else { '' }

    $promptEnd = Get-YafpOsc133Sequence -Payload 'B'
    $promptResult = "$promptMark $promptEnd"
    $null = Invoke-YafpAutoReload -CommandLine $previousCommand `
        -CommandSucceeded (-not $wasEmpty -and -not $status.HadError)
    $global:LASTEXITCODE = $nativeExitCode
    return $promptResult
}

# Detection runs once during loading, outside prompt.
$startupHelper = Join-Path $script:YafpRoot 'scripts/windows/metrics/startup.ps1'
if (Test-Path -LiteralPath $startupHelper -PathType Leaf) {
    . $startupHelper
    $startupArguments = [Environment]::GetCommandLineArgs()
    $explicitScript = @($startupArguments | Where-Object {
        $_ -match '^-(?:NonInteractive|File|f|Command|c|EncodedCommand|ec)$'
    }).Count -gt 0
    $stayInteractive = $startupArguments -contains '-NoExit'
    Register-YafpStartup -Root $script:YafpRoot -Interactive (
        [Environment]::UserInteractive -and
        ($startupArguments -notcontains '-NonInteractive') -and
        (-not $explicitScript -or $stayInteractive)
    )
    if (Get-Command Invoke-YafpStartupUpdate -ErrorAction Ignore) {
        Invoke-YafpStartupUpdate -Interactive (
            [Environment]::UserInteractive -and $Host.Name -eq 'ConsoleHost' -and
            -not [Console]::IsInputRedirected -and
            ($startupArguments -notcontains '-NonInteractive') -and
            (-not $explicitScript -or $stayInteractive)
        )
    }
}
