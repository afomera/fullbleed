"""Package the supplied artwork as a native macOS icon."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

build = Path(".build")
icon = build / "FullBleed.icon"
assets = icon / "Assets"
assets.mkdir(exist_ok=True, parents=True)
shutil.copyfile("icons/icon.json", icon / "icon.json")

# Reduce grain in low-contrast regions before quantizing. Dithering adds
# noise that survives Apple's resampling into every size of the catalog.
subprocess.run(["magick", "fullbleed-icon.png", "-colorspace", "sRGB", "-resize",
                "1024x1024", "-selective-blur", "0x3+6%", "-depth", "8",
                "-strip", "-dither", "None", "-colors", "48", "-define",
                "png:compression-level=9", "PNG8:" + str(assets / "Artwork.png")], check=True)

def compile_icon(source, output):
    subprocess.run(["xcrun", "actool", source, "--compile", output, "--platform", "macosx",
                    "--minimum-deployment-target", "15.0", "--app-icon", "FullBleed",
                    "--standalone-icon-behavior", "all",
                    "--output-partial-info-plist", output / "Icon.plist", "--target-device", "mac",
                    "--optimization", "space", "--output-format", "human-readable-text",
                    "--warnings", "--errors"], check=True)


# Use Apple's rendered mask and shadow at every size. A direct .icon catalog
# also embeds a redundant 1024pt @1x image alongside the 512pt @2x rendition.
out = build / "icon-output"
out.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=build) as temp:
    root = Path(temp).resolve()
    compile_icon(icon.resolve(), root)
    rendered = root / "Rendered.iconset"
    subprocess.run(["iconutil", "-c", "iconset", "-o", rendered, root / "FullBleed.icns"], check=True)
    catalog = root / "Assets.xcassets"
    appicon = catalog / "FullBleed.appiconset"
    appicon.mkdir(parents=True)
    info = {"author": "xcode", "version": 1}
    (catalog / "Contents.json").write_text(json.dumps({"info": info}))
    images = []
    for points in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            size = f"{points}x{points}"
            name = f"icon_{size}" + ("@2x" if scale == 2 else "") + ".png"
            if points * scale <= 128:
                shutil.copyfile(rendered / name, appicon / name)
            else:
                # Retain partial transparency on the rounded edges.
                subprocess.run(["magick", rendered / name, "-strip", "-dither", "None",
                                "-colors", "256", "-depth", "8", appicon / name], check=True)
            images.append(dict(idiom="mac", filename=name, size=size, scale=f"{scale}x"))
    (appicon / "Contents.json").write_text(json.dumps(dict(info=info, images=images)))
    compile_icon(catalog, out.resolve())
    subprocess.run(["assetutil", "--validate-file", out / "Assets.car"], check=True)
