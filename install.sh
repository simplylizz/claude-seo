#!/usr/bin/env bash
set -euo pipefail

# Claude SEO Installer
# Wraps everything in main() to prevent partial execution on network failure

main() {
    SKILL_DIR="${HOME}/.claude/skills/seo"
    AGENT_DIR="${HOME}/.claude/agents"
    REPO_URL="https://github.com/simplylizz/claude-seo"
    # Pin to a specific release tag to prevent silent updates from main.
    # This default MUST be bumped on every release. CI guard
    # (tests/test_manifest_consistency.py) enforces this matches plugin.json.
    # The fork publishes no release tags, so the default is main.
    # Pin a ref with: CLAUDE_SEO_TAG=<branch-or-tag> bash install.sh
    REPO_TAG="${CLAUDE_SEO_TAG:-main}"

    echo "════════════════════════════════════════"
    echo "║   Claude SEO - Installer             ║"
    echo "║   Claude Code SEO Skill              ║"
    echo "════════════════════════════════════════"
    echo ""

    # Check prerequisites
    if command -v python3 >/dev/null 2>&1; then
        PYTHON_VERSION=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
        echo "✓ Python ${PYTHON_VERSION} detected"
    else
        echo "⚠  Python 3 not found. uv can install it automatically if needed."
    fi
    command -v git >/dev/null 2>&1 || { echo "✗ Git is required but not installed."; exit 1; }

    # Back up previous installation
    BACKUP_DIR=""
    if [ -L "${SKILL_DIR}" ]; then
        # Previous local install left a symlink — just remove it
        rm -f "${SKILL_DIR}"
    elif [ -d "${SKILL_DIR}" ]; then
        BACKUP_DIR=$(mktemp -d)
        for item in "${SKILL_DIR}"/*; do
            [ -e "${item}" ] || [ -L "${item}" ] || continue
            mv "${item}" "${BACKUP_DIR}/"
        done
        # Also grab dotfiles
        for item in "${SKILL_DIR}"/.[!.]*; do
            [ -e "${item}" ] || [ -L "${item}" ] || continue
            mv "${item}" "${BACKUP_DIR}/"
        done
    fi

    # Restore backup on failure, clean up on success
    cleanup() {
        local exit_code=$?
        if [ ${exit_code} -ne 0 ] && [ -n "${BACKUP_DIR}" ] && [ -d "${BACKUP_DIR}" ]; then
            echo "✗ Install failed, restoring previous installation..."
            for item in "${BACKUP_DIR}"/*; do
                [ -e "${item}" ] || [ -L "${item}" ] || continue
                mv "${item}" "${SKILL_DIR}/"
            done
            for item in "${BACKUP_DIR}"/.[!.]*; do
                [ -e "${item}" ] || [ -L "${item}" ] || continue
                mv "${item}" "${SKILL_DIR}/"
            done
        fi
        [ -n "${BACKUP_DIR}" ] && rm -rf "${BACKUP_DIR}" || true
        [ -n "${TEMP_DIR:-}" ] && rm -rf "${TEMP_DIR}" || true
    }
    trap cleanup EXIT

    # Create directories
    mkdir -p "${SKILL_DIR}"
    mkdir -p "${AGENT_DIR}"

    # Detect if running from a local git repo checkout
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    LOCAL_REPO=""
    TEMP_DIR=""
    if [ -f "${SCRIPT_DIR}/skills/seo/SKILL.md" ] && [ -d "${SCRIPT_DIR}/agents" ]; then
        echo "✓ Local repo detected at ${SCRIPT_DIR}, installing via symlinks"
        LOCAL_REPO="${SCRIPT_DIR}"
        SOURCE_DIR="${SCRIPT_DIR}"
    else
        TEMP_DIR=$(mktemp -d)
        echo "↓ Downloading Claude SEO (${REPO_TAG})..."
        git clone --depth 1 --branch "${REPO_TAG}" "${REPO_URL}" "${TEMP_DIR}/claude-seo" 2>/dev/null
        SOURCE_DIR="${TEMP_DIR}/claude-seo"
    fi

    # Cross-skill reference paths (${CLAUDE_PLUGIN_ROOT}/skills/...) are opened
    # with the Read tool, and Claude Code substitutes the variable only in plugin
    # installs. A symlink install therefore links every file except the docs
    # that carry such a path: those are installed as copies with the path made
    # absolute (re-run ./install.sh after editing one of them).
    PLUGIN_SKILLS_TOKEN='${CLAUDE_PLUGIN_ROOT}/skills/'
    skills_root_esc=$(printf '%s' "${HOME}/.claude/skills/" | sed 's/[#&\\]/\\&/g')
    has_token() {  # file or directory holding a .md with the token
        grep -rqF --include='*.md' "${PLUGIN_SKILLS_TOKEN}" "$1" 2>/dev/null
    }
    rewrite_copy() {  # src dst: copy a doc with the cross-skill path made absolute
        sed -e "s#\${CLAUDE_PLUGIN_ROOT}/skills/#${skills_root_esc}#g" "$1" > "$2"
    }
    link_tree() {  # src dst: symlink, splitting directories that hold token docs
        local src="${1%/}" dst="$2" child
        [ -L "${dst}" ] && rm -f "${dst}"
        if [ -d "${src}" ] && has_token "${src}"; then
            rm -rf "${dst}"
            mkdir -p "${dst}"
            for child in "${src}/"* "${src}/".[!.]*; do
                [ -e "${child}" ] || continue
                link_tree "${child}" "${dst}/$(basename "${child}")"
            done
        elif [ -f "${src}" ] && [ "${src%.md}" != "${src}" ] && has_token "${src}"; then
            rm -f "${dst}"
            rewrite_copy "${src}" "${dst}"
        else
            rm -rf "${dst}" 2>/dev/null || true
            ln -sf "${src}" "${dst}"
        fi
    }

    # Helper: symlink (local) or copy (remote)
    install_item() {
        local src="$1" dst="$2"
        # Remove stale symlinks so cp doesn't write through them into the repo
        [ -L "${dst}" ] && rm -f "${dst}"
        if [ -n "${LOCAL_REPO}" ]; then
            link_tree "${src}" "${dst}"
        else
            cp -rf "${src}" "${dst}"
        fi
    }

    # Install skill files
    echo "→ Installing skill files..."
    for item in "${SOURCE_DIR}/skills/seo/"*; do
        install_item "${item}" "${SKILL_DIR}/$(basename "${item}")"
    done

    # Install sub-skills (skip seo — it's SKILL_DIR, handled above)
    if [ -d "${SOURCE_DIR}/skills" ]; then
        for skill_dir in "${SOURCE_DIR}/skills"/*/; do
            skill_name=$(basename "${skill_dir}")
            [ "${skill_name}" = "seo" ] && continue
            target="${HOME}/.claude/skills/${skill_name}"
            # Remove stale symlinks so cp doesn't write through them
            [ -L "${target}" ] && rm -f "${target}"
            if [ -n "${LOCAL_REPO}" ]; then
                link_tree "${skill_dir}" "${target}"
            else
                mkdir -p "${target}"
                cp -rf "${skill_dir}"* "${target}/"
            fi
        done
    fi

    # Install schema templates
    if [ -d "${SOURCE_DIR}/schema" ]; then
        install_item "${SOURCE_DIR}/schema" "${SKILL_DIR}/schema"
    fi

    # Install deterministic data files consumed by bundled scripts (e.g.
    # seo_updates.py reads data/google-updates.json beside scripts/).
    if [ -d "${SOURCE_DIR}/data" ]; then
        install_item "${SOURCE_DIR}/data" "${SKILL_DIR}/data"
    fi

    # Install reference docs
    if [ -d "${SOURCE_DIR}/pdf" ]; then
        install_item "${SOURCE_DIR}/pdf" "${SKILL_DIR}/pdf"
    fi

    # Install agents
    echo "→ Installing subagents..."
    for agent in "${SOURCE_DIR}/agents/"*.md; do
        [ -f "${agent}" ] || continue
        install_item "${agent}" "${AGENT_DIR}/$(basename "${agent}")"
    done

    # Install shared scripts
    if [ -d "${SOURCE_DIR}/scripts" ]; then
        install_item "${SOURCE_DIR}/scripts" "${SKILL_DIR}/scripts"
    fi

    # Install hooks
    if [ -d "${SOURCE_DIR}/hooks" ]; then
        install_item "${SOURCE_DIR}/hooks" "${SKILL_DIR}/hooks"
    fi

    # Install extensions (optional add-ons: dataforseo, banana)
    if [ -d "${SOURCE_DIR}/extensions" ]; then
        echo "=> Installing extensions..."
        for ext_dir in "${SOURCE_DIR}/extensions"/*/; do
            [ -d "${ext_dir}" ] || continue
            ext_name=$(basename "${ext_dir}")
            # Extension skills
            if [ -d "${ext_dir}skills" ]; then
                for ext_skill in "${ext_dir}skills"/*/; do
                    [ -d "${ext_skill}" ] || continue
                    ext_skill_name=$(basename "${ext_skill}")
                    target="${HOME}/.claude/skills/${ext_skill_name}"
                    [ -L "${target}" ] && rm -f "${target}"
                    if [ -n "${LOCAL_REPO}" ]; then
                        link_tree "${ext_skill}" "${target}"
                    else
                        mkdir -p "${target}"
                        cp -rf "${ext_skill}"* "${target}/"
                    fi
                done
            fi
            # Extension agents
            if [ -d "${ext_dir}agents" ]; then
                for agent in "${ext_dir}agents/"*.md; do
                    [ -f "${agent}" ] || continue
                    install_item "${agent}" "${AGENT_DIR}/$(basename "${agent}")"
                done
            fi
            # Extension references
            if [ -d "${ext_dir}references" ]; then
                if [ -n "${LOCAL_REPO}" ]; then
                    mkdir -p "${SKILL_DIR}/extensions/${ext_name}"
                    install_item "${ext_dir}references" "${SKILL_DIR}/extensions/${ext_name}/references"
                else
                    mkdir -p "${SKILL_DIR}/extensions/${ext_name}/references"
                    cp -rf "${ext_dir}references/"* "${SKILL_DIR}/extensions/${ext_name}/references/"
                fi
            fi
            # Extension scripts
            if [ -d "${ext_dir}scripts" ]; then
                if [ -n "${LOCAL_REPO}" ]; then
                    mkdir -p "${SKILL_DIR}/extensions/${ext_name}"
                    install_item "${ext_dir}scripts" "${SKILL_DIR}/extensions/${ext_name}/scripts"
                else
                    mkdir -p "${SKILL_DIR}/extensions/${ext_name}/scripts"
                    cp -rf "${ext_dir}scripts/"* "${SKILL_DIR}/extensions/${ext_name}/scripts/"
                fi
            fi
        done
    fi

    # Copied installs have no ${CLAUDE_PLUGIN_ROOT}. Script calls already fall
    # back to ~/.claude/skills/seo via ${CLAUDE_PLUGIN_ROOT:-...}, but
    # cross-skill reference paths are opened with the Read tool, which does not
    # expand variables, so rewrite ${CLAUDE_PLUGIN_ROOT}/skills/ to the absolute
    # skills directory in the files this install copied. (Symlink installs got
    # rewritten copies of those docs from link_tree above.)
    if [ -z "${LOCAL_REPO}" ]; then
        rewrite_doc() {
            local doc="$1" temp_doc="$1.claude-seo-tmp"
            sed -e "s#\${CLAUDE_PLUGIN_ROOT}/skills/#${skills_root_esc}#g" "${doc}" > "${temp_doc}"
            mv "${temp_doc}" "${doc}"
        }
        # Only the skill directories this install created (named after the
        # source tree), never someone else's seo-prefixed skill. The trailing
        # slash makes find follow a symlinked skills directory.
        for skill_src in "${SOURCE_DIR}/skills/"*/ "${SOURCE_DIR}/extensions/"*/skills/*/; do
            [ -d "${skill_src}" ] || continue
            skill_dst="${HOME}/.claude/skills/$(basename "${skill_src}")"
            [ -d "${skill_dst}" ] || continue
            while IFS= read -r -d '' doc; do
                rewrite_doc "${doc}"
            done < <(find "${skill_dst}/" -type f -name '*.md' -print0)
        done
        for agent in "${SOURCE_DIR}/agents/"*.md "${SOURCE_DIR}/extensions/"*/agents/*.md; do
            [ -f "${agent}" ] || continue
            doc="${AGENT_DIR}/$(basename "${agent}")"
            [ -f "${doc}" ] && rewrite_doc "${doc}"
        done
    fi

    # Check for uv (required for running scripts via PEP 723 inline metadata)
    if command -v uv >/dev/null 2>&1; then
        echo "  ✓ uv detected -- scripts will auto-resolve dependencies via PEP 723"
        echo "→ Installing Playwright browsers (optional, for visual analysis)..."
        uv run --with playwright python -m playwright install chromium 2>/dev/null || \
            echo "  ⚠  Playwright browser install failed. Visual analysis will use WebFetch fallback."
    else
        echo "  ⚠  uv not found. Install it: https://docs.astral.sh/uv/getting-started/installation/"
        echo "     Scripts use PEP 723 inline metadata and require 'uv run' to execute."
    fi

    echo ""
    echo "✓ Claude SEO installed successfully!"
    if [ -n "${LOCAL_REPO}" ]; then
        echo "  Mode: local symlinks (changes in repo are live)"
    else
        echo "  Mode: copied from ${REPO_TAG}"
    fi
    echo ""
    echo "Usage:"
    echo "  1. Start Claude Code:  claude"
    echo "  2. Run commands:       /seo audit https://example.com"
    echo ""
    echo "To uninstall: curl -fsSL ${REPO_URL}/raw/main/uninstall.sh | bash"
}

main "$@"
