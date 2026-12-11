//! Advent of Code 2026 - Day 11: Sprawling Warehouse
//! https://adventofcode.com/2026/day/11
//! Part 1: run a one-register program. Each line is `acc = acc + X` or
//! `acc = X - acc`, optionally followed by `if acc < Y` / `if acc > Y`.
//! Start with acc = 2026 and execute top to bottom once.
//!
//! Approach: parse each line into a small instruction struct and simulate
//! (i64 arithmetic).
//!
//! Part 2: count every integer start value (any sign) that ends at 2026.
//! Approach: work backwards from {2026}, keeping the set of values that still
//! reach it as sorted, merged, disjoint intervals. For each instruction (last
//! to first) the earlier set is
//!   (values that pass the condition whose result lands in the set)
//!   + (values that fail the condition and are already in the set).
//! Both are interval shifts or reflections plus a clip at the threshold. The
//! set never becomes unbounded because it starts finite.
//!
//! Run:  zig run day11/solution.zig
//! Test: zig test day11/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const example =
    \\acc = acc + 48 if acc < 460
    \\acc = 1538 - acc
    \\acc = 2109 - acc if acc > 1055
    \\acc = acc + 513
    \\acc = acc + -8 if acc > 1554
    \\acc = 3937 - acc
    \\acc = 4773 - acc if acc > 2385
    \\acc = acc + 1 if acc > 2380
    \\acc = 4765 - acc if acc < 2382
    \\acc = acc + -1 if acc < 2384
    \\acc = 4769 - acc if acc < 2385
    \\acc = acc + -359
;

const Op = enum { add, sub_from };
const Cond = enum { none, lt, gt };

const Instr = struct {
    op: Op,
    x: i64,
    cond: Cond = .none,
    y: i64 = 0,

    fn apply(self: Instr, acc: i64) i64 {
        const active = switch (self.cond) {
            .none => true,
            .lt => acc < self.y,
            .gt => acc > self.y,
        };
        if (!active) return acc;
        return switch (self.op) {
            .add => acc + self.x,
            .sub_from => self.x - acc,
        };
    }
};

fn parseLine(line: []const u8) !Instr {
    // Tokens: acc = <a> <op> <b> [if acc <cmp> <y>]
    var toks: [9][]const u8 = undefined;
    var n: usize = 0;
    var it = std.mem.tokenizeScalar(u8, line, ' ');
    while (it.next()) |t| {
        if (n == toks.len) return error.BadLine;
        toks[n] = t;
        n += 1;
    }
    if (n != 5 and n != 9) return error.BadLine;
    if (!std.mem.eql(u8, toks[0], "acc") or !std.mem.eql(u8, toks[1], "=")) return error.BadLine;

    var ins: Instr = undefined;
    if (std.mem.eql(u8, toks[2], "acc") and std.mem.eql(u8, toks[3], "+")) {
        ins = .{ .op = .add, .x = try std.fmt.parseInt(i64, toks[4], 10) };
    } else if (std.mem.eql(u8, toks[3], "-") and std.mem.eql(u8, toks[4], "acc")) {
        ins = .{ .op = .sub_from, .x = try std.fmt.parseInt(i64, toks[2], 10) };
    } else return error.BadLine;

    if (n == 9) {
        if (!std.mem.eql(u8, toks[5], "if") or !std.mem.eql(u8, toks[6], "acc")) return error.BadLine;
        ins.cond = if (std.mem.eql(u8, toks[7], "<")) .lt else if (std.mem.eql(u8, toks[7], ">")) .gt else return error.BadLine;
        ins.y = try std.fmt.parseInt(i64, toks[8], 10);
    }
    return ins;
}

fn parse(gpa: std.mem.Allocator, text: []const u8) ![]Instr {
    var list: std.ArrayListUnmanaged(Instr) = .empty;
    errdefer list.deinit(gpa);
    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t");
        if (line.len == 0) continue;
        try list.append(gpa, try parseLine(line));
    }
    return list.toOwnedSlice(gpa);
}

fn run(prog: []const Instr, start: i64) i64 {
    var acc = start;
    for (prog) |ins| acc = ins.apply(acc);
    return acc;
}

fn part1(gpa: std.mem.Allocator, text: []const u8) !i64 {
    const prog = try parse(gpa, text);
    defer gpa.free(prog);
    return run(prog, 2026);
}

const Interval = struct { lo: i64, hi: i64 };

