# statwolf/clickhouse:25.4.5.24-statwolf-20261217

Branch `statwolf/25.4.5.24-latest` of Statwolf/ClickHouse: **the most advanced Statwolf build of ClickHouse 25.4.5.24**.
New Statwolf patches for 25.4.5.24 go on this branch, so it stays the latest one. The image tag carries the date
of the build configuration (`build.conf`), so the newest tag is the newest build.

On top of v25.4.5.24-stable:

sequenceMatch family
- sequenceMatchEventsFirst/Last/All (#95318) + fix of sequenceMatchEvents returning a non-matching chain (#118497)
- fix of reading past the end of the parsed sequenceMatch pattern (#119871)
- memoized sequenceMatch backtracking ("fast matcher", O(actions * events * log events)); exceeding the
  iteration budget is treated as "no match" instead of failing the query with TOO_SLOW
- two-sided time conditions `(?t>=X&&t<=Y)`
- sequenceMatchEvents*WithCapture (per-step JSON captures). A NULL capture is a value; a row whose timestamp or a
  condition is NULL is skipped, as in sequenceMatchEvents. Known: with the -If combinator a row with a NULL capture is
  skipped too

Server fixes (backports)
- #127368: do not hold the dictionaries loader lock while destroying a dictionary (open upstream; adapted to 25.4:
  `setConfiguration` takes only `mutex` here and `unload()`/`unloadAll()` do not exist yet)
- #85064: fix double-free in `AzureIteratorAsync` (upstream backported it to 25.3/25.5/25.6/25.7, not 25.4)

Analyzer (backports)
- #106957: avoid ColumnNode hash calculation if not needed
- #88043: identifier resolve cache ("Optimize Analyzer with repeat aliases"). **Opt-in in this build:**
  `enable_identifier_resolve_cache` defaults to 0 (upstream: 1), because upstream needed a long tail of fixes for
  wrong results / NOT_FOUND_COLUMN_IN_BLOCK caused by the cache. Turn it on per query or in a profile
  (`SET enable_identifier_resolve_cache = 1`). With it off, the analyzer behaves as stock 25.4.5.24.
- cache follow-ups (upstream fixes that apply to 25.4): #108553, #123414, #122017, #124546, #123925, #122726, #134522,
  #141870 (open upstream), #122512 + #129954 (`IfConstantConditionPass`: bottom-up constant-`if` folding with the guard
  against merging ROLLUP/CUBE/GROUPING SETS keys, #117904), #110721 (analyzer part), #136520. Statwolf's own guard: a
  cached alias never carries the Nullable copy of a `group_by_use_nulls` key (instead of the larger #107050).
  All of these act only with the cache on; with it off the code paths are 25.4's.
- tested against stock 25.4.5.24 with differential fuzzing: 100,000 generated alias/GROUP BY queries, cache off and on,
  plus ~380k AST-fuzzed queries. The fixes for its findings are in this branch: one cache-off type regression (Bool vs
  UInt8) and the cache-on wrong results; tests 06192-06199 cover them.
- known differences with the cache ON: #116947 (cross-shadowing aliases `x AS y, y AS x`), #109044 (cyclic alias),
  #122530 (Distributed + `optimize_skip_unused_shards`), all open upstream; some OR/AND chains return Bool instead of
  UInt8 (as upstream before `8191c9724c66`); projection column names can use the alias name (as upstream).
  Three 25.4 bugs show up in more query shapes with the cache on, because constant-`if` folding now keeps the
  aggregate: `GROUP BY ROLLUP/CUBE` of a constant key can lose the subtotal row (fixed upstream by #97504), an outer
  WHERE on a subquery with HAVING can fail with NOT_FOUND_COLUMN_IN_BLOCK, and a dead `if` branch with an invalid
  `IN` can fail with TYPE_MISMATCH. Their fixes would change the cache-off path, so they are not taken.

Superseded branches (ancestors of this one, kept for history): `sequencematch-fast-matcher-25.4.5.24`,
`sequencematch-fast-matcher-capture-25.4.5.24`; `sequencematch-events-variants-25.4.5.24` is the older line
without the fast matcher.

## Build

The `25.4.5.24-statwolf-20261217` image delivered to wolfhouse was not built by `run_build.sh`: it carries the exact
binary that went through the tests (stateless suite, fuzzers, ASan twin, perf), compiled from this commit as
`Release` (-O3, no debug info, no ThinLTO; same x86-64 baseline as official builds: SSE4.2/PCLMUL/POPCNT, no AVX) and
packed with the `Dockerfile` below. `run_build.sh` builds the same source as RelWithDebInfo + ThinLTO.

The runtime image also carries what the production container used to get by hand: `python3` (3.10, the base
image's Ubuntu 22.04) with the pip packages pinned in `requirements-udf.txt` (the production `pip freeze` of
2026-12-17), for the executable UDFs in `user_scripts` and the venv there, and `nano`. No credentials or keys are
baked in: mount them.

    docker/statwolf/run_build.sh [cpus=64] [memory=128g]

Clones this branch from GitHub inside a toolchain image (clang/lld 20, Rust nightly-2025-07-07),
compiles and links it in a container capped at `memory` (the final ThinLTO link alone needs ~15 GB
plus ~0.5 GB per ThinLTO job), and builds `statwolf/clickhouse:<TAG from build.conf>` from
`clickhouse/clickhouse-server:25.4.5.24` with the stripped binary. About 1.5 hours with 64 cores.
Uses BuildKit (Docker >= 20.10).
