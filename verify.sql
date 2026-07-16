CREATE EXTENSION IF NOT EXISTS pgx_ulid;
CREATE EXTENSION IF NOT EXISTS btree_gist;

SELECT gen_ulid() AS generated_ulid;

SELECT extname
FROM pg_extension
WHERE extname IN ('ulid', 'pgx_ulid', 'btree_gist')
ORDER BY extname;
