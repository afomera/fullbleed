#!/bin/sh
set -eu

# Stage pkg/ui as a workspace member for FullBleed's desktop patches.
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
cp linux/bidi.c linux/images.c linux/appearance.c linux/print.c linux/accessibility.c linux/x11_ime.c "$workspace/app/"
cp blood/generated/syntax/rules.h blood/generated/syntax/tables.c "$workspace/app/"
sh linux/palette.sh > "$workspace/app/palette.blood"
python3 linux/badges.py > "$workspace/app/badge_art.blood"
{
    printf 'namespace fullbleed\npriv fn launch_art() -> str {"'
    base64 <linux/fullbleed.png | tr -d '\n'
    printf '"}\n'
} > "$workspace/app/launch_art.blood"
cd "$workspace"
pixbuf=$(pkg-config --cflags-only-I gdk-pixbuf-2.0 gio-2.0 atk atk-bridge-2.0)
includes=$(printf '%s\n' "$pixbuf" | awk '{ for(i=1;i<=NF;i++) printf "\"%s\",", $i }')
cat > app/package.blood <<END
Package {
    name: "fullbleed"
    entry: "fullbleed.main"
    ffi: .Some { value: Ffi {
        symbols: ["fb_rx_*", "fb_syntax", "fb_picture_*", "fb_desktop_*", "unsetenv"]
        linux: Link {
            c_sources: ["tables.c","bidi.c","images.c","appearance.c","print.c","accessibility.c","x11_ime.c"]
            c_flags: [$includes]
            libs: ["fribidi","lzma","gdk_pixbuf-2.0","gobject-2.0","glib-2.0","gio-2.0","dl","atk-bridge-2.0","atk-1.0"]
        }
    }}
    deps: [Dep { name: "motion" }, Dep { name: "ui", allow_ffi: true }, Dep { name: "ui.doc" }, Dep { name: "ui.tokens" }, Dep { name: "yaml" }, Dep { name: "regex" }]
}
END
cat > workspace.blood <<'END'
Workspace {
    toolchain: "0.0.27"
    members: ["pkg/abi","pkg/color","pkg/gpu","pkg/motion","pkg/yaml","pkg/regex","pkg/ui/authority","pkg/ui/doc",
        "pkg/ui/handoff","pkg/ui/render_plan","pkg/ui/tokens","pkg/ui","app"]
}
END

# Keep desktop input support local to the generated host.
if ! cmp -s workspace.blood staged.workspace || ! cmp -s ../fetch/package.lock staged.lock ||
   ! cmp -s ../../../linux/stage.sh staged.sh ||
   ! cmp -s ../../../linux/desktop_input.patch staged.patch ||
   ! cmp -s ../../../linux/activation.patch staged.activation ||
   ! cmp -s ../../../linux/window_frame.patch staged.frame ||
   ! cmp -s ../../../linux/fractional.patch staged.fractional ||
   ! cmp -s ../../../linux/image_filter.patch staged.filter ||
   ! cmp -s ../../../linux/wheel.patch staged.wheel ||
   ! cmp -s ../../../linux/bidi.patch staged.bidi ||
   ! cmp -s ../../../linux/font_fallback.patch staged.fonts ||
   ! cmp -s ../../../linux/text_fragment.patch staged.fragment ||
   ! cmp -s ../../../linux/clipboard.patch staged.clipboard ||
   ! cmp -s ../../../linux/surrounding.patch staged.surrounding ||
   ! cmp -s ../../../linux/x11_ime.patch staged.ime; then
    rm -rf pkg
    awk -F'"' '/hash: "blake3:/ {sub(/^blake3:/,"",$2); hash=$2} /path: "pkg\// {print hash,$2}' ../fetch/package.lock |
    while read -r hash dir; do
        case "$dir" in
            pkg/abi|pkg/color|pkg/gpu|pkg/motion|pkg/yaml|pkg/regex|pkg/ui|pkg/ui/authority|pkg/ui/doc|pkg/ui/handoff|pkg/ui/render_plan|pkg/ui/tokens) ;;
            *) continue ;;
        esac
        mkdir -p "$dir"
        cp -R "$cache/$hash/." "$dir/"
    done
    # Only FullBleed's tests are in scope. Some upstream tests depend
    # on an extra 'verify' package outside the application's lockfile.
    sed -i '/test_deps: .*"verify"/d' pkg/ui/package.blood
    # Both motion suites share helpers from slab_motion_tests.
    rm -f pkg/ui/slab_motion_tests.blood pkg/ui/slab/motion_tests.blood pkg/ui/phase0_contract_tests.blood
    (cd ../../.. && git apply --directory=.build/linux/native linux/desktop_input.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/activation.patch)
    cp ../../../linux/activation.patch staged.activation
    (cd ../../.. && git apply --directory=.build/linux/native linux/window_frame.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/x11_ime.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/text_fragment.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/surrounding.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/clipboard.patch)
    cp ../../../linux/surrounding.patch staged.surrounding
    cp ../../../linux/clipboard.patch staged.clipboard
    (cd ../../.. && git apply --directory=.build/linux/native linux/font_fallback.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/fractional.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/image_filter.patch linux/wheel.patch)
    (cd ../../.. && git apply --directory=.build/linux/native linux/bidi.patch)
    cp ../../../linux/bidi.patch staged.bidi
    cp ../../../linux/image_filter.patch staged.filter
    cp ../../../linux/wheel.patch staged.wheel
    cp ../../../linux/fractional.patch staged.fractional
    cp ../../../linux/font_fallback.patch staged.fonts
    cp ../../../linux/text_fragment.patch staged.fragment
    cp ../../../linux/x11_ime.patch staged.ime
    cp ../../../linux/window_frame.patch staged.frame
    cp ../../../linux/desktop_input.patch staged.patch
    cp ../fetch/package.lock staged.lock
    cp workspace.blood staged.workspace
    cp ../../../linux/stage.sh staged.sh
fi
cp ../../../linux/bidi.h ../../../linux/font_fallback.h ../../../linux/paste.h ../../../linux/surrounding.h pkg/ui/linux/
sh ../../../linux/ime.sh
