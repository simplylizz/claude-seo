#!/usr/bin/env bash
# Claude SEO: Matomo extension installer.
#
# Self-hosted (or Matomo Cloud) Reporting API. Provides organic traffic,
# landing pages, device / country breakdowns, and referrer analysis as a
# GA4 alternative or complement.
#
# Prereq: a Matomo instance URL, an API token_auth, and (optionally) a
# default site ID.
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
    echo "║ Claude SEO - Matomo extension       ║"
    echo "════════════════════════════════════════"

    command -v python3 >/dev/null 2>&1 || { echo "✗ Python 3 required."; exit 1; }
    command -v uv >/dev/null 2>&1 || { echo "✗ uv required (https://docs.astral.sh/uv/)."; exit 1; }
    [ ! -d "${SKILL_DIR}/seo" ] && { echo "✗ claude-seo base not installed."; exit 1; }

    SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
    REPO_ROOT="$(cd "${SOURCE_DIR}/../.." >/dev/null 2>&1 && pwd)"
    MATOMO_AUTH="${REPO_ROOT}/scripts/matomo_auth.py"

    read -rp "Matomo instance URL (e.g. https://analytics.example.com): " MATOMO_URL
    [ -z "${MATOMO_URL}" ] && { echo "✗ Matomo URL required."; exit 1; }

    # Every Matomo request goes through the SSRF guard, which refuses private
    # addresses unless they are named in CLAUDE_SEO_LOCAL_TARGETS. Tell the
    # user now, with the exact host:port, rather than at the first failed call.
    if [ -f "${MATOMO_AUTH}" ]; then
        HINT="$(uv run --no-project --quiet "${MATOMO_AUTH}" --local-target-hint "${MATOMO_URL}" 2>/dev/null || true)"
        if [ -n "${HINT}" ]; then
            echo
            echo "! ${MATOMO_URL} is on a private address."
            echo "  ${HINT}"
            echo
        fi
    fi

    read -rsp "Matomo API token_auth (32-char hex): " MATOMO_TOKEN
    echo
    [ -z "${MATOMO_TOKEN}" ] && { echo "✗ Matomo token_auth required."; exit 1; }

    read -rp "Default site ID (idSite, optional, e.g. 1): " MATOMO_SITE_ID
    echo

    _put_dir "${SKILL_DIR}/seo-matomo"
    _put_sed "${SOURCE_DIR}/skills/seo-matomo/SKILL.md" "${SKILL_DIR}/seo-matomo/SKILL.md"
    echo "✓ Installed skill: ${SKILL_DIR}/seo-matomo/SKILL.md"

    _put_dir "${AGENTS_DIR}"
    _put_sed "${SOURCE_DIR}/agents/seo-matomo.md" "${AGENTS_DIR}/seo-matomo.md"
    echo "✓ Installed agent: ${AGENTS_DIR}/seo-matomo.md"

    # Credentials go to matomo.json (0600, atomic) in ~/.config/claude-seo/,
    # or in $CLAUDE_SEO_PROFILE_DIR when it is set, not into
    # ~/.claude/settings.json: settings.json is a general-purpose config
    # file that tooling reads, prints, and syncs, and an API token has no
    # business in it. matomo_auth.py still falls back to the MATOMO_*
    # environment variables, which stays the right choice on a shared machine.
    [ -f "${MATOMO_AUTH}" ] || { echo "✗ ${MATOMO_AUTH} not found."; exit 1; }
    # matomo_auth imports requests: run with the deps its PEP 723 header declares.
    CLAUDE_SEO_SECRET="${MATOMO_TOKEN}" uv run --no-project --quiet --with-requirements "${MATOMO_AUTH}" \
        python - "${MATOMO_AUTH}" "${MATOMO_URL}" "${MATOMO_SITE_ID}" <<'PY'
import importlib.util, os, sys

# PowerShell 5.1 drops an empty string argument to a native command, so the
# optional site ID may simply not arrive. Tolerate that rather than crashing
# the installer after the token has already been typed.
args = sys.argv[1:]
auth_path, url = args[0], args[1]
site = args[2] if len(args) > 2 else ""
token = os.environ["CLAUDE_SEO_SECRET"]  # environment, not argv (ps)
spec = importlib.util.spec_from_file_location("matomo_auth", auth_path)
matomo_auth = importlib.util.module_from_spec(spec)
sys.modules["matomo_auth"] = matomo_auth
spec.loader.exec_module(matomo_auth)

matomo_auth.save_config({
    "matomo_url": url,
    "matomo_token": token,
    "matomo_site_id": site,
})
print("Wrote Matomo credentials to " + matomo_auth.CONFIG_PATH + " (0600)")
PY

    echo
    echo "Done. Verify with:"
    echo "  uv run ~/.claude/skills/seo/scripts/matomo_auth.py --check"
    echo "  uv run ~/.claude/skills/seo/scripts/matomo_report.py check --json"
    echo "MATOMO_URL / MATOMO_API_TOKEN / MATOMO_SITE_ID still override the file."
    echo "Full docs: extensions/matomo/docs/MATOMO-SETUP.md"
}
main "$@"