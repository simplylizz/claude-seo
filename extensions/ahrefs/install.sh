#!/usr/bin/env bash
# Claude SEO: Ahrefs extension installer.
#
# Wires the official @ahrefs/mcp server into ~/.claude.json and
# copies the seo-ahrefs mirror skill into ~/.claude/skills/.
#
# Prereq: an Ahrefs API token. Get one at https://ahrefs.com/api.
set -euo pipefail

# Fork: ./install.sh run from a checkout symlinks skills and agents into it.
# Copying through such a link would overwrite the checkout's own files (or
# empty them, when source and destination are the same file), so a
# destination that resolves into a claude-seo checkout is left alone: it is
# live and already resolves via uv. Other symlinks (a dotfiles-managed
# ~/.claude, say) are written through as usual.
_claude_seo_linked() {
    local real
    real="$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1" 2>/dev/null)" || return 1
    while [ -n "${real}" ] && [ "${real}" != "/" ]; do
        if [ -f "${real}/.claude-plugin/plugin.json" ] && [ -d "${real}/extensions" ]; then
            return 0
        fi
        real="$(dirname "${real}")"
    done
    return 1
}
_put_dir() {
    local d
    for d in "$@"; do
        _claude_seo_linked "${d}" || mkdir -p "${d}"
    done
}
_put_sed() {  # src dst: copy with the plugin-root path pinned to the manual install
    if _claude_seo_linked "$2"; then echo "✓ Linked to a checkout, left as is: $2"; return 0; fi
    sed -e 's#${CLAUDE_PLUGIN_ROOT:-$HOME/.claude/skills/seo}#$HOME/.claude/skills/seo#g' "$1" > "$2"
}
_put_cp() {  # src dst
    if _claude_seo_linked "$2"; then echo "✓ Linked to a checkout, left as is: $2"; return 0; fi
    cp "$1" "$2"
}

main() {
    SKILL_DIR="${HOME}/.claude/skills"
    # MCP servers live in ~/.claude.json (the file `claude mcp add` writes).
    # NOT ~/.claude/settings.json - `mcpServers` is not a key Claude Code reads
    # there, so entries written to settings.json silently never load.
    MCP_CONFIG_JSON="${HOME}/.claude.json"

    echo "════════════════════════════════════════"
    echo "║   Claude SEO: Ahrefs extension       ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || {
        echo "✗ Python 3 required."; exit 1;
    }
    command -v node >/dev/null 2>&1 || {
        echo "✗ Node.js 22+ required."; exit 1;
    }
    NODE_VERSION=$(node -v | sed 's/v//' | cut -d. -f1)
    if [ "${NODE_VERSION}" -lt 22 ]; then
        echo "✗ Node.js 22+ required (found v${NODE_VERSION})."
        echo "  Update: https://nodejs.org/"
        exit 1
    fi
    command -v npx >/dev/null 2>&1 || {
        echo "✗ Node 22+ / npx required."; exit 1;
    }

    if [ ! -d "${SKILL_DIR}/seo" ]; then
        echo "✗ claude-seo base plugin not installed."
        echo "  Install it first:"
        echo "    git clone --depth 1 https://github.com/simplylizz/claude-seo.git"
        echo "    bash claude-seo/install.sh"
        exit 1
    fi

    # Locate this script's directory so the call works from any working directory.
    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    read -rsp "Ahrefs API token: " AHREFS_TOKEN
    echo
    if [ -z "${AHREFS_TOKEN}" ]; then
        echo "✗ No token provided."; exit 1;
    fi

    # Pre-warm the package so the first MCP invocation isn't slow.
    echo "→ Pre-warming @ahrefs/mcp..."
    npx --yes --package=@ahrefs/mcp@0.0.11 mcp --help >/dev/null 2>&1 || true

    _put_dir "${SKILL_DIR}/seo-ahrefs"
    _put_sed "${SOURCE_DIR}/skills/seo-ahrefs/SKILL.md" "${SKILL_DIR}/seo-ahrefs/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-ahrefs/SKILL.md"

    # Merge MCP config into ~/.claude.json atomically.
    mkdir -p "$(dirname "${MCP_CONFIG_JSON}")"
    CLAUDE_SEO_SECRET="${AHREFS_TOKEN}" python3 - "${MCP_CONFIG_JSON}" <<'PY'
import json
import os
import sys
import tempfile

# The token arrives in the environment, not argv: argv is visible to other
# local users through ps, the environment is not.
path, token = sys.argv[1], os.environ["CLAUDE_SEO_SECRET"]
data = {}
if os.path.exists(path):
    try:
        with open(path) as fh:
            data = json.load(fh)
    except json.JSONDecodeError:
        sys.exit(f"✗ {path} is not valid JSON. Nothing was changed; fix it and rerun.")
data.setdefault("mcpServers", {})["ahrefs"] = {
    "command": "npx",
    "args": ["--yes", "--package=@ahrefs/mcp@0.0.11", "mcp"],
    "env": {"AHREFS_API_TOKEN": token},
}
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".",
                          prefix=".settings.", suffix=".json")
try:
    with os.fdopen(fd, "w") as fh:
        json.dump(data, fh, indent=2)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)
except BaseException:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
print(f"✓ Wrote mcpServers.ahrefs to {path}")
PY

    echo
    echo "Done. Open a new Claude Code session and run:"
    echo "  /seo ahrefs metrics https://example.com"
    echo
    echo "Full docs: extensions/ahrefs/docs/AHREFS-SETUP.md"
}

main "$@"
