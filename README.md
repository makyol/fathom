# fathom

CPU, memory, free disk, and network speed, in the menu bar next to the clock. Apple silicon, macOS 14 or later.

**[Download fathom 1.3](https://github.com/makyol/fathom/releases/download/v1.3.0/Fathom-1.3.zip)**

Unzip it, move Fathom to Applications, and open it. The gauge shows up beside the clock. The zip is signed with a Developer ID and notarized by Apple, so Gatekeeper does not call it damaged.

This is the last copy you install by hand. After that, fathom checks GitHub and replaces itself when a newer signed release is up. Settings has a switch if you would rather click Update yourself.

SHA-256: `2887a51aabccf51ed5975b3eb07e236ac308c4b9456e4348de1d91e020e3cc6f`

[All releases](https://github.com/makyol/fathom/releases/latest)

## What you see

CPU and memory. Disk space that is free right now, the same figure `diskutil` reports for the container, not the larger number Finder shows when it includes caches macOS might delete later. Download and upload are Wi-Fi plus Ethernet. VPN is listed on its own. Those packets are already on the physical interface, and adding the tunnel again would show twice the speed you are getting.

The menu bar label keeps a fixed width. When usage goes from 9% to 100%, or a rate goes from 9K to 100K, the clock does not get shoved sideways.

## What it does not do to the Mac

Reading every mounted disk on the menu bar thread, every second, is how a monitor freezes and how a sleeping drive or a network share gets woken. fathom 1.3 does not do that. CPU, memory, and the network refresh on the interval you pick: 1, 2, or 5 seconds. Disk space is read on a background queue, about every 30 seconds.

The network number is the live byte counter. On these Macs the usual `netstat` download column can sit at zero during a real transfer, so fathom does not use it. It asks the interfaces that are up. It does not scan 128 empty slots twice a second, and it does not rebuild the network-configuration store on every tick.

## Build it yourself

Command Line Tools are enough if you want to read the code before you run it. Xcode is only needed for a Mac App Store archive.

```sh
zsh scripts/build.sh
open dist/Fathom.app
```

`scripts/release.sh` signs and notarizes a zip. The signing key is not in this repository.

The App Store copy would need the sandbox in `Fathom.entitlements`. The download above does not use the sandbox, which is how it reads the counters directly.
