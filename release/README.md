# Signing and notarizing FullBleed

Use the build prerequisites in the [main README](../README.md) on a Mac with a logged-in Finder session. Install `create-dmg` with Homebrew. The Makefile prefers the installed Blood 0.0.23 toolchain. Set `BLOOD` to an absolute path to override it.

## One-time setup

1. Check `security find-identity -v -p codesigning` for a valid **Developer ID Application** identity and private key.
2. Reuse a Keychain profile for the same team or run `xcrun notarytool store-credentials fullbleed-notary` and follow the interactive prompts.
3. To override the defaults, create `release.local.mk` in the project root. It is ignored by Git. Use just the profile name and public certificate name. Keep passwords and private keys in Keychain.

```make
NOTARY_KEYCHAIN_PROFILE := fullbleed-notary
SIGN_IDENTITY := Developer ID Application: Andrea Fomera (TU4485Z3KR)
NOTARY_TIMEOUT := 30m
```

## Prepare a release

`make sign` and `make release` use Blood’s `--strip-blame` to reduce the installed size. Runtime checks still fire, but trap messages lose the function, file and line. Local builds, tests and `make dmg` previews keep these diagnostics.

Run `make build-dist` to test the distribution binary with ad hoc signing at `.build/distribution/FullBleed.app`. It leaves the development app alone and skips Developer ID signing, notarization and publishing.

1. Set `CFBundleShortVersionString` in `Info.plist` and increment `CFBundleVersion` once for the new build. Use the same source revision and build number for both Apple silicon and Intel. Keep the version in `blood/package.blood` and the server version in `blood/mcp.blood` in sync.
2. To review the layout, run `make dmg`. Open the resulting ad hoc preview under `.build/preview.*`, then eject it. Finder may prompt for automation access. Layout coordinates are in `release/dmg.sh`. The checked-in TIFF contains 1× and 2× representations. To refresh the artwork after editing the cover or `release/installer.html`, install Chrome, run `npm ci --prefix launch`, then `make dmg-art`.
3. Run `make release`. This runs tests, builds a separate app, signs it with Hardened Runtime and a secure timestamp, and sends it to Apple. After acceptance it staples the app, builds and signs the DMG, then submits and staples the DMG. It verifies both tickets, signatures, Gatekeeper assessments, the mounted app, and the Applications link. It stages the versioned DMG and SHA-256 file in `site/downloads/` and refreshes the homepage version and installed size.
4. Review the mounted disk and the website. Check the [launch film](../launch/README.md) size card when the installed size changes. Commit the source changes and the generated versioned `.dmg.sha256` file, then push before creating a release. The DMGs stay out of Git.
5. From `.build/release/<version>-<build>/`, upload both `FullBleed-<version>-arm64.dmg` and `FullBleed-arm64.dmg` with their matching `.sha256` files. These are identical copies. The homepage uses [GitHub’s latest download](https://github.com/afomera/fullbleed/releases/latest/download/FullBleed-arm64.dmg), which requires the stable filename on every release. Mark the GitHub release as latest before deploying.

## Experimental Intel installer

Run `make smoke-intel` under Rosetta, then `make sign-intel` and `make notarize-intel`. The second command submits the signed app and disk image to Apple, staples both tickets, and checks the mounted installer. Rerun it to resume a pending submission.

The installer and its SHA-256 file are in `.build/release/<version>-<build>-x86_64/`. Attach `FullBleed-<version>-x86_64-experimental.dmg` and its matching `.sha256` to the appropriate GitHub release only when ready. These commands leave the Apple silicon downloads and website alone.

## Deploy the website

On macOS with Node 22 or later, run `make site-deploy` from the project root. This publishes the `fullbleed` Worker at `https://fullbleed.app`. For first-time authentication, use `npx --yes wrangler@4.133.0 login`.

Run `make site` to stage the same files under `.build/site/` without deploying. The build checks both download links, the version labels, the committed checksum, the disk image signature and its notarization ticket. When the local DMG is missing, the GitHub CLI downloads the matching release asset into staging. Use `gh auth login` if needed. `make site-deploy` also checks that the public latest download matches the verified DMG byte for byte. The current versioned URL remains available on Cloudflare. Older versioned URLs redirect to the corresponding GitHub releases.

Cloudflare serves the pages and downloads as static assets. The Worker handles byte ranges for MP4 playback and seeking using the video sizes generated during staging. Run `CHECK_URL=https://fullbleed.app/ node launch/check-site.mjs` with Chrome and the launch dependencies installed to test the live films.

The social preview is a checked-in 1200 × 630 PNG. After changing the homepage headline, cover or fonts, run `npm ci --prefix launch` and `make site-card` with Chrome installed. Review `site/assets/fullbleed.png` and the Open Graph and X tags on all four pages before deploying.

## Run stages separately

- `make sign` builds the Developer ID app and the ZIP for Apple. The ZIP does not yet carry the stapled ticket. Distribute the final DMG.
- `make notarize` processes the signed app and builds, signs, notarizes, and verifies the DMG. It resumes a timed-out wait from the recorded submission ID. The default wait is 30 minutes per submission.
- `make download` verifies and stages an existing release without submitting it again.

The working directory is `.build/release/<version>-<build>/`. A new signing run refuses to overwrite it. Keep the submission JSON, hashes and any rejection logs there. For a rejected build, fix the issue and increment the build number. To check on a pending submission, run `xcrun notarytool info SUBMISSION_ID --keychain-profile PROFILE_NAME`.

Read [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) for details.
