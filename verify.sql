CREATE EXTENSION IF NOT EXISTS pgx_ulid;
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE EXTENSION IF NOT EXISTS vector;

SELECT gen_ulid() AS generated_ulid;

CREATE TEMP TABLE verify_vectors (
    id integer PRIMARY KEY,
    embedding vector(3) NOT NULL
);

INSERT INTO verify_vectors (id, embedding)
VALUES
    (1, '[1,2,3]'),
    (2, '[4,5,6]');

SELECT id
FROM verify_vectors
ORDER BY embedding <-> '[3,1,2]'
LIMIT 1;

SELECT extname
FROM pg_extension
WHERE extname IN ('ulid', 'pgx_ulid', 'btree_gist', 'vector')
ORDER BY extname;
