# Re-exports landcruiser_expedition.blend and desert_props.blend into public/assets/models
# and keeps godot/assets/models synced.
$ErrorActionPreference = "Stop"

$BlenderExe = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
if (-not (Test-Path $BlenderExe)) {
    throw "Blender 5.3 not found at: $BlenderExe"
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
$ExportScript = Join-Path $PSScriptRoot "scripts\export_glb.py"
$ModelsSrcDir = Join-Path $PSScriptRoot "models"
$SourcesDir = Join-Path $PSScriptRoot "sources"
$ModelsDir = Join-Path $RepoRoot "public\assets\models"
$VehiclesDir = Join-Path $ModelsDir "vehicles"
$GodotModelsDir = Join-Path $RepoRoot "godot\assets\models"
$GodotVehiclesDir = Join-Path $GodotModelsDir "vehicles"

New-Item -ItemType Directory -Force -Path $ModelsDir | Out-Null
New-Item -ItemType Directory -Force -Path $VehiclesDir | Out-Null
New-Item -ItemType Directory -Force -Path $GodotModelsDir | Out-Null
New-Item -ItemType Directory -Force -Path $GodotVehiclesDir | Out-Null

# 1. Export Land Cruiser Expedition 4x4
$LandcruiserBlend = Join-Path $ModelsSrcDir "landcruiser_expedition.blend"
$LandcruiserGlb = Join-Path $VehiclesDir "landcruiser.glb"
if (Test-Path $LandcruiserBlend) {
    Write-Host "Exporting $LandcruiserBlend -> $LandcruiserGlb"
    & $BlenderExe --background --python-exit-code 1 $LandcruiserBlend --python $ExportScript -- $LandcruiserGlb
    if ($LASTEXITCODE -ne 0) { throw "Failed exporting vehicles/landcruiser.glb" }
    Copy-Item -Force $LandcruiserGlb (Join-Path $GodotVehiclesDir "landcruiser.glb")
} else {
    Write-Warning "Skipping landcruiser_expedition.blend (not found at $LandcruiserBlend)"
}

# 2. Export Desert Props collections from desert_props.blend
$DesertPropsBlend = Join-Path $SourcesDir "desert_props.blend"
if (Test-Path $DesertPropsBlend) {
    $Props = @(
        @{ Collection = "Rock_Boulder";      Glb = "rock_boulder.glb" },
        @{ Collection = "Nebka_Bush";        Glb = "nebka_bush.glb" },
        @{ Collection = "Fuel_Cache";        Glb = "fuel_cache.glb" },
        @{ Collection = "Camp_Tent";         Glb = "camp_tent.glb" },
        @{ Collection = "Victory_Arch";      Glb = "victory_arch.glb" },
        @{ Collection = "Oasis_Palm";        Glb = "oasis_palm.glb" },
        @{ Collection = "Cairn_Landmark";    Glb = "cairn_landmark.glb" },
        @{ Collection = "Kalut_Pillar";      Glb = "kalut_pillar.glb" },
        @{ Collection = "Saxaul_Tree";       Glb = "saxaul_tree.glb" },
        @{ Collection = "Route_Post";        Glb = "route_post.glb" },
        @{ Collection = "Caravanserai_Ruin"; Glb = "caravanserai_ruin.glb" },
        @{ Collection = "Salt_Outcrop";      Glb = "salt_outcrop.glb" },
        @{ Collection = "Abandoned_Wreck";   Glb = "abandoned_wreck.glb" }
    )
    foreach ($Prop in $Props) {
        $OutGlb = Join-Path $ModelsDir $Prop.Glb
        Write-Host "Exporting collection '$($Prop.Collection)' from $DesertPropsBlend -> $OutGlb"
        & $BlenderExe --background --python-exit-code 1 $DesertPropsBlend --python $ExportScript -- --collection $Prop.Collection $OutGlb
        if ($LASTEXITCODE -ne 0) {
            throw "Failed exporting collection '$($Prop.Collection)' to $OutGlb (exit code $LASTEXITCODE)"
        }
        Copy-Item -Force $OutGlb (Join-Path $GodotModelsDir $Prop.Glb)
    }
} else {
    Write-Warning "Skipping desert_props.blend (not found at $DesertPropsBlend)"
}

Write-Host "export_all.ps1 complete."
