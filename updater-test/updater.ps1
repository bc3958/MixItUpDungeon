# Lurk and Loot installer and updater (v3.7.70). "Installer and Updater.bat" runs:  updater.ps1 -Install <the extracted MixItUpDungeon folder>
# One window does everything: checks the files, closes and reopens Mix It Up (asks first), backs up the old game files,
# copies the new ones, adds new settings to config.txt, uploads the new website page to YOUR OWN Neocities site
# (only when your config.txt has your key; the key is never shown or copied anywhere), says which Mix It Up commands
# need importing again, packs old backups (keeps the newest 10), and tells the overlay to refresh itself.
# The loading bar is only for show: it moves at a random pace so people notice the window. The real work runs at its
# normal speed in between, and the bar only reaches 100% when everything is really done.
# It never touches config.txt values, players.txt, log.txt or SETUP-LOG.md, and never deletes anything that isn't backed up.
# Keep this file plain ASCII: Windows PowerShell 5.1 reads it as ANSI.
#
# "Update Lurk and Loot.bat" (the installer writes it into the game folder) runs:  updater.ps1 -Update
# It downloads the newest released zip, checks its fingerprint in two places, and then runs that zip's own -Install.
#
# Older helper modes are kept:  -VersionOf <engine.cs>   -FixPaths <game folder>   -Dest/-Bak/-Old (update notes only)
# Test switches: -DocsOverride <folder> (pretend Documents), -NoApps (skip Mix It Up and the network), -NoPause.
param([string]$Install, [string]$Dest, [string]$Bak, [string]$Old, [string]$VersionOf, [string]$FixPaths,
      [switch]$Update, [string]$DocsOverride, [switch]$NoApps, [switch]$NoPause)
$ErrorActionPreference = 'Stop'
# v3.7.64: no blue PowerShell progress box. Packing old backups and the web checks used to flash one over the window,
# which looked alarming. The plain loading bar below is the only progress display.
$ProgressPreference = 'SilentlyContinue'
$Placeholder = 'C:\\Users\\YOURNAME\\Documents\\MixItUpDungeon'
$KeepBackups = 10
# Where "Update Lurk and Loot" gets new versions, and the website that must show the same fingerprint. Both are fixed
# here on purpose (not read from config.txt or from each other), so one changed place can't send anyone to a fake file.
$ReleaseRepo = 'bc3958/MixItUpDungeon'
$ReleaseApi  = "https://api.github.com/repos/$ReleaseRepo/releases/latest"
$ReleaseFile = "https://github.com/$ReleaseRepo/releases/download/"
$ReleasePage = "https://github.com/$ReleaseRepo/releases/latest"
$SharerSite  = 'https://flamodungeon.neocities.org/'
# Before 3.7.70 the button was "Update Dungeon Raid.bat". An existing one is left alone: it may be the one running now,
# desktop shortcuts point to it, and it still works because it only runs this file with -Update.
$UpdateBat   = 'Update Lurk and Loot.bat'

