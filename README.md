# Mesale OS kernel

The Linux kernel of Mesale OS, tuned for a responsive desktop and games.

| | |
|---|---|
| **Scheduler** | [BORE](https://github.com/firelzrd/bore-scheduler): interactive work, games and audio stay smooth while other work runs |
| **Timing** | 1000 Hz tick and full preemption |
| **Games** | NTSYNC built in, for Wine and Proton |
| **Network** | BBR congestion control by default |
| **Android** | Binder and binderfs built in, for [Droidloom](https://github.com/denialwm/droidloom) |
| **Tools** | BTF kept, for sched_ext schedulers and BPF tools |

Every change is listed, with its reason, in [config/mesale.config](config/mesale.config)
and [patches/](patches). A daily workflow builds each new kernel release.

## Install

On Mesale OS:

```sh
mesale-feature add mesale-kernel
```

Then restart. GRUB starts the Mesale kernel by default; the previous kernel stays
under *Advanced options*. `uname -r` shows `7.3.4-mesale` and the like.

## Secure Boot

The kernel is signed with the Mesale OS kernel key. With Secure Boot on, installing
queues its certificate for MOK: at the next start choose *Enroll MOK > Continue > Yes*,
password `mesale`. A build without the key is not installed while Secure Boot is on.

## Packages

| Package | |
|---|---|
| `linux-image-mesale` | Always the newest kernel |
| `linux-headers-mesale` | Its headers, for DKMS drivers such as NVIDIA |
| `linux-image-<release>`, `linux-headers-<release>` | One build, such as `7.3.4-mesale` |

Mesale OS installs them from the `apt` release, signed with the Mesale kernel archive key
(`5EFB B91A ED8D C17E 5721  F99E E1B5 1DB1 78CE 85F6`).
Every build also has its own release, with the configuration and the complete source.

## Source

Each build starts from the kernel source and configuration in Debian trixie-backports,
which Mesale OS is built on, and adds the changes above. The GPL-2.0 applies.
