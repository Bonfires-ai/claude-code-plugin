---
description: Turn Bonfires off in this folder
allowed-tools: Bash(claude plugin disable:*), Bash(cd:*)
---

Turn Bonfires off for the folder this session started in. Do not use the Bash tool's current directory: the shell may have moved.

1. Find the line "Bonfires: this session started in <folder>." in your context (the session-start hook adds it). That folder is the start folder.
2. Run this one command, with the start folder in place of `<folder>`: `cd "<folder>" && claude plugin disable bonfires@bonfires --scope local`. Claude Code finds the repo's main checkout itself, so a subfolder or a worktree is covered.
3. If there is no such line in your context, run `claude plugin disable bonfires@bonfires --scope local` in the current directory instead, and say plainly that you used the current directory, naming it.

Say which folder you turned off. If the command says the plugin is already disabled at local scope, say Bonfires is already off there. Otherwise finish with exactly: Off from the next session; run /reload-plugins to stop now.
