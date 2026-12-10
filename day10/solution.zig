//! Advent of Code 2026 - Day 10: Icy Expanse
//! https://adventofcode.com/2026/day/10
//! Part 1: each region (blank-line separated) is a grid with robots (@),
//! shelters (S), paths (.) and crystals (#). Find the fewest single-step
//! moves that put every robot on its own shelter; multiply the region minimums.
//!
//! Approach: BFS from every robot gives its distance to every shelter (robots
//! can take turns, so they never need to block each other). Then pick the
//! cheapest robot -> shelter assignment with a bitmask DP over used shelters.
//!
//! Part 2 (broadcast mode): every instruction moves all robots at once (a robot
//! facing a crystal stays put). Find the fewest instructions until all robots sit
//! in shelters simultaneously. Each robot lives in its own sealed compartment with
//! one shelter, so robots never collide, but the joint state space is huge.
//!
//! Approach: A* over joint states. The heuristic is the max over robot pairs of the
//! exact pairwise answer (both in shelter at once), precomputed per pair by reverse
//! BFS from the goal pairs. It's admissible, since a full solution solves every pair.
//!
//! Run:  zig run day10/solution.zig
//! Test: zig test day10/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const inf = std.math.maxInt(u32);

const Region = struct {
    rows: [][]const u8,
    w: usize,

    fn open(g: Region, r: usize, c: usize) bool {
        return g.rows[r][c] != '#';
    }
};

/// BFS distances from (sr, sc) over non-crystal tiles; inf = unreachable.
fn bfs(gpa: std.mem.Allocator, g: Region, sr: usize, sc: usize) ![]u32 {
    const h = g.rows.len;
    const dist = try gpa.alloc(u32, h * g.w);
    @memset(dist, inf);
    var queue: std.ArrayListUnmanaged(usize) = .empty;
    defer queue.deinit(gpa);
    dist[sr * g.w + sc] = 0;
    try queue.append(gpa, sr * g.w + sc);
    var head: usize = 0;
    while (head < queue.items.len) : (head += 1) {
        const cur = queue.items[head];
        const r = cur / g.w;
        const c = cur % g.w;
        const steps = [_][2]isize{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };
        for (steps) |d| {
            const nr = @as(isize, @intCast(r)) + d[0];
            const nc = @as(isize, @intCast(c)) + d[1];
            if (nr < 0 or nc < 0 or nr >= @as(isize, @intCast(h)) or nc >= @as(isize, @intCast(g.w))) continue;
            const ur: usize = @intCast(nr);
            const uc: usize = @intCast(nc);
            if (!g.open(ur, uc) or dist[ur * g.w + uc] != inf) continue;
            dist[ur * g.w + uc] = dist[cur] + 1;
            try queue.append(gpa, ur * g.w + uc);
        }
    }
    return dist;
}

