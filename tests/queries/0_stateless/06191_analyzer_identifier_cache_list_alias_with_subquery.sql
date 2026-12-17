-- An alias that resolves into a list of columns (`untuple`) and contains a subquery is referenced several times.
-- Port to 26.11: upstream also tests a matcher chosen by a constant `if`/`multiIf` and referenced in WHERE
-- (`if(1, * APPLY (x -> (SELECT isNull(x))), number) AS r ... WHERE r = 0`). 26.11 has no #140191 and reports
-- UNKNOWN_IDENTIFIER for that shape with or without a subquery and with or without this fix, so only `untuple` is kept.

SET enable_identifier_resolve_cache = 1;
SELECT untuple(tuple(number IN (SELECT 1), number)) AS t, t, t FROM numbers(3) ORDER BY number;

-- The same query with the cache off.
SET enable_identifier_resolve_cache = 0;
SELECT untuple(tuple(number IN (SELECT 1), number)) AS t, t, t FROM numbers(3) ORDER BY number;
