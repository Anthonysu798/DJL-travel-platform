import 'package:djl_contracts/djl_contracts.dart';

import '../../../core/travel_api.dart';

/// Saved traveler details, stored on the server only with consent.
abstract interface class AccountRepository {
  Future<Account> load();

  /// Saves [name] and [email] for future checkouts.
  Future<Account> save({required String name, required String email});

  /// Withdraws consent and erases the saved details.
  Future<Account> remove();
}

class ApiAccountRepository implements AccountRepository {
  const ApiAccountRepository(this._api);

  final TravelApi _api;

  @override
  Future<Account> load() => _api.client.account();

  @override
  Future<Account> save({required String name, required String email}) =>
      _api.client.saveAccount(
        Account(saved: true, name: name.trim(), email: email.trim()),
      );

  @override
  Future<Account> remove() =>
      _api.client.saveAccount(const Account(saved: false));
}
