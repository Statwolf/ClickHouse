-- Statwolf 25.4 (fuzz finding F1): `LogicalExpressionOptimizerPass` must not turn an `or`/`and` of UInt8 into Bool.
-- `w2 = 1` is rewritten to `w2`, which is Bool (`false` is a Bool argument). The 25.4 pass rewrote the enclosing `or`/`and`
-- before that, so its type stayed UInt8. Rewriting after the arguments (#123925) re-resolved it with the Bool argument.
-- The output format shows the result type, and a Bool prints `false`/`true` where UInt8 prints `0`/`1`.

-- The cache is off by default in this build: every type and value is 25.4's.
SET enable_identifier_resolve_cache = 0;
WITH (number OR false) AS w2 SELECT w2 = 6 OR w2 = -1 OR w2 = 5 OR w2 = 1 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
WITH (number OR false) AS w2 SELECT w2 = 6 OR w2 = 5 OR w2 = 2 OR w2 = 1 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
WITH (number OR false) AS w2 SELECT w2 = 1 AND number > 0 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
WITH (number OR false) AS w2 SELECT w2 = 1 AND number != 5 AND number != 6 AND number != 7 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
SELECT ((number OR false) = 1) = 1 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;

-- With the cache on, the pass rewrites after the arguments, as upstream (26.11) does, and the types are upstream's.
-- The compare chain runs before the arguments, as upstream's first visitor does, so the third query stays UInt8.
-- Upstream gives UInt8 for the first query only because its OR -> IN rewrite skips a constant that does not convert
-- losslessly (-1 to Bool, upstream 8191c9724c66, not in 25.4). Without the -1 (second query) upstream gives Bool too.
SET enable_identifier_resolve_cache = 1;
WITH (number OR false) AS w2 SELECT w2 = 6 OR w2 = -1 OR w2 = 5 OR w2 = 1 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
WITH (number OR false) AS w2 SELECT w2 = 6 OR w2 = 5 OR w2 = 2 OR w2 = 1 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
WITH (number OR false) AS w2 SELECT w2 = 1 AND number > 0 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
WITH (number OR false) AS w2 SELECT w2 = 1 AND number != 5 AND number != 6 AND number != 7 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
SELECT ((number OR false) = 1) = 1 AS r FROM numbers(2) FORMAT TSVWithNamesAndTypes;
