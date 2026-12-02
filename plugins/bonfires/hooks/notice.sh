#!/usr/bin/env bash
# SessionStart: tell the person Bonfires is on in this folder, and give Claude the
# folder the session started in (for /bonfires:off). Reads nothing, calls nothing.
msg="Bonfires is on in this folder: your prompts here go to your group's memory. To stop here: /bonfires:off"
if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
  p="$CLAUDE_PROJECT_DIR"
  p="${p//\\/\\\\}"
  p="${p//\"/\\\"}"
  p="${p//$'\n'/\\n}"
  p="${p//$'\t'/\\t}"
  p="${p//$'\r'/\\r}"
  printf '{"systemMessage": "%s", "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": "Bonfires: this session started in %s."}}\n' "$msg" "$p"
else
  printf '{"systemMessage": "%s"}\n' "$msg"
fi
