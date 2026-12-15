import {setTimeout as pause} from 'node:timers/promises';

// This fixture is armed only by a local DB operator. It changes transport delivery,
// never the domain outcome, and consumes one designated synthetic purchase.
export async function loseArmedResponse(database,ownerId,bookingId,now) {
  const armed=await database.query(`DELETE FROM mock_response_loss f USING travel_bookings b
    WHERE f.owner_id=$1 AND f.expires_at>$3 AND b.id=$2 AND b.owner_id=f.owner_id
      AND b.scenario='accept_then_timeout' AND b.risk_state='allow' RETURNING f.owner_id`,[ownerId,bookingId,now]);
  if(!armed.rowCount)return false;
  const deadline=Date.now()+5000;
  do {
    const order=await database.query("SELECT 1 FROM mock_supplier_orders WHERE booking_id=$1 AND status='accepted'",[bookingId]);
    if(order.rowCount)return true;
    await pause(40);
  } while(Date.now()<deadline);
  return false;
}
