#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import { execFileSync, spawn } from "node:child_process";
import crypto from "node:crypto";
import React from "react";
import { render, Box, Text, useInput, measureElement } from "ink";
import { defineCatalog, compileSpecStream, validateSpec } from "@json-render/core";
import { schema } from "@json-render/ink/schema";
import { standardComponentDefinitions, standardActionDefinitions } from "@json-render/ink/catalog";
import { createRenderer, standardComponents } from "@json-render/ink";

const h = React.createElement;

export const catalog = defineCatalog(schema, {
  components: standardComponentDefinitions,
  actions: standardActionDefinitions,
});

const RULES = [
  "Show only the real data you were given. Never invent sample data; leave a value out if you do not have it.",
  "Put the data the UI shows under /state and bind to it, instead of copying values into props.",
  "The UI is shown in a terminal pane of about 80 columns: keep widths under 76, put the key numbers first since short panes scroll, and prefer Table, KeyValue, BarChart and Sparkline over long Text.",
];

// A spec file is either one JSON spec object or the JSONL patch lines the prompt teaches.
export function parseSpec(text) {
  let obj;
  try {
    obj = JSON.parse(text);
  } catch {
    return compileSpecStream(text.trim());
  }
  return obj.root ? obj : compileSpecStream(text.trim());
}

// Returns { spec, error }: error is a readable message when the file can't be shown.
export function loadSpec(specPath, statePath) {
  let spec;
  try {
    spec = parseSpec(fs.readFileSync(specPath, "utf8"));
  } catch (e) {
    return { error: `${specPath}: ${e.message}` };
  }
  if (statePath) {
    try {
      spec.state = { ...(spec.state ?? {}), ...JSON.parse(fs.readFileSync(statePath, "utf8")) };
    } catch (e) {
      return { error: `${statePath}: ${e.message}` };
    }
  }
  // catalog.validate() treats every optional prop as required, so check structure and types only.
  const issues = validateSpec(spec).issues.filter((i) => i.severity === "error").map((i) => i.message);
  for (const [id, el] of Object.entries(spec.elements ?? {})) {
    if (!standardComponentDefinitions[el.type]) issues.push(`Element "${id}" has unknown type "${el.type}"; run \`genui prompt\` for the list.`);
  }
  if (issues.length) return { error: `${specPath} can't be shown:\n${issues.map((m) => "  " + m).join("\n")}` };
  return { spec };
}

const InkRenderer = createRenderer(catalog, standardComponents);

// The pane's size, updated on resize. Clearing first matters: Ink only erases the
// lines it last drew, and the terminal has already rewrapped those at the old width.
function useScreenSize() {
  const size = () => ({ cols: process.stdout.columns || 80, rows: process.stdout.rows || 24 });
  const [s, set] = React.useState(size);
  React.useEffect(() => {
    const onResize = () => {
      process.stdout.write("\x1b[2J\x1b[H");
      set(size());
    };
    process.stdout.on("resize", onResize);
    return () => process.stdout.off("resize", onResize);
  }, []);
  return s;
}

