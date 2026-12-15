-- Tags: no-random-settings, no-random-merge-tree-settings
-- Statwolf 25.4, fuzz finding F3: with the identifier resolve cache on, OptimizeGroupByFunctionKeysPass dropped the key `g3`
-- (a function of the key `z1`) under WITH TOTALS, so the totals row recomputed it from the default of `z1` (g3 = 1, not 0).
-- Fixed with the cache on by the backport of #110721. With the cache off this build keeps stock 25.4.5.24 exactly,
-- including the stock bug of the second query (totals `0 0` with the cache off, `0 ''` with it on).

DROP TABLE IF EXISTS t2;
DROP TABLE IF EXISTS t3;
CREATE TABLE t2 (id UInt32, a Int32, k Nullable(UInt8), s String, lc LowCardinality(String), arr Array(Int32)) ENGINE = MergeTree ORDER BY id SETTINGS index_granularity = 8;
INSERT INTO t2 VALUES (34, 4, 3, 'c', 'q', [2,2]), (38, 16, 2, 'ab', 'pq', [-3,2]), (1, 6, 5, 'bab', 'r', [-1]), (35, 16, NULL, 'x%y', 'q', []), (38, 6, 5, 'a', 'pq', [7,4,9]), (21, 9, NULL, 'bab', 'r', []), (21, 15, 2, 'b', 'r', [-1]), (58, -3, NULL, 'a', 'p', [1,3]), (12, -5, NULL, 'x%y', 'q', []), (41, -1, 4, 'x%y', 'pq', [6,9,7]), (23, 0, 1, 'ba', 'pq', [0]), (43, 5, 3, 'a', 'r', [1,0,10]), (49, 17, 3, 'A', 'q', []), (55, 1, 5, 'ba', 'p', [4,2,0]), (2, 9, 2, 'c', 'pq', []), (47, 7, NULL, 'b', 'pq', [5,-2,8]), (12, -2, 4, 'abc', 'p', [6,10,-1]), (20, 3, 1, 'a', 'p', []), (25, 2, 2, 'A', 'p', [0]), (15, 16, NULL, 'bab', 'q', [3,3]), (36, -1, NULL, 'ab', 'p', [-3,-3]), (32, 5, 4, 'b', 'pq', [7,9]), (53, 7, 0, 'c', 'q', []), (38, 8, 0, '', 'p', [-3,2]), (50, 16, NULL, 'x%y', 'pq', [7,5]), (55, 18, NULL, 'bab', 'p', [10,9,1]), (14, 9, NULL, 'A', 'q', []), (51, 13, NULL, 'x%y', 'p', [3,0]), (25, 13, 1, '', 'q', [-1,0,-1]), (23, 13, NULL, 'a', 'q', [6,0,-3]);
CREATE TABLE t3 (k UInt8, v String, n Nullable(Int64)) ENGINE = MergeTree ORDER BY k SETTINGS index_granularity = 8;
INSERT INTO t3 VALUES (0, 'A', -7), (1, 'a', NULL), (2, '', 6), (3, 'bab', NULL), (4, 'ba', NULL), (5, 'ab', -10), (6, 'a', 1), (0, 'bab', 2), (1, 'b', NULL), (2, 'bab', 2);

SET enable_analyzer = 1;
SET max_threads = 1;

-- The cache is off by default in this build: stock 25.4.5.24 results.
SET enable_identifier_resolve_cache = 0;
SELECT z1, (z1 != 1) AS g3, g3 FROM t3 WHERE (1 GLOBAL IN (SELECT 1 FROM t2)) AS z1 GROUP BY g3, 1 WITH TOTALS FORMAT TSVWithNamesAndTypes;
SELECT number, toString(number) AS s FROM numbers(3) GROUP BY number, s WITH TOTALS ORDER BY number FORMAT TSVWithNamesAndTypes;

-- The cache on: upstream results (see the header).
SET enable_identifier_resolve_cache = 1;
SELECT z1, (z1 != 1) AS g3, g3 FROM t3 WHERE (1 GLOBAL IN (SELECT 1 FROM t2)) AS z1 GROUP BY g3, 1 WITH TOTALS FORMAT TSVWithNamesAndTypes;
SELECT number, toString(number) AS s FROM numbers(3) GROUP BY number, s WITH TOTALS ORDER BY number FORMAT TSVWithNamesAndTypes;

DROP TABLE t2;
DROP TABLE t3;
