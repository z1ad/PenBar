# Builds dist\PenBar.exe and dist\PenBar.exe.sha256 with Ahk2Exe, AutoHotkey's
# script compiler. Used by GitHub Actions; also works by hand:
#   .\build.ps1
# Give -Compiler or -Base when AutoHotkey isn't in one of the usual places.
param([string]$Compiler = '', [string]$Base = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Find-File([string]$given, [string]$path) {
    if ($given) { return (Resolve-Path $given).Path }
    foreach ($root in "$env:ProgramFiles\AutoHotkey", "$env:LOCALAPPDATA\Programs\AutoHotkey") {
        if (Test-Path "$root\$path") { return "$root\$path" }
    }
    throw "Can't find $path. Install AutoHotkey v2 and its compiler, or give the path."
}
$Compiler = Find-File $Compiler 'Compiler\Ahk2Exe.exe'
$Base = Find-File $Base 'v2\AutoHotkey64.exe'

New-Item -ItemType Directory -Force dist | Out-Null
Remove-Item dist\PenBar.exe, dist\PenBar.exe.sha256 -ErrorAction SilentlyContinue
$build = @('/in', 'PenBar.ahk', '/out', 'dist\PenBar.exe', '/base', "`"$Base`"", '/silent', 'verbose')
$p = Start-Process $Compiler -ArgumentList $build -NoNewWindow -Wait -PassThru
if ($p.ExitCode -or -not (Test-Path dist\PenBar.exe)) { throw "Ahk2Exe failed (exit code $($p.ExitCode))." }

$hash = (Get-FileHash dist\PenBar.exe -Algorithm SHA256).Hash.ToLower()
Set-Content dist\PenBar.exe.sha256 "$hash  PenBar.exe" -Encoding ASCII
"Built dist\PenBar.exe $((Get-Item dist\PenBar.exe).VersionInfo.FileVersion), SHA-256 $hash"
