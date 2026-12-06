"""Copies the Fab surface materials and extra models DockFlow 3D uses into assets/fab/.

The surface packs come as 2K-4K textures (up to 35 MB each); the city is seen from far above,
so they are scaled down to 1024 px, which keeps the repository and video memory small.
Every surface is also made plain: its colour variation is pulled towards the average colour and
its normal map flattened by PLAIN[name], so the ground and walls read as calm, even surfaces
instead of grain.
The packs are under the Fab Standard License: keep the repository private.

    python tools/copy_fab_materials.py [vault]
"""
import shutil
import sys
from pathlib import Path

from PIL import Image, ImageFilter, ImageStat

VAULT = Path(sys.argv[1] if len(sys.argv) > 1 else r"C:\ProgramData\Epic\EpicGamesLauncher\VaultCache\FabLibrary")
DEST = Path(__file__).resolve().parent.parent / "assets" / "fab"
SIZE = 1024

# The road kit's folder path is too long for Windows: its textures are read from the copy that
# tools/copy_fab_assets.ps1 puts in assets/fab/roads (an absolute path replaces VAULT).
ROAD_TEXTURES = str(DEST / "roads" / "Textures")
# material name -> (pack texture folder, {output name: source file})
MATERIALS = {
    "grass_flowers": ("Grass_Flowers-Tex-59fd5c23/gltf/converted/grassflowers_tex_gltf_extracted/textures",
                      {"albedo": "Scene_-_Root_baseColor.png", "normal": "Scene_-_Root_normal.png"}),
    "lawn": ("Uncut_Grass-a4d8af19/gltf/high/uncut_grass_oilop20_4k_u_extracted/Textures",
             {"albedo": "T_oiloP20_4K_B.png", "normal": "T_oiloP20_4K_N.png"}),
    "brick": ("Brick_PBR_Shader-9fe8012b/gltf/converted/brick_pbr_shader_gltf_extracted/textures",
              {"albedo": "Box_Shader1_baseColor.png", "normal": "Box_Shader1_normal.png"}),
    "stone": ("Stone_PBR_Shader-b25d7b44/gltf/converted/stone_pbr_shader_gltf_extracted/textures",
              {"albedo": "Box_Shader1_baseColor.png", "normal": "Box_Shader1_normal.png"}),
    "metal_panel": ("10_2K_Space_PBR_Textures_-_FREE-bb91cea7/gltf/converted/10_2k_space_pbr_textures_extracted/textures",
                    {"albedo": "Metalpanel_baseColor.png", "normal": "Metalpanel_normal.png"}),
    "hall_floor": ("Concrete_Floor-b62711fb/gltf/high/concrete_floor_udkncdwg__extracted/Textures",
                   {"albedo": "T_udkncdwg_4K_B.png", "normal": "T_udkncdwg_4K_N.png"}),
    "yard_concrete": ("Concrete_Floor-2b7d99f7/gltf/high/concrete_floor_uhroebug__extracted/Textures",
                      {"albedo": "T_uhroebug_4K_B.png", "normal": "T_uhroebug_4K_N.png"}),
    "asphalt": (ROAD_TEXTURES, {"albedo": "T_Street_Asphalt_BC.png", "normal": "T_Street_Asphalt_N.png"}),
    "paving": (ROAD_TEXTURES, {"albedo": "T_Street_Paving_BC.png", "normal": "T_Street_Paving_N.png"}),
}
# How much of each surface's detail is kept (1 = as in the pack): lower is plainer.
PLAIN = {"grass_flowers": 0.45, "lawn": 0.45, "brick": 0.6, "stone": 0.45, "metal_panel": 0.5,
         "hall_floor": 0.5, "yard_concrete": 0.6, "asphalt": 0.5, "paving": 0.55}
# model folder -> pack folder, copied whole
MODELS = {
    "lighthouse": "Lighthouse-42454f1c/gltf/converted/lighthouse_gltf_extracted",
    "energy_cell": "Stylized_Energy_Cell-8b6970ce/gltf/converted/stylized_energy_cell_glt_extracted",
    "emergency_light": "Emergency_Light-a8644426/gltf/converted/emergency_light_gltf_extracted",
    "bushes": "Trees_and_bush_Pack_LOWPOLY-56107089/gltf/converted/trees_and_bush_pack_lowp_extracted",
}
MODEL_TEXTURE_SIZE = 1024  # model textures above this are scaled down in place (same name and format)


def plain(image: Image.Image, kind: str, keep: float) -> Image.Image:
    """Softens a texture: a light blur, then its variation scaled by keep around a flat value."""
    if keep >= 1.0:
        return image
    image = image.filter(ImageFilter.GaussianBlur(1.2))
    if kind == "normal":
        flat = Image.new(image.mode, image.size, (128, 128, 255, 255)[: len(image.getbands())])
    else:
        mean = tuple(int(v) for v in ImageStat.Stat(image).mean)
        flat = Image.new(image.mode, image.size, mean)
    return Image.blend(flat, image, keep)


def main() -> None:
    for name, (folder, files) in MATERIALS.items():
        out = DEST / "materials" / name
        out.mkdir(parents=True, exist_ok=True)
        for kind, file in files.items():
            src = VAULT / folder / file
            if not src.exists():
                print(f"missing {src}")
                continue
            image = Image.open(src)
            image = image.convert("RGBA" if image.mode in ("RGBA", "LA") else "RGB")
            image.thumbnail((SIZE, SIZE), Image.LANCZOS)
            image = plain(image, kind, PLAIN.get(name, 1.0))
            image.save(out / f"{kind}.png", optimize=True)
            print(f"{name}/{kind}.png {image.size}")
    for name, folder in MODELS.items():
        src = VAULT / folder
        if not src.exists():
            print(f"missing {src}")
            continue
        out = DEST / name
        for path in src.rglob("*"):
            if path.is_file() and path.name != "metadata" and not path.name.startswith("thumbnail"):
                target = out / path.relative_to(src)
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, target)
                if target.suffix.lower() in (".png", ".jpg", ".jpeg"):
                    image = Image.open(target)
                    if max(image.size) > MODEL_TEXTURE_SIZE:
                        image.thumbnail((MODEL_TEXTURE_SIZE, MODEL_TEXTURE_SIZE), Image.LANCZOS)
                        image.save(target, optimize=True) if target.suffix.lower() == ".png" else image.convert("RGB").save(target, quality=90)
        print(f"copied {name}")


if __name__ == "__main__":
    main()