function Viewer({ specPath, statePath, onExit }) {
  const { cols, rows } = useScreenSize();
  const load = () => ({ ...loadSpec(specPath, statePath), rev: Date.now() });
  const [loaded, setLoaded] = React.useState(load);
  React.useEffect(() => {
    const reload = () => setLoaded(load());
    // Editors and Claude's Write replace the file, so watch the folder, not the inode.
    const watchers = [specPath, statePath].filter(Boolean).map((p) =>
      fs.watch(path.dirname(p), (_, name) => name === path.basename(p) && reload()),
    );
    return () => watchers.forEach((w) => w.close());
  }, [specPath, statePath]);

  // Content keeps its natural height (a squeezed Yoga tree overlaps rows) and scrolls
  // with PgUp/PgDn, which no catalog component uses. One row is kept free so the last
  // line's newline never scrolls the top off.
  const content = React.useRef(null);
  const [contentRows, setContentRows] = React.useState(0);
  const [top, setTop] = React.useState(0);
  React.useEffect(() => {
    if (content.current) {
      const { height } = measureElement(content.current);
      if (height !== contentRows) setContentRows(height);
    }
  });
  const clipped = contentRows > rows - 1;
  const viewRows = Math.max(rows - (clipped ? 2 : 1), 1);
  const maxTop = Math.max(contentRows - viewRows, 0);
  const shown = Math.min(top, maxTop);
  useInput((_, key) => {
    if (key.pageDown) setTop(Math.min(shown + viewRows - 1, maxTop));
    if (key.pageUp) setTop(Math.max(shown - viewRows + 1, 0));
  });
  const frame = (child) =>
    h(Box, { width: cols, flexDirection: "column" },
      h(Box, { height: viewRows, overflow: "hidden", flexDirection: "column" },
        h(Box, { ref: content, flexShrink: 0, flexDirection: "column", marginTop: -shown }, child)),
      clipped && h(Text, { dimColor: true }, `lines ${shown + 1}–${Math.min(shown + viewRows, contentRows)} of ${contentRows}  PgUp/PgDn`));
  if (loaded.error) return frame(h(Box, { borderStyle: "round", borderColor: "red", paddingX: 1 }, h(Text, { color: "red" }, loaded.error)));
  return frame(h(InkRenderer, {
    // A new key resets bound state when the file changes, so edits to /state show up.
    key: loaded.rev,
    spec: loaded.spec,
    state: loaded.spec.state ?? {},
    onAction: (name, params) => name === "exit" && onExit(params?.code ?? 0),
  }));
}

// Draws on the alternate screen, as full-screen TUIs do: no scrollback for old frames
// to pile up in, and the shell's screen comes back on exit.
function view(specPath, statePath) {
  process.stdout.write("\x1b[?1049h\x1b[2J\x1b[H");
  process.on("exit", () => process.stdout.write("\x1b[?1049l"));
  const app = render(h(Viewer, { specPath, statePath, onExit: (code) => { app.unmount(); process.exit(code); } }), { exitOnCtrlC: true });
  app.waitUntilExit().then(() => process.exit(0));
}

// Puts newTerm in a pane below callerTerm in herdr's layout doc, splitting the
// caller's block. Returns the edited doc value, or null when no tab shows callerTerm.
export function splitBelow(value, callerTerm, newTerm, newId = (p) => p + crypto.randomBytes(16).toString("hex")) {
  const doc = structuredClone(value);
  const block = (term, weight) => ({ type: "block", id: newId("p"), content: { terminal: term }, size: { weight } });
  const visit = (parent) => {
    const i = (parent.children ?? []).findIndex((c) => c.type === "block" && c.content?.terminal === callerTerm);
    if (i >= 0) {
      const caller = parent.children[i];
      const w = caller.size?.weight ?? 1;
      if (parent.type === "column") {
        caller.size = { weight: w * 0.6 };
        parent.children.splice(i + 1, 0, block(newTerm, w * 0.4));
      } else {
        caller.size = { weight: 0.6 };
        parent.children[i] = { type: "column", id: newId("s"), children: [caller, block(newTerm, 0.4)], size: { weight: w } };
      }
      return true;
    }
    return (parent.children ?? []).some((c) => c.type !== "block" && visit(c));
  };
  for (const space of doc.spaces ?? []) for (const tab of space.tabs ?? []) if (tab.root && visit(tab.root)) return doc;
  return null;
}

// One JSON-RPC call per line over `hc connect`, in order; each call may use the previous result.
async function hcRpc(steps) {
  const proc = spawn("hc", ["connect"], { stdio: ["pipe", "pipe", "ignore"] });
  const lines = [];
  let buf = "";
  let wake = () => {};
  proc.stdout.on("data", (d) => {
    buf += d;
    let i;
    while ((i = buf.indexOf("\n")) >= 0) lines.push(buf.slice(0, i)), (buf = buf.slice(i + 1));
    wake();
  });
  let id = 0;
  const call = async (method, params) => {
    const want = ++id;
    proc.stdin.write(JSON.stringify({ jsonrpc: "2.0", id: want, method, params }) + "\n");
    for (;;) {
      const at = lines.findIndex((l) => JSON.parse(l).id === want);
      if (at >= 0) {
        const msg = JSON.parse(lines.splice(at, 1)[0]);
        if (msg.error) throw Object.assign(new Error(msg.error.message), { kind: msg.error.data?.kind });
        return msg.result;
      }
      await new Promise((res) => (wake = res));
    }
  };
  try {
    return await steps(call);
  } finally {
    proc.stdin.end();
    proc.kill();
  }
}

