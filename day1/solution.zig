//! Advent of Code 2026 - Day 1: Dusty Shed
//! https://adventofcode.com/2026/day/1
//! Part 1: multiply the three most common container IDs.
//! Part 2: multiply the three least common container IDs.
//!
//! Run:  zig run day1/solution.zig
//! Test: zig test day1/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const example =
    \\57
    \\57
    \\55
    \\57
    \\76
    \\78
    \\57
    \\45
    \\43
    \\78
    \\43
    \\76
    \\43
    \\78
    \\57
    \\45
    \\57
    \\76
    \\43
    \\43
    \\76
;

const Entry = struct { id: u64, count: u64 };

fn byCountDesc(_: void, a: Entry, b: Entry) bool {
    return a.count > b.count;
}

/// Count each ID and return them sorted most common first. Caller owns the slice.
fn rankIds(gpa: std.mem.Allocator, text: []const u8) ![]Entry {
    var counts: std.AutoHashMapUnmanaged(u64, u64) = .empty;
    defer counts.deinit(gpa);

    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |line| {
        const id = try std.fmt.parseInt(u64, std.mem.trim(u8, line, " \t"), 10);
        const gop = try counts.getOrPut(gpa, id);
        if (!gop.found_existing) gop.value_ptr.* = 0;
        gop.value_ptr.* += 1;
    }
    if (counts.count() < 3) return error.NotEnoughIds;

    const ranked = try gpa.alloc(Entry, counts.count());
    var it = counts.iterator();
    var i: usize = 0;
    while (it.next()) |kv| : (i += 1) ranked[i] = .{ .id = kv.key_ptr.*, .count = kv.value_ptr.* };
    std.mem.sort(Entry, ranked, {}, byCountDesc);
    return ranked;
}

/// Multiply three entries' IDs, logging them and warning if `edge` ties with `beyond`.
fn product3(label: []const u8, three: []const Entry, edge: Entry, beyond: ?Entry) u64 {
    if (beyond) |b| if (b.count == edge.count)
        std.debug.print("warning: {s}: tie at count {d}, answer may be ambiguous\n", .{ label, edge.count });
    std.debug.print("{s} (id x count): {d}x{d}, {d}x{d}, {d}x{d}\n", .{
        label, three[0].id, three[0].count, three[1].id, three[1].count, three[2].id, three[2].count,
    });
    return three[0].id * three[1].id * three[2].id;
}

/// Part 1: product of the three most common IDs.
fn part1(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const r = try rankIds(gpa, text);
    defer gpa.free(r);
    return product3("Most common", r[0..3], r[2], if (r.len > 3) r[3] else null);
}

/// Part 2: product of the three least common IDs.
fn part2(gpa: std.mem.Allocator, text: []const u8) !u64 {
    const r = try rankIds(gpa, text);
    defer gpa.free(r);
    const n = r.len;
    return product3("Least common", r[n - 3 ..], r[n - 3], if (n > 3) r[n - 4] else null);
}

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    std.debug.print("Example Part 1: {d} (expected 186276)\n", .{try part1(gpa, example)});
    std.debug.print("Example Part 2: {d} (expected 193050)\n", .{try part2(gpa, example)});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day1/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(gpa, input)});
}

test "part 1 example" {
    try std.testing.expectEqual(@as(u64, 186276), try part1(std.testing.allocator, example));
}

test "part 2 example" {
    try std.testing.expectEqual(@as(u64, 193050), try part2(std.testing.allocator, example));
}
