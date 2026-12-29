#!/usr/bin/env bash
# Run only in the designated Arch WSL 2 environment. Never opens physical disks.
set -Eeuo pipefail
umask 022
[[ $(id -u) == 0 ]] || { echo 'Run in Arch WSL as root.' >&2; exit 1; }
grep -qi microsoft /proc/sys/kernel/osrelease || { echo 'This builder requires WSL.' >&2; exit 1; }
SIZE=${1:?USB byte size required}
OUTPUT=${2:?Output image path required}
[[ $SIZE =~ ^[0-9]+$ ]] && (( SIZE >= 10737418240 && SIZE % 512 == 0 )) || { echo 'Invalid image size.' >&2; exit 1; }
[[ $OUTPUT == /mnt/[a-z]/* && $OUTPUT == *.img ]] || { echo 'Specify a Windows-mounted output .img.' >&2; exit 1; }
[[ ! -e $OUTPUT && ! -e $OUTPUT.partial ]] || { echo 'Output already exists.' >&2; exit 1; }
LOG="$OUTPUT.build.log"
[[ ! -e $LOG ]] || { echo 'Log file already exists.' >&2; exit 1; }
exec > >(tee -a -- "$LOG") 2>&1
trap 'printf "Build failed at line %s (exit %s).\n" "$LINENO" "$?" >&2' ERR
echo "Build started: $(date -Is)"
WORK=$(mktemp -d /var/tmp/codex-usb.XXXXXXXX)
ROOT=$WORK/root
RAW=$WORK/disk.img
ESP=$WORK/esp.img
FS=$WORK/root.img
BOOT=$WORK/boot-files
mkdir "$ROOT"
cleanup() {
    local rc=$?
    trap - EXIT
    if mountpoint -q "$ROOT"; then
        if ! umount "$ROOT"; then
            echo "Please manually inspect temporary build directory $WORK (mount still active)." >&2
            exit 1
        fi
    fi
    rm -rf -- "$WORK"
    if (( rc != 0 )); then echo 'Build stopped; USB has not been modified.' >&2; fi
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echo 'Initialising and populating the Arch WSL package-signing keyring...'
# A freshly installed Arch WSL instance may not yet have its local keyring.
# Wait for any system-provided initialization to finish before initializing it.
if [[ -d /run/systemd/system ]]; then
    for ((i=0; i<60; i++)); do
        [[ $(systemctl is-active pacman-init.service 2>/dev/null || true) != activating ]] && break
        sleep 2
    done
fi
pacman-key --init
pacman-key --populate archlinux
# Update the trusted distribution keyring immediately before a full upgrade.
pacman -Sy --noconfirm --needed archlinux-keyring
echo 'Updating the Arch WSL build environment...'
pacman -Syu --noconfirm --needed arch-install-scripts mtools dosfstools e2fsprogs
echo 'Installing the minimal recovery system from Arch repositories...'
pacstrap -K -c "$ROOT" base linux linux-firmware intel-ucode e2fsprogs dosfstools openai-codex
mount --bind "$ROOT" "$ROOT"
arch-chroot "$ROOT" /bin/bash -s <<'CHROOT'
set -Eeuo pipefail
ln -sf /usr/share/zoneinfo/Australia/Perth /etc/localtime
echo 'en_AU.UTF-8 UTF-8' > /etc/locale.gen
locale-gen
echo 'LANG=en_AU.UTF-8' > /etc/locale.conf
echo codex-rescue > /etc/hostname
useradd -m -U -s /bin/bash rescue
install -d -o rescue -g rescue /home/rescue/recovery
mkdir -p /etc/systemd/network /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/network/20-wired.network <<'NETWORK'
[Match]
Name=en* eth*
[Network]
DHCP=yes
NETWORK
cat > /etc/systemd/system/getty@tty1.service.d/autologin.conf <<'GETTY'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin rescue --noclear %I $TERM
GETTY
cat > /home/rescue/.bash_profile <<'PROFILE'
if [[ $(tty) == /dev/tty1 && -z ${CODEX_USB_STARTED:-} ]]; then
    export CODEX_USB_STARTED=1
    cd "$HOME/recovery"
    /usr/local/bin/start-codex-recovery
fi
PROFILE
cat > /home/rescue/recovery/AGENTS.md <<'AGENT'
# Recovery session rules
The operating system is running from a USB. Internal drives may contain valuable data.
Start with read-only inspection. Identify physical drives by model, serial number,
capacity, filesystem and partition UUID. Do not assume drive names.
Explain all proposed modifications and obtain explicit human confirmation before any
write to an internal drive. Never wipe, format or delete partitions as a routine
repair step. Avoid mounting internal drives read-write or auto-mounting them.
If filesystem repair is needed, check the correct target, backup options, mount state,
encryption and potential data loss first. Do not request or expose secrets.
The human can perform approved privileged commands on a separate terminal.
AGENT
chown -R rescue:rescue /home/rescue
mkdir -p /usr/local/bin
cat > /usr/local/bin/start-codex-recovery <<'LAUNCH'
#!/usr/bin/env bash
set -u
echo 'Codex Recovery USB | Arch Linux'
echo 'Internal drives are not automatically mounted. Ctrl+Alt+F2 opens a separate console.'
echo 'Connect Ethernet. Internet access and OpenAI authentication are required.'
if ! /usr/lib/systemd/systemd-networkd-wait-online --any --timeout=30; then
    echo 'No ready wired connection. Connect Ethernet and run start-codex-recovery again.'
    exit 1
fi
umask 077
export CODEX_HOME
CODEX_HOME=$(mktemp -d /dev/shm/codex-usb.XXXXXXXX) || exit 1
trap 'rm -rf -- "$CODEX_HOME"' EXIT
printf '%s\n' 'cli_auth_credentials_store = "file"' > "$CODEX_HOME/config.toml"
if ! codex login --device-auth; then
    echo 'Login not completed. You may need to enable device-code authentication in your account.'
    exit 1
fi
cd "$HOME/recovery" || exit 1
codex --sandbox read-only --ask-for-approval on-request
LAUNCH
chmod 0755 /usr/local/bin/start-codex-recovery
# No host hardware autodetection: build a general-purpose initramfs.
sed -i '/^HOOKS=/s/\<autodetect\> //g; /^HOOKS=/s/\<kms\> //g' /etc/mkinitcpio.conf
sed -i "s/^PRESETS=.*/PRESETS=('default')/" /etc/mkinitcpio.d/linux.preset
mkinitcpio -P
rm -f /boot/initramfs-linux-fallback.img
CHROOT
echo 'Choose the recovery USB root password. It is required for privileged recovery work.'
arch-chroot "$ROOT" passwd
# arch-chroot may bind-mount resolv.conf; change the destination only after exit.
ln -sfn /run/systemd/resolve/stub-resolv.conf "$ROOT/etc/resolv.conf"
systemctl --root="$ROOT" enable systemd-networkd.service systemd-resolved.service systemd-timesyncd.service getty@tty1.service
umount "$ROOT"
TOTAL=$((SIZE / 512))
ESP_START=2048
ESP_SECTORS=2097152
ROOT_START=$((ESP_START + ESP_SECTORS))
ROOT_SECTORS=$((TOTAL - ROOT_START - 2048))
ESP_GUID=$(cat /proc/sys/kernel/random/uuid)
ROOT_GUID=$(cat /proc/sys/kernel/random/uuid)
cat > "$ROOT/etc/fstab" <<FSTAB
PARTUUID=$ROOT_GUID / ext4 defaults,noatime 0 1
PARTUUID=$ESP_GUID /boot vfat defaults,umask=0077 0 2
FSTAB
# Remove package cache from the target, not the WSL host cache.
rm -f "$ROOT"/var/cache/pacman/pkg/*.pkg.tar.*
mkdir -p "$ROOT/boot/EFI/BOOT" "$ROOT/boot/loader/entries"
cp "$ROOT/usr/lib/systemd/boot/efi/systemd-bootx64.efi" "$ROOT/boot/EFI/BOOT/BOOTX64.EFI"
cat > "$ROOT/boot/loader/loader.conf" <<'LOADER'
default codex.conf
timeout 0
editor no
LOADER
cat > "$ROOT/boot/loader/entries/codex.conf" <<ENTRY
title Codex Recovery
linux /vmlinuz-linux
initrd /initramfs-linux.img
options root=PARTUUID=$ROOT_GUID rw quiet
ENTRY
test -s "$ROOT/boot/vmlinuz-linux"
test -s "$ROOT/boot/initramfs-linux.img"
echo 'Building GPT, EFI and ext4 disk images (regular files only)...'
truncate -s "$SIZE" "$RAW"
sfdisk --no-reread --no-tell-kernel "$RAW" <<PARTITIONS
label: gpt
unit: sectors

start=$ESP_START, size=$ESP_SECTORS, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, uuid=$ESP_GUID
start=$ROOT_START, size=$ROOT_SECTORS, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=$ROOT_GUID
PARTITIONS
truncate -s "$((ESP_SECTORS * 512))" "$ESP"
mkfs.fat -F 32 -n CODEXEFI "$ESP"
mv "$ROOT/boot" "$BOOT"
mkdir "$ROOT/boot"
mcopy -i "$ESP" -s "$BOOT"/* ::/
mdir -i "$ESP" ::/EFI/BOOT
truncate -s "$((ROOT_SECTORS * 512))" "$FS"
mke2fs -q -F -t ext4 -m 0 -L CODEXROOT -d "$ROOT" "$FS"
e2fsck -fn "$FS"
dd if="$ESP" of="$RAW" bs=1M seek="$((ESP_START / 2048))" conv=sparse,notrunc status=progress
dd if="$FS" of="$RAW" bs=1M seek="$((ROOT_START / 2048))" conv=sparse,notrunc status=progress
sfdisk --verify "$RAW"
sfdisk --dump "$RAW"
echo 'Copying the finished image to Windows...'
cp --sparse=auto -- "$RAW" "$OUTPUT.partial"
[[ $(stat -c %s "$OUTPUT.partial") == "$SIZE" ]]
mv -n -- "$OUTPUT.partial" "$OUTPUT"
[[ -f $OUTPUT && ! -e $OUTPUT.partial ]]
echo "Finished: $OUTPUT"
