//! Advent of Code 2026 - Day 12: Unfathomable Workshop
//! https://adventofcode.com/2026/day/12
//! Every room type has a recursive template (a square grid of room names) and
//! a mundane floor plan (walls `#`, floor `.`, one doorway in the middle of each
//! wall). Start from room T in recursive mode, expand 8 times, deploy every
//! room in mundane mode and find the fewest steps from the leftmost column to
//! the rightmost column.
//!
//! Approach: the map is far too big to build (9,765,625² cells in the example),
//! but it is self-similar. A block of level L is one room type expanded L
//! times; level 0 is the mundane room. Because doorways sit in the middle of
//! each wall and every template is odd-sized, the middle doorway of a block's
//! side is also the middle doorway of the middle sub-block on that side, all
//! the way down. So each block type gets three 4×4 tables (sides N, E, S, W):
//!   D[a][b]   centre door a  → centre door b
//!   SP[s][b]  any door on side s → centre door b
//!   SS[s][t]  any door on side s → any door on side t
//! Level L+1 is built from level L with Dijkstra on a small graph: a node per
//! (sub-block, centre door), D of the sub-block inside it, cost 1 across
//! touching doors. SP/SS seed every sub-block on side s with its SP and finish
//! on side t with SP again. The answer is SS[W][E] of T at level 9. This
//! assumes optimal paths pass between sub-blocks at their centre doors; it
//! matches brute force at 0–2 expansions and the puzzle's 19472200 at 8,
//! and on the real input for every room type at 0–1 expansions.
//!
//! Run:  zig run day12/solution.zig
//! Test: zig test day12/solution.zig

const std = @import("std");

const input = @embedFile("input.txt");

const example =
    \\Room "T":
    \\
    \\92tt9
    \\2929t
    \\TTt2T
    \\ttt29
    \\99t9t
    \\
    \\##.##
    \\##..#
    \\..#..
    \\#...#
    \\##.##
    \\
    \\
    \\Room "t":
    \\
    \\t9tt9
    \\9t2tt
    \\t9t9t
    \\tt22t
    \\9tt29
    \\
    \\##.##
    \\##..#
    \\..#..
    \\#..##
    \\##.##
    \\
    \\
    \\Room "9":
    \\
    \\92229
    \\ttt9t
    \\t2ttt
    \\t9t29
    \\9tt9t
    \\
    \\##.##
    \\###.#
    \\..#..
    \\#.###
    \\##.##
    \\
    \\
    \\Room "2":
    \\
    \\92299
    \\222t2
    \\222t2
    \\9t222
    \\29229
    \\
    \\##.##
    \\#..##
    \\..#..
    \\##..#
    \\##.##
;

const inf: u64 = std.math.maxInt(u64) / 4;

const N = 0;
const E = 1;
const S = 2;
const W = 3;
const opposite = [4]usize{ S, W, N, E };
const step = [4][2]isize{ .{ -1, 0 }, .{ 0, 1 }, .{ 1, 0 }, .{ 0, -1 } };

const Mat = [4][4]u64;
const inf_mat: Mat = @splat(@splat(inf));

const Room = struct {
    template: []const []const u8,
    plan: []const []const u8,
};

const Schematic = struct {
    rooms: [256]?Room = @splat(null),
    names: std.ArrayListUnmanaged(u8) = .empty,
    lines: std.ArrayListUnmanaged([]const u8) = .empty,
    size: usize = 0, // template side length (same for every room)

    fn deinit(self: *Schematic, gpa: std.mem.Allocator) void {
        self.names.deinit(gpa);
        self.lines.deinit(gpa);
    }

    fn room(self: *const Schematic, name: u8) Room {
        return self.rooms[name].?;
    }
};

