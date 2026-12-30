<p align="center"><img src="images/banner-en.png" alt="HiTechCloud 2FA"></p>

# HiTechCloud 2FA: showcase

**English** · [Tiếng Việt](SHOWCASE.vi.md) · [Back to README](../../README.md)

Two-factor codes kept encrypted on your own devices, synced between them without an account.

Download: [PowerPoint](2fa-en.pptx) · [PDF](2fa-en.pdf)

Document set for 1.6.0, in Vietnamese: [catalogue](2fa-catalog-vi.pdf) · full deck [PowerPoint](2fa-day-du-vi.pptx), [PDF](2fa-day-du-vi.pdf) · [technical handbook](2fa-so-tay-ky-thuat-vi.pdf) · [index](../vi/README.md)

## Why another authenticator

| Before | With this project |
| --- | --- |
| A lost phone means losing every code | A paired second device or an encrypted backup already holds them |
| Sync usually means handing codes to a vendor account | Sync runs through your LAN, your relay or your storage, always encrypted |
| Moving from another app is manual work | Imports Google Authenticator, Aegis, 2FAS, Ente Auth, Bitwarden, KeePass and more, and exports back |

## What you can do with it

<img src="images/features-en.png" alt="Five code types; Pair by QR; Three ways to sync; Automatic backups; Recovery shares; App protection">

New in 1.6.0:

- Pairing over Bluetooth without a network, and by NFC tap on Android
- Pairing session keys also use ML-KEM-768, which resists quantum computers
- Three list layouts, coloured tags, custom accent colour, quick search with Ctrl K
- Export to 2FAS, Bitwarden, Stratum, andOTP; backup preview; printable emergency sheet
- Icons for 634 services, directory of 205 services

## Screenshots

**Account list with current and next code**

<img src="../../docs/images/danh-sach.png" alt="Account list with current and next code">

**Grid layout, dark theme**

<img src="../../docs/images/luoi.png" alt="Grid layout, dark theme">

**Pair a device by QR or typed code**

<img src="../../docs/images/ket-noi.png" alt="Pair a device by QR or typed code">

**Compare six digits before approving**

<img src="../../docs/images/so-ma.png" alt="Compare six digits before approving">

**Security check of the vault**

<img src="../../docs/images/kiem-tra.png" alt="Security check of the vault">

**Desktop app, dark theme**

<img src="../../docs/images/may-tinh.png" alt="Desktop app, dark theme">

## How two devices are paired

<img src="images/flow-en.png" alt="Host shows a QR code → New device joins → Both compare 6 digits → Both approve">

## How the code is organised

| Part | What it does |
| --- | --- |
| packages/authcore | Pure Dart core: code generation, import and export, encryption, pairing, sync |
| packages/relay | Relay server, also embedded in the app for meetings on the same LAN |
| lib/src/data | Vault, settings, backups and sync state |
| lib/src/platform | Code that depends on the operating system |
| lib/src/ui | Screens |
| ohos | HarmonyOS part, written but never compiled |

## Get it running

1. Download a build from Releases and check it against SHA256SUMS
2. Add an account by scanning its QR code, or import from your old app
3. Set an app password and turn on backups
4. Pair a second device from the Devices screen

```bash
# run from source (Flutter 3.47)
flutter pub get
flutter run

# tests: app, then core library
flutter test test
(cd packages/authcore && dart test)

# optional relay for syncing over the Internet
docker build -t hitechcloud-2fa-relay packages/relay
```

## Know before you rely on it

- **No independent audit.** The code was reviewed by its own team. No third party has audited it.
- **Desktop builds are not signed.** Windows asks for confirmation; macOS needs approval in System Settings because the app is not notarized.
- **iOS and HarmonyOS need extra steps.** The iOS file is unsigned, so sign it with your Apple account. The HarmonyOS code has never been compiled.
- **Bluetooth and NFC are not fully tested on real devices.** So far they were tested with simulated devices. NFC does not work on iPhone, and other devices cannot find a Linux machine over Bluetooth.
- **ML-KEM is our own code.** It was checked against the NIST vectors and has no independent audit.
- **Cloud drives need registration codes.** Google Drive, OneDrive and Dropbox only work in builds that include a code from each provider.
- **Codes can still be phished.** A fake site can ask for a six-digit code. Use passkeys where the service supports them.

## Deck preview

[<img src="images/deck-en.png" alt="Deck preview">](2fa-en.pdf)
