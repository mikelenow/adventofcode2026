//! Advent of Code 2026 - Day 4: Perilous Pier
//! https://adventofcode.com/2026/day/4
//! Part 1: for each barcode (colors roygbv, `?` = unknown), find the shortest
//! instruction sequence that, repeated and truncated, matches every known color.
//! That is the barcode's smallest period p: positions i and i+p must never
//! hold two different known colors. Sum over all barcodes.
//! Part 2: the lines are really one barcode; join them and find its smallest period.
//!
//! Run:  zig run day4/solution.zig
//! Test: zig test day4/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

/// True if `code` can be produced by repeating some sequence of length p.
fn fitsPeriod(code: []const u8, p: usize) bool {
    for (0..p) |start| {
        var seen: u8 = '?';
        var i = start;
        while (i < code.len) : (i += p) {
            const c = code[i];
            if (c == '?') continue;
            if (seen == '?') seen = c else if (seen != c) return false;
        }
    }
    return true;
}

/// Smallest period of a barcode (1 for an all-`?` barcode).
fn minInstructions(code: []const u8) usize {
    for (1..code.len) |p| if (fitsPeriod(code, p)) return p;
    return @max(code.len, 1);
}

fn part1(text: []const u8) !u64 {
    var total: u64 = 0;
    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |raw| {
        const code = std.mem.trim(u8, raw, " \t");
        for (code) |c| if (std.mem.indexOfScalar(u8, "roygbv?", c) == null) return error.BadBarcode;
        total += minInstructions(code);
    }
    return total;
}

/// Part 2: join all lines into one barcode and return its smallest period.
fn part2(gpa: std.mem.Allocator, text: []const u8) !u64 {
    var code: std.ArrayListUnmanaged(u8) = .empty;
    defer code.deinit(gpa);
    for (text) |c| {
        if (std.ascii.isWhitespace(c)) continue;
        if (std.mem.indexOfScalar(u8, "roygbv?", c) == null) return error.BadBarcode;
        try code.append(gpa, c);
    }
    return minInstructions(code.items);
}

const example2 =
    \\rro??
    \\?g
    \\?g???
    \\??r?????
    \\??g?
    \\??
    \\yy?v?o
    \\???v
    \\b?g??
    \\?y??v?or
    \\????r?o
    \\??
    \\?????
    \\?r??v?r
;

const example =
    \\rgbrgbrgbr
    \\?rv
    \\o??v???y
    \\??bg?v??
    \\??b?????
    \\???
;

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    std.debug.print("Example Part 1: {d} (expected 16)\n", .{try part1(example)});
    std.debug.print("Example Part 2: {d} (expected 16)\n", .{try part2(gpa, example2)});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day4/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(gpa, input)});
}

test "part 1 per-barcode examples" {
    const cases = [_]struct { []const u8, usize }{
        .{ "rgbrgbrgbr", 3 }, .{ "?rv", 2 },      .{ "o??v???y", 5 },
        .{ "??bg?v??", 4 },   .{ "??b?????", 1 }, .{ "???", 1 },
    };
    for (cases) |c| try std.testing.expectEqual(c[1], minInstructions(c[0]));
    try std.testing.expectEqual(@as(u64, 16), try part1(example));
}

test "part 2 example" {
    try std.testing.expectEqual(@as(u64, 16), try part2(std.testing.allocator, example2));
}