/// Parse `Room "X":` blocks, each followed by two blank-line separated grids.
fn parse(gpa: std.mem.Allocator, text: []const u8) !Schematic {
    var sch: Schematic = .{};
    errdefer sch.deinit(gpa);

    // Collect trimmed lines first so grids can be slices of one array.
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |raw| try sch.lines.append(gpa, std.mem.trim(u8, raw, " \t\r"));
    const lines = sch.lines.items;

    // Ranges are recorded first and turned into slices once `lines` is final.
    const Pending = struct { name: u8, t0: usize, t1: usize, p0: usize, p1: usize };
    var pending: std.ArrayListUnmanaged(Pending) = .empty;
    defer pending.deinit(gpa);

    var i: usize = 0;
    while (i < lines.len) {
        const line = lines[i];
        if (line.len == 0) {
            i += 1;
            continue;
        }
        if (!std.mem.startsWith(u8, line, "Room \"") or line.len != 9 or !std.mem.endsWith(u8, line, "\":"))
            return error.BadHeader;
        const name = line[6];
        i += 1;
        var grids: [2][2]usize = undefined;
        for (&grids) |*g| {
            while (i < lines.len and lines[i].len == 0) i += 1;
            g[0] = i;
            while (i < lines.len and lines[i].len != 0) i += 1;
            g[1] = i;
            if (g[1] == g[0]) return error.MissingGrid;
        }
        try pending.append(gpa, .{ .name = name, .t0 = grids[0][0], .t1 = grids[0][1], .p0 = grids[1][0], .p1 = grids[1][1] });
    }

    for (pending.items) |p| {
        if (sch.rooms[p.name] != null) return error.DuplicateRoom;
        const r: Room = .{ .template = lines[p.t0..p.t1], .plan = lines[p.p0..p.p1] };
        try checkSquareOdd(r.template);
        try checkSquareOdd(r.plan);
        if (sch.size == 0) sch.size = r.template.len;
        if (r.template.len != sch.size) return error.MixedTemplateSizes;
        sch.rooms[p.name] = r;
        try sch.names.append(gpa, p.name);
    }
    for (sch.names.items) |name| {
        for (sch.room(name).template) |row| for (row) |c| {
            if (sch.rooms[c] == null) return error.UnknownRoom;
        };
    }
    return sch;
}

fn checkSquareOdd(grid: []const []const u8) !void {
    if (grid.len % 2 == 0) return error.EvenGrid;
    for (grid) |row| if (row.len != grid.len) return error.NotSquare;
}

/// Door-to-door BFS distances inside one mundane room.
fn mundane(plan: []const []const u8) Mat {
    const n = plan.len;
    const m = n / 2;
    const doors = [4][2]usize{ .{ 0, m }, .{ m, n - 1 }, .{ n - 1, m }, .{ m, 0 } };
    var out = inf_mat;
    var dist: [64 * 64]u64 = undefined;
    var queue: [64 * 64]usize = undefined;
    std.debug.assert(n <= 64);
    for (doors, 0..) |d, a| {
        if (plan[d[0]][d[1]] != '.') continue;
        @memset(dist[0 .. n * n], inf);
        var head: usize = 0;
        var tail: usize = 0;
        dist[d[0] * n + d[1]] = 0;
        queue[tail] = d[0] * n + d[1];
        tail += 1;
        while (head < tail) : (head += 1) {
            const cur = queue[head];
            const r = cur / n;
            const c = cur % n;
            for (step) |s| {
                const rr = @as(isize, @intCast(r)) + s[0];
                const cc = @as(isize, @intCast(c)) + s[1];
                if (rr < 0 or cc < 0 or rr >= n or cc >= n) continue;
                const nr: usize = @intCast(rr);
                const nc: usize = @intCast(cc);
                if (plan[nr][nc] != '.' or dist[nr * n + nc] != inf) continue;
                dist[nr * n + nc] = dist[cur] + 1;
                queue[tail] = nr * n + nc;
                tail += 1;
            }
        }
        for (doors, 0..) |e, b| out[a][b] = dist[e[0] * n + e[1]];
    }
    return out;
}

fn onSide(i: usize, j: usize, side: usize, n: usize) bool {
    return switch (side) {
        N => i == 0,
        S => i == n - 1,
        W => j == 0,
        E => j == n - 1,
        else => unreachable,
    };
}

/// Node index of the centre door `side` of the whole block.
fn centre(side: usize, n: usize) usize {
    const m = n / 2;
    const ij: [2]usize = switch (side) {
        N => .{ 0, m },
        E => .{ m, n - 1 },
        S => .{ n - 1, m },
        W => .{ m, 0 },
        else => unreachable,
    };
    return (ij[0] * n + ij[1]) * 4 + side;
}

