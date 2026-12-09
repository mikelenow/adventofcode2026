//! Advent of Code 2026 - Day 9: Peaceful Parlor
//! https://adventofcode.com/2026/day/9
//! Part 1: a grid of traces (| - F 7 L J), obstructions (#) and damaged tiles (.).
//! Every trace connects in exactly two directions, and connections must match
//! across neighbours. Deduce as many damaged tiles as possible, then sum
//! base_cost(shape) * (1 + row + 1000 * col) over all known traces.
//!
//! Approach: constraint propagation (arc consistency). Each tile keeps a bitset
//! of the 6 shapes still possible. A shape survives only if, for each of its four
//! sides, the neighbour can still agree: an edge or '#' can't take a connection,
//! and a neighbouring tile must have some candidate that connects back (or not)
//! to match. Repeat until nothing changes. Tiles left with one candidate are deduced.
//!
//! Part 2: fill in every damaged tile so all traces form one closed loop.
//! Backtracking search on top of the same propagation: branch on the tile with
//! the fewest candidates, propagate (worklist-driven), and reject any state where
//! the fully-known traces already close a loop that doesn't cover every tile.
//! The search keeps going after the first solution to prove it's unique.
//!
//! Run:  zig run day9/solution.zig
//! Test: zig test day9/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

// Directions as bits: N=1, E=2, S=4, W=8.
const N: u4 = 1;
const E: u4 = 2;
const S: u4 = 4;
const W: u4 = 8;

const Shape = struct { ch: u8, dirs: u4, cost: u64 };
const shapes = [_]Shape{
    .{ .ch = '|', .dirs = N | S, .cost = 2 },
    .{ .ch = '-', .dirs = E | W, .cost = 3 },
    .{ .ch = 'F', .dirs = S | E, .cost = 5 },
    .{ .ch = '7', .dirs = S | W, .cost = 7 },
    .{ .ch = 'L', .dirs = N | E, .cost = 11 },
    .{ .ch = 'J', .dirs = N | W, .cost = 13 },
};
const all_shapes: u6 = 0b111111;

const Side = struct { bit: u4, opposite: u4, dr: isize, dc: isize };
const sides = [_]Side{
    .{ .bit = N, .opposite = S, .dr = -1, .dc = 0 },
    .{ .bit = E, .opposite = W, .dr = 0, .dc = 1 },
    .{ .bit = S, .opposite = N, .dr = 1, .dc = 0 },
    .{ .bit = W, .opposite = E, .dr = 0, .dc = -1 },
};

fn shapeIndex(ch: u8) ?u3 {
    for (shapes, 0..) |s, i| if (s.ch == ch) return @intCast(i);
    return null;
}

const Board = struct {
    w: usize,
    h: usize,
    /// Candidate shapes per tile; null = obstruction.
    cand: []?u6,

    fn deinit(b: Board, gpa: std.mem.Allocator) void {
        gpa.free(b.cand);
    }

    fn parse(gpa: std.mem.Allocator, text: []const u8) !Board {
        var rows: std.ArrayListUnmanaged([]const u8) = .empty;
        defer rows.deinit(gpa);
        var it = std.mem.tokenizeAny(u8, text, "\r\n");
        while (it.next()) |line| try rows.append(gpa, std.mem.trim(u8, line, " \t"));
        if (rows.items.len == 0) return error.Empty;
        const w = rows.items[0].len;
        const h = rows.items.len;
        const cand = try gpa.alloc(?u6, w * h);
        errdefer gpa.free(cand);
        for (rows.items, 0..) |row, r| {
            if (row.len != w) return error.RaggedGrid;
            for (row, 0..) |ch, c| cand[r * w + c] = switch (ch) {
                '#' => null,
                '.' => all_shapes,
                else => @as(u6, 1) << (shapeIndex(ch) orelse return error.BadTile),
            };
        }
        return .{ .w = w, .h = h, .cand = cand };
    }

    fn neighbour(b: Board, r: usize, c: usize, side: Side) ?usize {
        const nr = @as(isize, @intCast(r)) + side.dr;
        const nc = @as(isize, @intCast(c)) + side.dc;
        if (nr < 0 or nc < 0 or nr >= @as(isize, @intCast(b.h)) or nc >= @as(isize, @intCast(b.w))) return null;
        return @as(usize, @intCast(nr)) * b.w + @as(usize, @intCast(nc));
    }

    /// Run arc consistency to a fixpoint.
    fn propagate(b: Board) !void {
        var changed = true;
        while (changed) {
            changed = false;
            for (0..b.h) |r| for (0..b.w) |c| {
                const idx = r * b.w + c;
                const cs = b.cand[idx] orelse continue;
                var keep: u6 = 0;
                for (shapes, 0..) |shape, si| {
                    const bit = @as(u6, 1) << @intCast(si);
                    if (cs & bit == 0) continue;
                    if (b.shapeFits(r, c, shape)) keep |= bit;
                }
                if (keep == 0) return error.Contradiction;
                if (keep != cs) {
                    b.cand[idx] = keep;
                    changed = true;
                }
            };
        }
    }

    /// Can `shape` sit at (r, c) given the neighbours' current candidates?
    fn shapeFits(b: Board, r: usize, c: usize, shape: Shape) bool {
        for (sides) |side| {
            const wants = shape.dirs & side.bit != 0;
            const nb = b.neighbour(r, c, side) orelse {
                if (wants) return false; // would run off the board
                continue;
            };
            const ncs = b.cand[nb] orelse {
                if (wants) return false; // would run into an obstruction
                continue;
            };
            // Some neighbour candidate must agree about this shared edge.
            var agrees = false;
            for (shapes, 0..) |other, oi| {
                if (ncs & (@as(u6, 1) << @intCast(oi)) == 0) continue;
                if ((other.dirs & side.opposite != 0) == wants) {
                    agrees = true;
                    break;
                }
            }
            if (!agrees) return false;
        }
        return true;
    }

    /// Shape at a tile if it's known (an obstruction or ambiguous tile gives null).
    fn known(b: Board, idx: usize) ?Shape {
        const cs = b.cand[idx] orelse return null;
        if (@popCount(cs) != 1) return null;
        return shapes[@ctz(cs)];
    }

    fn printTime(b: Board) u64 {
        var total: u64 = 0;
        for (0..b.h) |r| for (0..b.w) |c| {
            if (b.known(r * b.w + c)) |s| total += s.cost * (1 + r + 1000 * c);
        };
        return total;
    }

    /// Render the board, '.' for still-ambiguous tiles (for tests and debugging).
    fn render(b: Board, gpa: std.mem.Allocator) ![]u8 {
        var out: std.ArrayListUnmanaged(u8) = .empty;
        errdefer out.deinit(gpa);
        for (0..b.h) |r| {
            if (r > 0) try out.append(gpa, '\n');
            for (0..b.w) |c| {
                const idx = r * b.w + c;
                try out.append(gpa, if (b.cand[idx] == null) '#' else if (b.known(idx)) |s| s.ch else '.');
            }
        }
        return out.toOwnedSlice(gpa);
    }
};

