import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { computeUnlockedNodeIds, hasCycle } from "../learning-path.service";

/**
 * Tahap Path — unit DAG tanpa DB.
 * Jalankan: npx tsx --test src/modules/learning-paths/__tests__/learning-path.test.ts
 */

describe("learning-path DAG", () => {
  it("linear tidak cycle", () => {
    assert.equal(hasCycle([1, 2, 3], [{ fromNodeId: 1, toNodeId: 2 }, { fromNodeId: 2, toNodeId: 3 }]), false);
  });

  it("circular ditolak", () => {
    assert.equal(hasCycle([1, 2], [{ fromNodeId: 1, toNodeId: 2 }, { fromNodeId: 2, toNodeId: 1 }]), true);
  });

  it("self-loop cycle", () => {
    assert.equal(hasCycle([1], [{ fromNodeId: 1, toNodeId: 1 }]), true);
  });

  it("cabang FE/BE tanpa cycle", () => {
    // HTML(1) -> CSS(2) -> JS(3), CSS -> DB(4), JS -> Full(5), DB -> Full
    const edges = [
      { fromNodeId: 1, toNodeId: 2 },
      { fromNodeId: 2, toNodeId: 3 },
      { fromNodeId: 2, toNodeId: 4 },
      { fromNodeId: 3, toNodeId: 5 },
      { fromNodeId: 4, toNodeId: 5 },
    ];
    assert.equal(hasCycle([1, 2, 3, 4, 5], edges), false);
  });

  it("tambah edge balik jadi cycle", () => {
    const edges = [
      { fromNodeId: 1, toNodeId: 2 },
      { fromNodeId: 2, toNodeId: 3 },
      { fromNodeId: 3, toNodeId: 1 },
    ];
    assert.equal(hasCycle([1, 2, 3], edges), true);
  });
});

describe("learning-path unlock (pure)", () => {
  const N = (id: number, isStart = false) => ({ id, isStart });

  it("requires berantai: hanya start terbuka", () => {
    const unlocked = computeUnlockedNodeIds({
      nodes: [N(1, true), N(2), N(3)],
      edges: [
        { fromNodeId: 1, toNodeId: 2, kind: "requires", dependency: "ALL" },
        { fromNodeId: 2, toNodeId: 3, kind: "requires", dependency: "ALL" },
      ],
      completedNodeIds: new Set<number>(),
      selectedEntryNodeIds: new Set<number>(),
    });
    assert.deepEqual([...unlocked].sort(), [1]);
  });

  it("branch: entry hanya terbuka bila dipilih + from completed", () => {
    const nodes = [N(1, true), N(2), N(3), N(4)];
    const edges = [
      { fromNodeId: 1, toNodeId: 2, kind: "requires", dependency: "ALL" },
      { fromNodeId: 2, toNodeId: 3, kind: "branch", dependency: "ALL" },
      { fromNodeId: 2, toNodeId: 4, kind: "branch", dependency: "ALL" },
    ] as const;
    const base = {
      nodes,
      edges: edges.map((e) => ({ ...e })),
      completedNodeIds: new Set([1, 2]),
      selectedEntryNodeIds: new Set<number>(),
    };
    // Tanpa pilih: entry tetap locked
    assert.deepEqual([...computeUnlockedNodeIds(base)].sort(), [1, 2]);
    // Pilih FE (3): 3 terbuka, 4 tetap locked
    const fe = computeUnlockedNodeIds({ ...base, selectedEntryNodeIds: new Set([3]) });
    assert.ok(fe.has(3) && !fe.has(4));
    // Pilih dua-duanya: keduanya terbuka
    const both = computeUnlockedNodeIds({ ...base, selectedEntryNodeIds: new Set([3, 4]) });
    assert.ok(both.has(3) && both.has(4));
  });

  it("converge ANY: cukup 1 cabang selesai", () => {
    const unlocked = computeUnlockedNodeIds({
      nodes: [N(1, true), N(3), N(4), N(5)],
      edges: [
        { fromNodeId: 3, toNodeId: 5, kind: "converge", dependency: "ANY" },
        { fromNodeId: 4, toNodeId: 5, kind: "converge", dependency: "ANY" },
      ],
      completedNodeIds: new Set([1, 3]),
      selectedEntryNodeIds: new Set([3, 4]),
    });
    assert.ok(unlocked.has(5));
  });

  it("converge ALL: opsi tak-dipilih tidak deadlock (pilih 1 cukup)", () => {
    // Peserta hanya pilih 3; 4 belum pernah terbuka → Full(5) tetap bisa terbuka
    const unlocked = computeUnlockedNodeIds({
      nodes: [N(1, true), N(3), N(4), N(5)],
      edges: [
        { fromNodeId: 3, toNodeId: 5, kind: "converge", dependency: "ALL" },
        { fromNodeId: 4, toNodeId: 5, kind: "converge", dependency: "ALL" },
      ],
      completedNodeIds: new Set([1, 3]),
      selectedEntryNodeIds: new Set([3]),
    });
    assert.ok(unlocked.has(5));
  });

  it("converge ALL: bila keduanya dipilih, wajib keduanya completed", () => {
    const unlocked = computeUnlockedNodeIds({
      nodes: [N(1, true), N(3), N(4), N(5)],
      edges: [
        { fromNodeId: 3, toNodeId: 5, kind: "converge", dependency: "ALL" },
        { fromNodeId: 4, toNodeId: 5, kind: "converge", dependency: "ALL" },
      ],
      completedNodeIds: new Set([1, 3, 4]),
      selectedEntryNodeIds: new Set([3, 4]),
    });
    assert.ok(unlocked.has(5));
  });

  it("orphan tanpa edge tetap locked", () => {
    const unlocked = computeUnlockedNodeIds({
      nodes: [N(1, true), N(9)],
      edges: [],
      completedNodeIds: new Set([1]),
      selectedEntryNodeIds: new Set<number>(),
    });
    assert.ok(!unlocked.has(9));
  });
});
