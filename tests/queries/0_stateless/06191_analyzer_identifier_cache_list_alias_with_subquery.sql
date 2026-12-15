-- An alias that resolves into a list of columns (`untuple`) and contains a subquery is referenced several times.
-- Backport to 25.4: upstream also tests a matcher chosen by a constant `if`/`multiIf` (`if(1, * APPLY (x -> (SELECT isNull(x))), number) AS r`);
-- 25.4 rejects its correlated subquery (UNSUPPORTED_METHOD) and cannot reference such an alias twice (no #140191), so only `untuple` is kept.

SET enable_identifier_resolve_cache = 1;
SELECT untuple(tuple(number IN (SELECT 1), number)) AS t, t, t FROM numbers(3) ORDER BY number;

-- The cache is off by default in this build: the same query with the cache off.
SET enable_identifier_resolve_cache = 0;
SELECT untuple(tuple(number IN (SELECT 1), number)) AS t, t, t FROM numbers(3) ORDER BY number;
