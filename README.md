# Fathom

Menu bar monitor for CPU, memory, storage, and network. Apple silicon, macOS 14 or later.

**[Download Fathom 1.1](https://github.com/makyol/fathom/releases/download/v1.1.0/Fathom-1.1.zip)** · [Releases](https://github.com/makyol/fathom/releases/latest)

Unzip, move Fathom to Applications, and open it. The gauge sits next to the clock. That zip is signed with a Developer ID and notarized by Apple.

SHA-256: `db14e06b843bf6abeca0625424a4baa2a473c3d138601472b391f6abfd5962b6`

## What it shows

Download and upload are Wi-Fi and Ethernet. VPN is listed separately so the same packets are not counted twice. The 1.1 download reads disk on the same timer as the other counters. Current source reads disk on a background queue about every 30 seconds, so a network disk is not queried every tick. That change is not in the 1.1 zip yet.

## Build from source

Use this if you want to read the code before you run it. Command Line Tools are enough. Xcode is only needed to archive a Mac App Store version.

```sh
zsh scripts/build.sh
open dist/Fathom.app
```

`scripts/release.sh` signs and notarizes a direct-distribution zip. Certificates and the private key stay out of this repository.

## Mac App Store

The store build is separate. It needs the App Sandbox (`Fathom.entitlements`), an Apple Distribution certificate, and an archive from Xcode. The download above stays unsandboxed.
