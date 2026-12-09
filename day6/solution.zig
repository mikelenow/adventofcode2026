//! Advent of Code 2026 - Day 6: Obscured Airfield
//! https://adventofcode.com/2026/day/6
//! Part 1: the lights form a hidden n x n grid, given only as an undirected
//! adjacency list ("5-7,6,2"). Find the ID of the light in the exact middle.
//!
//! Approach: in a grid graph the four corners are the only degree-2 nodes, and
//! the middle cell is the unique node at distance n-1 from all four corners.
//! Four BFS passes find it without reconstructing the layout.
//!
//! Part 2: place lights 1, 2, 3 at given coordinates (allowing rotation and
//! reflection) and report where light 2026 lands. Distances to two adjacent
//! corners A=(0,0) and B=(0,n-1) give each node's (row, col): dA = r + c and
//! dB = r + (n-1-c). Then try the 8 rotations/flips and keep the one whose
//! translation lines up all three anchor lights.
//!
//! Run:  zig run day6/solution.zig
//! Test: zig test day6/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const Graph = struct {
    ids: std.ArrayListUnmanaged(u64) = .empty, // node index -> light ID
    adj: std.ArrayListUnmanaged(std.ArrayListUnmanaged(usize)) = .empty,
    index: std.AutoHashMapUnmanaged(u64, usize) = .empty, // light ID -> node index

    fn deinit(g: *Graph, gpa: std.mem.Allocator) void {
        for (g.adj.items) |*l| l.deinit(gpa);
        g.adj.deinit(gpa);
        g.ids.deinit(gpa);
        g.index.deinit(gpa);
    }

    fn node(g: *Graph, gpa: std.mem.Allocator, id: u64) !usize {
        const gop = try g.index.getOrPut(gpa, id);
        if (!gop.found_existing) {
            gop.value_ptr.* = g.ids.items.len;
            try g.ids.append(gpa, id);
            try g.adj.append(gpa, .empty);
        }
        return gop.value_ptr.*;
    }

    /// Adds an undirected edge, ignoring duplicates (a pair may be listed from both ends).
    fn connect(g: *Graph, gpa: std.mem.Allocator, a: usize, b: usize) !void {
        if (std.mem.indexOfScalar(usize, g.adj.items[a].items, b) != null) return;
        try g.adj.items[a].append(gpa, b);
        try g.adj.items[b].append(gpa, a);
    }

    fn parse(gpa: std.mem.Allocator, text: []const u8) !Graph {
        var g: Graph = .{};
        errdefer g.deinit(gpa);
        var lines = std.mem.tokenizeAny(u8, text, "\r\n");
        while (lines.next()) |line| {
            const dash = std.mem.indexOfScalar(u8, line, '-') orelse return error.BadLine;
            const a = try g.node(gpa, try std.fmt.parseInt(u64, std.mem.trim(u8, line[0..dash], " "), 10));
            var others = std.mem.tokenizeAny(u8, line[dash + 1 ..], ", ");
            while (others.next()) |tok| try g.connect(gpa, a, try g.node(gpa, try std.fmt.parseInt(u64, tok, 10)));
        }
        return g;
    }

    /// BFS distances from `start` into `dist` (maxInt = unreachable).
    fn bfs(g: Graph, gpa: std.mem.Allocator, start: usize, dist: []usize) !void {
        @memset(dist, std.math.maxInt(usize));
        const queue = try gpa.alloc(usize, dist.len);
        defer gpa.free(queue);
        var head: usize = 0;
        var tail: usize = 1;
        queue[0] = start;
        dist[start] = 0;
        while (head < tail) : (head += 1) {
            const u = queue[head];
            for (g.adj.items[u].items) |v| if (dist[v] == std.math.maxInt(usize)) {
                dist[v] = dist[u] + 1;
                queue[tail] = v;
                tail += 1;
            };
        }
    }
};

/// Side length of the grid (errors if the node count isn't a perfect square).
fn sideLength(g: Graph) !usize {
    const count = g.ids.items.len;
    const n = std.math.sqrt(count);
    if (n * n != count) return error.NotSquare;
    return n;
}

/// The four degree-2 nodes of an n x n grid graph (n >= 2).
fn findCorners(g: Graph) ![4]usize {
    var corners: [4]usize = undefined;
    var found: usize = 0;
    for (g.adj.items, 0..) |l, i| if (l.items.len == 2) {
        if (found == 4) return error.TooManyCorners;
        corners[found] = i;
        found += 1;
    };
    if (found != 4) return error.WrongCornerCount;
    return corners;
}

fn part1(gpa: std.mem.Allocator, text: []const u8) !u64 {
    var g = try Graph.parse(gpa, text);
    defer g.deinit(gpa);
    const count = g.ids.items.len;

    const n = try sideLength(g);
    if (n % 2 == 0) return error.NoSingleMiddle;
    if (n == 1) return g.ids.items[0];
    const corners = try findCorners(g);

    // Track, per node, whether it is at distance n-1 from every corner so far.
    const ok = try gpa.alloc(bool, count);
    defer gpa.free(ok);
    @memset(ok, true);
    const dist = try gpa.alloc(usize, count);
    defer gpa.free(dist);
    for (corners) |c| {
        try g.bfs(gpa, c, dist);
        for (dist, ok) |d, *o| o.* = o.* and d == n - 1;
    }

    var middle: ?usize = null;
    for (ok, 0..) |o, i| if (o) {
        if (middle != null) return error.AmbiguousMiddle;
        middle = i;
    };
    return g.ids.items[middle orelse return error.NoMiddle];
}

