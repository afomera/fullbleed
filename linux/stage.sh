#!/bin/sh
set -eu

# Blood 0.0.23 rejects pkg/ui's ELF inline assembly in external packages.
# Build it as a workspace member from the same verified, locked sources.
# Only the generated workspace is writable. Never patch the package cache.
root=.build/linux
workspace=$root/native
cache=${XDG_CACHE_HOME:-$HOME/.cache}/blood/v1/pkgs
mkdir -p "$root/fetch" "$workspace/app"
cp blood/package.lock "$root/fetch/"
sed '/^    ffi:/,/^    }}/d' blood/package.blood > "$root/fetch/package.blood"
(cd "$root/fetch" && "$BLOOD" pkg fetch)
cmp blood/package.lock "$root/fetch/package.lock"

rm -f "$workspace"/app/*.blood
cp "$@" linux/*.blood "$workspace/app/"
cp linux/images.c "$workspace/app/"
cp blood/generated/syntax/rules.h blood/generated/syntax/tables.c "$workspace/app/"
sh linux/palette.sh > "$workspace/app/palette.blood"
{
    printf 'namespace fullbleed\npriv fn launch_art() -> str {"'
    if [ -f site/assets/app.png ]; then base64 <site/assets/app.png | tr -d '\n'; fi
    printf '"}\n'
} > "$workspace/app/launch_art.blood"
cd "$workspace"
pixbuf=$(pkg-config --cflags-only-I gdk-pixbuf-2.0)
includes=$(printf '%s\n' "$pixbuf" | awk '{ for(i=1;i<=NF;i++) printf "\"%s\",", $i }')
cat > app/package.blood <<END
Package {
    name: "fullbleed"
    entry: "fullbleed.main"
    ffi: .Some { value: Ffi {
        symbols: ["fb_rx_*", "fb_syntax", "fb_picture_*"]
        linux: Link {
            c_sources: ["tables.c","images.c"]
            c_flags: [$includes]
            libs: ["lzma","curl","gdk_pixbuf-2.0","gobject-2.0","glib-2.0"]
        }
    }}
    deps: [Dep { name: "ui", allow_ffi: true }, Dep { name: "ui.doc" }, Dep { name: "yaml" }, Dep { name: "regex" }]
}
END
cat > workspace.blood <<'END'
Workspace {
    toolchain: "0.0.23"
    members: ["pkg/abi","pkg/yaml","pkg/regex","pkg/ui/authority","pkg/ui/doc",
        "pkg/ui/handoff","pkg/ui/render_plan","pkg/ui/tokens","pkg/ui","app"]
}
END

# Re-stage when either the package list or the lock changes.
if ! cmp -s workspace.blood staged.workspace || ! cmp -s ../fetch/package.lock staged.lock; then
    rm -rf pkg
    awk -F'"' '/hash: "blake3:/ {sub(/^blake3:/,"",$2); hash=$2} /path: "pkg\// {print hash,$2}' ../fetch/package.lock |
    while read -r hash dir; do
        case "$dir" in
            pkg/abi|pkg/yaml|pkg/regex|pkg/ui|pkg/ui/authority|pkg/ui/doc|pkg/ui/handoff|pkg/ui/render_plan|pkg/ui/tokens) ;;
            *) continue ;;
        esac
        mkdir -p "$dir"
        cp -R "$cache/$hash/." "$dir/"
    done
    # Only FullBleed's tests are in scope. Some upstream tests depend
    # on an extra 'verify' package outside the application's lockfile.
    sed -i '/test_deps: .*"verify"/d' pkg/ui/package.blood pkg/regex/package.blood
    rm -f pkg/ui/slab_motion_tests.blood pkg/ui/phase0_contract_tests.blood
    rm -f pkg/regex/fast_lit_tests.blood pkg/regex/regex_teddy_tests.blood
    cp ../fetch/package.lock staged.lock
    cp workspace.blood staged.workspace
fi
