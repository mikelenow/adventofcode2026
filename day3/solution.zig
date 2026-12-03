//! Advent of Code 2026 - Day 3: Foggy Forest
//! https://adventofcode.com/2026/day/3
//! Part 1: count axis-aligned squares (any size) whose four corners are all trees (#).
//! Part 2: count squares at any rotation.
//!
//! Run:  zig run day3/solution.zig
//! Test: zig test day3/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

/// A view over the map text; rows may differ in length (missing cells = ground).
const Grid = struct {
    rows: [][]const u8,

    fn tree(g: Grid, r: usize, c: usize) bool {
        if (r >= g.rows.len) return false;
        const row = g.rows[r];
        return c < row.len and row[c] == '#';
    }

    /// Like `tree`, but for signed coordinates that may fall off the map.
    fn treeAt(g: Grid, r: i64, c: i64) bool {
        if (r < 0 or c < 0) return false;
        return g.tree(@intCast(r), @intCast(c));
    }
};

fn parse(gpa: std.mem.Allocator, text: []const u8) !Grid {
    var rows: std.ArrayListUnmanaged([]const u8) = .empty;
    errdefer rows.deinit(gpa);
    var it = std.mem.tokenizeAny(u8, text, "\r\n");
    while (it.next()) |line| try rows.append(gpa, std.mem.trim(u8, line, " \t"));
    return .{ .rows = try rows.toOwnedSlice(gpa) };
}

/// Part 1: for every pair of trees in the same row (left, right), side d = right - left;
/// it's a square if the two cells d rows below are trees too.
fn part1(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const g = try parse(gpa, text);
    defer gpa.free(g.rows);

    var count: u64 = 0;
    for (g.rows, 0..) |row, r| {
        for (row, 0..) |ch, c1| {
            if (ch != '#') continue;
            for (c1 + 1..row.len) |c2| {
                if (row[c2] != '#') continue;
                const d = c2 - c1;
                if (g.tree(r + d, c1) and g.tree(r + d, c2)) count += 1;
            }
        }
    }
    return count;
}

const Point = struct { r: i64, c: i64 };

/// Part 2: squares at any rotation. Every square has exactly one edge whose vector
/// (dr, dc) = (b, a) has a > 0 and b >= 0. Walk that edge from tree p to tree q, turn
/// 90 degrees, i.e. offset (-a, b), and check the other two corners. Each square is counted once.
fn part2(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const g = try parse(gpa, text);
    defer gpa.free(g.rows);

    var trees: std.ArrayListUnmanaged(Point) = .empty;
    defer trees.deinit(gpa);
    for (g.rows, 0..) |row, r| for (row, 0..) |ch, c| {
        if (ch == '#') try trees.append(gpa, .{ .r = @intCast(r), .c = @intCast(c) });
    };

    var count: u64 = 0;
    for (trees.items) |p| for (trees.items) |q| {
        const b = q.r - p.r;
        const a = q.c - p.c;
        if (a <= 0 or b < 0) continue;
        if (g.treeAt(q.r - a, q.c + b) and g.treeAt(p.r - a, p.c + b)) count += 1;
    };
    return count;
}

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    for (examples) |ex| {
        const got = try part1(gpa, ex.map);
        std.debug.print("Example: {d} (expected {d}) {s}\n", .{ got, ex.expected, if (got == ex.expected) "✓" else "✗" });
    }

    for (examples2) |ex| {
        const got = try part2(gpa, ex.map);
        std.debug.print("Example 2: {d} (expected {d}) {s}\n", .{ got, ex.expected, if (got == ex.expected) "✓" else "✗" });
    }

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day3/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(gpa, input)});
}

const Example = struct { map: []const u8, expected: u64 };

const examples = [_]Example{
    .{ .expected = 1, .map = "#...#\n.....\n.....\n.....\n#...#" },
    .{ .expected = 1, .map = ".#..#\n.....\n.....\n.#..#\n....." },
    .{ .expected = 1, .map = ".....\n.....\n.##..\n.##..\n....." },
    .{ .expected = 1, .map = "#.###\n.##.#\n##.##\n.#.#.\n.##.#" },
    .{ .expected = 2, .map = "#..#\n.##.\n.##.\n#..#" },
    .{ .expected = 2, .map = "#...#\n.....\n..#.#\n.....\n#.#.#" },
    .{ .expected = 2, .map = "#...#..\n.......\n..#...#\n.......\n#...#..\n.......\n..#...#" },
    .{ .expected = 2, .map = ".##..\n.##.#\n.....\n#.##.\n..##." },
    .{ .expected = 5, .map = "#.#.#\n.....\n#.#.#\n.....\n#.#.#" },
    .{ .expected = 30, .map = "#####\n#####\n#####\n#####\n#####" },
};

const examples2 = [_]Example{
    .{ .expected = 1, .map = "#...#\n.....\n.....\n.....\n#...#" },
    .{ .expected = 1, .map = ".#...\n....#\n.....\n#....\n...#." },
    .{ .expected = 1, .map = "..#..\n.....\n#...#\n.....\n..#.." },
    .{ .expected = 1, .map = "....#..\n.......\n#......\n.......\n......#\n.......\n..#...." },
    .{ .expected = 6, .map = "#..#..#\n.......\n.......\n#..#..#\n.......\n.......\n#..#..#" },
    .{ .expected = 6, .map = "..#....\n....#..\n.#....#\n...#...\n#....#.\n..#....\n....#.." },
    .{ .expected = 5, .map = "#.###\n.##.#\n##.##\n.#.#.\n.##.#" },
    .{ .expected = 196, .map = "#######\n#######\n#######\n#######\n#######\n#######\n#######" },
};

test "part 2 examples" {
    for (examples2) |ex| try std.testing.expectEqual(ex.expected, try part2(std.testing.allocator, ex.map));
}

test "part 1 examples" {
    for (examples) |ex| try std.testing.expectEqual(ex.expected, try part1(std.testing.allocator, ex.map));
}
