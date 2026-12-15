import 'package:djl_travel/core/travel_navigation.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/retry_gate.dart';
import '../../../../core/travel_api.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/traveler_session.dart';
import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/server_fields.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../../data/account_repository.dart';
import '../view_models/saved_details_source.dart';
import '../widgets/account_controls.dart';
import '../widgets/form_sheet.dart';
import '../widgets/form_sheet_route.dart';
import '../widgets/traveler_fields.dart';
import 'sign_in_page.dart';

/// The consent sentence, word for word: the purpose line of the page and the
/// editor's consent row.
const saveDetailsConsent = 'Save these details for future checkouts';

/// Saved traveler details, a page pushed from Account (mobile.md 6.14). Its
/// one landmark is the navigation title "Saved traveler details".
///
/// States: a skeleton while loading ("Loading account"); an inline notice
/// with "Retry loading details" and the Retry-After wait; not saved (the
/// consent sentence as its purpose and a dashed "Add traveler details"
/// slot); saved (a small document with the name and email masked, a Show
/// toggle that resets when the page closes, Edit, and "Remove saved
/// details" behind a destructive confirmation). Edit and Add open the
/// editor sheet. Success is a transient toast (iOS) or snackbar (Android).
///
/// It reads the one saved-details source Account's row reads too
/// ([SavedDetailsSource], PM decision 111): again on opening, behind the
/// skeleton until that read answers, and again when the app resumes. A save
/// or a removal updates both at once.
class SavedDetailsPage extends StatelessWidget {
  const SavedDetailsPage({
    required this.session,
    required this.repository,
    super.key,
  });

