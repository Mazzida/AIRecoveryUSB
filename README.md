# Codex Recovery USB

A minimal, persistent Arch Linux recovery USB with online Codex CLI and optional
CPU-only Qwen3 offline inference. No desktop, CUDA, Docker, or GPU driver required.

## Existing USB: offline AI upgrade

Read [INSTALL.txt](INSTALL.txt) first. The self-contained
`Codex-Recovery-Offline-Upgrade.sh` must run as root on the **booted recovery USB**
with Ethernet connected. It checks that the booted disk is USB and that /boot
and / reside on the same disk. No formatting or repartitioning. The full Arch
package upgrade may update the USB kernel/initramfs; back up the USB first.

Download a reviewed commit's installer to a local file, inspect it, compare its
SHA-256 against a trusted known value, and then run it. Do not pipe a mutable
remote script directly into a root shell. A public repository supports raw
HTTPS downloads; a private repository requires separate GitHub authentication
on the downloading device. Do not put GitHub credentials in the recovery
scripts or paste tokens into AI conversations.

The installer downloads the official 4B GGUF (~2.5 GB) and optionally 8B (~5.03 GB)
if free space permits, verifying each published SHA-256. No model weights,
credentials or disk images are stored here. The offline agent has fixed
read-only diagnostic commands and cannot execute repair plans. Repairs require
manual user review and execution. The online Codex launcher is unchanged.

## Building a new USB on Windows

See [windows-builder/README.txt](windows-builder/README.txt). This builds an
image using Arch WSL 2; Rufus performs the final destructive write to the
verified USB. It is not needed to upgrade an already working recovery USB.

## Development

The installer is assembled from `src/install-head.sh`, `src/agent.py`,
`src/menu.sh`, and `src/install-tail.sh`. Rebuild and check:

```sh
python3 build-upgrade.py
bash -n Codex-Recovery-Offline-Upgrade.sh
bash -n src/menu.sh
python3 src/agent.py --self-test
sha256sum Codex-Recovery-Offline-Upgrade.sh
```

The previous shell syntax and action validator tests pass; USB hardware boot,
actual package updates and live model inference still need validation.
An automatic online updater is not yet implemented. Future changes should
be reviewed and version/commit-pinned before execution.
