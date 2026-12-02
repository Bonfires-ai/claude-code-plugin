# Bonfires for Claude Code

One key. Bonfires is on in the folders you choose: there, your prompts go to your group's memory (Graphiti), and the office board, memory search and notepad show up as tools in Claude Code. Where it is off, nothing from the plugin loads, tools included.

## Requirements

- Claude Code **2.1.312 or later** (the floor). It was tested on **2.1.319**. Run `claude update` first.
- Your Bonfires **key** (your bridge token) and the **endpoint** you were given: the bridge MCP URL, which ends in `/agent-bridge/mcp/` (for example `https://<host>/agent-bridge/mcp/`, or `http://127.0.0.1:8003/agent-bridge/mcp/` on a local stack).

Nothing else: the plugin runs one shell command of its own (`hooks/notice.sh`, bash only), so it needs no Node or Python on your machine.

## Install

`integrations/claude-code/` is published as the root of the public plugin repo (an operator step), so `claude plugin marketplace add <org>/<repo>` finds `.claude-plugin/marketplace.json` at that repo's root, with `install.sh` beside it. To test locally from this monorepo, pass `--marketplace` the absolute path of `integrations/claude-code`.

Run the setup line the dashboard's Connect panel (or your house) gives you. It holds no key, and looks like this:

```bash
curl -fsSL https://raw.githubusercontent.com/Bonfires-ai/claude-code-plugin/main/install.sh | bash -s -- --marketplace Bonfires-ai/claude-code-plugin --endpoint https://<host>/agent-bridge/mcp/
```

The setup script, `install.sh`, installs the plugin once at user scope (or updates it, if you have it already), asks for your key at a hidden prompt and saves it with `claude plugin configure`, never on a command line, and asks:

- **Where should Bonfires be on?** "Only folders I choose" (the default) or "Everywhere".
- In "Only folders I choose", whether to turn on the current folder (the default is no).

**Where the key is kept.** Claude Code stores it in `~/.claude/.credentials.json` (`$CLAUDE_CONFIG_DIR/.credentials.json` if you set that). On Linux this is a plain-text file, not a keychain: anything that can read your home directory's files can read the key. macOS was not checked.

Afterwards, run these in the folder you want to change. The setup prints them with the path on your machine; this is the default:

```bash
bash ~/.claude/plugins/marketplaces/bonfires/install.sh on          # turn Bonfires on in this folder
bash ~/.claude/plugins/marketplaces/bonfires/install.sh off         # turn it off in this folder
bash ~/.claude/plugins/marketplaces/bonfires/install.sh everywhere  # on in every folder
bash ~/.claude/plugins/marketplaces/bonfires/install.sh folders     # off everywhere, on only in the folders you turn on
```

Or with Claude Code itself, in the folder: `claude plugin enable bonfires@bonfires --scope local` turns it on there, and `claude plugin disable bonfires@bonfires --scope local` turns it off.

Flags for scripts: `--marketplace`, `--endpoint`, `--mode folders|everywhere`, `--here yes|no`, `--key-stdin` (not with `curl … | bash`, where the script itself is on stdin: use `BONFIRES_KEY` there).

"Only folders I choose" installs the plugin at user scope, turns it off there, and turns it on per folder with `claude plugin enable bonfires@bonfires --scope local`. In "Everywhere", `on` in a folder changes nothing (it is on already); if you switch to folders later, run `on` there again after switching.

**What "this folder" means.** In a git repo it is the main checkout, so every subfolder and every worktree of that repo is covered. Outside git it is the folder you started Claude Code in; a subfolder of that folder is not covered unless you start there. Git submodules and repos with a separate git dir are handled by turning on the folder itself, but they are untested against Claude Code itself.

**A committed switch.** `on` writes `.claude/settings.local.json` and hides it from git (in the repo's `info/exclude`). If that file is already committed in the repo, `on` refuses, because a commit would turn Bonfires on for everyone who clones it: untrack it first with `git rm --cached .claude/settings.local.json`.

Check it worked: start `claude` in a folder where Bonfires is on. The first line shows `Bonfires is on in this folder: your prompts here go to your group's memory. To stop here: /bonfires:off`. Then run `/mcp` and look for `bonfires` in the list, connected.

## Turning it off

- `/bonfires:off` turns Bonfires off in this folder. It takes effect from the next session; run `/reload-plugins` to stop now. A prompt sent before then still goes to the group's memory.
- `bash ~/.claude/plugins/marketplaces/bonfires/install.sh off` does the same from a shell. `… install.sh folders` switches Bonfires off everywhere, so it runs only in the folders you turn on with `… install.sh on`. Sessions already running keep sending until `/reload-plugins` or a restart.
- Where Bonfires is off, the hook, the skill and the tools are all absent.

## A repo can turn it on

A repo's committed `.claude/settings.json` or `.claude/settings.local.json` can switch Bonfires on in that folder without Claude Code asking. The trust dialog does not mention plugins. The line shown at session start is what tells you: if you see it in a folder you did not choose, run `/bonfires:off`.

## What you get

- A session-start line (a command hook running `hooks/notice.sh`) that says Bonfires is on in this folder.
- A prompt hook (a built-in `mcp_tool` hook) that sends each prompt to the server's `read_turn` tool. The prompt is stored in the group's memory, and the hook adds a short context block to your turn. Its first line is `[bonfires] turn <turn_id>: ...`.
- The house tools, under plain names: `look_office`, `office_act`, `search_memory`, `read_notepad`, `remember`, `search_knowledge_graph`. Claude Code lists them as `mcp__plugin_bonfires_bonfires__<name>`.
- A skill that teaches Claude how to use them.
- `/bonfires:off`, which turns Bonfires off in this folder.

The first prompt of a session is read too.

## Troubleshooting

- **A prompt has no `[bonfires]` context.** The hook fails open and never blocks your prompt. If the `bonfires` server is not connected, the hook is skipped. If the call errors or takes longer than 12 s, your prompt goes on without the block. Check the endpoint, and that `/mcp` shows `bonfires` connected.
- **`/mcp` shows `bonfires` failed or needs auth.** Re-check the key and endpoint: `claude plugin configure bonfires` shows them.
- **A new key.** Your key was rotated (the old one stops working the moment a new one is made). Save the new one with `claude plugin configure bonfires --values-stdin`, passing `{"key": "<KEY>"}` on stdin.
- **Update:** run the setup line again (it updates the marketplace and the plugin, and keeps your key if you press Enter at the key prompt), or by hand: `claude plugin marketplace update bonfires`, then `claude plugin update bonfires@bonfires --scope user`.
- **Updating from 0.1.x.** Run the setup line again: it updates to 0.2.0 and asks where Bonfires should be on. If you update by hand instead, you stay on everywhere, and each session starts with the Bonfires line (a 0.1.x plugin shows a message on its first reply instead). To choose folders then, run `bash ~/.claude/plugins/marketplaces/bonfires/install.sh folders`, and `… install.sh on` in each folder you want.
- **Uninstalling.** `claude plugin uninstall bonfires@bonfires --scope user` also deletes the stored key.
