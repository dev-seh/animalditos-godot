# Pipeline de personajes (Blender headless -> Godot): limpieza, estilo low-poly, rig, armado en Godot.
#   powershell -File tools/blender/run.ps1 seh-meshy  # ACTUAL: modelo de Meshy (art_src/meshy/), color horneado, espalda arreglada
#   powershell -File tools/blender/run.ps1 briz-meshy
#   powershell -File tools/blender/run.ps1 oink-meshy  # poli chancho (art_src/meshy/oink_*.glb), anims de Seh
#   powershell -File tools/blender/run.ps1 churro     # sólo el churro (tools/build_weapon.gd) y las copias de Seh y Briz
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
    # Out-Host: el .exe de Steam es de tipo ventana y sin la tubería PowerShell no espera a que termine
    & $Godot --headless --path . @GodotArgs | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Godot falló: $GodotArgs" }
}
function Build-InGodot([string]$Who) {
    Copy-Item "art_src\${Who}_rigged.glb" "assets\characters\$Who\${Who}_rigged.glb" -Force
    # Godot extrae la textura del .glb una sola vez y después no la pisa: se actualiza a mano
    $Tex = "assets\characters\$Who\${Who}_meshy.png"
    if (Test-Path $Tex) { Copy-Item $Tex "assets\characters\$Who\${Who}_rigged_${Who}_meshy.png" -Force }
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
    "seh-meshy" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/meshy_build.py", "--", "seh", "$Renders\meshy")
        Invoke-Blender @("-b", "art_src/seh_meshy.blend", "--python", "tools/blender/pose_test.py", "--", "seh", "$Renders\meshy\seh_pose")
        Build-InGodot "seh"
    }
    "briz-meshy" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/meshy_build.py", "--", "briz", "$Renders\meshy")
        Invoke-Blender @("-b", "art_src/briz_meshy.blend", "--python", "tools/blender/pose_test.py", "--", "briz", "$Renders\meshy\briz_pose")
        Build-InGodot "briz"
    }
    "oink-meshy" {
        Invoke-Blender @("-b", "--factory-startup", "--python", "tools/blender/meshy_build.py", "--", "oink", "$Renders\meshy")
        Invoke-Blender @("-b", "art_src/oink_meshy.blend", "--python", "tools/blender/pose_test.py", "--", "oink", "$Renders\meshy\oink_pose")
        Build-InGodot "oink"
    }
    "churro" {
        Invoke-Godot @("-s", "tools/build_weapon.gd")
        Invoke-Godot @("-s", "tools/build_character.gd", "--", "seh")
        Invoke-Godot @("-s", "tools/build_character.gd", "--", "briz")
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
    default { throw "Paso desconocido: $Step (seh-meshy | briz-meshy | oink-meshy | churro | seh | briz | seh-estilo | briz-estilo | seh-lowpoly | briz-lowpoly | inspect)" }
}
Write-Host "Listo. Renders en $Renders"