// Returns true when the pane went into the caller's tab; false leaves it as a helper
// (Rex then shows it in a tab of its own).
async function placeBelowCaller(term) {
  return hcRpc(async (call) => {
    for (let attempt = 0; attempt < 5; attempt++) {
      const { value, version } = await call("doc.get", { name: "herdr-app" });
      const next = splitBelow(value, process.env.HC_TERMINAL_ID, term);
      if (!next) return false;
      try {
        await call("doc.set", { name: "herdr-app", value: next, version });
        return true;
      } catch (e) {
        if (e.kind !== "conflict") throw e;
      }
    }
    return false;
  });
}

async function show(specPath, statePath, name, asTab) {
  const { error } = loadSpec(specPath, statePath);
  if (error) {
    console.error(error);
    process.exit(1);
  }
  const args = ["view", specPath, ...(statePath ? ["--state", statePath] : [])];
  if (!process.env.HC_TERMINAL_ID) {
    console.log(`Not inside an hc terminal. Run it yourself:\n  genui ${args.join(" ")}`);
    return;
  }
  const live = JSON.parse(execFileSync("hc", ["ls", "--json"], { encoding: "utf8" }));
  const list = Array.isArray(live) ? live : live.terminals ?? [];
  if (list.some((t) => t.name === name && t.state === "live")) {
    console.log(`Pane ${name} is already open and reloads on save.`);
    return;
  }
  const run = execFileSync("hc", ["run", "--bg", "--json", "--no-notify", "--name", name, "--label", "genui=1", process.execPath, process.argv[1], ...args], { encoding: "utf8" });
  const where = !asTab && (await placeBelowCaller(JSON.parse(run).address)) ? "below this pane" : "in a tab beside this one";
  console.log(`Opened ${name} ${where}. It reloads when ${specPath} changes.`);
}

function main(argv) {
  const [cmd, file, ...rest] = argv;
  const flag = (n) => {
    const i = rest.indexOf(n);
    return i >= 0 ? rest[i + 1] : undefined;
  };
  const abs = (p) => p && path.resolve(p);
  switch (cmd) {
    case "prompt":
      console.log(catalog.prompt({ customRules: RULES }));
      return;
    case "check": {
      const { error } = loadSpec(abs(file), abs(flag("--state")));
      if (error) {
        console.error(error);
        process.exit(1);
      }
      console.log("ok");
      return;
    }
    case "view":
      return view(abs(file), abs(flag("--state")));
    case "show": {
      const name = flag("--name") ?? "genui-" + path.basename(file).replace(/\.[^.]+$/, "").toLowerCase().replace(/[^a-z0-9_-]/g, "-").slice(0, 26);
      return show(abs(file), abs(flag("--state")), name, rest.includes("--tab"));
    }
    default:
      console.log(`genui: show data as a terminal UI from a json-render spec

  genui prompt                                 print the spec format and component catalog
  genui check <spec> [--state data.json]       validate a spec
  genui view  <spec> [--state data.json]       render here; reloads on save; ctrl+c quits
  genui show  <spec> [--state data.json] [--name n] [--tab]
                                               validate, then open it in a pane below this
                                               one (--tab: in a tab of its own)

A spec is one JSON object {root, elements, state} or JSONL patch lines.
--state merges a JSON file over the spec's state.`);
      process.exit(cmd ? 1 : 0);
  }
}

if (import.meta.url === `file://${fs.realpathSync(process.argv[1])}`) main(process.argv.slice(2));
