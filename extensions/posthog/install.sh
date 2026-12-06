#!/usr/bin/env bash
# Claude SEO: PostHog extension installer.
#
# Plugin installs already ship the skill (skills/seo-posthog) and the agent
# (agents/seo-posthog.md), so only the MCP server is registered there. Manual
# installs (~/.claude/skills/seo) also get the skill and agent copied. Data
# comes from the PostHog MCP server, so no credential is collected or stored
# here.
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
    AGENTS_DIR="${HOME}/.claude/agents"

    echo "════════════════════════════════════════"
    echo "║ Claude SEO - PostHog extension      ║"
    echo "════════════════════════════════════════"

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"

    # Support both manual (~/.claude/skills/seo) and plugin installs
    # (${CLAUDE_PLUGIN_ROOT}, this checkout, or ~/.claude/plugins/cache/...).
    # A plugin install never populates ~/.claude/skills/seo, so that check alone
    # would always abort; check the plugin locations too before failing.
    INSTALL_MODE=""
    PLUGIN_ROOT=""
    if [ -d "${SKILL_DIR}/seo" ]; then
        INSTALL_MODE="manual"
    elif [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -d "${CLAUDE_PLUGIN_ROOT}/skills/seo" ]; then
        INSTALL_MODE="plugin"; PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT}"
    else
        _OWN_ROOT="$(cd "${SOURCE_DIR}/../.." >/dev/null 2>&1 && pwd || true)"
        if [ -n "${_OWN_ROOT}" ] && [ -d "${_OWN_ROOT}/skills/seo" ] && [ -f "${_OWN_ROOT}/.claude-plugin/plugin.json" ]; then
            INSTALL_MODE="plugin"; PLUGIN_ROOT="${_OWN_ROOT}"
        else
            _GLOB_MATCH=$(ls -d "${HOME}/.claude/plugins/cache/"*/claude-seo/*/skills/seo 2>/dev/null | tail -n1 || true)
            if [ -n "${_GLOB_MATCH}" ] && [ -d "${_GLOB_MATCH}" ]; then
                INSTALL_MODE="plugin"; PLUGIN_ROOT="$(cd "${_GLOB_MATCH}/../.." >/dev/null 2>&1 && pwd)"
            fi
        fi
    fi
    if [ -z "${INSTALL_MODE}" ]; then
        echo "✗ claude-seo base not installed (no plugin install and no ~/.claude/skills/seo)."
        exit 1
    fi

    if [ "${INSTALL_MODE}" = "plugin" ]; then
        echo "✓ claude-seo plugin detected: registering the MCP server only."
        if [ ! -f "${PLUGIN_ROOT}/skills/seo-posthog/SKILL.md" ] || [ ! -f "${PLUGIN_ROOT}/agents/seo-posthog.md" ]; then
            echo "! This plugin version does not ship the seo-posthog skill and agent yet."
            echo "  Update the claude-seo plugin, then /seo posthog will load."
        fi
    fi

    if [ "${INSTALL_MODE}" = "manual" ]; then
        # Neither file carries a ${CLAUDE_PLUGIN_ROOT} launcher path, so a plain
        # copy is correct for a manual install.
        _put_dir "${SKILL_DIR}/seo-posthog"
        _put_cp "${SOURCE_DIR}/skills/seo-posthog/SKILL.md" "${SKILL_DIR}/seo-posthog/SKILL.md"
        echo "✓ Installed skill: ${SKILL_DIR}/seo-posthog/SKILL.md"

        _put_dir "${AGENTS_DIR}"
        _put_cp "${SOURCE_DIR}/agents/seo-posthog.md" "${AGENTS_DIR}/seo-posthog.md"
        echo "✓ Installed agent: ${AGENTS_DIR}/seo-posthog.md"
    fi

    if command -v claude >/dev/null 2>&1; then
        echo
        REPLY=""
        read -rp "Register the PostHog MCP server now (https://mcp.posthog.com/mcp)? [y/N]: " REPLY || REPLY=""
        if [[ "${REPLY}" =~ ^[Yy]$ ]]; then
            if claude mcp add --transport http posthog https://mcp.posthog.com/mcp; then
                echo "✓ MCP server registered. Run /mcp in Claude Code to authenticate."
            else
                echo "! Could not register the MCP server. See extensions/posthog/docs/POSTHOG-SETUP.md"
            fi
        fi
    else
        echo
        echo "! 'claude' CLI not found. Register the MCP server manually:"
        echo "  claude mcp add --transport http posthog https://mcp.posthog.com/mcp"
    fi

    echo
    echo "Use read-only PostHog access when you authenticate (see the setup doc)."
    echo "Done. Verify inside Claude Code with: /seo posthog check"
    echo "Full docs: extensions/posthog/docs/POSTHOG-SETUP.md"
}
main "$@"