/// Dijkstra over (sub-block, door) nodes; `dist` holds the sources on entry.
/// Dense O(V²): V = 4n² is a few hundred at most.
fn coarse(template: []const []const u8, d: *const [256]Mat, dist: []u64, done: []bool) void {
    const n = template.len;
    @memset(done, false);
    while (true) {
        var best: u64 = inf;
        var u: usize = 0;
        for (dist, 0..) |x, k| if (!done[k] and x < best) {
            best = x;
            u = k;
        };
        if (best == inf) return;
        done[u] = true;
        const p = u % 4;
        const i = u / 4 / n;
        const j = u / 4 % n;
        const sub = &d[template[i][j]];
        for (0..4) |q| {
            const w = sub[p][q];
            if (w < inf and best + w < dist[u - p + q]) dist[u - p + q] = best + w;
        }
        const ii = @as(isize, @intCast(i)) + step[p][0];
        const jj = @as(isize, @intCast(j)) + step[p][1];
        if (ii >= 0 and jj >= 0 and ii < n and jj < n) {
            const v = (@as(usize, @intCast(ii)) * n + @as(usize, @intCast(jj))) * 4 + opposite[p];
            if (best + 1 < dist[v]) dist[v] = best + 1;
        }
    }
}

/// Fewest steps from the left column to the right column after `expansions`
/// recursive expansions of room `top`.
fn solve(gpa: std.mem.Allocator, sch: *const Schematic, top: u8, expansions: usize) !u64 {
    const n = sch.size;
    var tabs: [3][256]Mat = undefined; // D, SP, SS
    var next: [3][256]Mat = undefined;
    for (sch.names.items) |name| {
        const m = mundane(sch.room(name).plan);
        for (&tabs) |*t| t[name] = m; // one door per side: all three agree
    }

    const dist = try gpa.alloc(u64, n * n * 4);
    defer gpa.free(dist);
    const done = try gpa.alloc(bool, n * n * 4);
    defer gpa.free(done);

    for (0..expansions + 1) |_| {
        const d, const sp, const ss = .{ &tabs[0], &tabs[1], &tabs[2] };
        for (sch.names.items) |name| {
            const tpl = sch.room(name).template;
            var nd = inf_mat;
            var nsp = inf_mat;
            var nss = inf_mat;
            for (0..4) |a| {
                @memset(dist, inf);
                dist[centre(a, n)] = 0;
                coarse(tpl, d, dist, done);
                for (0..4) |b| nd[a][b] = dist[centre(b, n)];
            }
            for (0..4) |s| {
                @memset(dist, inf);
                for (0..n) |i| for (0..n) |j| if (onSide(i, j, s, n)) {
                    for (0..4) |p| dist[(i * n + j) * 4 + p] = sp[tpl[i][j]][s][p];
                };
                coarse(tpl, d, dist, done);
                for (0..4) |b| nsp[s][b] = dist[centre(b, n)];
                for (0..4) |t| {
                    var best: u64 = inf;
                    for (0..n) |i| for (0..n) |j| if (onSide(i, j, t, n)) {
                        const sub = tpl[i][j];
                        for (0..4) |p| {
                            const x = dist[(i * n + j) * 4 + p];
                            const y = sp[sub][t][p];
                            if (x < inf and y < inf) best = @min(best, x + y);
                        }
                        // A corner sub-block touches both sides by itself.
                        if (onSide(i, j, s, n)) best = @min(best, ss[sub][s][t]);
                    };
                    nss[s][t] = best;
                }
            }
            next[0][name] = nd;
            next[1][name] = nsp;
            next[2][name] = nss;
        }
        tabs = next;
    }
    return tabs[2][top][W][E];
}

fn part1(gpa: std.mem.Allocator, text: []const u8) !u64 {
    var sch = try parse(gpa, text);
    defer sch.deinit(gpa);
    return solve(gpa, &sch, 'T', 8);
}

