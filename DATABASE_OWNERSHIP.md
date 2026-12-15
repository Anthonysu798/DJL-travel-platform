# Data ownership

Use a separate Travel database and migration ledger in a host deployment. The SQL uses unqualified names. Sharing a PostgreSQL server is possible with a separate database, role, connection budget, backups and encryption configuration. Pointing the migrator at a host's existing public schema could collide with tables such as destinations.

| Owner | Authoritative data |
| --- | --- |
| Travel commerce | Quotes, bookings, rentals, supplier references, collected money, refund decisions and audit records |
| Discovery | Release manifests, stable destination IDs, translations, photo credits, collection membership, daily counts and ranks |
| Traveler platform | Guest digests, saved items, encrypted history, consent, watched searches, inbox state and delivery attempts |
| Future Shop platform | Customer identity and host navigation. The bridge stores the one-to-one link. Shop keeps its own basket, orders and payments |

Apply the full ordered migration set. Discovery starts in 038, traveler records in 039 and the bridge in 041. The database records booking, refund and rental updates in the same transaction as the source state. A guest favorite is itself the source of a saved notification. Removing a favorite removes its saved event.

Guest tokens expire after 90 idle days. The API stores a digest. Search sync is off until consent, retains at most five encrypted entries for up to 90 days and removes them on withdrawal. Fare watches are separate and limited to 20. A successful observation schedules another check in six hours. A change of at least 5% in the same currency may trigger one notice per watch per 24 hours. No comparison is made across currencies.

Production ranking uses a rolling 30-day window of decayed aggregate searches and saves plus editorial ordering. Synthetic and sandbox traffic do not train the scheduled ranking. Keep their databases separate. Monitor pending delivery age and design host retention and deletion policies before enabling external consumption.
