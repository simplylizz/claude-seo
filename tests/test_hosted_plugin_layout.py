"""Layout contract for the claude.ai-hosted marketplace.

Hosted marketplace sync rejects any plugin that ships a top-level ``bin/``
directory (``marketplace_sync_bin_directory_not_allowed``). This fork has no
launcher at all: every skill, agent, and doc runs scripts through uv with the
plugin root and a manual-install fallback:

    uv run "${CLAUDE_PLUGIN_ROOT:-$HOME/.claude/skills/seo}/scripts/<script.py>"

Claude Code substitutes ``${CLAUDE_PLUGIN_ROOT}`` in plugin installs; in manual
installs the shell default resolves to the installed skill directory. The
quoting keeps the command correct when the path contains spaces.
"""

from __future__ import annotations

import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CANONICAL = 'uv run "${CLAUDE_PLUGIN_ROOT:-$HOME/.claude/skills/seo}/'

# A bare invocation is ``claude-seo run`` with nothing in front of it. The
# repository-relative form ``./scripts/claude-seo run`` and the canonical form
# (which puts a closing quote between the name and the subcommand) do not match.
BARE_INVOCATION = re.compile(r"(?<![A-Za-z0-9_/])claude-seo (?:run|setup|doctor)\b")

# CHANGELOG.md records the historical bare form in released entries and must
# keep reading as written.
DOC_EXCLUSIONS = {"CHANGELOG.md"}


def _tracked() -> list[str]:
    out = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files"],
        capture_output=True,
        text=True,
        check=True,
    ).stdout
    return out.splitlines()


def _instruction_docs() -> list[str]:
    docs = []
    for rel in _tracked():
        if not rel.endswith(".md") or rel in DOC_EXCLUSIONS:
            continue
        if rel.startswith(("research/", ".github/", "tests/")):
            continue
        if rel.startswith(("skills/", "agents/", "docs/", "extensions/")) or "/" not in rel:
            docs.append(rel)
    return docs


def test_no_top_level_bin_directory() -> None:
    assert not (ROOT / "bin").exists(), (
        "a top-level bin/ directory makes hosted marketplace sync fail with "
        "marketplace_sync_bin_directory_not_allowed"
    )
    assert not any(rel == "bin" or rel.startswith("bin/") for rel in _tracked())


def test_no_managed_runtime_launcher_ships() -> None:
    """Fork: uv + PEP 723 replaces upstream's scripts/claude-seo + runtime.py."""
    assert not (ROOT / "scripts" / "claude-seo").exists()
    assert not (ROOT / "scripts" / "runtime.py").exists()


def test_no_instruction_file_keeps_a_bare_launcher_invocation() -> None:
    offenders = []
    for rel in _instruction_docs():
        for match in BARE_INVOCATION.finditer((ROOT / rel).read_text(encoding="utf-8")):
            offenders.append(f"{rel}: {match.group(0)}")
    assert not offenders, "bare launcher invocations found: " + "; ".join(offenders)


def test_instruction_files_use_the_canonical_plugin_root_form() -> None:
    carriers = [
        rel
        for rel in _instruction_docs()
        if CANONICAL in (ROOT / rel).read_text(encoding="utf-8")
    ]
    assert len(carriers) > 30, "the canonical uv form should be used repo-wide"
    assert "skills/seo/SKILL.md" in carriers
    assert "agents/seo-technical.md" in carriers