/// Worklist propagation: only re-check tiles next to ones that changed.
/// Returns false on contradiction instead of erroring (the search expects dead ends).
fn propagateFrom(b: Board, queue: *std.ArrayListUnmanaged(usize), in_queue: []bool, gpa: std.mem.Allocator) !bool {
    while (queue.pop()) |idx| {
        in_queue[idx] = false;
        const cs = b.cand[idx] orelse continue;
        const r = idx / b.w;
        const c = idx % b.w;
        var keep: u6 = 0;
        for (shapes, 0..) |shape, si| {
            const bit = @as(u6, 1) << @intCast(si);
            if (cs & bit != 0 and b.shapeFits(r, c, shape)) keep |= bit;
        }
        if (keep == 0) return false;
        if (keep == cs) continue;
        b.cand[idx] = keep;
        for (sides) |side| if (b.neighbour(r, c, side)) |nb| if (!in_queue[nb]) {
            in_queue[nb] = true;
            try queue.append(gpa, nb);
        };
    }
    return true;
}

const LoopState = enum { open, premature_loop, complete };

/// Follow chains of fully-known tiles. A closed chain is fine only if it uses every tile.
fn loopState(b: Board, seen: []bool, total: usize) LoopState {
    @memset(seen, false);
    for (0..b.w * b.h) |start| {
        if (seen[start]) continue;
        const s0 = b.known(start) orelse continue;
        // Walk from `start` in its first direction until we leave known tiles or return.
        var prev = start;
        var cur = start;
        var dirs = s0.dirs;
        var len: usize = 0;
        seen[start] = true;
        while (true) {
            const side = for (sides) |sd| {
                if (dirs & sd.bit != 0 and (b.neighbour(cur / b.w, cur % b.w, sd) orelse continue) != prev) break sd;
            } else break;
            const nxt = b.neighbour(cur / b.w, cur % b.w, side).?;
            len += 1;
            if (nxt == start) {
                return if (len == total) .complete else .premature_loop;
            }
            const ns = b.known(nxt) orelse break;
            if (seen[nxt]) break;
            seen[nxt] = true;
            prev = cur;
            cur = nxt;
            dirs = ns.dirs;
        }
    }
    return .open;
}

