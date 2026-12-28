# Tests the Update button end to end against a pretend GitHub and a pretend website on this PC.
#   pwsh -NoProfile -File test-updater.ps1 -Zip <released zip> -Updater <new updater.ps1> [-Quiet]
# A copy of the updater gets its three web addresses swapped for local ones; nothing else in it is changed.
# -ReleaseZip: a ready packed zip with version 9.0.0 inside, used as the pretend release (tests how the zip was packed).
param([string]$Zip, [string]$Updater, [string]$ReleaseZip, [switch]$Quiet)
$ErrorActionPreference = 'Stop'
$onWin = [Environment]::OSVersion.Platform -eq 'Win32NT'
$shell = (Get-Process -Id $PID).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('upd test ' + [Guid]::NewGuid().ToString('N').Substring(0, 6))   # a space, like many Windows names
$web = Join-Path $root 'web'; New-Item -ItemType Directory -Force -Path $web | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$port = Get-Random -Minimum 20000 -Maximum 40000
$base = "http://localhost:$port/"
$utf8 = New-Object Text.UTF8Encoding($false)

. (Join-Path $PSScriptRoot 'pretend-program.ps1')
$program = Join-Path $root 'program.exe'; New-Program $program 'New'

function Use-LocalAddresses([string]$text) {
  foreach ($pair in @(@('"https://api.github.com/repos/$ReleaseRepo/releases/latest"', "'${base}latest.json'"),
      @('"https://github.com/$ReleaseRepo/releases/download/"', "'${base}dl/'"), @("'https://flamodungeon.neocities.org/'", "'$base'"))) {
    if (-not $text.Contains($pair[0])) { throw "address not found: $($pair[0])" }
    $text = $text.Replace($pair[0], $pair[1])
  }
  return $text
}
$text = Use-LocalAddresses ([IO.File]::ReadAllText($Updater))
# The released updater: the one that friends click to get this version.
$x = Join-Path $root 'released'; [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $x)
$released = Use-LocalAddresses ([IO.File]::ReadAllText((Join-Path $x 'MixItUpDungeon/source/updater.ps1')))

function Set-Version([string]$folder, [string]$v) {
  $e = Join-Path $folder 'source/engine.cs'
  $t = [IO.File]::ReadAllText($e); $t = [regex]::Replace($t, 'Version = "[0-9.]+"', "Version = `"$v`"", 'None'); [IO.File]::WriteAllText($e, $t, $utf8)
  [IO.File]::WriteAllText((Join-Path $folder 'website/version.txt'), "$v`n")
}
# The new release: the real zip with a higher version number and the new updater inside.
function Make-Release([string]$v, [string]$name) {
  $d = Join-Path $root "rel-$name"; [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $d)
  $g = Join-Path $d 'MixItUpDungeon'; Set-Version $g $v; Convert-Download $g $program
  [IO.File]::WriteAllText((Join-Path $g 'source/updater.ps1'), $text, $utf8)
  New-Item -ItemType Directory -Force -Path (Join-Path $web 'dl') | Out-Null
  $z = Join-Path $web "dl/$name.zip"
  [IO.Compression.ZipFile]::CreateFromDirectory($d, $z)
  return (Get-FileHash -LiteralPath $z -Algorithm SHA256).Hash.ToLower()
}
function Publish([string]$v, [string]$file, [string]$gitHash, [string]$site, [string]$prefix = "${base}dl/") {
  $dig = 'null'; if ($gitHash) { $dig = "`"sha256:$gitHash`"" }
  [IO.File]::WriteAllText((Join-Path $web 'latest.json'), "{`"tag_name`":`"v$v`",`"published_at`":`"2026-12-26T12:34:56Z`",`"assets`":[{`"name`":`"MixItUpDungeon.zip`",`"digest`":$dig,`"browser_download_url`":`"$prefix$file.zip`"}]}")
  [IO.File]::WriteAllText((Join-Path $web 'zip-fingerprint.txt'), $site)
}
# With -Released it has the updater from the released zip.
function New-Game([string]$v, [string]$extraCfg = '', [switch]$Released) {
  $docs = Join-Path $root ('docs ' + [Guid]::NewGuid().ToString('N').Substring(0, 6)); $x = Join-Path $root ([Guid]::NewGuid().ToString('N'))
  [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $x)
  New-Item -ItemType Directory -Force -Path $docs | Out-Null
  $g = Join-Path $docs 'MixItUpDungeon'; Move-Item -LiteralPath (Join-Path $x 'MixItUpDungeon') -Destination $g
  Set-Version $g $v; $own = $text; if ($Released) { $own = $script:released }
  [IO.File]::WriteAllText((Join-Path $g 'source/updater.ps1'), $own, $utf8)
  New-Item -ItemType Directory -Force -Path (Join-Path $g 'data') | Out-Null
  [IO.File]::WriteAllText((Join-Path $g 'data/players.txt'), "hero`tTester`t42`r`n")
  [IO.File]::WriteAllText((Join-Path $g 'config.txt'), "PotionPrice=61`r`nChannelName=tester`r`n$extraCfg")
  return $docs
}
function Snapshot([string]$docs) {
  $o = @{}; Get-ChildItem -LiteralPath $docs -Recurse -File | ForEach-Object { $o[$_.FullName] = (Get-FileHash -LiteralPath $_.FullName).Hash }; return $o
}
function Same($a, $b) { if ($a.Count -ne $b.Count) { return $false }; foreach ($k in $a.Keys) { if ($a[$k] -ne $b[$k]) { return $false } }; return $true }
function Run-Update([string]$docs, [string]$answers = '', [switch]$Pause, [switch]$FromProgram) {
  $u = Join-Path $docs 'MixItUpDungeon/source/updater.ps1'
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $u, '-Update', '-DocsOverride', $docs, '-NoApps'); if (-not $Pause) { $a += '-NoPause' }; if ($FromProgram) { $a += '-FromProgram' }
  $ErrorActionPreference = 'Continue'
  $out = ($answers | & $shell @a 2>&1 | Out-String); $script:code = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  return $out
}
$script:bad = 0; $script:n = 0
function Check([string]$name, [bool]$ok, [string]$out) {
  $script:n++
  if (-not $ok) { $script:bad++; Write-Host "FAIL $name (exit $script:code)"; Write-Host $out } elseif (-not $Quiet) { Write-Host "ok   $name" }
}
function Temp-Left { return @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'MixItUpDungeon-update-*').Count }

