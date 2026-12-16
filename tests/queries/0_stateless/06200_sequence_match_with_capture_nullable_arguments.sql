-- sequenceMatchEvents*WithCapture with Nullable arguments. As for the twin sequenceMatchEvents* (through the -Null
-- combinator), a row whose timestamp or a condition is NULL is skipped; a NULL capture is a value (capture = NULL).
-- Every query has the twin next to it: the event times must be the same.

DROP TABLE IF EXISTS seq_nullable;
CREATE TABLE seq_nullable (id UInt8, t Nullable(UInt32), c1 Nullable(UInt8), c2 Nullable(UInt8), v String) ENGINE = Memory;
-- id 1: no NULL value
-- id 2: NULL conditions at 2 and 3 (read as 0, (?1)(?2) would match 2, 3 there)
-- id 3: NULL timestamps on rows a and c (read as 0, (?1)(?2) would match 0, 0 there)
INSERT INTO seq_nullable VALUES
    (1, 1, 1, 0, 'a'), (1, 2, 1, 0, 'b'), (1, 3, 0, 1, 'c'), (1, 4, 0, 1, 'd'), (1, 5, 1, 0, 'e'), (1, 6, 0, 1, 'f'),
    (2, 1, 1, 0, 'a'), (2, 2, 1, NULL, 'b'), (2, 3, NULL, 1, 'c'), (2, 4, 0, 1, 'd'), (2, 5, 1, 0, 'e'), (2, 6, 0, 1, 'f'),
    (3, NULL, 1, 0, 'a'), (3, 2, 1, 0, 'b'), (3, NULL, 0, 1, 'c'), (3, 4, 0, 1, 'd'), (3, 5, 1, 0, 'e'), (3, 6, 0, 1, 'f');

SELECT 'Nullable conditions, no NULL value';
SELECT
    sequenceMatchEventsWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS longest,
    sequenceMatchEvents('(?1)(?2)')(assumeNotNull(t), c1, c2) AS longest_twin,
    sequenceMatchEventsFirstWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS first,
    sequenceMatchEventsFirst('(?1)(?2)')(assumeNotNull(t), c1, c2) AS first_twin,
    sequenceMatchEventsLastWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS last,
    sequenceMatchEventsLast('(?1)(?2)')(assumeNotNull(t), c1, c2) AS last_twin,
    sequenceMatchEventsAllWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS all,
    sequenceMatchEventsAll('(?1)(?2)')(assumeNotNull(t), c1, c2) AS all_twin
FROM seq_nullable WHERE id = 1 FORMAT Vertical;

SELECT 'Nullable conditions, NULL on some rows: the rows are skipped';
SELECT
    sequenceMatchEventsWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS longest,
    sequenceMatchEvents('(?1)(?2)')(assumeNotNull(t), c1, c2) AS longest_twin,
    sequenceMatchEventsFirstWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS first,
    sequenceMatchEventsFirst('(?1)(?2)')(assumeNotNull(t), c1, c2) AS first_twin,
    sequenceMatchEventsLastWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS last,
    sequenceMatchEventsLast('(?1)(?2)')(assumeNotNull(t), c1, c2) AS last_twin,
    sequenceMatchEventsAllWithCapture('(?1)(?2)')(assumeNotNull(t), c1, c2, map('v', v)::JSON, map('v', v)::JSON) AS all,
    sequenceMatchEventsAll('(?1)(?2)')(assumeNotNull(t), c1, c2) AS all_twin
FROM seq_nullable WHERE id = 2 FORMAT Vertical;

