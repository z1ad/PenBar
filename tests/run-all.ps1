# Runs every test: the syntax check, the unit tests, and the end-to-end tests in
# groups side by side. Prints failures, the slowest sections and the time taken;
# exit code 0 = all passed.
#   .\tests\run-all.ps1
param([switch]$OneGroup)                             # end-to-end tests one after another
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$ahk = "$env:ProgramFiles\AutoHotkey", "$env:LOCALAPPDATA\Programs\AutoHotkey" |
    ForEach-Object { "$_\v2\AutoHotkey64.exe" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $ahk) { throw 'Install AutoHotkey v2 first.' }

# Section names (tests\e2e.ahk). Sections of one group run in turn. Two groups,
# no more: Windows does most window work one piece at a time, so four at once
# took longer than two. Only the second one moves the mouse and brings windows
# to the front.
$first = 'bar layouts|settings window|customise|apps|add an app|tray menu|export, import, reset|shortcut for the pad \(settings\)'
$groups = "^($first)$", "^(?!($first)$)"
if ($OneGroup) { $groups = , '.' }

$tmp = Join-Path $env:TEMP "PenBar-tests-$PID"
New-Item -ItemType Directory $tmp | Out-Null
$clock = [Diagnostics.Stopwatch]::StartNew()
$runs = @(); $copies = @(); $failed = $false
function Start-Test($name, $arguments) {
    $p = Start-Process $ahk -ArgumentList $arguments -NoNewWindow -PassThru -RedirectStandardOutput "$tmp\$name.txt" -RedirectStandardError "$tmp\$name.err"
    $null = $p.Handle                                # so that ExitCode is kept
    [pscustomobject]@{ Name = $name; Process = $p }
}
try {
    $runs += Start-Test 'syntax' "/ErrorStdOut /validate `"$root\PenBar.ahk`""
    $runs += Start-Test 'unit' "/ErrorStdOut `"$root\tests\run-tests.ahk`""
    for ($i = 1; $i -le $groups.Count; $i++) {
        # PenBar runs once per script file: each group needs a copy of its own
        $copy = "$root\tests\e2e-run$i-$PID.ahk"
        Copy-Item "$root\tests\e2e.ahk" $copy; $copies += $copy
        $runs += Start-Test "e2e$i" "/ErrorStdOut `"$copy`" `"$($groups[$i - 1])`""
        Start-Sleep -Milliseconds 100                # their sandboxes are named after the time
    }
    $times = @()
    foreach ($r in $runs) {
        $left = [Math]::Max(1, 330000 - $clock.ElapsedMilliseconds)
        $ended = $r.Process.WaitForExit([int]$left)
        if (-not $ended) { $r.Process.Kill(); $r.Process.WaitForExit() }
        $section = ''
        $lines = Get-Content "$tmp\$($r.Name).txt", "$tmp\$($r.Name).err" -Encoding UTF8
        foreach ($line in $lines) {
            if ($line -match '^\.\.\. (.*)') { $section = $Matches[1] }
            elseif ($line -match '^    ([\d.]+) s$') { $times += [pscustomobject]@{ Section = $section; Seconds = [double]$Matches[1] } }
            elseif ($line) { "$($r.Name): $line" }
        }
        if (-not $ended) { "$($r.Name): stopped responding in '$section'" }
        if (-not $ended -or $r.Process.ExitCode) { $failed = $true }
    }
    'Slowest: ' + (($times | Sort-Object Seconds -Descending | Select-Object -First 6 | ForEach-Object { "$($_.Section) $($_.Seconds) s" }) -join ', ')
    "$($times.Count) sections, $([int]$clock.Elapsed.TotalSeconds) s: $(if ($failed) { 'FAILED' } else { 'all passed' })"
} finally {
    $runs | Where-Object { -not $_.Process.HasExited } | ForEach-Object { $_.Process.Kill() }
    Start-Sleep -Milliseconds 200
    if ($copies) { Remove-Item $copies -ErrorAction SilentlyContinue }
    Remove-Item $tmp -Recurse -ErrorAction SilentlyContinue
}
exit [int]$failed
