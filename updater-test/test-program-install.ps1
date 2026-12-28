# Tests installing the Lurk and Loot program and moving a v3.7.69 game out of Mix It Up. Real Windows only (GitHub's throwaway
# machine): it starts and closes pretend programs and opens Notepad and a browser.
#   powershell -NoProfile -ExecutionPolicy Bypass -File test-program-install.ps1 -Zip <released v3.7.69 zip> -Updater <new updater.ps1>
param([string]$Zip, [string]$Updater)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'pretend-program.ps1')
$shell = (Get-Process -Id $PID).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('program test ' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
Add-Type -AssemblyName System.IO.Compression.FileSystem
$script:bad = 0; $script:n = 0
function Check([string]$name, [bool]$ok, [string]$out) {
  $script:n++
  if ($ok) { Write-Host "ok   $name" } else { $script:bad++; Write-Host "FAIL $name (exit $script:code)"; Write-Host $out }
}
# The released v3.7.69 download, and one made from it with the program and the new updater in it.
$old = Join-Path $root 'old'; [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $old); $old = Join-Path $old 'MixItUpDungeon'
$new = Join-Path $root 'new'; [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $new); $new = Join-Path $new 'MixItUpDungeon'
$program = Join-Path $root 'program.exe'; New-Program $program 'New'
Convert-Download $new $program
Copy-Item -LiteralPath $Updater -Destination (Join-Path $new 'source\updater.ps1') -Force
$e = Join-Path $new 'source\engine.cs'; [IO.File]::WriteAllText($e, ([IO.File]::ReadAllText($e) -replace 'string Version = "[0-9.]+"', 'string Version = "3.7.70"'))
# The same download on a PC where Windows refuses the program: the file is no program at all, so starting it fails.
$blocked = Join-Path $root 'blocked'; Copy-Item -LiteralPath $new -Destination $blocked -Recurse
[IO.File]::WriteAllText((Join-Path $blocked 'Lurk and Loot.exe'), 'not a program')

function New-Docs { $d = Join-Path $root ('docs ' + [Guid]::NewGuid().ToString('N').Substring(0, 6)); New-Item -ItemType Directory -Force -Path $d | Out-Null; return $d }
function Install([string]$from, [string]$docs, [string[]]$answers, [switch]$Apps) {
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $from 'source\updater.ps1'), '-Install', $from, '-DocsOverride', $docs, '-NoPause')
  if (-not $Apps) { $a += '-NoApps' }
  $ErrorActionPreference = 'Continue'
  $out = ($answers | & $shell @a 2>&1 | Out-String); $script:code = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  return $out
}
# A v3.7.69 game with a hero, a setting and an own script, installed by v3.7.69's own installer.
function New-OldGame {
  $d = New-Docs; Install $old $d @('') | Out-Null; $g = Join-Path $d 'MixItUpDungeon'
  [IO.File]::WriteAllText((Join-Path $g 'data\players.txt'), "hero`tTester`t42`r`n")
  [IO.File]::WriteAllText((Join-Path $g 'config.txt'), "PotionPrice=61`r`nChannelName=tester`r`n")
  [IO.File]::WriteAllText((Join-Path $g 'scripts\my own script.cs'), '// mine')
  return $d
}
function Snapshot([string]$docs) { return (Get-ChildItem -LiteralPath $docs -Recurse -File | ForEach-Object { $_.FullName + ' ' + (Hash $_.FullName) }) -join "`n" }
function Hash([string]$f) { return (Get-FileHash -LiteralPath $f).Hash }
function Running([string]$exe) { return @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($exe)) -ErrorAction SilentlyContinue | Where-Object { $_.Path -ieq $exe }) }