const Coord = struct { x: i64, y: i64 };
const Anchor = struct { id: u64, at: Coord };

/// The 8 symmetries of the square (rotations and reflections) applied to (r, c).
fn transform(k: u3, r: i64, c: i64) Coord {
    return switch (k) {
        0 => .{ .x = r, .y = c },
        1 => .{ .x = -c, .y = r },
        2 => .{ .x = -r, .y = -c },
        3 => .{ .x = c, .y = -r },
        4 => .{ .x = c, .y = r },
        5 => .{ .x = -r, .y = c },
        6 => .{ .x = -c, .y = -r },
        7 => .{ .x = r, .y = -c },
    };
}

/// Part 2: where does light `target` land once `anchors` are placed?
fn part2(gpa: std.mem.Allocator, text: []const u8, anchors: [3]Anchor, target: u64) !Coord {
    var g = try Graph.parse(gpa, text);
    defer g.deinit(gpa);
    const count = g.ids.items.len;
    const n = try sideLength(g);
    if (n < 2) return error.TooSmall;
    const corners = try findCorners(g);

    const da = try gpa.alloc(usize, count);
    defer gpa.free(da);
    const db = try gpa.alloc(usize, count);
    defer gpa.free(db);

    // A = first corner; B = a corner adjacent to it along an edge (distance n-1).
    try g.bfs(gpa, corners[0], da);
    const b = for (corners[1..]) |c| {
        if (da[c] == n - 1) break c;
    } else return error.NoAdjacentCorner;
    try g.bfs(gpa, b, db);

    // Grid position of a light: r = (dA + dB - (n-1)) / 2, c = (dA - dB + (n-1)) / 2.
    const Pos = struct { r: i64, c: i64 };
    const pos = struct {
        fn of(gr: *Graph, a: []const usize, bb: []const usize, side: usize, id: u64) !Pos {
            const i = gr.index.get(id) orelse return error.UnknownLight;
            const sa: i64 = @intCast(a[i]);
            const sb: i64 = @intCast(bb[i]);
            const m: i64 = @intCast(side - 1);
            return .{ .r = @divExact(sa + sb - m, 2), .c = @divExact(sa - sb + m, 2) };
        }
    }.of;

    const p_target = try pos(&g, da, db, n, target);
    var answer: ?Coord = null;
    for (0..8) |kk| {
        const k: u3 = @intCast(kk);
        const p0 = try pos(&g, da, db, n, anchors[0].id);
        const t0 = transform(k, p0.r, p0.c);
        const off = Coord{ .x = anchors[0].at.x - t0.x, .y = anchors[0].at.y - t0.y };
        const fits = for (anchors[1..]) |a| {
            const p = try pos(&g, da, db, n, a.id);
            const t = transform(k, p.r, p.c);
            if (t.x + off.x != a.at.x or t.y + off.y != a.at.y) break false;
        } else true;
        if (!fits) continue;
        if (answer != null) return error.AmbiguousOrientation;
        const t = transform(k, p_target.r, p_target.c);
        answer = .{ .x = t.x + off.x, .y = t.y + off.y };
    }
    return answer orelse error.NoOrientationFits;
}

const real_anchors = [3]Anchor{
    .{ .id = 1, .at = .{ .x = 47, .y = 30 } },
    .{ .id = 2, .at = .{ .x = 29, .y = 59 } },
    .{ .id = 3, .at = .{ .x = 56, .y = 35 } },
};

const example_anchors = [3]Anchor{
    .{ .id = 1, .at = .{ .x = 11, .y = 20 } },
    .{ .id = 2, .at = .{ .x = 10, .y = 22 } },
    .{ .id = 3, .at = .{ .x = 12, .y = 20 } },
};

const example =
    \\7-8
    \\6-9,8
    \\1-4,6
    \\5-7,6,2
    \\9-2,4
    \\3-1
    \\8-3
;

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    std.debug.print("Example Part 1: {d} (expected 6)\n", .{try part1(gpa, example)});
    const ex2 = try part2(gpa, example, example_anchors, 7);
    std.debug.print("Example Part 2: light 7 at {d},{d} (expected 12,22)\n", .{ ex2.x, ex2.y });

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day6/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
    const ans2 = try part2(gpa, input, real_anchors, 2026);
    std.debug.print("⭐ Part 2 Answer: {d},{d}\n", .{ ans2.x, ans2.y });
}

test "part 1 example" {
    try std.testing.expectEqual(@as(u64, 6), try part1(std.testing.allocator, example));
}

test "part 2 example" {
    const got = try part2(std.testing.allocator, example, example_anchors, 7);
    try std.testing.expectEqual(Coord{ .x = 12, .y = 22 }, got);
}