function Ver([string]$v) { try { return [version]($v.Trim()) } catch { return [version]'0.0' } }
function EngineVersion([string]$file) {
  if (-not (Test-Path -LiteralPath $file)) { return '0.0' }
  $vm = Select-String -LiteralPath $file -Pattern 'Version = "([0-9.]+)"' | Select-Object -First 1
  if ($vm) { return $vm.Matches[0].Groups[1].Value } else { return '0.0' }
}
# The command imports ship with a placeholder folder; this PC's real game folder goes in instead.
function WithRealPath([string]$text, [string]$game) { return $text.Replace($Placeholder, ($game.TrimEnd('\')).Replace('\', '\\')) }
function Fix-Paths([string]$game) {
  Get-ChildItem -LiteralPath (Join-Path $game 'mixitup-commands') -Filter '*.miucommand' -ErrorAction SilentlyContinue | ForEach-Object {
    $t = [IO.File]::ReadAllText($_.FullName)
    if ($t.Contains($Placeholder)) { [IO.File]::WriteAllText($_.FullName, (WithRealPath $t $game), (New-Object System.Text.UTF8Encoding($false))) }
  }
}
# A command import without the parts that change on every build: random action ids and the patch number of the
# version (the game only asks for a re-import when MAJOR.MINOR changes). What's left differs only on real changes.
function NormCmd([string]$t) {
  $t = $t -replace '"ID":\s*"[0-9a-fA-F-]{36}"', '"ID":""'
  return ($t -replace '(\d+\.\d+)\.\d+', '$1')
}
# Reads one setting from config.txt ('' when missing). Used for the website key and the update check address.
function CfgValue([string]$cfg, [string]$key) {
  if (-not (Test-Path -LiteralPath $cfg)) { return '' }
  foreach ($l in [IO.File]::ReadAllLines($cfg)) {
    $t = $l.Trim(); if ($t.StartsWith('#')) { continue }
    $i = $t.IndexOf('='); if ($i -gt 0 -and $t.Substring(0, $i).Trim() -ieq $key) { return $t.Substring($i + 1).Trim() }
  }
  return ''
}

# The host of a website setting: "name", "name.neocities.org" or a full address all give "name.neocities.org".
function SiteHost([string]$v) {
  $u = "$v".Trim().ToLower(); if (-not $u) { return '' }
  $i = $u.IndexOf('://'); if ($i -ge 0) { $u = $u.Substring($i + 3) }
  $i = $u.IndexOf('/'); if ($i -ge 0) { $u = $u.Substring(0, $i) }
  if ($u -and -not $u.Contains('.')) { $u = $u + '.neocities.org' }
  return $u
}
# True for the person who SHARES the game: their own website is the one UpdateCheckUrl points to.
# Only their website shows the zip's fingerprint; everyone else's points to that site.
function IsSharer([string]$cfg) {
  $mine = SiteHost (CfgValue $cfg 'LookBuilderUrl'); if (-not $mine) { $mine = SiteHost (CfgValue $cfg 'NeocitiesSite') }
  $upd = CfgValue $cfg 'UpdateCheckUrl'
  return ($mine -and $upd.StartsWith('https://') -and ($mine -eq (SiteHost $upd)))
}

# Reads a small text from the web ('' when it can't be reached).
function Web-Text([string]$url) {
  try {
    $c = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 15 -Headers @{ 'Cache-Control' = 'no-cache' } -UserAgent 'dungeon-updater' $url).Content
    if ($c -is [byte[]]) { $c = [Text.Encoding]::UTF8.GetString($c) }
    return "$c".Trim()
  } catch { return '' }
}
# Writes the Update button into the game folder. An unchanged file is left alone, because it may be the one running now.
function Write-UpdateButton([string]$game) {
  $lines = @('@echo off', 'rem Lurk and Loot: downloads, checks and installs the newest version. Your heroes and settings are kept.',
    'title Lurk and Loot for Mix It Up - Update',
    'if not exist "%~dp0source\updater.ps1" (echo The game files are missing next to this button. & pause & exit /b 1)',
    'powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0source\updater.ps1" -Update & if errorlevel 1 (if not errorlevel 2 pause) & exit /b')
  $want = ($lines -join "`r`n") + "`r`n"
  $p = Join-Path $game $UpdateBat
  if ((Test-Path -LiteralPath $p) -and ([IO.File]::ReadAllText($p) -ceq $want)) { return }
  [IO.File]::WriteAllText($p, $want, [Text.Encoding]::ASCII)
}
# ---- The Lurk and Loot program (plays without Mix It Up) ----
$ProgramName = 'Lurk and Loot'   # the .exe in the game folder and the name of its process
function New-Shortcut([string]$folder, [string]$name, [string]$target, [string]$about) {
  if ($DocsOverride) { $folder = $DocsOverride }   # a test run never touches the real desktop
  $s = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $folder ($name + '.lnk')))
  $s.TargetPath = $target
  $s.WorkingDirectory = Split-Path $target
  $s.Description = $about
  $s.Save()
}
# What the streamer picked at the first install: 'program' or 'mixitup' ('' = installed before there was a choice).
function Get-Runner([string]$game) {
  $f = Join-Path $game 'data\checks\runner.txt'
  if (Test-Path -LiteralPath $f) { return ([IO.File]::ReadAllText($f)).Trim() } else { return '' }
}
function Save-Runner([string]$game, [string]$runner) {
  $f = Join-Path $game 'data\checks\runner.txt'
  New-Item -ItemType Directory -Force -Path (Split-Path $f) | Out-Null
  [IO.File]::WriteAllText($f, $runner)
}
# The running program of this game folder. A copy started from another folder is left alone.
function Get-Program([string]$exe) {
  return @(Get-Process -Name $ProgramName -ErrorAction SilentlyContinue | Where-Object { $_.Path -ieq $exe })
}
# Asks the program to close (it saves nothing late: heroes are saved after every step). True when it is closed.
function Close-Program($running) {
  try { $signal = [Threading.EventWaitHandle]::OpenExisting('LurkAndLootClose'); $signal.Set() | Out-Null; $signal.Dispose() } catch { }
  foreach ($p in $running) { try { if (-not $p.WaitForExit(20000)) { return $false } } catch { } }
  return $true
}
# After the first install: a desktop shortcut, and starting with Windows only when the streamer wants that.
function Set-UpProgram([string]$exe) {
  $about = 'Runs the Lurk and Loot game from your Twitch chat'
  try { New-Shortcut ([Environment]::GetFolderPath('Desktop')) $ProgramName $exe $about; Write-Host '  Lurk and Loot is on your desktop now.' -ForegroundColor Green }
  catch { Write-Host "  The desktop shortcut couldn't be made. You'll find Lurk and Loot in the game folder instead." -ForegroundColor Yellow }
  if (Ask-YesNo 'Start Lurk and Loot by itself when Windows starts?') {
    try { New-Shortcut ([Environment]::GetFolderPath('Startup')) $ProgramName $exe $about } catch { Write-Host "  That didn't work. Just open it from your desktop before you stream." -ForegroundColor Yellow }
  }
}

# Offers a desktop shortcut to the Update button, once. The answer is remembered in the data folder.
function Offer-Shortcut([string]$game) {
  $asked = Join-Path $game 'data\checks\desktop-shortcut.txt'
  if ((Test-Path -LiteralPath $asked) -or (Test-Path -LiteralPath (Join-Path $game 'data\desktop-shortcut.txt'))) { return }
  $yes = Ask-YesNo 'Put a shortcut to "Update Lurk and Loot" on your desktop?'
  $answer = 'no'
  if ($yes) {
    try {
      $desk = [Environment]::GetFolderPath('Desktop')
      New-Shortcut $desk 'Update Lurk and Loot' (Join-Path $game $UpdateBat) 'Downloads and installs the newest Lurk and Loot version'
      $answer = 'yes'
      Write-Host '  Done: the shortcut is on your desktop.' -ForegroundColor Green
    } catch { Write-Host "  The shortcut couldn't be made. You'll find the button in the game folder instead." -ForegroundColor Yellow }
  }
  try { New-Item -ItemType Directory -Force -Path (Split-Path $asked) | Out-Null; [IO.File]::WriteAllText($asked, $answer) } catch { }
}

# ---------------------------------------------------------------- old helper modes
if ($FixPaths) { Fix-Paths $FixPaths; exit 0 }
if ($VersionOf) { Write-Output (EngineVersion $VersionOf); exit 0 }

# ---------------------------------------------------------------- the loading bar (for show only)
$script:pct = 0; $script:label = ''; $script:barOn = $false
function Show-Bar {
  $w = 30; $f = [int][math]::Floor($script:pct * $w / 100)
  $line = '  [' + ('#' * $f) + ('-' * ($w - $f)) + '] ' + ('{0,3}' -f $script:pct) + '%   ' + $script:label
  if ($line.Length -gt 78) { $line = $line.Substring(0, 78) }
  [Console]::Write("`r" + $line.PadRight(78))
}
# Moves the bar up to $to in small random jumps with random pauses. Never goes backwards.
function Bar([int]$to, [string]$label) {
  if ($label) { $script:label = $label }
  $script:barOn = $true
  while ($script:pct -lt $to) {
    $script:pct = [math]::Min($to, $script:pct + (Get-Random -Minimum 1 -Maximum 5))
    Show-Bar
    $ms = Get-Random -Minimum 40 -Maximum 260
    if ((Get-Random -Minimum 0 -Maximum 12) -eq 0) { $ms = Get-Random -Minimum 400 -Maximum 900 }
    Start-Sleep -Milliseconds $ms
  }
  Show-Bar
}
function Stop-WithMessage([string[]]$lines) {
  if ($script:barOn) { Write-Host '' }
  Write-Host ''
  foreach ($l in $lines) { Write-Host "  $l" -ForegroundColor Yellow }
  Write-Host ''
  if (-not $NoPause) { Read-Host '  Press Enter to close this window' | Out-Null }
  exit 2   # 2 = handled (the window already paused); 1 = crashed (the .bat explains and pauses)
}
function Ask-YesNo([string]$q) {
  Write-Host "  $q (Y/N) " -NoNewline
  while ($true) {
    if ([Console]::IsInputRedirected) { $k = "$([Console]::In.ReadLine())".Trim(); if (-not $k) { $k = 'N' } }   # no keyboard (a test run)
    else { try { $k = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown').Character } catch { $k = (Read-Host).Trim() } }
    $k = "$k".ToUpper()
    if ($k.StartsWith('Y')) { Write-Host 'Y'; return $true }
    if ($k.StartsWith('N')) { Write-Host 'N'; return $false }
  }
}

# Copies a folder (or some files of it) like robocopy; on non-Windows test machines it uses Copy-Item.
function Copy-Tree([string]$from, [string]$to, [string[]]$files, [string[]]$skip) {
  if (-not (Test-Path -LiteralPath $from)) { return }
  if (Get-Command robocopy -ErrorAction SilentlyContinue) {
    $a = @($from, $to); if ($files) { $a += $files } else { $a += '/E' }
    if ($skip) { $a += '/XF'; $a += $skip }
    $a += @('/NJH', '/NJS', '/NFL', '/NDL', '/NP', '/R:2', '/W:1')
    & robocopy @a | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "copy failed: $from" }
    return
  }
  New-Item -ItemType Directory -Force -Path $to | Out-Null
  if ($files) { foreach ($f in $files) { $p = Join-Path $from $f; if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination (Join-Path $to $f) -Force } }; return }
  $base = (Get-Item -LiteralPath $from).FullName.TrimEnd('\', '/')
  Get-ChildItem -LiteralPath $from -Recurse -File | ForEach-Object {
    if ($skip -and ($skip -contains $_.Name)) { return }
    $dst = Join-Path $to $_.FullName.Substring($base.Length + 1)
    New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
  }
}

# Uploads files to the streamer's OWN Neocities site with the key from their config.txt. Returns '' or the problem.
function Upload-Site([string]$key, [string[]]$paths) {
  try {
    Add-Type -AssemblyName System.Net.Http
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $c = New-Object System.Net.Http.HttpClient
    $c.Timeout = [TimeSpan]::FromSeconds(30)
    $c.DefaultRequestHeaders.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer', $key)
    $mp = New-Object System.Net.Http.MultipartFormDataContent
    foreach ($p in $paths) {
      $name = [IO.Path]::GetFileName($p)
      $bc = New-Object System.Net.Http.ByteArrayContent(, [IO.File]::ReadAllBytes($p))
      $cd = New-Object System.Net.Http.Headers.ContentDispositionHeaderValue('form-data')
      $cd.Name = '"' + $name + '"'; $cd.FileName = '"' + $name + '"'   # quoted, like a browser sends it
      $bc.Headers.ContentDisposition = $cd
      $mp.Add($bc)
    }
    $r = $c.PostAsync('https://neocities.org/api/upload', $mp).Result
    if ($r.IsSuccessStatusCode) { return '' }
    $code = [int]$r.StatusCode
    if ($code -eq 401 -or $code -eq 403) { return 'Neocities says the key in config.txt is wrong or old' }
    return "Neocities answered $code"
  } catch { return 'no connection to Neocities' }
}

# Packs backups in old-scripts beyond the newest $KeepBackups into one zip each (nothing is lost).
function Tidy-Backups([string]$game) {
  $root = Join-Path $game 'old-scripts'
  if (-not (Test-Path -LiteralPath $root)) { return 0 }
  # v3.7.67: no backup keeps the Neocities key. Every config copy in old-scripts gets its key line emptied before packing.
  Get-ChildItem -LiteralPath $root -Recurse -File -Filter 'config*.txt' -ErrorAction SilentlyContinue | ForEach-Object {
    try {
      $lines = @(Get-Content -LiteralPath $_.FullName -Encoding UTF8)
      if (@($lines | Where-Object { $_ -match '^\s*NeocitiesApiKey\s*=\s*\S' }).Count -gt 0) {
        $clean = @($lines | ForEach-Object { if ($_ -match '^\s*NeocitiesApiKey\s*=') { 'NeocitiesApiKey=' } else { $_ } })
        [IO.File]::WriteAllLines($_.FullName, [string[]]$clean)
      }
    } catch { }
  }
  $dirs = @(Get-ChildItem -LiteralPath $root -Directory | Sort-Object CreationTime -Descending)
  $packed = 0
  for ($i = $KeepBackups; $i -lt $dirs.Count; $i++) {
    $d = $dirs[$i]; $zip = $d.FullName + '.zip'
    if (Test-Path -LiteralPath $zip) { continue }
    try {
      Compress-Archive -Path (Join-Path $d.FullName '*') -DestinationPath $zip -ErrorAction Stop
      if ((Test-Path -LiteralPath $zip) -and ((Get-Item -LiteralPath $zip).Length -gt 0)) { Remove-Item -LiteralPath $d.FullName -Recurse -Force; $packed++ }
    } catch { if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue } }
  }
  return $packed
}

# ---------------------------------------------------------------- update notes (also the old -Dest/-Bak/-Old mode)
# Adds new settings to config.txt and writes "UPDATE - what to do.txt". $extra = more WHAT TO DO NOW steps, $after = notes.
function Write-UpdateNotes([string]$Dest, [string]$Bak, [string]$Old, [string[]]$extra, [string[]]$after) {
  $newVer = EngineVersion (Join-Path $Dest 'source\engine.cs')
  $old = Ver $Old; $new = Ver $newVer
  $out = New-Object System.Collections.Generic.List[string]
  $out.Add("Lurk & Loot updated from $Old to $newVer.")
  $out.Add("Your settings (config.txt), heroes (players.txt) and logs were kept. From 3.7.65 the game keeps its own files")
  $out.Add("(heroes, logs, these notes) in the data folder. The old game files and a copy of your heroes are backed up in:")
  $out.Add("  $Bak")
  $out.Add("")
  # 1. New settings: every setting the template has and config.txt doesn't, with its note, at the end.
  $cfg = Join-Path $Dest 'config.txt'
  $tpl = Join-Path $Dest 'source\config-template.txt'
  $added = New-Object System.Collections.Generic.List[string]
  if ((Test-Path -LiteralPath $cfg) -and (Test-Path -LiteralPath $tpl)) {
    $have = @{}
    foreach ($l in [IO.File]::ReadAllLines($cfg)) { $t = $l.Trim().TrimStart('#').Trim(); $i = $t.IndexOf('='); if ($i -gt 0) { $have[$t.Substring(0, $i).Trim().ToLower()] = 1 } }
    $notes = New-Object System.Collections.Generic.List[string]
    $block = New-Object System.Collections.Generic.List[string]
    foreach ($l in [IO.File]::ReadAllLines($tpl)) {
      if ($l.StartsWith('#')) { $notes.Add($l); continue }
      $i = $l.IndexOf('=')
      if ($i -gt 0) {
        $k = $l.Substring(0, $i).Trim()
        if (-not $have.ContainsKey($k.ToLower()) -and $k -ne 'NeocitiesApiKey') { foreach ($n in $notes) { $block.Add($n) }; $block.Add($l); $added.Add($k) }
      }
      $notes.Clear()
    }
    if ($block.Count -gt 0) {
      $text = "`r`n# ---- Added by the $newVer update (the game already used these values; change them here if you like) ----`r`n" + ($block -join "`r`n") + "`r`n"
      [IO.File]::AppendAllText($cfg, $text)
    }
  }
  # 1b. 3.7.69 prices: sized for the game's built-in Gold. A price is changed only when it still has the old
  # standard value, so a price the streamer chose stays as it is. Every change is listed in the notes below.
  $repriced = New-Object System.Collections.Generic.List[string]
  if ((Test-Path -LiteralPath $cfg) -and $old -lt (Ver '3.7.69')) {
    $moves = @(@('ClassChangeCost','250','100'), @('PotionPrice','75','50'), @('ManaPotionPrice','75','50'),
               @('ShrineLuckGoal','50000','20000'), @('ShrineValorGoal','40000','16000'), @('ShrinePlentyGoal','30000','20000'), @('ShrineForgeGoal','60000','24000'))
    $lines = [IO.File]::ReadAllLines($cfg); $changed = $false
    for ($n = 0; $n -lt $lines.Count; $n++) {
      $t = $lines[$n].Trim(); $i = $t.IndexOf('=')
      if ($i -le 0 -or $t.StartsWith('#')) { continue }
      $k = $t.Substring(0, $i).Trim(); $val = $t.Substring($i + 1).Trim()
      foreach ($m in $moves) {
        if ($k -ieq $m[0] -and $val -eq $m[1]) { $lines[$n] = $m[0] + '=' + $m[2]; $repriced.Add($m[0] + ': ' + $m[1] + ' -> ' + $m[2]); $changed = $true }
      }
    }
    if ($changed) { [IO.File]::WriteAllLines($cfg, $lines) }
  }
  # 2. What to do in Mix It Up, and what's new, for every version after the old one.
  $steps = Join-Path $Dest 'source\update-steps.txt'
  $trig = ''
  $imp = Join-Path $Dest 'mixitup-commands\04 Dungeon.miucommand'
  if (Test-Path -LiteralPath $imp) { try { $j = Get-Content -LiteralPath $imp -Raw | ConvertFrom-Json; $trig = ($j.Triggers -join ' ') } catch { } }
  $mix = New-Object System.Collections.Generic.List[string]; $news = New-Object System.Collections.Generic.List[string]; $seen = @{}
  if (Test-Path -LiteralPath $steps) {
    foreach ($l in [IO.File]::ReadAllLines($steps)) {
      if ($l.StartsWith('#') -or $l.Trim().Length -eq 0) { continue }
      $f = $l.Split('|', 3); if ($f.Count -lt 3) { continue }
      $v = Ver $f[0]
      if ($v -le $old -or $v -gt $new) { continue }
      $txt = $f[2].Replace('{TRIGGERS}', $trig)
      if ($f[1] -eq 'mix' -and $script:usesProgram) { $txt = 'Only if you also use Mix It Up: ' + $txt }
      if ($f[1] -eq 'mix' -and -not $seen.ContainsKey($txt)) { $seen[$txt] = 1; $mix.Add($txt) }
      elseif ($f[1] -eq 'new') { $news.Add($txt) }
    }
  }
  $out.Add("WHAT TO DO NOW")
  $n = 1
  foreach ($s in $extra) { if ($s) { $out.Add("  $n. $s"); $n++ } }
  foreach ($s in $mix) { $out.Add("  $n. $s"); $n++ }
  if ($n -eq 1) { $out.Add("  Nothing! You're all set.") }
  foreach ($s in $after) { if ($s) { $out.Add("  - $s") } }
  if ($news.Count -gt 0) { $out.Add(""); $out.Add("WHAT'S NEW"); foreach ($s in $news) { $out.Add("  - $s") } }
  if ($added.Count -gt 0) {
    $out.Add("")
    if ($added.Count -le 12) { $out.Add("NEW SETTINGS added to the end of config.txt (with their normal values): " + ($added -join ', ')) }
    else { $out.Add("$($added.Count) settings your config.txt didn't have yet were added to its end, each with a short note and its normal value. Nothing you had was changed.") }
  }
  if ($repriced.Count -gt 0) {
    $out.Add("")
    $out.Add("PRICES CHANGED in config.txt (they still had the old standard value; the new ones fit the game's own Gold): " + ($repriced -join ', '))
    $out.Add("  To get an old price back, open Settings.html and type it in.")
  }
  $out.Add(""); $out.Add("Everything else that changed is in data\notes\CHANGELOG.md.")
  $notesDir = Join-Path $Dest 'data\notes'
  New-Item -ItemType Directory -Force -Path $notesDir | Out-Null
  [IO.File]::WriteAllLines((Join-Path $notesDir 'UPDATE - what to do.txt'), $out)
  return $out
}
if ($Dest -and -not $Install) {
  $o = Write-UpdateNotes $Dest $Bak $Old @('Open Mix It Up again (always restart it after an update).', "In OBS, right-click the overlay source, choose Properties, then 'Refresh cache of current page'.") @()
  foreach ($l in $o) { Write-Host "  $l" }
  exit 0
}
# ================================================================ -Update: get the newest version, check it, install it
if ($Update) {
  $game = (Split-Path $PSScriptRoot -Parent).TrimEnd('\', '/')
  $byHand = @('To update by hand instead, download MixItUpDungeon.zip from this page and run its Installer and Updater:', $ReleasePage)
  Write-Host ''
  Write-Host '  Lurk & Loot for Mix It Up' -ForegroundColor Cyan
  Write-Host '  --------------------------'
  if ("$($ExecutionContext.SessionState.LanguageMode)" -ne 'FullLanguage') {
    Stop-WithMessage (@("Windows security on this PC doesn't let the Update button work. Nothing was changed.") + $byHand)
  }
  $docs = $DocsOverride
  if (-not $docs) { $docs = [Environment]::GetFolderPath('MyDocuments') }
  if ([IO.Path]::GetFullPath($game) -ine [IO.Path]::GetFullPath((Join-Path $docs 'MixItUpDungeon')).TrimEnd('\', '/')) {
    Stop-WithMessage @('This is a copy of the game, not the one Mix It Up uses. Nothing was changed.', 'Use the Update button in your Documents folder, inside MixItUpDungeon.')
  }
  $have = EngineVersion (Join-Path $game 'source\engine.cs')
  Write-Host "  You have version $have. Looking for a newer one..."
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

  # 1. The newest release on GitHub, with the fingerprint GitHub worked out for its zip.
  $rel = $null
  $json = Web-Text $ReleaseApi
  if ($json) { try { $rel = $json | ConvertFrom-Json } catch { } }
  if (-not $rel) { Stop-WithMessage (@("Couldn't reach GitHub to look for a new version. Nothing was changed.", 'Check your internet and try again in a few minutes.') + $byHand) }
  $ver = "$($rel.tag_name)".Trim().TrimStart('v')
  $asset = @($rel.assets | Where-Object { $_.name -eq 'MixItUpDungeon.zip' }) | Select-Object -First 1
  if ($ver -notmatch '^[0-9]+(\.[0-9]+){1,3}$') { Stop-WithMessage (@("The newest release on GitHub has no clear version number. Nothing was changed.") + $byHand) }
  if ((Ver $ver) -le (Ver $have)) {
    Write-Host ''
    Write-Host "  You're up to date! ($have is the newest version.)" -ForegroundColor Green
    Write-Host ''
    if (-not $NoPause) { Read-Host '  Press Enter to close this window' | Out-Null }
    exit 0
  }
  $gitHash = ''; $url = ''
  if ($asset) { $url = "$($asset.browser_download_url)"; if ("$($asset.digest)" -match '^sha256:([0-9a-fA-F]{64})$') { $gitHash = $Matches[1].ToLower() } }
  if (-not $gitHash -or -not $url.StartsWith($ReleaseFile, [StringComparison]::Ordinal)) {
    Stop-WithMessage (@("Version $ver is out, but its download isn't ready yet. Nothing was changed.", 'Try again later.') + $byHand)
  }

  # 2. The website of the person who shares the game must show the same fingerprint for the same version.
  $siteVer = ''; $siteHash = ''
  if ((Web-Text ($SharerSite + 'zip-fingerprint.txt?v=' + $ver)) -match '^([0-9.]+)\s+([0-9a-fA-F]{64})$') { $siteVer = $Matches[1]; $siteHash = $Matches[2].ToLower() }
  if ($siteVer -eq $ver) {
    if ($siteHash -ne $gitHash) {
      Stop-WithMessage @("STOP: the download of version $ver doesn't match the game's website. Nothing was changed.",
        "Don't install it by hand either. Please tell the person who shared the game with you.")
    }
  } else {
    $cfgNow = Join-Path $game 'config.txt'
    $mySite = SiteHost (CfgValue $cfgNow 'LookBuilderUrl'); if (-not $mySite) { $mySite = SiteHost (CfgValue $cfgNow 'NeocitiesSite') }
    if ($mySite -eq (SiteHost $SharerSite) -and (CfgValue $cfgNow 'NeocitiesApiKey')) {
      # This is the PC of the person who shares the game: their website gets the new fingerprint from this very update.
      # A single key press is too easy to hit by habit, so the version number has to be typed (one try only).
      $pubWhen = 'unknown'
      try { if ("$($rel.published_at)") { $pubWhen = ([datetime]::Parse("$($rel.published_at)", [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)).ToLocalTime().ToString('yyyy-MM-dd HH:mm') } } catch { $pubWhen = 'unknown' }
      Write-Host ''
      Write-Host "  Version $ver is on your GitHub page."
      Write-Host "    Published:   $pubWhen (your PC's time)"
      Write-Host "    Fingerprint: $($gitHash.Substring(0, [Math]::Min(12, $gitHash.Length)))..."
      Write-Host '  If you published this version yourself, type its version number and press Enter: ' -NoNewline
      $typed = ''
      try { if ([Console]::IsInputRedirected) { $typed = "$([Console]::In.ReadLine())" } else { $typed = "$(Read-Host)" } } catch { $typed = '' }
      $typed = $typed.Trim(); if ($typed.StartsWith('v') -or $typed.StartsWith('V')) { $typed = $typed.Substring(1) }
      if (-not [string]::Equals($typed, $ver, [StringComparison]::Ordinal)) {
        Stop-WithMessage @("Then don't install it. Nothing was changed.", 'Someone else may have got into your GitHub account: change its password and delete that release.')
      }
    } else {
      Stop-WithMessage @("Version $ver is out, but the game's website hasn't confirmed it yet. Nothing was changed.",
        'This is normal right after a release. Try again later.')
    }
  }

  # 3. Download it into a new, empty temporary folder and check it before anything is opened.
  $tmp = Join-Path ([IO.Path]::GetTempPath()) ('MixItUpDungeon-update-' + [Guid]::NewGuid().ToString('N'))
  $problem = $null; $code = 0
  try {
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $zip = Join-Path $tmp 'MixItUpDungeon.zip'
    Write-Host "  Downloading version $ver..."
    try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 120 -UserAgent 'dungeon-updater' -OutFile $zip $url }
    catch { $problem = @("The download didn't finish. Nothing was changed.", 'Check your internet and try again.') + $byHand }
    if (-not $problem -and (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower() -ne $gitHash) {
      $problem = @("The downloaded file is damaged or not the real one, so it wasn't opened. Nothing was changed.", 'Try again. If it keeps happening, tell the person who shared the game with you.')
    }
    if (-not $problem) {
      Write-Host '  Checked: this is the real file.' -ForegroundColor Green
      $new = Join-Path $tmp 'MixItUpDungeon'   # next to the zip, like "Extract All" does
      try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $new)
      } catch { $problem = @("The new version couldn't be unpacked (is the disk full?). Nothing was changed.") + $byHand }
    }
    if (-not $problem) {
      $src = Join-Path $new 'MixItUpDungeon'
      $installer = Join-Path $src 'source\updater.ps1'
      if (-not (Test-Path -LiteralPath $installer) -or (EngineVersion (Join-Path $src 'source\engine.cs')) -ne $ver) {
        $problem = @("The file on GitHub isn't version $ver inside. Nothing was changed.", 'Please tell the person who shared the game with you.')
      } else {
        # 4. The new version's own installer does the rest: backup, copy, settings, website, notes.
        $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer, '-Install', $src)
        if ($DocsOverride) { $a += @('-DocsOverride', $DocsOverride) }
        if ($NoApps) { $a += '-NoApps' }
        if ($NoPause) { $a += '-NoPause' }
        & (Get-Process -Id $PID).Path @a
        $code = $LASTEXITCODE
      }
    }
  } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
  if ($problem) { Stop-WithMessage $problem }
  exit $code
}
if (-not $Install) { Write-Host 'Run "Installer and Updater" instead of this file.'; exit 1 }

# ================================================================ -Install: the whole install or update
$SRC = $Install.TrimEnd('\', '/')
try { $Host.UI.RawUI.WindowTitle = 'Lurk and Loot for Mix It Up - Installer and Updater' } catch { }
Write-Host ''
Write-Host '  Lurk & Loot for Mix It Up' -ForegroundColor Cyan
Write-Host '  --------------------------'

# 1. Every file the game needs must be here before anything is copied.
$need = @('source\engine.cs', 'overlay.html', 'START HERE - Setup Checklist.html', 'mixitup-commands\01 Dungeon Portal Timer.miucommand',
  'mixitup-commands\02 Join Raid.miucommand', 'mixitup-commands\03 Adventure.miucommand', 'mixitup-commands\04 Dungeon.miucommand',
  'mixitup-commands\05 Raid Reset (mods).miucommand')
$missing = @($need | Where-Object { -not (Test-Path -LiteralPath (Join-Path $SRC $_)) })
if ($missing.Count -gt 0) {
  Stop-WithMessage (@('Some game files are missing, so nothing was installed:') + @($missing | ForEach-Object { "  MISSING: $_" }) +
    @('Download the zip again, right-click it, choose "Extract All", and run Installer and Updater from the extracted folder.'))
}

# 2. Where the game goes: the real Documents folder (also when OneDrive moved it).
$docs = $DocsOverride
if (-not $docs) { $docs = [Environment]::GetFolderPath('MyDocuments') }
if (-not $docs) { $docs = Join-Path $env:USERPROFILE 'Documents' }
$DEST = Join-Path $docs 'MixItUpDungeon'
if ([IO.Path]::GetFullPath($SRC).TrimEnd('\', '/') -ieq [IO.Path]::GetFullPath($DEST).TrimEnd('\', '/')) {
  Fix-Paths $DEST
  Stop-WithMessage @('The game is already in your Documents folder:', $DEST, 'Nothing to copy. Open "START HERE - Setup Checklist.html" in that folder to continue.')
}
$isUpdate = Test-Path -LiteralPath (Join-Path $DEST 'source\engine.cs')
$oldVer = ''; $newVer = EngineVersion (Join-Path $SRC 'source\engine.cs')
if ($isUpdate) { $oldVer = EngineVersion (Join-Path $DEST 'source\engine.cs'); Write-Host "  Updating Lurk & Loot from $oldVer to $newVer." }
else { Write-Host "  Installing Lurk & Loot $newVer into:"; Write-Host "  $DEST" }
Write-Host ''

# 3. Mix It Up must restart to load the new game: close it now (politely, so it saves) and reopen it at the end.
$miuPath = ''; $closedMiu = $false; $miuStillOpen = $false
if ($isUpdate -and -not $NoApps) {
  $miu = @(Get-Process -Name 'MixItUp' -ErrorAction SilentlyContinue)
  if ($miu.Count -gt 0) {
    try { $miuPath = $miu[0].Path } catch { }
    if (Ask-YesNo 'Mix It Up is open. Close it now and open it again when the update is done?') {
      foreach ($p in $miu) { try { $p.CloseMainWindow() | Out-Null } catch { } }
      $gone = $true
      foreach ($p in $miu) { try { if (-not $p.WaitForExit(20000)) { $gone = $false } } catch { } }
      if (-not $gone) {
        Write-Host '  Mix It Up is still running (maybe hidden near the clock). Right-click its icon there and choose Exit,' -ForegroundColor Yellow
        Read-Host '  then press Enter' | Out-Null
      }
      $closedMiu = $true
    } else { $miuStillOpen = $true }
  } else {
    Write-Host "  Mix It Up isn't open, so it stays closed: this updater only reopens Mix It Up when it closed it itself."
    Write-Host '  (It never closes or opens OBS.) Just open them as usual when you stream.'
  }
}
# 3b. The same for the Lurk and Loot program. Windows can't replace it while it is open.
$programExe = Join-Path $DEST ($ProgramName + '.exe')
$runner = Get-Runner $DEST; $reopenProgram = $false
if ($isUpdate -and -not $NoApps) {
  $running = Get-Program $programExe
  if ($running.Count -gt 0) {
    if (-not (Ask-YesNo 'Lurk and Loot is open. Close it now and open it again when the update is done?')) {
      Stop-WithMessage @('Lurk and Loot has to be closed for the update. Nothing was changed.', 'Run the update again when you are done streaming.')
    }
    if (-not (Close-Program $running)) { Stop-WithMessage @("Lurk and Loot didn't close. Nothing was changed.", 'Close it by hand, then run the update again.') }
    $reopenProgram = $true; $runner = 'program'
  }
}
if (-not $isUpdate -and (Test-Path -LiteralPath (Join-Path $SRC ($ProgramName + '.exe')))) {
  Write-Host '  There are two ways to play:'
  Write-Host '    Y = the Lurk and Loot program. You sign in with Twitch and you are done.'
  Write-Host '    N = Mix It Up. You add 5 commands and a timer to it yourself.'
  if (Ask-YesNo 'Use the Lurk and Loot program?') { $runner = 'program' } else { $runner = 'mixitup' }
}
$script:usesProgram = $runner -eq 'program'
Write-Host ''
Write-Host "  Please don't close this window! It tells you when it's done." -ForegroundColor Yellow
Write-Host ''
Bar 4 'Getting ready...'

# 4. Which Mix It Up commands really changed (they need importing again). Checked before copying.
$changedCmds = New-Object System.Collections.Generic.List[string]
$newCmds = New-Object System.Collections.Generic.List[string]   # files this PC never had: nothing to delete, nothing old to replace
if ($isUpdate) {
  Get-ChildItem -LiteralPath (Join-Path $SRC 'mixitup-commands') -Filter '*.miucommand' | ForEach-Object {
    $mine = Join-Path (Join-Path $DEST 'mixitup-commands') $_.Name
    $newText = NormCmd (WithRealPath ([IO.File]::ReadAllText($_.FullName)) $DEST)
    if (-not (Test-Path -LiteralPath $mine)) { $newCmds.Add($_.BaseName) }
    elseif ((NormCmd ([IO.File]::ReadAllText($mine))) -ne $newText) { $changedCmds.Add($_.BaseName) }
  }
}
Bar 10 'Checking your commands...'

# 5. Back up the old game files (heroes and settings stay where they are).
$BAK = ''
if ($isUpdate) {
  $BAK = Join-Path (Join-Path $DEST 'old-scripts') ('before-install-' + (Get-Date -Format 'yyyy-MM-dd_HHmm'))
  try {
    Copy-Tree $DEST $BAK @(($ProgramName + '.exe'), 'overlay.html', 'overlay-big.html', 'CHANGELOG.md', 'START HERE - Setup Checklist.html', 'Settings.html') $null
    foreach ($d in @('source', 'scripts', 'mixitup-commands', 'website')) { Copy-Tree (Join-Path $DEST $d) (Join-Path $BAK $d) $null $null }
    # v3.7.65: the heroes and the game's own files are backed up too (they are small), from the top of the folder
    # (older versions) and from the data folder (3.7.65 and later). The key in config.txt is NOT copied.
    $bakData = Join-Path $BAK 'game-data'
    New-Item -ItemType Directory -Force -Path $bakData | Out-Null
    # v3.7.70: data has subfolders. Each one is backed up into a folder with the same name.
    $dataNow = Join-Path $DEST 'data'
    foreach ($sub in @($null, '', 'saves', 'live', 'overlay', 'notes', 'checks', 'put-aside', 'found-at-top')) {
      $dir = $dataNow; $to = $bakData
      if ($null -eq $sub) { $dir = $DEST } elseif ($sub) { $dir = Join-Path $dataNow $sub; $to = Join-Path $bakData $sub }
      if (-not (Test-Path -LiteralPath $dir)) { continue }
      New-Item -ItemType Directory -Force -Path $to | Out-Null
      Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue | Where-Object {
        (@('.txt', '.js', '.json', '.md') -contains $_.Extension.ToLower()) -and ($_.Name -ne 'config.txt') -and ($_.Name -ne 'log.txt') -and ($_.Name -notlike 'input-*')
      } | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $to $_.Name) -Force }
    }
    # v3.7.67: a copy of the settings WITHOUT the Neocities key (its line is emptied), so a backup can be shared safely.
    $cfgNow = Join-Path $DEST 'config.txt'
    if (Test-Path -LiteralPath $cfgNow) {
      $safe = @(Get-Content -LiteralPath $cfgNow -Encoding UTF8 | ForEach-Object { if ($_ -match '^\s*NeocitiesApiKey\s*=') { 'NeocitiesApiKey=' } else { $_ } })
      [IO.File]::WriteAllLines((Join-Path $bakData 'config.txt'), [string[]]$safe)
    }
    # Files from older versions that aren't shipped any more move into the backup.
    foreach ($f in @('START HERE - Setup Guide.html', 'START HERE - Quick Setup.html', 'Command Checklist.html', 'Full Setup Guide (advanced).html')) {
      $p = Join-Path $DEST $f; if (Test-Path -LiteralPath $p) { Move-Item -LiteralPath $p -Destination (Join-Path $BAK $f) -Force }
    }
    foreach ($pair in @(@('scripts', '*.cs'), @('mixitup-commands', '*.miucommand'))) {
      Get-ChildItem -LiteralPath (Join-Path $DEST $pair[0]) -Filter $pair[1] -ErrorAction SilentlyContinue | ForEach-Object {
        if (-not (Test-Path -LiteralPath (Join-Path (Join-Path $SRC $pair[0]) $_.Name))) {
          New-Item -ItemType Directory -Force -Path (Join-Path $BAK $pair[0]) | Out-Null
          Move-Item -LiteralPath $_.FullName -Destination (Join-Path (Join-Path $BAK $pair[0]) $_.Name) -Force
        }
      }
    }
  } catch {
    Stop-WithMessage @('The backup of your old game files failed, so NOTHING was changed.', "($($_.Exception.Message))",
      'Close Mix It Up and anything that has a game file open, then run Installer and Updater again.')
  }
}
Bar 30 'Backing up your old game files...'

# 6. Copy the new game in. config.txt, players.txt, log.txt and SETUP-LOG.md are never copied over.
try { Copy-Tree $SRC $DEST $null @('config.txt', 'players.txt', 'log.txt', 'SETUP-LOG.md') } catch {
  Stop-WithMessage @('Something went wrong while copying (is a game file open in another program?).',
    'Close Mix It Up, then run Installer and Updater again. Your old files are safe in:', $BAK)
}
if (-not (Test-Path -LiteralPath (Join-Path $DEST 'source\engine.cs'))) { Stop-WithMessage @('Copying failed. Close Mix It Up and run Installer and Updater again.') }
Fix-Paths $DEST
# The Update button: next time, one double-click gets and installs the newest version.
try { Write-UpdateButton $DEST } catch { }
# v3.7.65 (a tidier folder): the game keeps its own files in the "data" folder. The game itself moves the heroes and
# its other files there the first time it runs (copy, check, then remove). Here only the notes move.
$DATA = Join-Path $DEST 'data'
New-Item -ItemType Directory -Force -Path $DATA | Out-Null
# v3.7.70: data has subfolders. The notes go straight to theirs, and older copies of them are removed.
$hadData = Test-Path -LiteralPath (Join-Path $DATA 'moved.txt')
foreach ($d in @('notes', 'overlay')) { New-Item -ItemType Directory -Force -Path (Join-Path $DATA $d) | Out-Null }
try {
  $cl = Join-Path $DEST 'CHANGELOG.md'
  if (Test-Path -LiteralPath $cl) { Move-Item -LiteralPath $cl -Destination (Join-Path $DATA 'notes\CHANGELOG.md') -Force }
  foreach ($p in @((Join-Path $DEST 'UPDATE - what to do.txt'), (Join-Path $DATA 'UPDATE - what to do.txt'), (Join-Path $DATA 'CHANGELOG.md'))) {
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
  }
} catch { }
if ($runner) { try { Save-Runner $DEST $runner } catch { } }
# v3.7.69: a zip install is always a released version, so the "test build" marker goes away (the game then
# uploads its page and version number to the streamer's website again).
foreach ($n in @('experimental.txt', 'checks\experimental.txt')) {
  try { $tb = Join-Path $DATA $n; if (Test-Path -LiteralPath $tb) { Remove-Item -LiteralPath $tb -Force } } catch { }
}
Bar 55 'Copying the new game files...'

# 7. Tell the overlay in OBS to refresh itself (overlays from 3.7.60 on watch this file).
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$stampText = 'window.dungeonOverlayStamp && window.dungeonOverlayStamp("' + $stamp + '");'
[IO.File]::WriteAllText((Join-Path $DATA 'overlay\overlay-stamp.js'), $stampText)
# An overlay from 3.7.65 to 3.7.69 that is still open in OBS watches data itself. The game removes this copy later.
[IO.File]::WriteAllText((Join-Path $DATA 'overlay-stamp.js'), $stampText)
# An overlay from before 3.7.65 that is still open in OBS watches the old place, so it gets the stamp too (the game tidies it away later).
if (-not $hadData) { [IO.File]::WriteAllText((Join-Path $DEST 'overlay-stamp.js'), $stampText) }
Bar 62 'Telling the overlay to refresh...'

# 8. The zip's fingerprint (v3.7.61). A zip can't hold its own fingerprint, so it's worked out here from the zip this
#    folder was extracted from ("Extract All" puts the folder next to the zip) and saved as website\zip-fingerprint.txt.
#    The website reads that file, so the fingerprint it shows always matches the zip that was installed.
#    Only for the person who shares the game (see IsSharer); on anyone else's PC an old file is removed.
$cfg = Join-Path $DEST 'config.txt'
$fpFile = Join-Path $DEST 'website\zip-fingerprint.txt'; $fpNew = $false
$sharer = IsSharer $cfg
try {
  if (-not $sharer -and (Test-Path -LiteralPath $fpFile)) { Remove-Item -LiteralPath $fpFile -Force }
  $zipPath = (Split-Path $SRC -Parent).TrimEnd('\', '/') + '.zip'
  if ($sharer -and (Test-Path -LiteralPath $zipPath)) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $inside = ''
    $z = [IO.Compression.ZipFile]::OpenRead($zipPath)
    try {
      foreach ($e in $z.Entries) { if ($e.FullName -match '^MixItUpDungeon[\\/]website[\\/]version\.txt$') { $r = New-Object IO.StreamReader($e.Open()); $inside = $r.ReadToEnd().Trim(); $r.Close() } }
    } finally { $z.Dispose() }
    if ($inside -eq $newVer) {   # only when it really is the zip of this version
      $line = $newVer + ' ' + (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLower()
      $had = ''; if (Test-Path -LiteralPath $fpFile) { $had = [IO.File]::ReadAllText($fpFile).Trim() }
      if ($had -ne $line) { [IO.File]::WriteAllText($fpFile, $line); $fpNew = $true }
    }
  }
} catch { }

# 9. Upload the new website page (and the fingerprint) to the streamer's own Neocities site (only with a key in their config.txt).
$cfg = Join-Path $DEST 'config.txt'
$siteNote = ''; $siteTodo = ''
if ($isUpdate) {
  $key = CfgValue $cfg 'NeocitiesApiKey'
  $web = Join-Path $DEST 'website\index.html'; $ver = Join-Path $DEST 'website\version.txt'
  $oldWeb = Join-Path $BAK 'website\index.html'
  $webChanged = (Test-Path -LiteralPath $web) -and ((-not (Test-Path -LiteralPath $oldWeb)) -or ((Get-FileHash -LiteralPath $web).Hash -ne (Get-FileHash -LiteralPath $oldWeb).Hash))
  if ($key.Length -gt 0 -and ($webChanged -or $fpNew)) {
    if ($key -match '[/.:]') { $siteTodo = 'Your stats website changed, but the Neocities key line in config.txt holds a web address, not a key. Fix it in Settings.html, then upload website\index.html to Neocities.' }
    elseif ($NoApps) { $siteNote = '(test run: website upload skipped)' }
    else {
      $files = @()
      if ($webChanged) { $files += $web; if (Test-Path -LiteralPath $ver) { $files += $ver } }
      if ($sharer -and (Test-Path -LiteralPath $fpFile)) { $files += $fpFile }
      $err = Upload-Site $key $files
      if ($err) { $siteTodo = "Upload Documents\MixItUpDungeon\website\index.html to your Neocities site (the automatic upload didn't work: $err). The game sends the rest by itself." }
      else { $siteNote = 'Your stats website was updated on Neocities automatically.' }
    }
  }
}
Bar 75 'Updating your website...'

# 10. Pack old backups (keeps the newest 10, the rest become one zip each).
$packed = 0
if ($isUpdate) { try { $packed = Tidy-Backups $DEST } catch { } }
Bar 86 'Tidying old backups...'

# 11. Is a newer version out? (Just a note with where to get it. Nothing is downloaded.)
$newerNote = ''
if (-not $NoApps) {
  try {
    $url = CfgValue $cfg 'UpdateCheckUrl'
    if (-not $url) { $url = 'https://flamodungeon.neocities.org/version.txt' }
    if ($url.StartsWith('http')) {
      [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
      $latest = (Invoke-WebRequest -UseBasicParsing -TimeoutSec 4 $url).Content
      if ($latest -is [byte[]]) { $latest = [Text.Encoding]::UTF8.GetString($latest) }
      $latest = "$latest".Trim()
      if ($latest -match '^[0-9]+(\.[0-9]+)+$' -and (Ver $latest) -gt (Ver $newVer)) {
        $newerNote = "A newer version ($latest) is already out. Double-click Update Lurk and Loot in your MixItUpDungeon folder to get it."
      }
    }
  } catch { }
}
Bar 93 'Checking for newer versions...'

# 12. The update notes (new settings go into config.txt here).
$extra = @(); $after = @()
$onlyMiu = ''
if ($script:usesProgram) { $onlyMiu = 'Only if you also use Mix It Up: ' }
if ($changedCmds.Count -gt 0) {
  $extra += ($onlyMiu + 'Import these commands again in Mix It Up (delete the old one first, then New Command > Import; the mixitup-commands folder opens for you): ' + ($changedCmds -join ', ') + '.')
}
if ($newCmds.Count -gt 0) {
  $extra += ($onlyMiu + 'New in this version, not in your Mix It Up yet: ' + ($newCmds -join ', ') + '. Open START HERE - Setup Checklist.html, press Ctrl+F and search for its name to see what it does and how to add it.')
}
if ($siteTodo) { $extra += $siteTodo }
if ($miuStillOpen) { $extra += 'Restart Mix It Up (close it fully and open it again) so it loads the new game.' }
if ($isUpdate -and (Ver $oldVer) -lt (Ver '3.7.60')) { $extra += "In OBS, right-click the overlay source, choose Properties, then 'Refresh cache of current page'. (Only this once: from now on the overlay refreshes itself after updates.)" }
if ($siteNote) { $after += $siteNote }
if ($packed -gt 0) { $after += "$packed old backup folder(s) in old-scripts were packed into zip files to save space (the newest $KeepBackups stay as folders)." }
if ($newerNote) { $after += $newerNote }
$notes = $null
if ($isUpdate) { $notes = Write-UpdateNotes $DEST $BAK $oldVer $extra $after }
Bar 100 'Done!'
Write-Host ''
Write-Host ''

# 13. Finish.
if ($isUpdate -and -not $closedMiu -and -not $miuStillOpen -and -not $script:usesProgram) { Write-Host "  Mix It Up was closed before the update, so it was left closed. It loads the new game the next time you open it." }
if ($closedMiu -and $miuPath -and -not $NoApps) { try { Start-Process -FilePath $miuPath; Write-Host '  Mix It Up is starting again.' -ForegroundColor Green } catch { Write-Host '  Please open Mix It Up again.' -ForegroundColor Yellow } }
if ($reopenProgram) { try { Start-Process -FilePath $programExe; Write-Host '  Lurk and Loot is starting again.' -ForegroundColor Green } catch { Write-Host '  Please open Lurk and Loot again.' -ForegroundColor Yellow } }
Write-Host '  =====================  DONE!  =====================' -ForegroundColor Green
Write-Host ''
if ($isUpdate) {
  foreach ($l in $notes) { Write-Host "  $l" }
  if ($changedCmds.Count -gt 0 -and -not $NoApps -and -not $script:usesProgram) { try { Start-Process -FilePath (Join-Path $DEST 'mixitup-commands') } catch { } }
  if (-not $NoApps) { try { Start-Process -FilePath 'notepad.exe' -ArgumentList ('"' + (Join-Path $DEST 'data\notes\UPDATE - what to do.txt') + '"') } catch { } }
} elseif ($script:usesProgram) {
  Write-Host "  The game is installed in: $DEST"
  Write-Host ''
  Set-UpProgram $programExe
  Write-Host ''
  Write-Host '  Next: Lurk and Loot opens now. Click Sign in, then follow the setup checklist in your browser.'
  if (-not $NoApps) {
    try { Start-Process -FilePath (Join-Path $DEST 'START HERE - Setup Checklist.html') } catch { }
    try { Start-Process -FilePath $programExe } catch { Write-Host "  Windows didn't open it. Double-click Lurk and Loot in the game folder. If Windows blocks it completely, use Mix It Up instead (see the checklist)." -ForegroundColor Yellow }
  }
} else {
  Write-Host "  The game is installed in: $DEST"
  Write-Host ''
  $apiOn = $false
  if (-not $NoApps) {
    try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 'http://localhost:8911/api/v2/currency' | Out-Null; $apiOn = $true } catch { if ($_.Exception.Response) { $apiOn = $true } }
  }
  if ($apiOn) { Write-Host "  Mix It Up's Developer API is ON. Good." -ForegroundColor Green }
  else {
    Write-Host "  Mix It Up's Developer API is NOT reachable yet."
    Write-Host "  That's normal if Mix It Up is closed or you haven't done Step 2 yet:"
    Write-Host '  Mix It Up - menu - Services - Developer API - Connect.'
  }
  if ($newerNote) { Write-Host ''; Write-Host "  $newerNote" -ForegroundColor Yellow }
  Write-Host ''
  Write-Host '  Next: the setup checklist opens now in your browser.'
  Write-Host '  Check off Step 1, then carry on from Step 2.'
  if (-not $NoApps) { try { Start-Process -FilePath (Join-Path $DEST 'START HERE - Setup Checklist.html') } catch { } }
}
Write-Host ''
Write-Host '  Next time a new version is out, just double-click "Update Lurk and Loot" in your MixItUpDungeon folder.'
if (-not $NoPause) { Offer-Shortcut $DEST; Write-Host ''; Read-Host '  Press Enter to close this window' | Out-Null }
exit 0
