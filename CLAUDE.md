# CLAUDE.md

TheRightMac: a macOS Finder Sync extension that adds a customizable right-click menu, plus a SwiftUI host app for settings. macOS 13+, Swift 5 mode, no third-party dependencies except Sparkle.

## Layout

- `project.yml` is the source of truth for the Xcode project (XcodeGen). Edit it, then run `xcodegen generate`; never hand-edit `TheRightMac.xcodeproj`.
- `Shared/`: compiled into **both** targets. `MenuAction.swift` (action catalog: titles, icons, templates, app bundle IDs), `MenuConfig.swift` (menu tree model, JSON persistence, migrations), `MenuBuilder.swift` (builds the `NSMenu`, icon rendering), `Localization.swift` (`Loc.s`).
- `FinderExtension/FinderSync.swift`: menu entry point and every action handler. `FinderExtension/Templates/`: blank Office files (`Blank-en.xlsx` is the English-sheet-name variant).
- `App/InstallLocation.swift`: on launch (Release builds only), offers to copy the app into /Applications via an open panel if it runs from elsewhere (Downloads, a mounted DMG, translocation).
- `App/`: settings window (`SettingsView`, `MenuOutlineView` = NSOutlineView tree editor), `MenuConfigModel` (tree edit ops), `Updater.swift` (Sparkle, GitHub build only).
- `Tools/release.sh`: build → sign → notarize → staple → zip + DMG → `appcast.xml`. `Tools/make_icon.swift` regenerates `App/AppIcon.icon`.

## Rules

- **Comments are in Turkish**, matching the existing code.
- **Every user-visible string goes through `Loc.s("Türkçe", "English")`**, in both the app and the extension. Never hard-code one language.
- **`MenuAction` raw values are persisted** in users' settings: never rename a case; add new cases at the **end** of the enum. New actions are not added to existing menus automatically; they appear under Settings ▸ Ekle. To add one to everyone's menu, put it in `MenuConfig.default` and add a one-time migration in `normalized()` gated on `version` (see the v2 Kes/Yapıştır migration), then bump `currentVersion`.
- Settings live in the App Group container (`<TEAM_ID>.local.therightmac/menu.json`); the extension re-reads it on every menu open. Decoding is deliberately lenient. Keep new fields optional with defaults.
- File operations must never overwrite: write with `.withoutOverwriting` / pick a numbered name (`"name 2.ext"`).
- **Do not change** the bundle ID (`com.oguzkaragoz.therightmac`), `SUFeedURL`, or `SPARKLE_PUBLIC_KEY` in `project.yml`: installed copies would stop receiving updates.
- Never commit `build/`, `dist/`, `.p12`/`.p8` files or exported Sparkle keys.

## Build and install locally

```bash
xcodegen generate
xcodebuild -project TheRightMac.xcodeproj -scheme TheRightMac -configuration Release -derivedDataPath build/dd build
pluginkit -r build/dd/Build/Products/Release/TheRightMac.app/Contents/PlugIns/FinderExtension.appex
rm -rf /Applications/TheRightMac.app && mv build/dd/Build/Products/Release/TheRightMac.app /Applications/
pluginkit -e use -i com.oguzkaragoz.therightmac.FinderExtension
```

**Move, don't copy.** If a second copy of the extension (a build folder, an old test build) is registered with LaunchServices, Finder shows every menu item **twice**. Check with `pluginkit -m -A -D -v -i com.oguzkaragoz.therightmac.FinderExtension`; remove extra paths with `pluginkit -r <path>` and `killall Finder`.

There is no test target. The tree/model logic (`Shared/MenuConfig.swift`, `Shared/MenuAction.swift`, `Shared/Localization.swift`, `App/MenuConfigModel.swift`) compiles standalone with `swiftc` for quick checks. The Finder menu itself can't be driven by UI automation; verify it by hand.

## Releasing (GitHub build)

Signing identity: **Developer ID Application: Oguz Karagoz (9B6GHG6F78)**, in the login keychain. Notarization credentials: keychain profile `therightmac`. The Sparkle EdDSA private key is also in the login keychain (`generate_keys -p` prints the public key).

```bash
TEAM_ID=9B6GHG6F78 NOTARY_PROFILE=therightmac Tools/release.sh 1.2
git tag -a v1.2 -m "TheRightMac 1.2" && git push origin v1.2
gh release create v1.2 dist/* --title "TheRightMac 1.2" --notes "…"
```

- **Local releases are for when CI is off.** With `CI_RELEASE=true`, pushing the tag already makes CI build and publish the release; don't also run `gh release create`.
- The build number equals the version; Sparkle compares it, so versions must only increase.
- Every release attaches `dist/*`: the **DMG** (what people download), the **zip** (what Sparkle installs; its URL is inside `appcast.xml`), their `.sha256`, and `appcast.xml`. The appcast must be on **every** release: the app's feed is `releases/latest/download/appcast.xml`.
- Both the app (inside a zip) and the DMG are notarized; that's two Apple submissions per release.
- Tag the exact commit the release was built from.
- `.github/workflows/release.yml` does the same on a `v*` tag, but only when the repository variable `CI_RELEASE` is `true` and the `release` environment has the secrets listed at the top of that file.

### Keys and CI secrets

- **Back up the Sparkle private key.** If it's lost, existing installs can never be updated again. Export it with `build/dd/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle_private_key` (after any build has fetched Sparkle) and store it in a password manager.
- CI secrets go in the `release` environment (`gh secret set NAME --env release < file`):
  - `APPLE_TEAM_ID`: `9B6GHG6F78`
  - `MACOS_CERT_P12_BASE64` / `MACOS_CERT_PASSWORD`: export the Developer ID certificate *with its private key* from Keychain Access as .p12, then `base64 -i cert.p12`
  - `NOTARY_API_KEY_P8_BASE64` / `NOTARY_API_KEY_ID` / `NOTARY_API_ISSUER_ID`: App Store Connect → Users and Access → Integrations → Team Keys (Developer role); `base64 -i AuthKey_XXXX.p8`
  - `SPARKLE_PRIVATE_KEY`: contents of the exported `sparkle_private_key`
- Then set the repository variable `CI_RELEASE` to `true`.

## App Store (planned, not started)

The App Store build must drop Sparkle and the extension's whole-disk `temporary-exception` entitlement; file actions would then need a user-granted folder bookmark.
