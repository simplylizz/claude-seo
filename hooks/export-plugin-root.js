#!/usr/bin/env node
// SessionStart hook: make the plugin root visible to the Bash tool.
//
// Skills and agents run scripts as
//   uv run "${CLAUDE_PLUGIN_ROOT:-$HOME/.claude/skills/seo}/scripts/<name>.py"
// Claude Code substitutes only the exact ${CLAUDE_PLUGIN_ROOT} token in plugin
// skill and agent text, and does not put the variable in the Bash tool's
// environment, so in a plugin install that form would fall back to the manual
// install path, which does not exist there. Claude Code sources the file named
// by CLAUDE_ENV_FILE before each Bash command, so exporting the root there makes
// the shell expand the fallback form to the plugin. Manual installs never run
// this hook and keep using the fallback path.
//
// Best effort: any problem exits 0 without output, so a session never fails to
// start because of this hook.
"use strict";

const fs = require("fs");

function main() {
  const envFile = process.env.CLAUDE_ENV_FILE;
  const root = process.env.CLAUDE_PLUGIN_ROOT;
  if (!envFile || !root || /[\r\n\0]/.test(root)) {
    return;
  }
  // Single-quote for the shell; an embedded ' becomes '\''.
  const quoted = "'" + root.replace(/'/g, "'\\''") + "'";
  fs.appendFileSync(envFile, `export CLAUDE_PLUGIN_ROOT=${quoted}\n`, { encoding: "utf8" });
}

try {
  main();
} catch (_err) {
  // Ignore: the fallback path still works for manual installs.
}
process.exit(0);
