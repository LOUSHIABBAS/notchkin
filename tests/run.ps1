# Runs the tests on Windows. Usage: tests/run.ps1 path\to\AutoHotkey64.exe
param([Parameter(Mandatory)][string]$Ahk)
$ErrorActionPreference = "Stop"
$work = Join-Path ([IO.Path]::GetTempPath()) "notchkin-test"
Remove-Item $work -Recurse -Force -ErrorAction Ignore
New-Item $work -ItemType Directory | Out-Null
Copy-Item "$PSScriptRoot\*.ahk", "$PSScriptRoot\..\notchkin.ahk" $work
Copy-Item $Ahk "$work\notes.exe"
Copy-Item $Ahk "$work\Terminal Lounge.exe"
Copy-Item $Ahk "$work\claude.exe"          # the stand-in must look like claude.exe
$env:NOTCHKIN_DIR = $work
Set-Content "$work\settings.ini" "[Notchkin]`r`nwelcomed=1`r`nclaude.exe width=700`r`nclaude.exe height=500"

$check = Start-Process $Ahk "/ErrorStdOut /validate `"$work\notchkin.ahk`"" -Wait -PassThru
if ($check.ExitCode) { throw "notchkin.ahk does not validate" }
$app = Start-Process "$work\claude.exe" "`"$work\standin.ahk`" Chrome_WidgetWin_1 Claude 60 0xE8EFF0" -PassThru
$notes = Start-Process "$work\notes.exe" "`"$work\standin.ahk`" NotesStandin Notes 700 0x40302A" -PassThru
$lounge = Start-Process "$work\Terminal Lounge.exe" "`"$work\standin.ahk`" LoungeStandin Lounge 1000 0x281608" -PassThru
Start-Sleep 2
$notch = Start-Process $Ahk "`"$work\notchkin.ahk`"" -PassThru
Start-Sleep 2
$drive = Start-Process $Ahk "`"$work\drive.ahk`"" -PassThru
$finished = $drive.WaitForExit(180000)
Get-Content "$work\results.txt" -ErrorAction Ignore
$app, $notes, $lounge, $notch, $drive | Where-Object { !$_.HasExited } | Stop-Process -Force
if (!$finished -or (Get-Content "$work\results.txt" -Tail 1) -ne "PASS") { exit 1 }
