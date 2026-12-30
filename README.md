<p align="center"><img src="docs/presentation/images/banner-en.png" alt="HiTechCloud 2FA: Two-factor codes kept encrypted on your own devices, synced between them without an account"></p>

# HiTechCloud 2FA

**English** · [Tiếng Việt](README.vi.md)

HiTechCloud 2FA is an authenticator app for Android, iOS, HarmonyOS, Windows, macOS and Linux. Codes stay on your device in an encrypted vault and no account is needed. To use several devices, scan one QR code and they keep each other in sync over Wi-Fi, through a relay you host, or through your own cloud storage. The interface comes in 16 languages.

**Showcase**: [features, flow, components](docs/presentation/SHOWCASE.md) · **Overview deck**: [PowerPoint](docs/presentation/2fa-en.pptx), [PDF](docs/presentation/2fa-en.pdf) · **Catalogue** (Vietnamese): [PDF](docs/presentation/2fa-catalog-vi.pdf)

<p align="center"><img src="docs/presentation/images/features-en.png" alt="What you can do with it: Five code types; Pair by QR; Three ways to sync; Automatic backups; Recovery shares; App protection"></p>

<p align="center">
<img src="docs/images/danh-sach.png" width="32%" alt="Account list with current and next code">
<img src="docs/images/luoi.png" width="32%" alt="Grid layout, dark theme">
<img src="docs/images/ket-noi.png" width="32%" alt="Pair a device by QR or typed code">
<img src="docs/images/so-ma.png" width="32%" alt="Compare six digits before approving">
<img src="docs/images/kiem-tra.png" width="32%" alt="Security check of the vault">
<img src="docs/images/may-tinh-sang.png" width="32%" alt="Desktop app, grid layout">
</p>

## How it works

<p align="center"><img src="docs/presentation/images/flow-en.png" alt="Host shows a QR code → New device joins → Both compare 6 digits → Both approve"></p>

## Features

| | |
| --- | --- |
| **Codes** | TOTP, HOTP, Steam Guard, mOTP, Yandex Key. Preview of the next code, tap to copy, full-screen view, time correction when the clock is wrong, and a check of the code before you save |
| **Quick codes** | Pinned and most-used accounts in the Windows and Linux tray, the Mac menu bar, an Android home screen widget and the app icon menu on Android and iOS. One tap copies the code, a swipe copies the next one. Ctrl K finds accounts, pages and settings |
| **Browser extension** | Chrome, Edge, Brave, Opera, Firefox. Fills a code into a website with one click or Alt Shift F, and adds an account from a QR code on the page. Secret keys never leave the app. [How to install](docs/TIEN-ICH-TRINH-DUYET.md) (Vietnamese) |
| **On a computer** | Keeps running in the Windows and Linux tray and the Mac menu bar. Opens from anywhere with Ctrl Shift F2 (Windows) or ⌥⌘2 (Mac). Drop QR code pictures and backup files onto the window, or scan a code shown on the screen. Wide windows get a detail pane. Windows updates itself |
| **Pairing** | An installed device shows a QR code; the new one scans it or types a 14-character code. Merge both devices, or send only a few accounts. Works over Wi-Fi, over Bluetooth when there is no network, or over the Internet with a relay server. Android phones can tap to pair with NFC. Pairing by QR code adds ML-KEM-768 to the session key, so recorded traffic stays safe from quantum computers |
| **Sync** | An edit on one device appears on the others. Three ways: a computer as a station on the local network, [your own relay](docs/MAY-CHU-KET-NOI.md), or cloud storage |
| **Cloud storage** | WebDAV (Nextcloud, ownCloud, Koofr, pCloud, Synology), S3 (AWS, Cloudflare R2, Backblaze B2, Wasabi, MinIO), Google Drive, OneDrive, Dropbox, a folder on a computer |
| **Import** | Google Authenticator, Aegis, 2FAS, Ente Auth, Bitwarden, Proton, LastPass, 1Password, KeePass, Enpass, Keeper, Dashlane, Apple Passwords and others. Exports back to Google Authenticator, Aegis, 2FAS, Bitwarden, Stratum and andOTP |
| **Backup** | Automatic password-protected backups on the schedule you choose, with a second copy in another folder. Look inside a backup and restore single accounts. A printable emergency sheet, and a backup password split into shares that fit on NFC tags |
| **Lending codes** | Give someone the codes for the next 5 to 60 minutes without giving them the key |
| **Protection** | Password, fingerprint, face, auto lock, locks with the computer, screenshot blocking, hidden accounts, one tap to mask every code, wipe after 10 wrong attempts, security check, leaked-password check, activity log |
| **Convenience** | Three list styles, search without accents, labels with colours and icons, pins, grouping, multi-select, merging duplicates, icons for 634 services, a directory of 205 services showing where to turn on 2FA, recovery codes, password, passphrase, PIN and username generator, code check, statistics, 16 languages, custom accent colour, high contrast, pure black theme, five app icons, keyboard shortcuts |

