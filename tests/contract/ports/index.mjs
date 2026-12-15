// Entry point for `node --test tests/contract/ports`: runs every contract run in this folder.
// The *.contract.mjs files are libraries (describeTravelSupplier, describePaymentProvider).
import './mock-adapters.test.mjs';
import './stripe-adapter.test.mjs';
import './live-adapters.test.mjs';
import './duffel-fake.test.mjs';
