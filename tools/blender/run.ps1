# Pipeline de personajes (Blender headless -> Godot): limpieza, estilo low-poly, rig, armado en Godot.
#   powershell -File tools/blender/run.ps1 seh      # Seh completo: preparar, limpiar, riggear, armar en Godot
#   powershell -File tools/blender/run.ps1 briz     # Briz: limpiar (conserva su rig Mixamo), armar en Godot
#   powershell -File tools/blender/run.ps1 inspect <archivo.blend|fbx>   # reporte + renders
# Los .blend intermedios quedan en art_src/ (ignorado por Godot). Renders de control en $env:TEMP\animalditos_renders.
param([Parameter(Mandatory = $true)][string]$Step, [string]$File)
$ErrorActionPreference = "Stop"
$Blender = "F:\tools\blender\blender-5.2.6-windows-x64\blender.exe"
$Godot = "E:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
$Root = Resolve-Path "$PSScriptRoot\..\.."
$Renders = Join-Path $env:TEMP "animalditos_renders"
Set-Location $Root

function Invoke-Blender([string[]]$BlenderArgs) {
    & $Blender @BlenderArgs
    if ($LASTEXITCODE -ne 0) { throw "Blender falló: $BlenderArgs" }
}
function Invoke-Godot([string[]]$GodotArgs) {
    & $Godot --headless --path . @GodotArgs
    if ($LASTEXITCODE -ne 0) { throw "Godot falló: $GodotArgs" }
}
function Build-InGodot([string]$Who) {
    Copy-Item "art_src\${Who}_rigged.glb" "assets\characters\$Who\${Who}_rigged.glb" -Force
    Invoke-Godot @("--import")
    Invoke-Godot @("-s", "tools/build_character.gd", "--", $Who)
    Invoke-Godot @("-s", "tools/build_anims.gd")
}

switch ($Step) {
    "seh" {   # modelo original limpio, sin pucho, remera con pesos arreglados
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/seh_prepare.py", "--", "$Renders\seh")
        Invoke-Blender @("-b", "art_src/seh_stage1.blend", "--python", "tools/blender/seh_clean.py", "--", "$Renders\seh")
        Invoke-Blender @("-b", "art_src/seh_stage2.blend", "--python", "tools/blender/seh_rig.py", "--", "$Renders\seh")
        Build-InGodot "seh"
    }
    "briz" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/briz_build.py", "--", "$Renders\briz")
        Build-InGodot "briz"
    }
    "seh-estilo" {
        Invoke-Blender @("-b", "art_src/seh_stage2.blend", "--python", "tools/blender/seh_style.py", "--", "$Renders\seh")
        Invoke-Blender @("-b", "art_src/seh_stage2b.blend", "--python", "tools/blender/seh_rig.py", "--", "$Renders\seh")
        Build-InGodot "seh"
    }
    "briz-estilo" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/briz_build.py", "--", "$Renders\briz", "--styled")
        Build-InGodot "briz"
    }
    "seh-lowpoly" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/build_lowpoly.py", "--", "seh")
        Build-InGodot "seh"
    }
    "briz-lowpoly" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/build_lowpoly.py", "--", "briz")
        Build-InGodot "briz"
    }
    "inspect" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/inspect.py", "--", $File, "$Renders\inspect", "--render")
    }
    default { throw "Paso desconocido: $Step (seh | briz | seh-estilo | briz-estilo | seh-lowpoly | briz-lowpoly | inspect)" }
}
Write-Host "Listo. Renders en $Renders"
