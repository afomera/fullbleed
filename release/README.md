# Signing and notarizing FullBleed

Use the build prerequisites in the [main README](../README.md) on a Mac. The Makefile prefers the installed Blood 0.0.27 toolchain. Set `BLOOD` to an absolute path to override it.

Set up the packaging tools once per build directory. These tools write the disk image layout directly, without opening Finder windows or requesting automation access.

```sh
python3 -m venv .build/dmg-tools
.build/dmg-tools/bin/python -m pip install --only-binary=:all: dmgbuild==2.0.0 ds-store==1.3.4 mac-alias==2.2.4
```

## One-time setup

1. Check `security find-identity -v -p codesigning` for a valid **Developer ID Application** identity and private key.
2. Reuse a Keychain profile for the same team or run `xcrun notarytool store-credentials fullbleed-notary` and follow the interactive prompts.
3. To override the defaults, create `release.local.mk` in the project root. It is ignored by Git. Use just the profile name and public certificate name. Keep passwords and private keys in Keychain.

```make
NOTARY_KEYCHAIN_PROFILE := fullbleed-notary
SIGN_IDENTITY := Developer ID Application: Andrea Fomera (TU4485Z3KR)
NOTARY_TIMEOUT := 30m
```

## Prepare a beta

Keep the short version numeric in `Info.plist` and increment the build once for both Macs. Set `FullBleedPrerelease` to the next beta (e.g. `beta.5`), update the Finder display name and info string, and use the full version (e.g. `0.5.0-beta.5`) in `blood/package.blood`, `blood/mcp.blood` and the notes filename. For stable builds remove all three beta-specific plist entries and the version suffix, then increment the build.

Run the Mac tests and signing steps below. With a beta suffix, staging skips website changes and stable aliases. The website continues to use the version printed on the stable homepage.

On a Debian 13 build host for each Linux architecture, run `make linux-package` with the [Linux prerequisites](../linux/README.md), `patchelf` and `dpkg-deb`. Use the wgpu-native version and SHA-256 checks in `linux/Dockerfile`. The target builds a generic CPU binary, packages the graphics library alongside it, then checks the runtime path and MCP version in both extracted packages. Copy the files from `.build/linux/release/` back to the Mac under `.build/linux/release/` for ARM64 and `.build/linux-amd64/release/` for x86_64.

Run `make beta-assets` to collect the two DMGs, four Linux packages, checksums and detached Linux archive signatures. The Mac signing host needs the private key at `~/.config/fullbleed-release/linux-update.pem` or `FULLBLEED_LINUX_SIGNING_KEY`. Back up the key securely outside Git. Installed clients pin the public key in `linux/update_linux.blood`. This step is local. After approval, push the intended revision and its beta tag, then create a GitHub **pre-release** from the repository root using Bash.

```bash
source release/version.sh
read_version Info.plist && [[ -n $channel ]] &&
  gh release create "v$release_id" --verify-tag --prerelease --latest=false \
    --title "FullBleed $label" --notes-file "release/notes/$release_id.md" \
    ".build/release/$release_id-$build/assets/FullBleed-$release_id-"*
```

Leave the stable website and latest release unchanged.

## Prepare a stable release

`make sign` and `make release` use Blood’s `--strip-blame` to reduce the installed size. Runtime checks still fire, but trap messages lose the function, file and line. Local builds, tests and `make dmg` previews keep these diagnostics.

Run `make build-dist` to test the distribution binary with ad hoc signing at `.build/distribution/FullBleed.app`. It leaves the development app alone and skips Developer ID signing, notarization and publishing.