# The pretend GitHub and website.
$job = Start-Job -ArgumentList $web, $base -ScriptBlock {
  param($web, $base)
  $l = New-Object Net.HttpListener; $l.Prefixes.Add($base); $l.Start()
  while ($true) {
    $c = $l.GetContext(); $p = Join-Path $web $c.Request.Url.AbsolutePath.TrimStart('/')
    if (Test-Path -LiteralPath $p -PathType Leaf) { $b = [IO.File]::ReadAllBytes($p); $c.Response.ContentLength64 = $b.Length; $c.Response.OutputStream.Write($b, 0, $b.Length) } else { $c.Response.StatusCode = 404 }
    $c.Response.Close()
  }
}
try {
  $h = Make-Release '9.0.0' 'good'
  if ($ReleaseZip) { Copy-Item -LiteralPath $ReleaseZip -Destination (Join-Path $web 'dl/good.zip') -Force; $h = (Get-FileHash -LiteralPath $ReleaseZip -Algorithm SHA256).Hash.ToLower() }
  $wrongIn = Make-Release '8.0.0' 'wrongver'
  $fake = 'a' * 64
  Publish '9.0.0' 'good' $h "9.0.0 $h"
  $up = $false; for ($i = 0; $i -lt 40 -and -not $up; $i++) { try { Invoke-WebRequest -UseBasicParsing "${base}latest.json" | Out-Null; $up = $true } catch { Start-Sleep -Milliseconds 500 } }
  if (-not $up) { throw ('test server did not start: ' + (Receive-Job $job 2>&1 | Out-String)) }

  # Everything that must refuse and change nothing.
  $cases = @(
    @('already up to date', '9.0.0', { Publish '9.0.0' 'good' $h "9.0.0 $h" }, "You're up to date", 0),
    @('GitHub older than installed', '9.5.0', { Publish '9.0.0' 'good' $h "9.0.0 $h" }, "You're up to date", 0),
    @('no answer from GitHub', '3.7.68', { Remove-Item (Join-Path $web 'latest.json') }, "Couldn't reach GitHub", 2),
    @('garbage from GitHub', '3.7.68', { [IO.File]::WriteAllText((Join-Path $web 'latest.json'), '<html>no</html>') }, "Couldn't reach GitHub", 2),
    @('no fingerprint on GitHub', '3.7.68', { Publish '9.0.0' 'good' '' "9.0.0 $h" }, "isn't ready yet", 2),
    @('download from another address', '3.7.68', { Publish '9.0.0' 'good' $h "9.0.0 $h" 'https://evil.example.com/' }, "isn't ready yet", 2),
    @('website behind', '3.7.68', { Publish '9.0.0' 'good' $h "3.7.67 $fake" }, "hasn't confirmed it yet", 2),
    @('website empty', '3.7.68', { Publish '9.0.0' 'good' $h '' }, "hasn't confirmed it yet", 2),
    @('website disagrees', '3.7.68', { Publish '9.0.0' 'good' $h "9.0.0 $fake" }, 'STOP: the download', 2),
    @('damaged download', '3.7.68', { Publish '9.0.0' 'good' $fake "9.0.0 $fake" }, 'damaged or not the real one', 2),
    @('download missing', '3.7.68', { Publish '9.0.0' 'nothere' $h "9.0.0 $h" }, "didn't finish", 2),
    @('wrong version inside', '3.7.68', { Publish '9.0.0' 'wrongver' $wrongIn "9.0.0 $wrongIn" }, "isn't version 9.0.0 inside", 2))
  foreach ($c in $cases) {
    & $c[2]; $d = New-Game $c[1]; $before = Snapshot $d; $o = Run-Update $d
    Check $c[0] ($o.Contains($c[3]) -and $script:code -eq $c[4] -and (Same $before (Snapshot $d))) $o
  }

  # A normal update, started with the released version's own updater.
  Publish '9.0.0' 'good' $h "9.0.0 $h"
  $d = New-Game '3.7.69' "NeocitiesApiKey=TESTKEY123`r`n" -Released; $g = Join-Path $d 'MixItUpDungeon'
  $heroes = [IO.File]::ReadAllText((Join-Path $g 'data/players.txt')); $o = Run-Update $d
  $cfg = [IO.File]::ReadAllText((Join-Path $g 'config.txt')); $btn = Join-Path $g 'Update Lurk and Loot.bat'
  Check 'update installs the new version' ($script:code -eq 0 -and [IO.File]::ReadAllText((Join-Path $g 'source/engine.cs')).Contains('Version = "9.0.0"')) $o
  Check 'the program is there, the old command files are not' ((Test-Path -LiteralPath (Join-Path $g 'Lurk and Loot.exe')) -and -not (Test-Path -LiteralPath (Join-Path $g 'mixitup-commands')) -and -not (Test-Path -LiteralPath (Join-Path $g 'scripts')) -and $o.Contains('In Mix It Up, delete the old game commands')) $o
  Check 'heroes are the same' ([IO.File]::ReadAllText((Join-Path $g 'data/players.txt')) -ceq $heroes) $o
  Check 'settings are kept' ($cfg.Contains('PotionPrice=61') -and $cfg.Contains('NeocitiesApiKey=TESTKEY123')) $o
  Check 'button is there' (Test-Path -LiteralPath $btn) $o
  $leak = @(Get-ChildItem -LiteralPath (Join-Path $g 'old-scripts') -Recurse -File | Where-Object { [IO.File]::ReadAllText($_.FullName).Contains('TESTKEY123') })
  Check 'no backup holds the key' ($leak.Count -eq 0 -and -not $o.Contains('TESTKEY123')) $o
  $o = Run-Update $d; Check 'second click says up to date' ($o.Contains("You're up to date") -and $script:code -eq 0) $o

  # overlay-big.html: backed up when the old game has one (a game without one must update fine too: every other case here).
  $d = New-Game '3.7.68'; $g = Join-Path $d 'MixItUpDungeon'; [IO.File]::WriteAllText((Join-Path $g 'overlay-big.html'), 'old big overlay'); $o = Run-Update $d
  $bk = @(Get-ChildItem -LiteralPath (Join-Path $g 'old-scripts') -Recurse -File -Filter 'overlay-big.html')
  Check 'big overlay is backed up' ($script:code -eq 0 -and $bk.Count -eq 1 -and [IO.File]::ReadAllText($bk[0].FullName) -eq 'old big overlay') $o

  # v3.7.70: a data folder with subfolders is backed up whole, and the notes go into data\notes.
  $d = New-Game '3.7.68'; $g = Join-Path $d 'MixItUpDungeon'
  foreach ($sub in 'saves', 'live', 'notes', 'checks') { New-Item -ItemType Directory -Force -Path (Join-Path $g "data/$sub") | Out-Null }
  [IO.File]::WriteAllText((Join-Path $g 'data/saves/shrines.txt'), 'my shrines'); [IO.File]::WriteAllText((Join-Path $g 'data/live/tick.txt'), 'tick')
  [IO.File]::WriteAllText((Join-Path $g 'data/notes/log.txt'), 'my log'); [IO.File]::WriteAllText((Join-Path $g 'data/checks/experimental.txt'), 'x')
  [IO.File]::WriteAllText((Join-Path $g 'data/CHANGELOG.md'), 'old notes'); [IO.File]::WriteAllText((Join-Path $g 'data/UPDATE - what to do.txt'), 'old steps')
  $o = Run-Update $d; $bk = @(Get-ChildItem -LiteralPath (Join-Path $g 'old-scripts') -Directory -Filter 'before-install-*')[0].FullName
  Check 'subfolders: backed up' ($script:code -eq 0 -and [IO.File]::ReadAllText((Join-Path $bk 'game-data/saves/shrines.txt')) -eq 'my shrines' -and (Test-Path -LiteralPath (Join-Path $bk 'game-data/live/tick.txt')) -and (Test-Path -LiteralPath (Join-Path $bk 'game-data/players.txt')) -and -not (Test-Path -LiteralPath (Join-Path $bk 'game-data/notes/log.txt'))) $o
  Check 'subfolders: files left alone' ([IO.File]::ReadAllText((Join-Path $g 'data/saves/shrines.txt')) -eq 'my shrines' -and [IO.File]::ReadAllText((Join-Path $g 'data/notes/log.txt')) -eq 'my log') $o
  Check 'subfolders: notes in their place' ((Test-Path -LiteralPath (Join-Path $g 'data/notes/CHANGELOG.md')) -and (Test-Path -LiteralPath (Join-Path $g 'data/notes/UPDATE - what to do.txt')) -and -not (Test-Path -LiteralPath (Join-Path $g 'data/CHANGELOG.md')) -and -not (Test-Path -LiteralPath (Join-Path $g 'data/UPDATE - what to do.txt'))) $o
  Check 'subfolders: refresh signal in both places, test mark gone' ((Test-Path -LiteralPath (Join-Path $g 'data/overlay/overlay-stamp.js')) -and (Test-Path -LiteralPath (Join-Path $g 'data/overlay-stamp.js')) -and -not (Test-Path -LiteralPath (Join-Path $g 'data/checks/experimental.txt'))) $o

  # The renamed button: the old one stays as it was, the new one is added next to it.
  $oldBtn = (@('@echo off', 'rem Dungeon Raid: downloads, checks and installs the newest version. Your heroes and settings are kept.',
    'title Dungeon Raid for Mix It Up - Update',
    'if not exist "%~dp0source\updater.ps1" (echo The game files are missing next to this button. & pause & exit /b 1)',
    'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0source\updater.ps1" -Update & if errorlevel 1 (if not errorlevel 2 pause) & exit /b') -join "`r`n") + "`r`n"
  Check 'fresh game gets only the new button' (@(Get-ChildItem -LiteralPath $g -Filter 'Update*.bat').Count -eq 1) ''
  $d = New-Game '3.7.68'; $g = Join-Path $d 'MixItUpDungeon'; $ob = Join-Path $g 'Update Dungeon Raid.bat'; [IO.File]::WriteAllText($ob, $oldBtn); $o = Run-Update $d
  Check 'old button stays, new one is added' ($script:code -eq 0 -and [IO.File]::ReadAllText($ob) -ceq $oldBtn -and (Test-Path -LiteralPath (Join-Path $g 'Update Lurk and Loot.bat'))) $o
  Check 'new name on screen' ($o.Contains('Lurk & Loot') -and -not $o.Contains('for Mix It Up') -and $o.Contains('Updating Lurk & Loot from 3.7.68') -and -not ($o -match '(Updating|Installing) Dungeon Raid')) $o

  # The sharer's own PC, website still behind.
  Publish '9.0.0' 'good' $h "3.7.67 $fake"
  $mine = "LookBuilderUrl=flamodungeon.neocities.org`r`nUpdateCheckUrl=https://flamodungeon.neocities.org/version.txt`r`nNeocitiesApiKey=TESTKEY123`r`n"
  # (in this test copy the "website" is localhost, so the sharer's site is too)
  $mine = $mine.Replace('flamodungeon.neocities.org', "localhost:$port")
  # The version number has to be typed: anything else stops with nothing changed.
  $d = New-Game '3.7.68' $mine; $before = Snapshot $d
  foreach ($ans in @('y', 'Y', '', '9.0.1', 'v9.0.1', '9.0', '9.0.0.0', 'vv9.0.0', '3.7.68')) {
    $o = Run-Update $d $ans
    Check "sharer types '$ans': stops" ($o.Contains("Then don't install it") -and $script:code -eq 2 -and (Same $before (Snapshot $d))) $o
  }
  Check 'sharer sees when it was published, and the fingerprint' ($o -match 'Published:\s+2026-12-2\d \d\d:\d\d' -and $o.Contains($h.Substring(0, 12))) $o
  foreach ($ans in @('9.0.0', 'v9.0.0', ' V9.0.0 ')) {
    $d = New-Game '3.7.68' $mine; $o = Run-Update $d $ans; $eng = [IO.File]::ReadAllText((Join-Path $d 'MixItUpDungeon/source/engine.cs'))
    Check "sharer types '$ans': installs" ($script:code -eq 0 -and $eng.Contains('Version = "9.0.0"')) $o
  }
  Publish '9.0.0' 'good' $h "9.0.0 $fake"; $d = New-Game '3.7.68' $mine; $o = Run-Update $d '9.0.0'
  Check 'sharer, website disagrees' ($o.Contains('STOP: the download')) $o

  # Started by the Update button in the program: only marked lines, no console questions.
  function Marked([string]$o, [string]$mark) { return @($o -split "`r?`n" | Where-Object { $_.StartsWith("@$mark ") } | ForEach-Object { $_.Substring(3) }) }
  Publish '9.0.0' 'good' $h "9.0.0 $h"
  $d = New-Game '3.7.71'; Copy-Item -LiteralPath $program -Destination (Join-Path $d 'MixItUpDungeon/Lurk and Loot.exe'); $o = Run-Update $d -FromProgram
  $steps = @(Marked $o '@' | ForEach-Object { [int]($_ -split ' ')[0] }); $said = @(Marked $o '-')
  Check 'program: installs' ($script:code -eq 0 -and [IO.File]::ReadAllText((Join-Path $d 'MixItUpDungeon/source/engine.cs')).Contains('Version = "9.0.0"')) $o
  Check 'program: progress only goes up and ends at 100' ($steps.Count -ge 10 -and $steps[-1] -eq 100 -and (($steps -join ' ') -eq (($steps | Sort-Object) -join ' '))) ($steps -join ' ')
  Check 'program: the report starts with what to do and names no folder' ($said.Count -gt 1 -and $said[0] -eq 'WHAT TO DO NOW' -and -not ($said -join ' ').Contains($d)) $o
  $o = Run-Update $d -FromProgram; Check 'program: up to date' ($script:code -eq 0 -and @(Marked $o '-')[0] -like '9.0.0 is the newest version*') $o
  foreach ($c in @(@('wrong fingerprint', { Publish '9.0.0' 'good' $h "9.0.0 $fake" }, 'STOP: the download'), @('website down', { Remove-Item (Join-Path $web 'zip-fingerprint.txt') }, "hasn't confirmed it yet"), @('GitHub down', { Remove-Item (Join-Path $web 'latest.json') }, "Couldn't reach GitHub"))) {
    & $c[1]; $d = New-Game '3.7.71'; $before = Snapshot $d; $o = Run-Update $d -FromProgram
    Check "program: $($c[0])" ($script:code -eq 2 -and (@(Marked $o '-') -join ' ').Contains($c[2]) -and (Same $before (Snapshot $d))) $o
  }
  if ($onWin) {   # a program that Windows refuses to run: here it isn't one
    $broken = Join-Path $root 'broken.exe'; [IO.File]::WriteAllText($broken, 'not a program'); $good = $program; $program = $broken
    $b = Make-Release '9.0.0' 'blocked'; $program = $good; Publish '9.0.0' 'blocked' $b "9.0.0 $b"
    $d = New-Game '3.7.71'; $before = Snapshot $d; $o = Run-Update $d -FromProgram
    Check 'program: Windows blocks the new one' ($script:code -eq 2 -and $o.Contains("doesn't let the Lurk and Loot program run") -and (Same $before (Snapshot $d))) $o
  }
  Publish '9.0.0' 'good' $h "3.7.67 $fake"
  $d = New-Game '3.7.71' $mine; $o = Run-Update $d '9.0.0' -FromProgram
  Check 'program: the sharer types the version' ($script:code -eq 0 -and @(Marked $o '?').Count -eq 1 -and (@(Marked $o '-') -join ' ').Contains($h.Substring(0, 12))) $o
  $d = New-Game '3.7.71' $mine; $before = Snapshot $d; $o = Run-Update $d '9.0.1' -FromProgram
  Check 'program: a wrong number stops' ($script:code -eq 2 -and (Same $before (Snapshot $d))) $o

  # A copy of the game outside Documents.
  Publish '9.0.0' 'good' $h "9.0.0 $h"
  $d = New-Game '3.7.68'; $other = Join-Path $root 'elsewhere'; New-Item -ItemType Directory -Path $other | Out-Null
  $o = (& $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $d 'MixItUpDungeon/source/updater.ps1') -Update -DocsOverride $other -NoApps -NoPause 2>&1 | Out-String); $script:code = $LASTEXITCODE
  Check 'copy outside Documents refuses' ($o.Contains('This is a copy of the game')) $o

  if ($onWin) {
    # The real button file, started by cmd, with the desktop shortcut question answered.
    $d = New-Game '3.7.68'; $g = Join-Path $d 'MixItUpDungeon'
    foreach ($ans in @('Y', 'N')) {
      $x = New-Game '3.7.68'; $src = Join-Path $root "first-$ans"; [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $web 'dl/good.zip'), $src)
      $ErrorActionPreference = 'Continue'
      $o = (@('N', $ans, '') | & $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $src 'MixItUpDungeon\source\updater.ps1') -Install (Join-Path $src 'MixItUpDungeon') -DocsOverride $x -NoApps 2>&1 | Out-String); $script:code = $LASTEXITCODE
      $ErrorActionPreference = 'Stop'
      $lnk = Join-Path $x 'Update Lurk and Loot.lnk'; $has = Test-Path -LiteralPath $lnk
      Check "shortcut answer $ans" ($script:code -eq 0 -and $has -eq ($ans -eq 'Y')) $o
      if ($has) { $t = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath; Check 'shortcut points at the button' (Test-Path -LiteralPath $t) $t }
      # The button itself: it lives in this test folder, not in the real Documents, so it must refuse politely.
      $o = ('' | & cmd /c "`"$(Join-Path $x 'MixItUpDungeon\Update Lurk and Loot.bat')`"" 2>&1 | Out-String); $script:code = $LASTEXITCODE
      Check 'button file starts the updater' ($o.Contains('This is a copy of the game')) $o
    }
  }
  # On GitHub's throwaway Windows machine only: click the real buttons, with the game in the real Documents folder.
  $real = ''; if ($onWin -and $env:GITHUB_ACTIONS -eq 'true') { $real = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'MixItUpDungeon' }
  if ($real -and -not (Test-Path -LiteralPath $real)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $real) | Out-Null
    $d = New-Game '3.7.69' -Released; Move-Item -LiteralPath (Join-Path $d 'MixItUpDungeon') -Destination $real
    [IO.File]::WriteAllText((Join-Path $real 'Update Dungeon Raid.bat'), $oldBtn)
    $n1 = Make-Release '9.0.0' 'click1'
    # robocopy skips a file with the same size and time. Two pretend releases made within 2 seconds (the step of times in a zip) would look the same to it.
    $e1 = (Get-Item -LiteralPath (Join-Path $root 'rel-click1/MixItUpDungeon/source/engine.cs')).LastWriteTime
    Start-Sleep -Seconds 4; $n2 = Make-Release '9.1.0' 'click2'
    $e2 = (Get-Item -LiteralPath (Join-Path $root 'rel-click2/MixItUpDungeon/source/engine.cs')).LastWriteTime
    Write-Host "engine.cs times: $($e1.ToString('HH:mm:ss.f')) and $($e2.ToString('HH:mm:ss.f')), 4 seconds of it waited"
    $s1 = Join-Path $root 'rc1'; $s2 = Join-Path $root 'rc2'; New-Item -ItemType Directory $s1, $s2 | Out-Null
    [IO.File]::WriteAllText("$s1\a.txt", 'one'); [IO.File]::WriteAllText("$s2\a.txt", 'two'); (Get-Item "$s2\a.txt").LastWriteTime = (Get-Item "$s1\a.txt").LastWriteTime
    & robocopy $s2 $s1 /E | Out-Null; Write-Host "robocopy over a file of the same size and time gives: $([IO.File]::ReadAllText("$s1\a.txt"))"
    function Click([string]$button, [string[]]$keys) {
      $ErrorActionPreference = 'Continue'; $r = ($keys | & cmd /c "`"$(Join-Path $real $button)`"" 2>&1 | Out-String); $script:code = $LASTEXITCODE; $ErrorActionPreference = 'Stop'; return $r
    }
    Publish '9.0.0' 'click1' $n1 "9.0.0 $n1"; $o = Click 'Update Dungeon Raid.bat' @('N', 'Y', '')
    Check 'click the old button: updates' ($script:code -eq 0 -and (Select-String -LiteralPath (Join-Path $real 'source\engine.cs') -SimpleMatch 'Version = "9.0.0"' -Quiet)) $o
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Update Lurk and Loot.lnk'
    Check 'desktop shortcut has the new name' (Test-Path -LiteralPath $lnk) $o
    Publish '9.1.0' 'click2' $n2 "9.1.0 $n2"; $o = Click 'Update Lurk and Loot.bat' @('Y', '')   # the program is open now, so it asks
    Check 'click the new button: updates' ($script:code -eq 0 -and (Select-String -LiteralPath (Join-Path $real 'source\engine.cs') -SimpleMatch 'Version = "9.1.0"' -Quiet)) $o
    # The Update button in the program, with two copies open (stream and playing alone), the way the program starts the updater: hidden, talking through pipes.
    Start-Sleep -Seconds 4; $n3 = Make-Release '9.2.0' 'click3'; Publish '9.2.0' 'click3' $n3 "9.2.0 $n3"
    Start-Process -FilePath (Join-Path $real 'Lurk and Loot.exe'); Start-Sleep -Seconds 2
    $two = @(Get-Process 'Lurk and Loot' -ErrorAction SilentlyContinue).Count; $padBefore = @(Get-Process notepad -ErrorAction SilentlyContinue).Count
    $info = New-Object Diagnostics.ProcessStartInfo (Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'), ('-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $real 'source\updater.ps1') + '" -Update -FromProgram -NoPause')
    $info.UseShellExecute = $false; $info.CreateNoWindow = $true; $info.WorkingDirectory = $real
    $info.RedirectStandardInput = $true; $info.RedirectStandardOutput = $true; $info.RedirectStandardError = $true
    $p = [Diagnostics.Process]::Start($info); $errors = $p.StandardError.ReadToEndAsync(); $lines = $p.StandardOutput.ReadToEndAsync()
    $ended = $p.WaitForExit(120000); $read = $lines.Wait(5000); $o = ''; if ($read) { $o = $lines.Result + $errors.Result }; $script:code = $p.ExitCode; Start-Sleep -Seconds 2
    Check 'program button: updates while two copies are open' ($two -eq 2 -and $ended -and $script:code -eq 0 -and (Select-String -LiteralPath (Join-Path $real 'source\engine.cs') -SimpleMatch 'Version = "9.2.0"' -Quiet)) "$two open. $o"
    Check 'program button: its output ends, although the program was opened again' $read ''
    Check 'program button: one copy is open again, no Notepad' (@(Get-Process 'Lurk and Loot' -ErrorAction SilentlyContinue).Count -eq 1 -and @(Get-Process notepad -ErrorAction SilentlyContinue).Count -eq $padBefore) $o
    $o = Click 'Update Dungeon Raid.bat' @(''); Check 'old button again: up to date' ($o.Contains("You're up to date")) $o
    Check 'settings survive both clicks' ([IO.File]::ReadAllText((Join-Path $real 'config.txt')).Contains('PotionPrice=61')) ''
    Check 'the program was closed for the update and is open again' (@(Get-Process 'Lurk and Loot' -ErrorAction SilentlyContinue).Count -eq 1) $o
    Get-Process notepad, 'Lurk and Loot' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue   # opened by the update notes on this throwaway machine
  }
  Check 'no temporary files left' ((Temp-Left) -eq 0) ''
} finally { Stop-Job $job; Remove-Job $job -Force; Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "$($script:n - $script:bad) of $script:n checks passed on PowerShell $($PSVersionTable.PSVersion)"
if ($script:bad) { exit 1 }