/// Minimum total moves for one region.
fn solveRegion(gpa: std.mem.Allocator, text: []const u8) !u64 {
    var rows: std.ArrayListUnmanaged([]const u8) = .empty;
    defer rows.deinit(gpa);
    var robots: std.ArrayListUnmanaged([2]usize) = .empty;
    defer robots.deinit(gpa);
    var shelters: std.ArrayListUnmanaged(usize) = .empty;
    defer shelters.deinit(gpa);

    var it = std.mem.tokenizeAny(u8, text, "\r\n");
    while (it.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t");
        if (rows.items.len > 0 and line.len != rows.items[0].len) return error.RaggedGrid;
        try rows.append(gpa, line);
    }
    if (rows.items.len == 0) return error.EmptyRegion;
    const g = Region{ .rows = rows.items, .w = rows.items[0].len };
    for (g.rows, 0..) |row, r| for (row, 0..) |ch, c| switch (ch) {
        '@' => try robots.append(gpa, .{ r, c }),
        'S' => try shelters.append(gpa, r * g.w + c),
        '.', '#' => {},
        else => return error.BadTile,
    };
    const nr = robots.items.len;
    const ns = shelters.items.len;
    if (nr > ns) return error.NotEnoughShelters;
    if (ns > 20) return error.TooManyShelters; // bitmask DP limit

    // cost[i][j] = BFS distance from robot i to shelter j.
    const cost = try gpa.alloc(u32, nr * ns);
    defer gpa.free(cost);
    for (robots.items, 0..) |rb, i| {
        const dist = try bfs(gpa, g, rb[0], rb[1]);
        defer gpa.free(dist);
        for (shelters.items, 0..) |s, j| cost[i * ns + j] = dist[s];
    }

    // dp[mask] = cheapest way to place the first popcount(mask) robots on shelters `mask`.
    const dp = try gpa.alloc(u64, @as(usize, 1) << @intCast(ns));
    defer gpa.free(dp);
    @memset(dp, std.math.maxInt(u64));
    dp[0] = 0;
    var best: u64 = std.math.maxInt(u64);
    for (dp, 0..) |val, mask| {
        if (val == std.math.maxInt(u64)) continue;
        const i = @popCount(mask);
        if (i == nr) {
            best = @min(best, val);
            continue;
        }
        for (0..ns) |j| {
            const bit = @as(usize, 1) << @intCast(j);
            if (mask & bit != 0) continue;
            const c = cost[i * ns + j];
            if (c == inf) continue;
            dp[mask | bit] = @min(dp[mask | bit], val + c);
        }
    }
    if (best == std.math.maxInt(u64)) return error.Unsolvable;
    return best;
}

/// Split on blank lines and return the per-region minimums.
fn regionCosts(gpa: std.mem.Allocator, text: []const u8) ![]u64 {
    var out: std.ArrayListUnmanaged(u64) = .empty;
    errdefer out.deinit(gpa);
    const normalized = try std.mem.replaceOwned(u8, gpa, text, "\r\n", "\n");
    defer gpa.free(normalized);
    var blocks = std.mem.splitSequence(u8, normalized, "\n\n");
    while (blocks.next()) |block| {
        if (std.mem.trim(u8, block, " \t\n").len == 0) continue;
        try out.append(gpa, try solveRegion(gpa, block));
    }
    return out.toOwnedSlice(gpa);
}

fn part1(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const costs = try regionCosts(gpa, text);
    defer gpa.free(costs);
    var product: u64 = 1;
    for (costs) |c| product = try std.math.mul(u64, product, c);
    return product;
}

// ---------------------------------------------------------------- part 2 ---

const Dir = enum(u2) { up, down, left, right };
const deltas = [4][2]isize{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };

/// One robot's compartment, cells renumbered 0..len-1.
const Compartment = struct {
    next: [][4]u16, // next[cell][dir] = cell after a broadcast move
    shelter: []bool,
    start: u16,

    fn deinit(c: Compartment, gpa: std.mem.Allocator) void {
        gpa.free(c.next);
        gpa.free(c.shelter);
    }
    fn len(c: Compartment) usize {
        return c.next.len;
    }
};

