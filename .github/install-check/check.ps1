# Checks the published ZoomAI-Setup.exe on a temporary GitHub computer (see .github/workflows/install-check.yml).
#   fresh   install on a computer without ZoomAI, transcribe a short recording, remove everything, look for leftovers
#   update  install the release before the newest, update from inside ZoomAI, then a silent uninstall that keeps the user's data
param([ValidateSet("fresh", "update")][string]$Job, [ValidateSet("he", "en")][string]$Lang = "en")
if ($env:GITHUB_ACTIONS -ne "true") { throw "Only for GitHub's temporary computers: it installs and removes programs." }
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$Setup = "$env:RUNNER_TEMP\setup"
$Logs = "$env:RUNNER_TEMP\logs"
$App = "$env:LOCALAPPDATA\Programs\ZoomAI"
$HomeDir = "$env:LOCALAPPDATA\ZoomNotetaker"
$Data = "$env:APPDATA\ZoomNotetaker"
$Startup = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup\ZoomAI.lnk"
$Desktop = [Environment]::GetFolderPath("Desktop")
$Key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{28487F04-1C60-409A-9C3C-E3D7F85DCA42}_is1"
$Url = "http://127.0.0.1:8770"
$Tags = @(Get-Content "$Setup\tags.txt")
$Bad = @()
$Both = $Job -eq "fresh" -and $Lang -eq "en"  # this one also chooses Claude in the setup wizard
$PS32 = "$env:SystemRoot\SysWOW64\WindowsPowerShell\v1.0\powershell.exe"  # what ZoomAI's uninstaller runs in
$Table = @("### $Job, $Lang, Windows $([Environment]::OSVersion.Version)", "", "| | check | |", "|---|---|---|")
Set-Location $env:RUNNER_TEMP  # never inside a folder that is removed

function Check([string]$name, $ok, [string]$detail = "") {
    $mark = if ($ok) { "ok  " } else { "BAD " }
    Write-Host "$mark $name  $detail"
    $script:Table += "| $($mark.Trim()) | $name | $($detail -replace '[\r\n|]+', ' ') |"
    if (-not $ok) { $script:Bad += $name }
}
function Note([string]$text) { Write-Host "note $text"; $script:Table += "| note | $($text -replace '[\r\n|]+', ' ') | |" }
function Wait-For([scriptblock]$what, [int]$seconds) {
    $until = (Get-Date).AddSeconds($seconds)
    do { try { $r = & $what; if ($r) { return $r } } catch {}; Start-Sleep 2 } while ((Get-Date) -lt $until)
    $null
}
function Api([string]$path, $body = $null) {
    if ($null -eq $body) { return Invoke-RestMethod "$Url$path" -TimeoutSec 60 }
    Invoke-RestMethod "$Url$path" -Method Post -Headers @{ "x-notetaker" = "1" } -ContentType "application/json" -Body ($body | ConvertTo-Json) -TimeoutSec 60
}
function Has([string]$name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }
function Get-Ours { @(Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match "ZoomAI\.pyw|ZoomAI-Setup|\\ZoomNotetaker\\" -and $_.ProcessId -ne $PID }) }
$Dlls = "msvcp140.dll", "msvcp140_1.dll", "vcruntime140.dll", "vcruntime140_1.dll"
function Get-MissingDlls { @($Dlls | Where-Object { -not (Test-Path "$([Environment]::SystemDirectory)\$_") }) }