1. Set `CFBundleShortVersionString` in `Info.plist` and increment `CFBundleVersion` once for the new build. Use the same source revision and build number for both Apple silicon and Intel. Keep the version in `blood/package.blood` and the server version in `blood/mcp.blood` in sync.
2. Run `make dmg` to generate an ad hoc preview under `.build/preview.*`. Layout coordinates are in `release/dmg-settings.py`. The checked-in TIFF contains 1× and 2× representations. To refresh the artwork after editing the cover or `release/installer.html`, install Chrome, run `npm ci --prefix launch`, then `make dmg-art`.
3. Run `make release` for Apple silicon. For Intel, run `make smoke-intel` under Rosetta, then `make sign-intel` and `make notarize-intel`. Both releases use Hardened Runtime and a secure timestamp. Each app and its disk image are signed, submitted to Apple, stapled, and checked with Gatekeeper. Run `make notarize` or `make notarize-intel` to resume a pending submission. After resuming Apple silicon, run `make download` to stage it.
4. Verify both mounted installers and review the website. Staging copies each versioned DMG and checksum into `site/downloads/` and updates the corresponding installed size on the homepage. Check the [launch film](../launch/README.md) size card when the installed size changes.
5. Run `make linux-package` on both Linux architectures as described above. Copy the packages and checksums to the signing host, then run `make sign-linux`. Copy the four versioned Linux `.sha256` files into `site/downloads/`. Staging the Mac release also updates the homepage’s versioned Linux links and setup guide URL.
6. Run `make site` and commit the source changes and all six versioned checksums. Keep the installers out of Git. Upload both Mac filenames from each folder below, the four Linux packages, both `.tar.gz.sig` signatures, and all matching `.sha256` files to the same GitHub release.

| Folder under `.build/release/` | Versioned installer | Stable download |
| --- | --- | --- |
| `<version>-<build>/` | `FullBleed-<version>-arm64.dmg` | `FullBleed-arm64.dmg` |
| `<version>-<build>-x86_64/` | `FullBleed-<version>-x86_64.dmg` | `FullBleed-x86_64.dmg` |

The stable downloads are identical copies of their respective installers. Both are required for the homepage’s GitHub latest links. Mark the release as latest before deploying.

Linux links use the tagged release and the filenames `FullBleed-<version>-linux-<arch>.deb` and `FullBleed-<version>-linux-<arch>.tar.gz`. Deployment checks the live downloads against the committed checksums before uploading the site.

## Deploy the website

On macOS with Node 22 or later, run `make site-deploy` from the project root. This publishes the `fullbleed` Worker at `https://fullbleed.app`. For first-time authentication, use `npx --yes wrangler@4.133.0 login`.

Run `make site` to stage the same files under `.build/site/` without deploying. The build checks both sets of download links, the version labels, and each installer’s committed checksum, signature and notarization ticket. When the local DMG is missing, the GitHub CLI downloads the matching release asset into staging. Use `gh auth login` if needed. `make site-deploy` also checks that each public latest download matches its verified DMG byte for byte. Both current versioned URLs remain available on Cloudflare. Older versioned URLs redirect to the corresponding GitHub releases.

Cloudflare serves the pages and downloads as static assets. The Worker handles byte ranges for MP4 playback and seeking using the video sizes generated during staging. Run `CHECK_URL=https://fullbleed.app/ node launch/check-site.mjs` with Chrome and the launch dependencies installed to test the live films.

The social preview is a checked-in 1200 × 630 PNG. After changing the homepage headline, cover or fonts, run `npm ci --prefix launch` and `make site-card` with Chrome installed. Review `site/assets/fullbleed.png` and the Open Graph and X tags on all four pages before deploying.

## Run stages separately

- `make sign` builds the Developer ID app and the ZIP for Apple. The ZIP does not yet carry the stapled ticket. Distribute the final DMG.
- `make notarize` processes the signed app and builds, signs, notarizes, and verifies the DMG. It resumes a timed-out wait from the recorded submission ID. The default wait is 30 minutes per submission.
- `make download` verifies and stages an existing release without submitting it again.

The working directory is `.build/release/<version>-<build>/`. A new signing run refuses to overwrite it. Keep the submission JSON, hashes and any rejection logs there. For a rejected build, fix the issue and increment the build number. To check on a pending submission, run `xcrun notarytool info SUBMISSION_ID --keychain-profile PROFILE_NAME`.

Read [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) for details.
