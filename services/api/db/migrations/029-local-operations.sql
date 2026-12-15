CREATE TABLE mock_operation_markers (
  kind text PRIMARY KEY CHECK (kind IN ('audit_heartbeat', 'backup_completed', 'restore_ready')),
  observed_at timestamptz NOT NULL
);
