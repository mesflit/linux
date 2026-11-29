# Mesale OS kernel

Debian's own kernel, the one Mesale OS runs, with **Android binderfs built in**, so
[Droidloom](https://github.com/denialwm/droidloom) can run Android apps.

Debian's kernel has Binder only as a module, and binderfs cannot be one. This repository
rebuilds Debian's newest `trixie-backports` kernel from Debian's patched source and
Debian's configuration, changing only what [config/mesale.config](config/mesale.config)
lists. A daily workflow follows Debian's updates.

## Install

On Mesale OS:

```sh
mesale-feature add mesale-kernel
```

Then restart. GRUB starts the Mesale kernel by default; Debian's stays under
*Advanced options*. To check: `grep binder /proc/filesystems`.

## Secure Boot

When the repository has a signing key, the kernel is signed with it. With Secure Boot on,
installing queues its certificate for MOK: at the next start choose
*Enroll MOK > Continue > Yes*, password `mesale`. Without a signing key, the kernel is
built unsigned and Mesale OS refuses to install it while Secure Boot is on.

## Packages

| Package | |
|---|---|
| `linux-image-mesale` | Always depends on the newest kernel |
| `linux-headers-mesale` | Its headers, for DKMS drivers such as NVIDIA |
| `linux-image-<release>`, `linux-headers-<release>` | One build, e.g. `7.3.4+deb13-mesale` |

They are published as a flat apt repository in the `apt` release, signed with the
Mesale OS archive key, and every build also gets its own release.