pub fn main() !void {
    var gpa_state: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa_state.deinit();
    const gpa = gpa_state.allocator();

    std.debug.print("Example Part 1: {d} (expected 19472200)\n", .{try part1(gpa, example)});

    if (std.mem.trim(u8, input, " \r\n\t").len == 0) {
        std.debug.print("\nNo input in day12/input.txt. Please paste your puzzle input there.\n", .{});
        return;
    }
    std.debug.print("\n⭐ Part 1 Answer: {d}\n", .{try part1(gpa, input)});
}

/// Build the full map and BFS it. Only for small expansion counts.
fn bruteForce(gpa: std.mem.Allocator, sch: *const Schematic, top: u8, expansions: usize) !u64 {
    var names: std.ArrayListUnmanaged(u8) = .empty;
    defer names.deinit(gpa);
    const t = sch.size;
    var side: usize = t;
    for (sch.room(top).template) |row| try names.appendSlice(gpa, row);
    for (0..expansions) |_| {
        const big = side * t;
        const grown = try gpa.alloc(u8, big * big);
        defer gpa.free(grown);
        for (0..big) |r| for (0..big) |c| {
            grown[r * big + c] = sch.room(names.items[(r / t) * side + c / t]).template[r % t][c % t];
        };
        names.clearRetainingCapacity();
        try names.appendSlice(gpa, grown);
        side = big;
    }
    const m = sch.room(top).plan.len;
    const n = side * m;
    const open = try gpa.alloc(bool, n * n);
    defer gpa.free(open);
    for (0..n) |r| for (0..n) |c| {
        open[r * n + c] = sch.room(names.items[(r / m) * side + c / m]).plan[r % m][c % m] == '.';
    };
    const dist = try gpa.alloc(u64, n * n);
    defer gpa.free(dist);
    @memset(dist, inf);
    var queue = try gpa.alloc(usize, n * n);
    defer gpa.free(queue);
    var head: usize = 0;
    var tail: usize = 0;
    for (0..n) |r| if (open[r * n]) {
        dist[r * n] = 0;
        queue[tail] = r * n;
        tail += 1;
    };
    while (head < tail) : (head += 1) {
        const cur = queue[head];
        if (cur % n == n - 1) return dist[cur];
        const r = cur / n;
        const c = cur % n;
        for (step) |s| {
            const rr = @as(isize, @intCast(r)) + s[0];
            const cc = @as(isize, @intCast(c)) + s[1];
            if (rr < 0 or cc < 0 or rr >= n or cc >= n) continue;
            const v = @as(usize, @intCast(rr)) * n + @as(usize, @intCast(cc));
            if (!open[v] or dist[v] != inf) continue;
            dist[v] = dist[cur] + 1;
            queue[tail] = v;
            tail += 1;
        }
    }
    return inf;
}

test "part 1 example" {
    try std.testing.expectEqual(@as(u64, 19472200), try part1(std.testing.allocator, example));
}

test "small expansions from the text" {
    const gpa = std.testing.allocator;
    var sch = try parse(gpa, example);
    defer sch.deinit(gpa);
    try std.testing.expectEqual(@as(u64, 40), try solve(gpa, &sch, 'T', 0));
}

test "hierarchy matches brute force on the input" {
    // 1 expansion is the deepest that fits (6859² cells); it is also the first
    // level where sub-blocks have more than one door per side. Run with
    // -O ReleaseFast: it checks every room type as the top room.
    if (std.mem.trim(u8, input, " \r\n\t").len == 0) return error.SkipZigTest;
    const gpa = std.testing.allocator;
    var sch = try parse(gpa, input);
    defer sch.deinit(gpa);
    for (sch.names.items) |name| {
        for (0..2) |k| {
            try std.testing.expectEqual(try bruteForce(gpa, &sch, name, k), try solve(gpa, &sch, name, k));
        }
    }
}

test "hierarchy matches brute force on the example" {
    const gpa = std.testing.allocator;
    var sch = try parse(gpa, example);
    defer sch.deinit(gpa);
    for (0..3) |k| {
        try std.testing.expectEqual(try bruteForce(gpa, &sch, 'T', k), try solve(gpa, &sch, 'T', k));
    }
}
