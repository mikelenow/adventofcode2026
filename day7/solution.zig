//! Advent of Code 2026 - Day 7: Lava Flows
//! https://adventofcode.com/2026/day/7
//! Part 1: locations are defined absolutely ("X is at 1,2"), by offset
//! ("Y is -2,+8 from X"), or as a midpoint ("Z is between X and Y"), in any
//! order. Find SHOVEL's coordinates.
//!
//! Approach: parse every rule into a name -> rules map, then resolve SHOVEL by
//! memoized depth-first recursion over its dependencies. Real inputs define some
//! names more than once and reference names that are never defined, so each
//! definition is tried: dead ends (undefined names, cycles) are skipped, and all
//! definitions that do resolve must agree.
//!
//! Part 2: X is never defined directly. Treat every rule as a linear equation
//! (x and y separately: P = (a,b); Y - Z = d; 2Z - X - Y = 0), reduce the whole
//! system with Gaussian elimination, and read off X if the system pins it down.
//!
//! Run:  zig run day7/solution.zig
//! Test: zig test day7/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const Coord = struct { x: i64, y: i64 };

const Rule = union(enum) {
    at: Coord,
    offset: struct { from: []const u8, d: Coord },
    between: struct { a: []const u8, b: []const u8 },
};

fn parseCoord(s: []const u8) !Coord {
    const comma = std.mem.indexOfScalar(u8, s, ',') orelse return error.BadCoord;
    return .{
        .x = try parseSigned(std.mem.trim(u8, s[0..comma], " ")),
        .y = try parseSigned(std.mem.trim(u8, s[comma + 1 ..], " ")),
    };
}

/// Accepts "12", "+12", "-12" (and "-0").
fn parseSigned(s: []const u8) !i64 {
    if (s.len > 0 and s[0] == '+') return std.fmt.parseInt(i64, s[1..], 10);
    return std.fmt.parseInt(i64, s, 10);
}

const RuleList = std.ArrayListUnmanaged(Rule);

const Map = struct {
    rules: std.StringHashMapUnmanaged(RuleList) = .empty,
    memo: std.StringHashMapUnmanaged(Coord) = .empty,
    visiting: std.StringHashMapUnmanaged(void) = .empty,

    fn deinit(m: *Map, gpa: std.mem.Allocator) void {
        var it = m.rules.valueIterator();
        while (it.next()) |l| l.deinit(gpa);
        m.rules.deinit(gpa);
        m.memo.deinit(gpa);
        m.visiting.deinit(gpa);
    }

    fn parse(gpa: std.mem.Allocator, text: []const u8) !Map {
        var m: Map = .{};
        errdefer m.deinit(gpa);
        var lines = std.mem.tokenizeAny(u8, text, "\r\n");
        while (lines.next()) |raw| {
            const line = std.mem.trim(u8, raw, " \t");
            const is = std.mem.indexOf(u8, line, " is ") orelse return error.BadLine;
            const name = line[0..is];
            const rest = line[is + 4 ..];
            const rule: Rule = if (std.mem.startsWith(u8, rest, "at "))
                .{ .at = try parseCoord(rest[3..]) }
            else if (std.mem.startsWith(u8, rest, "between ")) blk: {
                const body = rest[8..];
                const and_ = std.mem.indexOf(u8, body, " and ") orelse return error.BadLine;
                break :blk .{ .between = .{ .a = body[0..and_], .b = body[and_ + 5 ..] } };
            } else blk: {
                const from = std.mem.indexOf(u8, rest, " from ") orelse return error.BadLine;
                break :blk .{ .offset = .{ .from = rest[from + 6 ..], .d = try parseCoord(rest[0..from]) } };
            };
            const gop = try m.rules.getOrPut(gpa, name);
            if (!gop.found_existing) gop.value_ptr.* = .empty;
            try gop.value_ptr.append(gpa, rule);
        }
        return m;
    }

    fn resolve(m: *Map, gpa: std.mem.Allocator, name: []const u8) !Coord {
        if (m.memo.get(name)) |c| return c;
        const rules = m.rules.get(name) orelse return error.UndefinedLocation;
        if ((try m.visiting.getOrPut(gpa, name)).found_existing) return error.Cycle;
        defer _ = m.visiting.remove(name);

        var result: ?Coord = null;
        for (rules.items) |rule| {
            const c = m.apply(gpa, rule) catch |err| switch (err) {
                error.UndefinedLocation, error.Cycle => continue, // dead end; try another definition
                else => return err,
            };
            if (result) |r| {
                if (r.x != c.x or r.y != c.y) return error.InconsistentDefinitions;
            } else result = c;
        }
        const c = result orelse return error.UndefinedLocation;
        try m.memo.put(gpa, name, c);
        return c;
    }

    fn apply(m: *Map, gpa: std.mem.Allocator, rule: Rule) anyerror!Coord {
        return switch (rule) {
            .at => |c| c,
            .offset => |o| blk: {
                const base = try m.resolve(gpa, o.from);
                break :blk .{ .x = base.x + o.d.x, .y = base.y + o.d.y };
            },
            .between => |bt| blk: {
                const a = try m.resolve(gpa, bt.a);
                const b = try m.resolve(gpa, bt.b);
                // The puzzle promises exact midpoints; fail loudly if not.
                break :blk .{
                    .x = std.math.divExact(i64, a.x + b.x, 2) catch return error.NonIntegerMidpoint,
                    .y = std.math.divExact(i64, a.y + b.y, 2) catch return error.NonIntegerMidpoint,
                };
            },
        };
    }
};

