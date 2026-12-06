# Installation Guide

## Prerequisites

- **[uv](https://docs.astral.sh/uv/getting-started/installation/)** for running scripts (installs Python 3.14+ automatically if needed)
- **Git** for cloning the repository
- **Claude Code CLI** installed and configured
- **Node.js** on your `PATH`. Every plugin hook in `hooks/hooks.json`, including the PreToolUse security and DataForSEO budget guard, is started through `node`; without it the hooks do not run and tool calls go through unguarded. Any current Node.js release runs the hooks; extensions that install an MCP server or Unlighthouse require Node.js 22 or newer

## Quick Install

### Plugin Install (Claude Code 1.0.33+)

The recommended path. Inside Claude Code:

```
/plugin marketplace add simplylizz/claude-seo
/plugin install claude-seo@simplylizz-claude-seo
```

### Manual Install (Unix, macOS, Linux)

```bash
git clone --depth 1 https://github.com/simplylizz/claude-seo.git
bash claude-seo/install.sh
```

Review-then-run alternative:

```bash
curl -fsSL https://raw.githubusercontent.com/simplylizz/claude-seo/main/install.sh > install.sh
cat install.sh        # review
bash install.sh       # run when satisfied
rm install.sh
```

### Manual Install (Windows, PowerShell)

```powershell
git clone --depth 1 https://github.com/simplylizz/claude-seo.git
powershell -ExecutionPolicy Bypass -File claude-seo\install.ps1
```

The Windows path uses `git clone` rather than `irm | iex` because Claude Code's own security guardrails flag piped remote-script execution. Inspect `install.ps1` before running.

## Manual Installation

1. **Clone the repository**

```bash
git clone https://github.com/simplylizz/claude-seo.git
cd claude-seo
```

2. **Run the installer**

```bash
./install.sh
```

3. **Ensure `uv` is installed**

Scripts use PEP 723 inline metadata -- `uv run` resolves dependencies automatically. No venv or pip install needed.

```bash
# macOS
brew install uv

# Linux / macOS (without Homebrew)
curl -LsSf https://astral.sh/uv/install.sh | sh
```

Chromium runs with its sandbox wherever the system can start it. On Ubuntu
23.10 and later, in most containers and as root it cannot, so pages are
rendered without the sandbox and a warning says so (`"sandbox": false` in JSON
results). Set `CLAUDE_SEO_CHROMIUM_REQUIRE_SANDBOX=1` to fail instead. See
[Troubleshooting](TROUBLESHOOTING.md) for how to enable the sandbox.

## Installation Paths

The installer copies files to:

| Component | Path |
|-----------|------|
| Main skill | `~/.claude/skills/seo/` |
| Sub-skills | `~/.claude/skills/seo-*/` |
| Subagents | `~/.claude/agents/seo-*.md` |

## Verify Installation

1. Start Claude Code:

```bash
claude
```

2. Check that the skill is loaded:

```
/seo
```

You should see a help message or prompt for a URL.

## Uninstallation

If installed as a plugin:

```
/plugin uninstall claude-seo@simplylizz-claude-seo
/plugin marketplace remove simplylizz/claude-seo
```

If installed manually, run the uninstaller from a fresh clone:

```bash
git clone --depth 1 https://github.com/simplylizz/claude-seo.git
bash claude-seo/uninstall.sh
```

`uninstall.sh` removes all installed sub-skills, sub-agents, and the plugin's MCP entries from `~/.claude/settings.json`. Do not maintain a hand-coded `rm` list. The shipped uninstaller is the canonical source.

## Upgrading

To upgrade to the latest version:

```bash
# Uninstall current version
curl -fsSL https://raw.githubusercontent.com/simplylizz/claude-seo/main/uninstall.sh | bash

# Install new version
curl -fsSL https://raw.githubusercontent.com/simplylizz/claude-seo/main/install.sh | bash
```

## Troubleshooting

### "Skill not found" error

Ensure the skill is installed in the correct location:

```bash
ls ~/.claude/skills/seo/SKILL.md
```

If the file doesn't exist, re-run the installer.

### Python dependency errors

Scripts use PEP 723 inline metadata. Run them via `uv run`:

```bash
uv run ~/.claude/skills/seo/scripts/fetch_page.py https://example.com
```

### Playwright screenshot errors

Install Chromium browser:

```bash
uv run --with playwright python -m playwright install chromium
```

### Permission errors on Unix

Make sure scripts are executable:

```bash
chmod +x ~/.claude/skills/seo/scripts/*.py
```
