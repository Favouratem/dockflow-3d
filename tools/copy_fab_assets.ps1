# Copies the Fab asset packs DockFlow 3D uses from the Epic launcher's Fab library into assets/fab/.
# The packs are under the Fab Standard License: they may be used in the game but the raw files
# may not be redistributed, so the repository that holds them must stay private.
# Run this after adding the packs to your Fab library and downloading them in the Epic Games Launcher.
param([string]$Vault = "C:\ProgramData\Epic\EpicGamesLauncher\VaultCache\FabLibrary")
$ErrorActionPreference = "Stop"
$dest = Join-Path $PSScriptRoot "..\assets\fab"
# pack folder in assets/fab -> (pack path in the vault, the files the game uses: wildcards, relative to the pack)
$packs = @{
    "warehouse" = @("Warehouse_assets_bundle_-_low_poly-eca4fc22\fbx\fbx_extracted\fbx\fbx",
        @("Wall.fbx", "Wallwindow.fbx", "box1.fbx", "box4.fbx", "forklift.fbx", "garagedoor.fbx", "handpallettruck.fbx", "pallet.fbx", "shelf.fbx"))
    "trucks"    = @("Simpoly_Trucks_Pack-7ebf8216\gltf\converted\simpoly_trucks_pack_gltf_extracted", @("*"))
    "city"      = @("Cartoon_Lowpoly_Small_City_Free_Pack-c7ababf6\fbx\cartoon-lowpoly-small-ci_extracted", @("source\*.fbx"))
    "props"     = @("City_Props_Collection_volume_1-d977a808\fbx\citypropscollection_extracted", @("CityPropsCollection.fbx"))
    "fountain"  = @("Water_fountain___tiered_fountain-0762da9d\gltf", @("*.gltf"))
    "rain"      = @("Rain_drops_circles___Download___Like_please-1baa788a\gltf\converted\rain_drops_circles_downl_extracted", @("textures\_-_-_baseColor.png"))
}
foreach ($name in $packs.Keys) {
    $src = Join-Path $Vault $packs[$name][0]
    if (-not (Test-Path $src)) { Write-Warning "Missing pack '$name': $src"; continue }
    $target = Join-Path $dest $name
    foreach ($pattern in $packs[$name][1]) {
        $sub = Split-Path $pattern -Parent
        $into = if ($sub) { Join-Path $target $sub } else { $target }
        New-Item -ItemType Directory -Force $into | Out-Null
        Copy-Item -Recurse -Force (Join-Path $src $pattern) $into
    }
    Write-Host "Copied $name"
}
# The road kit is only the source of the asphalt and paving surfaces: its textures go to a temporary
# folder that tools/copy_fab_materials.py reads (the kit's own path is too long for Windows).
$roads = Join-Path $Vault "Free_Modular_Roads_Starter_-_Low-Poly_City_Road_Kit__14_assets_-a377c7c3\fbx\modern_urban_free_modula_extracted\Modern_Urban_Free_Modular_Roads_v1\free_modular_roads\models\Textures"
$roadTextures = Join-Path $env:TEMP "dockflow_road_textures"
if (Test-Path $roads) {
    New-Item -ItemType Directory -Force $roadTextures | Out-Null
    Copy-Item -Force (Join-Path $roads "T_Street_*") $roadTextures
    Write-Host "Copied the road textures to $roadTextures"
} else { Write-Warning "Missing the road kit: $roads" }
