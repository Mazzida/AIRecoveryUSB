#!/usr/bin/env bash
# Self-contained installer; run from the BOOTED recovery USB, as root.
set -Eeuo pipefail
umask 022
BASE=/opt/recovery-ai
PROFILE=/home/rescue/.bash_profile
BACKUP=/var/lib/recovery-ai-upgrade
MENU=/usr/local/bin/recovery-menu
die(){ echo "STOP: $*" >&2; exit 1; }
[[ $EUID == 0 ]] || die "Run as root on the booted recovery USB (su - or Ctrl+Alt+F2)."
[[ -r /etc/arch-release && $(cat /etc/hostname) == codex-rescue ]] || die "Not the expected Arch recovery installation."
id rescue >/dev/null 2>&1 || die "rescue user not found."
[[ -x /usr/local/bin/start-codex-recovery && -f $PROFILE && ! -L $PROFILE ]] || die "Original recovery launcher/profile not found."
ROOTDEV=$(findmnt -n -o SOURCE /)
[[ $ROOTDEV == /dev/* && -b $ROOTDEV ]] || die "Root is not a normal block-device filesystem."
lsblk -s -n -o TRAN "$ROOTDEV" | grep -qw usb || die "Root disk is not reported as USB. Refusing to modify this installation."
echo "Booted root: $ROOTDEV"
lsblk -s -o NAME,SIZE,MODEL,TRAN "$ROOTDEV"
if [[ ${1:-} == --rollback ]]; then
    [[ -f $BACKUP/original-profile && -f $BACKUP/installed-profile ]] || die "No saved upgrade profile."
    cmp -s "$PROFILE" "$BACKUP/installed-profile" || die "Profile changed since installation; restore manually from $BACKUP/original-profile."
    read -rp 'Type RESTORE to restore original Codex-only startup: ' answer
    [[ $answer == RESTORE ]] || die "Cancelled."
    install -o rescue -g rescue -m 0644 "$BACKUP/original-profile" "$PROFILE"
    echo "Original startup restored. Models and packages remain on USB."
    exit 0
fi
[[ $# == 0 ]] || die "Unknown option."
findmnt -n /boot >/dev/null || die "Expected /boot mount is missing. Do not update packages until it is mounted correctly."
[[ $(findmnt -n -o SOURCE /boot) == /dev/* ]] || die "Unexpected /boot source."
BOOTDEV=$(findmnt -n -o SOURCE /boot)
ROOTDISK=$(lsblk -ndo PKNAME "$ROOTDEV")
BOOTDISK=$(lsblk -ndo PKNAME "$BOOTDEV")
[[ -n $ROOTDISK && $ROOTDISK == "$BOOTDISK" ]] || die "/boot and / are not on the same physical USB."
[[ ! -e $BASE || ( -d $BASE && ! -L $BASE ) ]] || die "Unexpected install directory."
[[ ! -e $MENU || -f $BACKUP/installed-profile ]] || die "Existing unrelated recovery-menu."
if [[ -f $BACKUP/installed-profile ]]; then
    if ! cmp -s "$PROFILE" "$BACKUP/installed-profile" && ! cmp -s "$PROFILE" "$BACKUP/original-profile"; then
        die "Profile changed since installation; refusing to overwrite."
    fi
else
    grep -q '^    /usr/local/bin/start-codex-recovery$' "$PROFILE" || die "Original startup differs; refusing to overwrite."
fi
mkdir -p "$BASE/models" "$BACKUP"
chmod 0755 "$BASE" "$BASE/models"
chmod 0700 "$BACKUP"
[[ ! -L $BASE/models ]] || die "Unexpected models symlink."
free_bytes(){ df -B1 --output=avail "$BASE" | tail -1 | tr -d ' '; }
reserve=1610612736
check_space(){
    local need=$1
    (( $(free_bytes) >= need + reserve )) || die "Insufficient free space (need download size plus 1.5 GiB reserve)."
}
echo "Current free space:"
df -h / /boot
echo "This installs signed Arch packages and downloads model weights; no formatting, repartitioning,"
echo "bootloader installation, or internal disk mounting. Arch requires a full package upgrade"
echo "to avoid partial upgrades; kernel/initramfs files on the USB may be updated."
echo "Back up the USB first. Allow approximately 4-8 GB free for the 4B model and package work."
read -rp 'Type UPGRADE to continue: ' answer
[[ $answer == UPGRADE ]] || die "Cancelled."
# Package upgrade has separate free-space guard; never disable signature validation.
check_space 3221225472
if ! pacman -Q llama-cpp python curl >/dev/null 2>&1; then
    echo "Installing CPU inference runtime and Python standard-library agent dependencies..."
fi
pacman -Syu --needed llama-cpp python curl
command -v llama-server >/dev/null || die "llama-server not available."
llama-server --version || die "llama-server cannot run on this CPU."
download(){
    local repo=$1 file=$2 sha=$3 bytes=$4 target="$BASE/models/$2"
    if [[ -e $target ]]; then
        [[ -f $target && ! -L $target ]] || die "Unexpected model path."
        printf '%s  %s\n' "$sha" "$target" | sha256sum -c - && return 0
        die "Existing model has incorrect checksum. Inspect it manually; will not overwrite."
    fi
    local part="$target.part" have=0
    [[ ! -L $part ]] || die "Unexpected partial model symlink."
    [[ ! -f $part ]] || have=$(stat -c %s "$part")
    (( have <= bytes )) || die "Partial file unexpectedly large."
    check_space "$((bytes-have))"
    echo "Downloading $file (resume supported)..."
    curl --fail --location --retry 3 --connect-timeout 30 --continue-at - --output "$part" "https://huggingface.co/Qwen/$repo/resolve/main/$file"
    printf '%s  %s\n' "$sha" "$part" | sha256sum -c - || die "Download checksum mismatch. Do not use this file."
    chmod 0644 "$part"
    mv -T -- "$part" "$target"
}
download Qwen3-4B-GGUF Qwen3-4B-Q4_K_M.gguf 7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5 2600000000
if [[ ! -f $BASE/models/Qwen3-8B-Q4_K_M.gguf ]]; then
    partial=0
    [[ ! -f $BASE/models/Qwen3-8B-Q4_K_M.gguf.part ]] || partial=$(stat -c %s "$BASE/models/Qwen3-8B-Q4_K_M.gguf.part")
    if (( $(free_bytes) >= 5200000000 - partial + reserve )); then
        read -rp 'Enough space for optional 8B model (~5.03 GB). Install? [y/N] ' answer
        if [[ $answer == y || $answer == Y ]]; then
            download Qwen3-8B-GGUF Qwen3-8B-Q4_K_M.gguf d98cdcbd03e17ce47681435b5150e34c1417f50b5c0019dd560e4882c5745785 5200000000
        fi
    else echo "Skipping 8B: insufficient free space with reserve."; fi
else
    download Qwen3-8B-GGUF Qwen3-8B-Q4_K_M.gguf d98cdcbd03e17ce47681435b5150e34c1417f50b5c0019dd560e4882c5745785 5200000000
fi
