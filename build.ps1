# Build Venom Trail with Kick Assembler.
#   -Run     start the game in VICE (x64sc)
#   -Ntsc    start it as an NTSC C64 (with -Run)
#   -Disk    also write build\venom-trail.d64 (needs c1541 from VICE)
#   -Timing  coloured border = CPU time used per frame
# Tools: set KICKASS_JAR and VICE_DIR, or keep them at ..\..\kick and ..\..\vice.
# Python converts the Tiled levels (levels\*.tmx -> src\gen\levels.asm); without it the
# converted file in src\gen is used as it is.
# Packing (build\venom-trail.prg): Python, cc65 and the packer of Commodore64_Gameserver
# (GAMESERVER_DIR, or ..\..\Commodore64_Gameserver). Without them the disk gets the
# unpacked build\venom.prg.
param([switch]$Run, [switch]$Ntsc, [switch]$Disk, [switch]$Timing)

$root  = $PSScriptRoot
$out   = "$root\build"
$base  = Resolve-Path "$root\..\.." -ErrorAction SilentlyContinue
$kick  = if ($env:KICKASS_JAR) { $env:KICKASS_JAR } else { "$base\kick\KickAss.jar" }
$vice  = if ($env:VICE_DIR) { $env:VICE_DIR } else { "$base\vice\bin" }
$gs    = if ($env:GAMESERVER_DIR) { $env:GAMESERVER_DIR } else { "$base\Commodore64_Gameserver" }
$packer = "$gs\framework\c64\packer"

# pick up Java even in a terminal that was open before Java was installed
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$python = Get-Command python -ErrorAction SilentlyContinue

if ($python) {
    & python "$root\tools\levels.py" build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
    Write-Host "No Python: using the converted levels in src\gen as they are"
}

$kaArgs = @('-jar', $kick, "$root\src\venom.asm", '-odir', $out, '-vicesymbols', '-showmem')
if ($Timing) { $kaArgs += @('-define', 'TIMING') }
& java @kaArgs
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$prg = "$out\venom.prg"
if ((Test-Path "$packer\pack.py") -and $python) {
    & python "$root\tools\pack.py" $packer
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    $prg = "$out\venom-trail.prg"
} else {
    Write-Host "No packer ($packer) or no Python: the disk gets the unpacked venom.prg"
}

if ($Disk) {
    $d64 = "$out\venom-trail.d64"
    Remove-Item $d64 -ErrorAction SilentlyContinue
    & "$vice\c1541.exe" -format "venom trail,vt" d64 $d64 -write $prg "venom trail" | Out-Null
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Write-Host "Disk image: $d64"
}

if ($Run) {
    $vArgs = @('-autostartprgmode','1','-moncommands',"`"$out\venom.vs`"")
    if ($Ntsc) { $vArgs += '-ntsc' }
    $vArgs += @('-autostart',"`"$prg`"")
    Start-Process -FilePath "$vice\x64sc.exe" -ArgumentList $vArgs
}
