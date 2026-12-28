# Tests the installer's choice between the Lurk and Loot program and Mix It Up. Real Windows only (GitHub's throwaway machine):
# it starts and closes a pretend program and opens Notepad and a browser.
#   powershell -NoProfile -ExecutionPolicy Bypass -File test-program-install.ps1 -Zip <released zip> -Updater <new updater.ps1>
param([string]$Zip, [string]$Updater)
$ErrorActionPreference = 'Stop'
$shell = (Get-Process -Id $PID).Path
$root = Join-Path ([IO.Path]::GetTempPath()) ('program test ' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
Add-Type -AssemblyName System.IO.Compression.FileSystem
$script:bad = 0; $script:n = 0
function Check([string]$name, [bool]$ok, [string]$out) {
  $script:n++
  if ($ok) { Write-Host "ok   $name" } else { $script:bad++; Write-Host "FAIL $name (exit $script:code)"; Write-Host $out }
}
# A pretend program: like the real one, it closes when the updater asks. $mark makes the old and the new one differ.
function New-Program([string]$exe, [string]$mark) {
  $code = @"
using System.Threading;
static class P { const string Mark = "$mark"; static void Main() { using (var e = new EventWaitHandle(false, EventResetMode.AutoReset, "LurkAndLootClose")) e.WaitOne(120000); System.GC.KeepAlive(Mark); } }
"@ -replace 'class P', "class P$mark"
  Add-Type -TypeDefinition $code -OutputAssembly $exe -OutputType WindowsApplication
}
# An extracted download with the new updater and a program in it.
$new = Join-Path $root 'new'; [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $new)
$src = Join-Path $new 'MixItUpDungeon'
Copy-Item -LiteralPath $Updater -Destination (Join-Path $src 'source\updater.ps1') -Force
New-Program (Join-Path $src 'Lurk and Loot.exe') 'New'
function New-Docs { $d = Join-Path $root ('docs ' + [Guid]::NewGuid().ToString('N').Substring(0, 6)); New-Item -ItemType Directory -Force -Path $d | Out-Null; return $d }
function Install([string]$docs, [string[]]$answers, [switch]$Apps) {
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $src 'source\updater.ps1'), '-Install', $src, '-DocsOverride', $docs, '-NoPause')
  if (-not $Apps) { $a += '-NoApps' }
  $ErrorActionPreference = 'Continue'
  $out = ($answers | & $shell @a 2>&1 | Out-String); $script:code = $LASTEXITCODE
  $ErrorActionPreference = 'Stop'
  return $out
}
function Runner([string]$docs) { $f = Join-Path $docs 'MixItUpDungeon\data\checks\runner.txt'; if (Test-Path -LiteralPath $f) { return [IO.File]::ReadAllText($f) } else { return '(none)' } }
function Hash([string]$f) { return (Get-FileHash -LiteralPath $f).Hash }

try {
  # First install.
  $d = New-Docs; $o = Install $d @('Y', 'N'); $lnk = Join-Path $d 'Lurk and Loot.lnk'
  Check 'first install, program: remembered' ($script:code -eq 0 -and (Runner $d) -eq 'program' -and $o.Contains('Click Sign in') -and -not $o.Contains('Developer API')) $o
  $target = ''; if (Test-Path -LiteralPath $lnk) { $target = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath }
  Check 'first install, program: desktop shortcut works' ($target -and (Test-Path -LiteralPath $target) -and $target.EndsWith('Lurk and Loot.exe')) $target
  $m = New-Docs; $o = Install $m @('N')
  Check 'first install, Mix It Up: as before' ($script:code -eq 0 -and (Runner $m) -eq 'mixitup' -and $o.Contains('Developer API') -and -not (Test-Path -LiteralPath (Join-Path $m 'Lurk and Loot.lnk'))) $o

  # Updates.
  $steps = Join-Path $src 'source\update-steps.txt'; [IO.File]::AppendAllText($steps, "`r`n9.0.0|mix|Import something again.`r`n")
  $e = Join-Path $src 'source\engine.cs'; [IO.File]::WriteAllText($e, ([IO.File]::ReadAllText($e) -replace 'string Version = "[0-9.]+"', 'string Version = "9.0.0"'))
  $o = Install $d @(''); Check 'update, program: Mix It Up steps are marked' ($script:code -eq 0 -and $o.Contains('Only if you also use Mix It Up: Import something again.')) $o
  $o = Install $m @(''); Check 'update, Mix It Up: steps as before' ($script:code -eq 0 -and $o.Contains('1. Import something again.') -and -not $o.Contains('Only if you also')) $o

  # The program is open during an update.
  $d = New-Docs; Install $d @('N') | Out-Null
  $exe = Join-Path $d 'MixItUpDungeon\Lurk and Loot.exe'; Remove-Item -LiteralPath $exe; New-Program $exe 'Old'
  $oldHash = Hash $exe; $p = Start-Process -FilePath $exe -PassThru; Start-Sleep -Seconds 2
  $o = Install $d @('N') -Apps
  Check 'open program, answer N: nothing changed' ($script:code -eq 2 -and -not $p.HasExited -and (Hash $exe) -eq $oldHash -and -not (Test-Path -LiteralPath (Join-Path $d 'MixItUpDungeon\old-scripts'))) $o
  $o = Install $d @('Y') -Apps; Start-Sleep -Seconds 2
  $now = @(Get-Process -Name 'Lurk and Loot' -ErrorAction SilentlyContinue | Where-Object { $_.Path -ieq $exe })
  Check 'open program, answer Y: closed, replaced, opened again' ($script:code -eq 0 -and $p.HasExited -and (Hash $exe) -ne $oldHash -and $now.Count -eq 1) $o
  $kept = @(Get-ChildItem -LiteralPath (Join-Path $d 'MixItUpDungeon\old-scripts') -Recurse -File -Filter 'Lurk and Loot.exe')
  Check 'old program is in the backup' ($kept.Count -eq 1 -and (Hash $kept[0].FullName) -eq $oldHash) ''
  Check 'using the program is remembered' ((Runner $d) -eq 'program') (Runner $d)
} finally {
  Get-Process 'Lurk and Loot', notepad -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'notepad' -or $_.Path.StartsWith($root) } | Stop-Process -Force -ErrorAction SilentlyContinue
}
Write-Host "$($script:n - $script:bad) of $($script:n) passed"
if ($script:bad) { exit 1 }
