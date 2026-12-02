//! Advent of Code 2026 - Day 2: Fulminating Farmland
//! https://adventofcode.com/2026/day/2
//! Part 1: waypoints repeat in the cycle "roygbv". Starting on red, each
//! program letter moves the robot to the next waypoint of that color
//! (never the one it's on). Sum the distances.
//! Part 2: rearrange the program greedily so every move is as long as possible.
//!
//! Run:  zig run day2/solution.zig
//! Test: zig test day2/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const cycle = "roygbv";

fn colorIndex(c: u8) !u8 {
    return @intCast(std.mem.indexOfScalar(u8, cycle, c) orelse return error.UnknownColor);
}

/// Part 1: total distance travelled, starting at red (index 0).
fn part1(text: []const u8) !u64 {
    var pos: u8 = 0;
    var total: u64 = 0;
    for (text) |c| {
        if (std.ascii.isWhitespace(c)) continue;
        const target = try colorIndex(c);
        // Steps forward to the next `target`, 1..6 (6 = a full lap to the same color).
        const dist = (target + cycle.len - pos - 1) % cycle.len + 1;
        total += dist;
        pos = target;
    }
    return total;
}

/// Part 2: greedily pick, at each step, the remaining color furthest ahead.
/// From position p, distance 6 is color p itself, distance 5 is p-1, ... distance 1 is p+1.
fn part2(text: []const u8) !u64 {
    var counts: [cycle.len]u64 = @splat(0);
    var remaining: u64 = 0;
    for (text) |c| {
        if (std.ascii.isWhitespace(c)) continue;
        counts[try colorIndex(c)] += 1;
        remaining += 1;
    }

    var pos: usize = 0;
    var total: u64 = 0;
    while (remaining > 0) : (remaining -= 1) {
        var dist: usize = cycle.len;
        while (dist >= 1) : (dist -= 1) {
            const target = (pos + dist) % cycle.len;
            if (counts[target] > 0) {
                counts[target] -= 1;
                total += dist;
                pos = target;
                break;
            }
        }
    }
    return total;
}

pub fn main() !void {
    std.debug.print("Example Part 1: {d} (expected 16)\n", .{try part1("obbvb")});
    std.debug.print("Example Part 2: {d} (expected 32)\n", .{try part2("rybryb")});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day2/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(input)});
}

test "part 1 examples" {
    try std.testing.expectEqual(@as(u64, 16), try part1("obbvb"));
    try std.testing.expectEqual(@as(u64, 11), try part1("roygbv"));
    try std.testing.expectEqual(@as(u64, 30), try part1("vbgyor"));
    try std.testing.expectEqual(@as(u64, 35), try part1("vvvvvv"));
}

test "part 2 examples" {
    try std.testing.expectEqual(@as(u64, 32), try part2("rybryb"));
    try std.testing.expectEqual(@as(u64, 33), try part2("vrvbvg"));
    try std.testing.expectEqual(@as(u64, 55), try part2("groovyyoyo"));
    try std.testing.expectEqual(@as(u64, 103), try part2("roygbvroygbvroygbv"));
}
