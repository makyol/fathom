# fathom

CPU, memory, free disk, and network speed, in the menu bar next to the clock. Apple silicon, macOS 14 or later.

**[Download fathom 1.5](https://github.com/makyol/fathom/releases/download/v1.5.0/Fathom-1.5.zip)**

Unzip it, move Fathom to Applications, and open it. The gauge shows up beside the clock. The zip is signed with a Developer ID and notarized by Apple, so Gatekeeper does not call it damaged.

This is the last copy you install by hand. After that, fathom checks GitHub and replaces itself when a newer signed release is up. Settings has a switch if you would rather click Update yourself.

SHA-256: `789d6eb89fbd6a61bb6a1c12e349fb4768e35f02ed861f4a8bea987427874945`

[All releases](https://github.com/makyol/fathom/releases/latest)

## What you see

CPU and memory. Disk space that is free right now, the same figure `diskutil` reports for the container, not the larger number Finder shows when it includes caches macOS might delete later. Download and upload are Wi-Fi plus Ethernet. VPN is listed on its own. Those packets are already on the physical interface, and adding the tunnel again would show twice the speed you are getting.

The menu bar label keeps a fixed width and uses the same type as the clock. Download and upload arrows are part of that text, not separate icons. When a number goes from 9K to 100K, the clock does not get shoved sideways. The open panel shows the running version.

## What it does not do to the Mac

Reading every mounted disk on the menu bar thread, every second, is how a monitor freezes and how a sleeping drive or a network share gets woken. fathom does not do that. CPU, memory, and the network refresh on the interval you pick: 1, 2, or 5 seconds. Disk space is read on a background queue, about every 30 seconds.

The network number is the live byte counter. On these Macs the usual `netstat` download column can sit at zero during a real transfer, so fathom does not use it. It asks the interfaces that are up. It does not scan 128 empty slots twice a second, and it does not rebuild the network-configuration store on every tick.

## Build it yourself

Command Line Tools are enough if you want to read the code before you run it. Xcode is only needed for a Mac App Store archive.

```sh
zsh scripts/build.sh
open dist/Fathom.app
```

`scripts/release.sh` signs and notarizes a zip. The signing key is not in this repository.

The App Store copy would need the sandbox in `Fathom.entitlements`. The download above does not use the sandbox, which is how it reads the counters directly.