/// Sort `list` and merge overlapping or adjacent intervals in place.
fn normalize(list: *std.ArrayListUnmanaged(Interval)) void {
    const items = list.items;
    std.mem.sort(Interval, items, {}, struct {
        fn lt(_: void, a: Interval, b: Interval) bool {
            return a.lo < b.lo;
        }
    }.lt);
    var n: usize = 0;
    for (items) |iv| {
        if (n > 0 and iv.lo <= items[n - 1].hi + 1) {
            items[n - 1].hi = @max(items[n - 1].hi, iv.hi);
        } else {
            items[n] = iv;
            n += 1;
        }
    }
    list.shrinkRetainingCapacity(n);
}

fn appendClipped(gpa: std.mem.Allocator, out: *std.ArrayListUnmanaged(Interval), iv: Interval, lo: i64, hi: i64) !void {
    const a = @max(iv.lo, lo);
    const b = @min(iv.hi, hi);
    if (a <= b) try out.append(gpa, .{ .lo = a, .hi = b });
}

/// Number of start values whose final accumulator equals `target`.
fn countPreimages(gpa: std.mem.Allocator, prog: []const Instr, target: i64) !u64 {
    const inf = std.math.maxInt(i64);
    const ninf = std.math.minInt(i64);
    var cur: std.ArrayListUnmanaged(Interval) = .empty;
    defer cur.deinit(gpa);
    var next: std.ArrayListUnmanaged(Interval) = .empty;
    defer next.deinit(gpa);
    try cur.append(gpa, .{ .lo = target, .hi = target });

    var i = prog.len;
    while (i > 0) {
        i -= 1;
        const ins = prog[i];
        // Range of values for which the instruction runs / is skipped.
        var act_lo: i64 = ninf;
        var act_hi: i64 = inf;
        var skip_lo: i64 = 1;
        var skip_hi: i64 = 0; // empty
        switch (ins.cond) {
            .none => {},
            .lt => {
                act_hi = ins.y - 1;
                skip_lo = ins.y;
                skip_hi = inf;
            },
            .gt => {
                act_lo = ins.y + 1;
                skip_lo = ninf;
                skip_hi = ins.y;
            },
        }
        next.clearRetainingCapacity();
        for (cur.items) |iv| {
            const pre: Interval = switch (ins.op) {
                .add => .{ .lo = iv.lo - ins.x, .hi = iv.hi - ins.x },
                .sub_from => .{ .lo = ins.x - iv.hi, .hi = ins.x - iv.lo },
            };
            try appendClipped(gpa, &next, pre, act_lo, act_hi);
            try appendClipped(gpa, &next, iv, skip_lo, skip_hi);
        }
        normalize(&next);
        std.mem.swap(std.ArrayListUnmanaged(Interval), &cur, &next);
    }

    var total: u64 = 0;
    for (cur.items) |iv| total += @intCast(iv.hi - iv.lo + 1);
    return total;
}

fn part2(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const prog = try parse(gpa, text);
    defer gpa.free(prog);
    return countPreimages(gpa, prog, 2026);
}

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    std.debug.print("Example Part 1: {d} (expected 3545)\n", .{try part1(gpa, example)});
    std.debug.print("Example Part 2: {d} (expected 40)\n", .{try part2(gpa, example)});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day11/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(gpa, input)});
}

test "part 1 example" {
    try std.testing.expectEqual(@as(i64, 3545), try part1(std.testing.allocator, example));
}

test "instruction examples from the text" {
    const a = try parseLine("acc = acc + -3");
    const b = try parseLine("acc = 93 - acc");
    try std.testing.expectEqual(@as(i64, 85), b.apply(a.apply(11)));
    const c = try parseLine("acc = acc + 10 if acc < 100");
    try std.testing.expectEqual(@as(i64, 100), c.apply(90));
    try std.testing.expectEqual(@as(i64, 100), c.apply(100));
}

test "part 2 example" {
    try std.testing.expectEqual(@as(u64, 40), try part2(std.testing.allocator, example));
}

test "part 2 matches brute force on the example" {
    const gpa = std.testing.allocator;
    const prog = try parse(gpa, example);
    defer gpa.free(prog);
    var hits: u64 = 0;
    var x: i64 = -10000;
    while (x <= 10000) : (x += 1) {
        if (run(prog, x) == 2026) hits += 1;
    }
    try std.testing.expectEqual(hits, try countPreimages(gpa, prog, 2026));
}
