"""Package the supplied artwork as a native macOS icon."""
from pathlib import Path
import shutil
import subprocess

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

# Let macOS apply the icon mask itself. A square, opaque .icns alone is
# displayed as a smaller tile on a white backing by recent Dock versions.
out = build / "icon-output"
out.mkdir(exist_ok=True)
subprocess.run(["xcrun", "actool", icon, "--compile", out, "--platform", "macosx",
                "--minimum-deployment-target", "15.0", "--app-icon", "FullBleed",
                "--output-partial-info-plist", out / "Icon.plist", "--target-device", "mac",
                "--optimization", "space", "--output-format", "human-readable-text",
                "--warnings", "--errors"], check=True)