fn buildCompartment(gpa: std.mem.Allocator, g: Region, sr: usize, sc: usize) !Compartment {
    const h = g.rows.len;
    var ids = std.AutoHashMapUnmanaged(usize, u16).empty;
    defer ids.deinit(gpa);
    var cells: std.ArrayListUnmanaged(usize) = .empty;
    defer cells.deinit(gpa);
    try ids.put(gpa, sr * g.w + sc, 0);
    try cells.append(gpa, sr * g.w + sc);
    var head: usize = 0;
    while (head < cells.items.len) : (head += 1) {
        const cur = cells.items[head];
        for (deltas) |d| {
            const nr = @as(isize, @intCast(cur / g.w)) + d[0];
            const nc = @as(isize, @intCast(cur % g.w)) + d[1];
            if (nr < 0 or nc < 0 or nr >= @as(isize, @intCast(h)) or nc >= @as(isize, @intCast(g.w))) continue;
            const ni = @as(usize, @intCast(nr)) * g.w + @as(usize, @intCast(nc));
            if (!g.open(ni / g.w, ni % g.w) or ids.contains(ni)) continue;
            if (cells.items.len >= std.math.maxInt(u16)) return error.CompartmentTooLarge;
            try ids.put(gpa, ni, @intCast(cells.items.len));
            try cells.append(gpa, ni);
        }
    }
    const next = try gpa.alloc([4]u16, cells.items.len);
    errdefer gpa.free(next);
    const shelter = try gpa.alloc(bool, cells.items.len);
    for (cells.items, 0..) |cell, i| {
        shelter[i] = g.rows[cell / g.w][cell % g.w] == 'S';
        for (deltas, 0..) |d, k| {
            const nr = @as(isize, @intCast(cell / g.w)) + d[0];
            const nc = @as(isize, @intCast(cell % g.w)) + d[1];
            const inside = nr >= 0 and nc >= 0 and nr < @as(isize, @intCast(h)) and nc < @as(isize, @intCast(g.w));
            const ni = if (inside) @as(usize, @intCast(nr)) * g.w + @as(usize, @intCast(nc)) else cell;
            next[i][k] = ids.get(ni) orelse @intCast(i); // blocked: stay put
        }
    }
    return .{ .next = next, .shelter = shelter, .start = 0 };
}

/// Exact "both robots in shelter at once" distances for a pair, via reverse BFS.
fn pairTable(gpa: std.mem.Allocator, a: Compartment, b: Compartment) ![]u32 {
    const na = a.len();
    const nb = b.len();
    const total = na * nb;
    // Reverse edges in CSR form: count, prefix-sum, fill.
    const counts = try gpa.alloc(u32, total + 1);
    defer gpa.free(counts);
    @memset(counts, 0);
    for (0..na) |i| for (0..nb) |j| for (0..4) |d| {
        counts[@as(usize, a.next[i][d]) * nb + b.next[j][d] + 1] += 1;
    };
    for (1..total + 1) |k| counts[k] += counts[k - 1];
    const preds = try gpa.alloc(u32, total * 4);
    defer gpa.free(preds);
    const fill = try gpa.dupe(u32, counts[0..total]);
    defer gpa.free(fill);
    for (0..na) |i| for (0..nb) |j| for (0..4) |d| {
        const to = @as(usize, a.next[i][d]) * nb + b.next[j][d];
        preds[fill[to]] = @intCast(i * nb + j);
        fill[to] += 1;
    };

    const dist = try gpa.alloc(u32, total);
    @memset(dist, inf);
    const queue = try gpa.alloc(u32, total);
    defer gpa.free(queue);
    var tail: usize = 0;
    for (0..na) |i| for (0..nb) |j| if (a.shelter[i] and b.shelter[j]) {
        dist[i * nb + j] = 0;
        queue[tail] = @intCast(i * nb + j);
        tail += 1;
    };
    var head: usize = 0;
    while (head < tail) : (head += 1) {
        const s = queue[head];
        for (preds[counts[s]..counts[s + 1]]) |p| if (dist[p] == inf) {
            dist[p] = dist[s] + 1;
            queue[tail] = p;
            tail += 1;
        };
    }
    return dist;
}

const Node = struct { f: u32, g: u32, key: u128 };

/// Minimal binary min-heap on f (ties: larger g first, i.e. deeper nodes).
const Heap = struct {
    items: std.ArrayListUnmanaged(Node) = .empty,

    fn less(x: Node, y: Node) bool {
        return x.f < y.f or (x.f == y.f and x.g > y.g);
    }
    fn push(hp: *Heap, gpa: std.mem.Allocator, n: Node) !void {
        try hp.items.append(gpa, n);
        var i = hp.items.items.len - 1;
        while (i > 0) {
            const parent = (i - 1) / 2;
            if (!less(hp.items.items[i], hp.items.items[parent])) break;
            std.mem.swap(Node, &hp.items.items[i], &hp.items.items[parent]);
            i = parent;
        }
    }
    fn pop(hp: *Heap) ?Node {
        const it = hp.items.items;
        if (it.len == 0) return null;
        const top = it[0];
        it[0] = it[it.len - 1];
        hp.items.items.len -= 1;
        const n = hp.items.items.len;
        var i: usize = 0;
        while (true) {
            const l = 2 * i + 1;
            const r = l + 1;
            var m = i;
            if (l < n and less(it[l], it[m])) m = l;
            if (r < n and less(it[r], it[m])) m = r;
            if (m == i) break;
            std.mem.swap(Node, &it[i], &it[m]);
            i = m;
        }
        return top;
    }
};

