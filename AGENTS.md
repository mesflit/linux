# Working on the Mesale OS kernel

Rules for people and coding agents.

- Everything is in English: code, comments, file names, commits.
- Do not build the kernel locally. Push to `main`; GitHub Actions builds, releases and
  publishes it. `build.sh version` (in `debian:trixie`) shows what would be built.
- The base is the trixie-backports kernel Mesale OS runs, with its patches. Every change
  on top lives in `config/mesale.config` or `patches/<series>/`, each with its reason.
- Names carry only Mesale: release `7.3.4-mesale`, version `7.3.4-<RECIPE>.<base revision>`,
  `Mesale OS` in `uname -v`. Raise `RECIPE` when a change here should rebuild the same
  base kernel; a release that already exists is not built again.
- A new kernel series (7.4, ...) needs `patches/7.4/`: take the matching BORE patch from
  firelzrd/bore-scheduler (`patches/stable/`). The build stops when a patch does not apply.
- Never commit keys. Secrets: `KERNEL_SIGNING_KEY` and `KERNEL_SIGNING_CERT` (Secure Boot,
  made once with `tools/create-signing-key.sh`; replacing them makes every user enroll
  again) and `APT_SIGNING_KEY` (the kernel archive key; its public half is
  `usr/share/keyrings/mesale-linux-archive.asc` in mesflit/mesaleos' mesale-base, and
  replacing it breaks updates until mesale-base ships the new one). Never create or
  replace them without being asked.

| You want to | Edit |
|---|---|
| Change the configuration | `config/mesale.config`, then raise `RECIPE` |
| Add or update a patch | `patches/<series>/`, then raise `RECIPE` |
| Change how it builds or packages | `build.sh` |
| Change the apt repository | `publish.sh` and the workflow's *Apt repository* step |
| Change what installing does | `config/postinst` (linux-image-mesale) |