  final TravelerSession session;
  final AccountRepository repository;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DjlColor.desk,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DjlNavBar(title: trCopy(context, 'Saved traveler details')),
          Expanded(
            child: ListenableBuilder(
              listenable: session,
              builder: (context, _) => session.alias == null
                  ? _Scroll(children: [TravelerSignIn(session: session)])
                  : _SavedDetails(
                      key: ValueKey(session.generation),
                      session: session,
                      repository: repository,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Scroll extends StatelessWidget {
  const _Scroll({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          DjlSpace.gutter,
          DjlSpace.xs,
          DjlSpace.gutter,
          DjlSpace.xxl + MediaQuery.paddingOf(context).bottom,
        ),
        children: children,
      ),
    ),
  );
}

class _SavedDetails extends StatefulWidget {
  const _SavedDetails({
    required this.session,
    required this.repository,
    super.key,
  });

  final TravelerSession session;
  final AccountRepository repository;

  @override
  State<_SavedDetails> createState() => _SavedDetailsState();
}

class _SavedDetailsState extends State<_SavedDetails>
    with WidgetsBindingObserver {
  /// Holds loading and removing for a Retry-After wait.
  final _retry = RetryGate();

  /// Holds saving in the editor, kept here so a wait outlives the sheet.
  final _saveRetry = RetryGate();

  late final _source = SavedDetailsSource.of(widget.repository);

  /// The source's answers when the page opened: until one comes after it,
  /// the page shows the skeleton rather than what it found waiting.
  late final int _openedAt;

  bool get _answered => _source.answers > _openedAt;

  Account? get _account =>
      _answered ? _source.accountFor(widget.session) : null;
  Object? get _problem => _answered ? _source.problemFor(widget.session) : null;
  bool get _loading => _source.readingFor(widget.session);

  /// Why the last removal failed, shown under "Remove saved details".
  Object? _removeProblem;
  bool _removing = false;

  /// The saved details this page last showed: a re-read that fails (on
  /// resume, or its Retry) keeps them, with the notice above them (spec
  /// 6.15, PM decision 129 (14)).
  Account? _shown;

  /// Whether the saved name and email are shown in full; never kept once
  /// the page closes (PM decision 61).
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _openedAt = _source.answers;
    _source.addListener(_sourceChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load(opening: true));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!Visibility.of(context)) _revealed = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden && _revealed) {
      setState(() => _revealed = false);
    }
    if (state != AppLifecycleState.resumed) return;
    widget.session.afterVerifiedReturn(() {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _source.removeListener(_sourceChanged);
    _retry.dispose();
    _saveRetry.dispose();
    super.dispose();
  }

  void _sourceChanged() {
    if (_account case final account?) _shown = account;
    if (mounted) setState(() {});
  }

  /// Reads the saved details again (one read at a time, shared with
  /// Account's row); a refusal holds Retry for its Retry-After wait.
  Future<void> _load({bool opening = false}) async {
    if (_retry.waiting) return;
    final reading = _source.load(widget.session);
    // Opening, the first frame already shows the read; a retry or a resume
    // shows it now.
    if (!opening) setState(() {});
    final problem = await reading;
    if (!mounted) return;
    // A read that answered lets an ended wait's room go with its notice; a
    // failure holds Retry again, or ends the room (PM decision 134 (1)).
    if (problem == null) {
      _retry.release();
    } else {
      _retry.holdFor(problem);
    }
  }

  Future<void> _edit() async {
    // Under a failed re-read the editor opens on the details the page still
    // shows (spec 6.15).
    final account = _account ?? _shown;
    final saved = await travelNavigator(context).push(
      DjlFormSheetRoute<Account>(
        builder: (_) => SavedDetailsEditor(
          repository: widget.repository,
          retry: _saveRetry,
          initial: account,
          onSaved: _showSaved,
        ),
      ),
    );
    if (saved == null || !mounted) return;
    showDjlToast(context, 'Traveler details saved.');
  }

  /// What the server stored, shown as soon as it answers: also when the
  /// editor was closed while it was saving, so the page never shows details
  /// older than the saved ones.
  void _showSaved(Account saved) {
    _source.stored(widget.session, saved);
    if (!mounted) return;
    setState(() {
      _revealed = false;
      _removeProblem = null;
    });
  }

  Future<void> _remove() async {
    if (_removing || _retry.waiting) return;
    final confirmed = await confirmDestructive(
      context,
      title: 'Remove saved details?',
      action: 'Remove',
    );
    if (!confirmed || !mounted) return;
    await _removeConfirmed();
  }

  /// Removes the saved details the traveler confirmed removing; the failure
  /// notice's Retry tries the same removal again.
  Future<void> _removeConfirmed() async {
    if (_removing || _retry.waiting) return;
    setState(() {
      _removing = true;
      _removeProblem = null;
    });
    try {
      final account = await widget.repository.remove();
      _source.stored(widget.session, account);
      if (!mounted) return;
      _retry.release();
      setState(() => _revealed = false);
      showDjlToast(context, 'Saved traveler details cleared.');
    } on Object catch (problem) {
      if (!mounted) return;
      _retry.holdFor(problem);
      setState(() => _removeProblem = problem);
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _retry,
    builder: (context, _) => _Scroll(children: _page(context)),
  );

  /// A re-read that failed keeps the details already shown, still masked
  /// with Show, under the failure's notice (spec 6.15); while its Retry
  /// reads, they stay as they are.
  List<Widget> _page(BuildContext context) {
    final shown = _shown;
    if (_account != null || shown == null || _problem == null) {
      return _body(context);
    }
    if (_loading) return _body(context, shown: shown);
    // One countdown for the one wait: the notice's, above the details.
    return [
      ..._body(context),
      const SizedBox(height: DjlSpace.md),
      ..._body(context, shown: shown, countdown: false),
    ];
  }

  List<Widget> _body(
    BuildContext context, {
    Account? shown,
    bool countdown = true,
  }) {
    final account = shown ?? _account;
    if (account == null) {
      final problem = _problem;
      if (problem == null || _loading) {
        return const [_DetailsSkeleton()];
      }
      final offline = problem is TravelFailure && problem.code == 'offline';
      final wait = _retry.waitMessage;
      final ended = _retry.endedFrom;
      final waiting = _retry.waiting;
      final tone = offline ? DjlColor.warning : DjlColor.error;
      // Retry sits beside the sentence when both fit and moves under it
      // (and under the wait) when they do not; held during a wait, whose
      // countdown sits under the sentence in the notice's tone.
      return [
        InlineNotice(
          errorMessage(problem),
          tone: offline ? DjlTone.warning : DjlTone.error,
          icon: offline ? TravelIcons.offline : null,
          retryLabel: 'Retry loading details',
          onRetry: waiting ? null : _load,
          retryHeld: waiting,
          // An ended wait keeps its line's room, empty and silent, until
          // the notice leaves (PM decision 134 (1), FAB-2 and FAM-4).
          footer: wait != null
              ? WaitLine(wait, color: tone)
              : ended != null
              ? WaitLine.ended(ended, color: tone)
              : null,
        ),
      ];
    }
    final t = DjlType.of(context);
    if (!account.saved) {
      return [
        Text(
          trCopy(context, saveDetailsConsent),
          style: t.body.copyWith(color: t.secondary),
        ),
        const SizedBox(height: DjlSpace.md),
        _AddSlot(onTap: _edit),
      ];
    }
    return [
      _SavedDocument(
        account: account,
        revealed: _revealed,
        onReveal: () => setState(() => _revealed = !_revealed),
        onEdit: _removing ? null : _edit,
      ),
      const SizedBox(height: DjlSpace.md),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextAction(
          trCopy(context, 'Remove saved details'),
          color: DjlColor.error,
          onPressed: _removing || _retry.waiting ? null : _remove,
        ),
      ),
      if (_removeProblem case final problem?) ...[
        const SizedBox(height: DjlSpace.xs),
        _RemoveNotice(
          problem,
          onRetry: _removing || _retry.waiting ? null : _removeConfirmed,
          held: _retry.waiting,
        ),
      ],
      if (countdown) RetryWait(_retry),
    ];
  }
}

/// A removal that failed: offline, the Warning notice with the wifi-off
/// glyph; otherwise the Error notice with the mapped sentence; Retry inside
/// either, held for a Retry-After wait (spec 6.15, PM decision 129 (14)).
class _RemoveNotice extends StatelessWidget {
  const _RemoveNotice(
    this.problem, {
    required this.onRetry,
    required this.held,
  });

