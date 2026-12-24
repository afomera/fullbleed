"""Collect local license notices from Cargo's locked dependency tree."""
import json
from pathlib import Path
import subprocess
import sys

output = Path(sys.argv[1])
manifest = Path(__file__).with_name("Cargo.toml")
args = ["--manifest-path", str(manifest), "--locked", "--offline"]
packages = json.loads(subprocess.check_output(
    ["cargo", "metadata", "--format-version", "1", "--all-features", *args]))["packages"]
seen = set()
with output.open("w") as out:
    for pkg in packages:
        if not pkg["source"]:
            continue
        root = Path(pkg["manifest_path"]).parent
        print(pkg["name"], pkg["version"], pkg["license"], pkg["repository"] or "", file=out)
        for path in sorted(root.iterdir()) + sorted(root.glob("fonts/*/OFL.txt")):
            if path.is_file() and path.name.upper().startswith(("LICENSE", "COPYING", "NOTICE", "OFL.")):
                text = path.read_text(errors="replace")
                if text not in seen:
                    print(text, file=out)
                    seen.add(text)
    print("\nSyntax definitions\n", file=out, flush=True)
    subprocess.run(["cargo", "run", "--release", "--example", "credits",
                    "--target-dir", ".build/extras", *args], check=True, stdout=out)
