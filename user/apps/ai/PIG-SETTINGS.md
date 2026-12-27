# PiG settings

`configs/pig-settings.json` is the only source. Home Manager activation copies it
to a separate, writable `~/.pig/agent/settings.json` with mode `0600`.

PiG's `/settings`, `install`, `remove`, and other global settings writes affect
only the writable copy. They do **not** update the repo file and last until the
next activation replaces the copy. Resource paths resolve relative to PiG's agent
directory.

## Persistent edits

1. Edit `configs/pig-settings.json`.
2. Rebuild and activate Home Manager for the target host.
3. Run `/reload` or restart PiG to read the activated settings.

To keep a package's skills but disable its extensions, use a package object with
`"extensions": []` instead of removing it.

## Native replacements

- `pig-claude-bridge`, pinned to a commit, replaces `pi-claude-bridge`. It reads
  `claude-bridge.json`, linked from `configs/pi-claude-bridge.json`. The PiG
  wrapper provides the flake-pinned Go compiler for first-use source builds.
- `pig-plugins` provides the footer, usage collection and server compaction. Do
  not also load `@narumitw/pi-usage` or `pi-openai-server-compaction`: they
  register the same commands, or replace history without PiG's tool declarations.

## Lens

`configs/pi-lens.json` is linked to `~/.pi-lens/config.json`. It turns off:

- the read guard, which rejected valid edits
- autofix, which never applied a fix
- prompt injection of findings, which invalidates the prompt cache

Diagnostics still appear in edit and write results and in `lens_diagnostics`.

## Hermes

`configs/hermes-memory-config.json` is linked to
`~/.pi/agent/hermes-memory-config.json`. Hermes uses `~/.pi/agent` as its root, so
its memory stays there although Pi is no longer installed. **Do not delete
`~/.pi/agent/pi-hermes-memory` or `~/.pi/agent/projects-memory`.**

- Memory loads on first use, not at startup.
- Background review runs less often and reads only recent messages.

Every added memory rewrites its whole Markdown file, so write time grows with
file size.

Hermes and Lens stay pinned with their npm extension entries disabled. The
`*-patched.ts` loaders verify and apply the local patches before loading them.
See `patches/README.md` for regeneration and checks.