  final Object problem;
  final VoidCallback? onRetry;
  final bool held;

  @override
  Widget build(BuildContext context) {
    final offline = switch (problem) {
      TravelFailure(code: 'offline') => true,
      _ => false,
    };
    return InlineNotice(
      errorMessage(problem),
      tone: offline ? DjlTone.warning : DjlTone.error,
      icon: offline ? TravelIcons.offline : null,
      retryLabel: 'Retry removing details',
      onRetry: onRetry,
      retryHeld: held,
    );
  }
}

/// The empty slot of the not-saved state: a dashed outline and one named
/// action, its plus glyph inline with the label.
class _AddSlot extends StatelessWidget {
  const _AddSlot({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(16, 600, height: 1.3);
    return Pressable.card(
      onTap: onTap,
      borderRadius: BorderRadius.circular(DjlRadius.inner),
      child: DashedOutline(
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(
            horizontal: DjlSpace.md,
            vertical: DjlSpace.md,
          ),
          // The glyph is inline with the label: it grows with the text
          // (capped at 1.5x) and stays on the label's first line.
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LineGlyph(
                TravelIcons.plus,
                size: 20,
                line: style,
                color: DjlColor.ink,
                strokeWidth: 1.8,
              ),
              const SizedBox(width: DjlSpace.sm),
              Expanded(
                child: Text(
                  trCopy(context, 'Add traveler details'),
                  style: style,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The saved name and email as a small document, masked until Show.
class _SavedDocument extends StatelessWidget {
  const _SavedDocument({
    required this.account,
    required this.revealed,
    required this.onReveal,
    required this.onEdit,
  });

  final Account account;
  final bool revealed;
  final VoidCallback onReveal;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final name = account.name ?? '';
    final email = account.email ?? '';
    return DjlDocument(
      radius: DjlRadius.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A section title keeps the 1.5x title cap (PM decision 124) and
          // never renders smaller than the labels under it (PM decisions
          // 132 (19) and 134 (1)).
          SectionHead('Traveler details', labels: t.caption),
          const SizedBox(height: DjlSpace.md),
          _DetailLine(
            label: 'Traveler name',
            value: revealed ? name : maskName(name),
            masked: !revealed,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: DjlSpace.sm),
            child: Hairline(),
          ),
          _DetailLine(
            label: 'Contact email',
            value: revealed ? email : maskEmail(email),
            masked: !revealed,
          ),
          const SizedBox(height: DjlSpace.lg),
          Wrap(
            spacing: DjlSpace.md,
            runSpacing: DjlSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextAction(
                trCopy(context, revealed ? 'Hide' : 'Show'),
                icon: revealed
                    ? TravelIcons.hidePassword
                    : TravelIcons.showPassword,
                onPressed: onReveal,
              ),
              DjlPill('Edit', icon: TravelIcons.edit, onPressed: onEdit),
            ],
          ),
        ],
      ),
    );
  }
}

/// A text value under its label (never a right-aligned key and value row).
/// A masked value is read as "Hidden" rather than as its bullets.
class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.label,
    required this.value,
    required this.masked,
  });

