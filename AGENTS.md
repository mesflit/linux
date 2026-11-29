# Working on the Mesale OS kernel

Rules for people and coding agents.

- Everything is in English: code, comments, file names, commits.
- Do not build the kernel locally. Push to `main`; GitHub Actions builds, releases and
  publishes it. `build.sh version` (in `debian:trixie`) shows what would be built.
- Stay Debian's kernel. Change only what `config/mesale.config` lists, and say why there.
  No other patches.
- A build is named after Debian's: `7.3.4+deb13-amd64` becomes `7.3.4+deb13-mesale`, version
  `<Debian version>+mesale<RECIPE>`. Raise `RECIPE` when a change here should rebuild the
  same Debian kernel; a release that already exists is not built again.
- Never commit keys. Secrets: `KERNEL_SIGNING_KEY` and `KERNEL_SIGNING_CERT` (Secure Boot,
  made once with `tools/create-signing-key.sh`; replacing them makes every user enroll
  again) and `APT_SIGNING_KEY` (the Mesale OS archive key, the same secret as in
  mesflit/mesaleos). Never create or replace them without being asked.

| You want to | Edit |
|---|---|
| Change the configuration | `config/mesale.config`, then raise `RECIPE` |
| Change how it builds or packages | `build.sh` |
| Change the apt repository | `publish.sh` and the workflow's *Apt repository* step |
| Change what installing does | `config/postinst` (linux-image-mesale) |
