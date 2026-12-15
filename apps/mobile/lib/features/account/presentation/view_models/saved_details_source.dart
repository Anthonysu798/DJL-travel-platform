/// The one source of the signed-in traveler's saved details (PM decision
/// 111): Account's "Traveler details" row and the saved traveler details
/// page read the same answer, so the two never disagree about what checkout
/// will prefill.
library;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/travel_failure.dart';
import '../../../../core/traveler_session.dart';
import '../../data/account_repository.dart';

/// Whose saved details an answer belongs to: the traveler and the session it
/// was read in, so a sign-out and a sign-in never show the last session's
/// answer.
typedef SavedDetailsOwner = ({
  TravelerSession session,
  String alias,
  int generation,
});

/// The saved details last read from the server for the signed-in traveler,
/// shared by every screen that shows them.
///
/// Each screen re-reads when it opens and when the app resumes ([load]): a
/// shared seeded traveler can change from another client, so a cached flag
/// is never trusted for long. Reads are single flight; an answer for a
/// traveler or session other than the one asked for last is dropped. A 404
/// or an empty answer (no name and no email) reads as not saved. A failed
/// read reports its failure and no answer: neither screen then claims what
/// it could not confirm (Account's row has no value, the page offers
/// "Retry loading details").
class SavedDetailsSource extends ChangeNotifier {
  SavedDetailsSource._(this.repository);

  final AccountRepository repository;

  static final _sources = Expando<SavedDetailsSource>('savedDetails');

  /// The one source for [repository] (the app has one repository).
  static SavedDetailsSource of(AccountRepository repository) =>
      _sources[repository] ??= SavedDetailsSource._(repository);

  /// What "Not saved" is: a 404 and an empty answer read as this.
  static const notSaved = Account(saved: false);

  /// [account] as the screens read it: saved only with a name or an email.
  static Account normalize(Account account) {
    final name = account.name?.trim() ?? '';
    final email = account.email?.trim() ?? '';
    return account.saved && (name.isNotEmpty || email.isNotEmpty)
        ? account
        : notSaved;
  }

  /// The traveler [session] has signed in, in that session; null signed out.
  static SavedDetailsOwner? ownerOf(TravelerSession session) {
    final alias = session.alias;
    return alias == null
        ? null
        : (session: session, alias: alias, generation: session.generation);
  }

  SavedDetailsOwner? _owner;
  Account? _account;
  Object? _problem;

  /// The traveler the last read was asked for, and that read while it runs.
  SavedDetailsOwner? _wanted;
  Future<Object?>? _reading;

  /// Counts answers (read, failed or stored), so a screen can tell an answer
  /// that came after it opened from one it found waiting.
  int get answers => _answers;
  int _answers = 0;

  /// The saved details last read for [session]'s traveler, or null before
  /// the first answer in this session and after a failed read.
  Account? accountFor(TravelerSession session) =>
      _owner == ownerOf(session) ? _account : null;

  /// The last read's failure for [session]'s traveler, if it failed.
  Object? problemFor(TravelerSession session) =>
      _owner == ownerOf(session) ? _problem : null;

  /// Whether a read for [session]'s traveler is on its way.
  bool readingFor(TravelerSession session) =>
      _reading != null && _wanted == ownerOf(session);

  /// Reads the saved details again for [session]'s traveler. One read at a
  /// time per traveler: a second call while it runs gets the same read.
  /// Completes with the read's failure, or null; signed out, it reads
  /// nothing.
  Future<Object?> load(TravelerSession session) {
    final owner = ownerOf(session);
    if (owner == null) return Future.value();
    if (_reading case final reading? when _wanted == owner) return reading;
    _wanted = owner;
    // No notification here: a screen may start a read while it builds; the
    // one that starts it shows its own progress, and every screen hears the
    // answer.
    return _reading = _read(owner);
  }

  Future<Object?> _read(SavedDetailsOwner owner) async {
    Account? answer;
    Object? failure;
    try {
      answer = normalize(await repository.load());
    } on TravelFailure catch (problem) {
      if (problem.status == 404 || problem.code == 'not_found') {
        answer = notSaved;
      } else {
        failure = problem;
      }
    } on Object catch (problem) {
      failure = problem;
    }
    // Asked for someone else since: this answer is theirs no longer.
    if (_wanted != owner) return failure;
    _reading = null;
    _owner = owner;
    _account = answer;
    _problem = failure;
    _answers++;
    notifyListeners();
    return failure;
  }

  /// What the server answered to a save or a removal for [session]'s
  /// traveler: shown at once on every screen.
  void stored(TravelerSession session, Account account) {
    final owner = ownerOf(session);
    if (owner == null) return;
    _owner = owner;
    _account = normalize(account);
    _problem = null;
    _answers++;
    notifyListeners();
  }
}
