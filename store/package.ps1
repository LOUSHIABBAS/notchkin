# Wraps a compiled Notchkin.exe into a Microsoft Store package (.msix).
# The Store signs it, so no certificate is needed. Give the three values shown in
# Partner Center under Product management > Product identity; without them the package
# gets stand-in values, which is fine for testing but cannot be submitted.
param(
    [Parameter(Mandatory)][string]$Exe,
    [string]$Out = "Notchkin.msix",
    [string]$Name = "Notchkin.Test",
    [string]$Publisher = "CN=Notchkin Test",
    [string]$PublisherName = "Notchkin Test"
)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot
if ((Get-Content "$root\notchkin.ahk" -Raw) -notmatch 'global VERSION := "(\d+)\.(\d+)(?:\.(\d+))?"') {
    throw "no VERSION in notchkin.ahk"
}
$version = "{0}.{1}.{2}.0" -f $Matches[1], $Matches[2], [int]$Matches[3]    # the Store wants .0 last

$layout = "$PSScriptRoot\layout"
Remove-Item $layout -Recurse -Force -ErrorAction Ignore
New-Item "$layout\Assets" -ItemType Directory | Out-Null
Copy-Item $Exe "$layout\Notchkin.exe"
Copy-Item "$PSScriptRoot\Assets\*.png" "$layout\Assets"
Copy-Item "$root\LICENSE", "$PSScriptRoot\NOTICE.txt" $layout

$manifest = Get-Content "$PSScriptRoot\AppxManifest.xml" -Raw
$values = @{ Name = $Name; Publisher = $Publisher; PublisherName = $PublisherName; Version = $version }
foreach ($key in $values.Keys) {
    $manifest = $manifest.Replace("{$key}", [Security.SecurityElement]::Escape($values[$key]))
}
Set-Content "$layout\AppxManifest.xml" $manifest -Encoding utf8

$makeappx = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" |
    Sort-Object FullName | Select-Object -Last 1
if (!$makeappx) { throw "makeappx.exe not found. Install the Windows SDK." }
& $makeappx.FullName pack /o /d $layout /p $Out
if ($LASTEXITCODE) { throw "makeappx failed" }
