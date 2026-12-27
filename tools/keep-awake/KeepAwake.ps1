# Keep Windows awake until Enter, a time limit, or a program exits.
# Messages are ASCII so Windows PowerShell 5.1 reads this file correctly without a BOM.
$ErrorActionPreference = 'Stop'

$usage = @'
Usage: KeepAwake.cmd [minutes] [/until <program name or PID>] [/display]

  minutes    Stop after this many minutes.
  /until     Stop when the program exits (all copies, if given by name).
  /display   Keep the display on too.

With no options, runs until you press Enter or close the window.
If both minutes and /until are given, whichever comes first stops it.
'@

function Format-Span([TimeSpan]$span) {
    '{0}:{1:00}:{2:00}' -f [int][Math]::Floor($span.TotalHours), $span.Minutes, $span.Seconds
}

# --- Read options ---
$minutes = $null
$target = $null
$display = $false
try {
    for ($i = 0; $i -lt $args.Count; $i++) {
        $arg = [string]$args[$i]
        if ($arg -in '/?', '-?', '/help', '-help', '--help') { Write-Host $usage; exit 0 }
        elseif ($arg -in '/display', '-display', '--display') { $display = $true }
        elseif ($arg -in '/until', '-until', '--until') {
            $i++
            if ($i -ge $args.Count -or -not $args[$i]) { throw '/until needs a program name or PID.' }
            $target = [string]$args[$i]
        }
        else {
            $value = 0.0
            $ok = [double]::TryParse($arg, [Globalization.NumberStyles]::Float,
                [Globalization.CultureInfo]::InvariantCulture, [ref]$value)
            if (-not $ok) { throw "Unknown option: $arg" }
            if (-not ($value -gt 0 -and $value -le 525600)) { throw 'Minutes must be above 0 and at most 525600.' }
            if ($null -ne $minutes) { throw 'Give the number of minutes only once.' }
            $minutes = $value
        }
    }

    # A PID is tracked through its process object, so a reused PID cannot confuse it.
    $watched = $null
    $name = $null
    if ($target -match '^\d+$') {
        try { $watched = [Diagnostics.Process]::GetProcessById([int]$target); [void]$watched.HasExited }
        catch { throw "Cannot watch PID ${target}: it is not running or access is denied." }
        $targetLabel = "$($watched.ProcessName) (PID $target)"
    }
    elseif ($target) {
        $name = $target -replace '\.exe$', ''
        if ([Diagnostics.Process]::GetProcessesByName($name).Count -eq 0) { throw "Program is not running: $name" }
        $targetLabel = $name
    }
}
catch {
    Write-Host $_ -ForegroundColor Red
    Write-Host ''
    Write-Host $usage
    exit 1
}

# --- Block sleep ---
$ES_CONTINUOUS = 2147483648
$ES_SYSTEM_REQUIRED = 1
$ES_DISPLAY_REQUIRED = 2
$oldTitle = $null
$reason = 'Stopped.'
try {
    Add-Type -Name Power -Namespace Awake -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
    $flags = $ES_CONTINUOUS -bor $ES_SYSTEM_REQUIRED
    if ($display) { $flags = $flags -bor $ES_DISPLAY_REQUIRED }

    try {
        if ([Awake.Power]::SetThreadExecutionState($flags) -eq 0) { throw 'Power request failed.' }
        $start = [DateTime]::UtcNow
        $deadline = if ($null -ne $minutes) { $start.AddMinutes($minutes) }

        $screen = if ($display) { 'The display stays on.' } else { 'The display can turn off.' }
        Write-Host "ACTIVE - Automatic sleep is blocked. $screen" -ForegroundColor Green
        if ($deadline) { Write-Host "Stops at $($deadline.ToLocalTime().ToString('yyyy-MM-dd HH:mm:ss'))." }
        if ($target) { Write-Host "Stops when $targetLabel exits." }
        Write-Host 'You can lock Windows with Win+L. Press Enter here or close this window to stop.'

        $oldTitle = $Host.UI.RawUI.WindowTitle
        $redirected = [Console]::IsInputRedirected
        if ($redirected) {
            $line = (New-Object IO.StreamReader([Console]::OpenStandardInput())).ReadLineAsync()
        }

        $tick = 0
        while ($true) {
            $now = [DateTime]::UtcNow
            if ($deadline -and $now -ge $deadline) { $reason = 'Time is up.'; break }

            # Checking programs once a second is plenty; the keyboard is checked more often.
            if ($tick % 5 -eq 0) {
                if ($watched -and $watched.HasExited) { $reason = "$targetLabel has exited."; break }
                if ($name -and [Diagnostics.Process]::GetProcessesByName($name).Count -eq 0) {
                    $reason = "$targetLabel has exited."; break
                }
                $title = "Keep Awake - running $(Format-Span ($now - $start))"
                if ($deadline) { $title += ", $(Format-Span ($deadline - $now)) left" }
                if ($target) { $title += ", until $targetLabel exits" }
                $Host.UI.RawUI.WindowTitle = $title
            }
            $tick++

            if ($redirected) {
                # End of input only counts as a stop when nothing else would stop us.
                if ($line.IsCompleted -and ($null -ne $line.Result -or -not ($deadline -or $target))) { break }
            }
            else {
                $enter = $false
                while ([Console]::KeyAvailable) {
                    if ([Console]::ReadKey($true).Key -eq 'Enter') { $enter = $true }
                }
                if ($enter) { break }
            }
            Start-Sleep -Milliseconds 200
        }
    }
    finally {
        [void][Awake.Power]::SetThreadExecutionState($ES_CONTINUOUS)
        if ($null -ne $oldTitle) { $Host.UI.RawUI.WindowTitle = $oldTitle }
    }
    Write-Host "$reason Normal sleep behavior is restored."
}
catch {
    Write-Host $_ -ForegroundColor Red
    exit 1
}
