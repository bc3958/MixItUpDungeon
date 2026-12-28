# Does Windows draw with a font that comes inside a program? Prints a word as text, so the result can be seen in the log.
Add-Type -AssemblyName System.Drawing
$bytes = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot 'PatrickHand.ttf'))
$memory = [Runtime.InteropServices.Marshal]::AllocCoTaskMem($bytes.Length)
[Runtime.InteropServices.Marshal]::Copy($bytes, 0, $memory, $bytes.Length)
$fonts = New-Object Drawing.Text.PrivateFontCollection
$fonts.AddMemoryFont($memory, $bytes.Length)
Write-Host "Font: $($fonts.Families[0].Name)"
$font = New-Object Drawing.Font $fonts.Families[0], 27, ([Drawing.FontStyle]::Regular), ([Drawing.GraphicsUnit]::Pixel)
$picture = New-Object Drawing.Bitmap 130, 36
$g = [Drawing.Graphics]::FromImage($picture); $g.Clear([Drawing.Color]::Black); $g.TextRenderingHint = 'AntiAlias'
$g.DrawString('Lurk & Loot', $font, [Drawing.Brushes]::White, 0, 0)
for ($y = 0; $y -lt 36; $y++) { $line = ''; for ($x = 0; $x -lt 130; $x++) { if ($picture.GetPixel($x, $y).R -gt 110) { $line += '#' } else { $line += ' ' } }; Write-Host $line }
if ($fonts.Families[0].Name -ne 'Patrick Hand') { exit 1 }
