-- Stable identities survive editorial changes, unpublishing and rollback.
CREATE TABLE destinations (
 id text PRIMARY KEY CHECK(id ~ '^[a-z0-9-]{1,100}$'),
 active boolean NOT NULL DEFAULT false
);
CREATE TABLE discovery_releases (
 revision text PRIMARY KEY, manifest jsonb NOT NULL, published_at timestamptz NOT NULL DEFAULT now(),
 current_release boolean NOT NULL DEFAULT false
);
CREATE UNIQUE INDEX discovery_single_release ON discovery_releases(current_release) WHERE current_release;
CREATE TABLE media_assets (
 digest text PRIMARY KEY, source text NOT NULL, credit text NOT NULL, license text NOT NULL,
 variants jsonb NOT NULL, focal_point jsonb NOT NULL
);
CREATE TABLE destination_media (
 revision text REFERENCES discovery_releases, destination_id text REFERENCES destinations,
 digest text REFERENCES media_assets, PRIMARY KEY(revision,destination_id)
);
CREATE TABLE destination_translations (
 revision text REFERENCES discovery_releases, destination_id text REFERENCES destinations,
 locale text NOT NULL, name text NOT NULL, alt text NOT NULL,
 PRIMARY KEY(revision,destination_id,locale)
);
CREATE TABLE discovery_collections (
 revision text REFERENCES discovery_releases, id text NOT NULL, PRIMARY KEY(revision,id)
);
CREATE TABLE discovery_items (
 revision text NOT NULL, collection text NOT NULL, position int NOT NULL,
 destination_id text REFERENCES destinations, payload jsonb NOT NULL,
 FOREIGN KEY(revision,collection) REFERENCES discovery_collections,
 PRIMARY KEY(revision,collection,position)
);
CREATE TABLE destination_metrics (
 destination_id text NOT NULL REFERENCES destinations, day date NOT NULL,
 searches bigint NOT NULL DEFAULT 0, PRIMARY KEY(day,destination_id)
);
CREATE TABLE discovery_rank (
 destination_id text PRIMARY KEY REFERENCES destinations, score double precision NOT NULL, refreshed_at timestamptz NOT NULL
);
