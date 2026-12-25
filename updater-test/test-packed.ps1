# Checks that Windows can unpack a zip made by pack_zip.py, in every way friends or the installer do it.
#   powershell -File test-packed.ps1 -Packed <packed zip> -Original <folder with the same files>
param([string]$Packed, [string]$Original)
$ErrorActionPreference = 'Stop'
$root = Join-Path ([IO.Path]::GetTempPath()) ('pack test ' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory -Path $root | Out-Null
function List([string]$folder) {
  $base = (Get-Item -LiteralPath $folder).FullName.TrimEnd('\', '/')
  return (@(Get-ChildItem -LiteralPath $folder -Recurse -File | ForEach-Object { $_.FullName.Substring($base.Length + 1).Replace('\', '/') + ' ' + (Get-FileHash -LiteralPath $_.FullName).Hash }) | Sort-Object) -join "`n"
}
$want = List $Original; $bad = 0
function Check([string]$name, [string]$folder) {
  if ((List $folder) -ceq $want) { Write-Host "ok   $name" } else { $script:bad++; Write-Host "FAIL $name"; Write-Host (List $folder) }
}
$a = Join-Path $root 'expand'; Expand-Archive -LiteralPath $Packed -DestinationPath $a; Check 'Expand-Archive' $a
Add-Type -AssemblyName System.IO.Compression.FileSystem
$b = Join-Path $root 'net'; [IO.Compression.ZipFile]::ExtractToDirectory($Packed, $b); Check 'ExtractToDirectory (the Update button)' $b
if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
  # File Explorer's own zip support, the same one "Extract All" uses.
  $c = Join-Path $root 'explorer'; New-Item -ItemType Directory -Path $c | Out-Null
  $sh = New-Object -ComObject Shell.Application
  $sh.NameSpace($c).CopyHere($sh.NameSpace($Packed).Items(), 1556)   # no progress window, yes to all, no error boxes
  for ($i = 0; $i -lt 60 -and (List $c) -cne $want; $i++) { Start-Sleep -Milliseconds 500 }
  Check 'File Explorer (Extract All)' $c
}
Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
if ($bad) { exit 1 }