Google Drive, OneDrive and Dropbox work only in builds that include a [registration code](docs/OAUTH.md) from each provider.

## Download

One install file per system. Older versions and the `SHA256SUMS` checksums are on the [Releases](https://github.com/hitechcloudvn/2fa/releases) page.

| System | File | Note |
| --- | --- | --- |
| Android 7 or later | [`hitechcloud-2fa-android.apk`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-android.apk) | One file for every phone |
| Windows 10, 11 | [`hitechcloud-2fa-windows-setup.exe`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-windows-setup.exe) | Double-click to install, no administrator rights needed. Not signed, so Windows asks for confirmation |
| macOS 12 or later | [`hitechcloud-2fa-macos.dmg`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-macos.dmg) | Drag into Applications. Not notarised: allow the first start in System Settings, Privacy & Security |
| Linux x64 | [`hitechcloud-2fa-linux-x64.deb`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-linux-x64.deb) | Debian, Ubuntu, Mint. For other distributions see the [user guide](docs/HUONG-DAN.md#cài-trên-linux) (Vietnamese) |
| iOS 15 or later | [`hitechcloud-2fa-ios-unsigned.ipa`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-ios-unsigned.ipa) | Not signed: sign it with ESign or a similar tool, then install. See the [user guide](docs/HUONG-DAN.md#cài-tệp-ipa-lên-iphone) (Vietnamese) |
| Browser on a computer | [`hitechcloud-2fa-tien-ich-trinh-duyet.zip`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-tien-ich-trinh-duyet.zip) | Already included on Windows and Linux. Install by [these steps](docs/TIEN-ICH-TRINH-DUYET.md) (Vietnamese) |
| HarmonyOS | [Build it yourself](docs/HARMONYOS.md) | The code is written but has never been compiled |

## Run from source

You need [Flutter 3.47](https://docs.flutter.dev/get-started/install).

```bash
flutter pub get
```

```bash
flutter run
```

## Code layout

| Folder | Content |
| --- | --- |
| `packages/authcore` | Pure Dart core: code generation, import and export, encryption, pairing, sync |
| `packages/relay` | Relay server. The app also uses it so that two devices can meet on a local network |
| `lib/src/data` | Vault, settings, backups, sync |
| `lib/src/platform` | Code that depends on the operating system |
| `lib/src/ui` | Interface |
| `extension` | Browser extension |
| `ohos` | HarmonyOS part |

## Documentation

These documents are in Vietnamese.

- [Document set for 1.6.0](docs/vi/README.md): introduction, user guide, technical guide, printable [handbook](docs/presentation/2fa-so-tay-ky-thuat-vi.pdf)
- [User guide](docs/HUONG-DAN.md)
- [Browser extension](docs/TIEN-ICH-TRINH-DUYET.md)
- [Security design and limits](docs/BAO-MAT.md)
- [Relay server](docs/MAY-CHU-KET-NOI.md)
- [Registering cloud storage providers](docs/OAUTH.md)
- [Build and release](docs/PHAT-HANH.md), [HarmonyOS](docs/HARMONYOS.md)
- Detailed Vietnamese presentation: [PowerPoint](docs/presentation/2fa-day-du-vi.pptx), [PDF](docs/presentation/2fa-day-du-vi.pdf), older version [PowerPoint](docs/HiTechCloud-2FA.pptx), [PDF](docs/HiTechCloud-2FA.pdf), [showcase page](docs/showcase.html)

## Status

The current version is 1.6.0. Bluetooth and NFC were tested with simulated devices and not yet fully on real ones. These are not included:

- Listings in the app and browser extension stores, code signing for Windows and macOS. They need developer accounts.
- One-tap sign-in to HiTechCloud services, which needs support on the server side.
- Passkeys (FIDO2) and a watch app.
- NFC on iPhone, which needs a paid developer account. A Linux computer can pair over Bluetooth by scanning another device's code, but other devices cannot find it.

## Licence

[MIT + NO CLAUDE License (MITNC-1.0)](LICENSE), © 2026 HiTechCloud. SPDX identifier: `LicenseRef-MITNC-1.0`.

- Anyone may use, change, distribute and sell it as under the MIT licence, as long as the copyright notice and the full licence stay in place.
- **Except** Anthropic, PBC, its affiliates, and people or systems working for them (including Claude, Claude Code and ClaudeBot): no rights are granted, and all text and data mining rights against them are reserved.
- Independent users may still use the tools they choose for their own work (section 2c).

The source is public, but this is not an open source licence by the OSI definition. This summary does not replace the full text.

Third-party parts keep their own licences: the [Be Vietnam Pro](assets/fonts/OFL.txt) font under SIL OFL 1.1, Flutter and the bundled packages under theirs. The full list is in the app under Settings.

## Project documents

[License](LICENSE) · [Security policy](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Support](SUPPORT.md) · [Changelog](CHANGELOG.md)
