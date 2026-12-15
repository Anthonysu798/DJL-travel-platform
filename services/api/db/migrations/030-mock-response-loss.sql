CREATE TABLE mock_response_loss(owner_id text PRIMARY KEY REFERENCES sec_people(alias),expires_at timestamptz NOT NULL);
