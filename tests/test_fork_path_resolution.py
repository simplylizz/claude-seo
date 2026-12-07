"""Fork: how `${CLAUDE_PLUGIN_ROOT}` paths resolve in each install mode.

Claude Code substitutes only the exact ``${CLAUDE_PLUGIN_ROOT}`` token in
plugin skill/agent text and does not export it to the Bash tool, so:

* plugin installs: a SessionStart hook exports the root through
  ``CLAUDE_ENV_FILE`` so ``${CLAUDE_PLUGIN_ROOT:-...}`` script calls expand;
* symlink installs (``./install.sh`` from a checkout): docs carrying
  ``${CLAUDE_PLUGIN_ROOT}/skills/`` Read paths are installed as copies with the
  path made absolute; everything else stays linked to the checkout.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
TOKEN = "${CLAUDE_PLUGIN_ROOT}/skills/"
NEEDS_NODE = pytest.mark.skipif(shutil.which("node") is None, reason="node not installed")
NEEDS_POSIX = pytest.mark.skipif(os.name != "posix", reason="bash installer test requires POSIX")


def test_session_start_hook_is_registered() -> None:
    hooks = json.loads((ROOT / "hooks" / "hooks.json").read_text(encoding="utf-8"))["hooks"]
    commands = [h for entry in hooks["SessionStart"] for h in entry["hooks"]]
    assert any(
        h["command"] == "node" and h["args"] == ["${CLAUDE_PLUGIN_ROOT}/hooks/export-plugin-root.js"]
        for h in commands
    )


@NEEDS_NODE
@NEEDS_POSIX
def test_export_hook_writes_a_shell_safe_export(tmp_path: Path) -> None:
    env_file = tmp_path / "env.sh"
    root = "/opt/claude plugins/it's here"
    env = {**os.environ, "CLAUDE_ENV_FILE": str(env_file), "CLAUDE_PLUGIN_ROOT": root}
    subprocess.run(["node", str(ROOT / "hooks" / "export-plugin-root.js")], env=env, check=True)
    out = subprocess.run(
        ["bash", "-c", f'source "{env_file}"; printf %s "${{CLAUDE_PLUGIN_ROOT:-unset}}"'],
        capture_output=True, text=True, check=True,
    ).stdout
    assert out == root


@NEEDS_NODE
def test_export_hook_is_silent_without_an_env_file() -> None:
    env = {k: v for k, v in os.environ.items() if k != "CLAUDE_ENV_FILE"}
    env["CLAUDE_PLUGIN_ROOT"] = "/x"
    proc = subprocess.run(
        ["node", str(ROOT / "hooks" / "export-plugin-root.js")],
        env=env, capture_output=True, text=True,
    )
    assert proc.returncode == 0 and proc.stdout == "" and proc.stderr == ""


@NEEDS_POSIX
def test_symlink_install_rewrites_cross_skill_docs_and_links_the_rest(tmp_path: Path) -> None:
    token_docs = [
        p for p in [*ROOT.glob("agents/*.md"), *ROOT.glob("skills/**/*.md")]
        if TOKEN in p.read_text(encoding="utf-8")
    ]
    assert token_docs, "expected cross-skill Read paths in the docs"
    before = {p: p.read_bytes() for p in token_docs}

    home = tmp_path / "home"
    home.mkdir()
    env = {k: v for k, v in os.environ.items() if k != "CLAUDE_PLUGIN_ROOT"}
    env["HOME"] = str(home)
    proc = subprocess.run(
        ["bash", str(ROOT / "install.sh")], env=env, stdin=subprocess.DEVNULL,
        capture_output=True, text=True, timeout=300,
    )
    assert proc.returncode == 0, proc.stdout + proc.stderr

    installed = home / ".claude"
    leftovers = [
        str(p) for p in installed.rglob("*.md")
        if p.is_file() and TOKEN in p.read_text(encoding="utf-8")
    ]
    assert not leftovers, leftovers
    # The checkout is never written through the links.
    assert all(p.read_bytes() == data for p, data in before.items())
    # A doc with a cross-skill path is a real copy with the absolute path ...
    local = installed / "skills" / "seo-local" / "SKILL.md"
    assert local.is_file() and not local.is_symlink()
    assert f"{home}/.claude/skills/" in local.read_text(encoding="utf-8")
    # ... while code and token-free skills stay live links into the checkout.
    assert (installed / "skills" / "seo" / "scripts").is_symlink()
    assert (installed / "skills" / "seo-sxo").is_symlink()
