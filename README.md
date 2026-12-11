# Fathom

Menu bar monitor for CPU, memory, storage, and network on macOS 14 or later. Apple silicon only.

The network headline reads the 64-bit interface counters. Download and upload are Wi-Fi and Ethernet. VPN is listed separately so the same packets are not counted twice.

## Build

Command Line Tools are enough for a local build. Xcode is only needed to archive a Mac App Store version.

```sh
zsh scripts/build.sh
open dist/Fathom.app
```

`scripts/release.sh` signs with Developer ID, notarizes, and zips a direct-distribution build. It expects a keychain profile named `fathom-notary`. Certificates and the private key stay in `signing/`, which is not part of this repository.

## Mac App Store

The store build is separate. It needs the App Sandbox (`Fathom.entitlements`), an Apple Distribution certificate, and an archive from Xcode. The direct build stays unsandboxed.