  final String label;
  final String value;
  final bool masked;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(trCopy(context, label), style: t.caption),
          const SizedBox(height: 2),
          Semantics(
            label: trCopy(context, masked ? 'Hidden' : null),
            excludeSemantics: masked,
            child: Text(
              trCopy(context, value),
              style: t.geist(16.5, 560, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

/// The saved name with each word cut to its first letter and four dots, so
/// neither the name nor its length shows.
String maskName(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .map((word) => '${word.characters.first}••••')
    .join(' ');

/// The saved email with its local part cut to the first character and five
/// dots; the domain stays, so the traveler knows which address it is.
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return '••••••';
  return '${email.characters.first}•••••${email.substring(at)}';
}

/// The loading skeleton, shaped like the saved document: the white
/// document stays, its lines are placeholders, read as "Loading account".
class _DetailsSkeleton extends StatelessWidget {
  const _DetailsSkeleton();

  @override
  Widget build(BuildContext context) => const DjlDocument(
    radius: DjlRadius.card,
    child: Skeleton(
      label: 'Loading account',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBlock(width: 150, height: 20),
          SizedBox(height: DjlSpace.lg),
          SkeletonBlock(width: 90, height: 12),
          SizedBox(height: DjlSpace.xs),
          SkeletonBlock(width: 180, height: 18),
          SizedBox(height: DjlSpace.lg),
          SkeletonBlock(width: 90, height: 12),
          SizedBox(height: DjlSpace.xs),
          SkeletonBlock(width: 220, height: 18),
          SizedBox(height: DjlSpace.lg),
          SkeletonBlock(width: 96, height: 48, radius: DjlRadius.pill),
        ],
      ),
    ),
  );
}

/// The saved-details editor sheet: brand fields (the helper "As shown on the
/// travel document"), the full-row consent and a pinned Ink "Save traveler
/// details", enabled only with consent and busy as "Saving". A refused name
/// or email shows under its field (the API's `error.field`); any other
/// refusal is the form error above the pinned primary. Closes with the
/// saved [Account].
class SavedDetailsEditor extends StatefulWidget {
  const SavedDetailsEditor({
    required this.repository,
    required this.retry,
    this.initial,
    this.onSaved,
    super.key,
  });

  final AccountRepository repository;

  /// Runs with the saved [Account] as soon as the server stores it, even if
  /// the sheet was closed while it saved.
  final ValueChanged<Account>? onSaved;

  /// The page's Retry-After gate for saving.
  final RetryGate retry;

  /// The saved details to edit, if any.
  final Account? initial;

  @override
  State<SavedDetailsEditor> createState() => _SavedDetailsEditorState();
}

class _SavedDetailsEditorState extends State<SavedDetailsEditor> {
  // The API stores saved details only with both a name and an email.
  final _details = TravelerDetailsController(optional: false);
  late final Map<String, ValidatedField> _serverInputs = ServerFields.map({
    ServerFields.travelerName: _details.nameField,
    ServerFields.contactEmail: _details.emailField,
  });
  late bool _consent = widget.initial?.saved ?? false;
  bool _saving = false;
  String? _notice;

  /// Set once the details were saved: closing the sheet then commits the
  /// autofill context. Closed any other way it cancels, so the platform
  /// never offers to keep details the traveler chose not to save.
  bool _committed = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null && initial.saved) _details.fill(initial);
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || widget.retry.waiting) return;
    if (!_details.validate()) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    try {
      final account = await widget.repository.save(
        name: _details.name.text,
        email: _details.email.text,
      );
      widget.onSaved?.call(account);
      if (!mounted) return;
      widget.retry.release();
      setState(() => _committed = true);
      Navigator.pop(context, account);
    } on Object catch (problem) {
      if (!mounted) return;
      widget.retry.holdFor(problem);
      // A refused name or email shows under its input instead.
      final mapped = _details.errors.showServer(problem, _serverInputs);
      setState(() => _notice = mapped ? null : errorMessage(problem));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.retry,
    builder: (context, _) {
      final waiting = widget.retry.waiting;
      return AutofillGroup(
        onDisposeAction: _committed
            ? AutofillContextAction.commit
            : AutofillContextAction.cancel,
        child: FormSheet(
          title: 'Traveler details',
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_notice != null) ...[
                InlineNotice(_notice!),
                const SizedBox(height: DjlSpace.sm),
              ],
              DjlPill(
                _saving ? 'Saving' : 'Save traveler details',
                large: true,
                expand: true,
                busy: _saving,
                onPressed: _saving || !_consent || waiting ? null : _save,
              ),
              RetryWait(widget.retry),
            ],
          ),
          children: [
            const SizedBox(height: DjlSpace.xl),
            TravelerFields(controller: _details, enabled: !_saving),
            const SizedBox(height: DjlSpace.md),
            ConsentRow(
              text: saveDetailsConsent,
              value: _consent,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _consent = value),
            ),
          ],
        ),
      );
    },
  );
}