const Search = struct {
    gpa: std.mem.Allocator,
    b: Board,
    total: usize,
    seen: []bool,
    in_queue: []bool,
    queue: std.ArrayListUnmanaged(usize) = .empty,
    solutions: usize = 0,
    answer: u64 = 0,
    nodes: usize = 0,

    /// Depth-first search; stops once two solutions are found.
    fn run(self: *Search) !void {
        self.nodes += 1;
        switch (loopState(self.b, self.seen, self.total)) {
            .premature_loop => return,
            .complete => {
                self.solutions += 1;
                if (self.solutions == 1) self.answer = self.b.printTime();
                return;
            },
            .open => {},
        }
        // Branch on the ambiguous tile with the fewest candidates.
        var best: ?usize = null;
        var best_count: usize = 7;
        for (self.b.cand, 0..) |cs, i| if (cs) |x| {
            const n = @popCount(x);
            if (n > 1 and n < best_count) {
                best = i;
                best_count = n;
            }
        };
        const idx = best orelse return; // fully known but not one loop: dead end
        const saved = try self.gpa.dupe(?u6, self.b.cand);
        defer self.gpa.free(saved);
        const options = saved[idx].?;
        for (shapes, 0..) |_, si| {
            const bit = @as(u6, 1) << @intCast(si);
            if (options & bit == 0) continue;
            @memcpy(self.b.cand, saved);
            self.b.cand[idx] = bit;
            self.queue.clearRetainingCapacity();
            for (sides) |side| if (self.b.neighbour(idx / self.b.w, idx % self.b.w, side)) |nb| {
                self.in_queue[nb] = true;
                try self.queue.append(self.gpa, nb);
            };
            const ok = try propagateFrom(self.b, &self.queue, self.in_queue, self.gpa);
            @memset(self.in_queue, false);
            if (ok) try self.run();
            if (self.solutions >= 2) return;
        }
        @memcpy(self.b.cand, saved);
    }
};

fn part2(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const b = try Board.parse(gpa, text);
    defer b.deinit(gpa);
    try b.propagate();

    var total: usize = 0;
    for (b.cand) |cs| if (cs != null) {
        total += 1;
    };
    const seen = try gpa.alloc(bool, b.cand.len);
    defer gpa.free(seen);
    const in_queue = try gpa.alloc(bool, b.cand.len);
    defer gpa.free(in_queue);
    @memset(in_queue, false);

    var search: Search = .{ .gpa = gpa, .b = b, .total = total, .seen = seen, .in_queue = in_queue };
    defer search.queue.deinit(gpa);
    try search.run();
    if (search.solutions == 0) return error.NoLoop;
    if (search.solutions > 1) return error.MultipleLoops;
    return search.answer;
}

fn part1(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const b = try Board.parse(gpa, text);
    defer b.deinit(gpa);
    try b.propagate();
    return b.printTime();
}

const Example = struct { board: []const u8, solved: ?[]const u8, total: u64 };
const examples = [_]Example{
    .{
        .board = "...#..\n......\nF...F.\nL..7..\n......\n...#..",
        .solved = "F-7#F7\nL.....\nF..JF.\nL..7..\nF.....\nL-J#LJ",
        .total = 290521,
    },
    .{ .board = "F-7\n|#|\nL-J", .solved = null, .total = 50104 },
    .{
        .board = "..........\n.|.F..|...\n..|....-..\n...L.F-..J\nL...#...-.\n.....-...|\n..7#L..|..\n|.........\n..||..-.-.\n..........",
        .solved = "F7F-.....7\n|||F..|L..\n..||FJL-..\n...LJF-..J\nL..7#L..-7\nF..JF-.F7|\n|F7#L..|||\n|||F...JLJ\n||||..---7\nLJLJL----J",
        .total = 1853455,
    },
};

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    for (examples) |ex| {
        const got = try part1(gpa, ex.board);
        std.debug.print("Example: {d} (expected {d}) {s}\n", .{ got, ex.total, if (got == ex.total) "✓" else "✗" });
    }

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day9/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("Example Part 2 (6x6): {d} (expected 662985)\n", .{try part2(gpa, examples[0].board)});
    std.debug.print("Example Part 2 (10x10): {d} (expected 2663193)\n", .{try part2(gpa, examples[2].board)});

    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(gpa, input)});
}

test "part 1 examples: totals and deduced boards" {
    const gpa = std.testing.allocator;
    for (examples) |ex| {
        const b = try Board.parse(gpa, ex.board);
        defer b.deinit(gpa);
        try b.propagate();
        try std.testing.expectEqual(ex.total, b.printTime());
        if (ex.solved) |want| {
            const got = try b.render(gpa);
            defer gpa.free(got);
            try std.testing.expectEqualStrings(want, got);
        }
    }
}

test "part 2 examples" {
    try std.testing.expectEqual(@as(u64, 662985), try part2(std.testing.allocator, examples[0].board));
    try std.testing.expectEqual(@as(u64, 50104), try part2(std.testing.allocator, examples[1].board));
    try std.testing.expectEqual(@as(u64, 2663193), try part2(std.testing.allocator, examples[2].board));
}

test "position factor from the puzzle text" {
    // A J in the bottom-right of a 26-tall, 3-wide board costs 13 * 2026.
    try std.testing.expectEqual(@as(u64, 26338), 13 * (1 + 25 + 1000 * 2));
}