fn broadcastRegion(gpa: std.mem.Allocator, text: []const u8) !u64 {
    var rows: std.ArrayListUnmanaged([]const u8) = .empty;
    defer rows.deinit(gpa);
    var it = std.mem.tokenizeAny(u8, text, "\r\n");
    while (it.next()) |raw| try rows.append(gpa, std.mem.trim(u8, raw, " \t"));
    const g = Region{ .rows = rows.items, .w = rows.items[0].len };

    var comps: std.ArrayListUnmanaged(Compartment) = .empty;
    defer {
        for (comps.items) |c| c.deinit(gpa);
        comps.deinit(gpa);
    }
    for (g.rows, 0..) |row, r| for (row, 0..) |ch, c| if (ch == '@') {
        try comps.append(gpa, try buildCompartment(gpa, g, r, c));
    };
    const n = comps.items.len;
    if (n == 0) return 0;

    // Compartments must be disjoint (no robot can reach another's start) and own a shelter.
    for (comps.items) |c| {
        var has = false;
        for (c.shelter) |x| has = has or x;
        if (!has) return error.NoShelterInCompartment;
    }

    // Pack a joint state as `bits` per robot into a u128 key.
    var max_len: usize = 1;
    for (comps.items) |c| max_len = @max(max_len, c.len());
    const bits: u7 = @intCast(std.math.log2_int_ceil(usize, max_len + 1));
    if (@as(usize, bits) * n > 128) return error.StateTooLarge;
    const mask: u128 = (@as(u128, 1) << bits) - 1;

    // Pairwise exact tables.
    const Pair = struct { i: usize, j: usize, table: []u32 };
    var pairs: std.ArrayListUnmanaged(Pair) = .empty;
    defer {
        for (pairs.items) |pr| gpa.free(pr.table);
        pairs.deinit(gpa);
    }
    // Single-robot fallback heuristic when there's only one robot.
    var solo: ?[]u32 = null;
    defer if (solo) |t| gpa.free(t);
    if (n == 1) {
        solo = try pairTable(gpa, comps.items[0], comps.items[0]);
    } else for (0..n) |i| for (i + 1..n) |j| {
        try pairs.append(gpa, .{ .i = i, .j = j, .table = try pairTable(gpa, comps.items[i], comps.items[j]) });
    };

    const State = struct {
        fn get(key: u128, k: usize, b: u7, m: u128) usize {
            return @intCast((key >> @intCast(k * b)) & m);
        }
    };
    const heuristic = struct {
        fn h(key: u128, ps: []const Pair, cs: []const Compartment, sl: ?[]u32, b: u7, m: u128) u32 {
            if (sl) |t| {
                const x = State.get(key, 0, b, m);
                return t[x * cs[0].len() + x];
            }
            var best: u32 = 0;
            for (ps) |pr| {
                const v = pr.table[State.get(key, pr.i, b, m) * cs[pr.j].len() + State.get(key, pr.j, b, m)];
                if (v == inf) return inf;
                best = @max(best, v);
            }
            return best;
        }
    }.h;

    var start: u128 = 0;
    for (comps.items, 0..) |c, k| start |= @as(u128, c.start) << @intCast(k * bits);

    var best_g = std.AutoHashMapUnmanaged(u128, u32).empty;
    defer best_g.deinit(gpa);
    var heap: Heap = .{};
    defer heap.items.deinit(gpa);

    const h0 = heuristic(start, pairs.items, comps.items, solo, bits, mask);
    if (h0 == inf) return error.Unsolvable;
    try best_g.put(gpa, start, 0);
    try heap.push(gpa, .{ .f = h0, .g = 0, .key = start });

    while (heap.pop()) |node| {
        if (node.g > best_g.get(node.key).?) continue; // stale entry
        var done = true;
        for (comps.items, 0..) |c, k| if (!c.shelter[State.get(node.key, k, bits, mask)]) {
            done = false;
            break;
        };
        if (done) return node.g;
        for (0..4) |d| {
            var next: u128 = 0;
            for (comps.items, 0..) |c, k| {
                const cell = c.next[State.get(node.key, k, bits, mask)][d];
                next |= @as(u128, cell) << @intCast(k * bits);
            }
            const ng = node.g + 1;
            const gop = try best_g.getOrPut(gpa, next);
            if (gop.found_existing and gop.value_ptr.* <= ng) continue;
            gop.value_ptr.* = ng;
            const hv = heuristic(next, pairs.items, comps.items, solo, bits, mask);
            if (hv == inf) continue;
            try heap.push(gpa, .{ .f = ng + hv, .g = ng, .key = next });
        }
    }
    return error.Unsolvable;
}

