# statwolf/clickhouse:25.4.5.24-statwolf-20261215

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
- sequenceMatchEvents*WithCapture (per-step JSON captures)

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
- cache follow-ups (upstream fixes that apply to 25.4): #108553, #123414, #122017, #124546, #122512 (partial: bottom-up
  constant-`if` folding, only with the cache on), #123925, #122726, #134522, #141870 (open upstream).
- known open upstream with the cache ON (no fix exists): #116947 (cross-shadowing aliases `x AS y, y AS x`),
  #109044 (cyclic alias), #122530 (Distributed + `optimize_skip_unused_shards`), #117904 (constant `if` folding can
  merge ROLLUP/CUBE keys).

Superseded branches (ancestors of this one, kept for history): `sequencematch-fast-matcher-25.4.5.24`,
`sequencematch-fast-matcher-capture-25.4.5.24`; `sequencematch-events-variants-25.4.5.24` is the older line
without the fast matcher.

## Build

    docker/statwolf/run_build.sh [cpus=64] [memory=128g]

Clones this branch from GitHub inside a toolchain image (clang/lld 20, Rust nightly-2025-07-07),
compiles and links it in a container capped at `memory` (the final ThinLTO link alone needs ~15 GB
plus ~0.5 GB per ThinLTO job), and builds `statwolf/clickhouse:<TAG from build.conf>` from
`clickhouse/clickhouse-server:25.4.5.24` with the stripped binary. About 1.5 hours with 64 cores.
Uses BuildKit (Docker >= 20.10).