fn part1(gpa: std.mem.Allocator, text: []const u8) !Coord {
    var m = try Map.parse(gpa, text);
    defer m.deinit(gpa);
    return m.resolve(gpa, "SHOVEL");
}

/// Part 2: solve every rule jointly as a linear system and return `target`'s coordinates.
fn part2(gpa: std.mem.Allocator, text: []const u8, target: []const u8) !Coord {
    var m = try Map.parse(gpa, text);
    defer m.deinit(gpa);

    // Number every name that appears anywhere (defined or only referenced).
    var ids: std.StringArrayHashMapUnmanaged(void) = .empty;
    defer ids.deinit(gpa);
    var eq_count: usize = 0;
    var it = m.rules.iterator();
    while (it.next()) |e| {
        try ids.put(gpa, e.key_ptr.*, {});
        for (e.value_ptr.items) |r| {
            eq_count += 1;
            switch (r) {
                .at => {},
                .offset => |o| try ids.put(gpa, o.from, {}),
                .between => |bt| {
                    try ids.put(gpa, bt.a, {});
                    try ids.put(gpa, bt.b, {});
                },
            }
        }
    }
    const n = ids.count();
    const t = ids.getIndex(target) orelse return error.UnknownTarget;

    // Dense augmented matrix: n coefficient columns + rhs_x + rhs_y.
    const cols = n + 2;
    const a = try gpa.alloc(f64, eq_count * cols);
    defer gpa.free(a);
    @memset(a, 0);
    var row: usize = 0;
    it = m.rules.iterator();
    while (it.next()) |e| {
        const self = ids.getIndex(e.key_ptr.*).?;
        for (e.value_ptr.items) |r| {
            const rw = a[row * cols ..][0..cols];
            switch (r) {
                .at => |c| {
                    rw[self] = 1;
                    rw[n] = @floatFromInt(c.x);
                    rw[n + 1] = @floatFromInt(c.y);
                },
                .offset => |o| {
                    rw[self] += 1;
                    rw[ids.getIndex(o.from).?] -= 1;
                    rw[n] = @floatFromInt(o.d.x);
                    rw[n + 1] = @floatFromInt(o.d.y);
                },
                .between => |bt| {
                    rw[self] += 2;
                    rw[ids.getIndex(bt.a).?] -= 1;
                    rw[ids.getIndex(bt.b).?] -= 1;
                },
            }
            row += 1;
        }
    }

    // Reduced row echelon form with partial pivoting.
    const eps = 1e-9;
    var pivot_row_of_col = try gpa.alloc(?usize, n);
    defer gpa.free(pivot_row_of_col);
    @memset(pivot_row_of_col, null);
    var r: usize = 0;
    for (0..n) |c| {
        if (r == eq_count) break;
        var best = r;
        for (r + 1..eq_count) |i| if (@abs(a[i * cols + c]) > @abs(a[best * cols + c])) {
            best = i;
        };
        if (@abs(a[best * cols + c]) < eps) continue;
        if (best != r) for (0..cols) |k| std.mem.swap(f64, &a[r * cols + k], &a[best * cols + k]);
        const inv = 1.0 / a[r * cols + c];
        for (0..cols) |k| a[r * cols + k] *= inv;
        for (0..eq_count) |i| {
            if (i == r) continue;
            const f = a[i * cols + c];
            if (@abs(f) < eps) continue;
            for (0..cols) |k| a[i * cols + k] -= f * a[r * cols + k];
        }
        pivot_row_of_col[c] = r;
        r += 1;
    }

    // Any all-zero row with a nonzero right-hand side means contradictory rules.
    for (r..eq_count) |i| if (@abs(a[i * cols + n]) > 1e-6 or @abs(a[i * cols + n + 1]) > 1e-6)
        return error.InconsistentDefinitions;

    // The target is determined only if its pivot row has no free-variable terms.
    const pr = pivot_row_of_col[t] orelse return error.Underdetermined;
    for (0..n) |c| if (c != t and @abs(a[pr * cols + c]) > eps) return error.Underdetermined;

    const fx = a[pr * cols + n];
    const fy = a[pr * cols + n + 1];
    const x: i64 = @intFromFloat(@round(fx));
    const y: i64 = @intFromFloat(@round(fy));
    if (@abs(fx - @as(f64, @floatFromInt(x))) > 1e-6 or @abs(fy - @as(f64, @floatFromInt(y))) > 1e-6)
        return error.NonIntegerResult;
    return .{ .x = x, .y = y };
}