try {
  # First install.
  $d = New-Docs; $g = Join-Path $d 'MixItUpDungeon'; $o = Install $new $d @('N'); $lnk = Join-Path $d 'Lurk and Loot.lnk'
  Check 'first install' ($script:code -eq 0 -and $o.Contains('Click Sign in') -and -not $o.Contains('Mix It Up') -and (Hash (Join-Path $g 'Lurk and Loot.exe')) -eq (Hash $program)) $o
  $target = ''; if (Test-Path -LiteralPath $lnk) { $target = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath }
  Check 'desktop shortcut works' ($target -and (Test-Path -LiteralPath $target) -and $target.EndsWith('Lurk and Loot.exe')) $target

  # Windows blocks the program.
  $d = New-Docs; $o = Install $blocked $d @('N')
  Check 'blocked, first install: nothing installed' ($script:code -eq 2 -and $o.Contains("doesn't let the Lurk and Loot program run") -and -not (Test-Path -LiteralPath (Join-Path $d 'MixItUpDungeon'))) $o
  $d = New-OldGame; $before = Snapshot $d; $o = Install $blocked $d @('N')
  Check 'blocked, v3.7.69 game: nothing changed' ($script:code -eq 2 -and $o.Contains('stays on 3.7.69') -and (Snapshot $d) -ceq $before) $o

  # Moving a v3.7.69 game out of Mix It Up.
  $g = Join-Path $d 'MixItUpDungeon'; $o = Install $new $d @('N')
  Check 'move: installed, with the steps for it' ($script:code -eq 0 -and $o.Contains('from 3.7.69 to 3.7.70') -and $o.Contains('In Mix It Up, delete the old game commands') -and -not ($o -match 'Import')) $o
  Check 'move: the program is there' ((Hash (Join-Path $g 'Lurk and Loot.exe')) -eq (Hash $program) -and (Test-Path -LiteralPath (Join-Path $d 'Lurk and Loot.lnk'))) $o
  Check 'move: heroes and settings are the same' ([IO.File]::ReadAllText((Join-Path $g 'data\players.txt')) -ceq "hero`tTester`t42`r`n" -and [IO.File]::ReadAllText((Join-Path $g 'config.txt')).Contains('PotionPrice=61')) ''
  $left = @(Get-ChildItem -LiteralPath $g -Recurse -File | Where-Object { $_.FullName -notmatch 'old-scripts' -and ($_.Extension -eq '.miucommand' -or $_.DirectoryName.EndsWith('\scripts')) } | ForEach-Object { $_.Name })
  Check 'move: old files are gone, an own script stays' (($left -join ',') -eq 'my own script.cs') ($left -join ',')
  $kept = @(Get-ChildItem -LiteralPath (Join-Path $g 'old-scripts') -Recurse -File -Filter '*.miucommand')
  Check 'move: old files are in the backup' ($kept.Count -eq @(Get-ChildItem -LiteralPath (Join-Path $old 'mixitup-commands') -File).Count) "$($kept.Count)"
  $o = Install $new $d @('')
  Check 'next update: no more steps for Mix It Up' ($script:code -eq 0 -and -not $o.Contains('In Mix It Up, delete') -and -not $o.Contains('Start Lurk and Loot by itself')) $o

  # Mix It Up is open while the game moves.
  $d = New-OldGame; $g = Join-Path $d 'MixItUpDungeon'; $miu = Join-Path $root 'MixItUp.exe'; New-Program $miu 'Miu' -Window
  $p = Start-Process -FilePath $miu -PassThru; Start-Sleep -Seconds 3
  $o = Install $new $d @('Y', 'N') -Apps; Start-Sleep -Seconds 3
  $again = Running $miu; $exe = Join-Path $g 'Lurk and Loot.exe'
  Check 'move, Mix It Up open: closed and opened again' ($script:code -eq 0 -and $p.HasExited -and $again.Count -eq 1) $o
  Check 'move: the program opens at the end' ((Running $exe).Count -eq 1) $o
  $again | Stop-Process -Force

  # The program is open during an update.
  $p = (Running $exe)[0]; $newer = Join-Path $root 'newer'; Copy-Item -LiteralPath $new -Destination $newer -Recurse
  Remove-Item -LiteralPath (Join-Path $newer 'Lurk and Loot.exe'); New-Program (Join-Path $newer 'Lurk and Loot.exe') 'Newer'
  $oldHash = Hash $exe; $backups = @(Get-ChildItem -LiteralPath (Join-Path $g 'old-scripts')).Count
  $o = Install $newer $d @('N') -Apps
  Check 'open program, answer N: nothing changed' ($script:code -eq 2 -and -not $p.HasExited -and (Hash $exe) -eq $oldHash -and @(Get-ChildItem -LiteralPath (Join-Path $g 'old-scripts')).Count -eq $backups) $o
  $o = Install $newer $d @('Y') -Apps; Start-Sleep -Seconds 2
  Check 'open program, answer Y: closed, replaced, opened again' ($script:code -eq 0 -and $p.HasExited -and (Hash $exe) -ne $oldHash -and (Running $exe).Count -eq 1) $o
  $kept = @(Get-ChildItem -LiteralPath (Join-Path $g 'old-scripts') -Recurse -File -Filter 'Lurk and Loot.exe')
  Check 'old program is in the backup' ($kept.Count -eq 1 -and (Hash $kept[0].FullName) -eq $oldHash) ''
} finally {
  Get-Process 'Lurk and Loot', MixItUp, notepad -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'notepad' -or $_.Path.StartsWith($root) } | Stop-Process -Force -ErrorAction SilentlyContinue
}
Write-Host "$($script:n - $script:bad) of $($script:n) passed"
if ($script:bad) { exit 1 }