# ---- what is on the computer: every path before; afterwards only the topmost new ones
$Places = @($env:LOCALAPPDATA, $env:APPDATA, "$env:USERPROFILE\.cache", "$env:USERPROFILE\.local", "$env:USERPROFILE\Documents", $Desktop) | Select-Object -Unique
function Read-Folder([string]$dir) {
    try { @(([IO.DirectoryInfo]$dir).EnumerateFileSystemInfos()) } catch { @() }
}
function Get-AllPaths {
    $all = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $todo = New-Object Collections.Stack
    foreach ($p in $Places) { [void]$all.Add($p); $todo.Push($p) }
    foreach ($x in Read-Folder $env:USERPROFILE) { [void]$all.Add($x.FullName) }
    while ($todo.Count) {
        foreach ($x in Read-Folder $todo.Pop()) {
            [void]$all.Add($x.FullName)
            if (($x -is [IO.DirectoryInfo]) -and -not ($x.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $todo.Push($x.FullName) }
        }
    }
    , $all
}
function Get-NewPaths($before) {
    $new = @(Read-Folder $env:USERPROFILE | Where-Object { -not $before.Contains($_.FullName) } | ForEach-Object { $_.FullName })
    $todo = New-Object Collections.Stack
    foreach ($p in $Places) { $todo.Push($p) }
    while ($todo.Count) {
        foreach ($x in Read-Folder $todo.Pop()) {
            if (-not $before.Contains($x.FullName)) { $new += $x.FullName; continue }
            if (($x -is [IO.DirectoryInfo]) -and -not ($x.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $todo.Push($x.FullName) }
        }
    }
    @($new | Select-Object -Unique)
}
function Get-AllKeys { @(Get-ChildItem HKCU:\Software -Recurse -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) }
# Kept on purpose: Google's own folder (it may hold sign-ins of other Google tools). Python's uninstaller logs are temporary files,
# and the pictures of its programs belong to Windows Search.
$Kept = "\\\.gemini$|\\Temp\\Python 3\.12[^\\]*\.log$|\\AppIconCache\\\d+\\C__Users_[^\\]*_Python312_[^\\]*$"
$OursInName = "zoom|notetaker|huggingface|ivrit|whisper|sherpa|pyannote|antigravity|\\agy|\.gemini|gyan|ffmpeg|Python312|Python 3\.12"

# ---- steps
function Install-Setup([string]$exe, [string]$name) {
    $t = Get-Date
    $hadDlls = -not (Get-MissingDlls)
    $p = Start-Process $exe "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /LANG=$Lang /LOG=`"$Logs\$name-setup.log`"" -PassThru
    $log = "$HomeDir\install.log"
    if (-not $p.WaitForExit(20 * 60000)) {
        $busy = @(Get-CimInstance Win32_Process | Where-Object { $_.CreationDate -gt $t } | ForEach-Object { $_.Name } | Select-Object -Unique) -join ", "
        $step = @(Select-String $log -Pattern "^@@STEP" -ErrorAction SilentlyContinue | ForEach-Object { $_.Line })[-1]
        Copy-Item $log "$Logs\$name-install.log" -ErrorAction SilentlyContinue
        Check "${name}: setup ends" $false "still running after 20 minutes, in $step. Running: $busy"
        throw "setup is stuck"
    }
    # Setup's exit code doesn't say whether the parts were installed: install.log does.
    $text = if (Test-Path $log) { Copy-Item $log "$Logs\$name-install.log"; [IO.File]::ReadAllText($log) } else { "" }
    $err = [regex]::Match($text, "(?m)^@@ERROR (.*)$").Groups[1].Value
    Check "${name}: every part was installed" ($text -match "(?m)^@@DONE" -and -not $err) "exit code $($p.ExitCode), $([int]((Get-Date) - $t).TotalMinutes) minutes $err"
    foreach ($m in [regex]::Matches($text, "(?m)^.*couldn't be installed.*$|^Couldn't install.*$")) { Note $m.Value }
    Check "${name}: Python environment" (Test-Path "$HomeDir\venv\Scripts\pythonw.exe")
    Check "${name}: ffmpeg" ((Has ffmpeg) -or (Test-Path "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Gyan.FFmpeg*\*\bin\ffmpeg.exe") -or (Test-Path "$HomeDir\ffmpeg\bin\ffmpeg.exe"))
    $dll = Get-MissingDlls
    Check "${name}: Visual C++ runtime" (-not $dll) ($dll -join ", ")
    $needless = $hadDlls -and $text -match "Installing Microsoft's Visual C"
    if ($name -eq "old") { if ($needless) { Note "the old version ran the Visual C++ setup needlessly" } }
    else { Check "${name}: no needless Visual C++ setup (it asks for permission)" (-not $needless) }
    Check "${name}: speaker models" ((Test-Path "$HomeDir\models\sherpa-onnx-pyannote-segmentation-3-0\model.onnx") -and (Test-Path "$HomeDir\models\3dspeaker*.onnx"))
    Check "${name}: Google's AI tool" (Test-Path "$env:LOCALAPPDATA\agy\bin\agy.exe")
    if ($Both) { Check "${name}: Claude's tool" ((Test-Path "$env:USERPROFILE\.local\bin\claude.exe") -or (Has claude)) }
    Check "${name}: shortcuts" ((Test-Path "$Desktop\ZoomAI.lnk") -and (Test-Path "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\ZoomAI.lnk"))
    Check "${name}: starts with Windows" (Test-Path $Startup)
    Check "${name}: listed in Windows' apps" (Test-Path -LiteralPath $Key)
    if (Test-Path "$HomeDir\installed_tools.json") { Note "tools this setup brought: $([IO.File]::ReadAllText("$HomeDir\installed_tools.json"))" }
}
function Start-ZoomAI([string]$version) {  # exactly what the start-with-Windows shortcut does
    Start-Process $Startup
    $s = Wait-For { Api "/api/status" } 180
    Check "ZoomAI starts" ($null -ne $s) "version $($s.version)"
    Check "it is version $version" ($s.version -eq $version) "$($s.version)"
    try { (Invoke-WebRequest "$Url/" -UseBasicParsing -TimeoutSec 60).StatusCode | ForEach-Object { Check "its window's page opens" ($_ -eq 200) } } catch { Check "its window's page opens" $false $_.Exception.Message }
}
function Test-Transcription {
    $wav = "$env:RUNNER_TEMP\lesson.wav"
    Add-Type -AssemblyName System.Speech
    $v = New-Object System.Speech.Synthesis.SpeechSynthesizer
    $v.SetOutputToWaveFile($wav)
    $v.Speak("Good morning everyone. Today we will talk about electric circuits. The voltage is equal to the current times the resistance. Please send the homework before Monday.")
    $v.Dispose()
    [void](Api "/api/settings" @{ language = "en"; setup_done = $true })
    $r = & curl.exe -s -H "x-notetaker: 1" -F "file=@$wav" -F "title=Install check" -F "process=transcript" "$Url/api/import" | ConvertFrom-Json
    if (-not $r.id) { Check "a recording can be added" $false ($r | ConvertTo-Json -Compress); return }
    $id = [uri]::EscapeDataString($r.id)
    $t = Get-Date
    $m = Wait-For { $x = Api "/api/meetings/$id"; if ($x.status -in "done", "error") { $x } } 1500
    $said = $m.transcript | ConvertTo-Json -Depth 5 -Compress
    Check "a recording is transcribed on the computer" ($m.status -eq "done" -and $said -match "voltage|resistance|homework|circuit") "$($m.status) $($m.error), $([int]((Get-Date) - $t).TotalSeconds) seconds"
    if ($said) { Set-Content "$Logs\transcript.json" $said -Encoding UTF8 }
    Wait-Idle
    $r.id
}
function Save-AppLog([string]$name) {
    if (-not (Test-Path "$Data\notetaker.log")) { Note "no notetaker.log"; return }
    Copy-Item "$Data\notetaker.log" "$Logs\$name-notetaker.log"
    $bad = @(Select-String "$Data\notetaker.log" -Pattern " ERROR |Traceback" | Select-Object -First 5)
    Check "${name}: ZoomAI's log has no errors" (-not $bad) (($bad | ForEach-Object { $_.Line }) -join " / ")
}

function Wait-Idle { [void](Wait-For { $x = Api "/api/status"; -not $x.processing -and -not @($x.queued).Count } 600) }
function Save-Result {
    [void](New-Item -ItemType Directory -Force "$Logs\other")
    Copy-Item "$env:TEMP\dd_vcredist*.log", "$env:TEMP\Python 3.12*.log" "$Logs\other" -ErrorAction SilentlyContinue
    Get-ChildItem "$env:LOCALAPPDATA\Packages\Microsoft.DesktopAppInstaller*\LocalState\DiagOutputDir" -Recurse -Filter *.log -ErrorAction SilentlyContinue | Copy-Item -Destination "$Logs\other"
    $script:Table | Out-File $env:GITHUB_STEP_SUMMARY -Encoding utf8 -Append
    Set-Content "$Logs\result.md" $script:Table -Encoding UTF8
}
trap {  # the check itself broke: keep what there is
    Write-Host "STOPPED at line $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message) $($_.ErrorDetails.Message)"
    $Table += "| BAD | the check stopped at line $($_.InvocationInfo.ScriptLineNumber) | |"
    if (Test-Path "$Data\notetaker.log") { Copy-Item "$Data\notetaker.log" "$Logs\stopped-notetaker.log" }
    Save-Result
    exit 1
}

# ---- how clean is this computer?
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole("Administrators")
Note "winget: $(Has winget), ffmpeg: $(Has ffmpeg), administrator: $admin"
Note "Windows' own tar: $(& "$env:SystemRoot\System32\tar.exe" --version)"
if ($Job -eq "fresh") {
    # GitHub's computers come with developer tools that a home computer doesn't have. Hide what setup looks for.
    $env:Path = @($env:Path -split ";" | Where-Object { $_ -and $_ -notmatch "\\Git\\|msys|mingw|Strawberry|cygwin" }) -join ";"
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) { foreach ($f in @(Get-Command py -All)) { Rename-Item $f.Source "py.hidden.exe" -ErrorAction SilentlyContinue } }
    Get-ItemProperty "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*" -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match "^Microsoft Visual C\+\+ .*Redistributable \(x64\)|^Microsoft Visual C\+\+ v14 Redistributable \(x64\)" -and $_.DisplayName -notmatch "2012|2013" -and $_.QuietUninstallString } | ForEach-Object {
            Write-Host "removing $($_.DisplayName)"
            if ($_.QuietUninstallString -match '^"([^"]+)"\s*(.*)$') { Start-Process $Matches[1] "$($Matches[2]) /norestart" -Wait }
        }
    [void](Wait-For { -not @(Get-Process vc_redist*, VC_redist* -ErrorAction SilentlyContinue).Count } 120)
    Note "bzip2: $(Has bzip2)"
}
$noPy = -not (Has py) -and -not (Test-Path "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe")
Note "Python has to be installed: $noPy. Visual C++ files missing: $((Get-MissingDlls) -join ', ')"

$version = $Tags[0].TrimStart("v")
if ($Job -eq "fresh") {
    $paths = Get-AllPaths
    $keys = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($k in Get-AllKeys) { [void]$keys.Add($k) }
    $path = [Environment]::GetEnvironmentVariable("Path", "User")

    if ($Both) {  # the wizard's page starts with the tools an earlier setup installed: "both"
        [void](New-Item -ItemType Directory -Force $Data)
        Set-Content "$Data\settings.yaml" "install_engines:`n- gemini_cli`n- claude_cli" -Encoding Ascii
    }
    Install-Setup "$Setup\new\ZoomAI-Setup.exe" "install"
    Start-ZoomAI $version
    try { foreach ($h in @(Api "/api/health" | ForEach-Object { $_ })) { Note "system check: $($h.key) ok=$($h.ok)" } } catch { Check "the system check runs" $false $_.Exception.Message }
    [void](Test-Transcription)
    Save-AppLog "install"

    # Everything ticked in the uninstall window. The window only calls these functions; nobody can click it here.
    $copy = "$env:RUNNER_TEMP\remove"; [void](New-Item -ItemType Directory -Force $copy)
    Copy-Item "$App\uninstall.ps1" $copy
    Set-Content "$copy\all.ps1" -Encoding Ascii -Value @'
param($App, $Out)
. "$PSScriptRoot\uninstall.ps1" -LibOnly -App $App
$S = New-State; Invoke-Scan
$ids = @($S.Items | ForEach-Object { $_.Id })
Remove-Chosen $ids
@{ ids = $ids; left = @($S.Left); failed = @($S.Failed); freed = $S.Freed } | ConvertTo-Json | Set-Content $Out -Encoding UTF8
'@
    & $PS32 -NoProfile -ExecutionPolicy Bypass -File "$copy\all.ps1" $App "$Logs\remove.json" 2>&1 | Out-Host
    $r = if (Test-Path "$Logs\remove.json") { Get-Content "$Logs\remove.json" -Raw | ConvertFrom-Json }
    Check "the uninstaller finishes" ($null -ne $r) "$($r.ids -join ', '), $([int]($r.freed / 1MB)) MB"
    Check "it reports nothing left" ($r -and -not $r.left -and -not $r.failed) (@($r.left) + @($r.failed) -join "; ")
    [void](Wait-For { -not (Test-Path -LiteralPath $Key) -and -not (Test-Path $App) } 60)
    Check "the program's folder is gone" (-not (Test-Path $App))
    Check "gone from Windows' apps" (-not (Test-Path -LiteralPath $Key))
    $run = Get-Ours
    Check "nothing of it is running" (-not $run) (($run | ForEach-Object { $_.Name }) -join ", ")

    $late = Test-Path "HKCU:\Software\Python\PythonCore\3.12"
    $t = Get-Date
    [void](Wait-For { -not @(Get-CimInstance Win32_Process | Where-Object { $_.Name -like "python-3.12*" -or $_.CommandLine -match "python-3\.12" }).Count } 240)
    Note "Python was still registered when the uninstaller finished: $late. Its own uninstaller ended $([int]((Get-Date) - $t).TotalSeconds) seconds later. Registered now: $(Test-Path "HKCU:\Software\Python\PythonCore\3.12")"
    if (Test-Path "$env:LOCALAPPDATA\Programs\Python\Python312") {
        $rest = @(Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python312" -Recurse -File -Force)
        Note "in Python's folder: $($rest.Count) files, $([int](($rest | Measure-Object Length -Sum).Sum / 1MB)) MB, for example $(($rest | Select-Object -First 5 | ForEach-Object { $_.Name }) -join ', ')"
    }
    $new = @(Get-NewPaths $paths)
    $newKeys = @(Get-AllKeys | Where-Object { -not $keys.Contains($_) })
    Set-Content "$Logs\left-files.txt" $new -Encoding UTF8
    if (Test-Path "$env:USERPROFILE\.cache\huggingface") { Note "in .cache\huggingface: $(@(Get-ChildItem "$env:USERPROFILE\.cache\huggingface" -Recurse -Force | Select-Object -First 15 | ForEach-Object { $_.FullName.Substring("$env:USERPROFILE\.cache\huggingface".Length) }) -join ', ')" }
    Set-Content "$Logs\left-registry.txt" $newKeys -Encoding UTF8
    $mine = @($new | Where-Object { $_ -match $OursInName -and $_ -notmatch $Kept }); $mineKeys = @($newKeys | Where-Object { $_ -match $OursInName })
    Check "no files left (compared with before)" (-not $mine) ($mine -join "; ")
    Check "no registry entries left (compared with before)" (-not $mineKeys) ($mineKeys -join "; ")
    $added = @([Environment]::GetEnvironmentVariable("Path", "User") -split ";" | Where-Object { $_ -and ($path -split ";") -notcontains $_ })
    Check "nothing left in PATH" (-not $added) ($added -join "; ")
    Note "other new files and folders (Windows' own): $($new.Count - $mine.Count), listed in left-files.txt"
} else {
    $old = $Tags[1].TrimStart("v")
    Install-Setup "$Setup\old\ZoomAI-Setup.exe" "old"
    Start-ZoomAI $old
    $id = @(Test-Transcription)[-1]
    [void](Api "/api/settings" @{ glossary = "install-check-word" })
    $meetings = (Api "/api/settings").output_dir

    # "Update now", exactly as the button does it. GitHub sometimes refuses its shared computers: then a saved copy of the answer.
    $u = Api "/api/update/check" @{}
    if ($u.update.version -ne $version) {
        Note "The update check didn't offer $version (a pre-release isn't offered to anyone; $($u.error)): using a saved copy of GitHub's answer"
        Get-Ours | Where-Object { $_.CommandLine -match "ZoomAI\.pyw" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Start-Sleep 3
        $env:ZOOMAI_UPDATE_API = "file:///" + ("$Setup\latest.json" -replace "\\", "/")
        Start-Process "$HomeDir\venv\Scripts\pythonw.exe" "`"$App\ZoomAI.pyw`" --background" -WorkingDirectory $App
        [void](Wait-For { Api "/api/status" } 180)
        $u = Api "/api/update/check" @{}
    }
    Check "the update is offered" ($u.update.version -eq $version) "$($u.update.version) $($u.error)"
    [void](Api "/api/update/install" @{})
    $s = Wait-For { $x = Api "/api/status"; if ($x.version -eq $version) { $x } } 1500
    try { $j = Api "/api/update/job" | ConvertTo-Json -Compress } catch { $j = "no answer" }
    Check "it updates itself and opens again" ($null -ne $s) "version $($s.version), $j"
    if (Test-Path "$HomeDir\install.log") {
        Copy-Item "$HomeDir\install.log" "$Logs\update-install.log"
        Check "update: no needless Visual C++ setup (it asks for permission)" ([IO.File]::ReadAllText("$HomeDir\install.log") -notmatch "Installing Microsoft's Visual C")
    }
    Start-Sleep 5
    Check "the settings were kept" ("$((Api '/api/settings').glossary)" -match "install-check-word")
    Check "the meeting was kept" (@(Api "/api/meetings" | ForEach-Object { $_ } | Where-Object { $_.id -eq $id }).Count -eq 1)
    Check "still starts with Windows" (Test-Path $Startup)
    Save-AppLog "update"

    Copy-Item "$App\uninstall.ps1" "$env:RUNNER_TEMP\uninstall.ps1"
    # A silent uninstall (winget, a company computer): the program goes, what the user made stays.
    Start-Process "$App\unins000.exe" "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART"
    [void](Wait-For { -not (Test-Path -LiteralPath $Key) -and -not (Test-Path $App) } 600)
    Check "the program's folder is gone" (-not (Test-Path $App)) ((@(Get-ChildItem $App -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 5 | ForEach-Object { $_.Name })) -join ", ")
    Check "gone from Windows' apps" (-not (Test-Path -LiteralPath $Key))
    Check "the Python environment and the models are gone" (-not (Test-Path "$HomeDir\venv") -and -not (Test-Path "$HomeDir\models") -and -not (Get-ChildItem "$env:USERPROFILE\.cache\huggingface\hub" -Filter "models--ivrit*" -ErrorAction SilentlyContinue))
    Check "the shortcuts are gone" (-not (Test-Path $Startup) -and -not (Test-Path "$Desktop\ZoomAI.lnk"))
    Check "the settings stay" (Test-Path "$Data\settings.yaml")
    $kept = @(Get-ChildItem $meetings -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -match [regex]::Escape($id) })
    Check "the meeting stays" ($kept.Count -gt 0) "$($kept.Count) files"
    $run = Get-Ours
    Check "nothing of it is running" (-not $run) (($run | ForEach-Object { $_.Name }) -join ", ")

    # ffmpeg alone, as when only it is ticked in the uninstall window. winget itself doesn't always find it.
    if (Test-Path "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Gyan.FFmpeg*") {
        Set-Content "$env:RUNNER_TEMP\ffmpeg.ps1" -Encoding Ascii -Value @'
param($App)
. "$PSScriptRoot\uninstall.ps1" -LibOnly -App $App
$S = New-State; Invoke-Scan
Remove-Chosen @("ffmpeg")
"left: $(@($S.Left) + @($S.Failed) -join '; ')"
'@
        & $PS32 -NoProfile -ExecutionPolicy Bypass -File "$env:RUNNER_TEMP\ffmpeg.ps1" $App 2>&1 | Out-Host
        $wg = "$env:LOCALAPPDATA\Microsoft\WinGet"
        $rest = @(Get-ChildItem "$wg\Packages\Gyan.FFmpeg*", "$wg\Links\ff*.exe" -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
        $rest += @(Get-ChildItem "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall" | Where-Object { $_.PSChildName -like "Gyan.FFmpeg*" } | ForEach-Object { $_.Name })
        Check "ffmpeg is removed completely" (-not $rest) ($rest -join "; ")
    }
}

Save-Result
if ($Bad.Count) { Write-Host "`n$($Bad.Count) problems: $($Bad -join '; ')"; exit 1 }
Write-Host "`nEverything is fine."
exit 0
