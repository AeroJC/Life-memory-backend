-- Bring the tracked baseline up to the current schema without discarding data.
-- Older installations may already have some of these objects from prisma db push.
-- Reuse matching objects, but fail atomically on incompatible definitions.
BEGIN;

ALTER TABLE "User"
    ADD COLUMN IF NOT EXISTS "vaultResetCode" TEXT,
    ADD COLUMN IF NOT EXISTS "vaultResetCodeExpiry" TIMESTAMP(3);

ALTER TABLE "SubStory"
    ADD COLUMN IF NOT EXISTS "audioUrl" TEXT,
    ADD COLUMN IF NOT EXISTS "videoUrl" TEXT;

CREATE TABLE IF NOT EXISTS "Notification" (
    "id" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "message" TEXT NOT NULL,
    "spaceId" TEXT NOT NULL,
    "actorId" TEXT NOT NULL,
    "targetId" TEXT,
    "read" BOOLEAN NOT NULL DEFAULT false,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "userId" TEXT NOT NULL,
    CONSTRAINT "Notification_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "Feedback" (
    "id" TEXT NOT NULL,
    "type" TEXT NOT NULL,
    "message" TEXT NOT NULL,
    "userId" TEXT NOT NULL,
    "userName" TEXT NOT NULL,
    "userEmail" TEXT NOT NULL,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT "Feedback_pkey" PRIMARY KEY ("id")
);

DO $migration$
DECLARE
    expected RECORD;
BEGIN
    FOR expected IN SELECT * FROM (VALUES
        ('"User"'::regclass, 'vaultResetCode', 'text', false, ''),
        ('"User"'::regclass, 'vaultResetCodeExpiry', 'timestamp(3) without time zone', false, ''),
        ('"SubStory"'::regclass, 'audioUrl', 'text', false, ''),
        ('"SubStory"'::regclass, 'videoUrl', 'text', false, ''),
        ('"Notification"'::regclass, 'id', 'text', true, ''),
        ('"Notification"'::regclass, 'type', 'text', true, ''),
        ('"Notification"'::regclass, 'message', 'text', true, ''),
        ('"Notification"'::regclass, 'spaceId', 'text', true, ''),
        ('"Notification"'::regclass, 'actorId', 'text', true, ''),
        ('"Notification"'::regclass, 'targetId', 'text', false, ''),
        ('"Notification"'::regclass, 'read', 'boolean', true, 'false'),
        ('"Notification"'::regclass, 'createdAt', 'timestamp(3) without time zone', true, 'CURRENT_TIMESTAMP'),
        ('"Notification"'::regclass, 'userId', 'text', true, ''),
        ('"Feedback"'::regclass, 'id', 'text', true, ''),
        ('"Feedback"'::regclass, 'type', 'text', true, ''),
        ('"Feedback"'::regclass, 'message', 'text', true, ''),
        ('"Feedback"'::regclass, 'userId', 'text', true, ''),
        ('"Feedback"'::regclass, 'userName', 'text', true, ''),
        ('"Feedback"'::regclass, 'userEmail', 'text', true, ''),
        ('"Feedback"'::regclass, 'createdAt', 'timestamp(3) without time zone', true, 'CURRENT_TIMESTAMP')
    ) AS column_spec(table_id, column_name, data_type, required, default_sql)
    LOOP
        IF NOT EXISTS (
            SELECT 1 FROM pg_attribute a
            LEFT JOIN pg_attrdef d ON d.adrelid = a.attrelid AND d.adnum = a.attnum
            WHERE a.attrelid = expected.table_id AND a.attname = expected.column_name
              AND NOT a.attisdropped AND a.attgenerated = '' AND a.attidentity = ''
              AND format_type(a.atttypid, a.atttypmod) = expected.data_type
              AND a.attnotnull = expected.required
              AND (
                  COALESCE(pg_get_expr(d.adbin, d.adrelid), '') = expected.default_sql
                  OR (expected.default_sql = 'CURRENT_TIMESTAMP'
                      AND pg_get_expr(d.adbin, d.adrelid) = 'now()')
              )
        ) THEN
            RAISE EXCEPTION 'Migration requires compatible column %.%', expected.table_id, expected.column_name;
        END IF;
    END LOOP;

    FOR expected IN SELECT * FROM (VALUES
        ('"Notification"'::regclass, 'Notification_pkey'),
        ('"Feedback"'::regclass, 'Feedback_pkey')
    ) AS pk_spec(table_id, constraint_name)
    LOOP
        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint c
            JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attname = 'id' AND NOT a.attisdropped
            WHERE c.conrelid = expected.table_id AND c.conname = expected.constraint_name
              AND c.contype = 'p' AND c.conkey = ARRAY[a.attnum] AND NOT c.condeferrable
        ) THEN
            RAISE EXCEPTION 'Migration requires compatible primary key %', expected.constraint_name;
        END IF;
    END LOOP;

    FOR expected IN SELECT * FROM (VALUES
        ('Notification_spaceId_fkey', 'spaceId', '"Space"'::regclass, 'c', 'CASCADE'),
        ('Notification_actorId_fkey', 'actorId', '"User"'::regclass, 'r', 'RESTRICT'),
        ('Notification_userId_fkey', 'userId', '"User"'::regclass, 'r', 'RESTRICT')
    ) AS fk_spec(constraint_name, column_name, target_table, delete_code, delete_action)
    LOOP
        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint c
            WHERE c.conrelid = '"Notification"'::regclass AND c.conname = expected.constraint_name
        ) THEN
            EXECUTE format(
                'ALTER TABLE "Notification" ADD CONSTRAINT %I FOREIGN KEY (%I) REFERENCES %s ("id") ON DELETE %s ON UPDATE CASCADE',
                expected.constraint_name, expected.column_name, expected.target_table, expected.delete_action
            );
        END IF;
        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint c
            JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attname = expected.column_name
            JOIN pg_attribute b ON b.attrelid = c.confrelid AND b.attname = 'id'
            WHERE c.conrelid = '"Notification"'::regclass AND c.conname = expected.constraint_name
              AND c.contype = 'f' AND c.confrelid = expected.target_table
              AND c.conkey = ARRAY[a.attnum] AND c.confkey = ARRAY[b.attnum]
              AND c.confupdtype = 'c' AND c.confdeltype::text = expected.delete_code
              AND c.confmatchtype = 's' AND c.convalidated AND NOT c.condeferrable
        ) THEN
            RAISE EXCEPTION 'Migration requires compatible foreign key %', expected.constraint_name;
        END IF;
    END LOOP;
