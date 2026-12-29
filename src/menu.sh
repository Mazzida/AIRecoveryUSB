#!/usr/bin/bash
if [[ $EUID == 0 ]]; then
    echo "Use the rescue account, not root."
    exit 1
fi
while true; do
    online="unknown (select Codex to attempt login)"
    if ip route show default | grep -q .; then online="default route present; internet not verified"; else online="no IPv4 default route"; fi
    printf '\n=== AI RECOVERY USB ===\nNetwork: %s\n' "$online"
    free -h | head -2
    printf '\n1) Online Codex CLI\n2) Offline Qwen3 4B\n'
    if [[ -f /opt/recovery-ai/models/Qwen3-8B-Q4_K_M.gguf ]]; then echo '3) Offline Qwen3 8B'; else echo '3) Offline Qwen3 8B (not installed)'; fi
    printf '4) Read-only system inventory\n5) Linux shell (leave menu)\n6) Offline self-test (4B)\n'
    read -rp 'Select: ' item || exit 0
    case "$item" in
        1) /usr/local/bin/start-codex-recovery ;;
        2) /usr/bin/python /opt/recovery-ai/agent.py 4b ;;
        3) /usr/bin/python /opt/recovery-ai/agent.py 8b ;;
        4) /usr/bin/python /opt/recovery-ai/agent.py --inventory ;;
        5) exit 0 ;;
        6) /usr/bin/python /opt/recovery-ai/agent.py --self-test && /usr/bin/python /opt/recovery-ai/agent.py 4b --smoke-test ;;
        *) echo 'Choose 1–6.' ;;
    esac
done
