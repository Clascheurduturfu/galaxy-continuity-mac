# Galaxy Continuity for macOS

[![Release: v1.1](https://img.shields.io/badge/release-v1.1-1472FF)](https://github.com/Clascheurduturfu/galaxy-continuity-mac/releases/latest)
[![Platform: macOS 13+](https://img.shields.io/badge/platform-macOS%2013%2B-000000?logo=apple)](Package.swift)
[![Swift: 6.0+](https://img.shields.io/badge/swift-6.0%2B-F05138?logo=swift)](Package.swift)
[![Tests: 134 Passing](https://img.shields.io/badge/tests-134%20passing-00C471)](docs/V1_1.md)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Buy Me A Coffee](https://img.shields.io/badge/Buy_Me_A_Coffee-clascheur-ffdd00?logo=buymeacoffee&logoColor=000)](https://buymeacoffee.com/clascheur)

**Galaxy Continuity** brings the Samsung Galaxy Book connected ecosystem natively to macOS—written in Swift and SwiftUI, speaking Samsung's wire protocols directly over Bluetooth Low Energy, Classic Bluetooth RFCOMM, LAN Wi-Fi, and Samsung's IMS cloud without requiring a Windows relay or an Android helper app.

![Galaxy Continuity — One UI Home Dashboard](docs/images/home-dashboard.png)


> Interface images are synthetic demos, not live account captures. Core clipboard and hotspot operation needs no Android helper.

**Transport boundary:** nearby clipboard and large-image transfer are separate from Samsung Internet calling. An overseas native tablet CMC call was owner-confirmed; this does not establish cloud clipboard support or overseas Mac audio.

See [v1.1 release notes and validation](docs/V1_1.md), [v1.0 release notes](docs/V1_0.md), and [privacy review](docs/PRIVACY_REVIEW.md).

---

## Highlights

- **Smart Galaxy Book–Style Auto-Connect:** Connects automatically to nearby account Galaxy devices on launch, when they are detected via passive BLE advertisements, when your Mac wakes from sleep, and across Wi-Fi network transitions—with exponential backoff and one-click Pause/Resume.
- **Native Samsung Account Enrollment:** Sign in with your Samsung account directly on macOS (`ASWebAuthenticationSession` + PKCE) to generate an independent RSA-2048 PKCS#10 certificate (`KC01`) and fetch your account continuity keys and registered Galaxy devices.
- **Bidirectional Clipboard Sync (Text, HTML & Images):** Copy text, rich HTML, screenshots, or photos (`PNG` and `JPEG` validated; content and format limits apply) on your Galaxy phone, tablet, Galaxy Book, or Mac and paste (`⌘V`) on the other device automatically.
- **Phone Calls via Samsung CMC:** Place and answer cellular calls from your Mac over Wi-Fi and the Internet using Samsung Call & Text on Other Devices (`SIP/TLS`, RFC 3311 early `UPDATE`, `AMR-WB 16 kHz`, and `SDES SRTP` with macOS `VoiceProcessingIO` echo cancellation), with contact display enrichment, automatic calling OAuth token recovery, and wake/reconnect recovery. An optional SIP-disabled setting also bridges calls directly into Apple's native `Phone.app` (`callservicesd`) with emergency-number passthrough and crash-loop protection.
- **Nearby Devices & Unified Status:** Only physically detected or connected peers are listed, with unified status and reported battery badges across the UI. Start Storage Share or Multi Control per device, independently of the clipboard connection.
- **Native Apple Batteries Widget (macOS 14+):** Publishes fresh authenticated Galaxy battery readings to macOS's native Batteries widget via IOKit accessory power sources (with a phone-shaped glyph for phones and automatic cleanup on sleep, disconnect, or quit; [research](docs/research/battery-widget.md)).
- **Contacts:** Load local Mac contacts with explicit permission and select a number to fill the dialer. Nothing is uploaded or called automatically.
- **Updates:** Stable uses `main` releases; Preview uses `preview` releases. Checks are manual, or optional once per day at launch. Stable is the default for new installs; public release downloads need no GitHub token. Downloads require GitHub SHA-256, archive bounds and app-signature checks.
- **Galaxy Buds Auto Switch:** Seamlessly switches paired Galaxy Buds (such as Galaxy Buds3 Pro) to your Mac when macOS audio playback begins, using Samsung's TWU (`0xFC..0xCC`) RFCOMM protocol and MDE Auto Switch V3. On macOS 14.2+, an optional process-activity filter excludes system alerts from takeover decisions without recording audio; app notifications may still count.
- **Storage Share (Wireless Finder Mount):** Browse your Galaxy phone's internal storage directly in macOS Finder (`/Volumes/media`) over MCF SDK AppId `10` + temporary per-session SMB credentials, with a reversible host-scoped SMB 2 compatibility lease.
- **Multi Control (Shared Mouse & Keyboard):** Control your Galaxy phone or tablet with your Mac's trackpad, mouse, and keyboard over MCF SDK AppId `1` with a dedicated `.userInteractive` worker-thread 6 ms UDP pointer pipeline, DSCP CS6 (`IP_TOS 0xC0`) UDP QoS marking, 1-in-12 trackpad scroll decimation (`WheelPacer`), and direct worker-thread TCP sending for keys, clicks, and wheels. Arrange devices around a Mac display and optionally cross a shared screen edge; Escape always releases input. Screen-edge switching was accepted by the owner; multi-monitor and long sleep/wake behavior still need broader testing.
- **Auto Hotspot:** Choose any detected Galaxy phone or tablet and request its mobile hotspot (cellular tethering is required) over the authenticated MCF channel (`AutoHotspotMDE`) and join its Wi-Fi network automatically via CoreWLAN. Queries run on demand only with a 20 s answer cache, and devices that decline are excluded for 24 h. On SIP-disabled Macs, an optional **SIP Features** toggle also shows the Galaxy as a native Personal Hotspot entry in the macOS Wi-Fi menu ([research](docs/research/auto-hotspot.md)).
- **One UI Design & Menu Bar Extra:** Native SwiftUI pages, quick tiles, grouped **SIP Features** and **Advanced & Migration Tools** in Settings, an original app icon, and a persistent menu bar. Closing the main window hides the Dock icon; Show Window or opening the app recreates it.

---

## Interface Preview

| Phone Calls (Samsung CMC) | Galaxy Buds Auto Switch | Nearby Devices |
|---|---|---|
| ![Phone Calls](docs/images/phone-calls.png) | ![Galaxy Buds](docs/images/galaxy-buds.png) | ![Nearby Devices](docs/images/nearby-devices.png) |

---

## Feature & Protocol Overview

| Capability | Protocol / Transport | Key Implementation Files |
|---|---|---|
| **Samsung Account & CSR Enrollment** | OAuth PKCE (`boz0m1awhe`) + RSA-2048 PKCS#10 CSR (`KC01`) | `NativeSignIn.swift`, `Enrollment.swift`, `ProfileStore.swift` |
| **BLE & Bonjour Discovery** | BLE `75 00 02 18` SHA-256 XOR table + L2CAP CoC (PSM `128`) + `_mcfds._tcp` | `BluetoothDiscovery.swift`, `BluetoothChannel.swift`, `Discovery.swift`, `NearbyPeers.swift` |
| **MCF Handshake & Framing** | 3-message AES-GCM + P-256 ECDH → AES-256-CBC `CommandPacket` | `Authentication.swift`, `AuthenticationResponder.swift`, `Transport.swift`, `Wire.swift` |
| **Clipboard Sync (Text, HTML, Images)** | Handler `2` (`Command 4` gzip JSON) + AppId `102` `ProtoData` + `SemImageClipData` | `ClipboardSession.swift`, `ClipboardTransfer.swift`, `CommandHandover.swift`, `KeyboardClipArchive.swift`, `LANPresence.swift` |
| **Auto Hotspot** | Handler `6` / AppId `4` (`AutoHotspotMDE`) + CoreWLAN + optional Wi-Fi menu hook | `Hotspot.swift`, `WiFiMenuHotspot.swift`, `GalaxyContinuityWiFiMenuHook.m` |
| **Apple Batteries Widget** | IOKit `Accessory Source` power source publication (`batteryLevel`) | `GalaxyBatteryPublisher.swift`, `DeviceBatteryBadge.swift` |
| **Phone Calls (Samsung CMC)** | ACS/Entitlement + `pc_` lease + SIP/TLS + SDP + AMR-WB/16000 + SDES SRTP + optional `Phone.app` hook | `CallingAccount.swift`, `CallingRegistration.swift`, `CallingSIPDispatcher.swift`, `CallingDialog.swift`, `CallingSDP.swift`, `CallingMediaSession.swift`, `CallingAudio.swift`, `PhoneAppBridge.swift`, `CallingEmergencyGuard.swift`, `GalaxyContinuityPhoneHook.m` |
| **Galaxy Buds Auto Switch** | IOBluetooth RFCOMM TWU (`0xFC..0xCC`, CRC-16/XMODEM) + CoreAudio | `BudsProtocol.swift`, `BudsConnection.swift`, `BudsAudio.swift`, `BudsPanel.swift` |
| **Storage Share** | MCF SDK AppId `10` (`#`-delimited messages) + `NetFS` + scoped SMB 2 lease | `FeatureSession.swift`, `StorageShare.swift`, `SMBCompatibility.swift` |
| **Multi Control** | MCF SDK AppId `1` JSON + UDP/TCP binary `M`/`W`/`C`/`K` + 6 ms worker pacer + `WheelPacer` + DSCP CS6 | `MultiControl.swift`, `PointerPipeline.swift`, `PointerPacer.swift`, `PointerSender.swift`, `PointerTelemetry.swift`, `PhoneInputCapture.swift` |

---

## Building from Source

### Prerequisites
- **macOS 13.0 or later** (Apple Silicon or Intel)
- **Xcode Command Line Tools** (`xcode-select --install`)
- **Python 3** (used by `scripts/bootstrap-calling.py` to download and verify the SHA-256 hashes of `libsrtp 2.6.0`, `opencore-amr 0.1.6`, and `vo-amrwbenc 0.1.3`)

### Build & Run
```bash
# Clone the repository
git clone https://github.com/Clascheurduturfu/galaxy-continuity-mac.git
cd galaxy-continuity-mac

# Bootstrap calling C libraries, run all 134 unit tests + hook tests, and build the signed release app
bash scripts/build-macos.sh

# Install to /Applications and launch
cp -R "dist/Galaxy Continuity Lab.app" /Applications/
open "/Applications/Galaxy Continuity Lab.app"
```

For completely air-gapped builds where `vendor/calling-sources/*.tar.gz` are already present:
```bash
bash scripts/build-offline-macos.sh
```

---

## Command-Line Interface (`continuity`)

Building the project also produces `dist/continuity`, a CLI tool for diagnostics and scripting:

```bash
# Show version
./dist/continuity --version

# Discover nearby Samsung MCF devices over Bonjour (_mcfds._tcp)
./dist/continuity discover 8

# Scan for Samsung BLE continuity advertisements
./dist/continuity ble-scan 8

# Authenticate with your Galaxy phone over BLE L2CAP
./dist/continuity ble-auth

# Request and print Auto Hotspot status over BLE
./dist/continuity hotspot

# List paired Galaxy Buds and test TWU multipoint takeover
./dist/continuity buds
./dist/continuity buds-connect <bt-address> --take-audio

# Verify Samsung CMC calling account & P-CSCF SIP/TLS registration
./dist/continuity cmc-check
./dist/continuity cmc-register 30
```

---

## Reverse-Engineering Documentation & Roadmap

- **[Reverse Engineering & Architecture Hub (`docs/README.md`)](docs/README.md)** — Detailed protocol specifications, cryptographic flows, packet layouts, and chronological engineering journal notes.
- **[Validation Matrix (`docs/research/validation.md`)](docs/research/validation.md)** — Breakdown of all 100 automated tests and live hardware verification results.
- **[Engineering Roadmap & Todo List (`ROADMAP.md`)](ROADMAP.md)** — All open tasks, reliability benchmarks, and planned protocol extensions.
- **[Third-Party Notices (`docs/THIRD_PARTY_NOTICES.md`)](docs/THIRD_PARTY_NOTICES.md)** — Licenses for bundled open-source components (`libsrtp`, `opencore-amr`, `vo-amrwbenc`, and `samsung-re-health` reference).

---

## License

Released under the [MIT License](LICENSE). See [docs/THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md) for third-party library licenses.

### Clipboard connections and updates

Clipboard Sync is one switch for sending and receiving. The Mac automatically authenticates nearby account phones and tablets individually and shares fresh Mac copies with each connected peer, alongside Galaxy Book LAN sessions. There is no phone/tablet picker or per-device activation button. Discovery and account authentication remain required; this is not a cloud broadcast or an Internet clipboard relay. Multi-device live acceptance is recorded in [Beta 3](docs/BETA_3.md).

Public updates work without a GitHub token. The temporary access controls were removed in v1.0. A successful anonymous update check deletes any token saved by a previous private build; revoking that token in GitHub remains a separate account action. Stable follows published `main` releases and Preview follows published `preview` releases.
