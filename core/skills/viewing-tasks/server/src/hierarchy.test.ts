import { describe, it, expect } from "vitest";
import { readFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import vm from "node:vm";

// Load static/shared.js (a browser IIFE) into a sandbox with minimal globals and
// return the Waggle namespace it exposes.
function loadWaggle(): any {
  const here = dirname(fileURLToPath(import.meta.url));
  const src = readFileSync(join(here, "..", "static", "shared.js"), "utf8");
  const noop = () => {};
  const document = {
    getElementById: () => null,
    querySelector: () => null,
    querySelectorAll: () => [],
    addEventListener: noop,
  };
  const window: any = {};
  vm.runInNewContext(src, { window, document, navigator: {}, setTimeout, clearTimeout, console });
  return window.Waggle;
}

const W = loadWaggle();
const task = (id: string, extra: Record<string, unknown> = {}) => ({ id, title: id, status: "Ready", parentTaskId: null, ...extra });

describe("buildHierarchy: Group Anchor", () => {
  it("links members to their anchor and the anchor to its members", () => {
    const h = W.buildHierarchy([task("A"), task("T1", { groupAnchorId: "A" }), task("T2", { groupAnchorId: "A" })]);
    expect(h.anchorOf.T1.id).toBe("A");
    expect(h.anchorOf.T2.id).toBe("A");
    expect(h.membersOf.A.map((t: any) => t.id)).toEqual(["T1", "T2"]);
  });

  it("treats an omitted groupAnchorId (older payload) as not grouped", () => {
    const h = W.buildHierarchy([task("A"), task("T1")]);
    expect(h.anchorOf).toEqual({});
    expect(h.membersOf).toEqual({});
  });

  it("treats a null groupAnchorId as not grouped", () => {
    const h = W.buildHierarchy([task("A"), task("T1", { groupAnchorId: null })]);
    expect(h.anchorOf).toEqual({});
    expect(h.membersOf).toEqual({});
  });

  it("ignores a self reference", () => {
    const h = W.buildHierarchy([task("A", { groupAnchorId: "A" })]);
    expect(h.anchorOf).toEqual({});
    expect(h.membersOf).toEqual({});
  });

  it("does not resolve an anchor that is not in the loaded set", () => {
    const h = W.buildHierarchy([task("T1", { groupAnchorId: "missing" })]);
    expect(h.anchorOf.T1).toBeUndefined();
    expect(h.membersOf.missing).toBeUndefined();
  });

  it("keeps Parent Task hierarchy separate from grouping", () => {
    const h = W.buildHierarchy([task("P"), task("C", { parentTaskId: "P" }), task("T1", { groupAnchorId: "P" })]);
    expect(h.childrenOf.P.map((t: any) => t.id)).toEqual(["C"]);
    expect(h.membersOf.P.map((t: any) => t.id)).toEqual(["T1"]);
    expect(h.parentOf.T1).toBeUndefined();
  });
});