fn broadcastCosts(gpa: std.mem.Allocator, text: []const u8) ![]u64 {
    var out: std.ArrayListUnmanaged(u64) = .empty;
    errdefer out.deinit(gpa);
    const normalized = try std.mem.replaceOwned(u8, gpa, text, "\r\n", "\n");
    defer gpa.free(normalized);
    var blocks = std.mem.splitSequence(u8, normalized, "\n\n");
    while (blocks.next()) |block| {
        if (std.mem.trim(u8, block, " \t\n").len == 0) continue;
        try out.append(gpa, try broadcastRegion(gpa, block));
    }
    return out.toOwnedSlice(gpa);
}

fn part2(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const costs = try broadcastCosts(gpa, text);
    defer gpa.free(costs);
    std.debug.print("  broadcast per region: {any}\n", .{costs});
    var product: u64 = 1;
    for (costs) |c| product = try std.math.mul(u64, product, c);
    return product;
}

const example =
    \\###################
    \\#@#...#@....#@....#
    \\#.#.#.#.###.#.#####
    \\#...#.#.#.#.#.#...#
    \\#.#####.#.#.#.#.#.#
    \\#....S#...#S#...#S#
    \\###################
    \\
    \\#########################
    \\#@..#.#@....#@..#.#@....#
    \\#.###.#.#####.#.#.#####.#
    \\#.....#.#...#.#.#.#.#...#
    \\#####.#.#.###.###.#.#.###
    \\#....S#....S#....S#....S#
    \\#########################
    \\
    \\#########################
    \\#@..#...#@....#.#@......#
    \\#.#.#.#.#.#####.#.#.#####
    \\#.#...#.#.#.....#.#.....#
    \\#.#######.#.###.#.#####.#
    \\#...#...#.#...#.#.#...#.#
    \\#.#.#.###.###.#.#.###.#.#
    \\#.#....S#.....#S#...#..S#
    \\#########################
;

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    std.debug.print("Example Part 1: {d} (expected 48384)\n", .{try part1(gpa, example)});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day10/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("Example Part 2: {d} (expected 21*16*34 = 11424)\n", .{try part2(gpa, example)});

    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(gpa, input)});
}

test "part 1 example: per-region minimums and product" {
    const gpa = std.testing.allocator;
    const costs = try regionCosts(gpa, example);
    defer gpa.free(costs);
    try std.testing.expectEqualSlices(u64, &.{ 28, 36, 48 }, costs);
    try std.testing.expectEqual(@as(u64, 48384), try part1(gpa, example));
}

test "part 2 example: broadcast minimums per region" {
    const gpa = std.testing.allocator;
    const costs = try broadcastCosts(gpa, example);
    defer gpa.free(costs);
    try std.testing.expectEqualSlices(u64, &.{ 21, 16, 34 }, costs);
}
