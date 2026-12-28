#!/bin/sh
set -eu
# Build against the locked sources in a private workspace, as on Linux.
# Only the generated copy of pkg/ui receives the Mac presentation hook.
root=$1
case "$root" in
    .build/mac-fullbleed|.build/mac-fullbleed-intel|.build/mac-fullbleed-dist|.build/mac-fullbleed-dist-intel|.build/mac-fullbleed-test|.build/mac-fullbleed-test-intel) ;;
    *) exit 1 ;;
esac
cache=${BLOOD_CACHE_DIR:-$HOME/Library/Caches/blood}/v1/pkgs
mkdir -p "$root/app/generated/syntax"
if ! cmp -s blood/package.lock "$root/staged.lock" || ! cmp -s mac/frame.patch "$root/staged.patch" ||
    ! cmp -s mac/stage.sh "$root/staged.sh" || [ ! -f "$root/pkg/ui/mac/shell_mac.m" ]; then
    (cd blood && "$BLOOD" pkg fetch)
    # Restage from scratch when the pinned dependencies or local patch change.
    rm -f "$root/staged.lock"
    rm -rf "$root/pkg"
    awk -F'"' '/hash: "blake3:/ {sub(/^blake3:/,"",$2); hash=$2} /path: "pkg\// {print hash,$2}' blood/package.lock |
    while read -r hash dir; do
        case "$dir" in
            pkg/abi|pkg/color|pkg/gpu|pkg/motion|pkg/yaml|pkg/regex|pkg/ui|pkg/ui/authority|pkg/ui/doc|pkg/ui/handoff|pkg/ui/render_plan|pkg/ui/tokens) ;;
            *) exit 1 ;;
        esac
        mkdir -p "$root/$dir"
        cp -R "$cache/$hash/." "$root/$dir/"
    done
    # Upstream's own tests require a verify package outside our lockfile.
    sed -i '' '/test_deps: .*"verify"/d' "$root/pkg/ui/package.blood" "$root/pkg/regex/package.blood"
    rm -f "$root/pkg/ui/slab_motion_tests.blood" "$root/pkg/ui/phase0_contract_tests.blood" "$root/pkg/regex/fast_lit_tests.blood" "$root/pkg/regex/regex_teddy_tests.blood"
    git apply --directory="$root" mac/frame.patch
    cp mac/frame.patch "$root/staged.patch"
    cp mac/stage.sh "$root/staged.sh"
    cp blood/package.lock "$root/staged.lock"
fi
cat > "$root/workspace.blood" <<'END'
Workspace {
    toolchain: "0.0.26"
    members: ["pkg/abi","pkg/color","pkg/gpu","pkg/motion","pkg/yaml","pkg/regex","pkg/ui/authority","pkg/ui/doc",
        "pkg/ui/handoff","pkg/ui/render_plan","pkg/ui/tokens","pkg/ui","app"]
}
END
rm -f "$root"/app/*.blood "$root"/app/*.m
cp blood/*.blood blood/*.m "$root/app/"
case "$root" in
    *-test|*-test-intel)
        cp tests/settingsprobe.blood "$root/app/"
        printf '%s\n' '#define FULLBLEED_UI_TESTS 1' '#include "../../../blood/host.m"' > "$root/app/host.m"
        ;;
esac
cp blood/generated/syntax/rules.h blood/generated/syntax/tables.c "$root/app/generated/syntax/"
sed -i '' '/toolchain:/d;s/, source: \.Blood//g;s/, allow_callbacks: \["blood_ui_live_relayout_cb"\]//' "$root/app/package.blood"
