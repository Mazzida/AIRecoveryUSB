"""Recreate the single-file offline installer from its maintainable sources."""
from pathlib import Path
root=Path(__file__).resolve().parent
src=root/'src'
content=(src/'install-head.sh').read_text()+'\n'
content+='cat > "$BASE/agent.py" <<\'RECOVERY_AGENT_PY\'\n'+(src/'agent.py').read_text()+'RECOVERY_AGENT_PY\n'
content+='cat > "$MENU" <<\'RECOVERY_MENU_SH\'\n'+(src/'menu.sh').read_text()+'RECOVERY_MENU_SH\n'
content+=(src/'install-tail.sh').read_text()
out=root/'Codex-Recovery-Offline-Upgrade.sh'
out.write_text(content)
out.chmod(0o755)
