"""Packaging metadata and lint-config guards."""

from __future__ import annotations

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]


def test_pyproject_has_authors_and_keywords() -> None:
    text = (REPO_ROOT / "pyproject.toml").read_text(encoding="utf-8")
    assert 'authors = [' in text
    assert 'name = "Daniel Agrici"' in text
    assert "email =" not in text
    for keyword in ("seo", "claude-code", "schema-markup", "e-e-a-t", "geo"):
        assert f'"{keyword}"' in text


def test_pyproject_has_minimal_ruff_config_only() -> None:
    text = (REPO_ROOT / "pyproject.toml").read_text(encoding="utf-8")
    assert "[tool.ruff]" in text
    assert 'target-version = "py311"' in text
    assert "line-length = 100" in text
    assert "[tool.ruff.lint]" in text
    assert 'select = ["E", "F", "W", "I"]' in text
    assert 'ignore = ["E501"]' in text


def _floor(text: str, package: str) -> tuple[int, ...]:
    match = re.search(rf'"{re.escape(package)}>=([0-9.]+),<', text)
    assert match, f"{package} needs a bounded '>=floor,<ceiling' requirement"
    return tuple(int(part) for part in match.group(1).split("."))


def test_requirements_keep_security_and_compatibility_floors() -> None:
    """Floors may rise (Dependabot bumps) but never fall below these minimums.

    Fork: there is no requirements.txt. The floors live in the pyproject dev
    group and in each script's PEP 723 header, so check every declaration.
    """
    sources = {"pyproject.toml": (REPO_ROOT / "pyproject.toml").read_text(encoding="utf-8")}
    for script in [*REPO_ROOT.glob("scripts/*.py"), *REPO_ROOT.glob("extensions/*/scripts/*.py")]:
        sources[str(script.relative_to(REPO_ROOT))] = script.read_text(encoding="utf-8")
    minimums = {
        "lxml": (6, 1, 3),
        "lxml_html_clean": (0, 4, 5),   # advisories fixed in 0.4.4 and 0.4.5
        "playwright": (1, 63, 0),
        "urllib3": (2, 8, 0),           # three advisories fixed only in 2.8.0
        "numpy": (2, 2, 6),
        "pillow": (13, 0, 0),           # 28 advisories fixed only in 13.0.0
        "google-auth": (2, 58, 1),
        "google-auth-httplib2": (0, 4, 0),
        "google-ads": (33, 0, 0),
    }
    for package, minimum in minimums.items():
        assert _floor(sources["pyproject.toml"], package) >= minimum, f"{package} floor is below {minimum}"
        for rel, text in sources.items():
            if f'"{package}>=' in text:
                assert _floor(text, package) >= minimum, f"{rel}: {package} floor is below {minimum}"
