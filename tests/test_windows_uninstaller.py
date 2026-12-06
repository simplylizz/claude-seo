"""Static contracts for the Windows manual uninstaller."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def test_uninstaller_counts_removed_items_in_main_scope() -> None:
    """Pipeline child scopes must not lose counts before the summary is printed."""
    text = (ROOT / "uninstall.ps1").read_text(encoding="utf-8")

    assert "foreach ($subSkill in @(Get-ChildItem" in text
    assert "foreach ($agentFile in @(Get-ChildItem" in text
    assert "$removedSkills++" in text
    assert "$removedAgents++" in text
    assert "$script:removedSkills++" not in text
    assert "$script:removedAgents++" not in text
