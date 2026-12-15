// Trusted server adapters only. The verifier must authenticate both subjects
// and check consent. No public route accepts a pair of IDs for linking.
export async function linkVerifiedCustomer(database, verify, proof) {
  const link = await verify(proof);
  if (link?.consent !== true || !link.customerId || !link.travelerAlias) {
    throw new Error('Verified identities and consent required');
  }
  const result = await database.query(`
    INSERT INTO platform_customer_links(customer_id,owner_id)
      SELECT $1,alias FROM sec_people WHERE alias=$2 AND active AND audience='traveler'
    ON CONFLICT (customer_id) DO UPDATE SET owner_id=excluded.owner_id
      WHERE platform_customer_links.owner_id=excluded.owner_id
    RETURNING customer_id`, [link.customerId,link.travelerAlias]);
  if (!result.rowCount) throw new Error('Unavailable traveler link');
}

// Claim atomically, then deliver outside the transaction. A host must
// deduplicate eventId if a delivery succeeds but the acknowledgement is lost.
export async function deliverNext(database, deliver) {
  const {rows:[item]} = await database.query(`
    WITH pending AS (
      SELECT o.event_id,l.customer_id,n.kind FROM platform_notification_outbox o
      JOIN traveler_notifications n ON n.id=o.event_id
      JOIN platform_customer_links l ON l.owner_id=n.owner_id
      JOIN sec_people p ON p.alias=l.owner_id AND p.active AND p.audience='traveler'
      WHERE o.delivered_at IS NULL AND o.next_attempt<=now() AND n.removed_at IS NULL
        AND n.created_at>=l.linked_at
      ORDER BY o.next_attempt,o.event_id LIMIT 1 FOR UPDATE OF o SKIP LOCKED
    )
    UPDATE platform_notification_outbox o SET attempts=attempts+1,
      next_attempt=now()+interval '1 minute'*power(2,least(attempts,8))
    FROM pending p WHERE o.event_id=p.event_id
    RETURNING o.event_id,p.customer_id,p.kind`);
  if (!item) return false;
  await deliver({version:1,domain:'travel',eventId:item.event_id,customerId:item.customer_id,kind:item.kind});
  await database.query('UPDATE platform_notification_outbox SET delivered_at=now() WHERE event_id=$1',[item.event_id]);
  return true;
}
