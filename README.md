# Advent of Code 2026

Solutions for [Advent of Code 2026](https://adventofcode.com/2026), written in [Zig](https://ziglang.org) (0.17).

Each day lives in `dayN/` with a `solution.zig` and an `input.txt` (embedded at compile time).

```sh
zig run day1/solution.zig    # solve
zig test day1/solution.zig   # check against the puzzle examples
```

## Solutions

| Day | Puzzle | Part 1 | Part 2 |
|----:|--------|--------|--------|
| [1](day1/solution.zig) | Dusty Shed | **Frequency count + sort**: tally IDs in a hash map, sort by count, multiply the top 3. O(n log n) | Same ranking, multiply the bottom 3. |
| [2](day2/solution.zig) | Fulminating Farmland | **Modular arithmetic simulation**: distance to the next waypoint of a color is `((target − pos − 1) mod 6) + 1`, summed over the program. O(n) | **Greedy**: count letters per color, then at each step take the remaining color furthest ahead (6, 5, … 1 steps). O(6n) |
| [3](day3/solution.zig) | Foggy Forest | **Pairwise row scan**: each pair of trees in a row fixes side `d`; check the two cells `d` rows below. O(rows · w²) | **Edge-vector enumeration**: every tree pair `p→q` with vector `(dr, dc)`, `dc > 0, dr ≥ 0`, is the canonical edge of at most one square; rotate 90° to find the other two corners. Counts each rotated square exactly once. O(trees²) |
| [4](day4/solution.zig) | Perilous Pier | **Minimum period with wildcards**: the shortest instruction is the smallest `p` such that every residue class `i mod p` holds at most one known color (`?` matches anything). Try `p = 1, 2, …`. O(n²) worst case per barcode | Same check on all lines joined into one 20,000-character barcode. |
| [5](day5/solution.zig) | Rhythmic Factory | **Breadth-first search, depth-limited**: expand every button from each screen value for 3 levels, dedupe with a hash set, sum the set. | **BFS to closure with a cap**: same search with no depth limit; presses that would exceed 9999 are no-ops, so the state space is ≤ 10,000 values. |
| [6](day6/solution.zig) | Obscured Airfield | **Graph BFS from the corners**: in an n×n grid graph the 4 corners are the only degree-2 nodes, and the middle is the unique node at distance n−1 from all four. 4 BFS passes, O(V + E). | **Grid reconstruction + symmetry search**: BFS from two adjacent corners gives every node's (row, col) via `dA = r + c`, `dB = r + (n−1−c)`; then try the 8 rotations/reflections and keep the one whose translation fits all three anchor lights. |
| [7](day7/solution.zig) | Lava Flows | **Memoized DFS over a dependency graph**: resolve SHOVEL recursively from its definitions (absolute / offset / midpoint); names have duplicate definitions and dangling references, so dead ends are skipped and agreeing definitions are checked. | **Linear system + Gaussian elimination**: X is only an operand, never defined, and not reachable by local back-substitution. Treat every rule as a linear equation (per axis), reduce to RREF with partial pivoting, and read X off its pivot row once no free variables remain. |
| [8](day8/solution.zig) | Word Pass | **Index back-tracing instead of simulation**: after step N the length is `len(seed) + N(N+1)/2`, so binary-search the step that wrote position p; that letter copies position `(N−1) + (N−1−k)`. Jump back until p is inside the seed. O(log p) per jump, no string built. | Same lookup with the start shifted by 10¹⁴. The first jump from step N lands below 2N, so it's still instant. |
| [9](day9/solution.zig) | Peaceful Parlor | **Constraint propagation (arc consistency)**: each tile holds a 6-bit set of possible shapes; drop any shape whose side can't be matched by the neighbour (edge, `#`, or no agreeing candidate), repeat to a fixpoint, score tiles left with one shape. | **Backtracking search + propagation**: branch on the tile with the fewest candidates, re-propagate from its neighbours via a worklist, and prune any state whose known traces close a loop shorter than the whole board. Searches on past the first solution to prove the loop is unique. |
| [10](day10/solution.zig) | Icy Expanse | **BFS + assignment DP**: BFS from each robot gives distances to every shelter; a bitmask DP over used shelters finds the cheapest robot → shelter assignment (robots can take turns, so they never block). Multiply region minimums. | **A\* over joint robot states**: every instruction moves all robots, so search the product state (packed into a `u128`). Heuristic = max over robot pairs of the *exact* pairwise answer, precomputed by reverse BFS from "both in shelter". Admissible, and it cuts regions that blew past 3M plain-BFS states down to a few hundred expansions. |
