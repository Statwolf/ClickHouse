-- Tags: no-random-settings, no-random-merge-tree-settings
-- Statwolf 25.4, fuzz finding F6: with the identifier resolve cache on and group_by_use_nulls, IfConstantConditionPass folded
-- the GROUP BY key `if(1, s, lc)` but not its Nullable copy (another type), which then still needed `lc` after aggregation:
-- NOT_FOUND_COLUMN_IN_BLOCK. Fixed with the cache on by the rest of #122512 (the Nullable copy is folded like the key).
-- With the cache off this build keeps stock 25.4.5.24 exactly, including the stock error of the second query.

DROP TABLE IF EXISTS t2;
CREATE TABLE t2 (id UInt32, a Int32, k Nullable(UInt8), s String, lc LowCardinality(String), arr Array(Int32)) ENGINE = MergeTree ORDER BY id SETTINGS index_granularity = 8;
INSERT INTO t2 VALUES (34, 4, 3, 'c', 'q', [2,2]), (38, 16, 2, 'ab', 'pq', [-3,2]), (1, 6, 5, 'bab', 'r', [-1]), (35, 16, NULL, 'x%y', 'q', []), (38, 6, 5, 'a', 'pq', [7,4,9]), (21, 9, NULL, 'bab', 'r', []), (21, 15, 2, 'b', 'r', [-1]), (58, -3, NULL, 'a', 'p', [1,3]), (12, -5, NULL, 'x%y', 'q', []), (41, -1, 4, 'x%y', 'pq', [6,9,7]), (23, 0, 1, 'ba', 'pq', [0]), (43, 5, 3, 'a', 'r', [1,0,10]), (49, 17, 3, 'A', 'q', []), (55, 1, 5, 'ba', 'p', [4,2,0]), (2, 9, 2, 'c', 'pq', []), (47, 7, NULL, 'b', 'pq', [5,-2,8]), (12, -2, 4, 'abc', 'p', [6,10,-1]), (20, 3, 1, 'a', 'p', []), (25, 2, 2, 'A', 'p', [0]), (15, 16, NULL, 'bab', 'q', [3,3]), (36, -1, NULL, 'ab', 'p', [-3,-3]), (32, 5, 4, 'b', 'pq', [7,9]), (53, 7, 0, 'c', 'q', []), (38, 8, 0, '', 'p', [-3,2]), (50, 16, NULL, 'x%y', 'pq', [7,5]), (55, 18, NULL, 'bab', 'p', [10,9,1]), (14, 9, NULL, 'A', 'q', []), (51, 13, NULL, 'x%y', 'p', [3,0]), (25, 13, 1, '', 'q', [-1,0,-1]), (23, 13, NULL, 'a', 'q', [6,0,-3]);

SET enable_analyzer = 1;
SET max_threads = 1;
SET group_by_use_nulls = 1;

-- The cache is off by default in this build: stock 25.4.5.24 results.
SET enable_identifier_resolve_cache = 0;
WITH toYear(toDate('2020-01-01')) AS w1 SELECT g5 AS x7, sum(((cityHash64(upper(lc)) % 5) AS z9) + 1) AS y10, (id < k AND k < w1 AND w1 < 9) AS g5, max(toYear(toDate('2020-08-10'))) - min(toYear(toDate('2020-08-10'))) AS z8, dense_rank() OVER (PARTITION BY min(lc) ORDER BY sumIf(w1, 1)) AS y6, if(1, z2, (lc AS y3)) AS g4 FROM t2 PREWHERE isNotNull((if(1, s, lc) AS z2)) GROUP BY GROUPING SETS ((6)) FORMAT TSVWithNamesAndTypes;
SELECT count() FROM (SELECT if(1, s, lc) AS g4 FROM t2 GROUP BY GROUPING SETS ((g4))) FORMAT TSVWithNamesAndTypes; -- { serverError NOT_FOUND_COLUMN_IN_BLOCK }
SELECT count() FROM (SELECT if(1, if(1, s, lc), lc) AS g4 FROM t2 GROUP BY GROUPING SETS ((g4))) FORMAT TSVWithNamesAndTypes;

-- The cache on: upstream results (see the header).
SET enable_identifier_resolve_cache = 1;
WITH toYear(toDate('2020-01-01')) AS w1 SELECT g5 AS x7, sum(((cityHash64(upper(lc)) % 5) AS z9) + 1) AS y10, (id < k AND k < w1 AND w1 < 9) AS g5, max(toYear(toDate('2020-08-10'))) - min(toYear(toDate('2020-08-10'))) AS z8, dense_rank() OVER (PARTITION BY min(lc) ORDER BY sumIf(w1, 1)) AS y6, if(1, z2, (lc AS y3)) AS g4 FROM t2 PREWHERE isNotNull((if(1, s, lc) AS z2)) GROUP BY GROUPING SETS ((6)) FORMAT TSVWithNamesAndTypes;
SELECT count() FROM (SELECT if(1, s, lc) AS g4 FROM t2 GROUP BY GROUPING SETS ((g4))) FORMAT TSVWithNamesAndTypes;
SELECT count() FROM (SELECT if(1, if(1, s, lc), lc) AS g4 FROM t2 GROUP BY GROUPING SETS ((g4))) FORMAT TSVWithNamesAndTypes;

DROP TABLE t2;