END
$migration$;

CREATE INDEX IF NOT EXISTS "Notification_userId_read_idx" ON "Notification"("userId", "read");
CREATE INDEX IF NOT EXISTS "Notification_userId_spaceId_idx" ON "Notification"("userId", "spaceId");
CREATE INDEX IF NOT EXISTS "Notification_spaceId_idx" ON "Notification"("spaceId");
CREATE INDEX IF NOT EXISTS "Feedback_userId_idx" ON "Feedback"("userId");
CREATE INDEX IF NOT EXISTS "Feedback_type_idx" ON "Feedback"("type");

DO $migration$
DECLARE
    expected RECORD;
BEGIN
    FOR expected IN SELECT * FROM (VALUES
        ('"Notification"'::regclass, 'Notification_userId_read_idx', ARRAY['userId','read']),
        ('"Notification"'::regclass, 'Notification_userId_spaceId_idx', ARRAY['userId','spaceId']),
        ('"Notification"'::regclass, 'Notification_spaceId_idx', ARRAY['spaceId']),
        ('"Feedback"'::regclass, 'Feedback_userId_idx', ARRAY['userId']),
        ('"Feedback"'::regclass, 'Feedback_type_idx', ARRAY['type'])
    ) AS index_spec(table_id, index_name, columns)
    LOOP
        IF NOT EXISTS (
            SELECT 1 FROM pg_index i
            JOIN pg_class c ON c.oid = i.indexrelid
            JOIN pg_am am ON am.oid = c.relam
            WHERE i.indrelid = expected.table_id AND c.relname = expected.index_name
              AND am.amname = 'btree' AND NOT i.indisunique AND i.indisvalid AND i.indisready
              AND i.indpred IS NULL AND i.indexprs IS NULL
              AND i.indnatts = cardinality(expected.columns)
              AND i.indnkeyatts = i.indnatts
              AND NOT EXISTS (
                  SELECT 1 FROM unnest(expected.columns) WITH ORDINALITY AS k(column_name, position)
                  WHERE pg_get_indexdef(i.indexrelid, k.position::integer, false) <> quote_ident(k.column_name)
              )
        ) THEN
            RAISE EXCEPTION 'Migration requires compatible index %', expected.index_name;
        END IF;
    END LOOP;
END
$migration$;

COMMIT;
