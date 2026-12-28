# A pretend Lurk and Loot for the installer tests: it answers --check, and else stays open until the updater asks it to close.
# $mark makes two of them differ. With -Window it is a program with a window, which stands in for Mix It Up.
function New-Program([string]$exe, [string]$mark, [switch]$Window) {
  $wait = 'using (var e = new EventWaitHandle(false, EventResetMode.AutoReset, "LurkAndLootClose")) { e.WaitOne(120000); e.Set(); }   /* the next open copy hears it too */'
  if ($Window) { $wait = 'System.Windows.Forms.Application.Run(new System.Windows.Forms.Form { Text = Mark });' }
  $code = @"
using System.Threading;
static class P$mark {
  const string Mark = "$mark";
  static int Main(string[] args) {
    if (args.Length > 0 && args[0] == "--check") return 0;
    $wait
    System.GC.KeepAlive(Mark);
    return 0;
  }
}
"@
  Add-Type -TypeDefinition $code -OutputAssembly $exe -OutputType WindowsApplication -ReferencedAssemblies System.Windows.Forms
}
# Turns an extracted v3.7.69 download into one that looks like v3.7.70: with the program, without the files for Mix It Up.
function Convert-Download([string]$game, [string]$program) {
  foreach ($gone in 'scripts', 'mixitup-commands') { Remove-Item -LiteralPath (Join-Path $game $gone) -Recurse -Force }
  Copy-Item -LiteralPath $program -Destination (Join-Path $game 'Lurk and Loot.exe')
}
