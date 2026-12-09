# macOS Export: Signing & Notarization

To ship outside the Mac App Store (itch.io, Steam, etc.) without Gatekeeper warnings, sign the build with a **Developer ID Application** certificate and notarize it with Apple.

Reference: [Godot docs – Exporting for macOS](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html)

## 1. One-time setup

- **Xcode**: Install it, open it once, and accept the license.
- **Certificate**: In the [Apple Developer Portal](https://developer.apple.com/) go to Certificates → **+** → **Developer ID Application**. Don't pick "Apple Development" or "Mac App Distribution."
  - To make the CSR, open Keychain Access → Certificate Assistant → *Request a Certificate From a Certificate Authority*.
  - Download the `.cer` and double-click it to install.
- **App-specific password**: At [account.apple.com](https://account.apple.com), go to Sign-In and Security → App-Specific Passwords. Save the `xxxx-xxxx-xxxx-xxxx` code.
- **Team ID**: Find it under Membership Details in the Developer Portal.

To find your signing identity:

```bash
security find-identity -v -p codesigning
```

## 2. Export preset (Project → Export → macOS)

| Section | Field | Value |
|---|---|---|
| Application | Bundle Identifier | `com.yourname.yourgame` |
| Code Signing | Codesign | Xcode codesign |
| Code Signing | Identity | `Developer ID Application: Your Name (TEAMID)` or its hash |
| Entitlements | Debugging | **Off** (notarization rejects builds with it on) |
| Notarization | Notarization | Xcode notarytool |
| Notarization | Apple ID Name | Developer account email |
| Notarization | Apple ID Password | App-specific password |
| Notarization | Apple Team ID | 10-character Team ID |

> ⚠️ Don't commit credentials. `export_credentials.cfg` (in `.godot/`) holds the password, so keep `.godot/` in `.gitignore`.

## 3. Export & staple

1. Click **Export Project**, uncheck **Export With Debug**, and save as `.zip` or `.dmg`.
2. Godot signs the build and submits it for notarization, which takes about 2–15 minutes.
3. Once Apple approves it, staple the ticket so the build verifies offline:

unzip by double clicking on the .zip in finder. You should see a .app come out of it.
```bash
xcrun stapler staple "YourGame.app"
```
Rezipe the .app after you've run the staple command on it. Right click --> Compress.

To check the status of a submission:

```bash
xcrun notarytool history --apple-id you@example.com --team-id TEAMID
```

## Troubleshooting

- Fetch the rejection log with `xcrun notarytool log <submission-id> --apple-id ... --team-id ...`
- Third-party GDExtensions or native libraries may need to be signed separately.
