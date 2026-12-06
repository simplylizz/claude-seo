# Troubleshooting

## Common Issues

### Skill Not Loading

**Symptom:** `/seo` command not recognized

**Solutions:**

1. Verify installation:
```bash
ls ~/.claude/skills/seo/SKILL.md
```

2. Check SKILL.md has proper frontmatter:
```bash
head -5 ~/.claude/skills/seo/SKILL.md
```
Should start with `---` followed by YAML.

3. Restart Claude Code:
```bash
claude
```

4. Re-run installer:
```bash
curl -fsSL https://raw.githubusercontent.com/simplylizz/claude-seo/main/install.sh | bash
```

---

### Python Dependency Errors

**Symptom:** `ModuleNotFoundError: No module named 'requests'`

**Solution:**

Scripts use PEP 723 inline metadata. Ensure you run them via `uv run`:

```bash
uv run ~/.claude/skills/seo/scripts/fetch_page.py https://example.com
```

If `uv` is not installed:
```bash
# macOS
brew install uv

# Linux / macOS (without Homebrew)
curl -LsSf https://astral.sh/uv/install.sh | sh
```

### Playwright Screenshot Errors

**Symptom:** `playwright._impl._errors.Error: Executable doesn't exist`

**Solution:**
```bash
uv run --with playwright python -m playwright install chromium
```

---

### Permission Denied Errors

**Symptom:** `Permission denied` when running scripts

**Solution:**
```bash
chmod +x ~/.claude/skills/seo/scripts/*.py
```

---

---

### Subagent Not Found

**Symptom:** `Agent 'seo-technical' not found`

**Solution:**

1. Verify agent files exist:
```bash
ls ~/.claude/agents/seo-*.md
```

2. Check agent frontmatter:
```bash
head -5 ~/.claude/agents/seo-technical.md
```

3. Re-install agents:
```bash
cp /path/to/claude-seo/agents/*.md ~/.claude/agents/
```

---

### Timeout Errors

**Symptom:** `Request timed out after 30 seconds`

**Solutions:**

1. The target site may be slow: try again
2. Increase timeout in script calls
3. Check your network connection
4. Some sites block automated requests

---

### Schema Validation False Positives

**Symptom:** Hook blocks valid schema

**Check:**

1. Ensure placeholders are replaced
2. Verify @context is `https://schema.org`
3. Check for deprecated types (HowTo, SpecialAnnouncement)
4. Validate at [Google's Rich Results Test](https://search.google.com/test/rich-results)

---

### Slow Audit Performance

**Symptom:** Full audit takes too long

**Solutions:**

1. Audit crawls up to 500 pages: large sites take time
2. Subagents run in parallel to speed up analysis
3. For faster checks, use `/seo page` on specific URLs
4. Check if site has slow response times

---

## Getting Help

1. **Check the docs:** Review [COMMANDS.md](COMMANDS.md) and [ARCHITECTURE.md](ARCHITECTURE.md)

2. **GitHub Issues:** Report bugs at the repository

3. **Logs:** Check Claude Code's output for error details

## Debug Mode

To see detailed output, check Claude Code's internal logs or run scripts directly:

```bash
# Test fetch
uv run ~/.claude/skills/seo/scripts/fetch_page.py https://example.com

# Test parse
uv run ~/.claude/skills/seo/scripts/parse_html.py page.html --json

# Test screenshot
uv run ~/.claude/skills/seo/scripts/capture_screenshot.py https://example.com
```

### Chromium Sandbox Warning

**Symptom:** rendering, screenshots or visual analysis work, but stderr shows
`claude-seo warning: Chromium's sandbox is unavailable on this system, so the
page is rendered without it` (or `running as root`, or `disabled by
CLAUDE_SEO_CHROMIUM_NO_SANDBOX`), and the JSON result has `"sandbox": false`.

**Cause:** Claude SEO starts Chromium with its sandbox wherever the system can
start it. Some systems cannot:

- **Ubuntu 23.10 and later** (and GitHub's Ubuntu runners): AppArmor blocks
  unprivileged user namespaces by default, which the sandbox needs.
- **Docker and other containers:** the default seccomp profile blocks user
  namespaces, and most images run as root.
- **root:** Chromium does not run sandboxed as root.

There the browser is launched once more without the sandbox, behind the same
egress guard. The audit still works, but a browser exploit served by an audited
page is not contained (as root, it runs as root).

**Solution:** to get the sandbox back:

- Ubuntu: follow Chromium's guide on AppArmor user namespace restrictions:
  <https://chromium.googlesource.com/chromium/src/+/main/docs/security/apparmor-userns-restrictions.md>
- Containers: run as a non-root user and allow user namespaces (Playwright's
  Docker guide ships a seccomp profile for this).
- root: run Claude SEO as a regular user.

Two environment variables change the policy:

| Variable | Effect |
|----------|--------|
| `CLAUDE_SEO_CHROMIUM_REQUIRE_SANDBOX=1` | Strict mode: never render without the sandbox; fail instead |
| `CLAUDE_SEO_CHROMIUM_NO_SANDBOX=1` | Skip the sandbox attempt (the warning still appears) |

Accepted values are `1`, `true`, `yes` and `on`.

---
