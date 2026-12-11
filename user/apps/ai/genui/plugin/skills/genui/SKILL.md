---
name: genui
description: Show data to the user as a terminal UI (tables, charts, metrics, timelines, forms) in a new Rex pane beside the chat, using a json-render spec and the `genui` CLI. Use when the user asks to show, view, chart, visualise or dashboard data, or when a result would read better as a table or chart than as chat text.
---

# genui

`genui` renders a json-render spec with Ink. `genui show` starts it in an hc terminal and adds that terminal to herdr's layout as a pane below this one; the Rex sync draws the split. With `--tab`, or when this terminal isn't in a herdr tab, it opens in a `↳ <tab>` window beside this tab instead. The pane reloads whenever the spec or state file changes.

## Steps

1. Run `genui prompt` once per session to get the spec format and the component catalog. Follow it, with one change: write the spec as one JSON object `{ "root", "elements", "state" }` in a file. JSONL patch lines also work.
2. Get the real data with a command, and save it as JSON in the same folder, e.g. `/tmp/genui/<name>.data.json`. Don't type the data into the spec by hand when a command can produce it (`jq`, `gh --json`, `kubectl -o json`, etc.).
3. Write the spec to `/tmp/genui/<name>.json`. Bind props to the data with `{ "$state": "/path" }` and use `repeat` for lists. Keep layout in the spec and data in the data file.
4. Open it:
   ```bash
   genui show /tmp/genui/<name>.json --state /tmp/genui/<name>.data.json
   ```
   It validates first and prints what's wrong instead of opening a broken pane. Fix and rerun.
5. To update the view, rewrite the spec or data file. The open pane reloads; rerunning `genui show` with the same name just reports the pane is already open.

## Rules

- `Table` rows are records of **strings**: convert numbers with `jq` (`tostring`) before writing the data file.
- A split below the chat is short (often about 15 rows) and the view resizes with it. Content taller than the pane is clipped and scrolls with PgUp/PgDn, so put the key numbers first. Keep fixed widths (Divider, Table columns, charts) under 76 in total, skip `padding`/`gap` on the outer Box, and use `Tabs` or `--tab` for large views. Prefer `Table`, `KeyValue`, `Metric`, `BarChart` and `Sparkline` over long `Text`.
- Show only real data. Never invent sample rows.
- Name panes by topic with `--name` (1–32 of `a-z 0-9 - _`) when showing more than one view.
- Close a pane with `hc kill genui-<name>`: its Rex pane closes and the layout drops it. Panes also close when this session ends.
- Use `--tab` when the view needs more room than a split below the chat gives.
- Outside hc (`HC_TERMINAL_ID` unset), `genui show` prints the `genui view` command for the user to run.
