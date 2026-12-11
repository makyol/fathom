# Fathom

Menu bar monitor for CPU, memory, storage, and network. Apple silicon, macOS 14 or later.

**[Download Fathom 1.3](https://github.com/makyol/fathom/releases/download/v1.3.0/Fathom-1.3.zip)** · [Releases](https://github.com/makyol/fathom/releases/latest)

Unzip, move Fathom to Applications, and open it. The gauge sits next to the clock. That zip is signed with a Developer ID and notarized by Apple.

SHA-256: `2887a51aabccf51ed5975b3eb07e236ac308c4b9456e4348de1d91e020e3cc6f`

## What it shows

Download and upload are Wi-Fi and Ethernet. VPN is listed separately so the same packets are not counted twice. CPU, memory, and network refresh on the interval you pick. Disk space refreshes about every 30 seconds on a background queue. Menu bar numbers stay a fixed width. From 1.3 on, Fathom checks GitHub for a newer notarized release and can replace itself. The first install of 1.3 is still this zip.

## Build from source

Use this if you want to read the code before you run it. Command Line Tools are enough. Xcode is only needed to archive a Mac App Store version.

```sh
zsh scripts/build.sh
open dist/Fathom.app
```

`scripts/release.sh` signs and notarizes a direct-distribution zip. Certificates and the private key stay out of this repository.

## Mac App Store

The store build is separate. It needs the App Sandbox (`Fathom.entitlements`), an Apple Distribution certificate, and an archive from Xcode. The download above stays unsandboxed.
