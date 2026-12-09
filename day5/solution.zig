//! Advent of Code 2026 - Day 5: Rhythmic Factory
//! https://adventofcode.com/2026/day/5
//! Part 1: a calculator screen starts at 0. Buttons append digits, multiply,
//! floor-divide, replace digits, convert to octal digits, or backspace.
//! Sum every distinct number reachable with at most three presses.
//! Part 2: unlimited presses, but a press that would exceed 9999 does nothing.
//! Sum every distinct reachable number (the state space is at most 10,000 values).
//!
//! Run:  zig run day5/solution.zig
//! Test: zig test day5/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const Num = u128;

const Button = union(enum) {
    append: []const u8, // digits, e.g. "9"
    mul: Num,
    div: Num,
    replace: struct { from: u8, to: u8 },
    oct,
    bksp,

    fn parse(tok: []const u8) !Button {
        if (std.mem.eql(u8, tok, "oct")) return .oct;
        if (std.mem.eql(u8, tok, "bksp")) return .bksp;
        if (tok[0] == '*') return .{ .mul = try std.fmt.parseInt(Num, tok[1..], 10) };
        if (tok[0] == '/') return .{ .div = try std.fmt.parseInt(Num, tok[1..], 10) };
        if (std.mem.indexOf(u8, tok, "->")) |i| {
            if (i != 1 or tok.len != 4) return error.BadButton;
            return .{ .replace = .{ .from = tok[0], .to = tok[3] } };
        }
        _ = try std.fmt.parseInt(Num, tok, 10); // validate digits
        return .{ .append = tok };
    }

    fn press(b: Button, x: Num) !Num {
        var buf: [128]u8 = undefined;
        return switch (b) {
            .append => |digits| if (x == 0)
                try std.fmt.parseInt(Num, digits, 10)
            else
                try std.fmt.parseInt(Num, try std.fmt.bufPrint(&buf, "{d}{s}", .{ x, digits }), 10),
            .mul => |m| try std.math.mul(Num, x, m),
            .div => |d| x / d,
            .replace => |r| blk: {
                const s = try std.fmt.bufPrint(&buf, "{d}", .{x});
                std.mem.replaceScalar(u8, s, r.from, r.to);
                break :blk try std.fmt.parseInt(Num, s, 10);
            },
            .oct => try std.fmt.parseInt(Num, try std.fmt.bufPrint(&buf, "{o}", .{x}), 10),
            .bksp => x / 10,
        };
    }
};

fn parseButtons(gpa: std.mem.Allocator, text: []const u8) ![]Button {
    var list: std.ArrayListUnmanaged(Button) = .empty;
    errdefer list.deinit(gpa);
    var rest = text;
    while (std.mem.indexOfScalar(u8, rest, '[')) |open| {
        const close = std.mem.indexOfScalarPos(u8, rest, open, ']') orelse return error.Unclosed;
        try list.append(gpa, try Button.parse(rest[open + 1 .. close]));
        rest = rest[close + 1 ..];
    }
    return list.toOwnedSlice(gpa);
}

/// Breadth-first search over screen values, up to `max_presses` levels deep
/// (null = until nothing new appears). Presses whose result exceeds `cap` are
/// ignored. Returns the sum of every distinct value seen (including 0).
fn reachableSum(gpa: std.mem.Allocator, buttons: []const Button, max_presses: ?usize, cap: ?Num) !Num {
    var seen: std.AutoHashMapUnmanaged(Num, void) = .empty;
    defer seen.deinit(gpa);
    var frontier: std.ArrayListUnmanaged(Num) = .empty;
    defer frontier.deinit(gpa);
    var next: std.ArrayListUnmanaged(Num) = .empty;
    defer next.deinit(gpa);

    try seen.put(gpa, 0, {});
    try frontier.append(gpa, 0);
    var depth: usize = 0;
    while (frontier.items.len > 0) : (depth += 1) {
        if (max_presses) |m| if (depth == m) break;
        next.clearRetainingCapacity();
        for (frontier.items) |x| for (buttons) |b| {
            const y = try b.press(x);
            if (cap) |c| if (y > c) continue;
            if (!(try seen.getOrPut(gpa, y)).found_existing) try next.append(gpa, y);
        };
        std.mem.swap(std.ArrayListUnmanaged(Num), &frontier, &next);
    }

    var sum: Num = 0;
    var it = seen.keyIterator();
    while (it.next()) |k| sum += k.*;
    return sum;
}

fn part1(gpa: std.mem.Allocator, text: []const u8) !Num {
    const buttons = try parseButtons(gpa, text);
    defer gpa.free(buttons);
    return reachableSum(gpa, buttons, 3, null);
}

fn part2(gpa: std.mem.Allocator, text: []const u8) !Num {
    const buttons = try parseButtons(gpa, text);
    defer gpa.free(buttons);
    return reachableSum(gpa, buttons, null, 9999);
}

const example = "[9] [*9] [/2] [1->9] [oct] [bksp]";

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    std.debug.print("Example Part 1: {d} (expected 4268)\n", .{try part1(gpa, example)});
    std.debug.print("Example Part 2: {d} (expected 35332647)\n", .{try part2(gpa, example)});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day5/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
    std.debug.print("⭐ Part 2 Answer: {d}\n", .{try part2(gpa, input)});
}

test "part 1 example" {
    try std.testing.expectEqual(@as(Num, 4268), try part1(std.testing.allocator, example));
}

test "part 2 example" {
    try std.testing.expectEqual(@as(Num, 35332647), try part2(std.testing.allocator, example));
}

test "button behaviour from the puzzle text" {
    const P = struct {
        fn p(tok: []const u8, x: Num) !Num {
            return (try Button.parse(tok)).press(x);
        }
    };
    try std.testing.expectEqual(@as(Num, 33), try P.p("3", 3));
    try std.testing.expectEqual(@as(Num, 1353), try P.p("*11", 123));
    try std.testing.expectEqual(@as(Num, 16), try P.p("/7", 118));
    try std.testing.expectEqual(@as(Num, 808), try P.p("1->8", 101));
    try std.testing.expectEqual(@as(Num, 8), try P.p("0->8", 0));
    try std.testing.expectEqual(@as(Num, 173), try P.p("oct", 123));
    try std.testing.expectEqual(@as(Num, 255), try P.p("oct", 173));
    try std.testing.expectEqual(@as(Num, 0), try P.p("bksp", 2));
}
