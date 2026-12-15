ALTER TABLE travel_refunds ADD COLUMN approval_request_version integer CHECK(approval_request_version>0);
-- Earlier approvals recorded the reviewed version in a same-transaction audit row.
-- A pending legacy request without this evidence must fail closed at execution.
UPDATE travel_refunds f SET approval_request_version=(
 SELECT (a.details->>'version')::integer+1 FROM sec_audit a
 WHERE a.object_id=f.external_request_id AND a.action='approve_or_reject'
 AND a.outcome='allow' AND a.reason_code='approve' AND jsonb_typeof(a.details->'version')='number'
 ORDER BY a.id DESC LIMIT 1
) WHERE source='staff';
