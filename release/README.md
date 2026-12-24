# Signing and notarizing FullBleed

Use the build prerequisites in the [main README](../README.md) on a Mac with a logged-in Finder session. Install `create-dmg` with Homebrew. The Makefile prefers the installed Blood 0.0.22 toolchain. Set `BLOOD` to an absolute path to override it.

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

1. Set `CFBundleShortVersionString` in `Info.plist` and increment `CFBundleVersion` for every new build. Keep the version in `blood/package.blood` and the server version in `blood/mcp.blood` in sync.
2. To review the layout, run `make dmg`. Open the resulting ad hoc preview under `.build/preview.*`, then eject it. Finder may prompt for automation access. Layout coordinates are in `release/dmg.sh`. The checked-in TIFF contains 1× and 2× representations. To refresh the artwork after editing the cover or `release/installer.html`, install Chrome, run `npm ci --prefix launch`, then `make dmg-art`.
3. Run `make release`. This runs tests, builds a separate app, signs it with Hardened Runtime and a secure timestamp, and sends it to Apple. After acceptance it staples the app, builds and signs the DMG, then submits and staples the DMG. It verifies both tickets, signatures, Gatekeeper assessments, the mounted app, and the Applications link. It stages the DMG and SHA-256 file in `site/downloads/` and refreshes the homepage version, links, and installed size.
4. Review the mounted disk and the website. Check the launch film size card when the installed size changes. Commit the source changes and push before creating a release. Upload the verified DMG and its matching SHA-256 file from `site/downloads/` to the GitHub release. Include these files when deploying the static site. They are intentionally ignored by Git.

## Run stages separately

- `make sign` builds the Developer ID app and the ZIP for Apple. The ZIP does not yet carry the stapled ticket. Distribute the final DMG.
- `make notarize` processes the signed app and builds, signs, notarizes, and verifies the DMG. It resumes a timed-out wait from the recorded submission ID. The default wait is 30 minutes per submission.
- `make download` verifies and stages an existing release without submitting it again.

The working directory is `.build/release/<version>-<build>/`. A new signing run refuses to overwrite it. Keep the submission JSON, hashes and any rejection logs there. For a rejected build, fix the issue and increment the build number. To check on a pending submission, run `xcrun notarytool info SUBMISSION_ID --keychain-profile PROFILE_NAME`.

Read [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) for details.
