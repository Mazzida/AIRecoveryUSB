CODEX RECOVERY USB - Windows builder v2 (UEFI x86-64)
=================================================

This builds a minimal, persistent Arch Linux USB image with a text-only
console that automatically starts Codex CLI after boot and authentication.
Designed for the ASUS Z590-E / i7-11700K PC described in the conversation.
There is no desktop, display manager, browser or graphical installer.

REQUIREMENTS
- Windows 10/11 with current WSL 2 support, virtualization enabled, internet.
- A 16 GB USB (10 GiB minimum, 512-byte logical sectors).
- Approx. 35 GB of free space on the Windows output drive; WSL working
  storage needs space too. The script checks conservative minimums.
- Wired Ethernet for the recovery session (no Wi-Fi tools installed).
- An OpenAI account with Codex access and device-code auth enabled.
- Rufus (official site: https://rufus.ie/) for the final raw image write.
- Secure Boot disabled on the target machine for unsigned Arch boot.

BUILD
1. Extract ALL files from the ZIP into the same folder on an internal disk.
2. Double-click Start-CodexUSB.cmd. If installing WSL requires elevation,
   right-click the launcher and run as administrator; reboot if instructed.
3. The USB target is locked to G:. Confirm the displayed model/capacity.
   The USB is not written to at this stage.
4. Allow official Arch WSL installation, or consent to updating the
   existing archlinux WSL environment. If WSL needs a reboot, rerun.
   The builder now initialises/populates the WSL pacman signing keyring
   and updates archlinux-keyring immediately before the full upgrade.
5. Choose a root password when prompted. Remember it. It is for this USB.
6. The image is saved in Downloads\CodexUSB and Explorer opens it.
   The image is the exact physical capacity of your selected USB.
7. Open Rufus, select that USB device, select the .img file and start.
   Select DD/raw image mode if Rufus prompts. VERIFY THE DEVICE.
   THIS LAST STEP ERASES ALL DATA AND PARTITIONS ON THE SELECTED USB.
   Never select an internal disk. Back up the USB before writing.
8. Reboot and select the UEFI USB boot entry (ASUS boot menu: typically F8).
   If required, temporarily disable Secure Boot, then restore it after use.
   Changing Secure Boot settings can trigger BitLocker recovery on Windows;
   have your recovery key before changing firmware settings.

USAGE
- Connect Ethernet and boot. Codex asks for device-code authentication.
  Follow the displayed URL/code using a phone or another trusted computer.
- Enable device-code login in your ChatGPT account security settings if
  required. No API key or credentials are embedded in the image.
- Authentication is stored in RAM and removed when the launcher ends;
  rebooting also clears it. Login again each boot.
- Codex runs as a non-root user in read-only sandbox mode with approval
  requests enabled. This is not a guarantee against unintended changes
  if you grant escalations or execute commands manually.
- Ctrl+Alt+F2 gives another terminal. Log in as root with the password
  you created if you need approved privileged recovery actions.
- Exit Codex to reach a shell; run start-codex-recovery to start it again.
- Internal drives are not automatically mounted. Do not run repairs until
  the disk identity and backup implications are understood.
- Codex requires internet. It is not a local/offline AI, and this ChatGPT
  conversation does not automatically continue in the CLI.

PACKAGES
Official Arch packages: base, linux, linux-firmware, intel-ucode,
e2fsprogs, dosfstools, openai-codex plus their required dependencies.
Boot uses systemd-boot and the UEFI removable-media fallback path.
Network uses systemd-networkd/resolved. No desktop, sudo, SSH, or Wi-Fi
manager is included. Extra tools (ntfs-3g, smartmontools, nvme-cli,
testdisk, etc.) can be installed later with pacman if needed.
The WSL builder installs arch-install-scripts, mtools, dosfstools and
e2fsprogs in WSL only. It operates on regular image files, not USB hardware.
WSL installation and package upgrades can change the Arch WSL environment.
The launcher uses a process-only PowerShell execution policy override.

LIMITATIONS
This is a generated build script, not a pre-built or hardware-tested image.
Arch is rolling-release; package names, initramfs or WSL behavior can change.
If a step fails, stop and share the .img.build.log in Downloads\CodexUSB
rather than flashing a partial image. Do not share passwords or login codes.
The USB is persistent but Codex authentication is intentionally volatile.