const example =
    \\A is at 10606,13707
    \\B is +17,-161 from A
    \\C is -91,+60 from D
    \\E is at 10379,13888
    \\G is +0,-0 from H
    \\SHOVEL is between F and C
    \\F is at 9960,13817
    \\D is between E and B
;

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    const ex = try part1(gpa, example);
    std.debug.print("Example Part 1: {d},{d} (expected 10185,13797)\n", .{ ex.x, ex.y });

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day7/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    const ans = try part1(gpa, input);
    std.debug.print("\n⭐ Part 1 Answer: {d},{d}\n", .{ ans.x, ans.y });
    const check = try part2(gpa, input, "SHOVEL");
    std.debug.print("   (linear solver agrees on SHOVEL: {d},{d})\n", .{ check.x, check.y });
    const ans2 = try part2(gpa, input, "X");
    std.debug.print("⭐ Part 2 Answer: {d},{d}\n", .{ ans2.x, ans2.y });
}

test "part 1 example" {
    try std.testing.expectEqual(Coord{ .x = 10185, .y = 13797 }, try part1(std.testing.allocator, example));
}

test "part 2 linear solver matches part 1 on the example" {
    try std.testing.expectEqual(Coord{ .x = 10185, .y = 13797 }, try part2(std.testing.allocator, example, "SHOVEL"));
}

test "part 2 solves names only reachable through combined equations" {
    // X appears only as an operand; M = mid(X, B) and an offset back from M pin it down.
    const text = "B is at 10,10\nM is between X and B\nM is +5,+5 from B";
    try std.testing.expectEqual(Coord{ .x = 20, .y = 20 }, try part2(std.testing.allocator, text, "X"));
    try std.testing.expectError(error.Underdetermined, part2(std.testing.allocator, "Q is between X and Y\nY is at 1,1", "X"));
}

test "duplicate definitions: dead ends skipped, agreeing routes accepted, conflicts rejected" {
    const gpa = std.testing.allocator;
    const ok = "A is at 0,0\nB is +2,+2 from A\nB is between A and C\nC is at 4,4\nB is +1,+1 from NOWHERE\nSHOVEL is +0,-0 from B";
    try std.testing.expectEqual(Coord{ .x = 2, .y = 2 }, try part1(gpa, ok));
    const bad = "A is at 0,0\nSHOVEL is +1,+1 from A\nSHOVEL is +2,+2 from A";
    try std.testing.expectError(error.InconsistentDefinitions, part1(gpa, bad));
}

test "intermediate values from the puzzle text" {
    var m = try Map.parse(std.testing.allocator, example);
    defer m.deinit(std.testing.allocator);
    const gpa = std.testing.allocator;
    try std.testing.expectEqual(Coord{ .x = 10623, .y = 13546 }, try m.resolve(gpa, "B"));
    try std.testing.expectEqual(Coord{ .x = 10501, .y = 13717 }, try m.resolve(gpa, "D"));
    try std.testing.expectEqual(Coord{ .x = 10410, .y = 13777 }, try m.resolve(gpa, "C"));
}
