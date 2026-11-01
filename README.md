# Bonfires for Claude Code

One key. Every prompt you send goes to your group's memory (Graphiti), and the office board, memory search and notepad show up as tools in Claude Code.

## Requirements

- Claude Code **2.1.312 or later** (the version this was tested on). Run `claude update` first.
- Your Bonfires **key** (your bridge token) and the **endpoint** you were given: the bridge MCP URL, which ends in `/agent-bridge/mcp/` (for example `https://<host>/agent-bridge/mcp/`, or `http://127.0.0.1:8003/agent-bridge/mcp/` on a local stack).

Nothing else: the plugin runs no script of its own, so it needs no Node or Python on your machine.

## Install

`integrations/claude-code/` is published as the root of the public plugin repo (an operator step), so `claude plugin marketplace add <org>/<repo>` finds `.claude-plugin/marketplace.json` at that repo's root. To test locally from this monorepo, use `claude plugin marketplace add ./integrations/claude-code`.

```bash
claude plugin marketplace add <org>/<repo>
claude plugin install bonfires@bonfires --config key=<KEY> --config endpoint=<URL>
```

The key is stored in Claude Code's secure storage, not in a settings file. Note that `--config key=<KEY>` puts it on that one command line, so you may prefer to run `claude plugin install bonfires@bonfires` and let the interactive prompt ask for it.

Check it worked: start `claude`, run `/mcp`, and look for `bonfires` in the list, connected.

## What you get

- A prompt hook (a built-in `mcp_tool` hook) that sends each prompt to the server's `read_turn` tool. The prompt is stored in the group's memory, and the hook adds a short context block to your turn. Its first line is `[bonfires] turn <turn_id>: ...`.
- The house tools, under plain names: `look_office`, `office_act`, `search_memory`, `read_notepad`, `remember`, `search_knowledge_graph`. Claude Code lists them as `mcp__plugin_bonfires_bonfires__<name>`.
- A skill that teaches Claude how to use them.

The first prompt of a session is read too.

## Troubleshooting

- **A prompt has no `[bonfires]` context.** The hook fails open and never blocks your prompt. If the `bonfires` server is not connected, the hook is skipped. If the call errors or takes longer than 12 s, your prompt goes on without the block. Check the endpoint, and that `/mcp` shows `bonfires` connected.
- **`/mcp` shows `bonfires` failed or needs auth.** Re-check the key and endpoint: `claude plugin configure bonfires` shows them.
- **A new key.** Your key was rotated (the old one stops working the moment a new one is made). Save the new one with `claude plugin configure bonfires --values-stdin`, passing `{"key": "<KEY>"}` on stdin.
- **Update:** `claude plugin marketplace update bonfires`, then `claude plugin update bonfires@bonfires`.
