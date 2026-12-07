"""google_report adds Homebrew/MacPorts lib dirs to ctypes' search on macOS.

Without them, WeasyPrint cannot load Pango/GObject under the standalone Python
builds uv downloads (Homebrew's own Python patches these dirs in itself).
"""
from __future__ import annotations

import sys
import types
from pathlib import Path

_SCRIPTS = str(Path(__file__).resolve().parent.parent / "scripts")
if _SCRIPTS not in sys.path:
    sys.path.insert(0, _SCRIPTS)


import google_report  # noqa: E402


def _run(monkeypatch, platform, existing):
    # A stand-in for ctypes.macholib.dyld: Linux Python builds may lack it.
    fallback = ["/usr/local/lib", "/usr/lib"]
    macholib = types.ModuleType("ctypes.macholib")
    macholib.dyld = types.SimpleNamespace(DEFAULT_LIBRARY_FALLBACK=fallback)
    monkeypatch.setitem(sys.modules, "ctypes.macholib", macholib)
    monkeypatch.setitem(sys.modules, "ctypes.macholib.dyld", macholib.dyld)
    monkeypatch.setattr(google_report.sys, "platform", platform)
    monkeypatch.setattr(google_report.os.path, "isdir", lambda p: p in existing)
    google_report._add_macos_library_dirs()
    google_report._add_macos_library_dirs()  # idempotent
    return fallback


def test_adds_existing_dirs_on_macos(monkeypatch):
    got = _run(monkeypatch, "darwin", {"/opt/homebrew/lib"})
    assert got == ["/usr/local/lib", "/usr/lib", "/opt/homebrew/lib"]


def test_noop_elsewhere(monkeypatch):
    got = _run(monkeypatch, "linux", {"/opt/homebrew/lib", "/opt/local/lib"})
    assert got == ["/usr/local/lib", "/usr/lib"]
