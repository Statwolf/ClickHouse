-- An alias that resolves into a list of columns (`untuple`, or a matcher chosen by a constant `if`/`multiIf`)
-- and contains a subquery is referenced several times.

SET enable_identifier_resolve_cache = 1;

SELECT if(1, * APPLY (x -> (SELECT isNull(x))), number) AS r FROM zeros(3) WHERE r = 0 AND r != 3;
SELECT multiIf(1, * APPLY (x -> (SELECT isNull(x))), number) AS r FROM zeros(3) WHERE r = 0 AND r != 3;
SELECT untuple(tuple(number IN (SELECT 1), number)) AS t, t, t FROM numbers(3) ORDER BY number;

-- The same list without a subquery.
SELECT if(1, * APPLY (x -> isNull(x)), number) AS r FROM zeros(3) WHERE r = 0 AND r != 3;

-- Backport to 25.4: the cache is off by default here, so run the untuple case and the control with the cache off too.
SET enable_identifier_resolve_cache = 0;
SELECT untuple(tuple(number IN (SELECT 1), number)) AS t, t, t FROM numbers(3) ORDER BY number;
SELECT if(1, * APPLY (x -> isNull(x)), number) AS r FROM zeros(3) WHERE r = 0 AND r != 3;
