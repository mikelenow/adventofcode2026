//! Advent of Code 2026 - Day 8: Word Pass
//! https://adventofcode.com/2026/day/8
//! Part 1: grow a string from a seed. On step N (1-based), take the N letters
//! starting at the Nth letter, reverse them, and append them. The password is
//! the `length` letters starting at letter `start` (1-based).
//!
//! Approach: never build the string. After step N its length is
//! L(N) = len(seed) + N(N+1)/2, so any position p >= len(seed) lies in exactly
//! one appended block. Within step N's block at offset k, the letter is a copy of
//! position (N-1) + (N-1-k), which is strictly smaller than p. Jump back until p
//! lands inside the seed.
//!
//! Part 2: same, with 100000000000000 added to the start. The jump-back lookup
//! handles that directly: the first jump from step N lands below 2N.
//!
//! Run:  zig run day8/solution.zig
//! Test: zig test day8/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const Params = struct { seed: []const u8, start: u64, length: u64 };

fn parse(text: []const u8) !Params {
    var p: Params = .{ .seed = "", .start = 0, .length = 0 };
    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t");
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse return error.BadLine;
        const key = std.mem.trim(u8, line[0..colon], " ");
        const val = std.mem.trim(u8, line[colon + 1 ..], " ");
        if (std.mem.eql(u8, key, "Seed")) {
            p.seed = val;
        } else if (std.mem.eql(u8, key, "Password start")) {
            p.start = try std.fmt.parseInt(u64, val, 10);
        } else if (std.mem.eql(u8, key, "Password length")) {
            p.length = try std.fmt.parseInt(u64, val, 10);
        } else return error.UnknownKey;
    }
    if (p.seed.len == 0 or p.start == 0 or p.length == 0) return error.MissingParameter;
    return p;
}

/// Length of the string after `n` steps.
fn lenAfter(seed_len: u64, n: u64) u64 {
    return seed_len + n * (n + 1) / 2;
}

/// Letter at 0-based position `pos` of the (infinitely) grown string.
fn charAt(seed: []const u8, pos: u64) !u8 {
    var p = pos;
    while (p >= seed.len) {
        // Smallest step n with lenAfter(n) > p (binary search).
        var lo: u64 = 1;
        var hi: u64 = 1;
        while (lenAfter(seed.len, hi) <= p) hi *= 2;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (lenAfter(seed.len, mid) > p) hi = mid else lo = mid + 1;
        }
        const n = lo;
        const k = p - lenAfter(seed.len, n - 1);
        const src = (n - 1) + (n - 1 - k);
        // Step n reads letters (n-1)..(2n-2); they must already exist.
        if (2 * n - 1 > lenAfter(seed.len, n - 1)) return error.SeedTooShort;
        p = src;
    }
    return seed[@intCast(p)];
}

fn password(gpa: std.mem.Allocator, p: Params) ![]u8 {
    const out = try gpa.alloc(u8, @intCast(p.length));
    errdefer gpa.free(out);
    for (out, 0..) |*c, i| c.* = try charAt(p.seed, p.start - 1 + i);
    return out;
}

fn part1(gpa: std.mem.Allocator, text: []const u8) ![]u8 {
    return password(gpa, try parse(text));
}

const part2_offset: u64 = 100_000_000_000_000;

fn part2(gpa: std.mem.Allocator, text: []const u8) ![]u8 {
    var p = try parse(text);
    p.start += part2_offset;
    return password(gpa, p);
}

const example =
    \\Seed: abcde
    \\Password start: 60
    \\Password length: 8
;

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    const ex = try part1(gpa, example);
    defer gpa.free(ex);
    std.debug.print("Example Part 1: {s} (expected dceacbed)\n", .{ex});
    const ex2 = try part2(gpa, example);
    defer gpa.free(ex2);
    std.debug.print("Example Part 2: {s} (expected edebcaac)\n", .{ex2});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day8/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    const ans = try part1(gpa, input);
    defer gpa.free(ans);
    std.debug.print("\n⭐ Part 1 Answer: {s}\n", .{ans});
    const ans2 = try part2(gpa, input);
    defer gpa.free(ans2);
    std.debug.print("⭐ Part 2 Answer: {s}\n", .{ans2});
}

/// Reference implementation: literally build the string (tests only).
fn simulate(gpa: std.mem.Allocator, seed: []const u8, need: usize) ![]u8 {
    var s: std.ArrayListUnmanaged(u8) = .empty;
    errdefer s.deinit(gpa);
    try s.appendSlice(gpa, seed);
    var n: usize = 0;
    while (s.items.len < need) {
        n += 1;
        var i: usize = 2 * n - 1;
        while (i > n - 1) : (i -= 1) try s.append(gpa, s.items[i - 1]);
    }
    return s.toOwnedSlice(gpa);
}

test "part 1 example" {
    const got = try part1(std.testing.allocator, example);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings("dceacbed", got);
}

test "part 2 example" {
    const got = try part2(std.testing.allocator, example);
    defer std.testing.allocator.free(got);
    try std.testing.expectEqualStrings("edebcaac", got);
}

test "first steps match the puzzle text" {
    const s = try simulate(std.testing.allocator, "abcde", 11);
    defer std.testing.allocator.free(s);
    try std.testing.expectEqualStrings("abcdeacbedc", s);
}

test "jump-back lookup matches brute-force simulation" {
    const gpa = std.testing.allocator;
    for ([_][]const u8{ "abcde", "xy", "qwertyuiop" }) |seed| {
        const s = try simulate(gpa, seed, 5000);
        defer gpa.free(s);
        for (s, 0..) |c, i| try std.testing.expectEqual(c, try charAt(seed, i));
    }
}
