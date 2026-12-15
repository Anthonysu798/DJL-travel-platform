"""Print only synthetic booking state and counts. The transaction is read-only."""
import argparse, os, subprocess, sys, uuid
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
spec=spec_from_file_location('stack',Path(__file__).with_name('stack.py'));stack=module_from_spec(spec);spec.loader.exec_module(stack)
parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('trip',type=uuid.UUID);args=parser.parse_args()
key=str(args.trip)
sql="""BEGIN READ ONLY;
SELECT json_build_object(
 'status',b.status,'supplier',b.supplier_state,'payment',b.payment_state,'risk',b.risk_state,
 'currency',b.currency,'totalMinor',b.total_minor,
 'orders',(SELECT count(*) FROM mock_supplier_orders WHERE booking_id=b.id),
 'captures',(SELECT count(*) FROM mock_payment_intents WHERE booking_id=b.id AND status='captured'),
 'refunds',(SELECT count(*) FROM mock_payment_refunds WHERE booking_id=b.id),
 'refundedMinor',(SELECT coalesce(sum(amount_minor),0) FROM mock_payment_refunds WHERE booking_id=b.id),
 'auditEvents',(SELECT count(*) FROM sec_audit WHERE object_id=b.id::text)
) FROM travel_bookings b WHERE b.id='%s'::uuid;
COMMIT;""" % key
env={**os.environ,'PGPASSWORD':(stack.state/'db-password').read_text().strip()}
subprocess.run(['psql','-X','-qAt','-v','ON_ERROR_STOP=1','-h','127.0.0.1','-p',str(stack.dbport),'-U','djl_local','-d','djl_mock'],input=sql,text=True,env=env,check=True)
