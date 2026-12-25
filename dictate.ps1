# PenBar offline dictation helper.
# Listens with Windows' built-in speech recognizer while the flag file exists
# and types what you say into the app you're using. No window, no overlay.
# Started by PenBar; exits on its own when PenBar closes. If it can't listen,
# it writes why to "<flag>.error" and exits, and PenBar says so.
param([string]$Flag, [int]$PenBarPid = 0, [string]$Language = '')

function Stop-WithReason([string]$reason) {
    Set-Content -LiteralPath "$Flag.error" -Value $reason -Encoding ASCII
    exit 1
}

Add-Type -AssemblyName System.Windows.Forms
try {
    Add-Type -AssemblyName System.Speech
    $installed = @([System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers())
} catch {
    Stop-WithReason 'speech'
}
if (-not $installed.Count) { Stop-WithReason 'speech' }

# The language chosen in PenBar's Settings, or the one Windows uses.
$wanted = $installed | Where-Object { $Language -and $_.Culture.TwoLetterISOLanguageName -eq $Language } | Select-Object -First 1
if ($Language -and -not $wanted) { Stop-WithReason 'language' }

try {
    $engine = if ($wanted) { New-Object System.Speech.Recognition.SpeechRecognitionEngine $wanted }
              else { New-Object System.Speech.Recognition.SpeechRecognitionEngine }
    $engine.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
} catch {
    Stop-WithReason 'speech'
}
try {
    $engine.SetInputToDefaultAudioDevice()
} catch {
    Stop-WithReason 'microphone'
}

while ($true) {
    if ($PenBarPid -and -not (Get-Process -Id $PenBarPid -ErrorAction SilentlyContinue)) { break }
    if (Test-Path -LiteralPath $Flag) {
        try {
            $result = $engine.Recognize([TimeSpan]::FromSeconds(1))
        } catch {
            Stop-WithReason 'microphone'             # unplugged while listening
        }
        if ($result -and $result.Confidence -gt 0.25 -and (Test-Path -LiteralPath $Flag)) {
            # SendKeys treats + ^ % ~ ( ) { } [ ] specially: wrap them in braces
            $text = [regex]::Replace($result.Text + ' ', '[+^%~(){}\[\]]', '{$0}')
            [System.Windows.Forms.SendKeys]::SendWait($text)
        }
    } else {
        Start-Sleep -Milliseconds 100
    }
}
$engine.Dispose()