SELECT 'Nullable timestamp, NULL on some rows: the rows are skipped';
SELECT
    sequenceMatchEventsWithCapture('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, map('v', v)::JSON) AS longest,
    sequenceMatchEvents('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2)) AS longest_twin,
    sequenceMatchEventsFirstWithCapture('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, map('v', v)::JSON) AS first,
    sequenceMatchEventsFirst('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2)) AS first_twin,
    sequenceMatchEventsLastWithCapture('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, map('v', v)::JSON) AS last,
    sequenceMatchEventsLast('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2)) AS last_twin,
    sequenceMatchEventsAllWithCapture('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, map('v', v)::JSON) AS all,
    sequenceMatchEventsAll('(?1)(?2)')(t, assumeNotNull(c1), assumeNotNull(c2)) AS all_twin
FROM seq_nullable WHERE id = 3 FORMAT Vertical;

SELECT 'Nullable capture, NULL on rows b and e: the rows are kept, with capture = NULL';
SELECT
    sequenceMatchEventsWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), if(v IN ('b', 'e'), NULL, map('v', v)::JSON), map('v', v)::JSON) AS longest,
    sequenceMatchEvents('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS longest_twin,
    sequenceMatchEventsFirstWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), if(v IN ('b', 'e'), NULL, map('v', v)::JSON), map('v', v)::JSON) AS first,
    sequenceMatchEventsFirst('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS first_twin,
    sequenceMatchEventsLastWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), if(v IN ('b', 'e'), NULL, map('v', v)::JSON), map('v', v)::JSON) AS last,
    sequenceMatchEventsLast('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS last_twin,
    sequenceMatchEventsAllWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), if(v IN ('b', 'e'), NULL, map('v', v)::JSON), map('v', v)::JSON) AS all,
    sequenceMatchEventsAll('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS all_twin
FROM seq_nullable WHERE id = 1 FORMAT Vertical;

SELECT 'NULL literal capture';
SELECT
    sequenceMatchEventsWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, NULL) AS longest,
    sequenceMatchEvents('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS longest_twin,
    sequenceMatchEventsFirstWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, NULL) AS first,
    sequenceMatchEventsFirst('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS first_twin,
    sequenceMatchEventsLastWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, NULL) AS last,
    sequenceMatchEventsLast('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS last_twin,
    sequenceMatchEventsAllWithCapture('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2), map('v', v)::JSON, NULL) AS all,
    sequenceMatchEventsAll('(?1)(?2)')(assumeNotNull(t), assumeNotNull(c1), assumeNotNull(c2)) AS all_twin
FROM seq_nullable WHERE id = 1 FORMAT Vertical;

SELECT 'everything Nullable, GROUP BY';
SELECT id,
    sequenceMatchEventsWithCapture('(?1)(?2)')(t, c1, c2, if(v IN ('b', 'e'), NULL, map('v', v)::JSON), NULL) AS longest,
    sequenceMatchEvents('(?1)(?2)')(t, c1, c2) AS longest_twin,
    sequenceMatchEventsFirstWithCapture('(?1)(?2)')(t, c1, c2, if(v IN ('b', 'e'), NULL, map('v', v)::JSON), NULL) AS first,
    sequenceMatchEventsFirst('(?1)(?2)')(t, c1, c2) AS first_twin,
    sequenceMatchEventsLastWithCapture('(?1)(?2)')(t, c1, c2, if(v IN ('b', 'e'), NULL, map('v', v)::JSON), NULL) AS last,
    sequenceMatchEventsLast('(?1)(?2)')(t, c1, c2) AS last_twin,
    sequenceMatchEventsAllWithCapture('(?1)(?2)')(t, c1, c2, if(v IN ('b', 'e'), NULL, map('v', v)::JSON), NULL) AS all,
    sequenceMatchEventsAll('(?1)(?2)')(t, c1, c2) AS all_twin
FROM seq_nullable GROUP BY id ORDER BY id FORMAT Vertical;

SELECT 'result types: t is not Nullable';
SELECT toTypeName(sequenceMatchEventsWithCapture('(?1)(?2)')(t, c1, c2, NULL, NULL)) FROM seq_nullable;
SELECT toTypeName(sequenceMatchEventsAllWithCapture('(?1)(?2)')(toNullable(toDateTime(t, 'UTC')), c1, c2, map('v', v)::JSON, NULL)) FROM seq_nullable;

SELECT 'State / Merge';
SELECT id,
    sequenceMatchEventsAllWithCaptureMerge('(?1)(?2)')(s) AS all,
    sequenceMatchEventsAllMerge('(?1)(?2)')(s_twin) AS all_twin
FROM (
    SELECT id,
        sequenceMatchEventsAllWithCaptureState('(?1)(?2)')(t, c1, c2, if(v IN ('b', 'e'), NULL, map('v', v)::JSON), NULL) AS s,
        sequenceMatchEventsAllState('(?1)(?2)')(t, c1, c2) AS s_twin
    FROM seq_nullable GROUP BY id, v < 'd'
)
GROUP BY id ORDER BY id FORMAT Vertical;

SELECT 'State from two shards';
SELECT id,
    sequenceMatchEventsAllWithCapture('(?1)(?2)')(t, c1, c2, if(v IN ('b', 'e'), NULL, map('v', v)::JSON), NULL) AS all,
    sequenceMatchEventsAll('(?1)(?2)')(t, c1, c2) AS all_twin
FROM remote('127.0.0.{1,2}', currentDatabase(), seq_nullable) GROUP BY id ORDER BY id FORMAT Vertical;

SELECT 'If';
SELECT id,
    sequenceMatchEventsAllWithCaptureIf('(?1)(?2)')(t, c1, c2, map('v', v)::JSON, map('v', v)::JSON, v != 'f') AS all,
    sequenceMatchEventsAllIf('(?1)(?2)')(t, c1, c2, v != 'f') AS all_twin
FROM seq_nullable GROUP BY id ORDER BY id FORMAT Vertical;

DROP TABLE seq_nullable;
