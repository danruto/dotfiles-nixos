import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { parseSpec, loadSpec, splitBelow } from "./genui.mjs";

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "genui-"));
const write = (name, body) => {
  const p = path.join(tmp, name);
  fs.writeFileSync(p, typeof body === "string" ? body : JSON.stringify(body));
  return p;
};
const heading = { type: "Heading", props: { text: { $state: "/title" } }, children: [] };

test("a JSON spec and the same spec as JSONL patches parse alike", () => {
  const spec = { root: "h", elements: { h: heading }, state: { title: "x" } };
  const jsonl = [
    { op: "add", path: "/root", value: "h" },
    { op: "add", path: "/elements/h", value: heading },
    { op: "add", path: "/state/title", value: "x" },
  ].map((l) => JSON.stringify(l)).join("\n");
  assert.deepEqual(parseSpec(JSON.stringify(spec, null, 2)), spec);
  assert.deepEqual(parseSpec(jsonl), spec);
});

test("--state merges over the spec's own state", () => {
  const spec = write("s.json", { root: "h", elements: { h: heading }, state: { title: "old", keep: 1 } });
  const data = write("d.json", { title: "new" });
  assert.deepEqual(loadSpec(spec, data).spec.state, { title: "new", keep: 1 });
});

test("unknown types and missing children are reported, not rendered", () => {
  const spec = write("bad.json", { root: "a", elements: { a: { type: "Nope", props: {}, children: ["b"] } } });
  const { error } = loadSpec(spec);
  assert.match(error, /unknown type "Nope"/);
  assert.match(error, /child "b"/);
});

test("optional props may be left out", () => {
  const spec = write("ok.json", { root: "b", elements: { b: { type: "Box", props: { gap: 1 }, children: [] } } });
  assert.equal(loadSpec(spec).error, undefined);
});

test("broken JSON names the file", () => {
  assert.match(loadSpec(write("broken.json", "{ nope")).error, /broken\.json/);
});

const ids = () => {
  let n = 0;
  return (p) => `${p}${++n}`;
};
const blk = (term, weight, id = term) => ({ type: "block", id, content: { terminal: term }, size: { weight } });
const docOf = (root) => ({ spaces: [{ id: "sp", tabs: [{ id: "tb", root }] }] });

test("in a row, the caller's block becomes a column with the new pane below it", () => {
  const root = { type: "row", id: "tb", children: [blk("t1", 0.5), blk("t2", 0.5)] };
  const out = splitBelow(docOf(root), "t1", "t9", ids()).spaces[0].tabs[0].root;
  assert.deepEqual(out.children[0], {
    type: "column", id: "s1", size: { weight: 0.5 },
    children: [blk("t1", 0.6), blk("t9", 0.4, "p2")],
  });
  assert.deepEqual(out.children[1], blk("t2", 0.5));
});

test("in a column, the new pane is added below the caller without nesting another column", () => {
  const root = { type: "row", id: "tb", children: [{ type: "column", id: "c", size: { weight: 1 }, children: [blk("t1", 1), blk("t2", 1)] }] };
  const col = splitBelow(docOf(root), "t1", "t9", ids()).spaces[0].tabs[0].root.children[0];
  assert.deepEqual(col.children.map((c) => [c.content.terminal, c.size.weight]), [["t1", 0.6], ["t9", 0.4], ["t2", 1]]);
});

test("a caller no tab shows gives null and leaves the doc alone", () => {
  const doc = docOf({ type: "row", id: "tb", children: [blk("t1", 1)] });
  const before = structuredClone(doc);
  assert.equal(splitBelow(doc, "t404", "t9", ids()), null);
  assert.deepEqual(doc, before);
});
