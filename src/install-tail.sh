chmod 0644 "$BASE/agent.py"
chmod 0755 "$MENU"
python "$BASE/agent.py" --self-test
if [[ ! -e $BACKUP/original-profile ]]; then
    cp -p -- "$PROFILE" "$BACKUP/original-profile"
fi
sed 's|^    /usr/local/bin/start-codex-recovery$|    /usr/local/bin/recovery-menu|' "$BACKUP/original-profile" > "$BACKUP/installed-profile"
grep -q '^    /usr/local/bin/recovery-menu$' "$BACKUP/installed-profile" || die "Startup profile substitution failed."
install -o rescue -g rescue -m 0644 "$BACKUP/installed-profile" "$PROFILE"
sync
echo
echo "Upgrade complete. Existing Codex launcher and UEFI bootloader configuration preserved."
echo "Log in as rescue or reboot to see the menu. Select option 6 to smoke-test the 4B model."
echo "Use option 2 with Ethernet unplugged to verify offline operation."
echo "Rollback: rerun this installer as root with --rollback."
df -h /
