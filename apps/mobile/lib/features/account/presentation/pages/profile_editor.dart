import '../../../../core/travel_icons.dart';
import 'package:djl_travel/core/travel_palette.g.dart';
import '../../../../core/i18n.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:country_code_picker/country_code_picker.dart';
import 'package:local_auth/local_auth.dart';
import '../../../../core/feedback.dart';
import '../../../../core/traveler_session.dart';
import '../../../../ui/ui.dart';
import 'profile_style.dart';

part 'profile_sheets.dart';

class LocalProfile extends ChangeNotifier {
  static final _instances = Expando<LocalProfile>();
  static LocalProfile of(TravelerSession session) {
    final previous = _instances[session];
    if (previous != null && previous.current) return previous;
    return _instances[session] = LocalProfile(session);
  }

  late final int generation;
  late final String? owner;
  bool get current =>
      session.generation == generation && session.alias == owner;
  String get avatar => current && owner != null
      ? data['avatar'] ?? avatars.first
      : avatars.first;
  String get displayName {
    final value = current && owner != null ? (data['name'] ?? '').trim() : '';
    return value.contains('@') || value == owner ? '' : value;
  }

  bool loaded = false;
  Future<void>? _reading;

  LocalProfile(this.session)
    : key = 'djl.profile.v1.${session.api.origin}.${session.alias}' {
    owner = session.alias;
    generation = session.generation;
    loaded = owner == null;
  }
  final TravelerSession session;
  final String key;
  Map<String, String> data = {};
  bool get locked => data['lock'] == 'yes';
  Future<void> read() => loaded
      ? Future.value()
      : _reading ??= _load().whenComplete(() => _reading = null);
  Future<void> _load() async {
    final raw = await session.storage.read(key: key);
    if (!current || loaded) return;
    data = raw == null ? {} : Map<String, String>.from(jsonDecode(raw) as Map);
    loaded = true;
    notifyListeners();
  }

  Future<void> save(Map<String, String> next) async {
    if (!current || owner == null) throw StateError('Profile changed');
    await session.storage.write(key: key, value: jsonEncode(next));
    if (!current) return;
    data = next;
    loaded = true;
    notifyListeners();
  }

  Future<bool> authorize(BuildContext context) async {
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: 'Verify your identity to change profile details',
        biometricOnly: true,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Set up Face ID or fingerprint unlock in device settings first.',
            ),
          ),
        );
      }
      return false;
    }
  }
}

const avatars = ['pilot.png', 'boarding.png', 'passport.webp', 'bag.webp'];

class Portrait extends StatelessWidget {
  const Portrait(this.avatar, {this.radius = 48, super.key});
  final String avatar;
  final double radius;
  Widget custom() {
    try {
      return Image.memory(
        base64Decode(avatar),
        fit: BoxFit.cover,
        cacheWidth: 320,
        excludeFromSemantics: true,
        errorBuilder: (_, e, st) => fallback(),
      );
    } on FormatException {
      return fallback();
    }
  }

  Widget fallback() => Image.asset(
    'assets/images/home/pilot.png',
    fit: BoxFit.contain,
    cacheWidth: 320,
    excludeFromSemantics: true,
  );

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius + 3,
    backgroundColor: Theme.of(context).colorScheme.surface,
    child: ClipOval(
      child: ColoredBox(
        color: DjlColor.lemon,
        child: SizedBox.square(
          dimension: radius * 2,
          child: avatars.contains(avatar)
              ? Image.asset(
                  'assets/images/home/$avatar',
                  fit: BoxFit.contain,
                  cacheWidth: 320,
                  excludeFromSemantics: true,
                )
              : custom(),
        ),
      ),
    ),
  );
}

class ProfileEditor extends StatefulWidget {
  const ProfileEditor(this.profile, {super.key});
  final LocalProfile profile;
  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  late final data = {...widget.profile.data};
  late final name = TextEditingController(
    text:
        data['name'] ??
        TravelerSession.demoAliases[widget.profile.session.alias],
  );
  late final phone = TextEditingController(text: data['phone']);
  String get avatar => data['avatar'] ?? avatars.first;
  String? error;
  bool saving = false;
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> choose() async {
    TravelFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    final choice = await showProfileSheet<String>(
      context,
      _AvatarSheet(avatar),
      sky: true,
    );
    if (choice == null || !mounted) return;
    try {
      var value = choice;
      if (choice == 'library') {
        final file = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxHeight: 480,
          maxWidth: 480,
          imageQuality: 80,
          requestFullMetadata: false,
        );
        if (file == null) return;
        final bytes = await file.readAsBytes();
        if (bytes.length > 650000) throw const FormatException();
        final decoded = await decodeImageFromList(bytes);
        decoded.dispose();
        value = base64Encode(bytes);
      }
      if (mounted) {
        setState(() {
          data['avatar'] = value;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Choose a smaller photo or try another image.');
      }
    }
  }

  CountryCode get country =>
      CountryCode.fromCountryCode(data['country'] ?? 'CA');
  Future<void> pickCountry() async {
    FocusScope.of(context).unfocus();
    final picked = await showProfileSheet<String>(
      context,
      _Countries(country.code!),
    );
    if (picked == null || !mounted) return;
    setState(() => data['country'] = picked);
    TravelFeedback.selectionClick();
  }

  Future<void> birthday() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate:
          DateTime.tryParse(data['dob'] ?? '') ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 120),
      lastDate: now,
      initialDatePickerMode: DatePickerMode.year,
    );
    if (date != null && mounted) {
      setState(() => data['dob'] = date.toIso8601String().split('T').first);
    }
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() => saving = true);
    try {
      await widget.profile.save({
        ...data,
        'name': name.text.trim(),
        'phone': phone.text.trim(),
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Could not save to secure storage. Try again.';
        });
      }
      return;
    }
    if (!mounted) return;
    TravelFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    await showProfileSheet<void>(context, const _SavedSheet(), sky: true);
    if (mounted) Navigator.pop(context, true);
  }

  Widget label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 22, 8, 9),
    child: Text(
      trCopy(context, text),
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final dob = DateTime.tryParse(data['dob'] ?? '');
    return ProfileScreen(
      'Edit profile',
      [
        Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Semantics(
                  button: true,
                  container: true,
                  child: InkWell(
                    onTap: choose,
                    borderRadius: BorderRadius.circular(60),
                    child: Stack(
                      children: [
                        Portrait(avatar),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: CircleAvatar(
                            radius: 18,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.surface,
                            foregroundColor: Theme.of(
                              context,
                            ).colorScheme.onSurface,
                            child: const TravelIcon(
                              TravelIcons.camera,
                              size: 21,
                              semanticLabel: 'Change photo',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              label('Full name'),
              TextFormField(
                controller: name,
                autofillHints: const [AutofillHints.name],
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                inputFormatters: [LengthLimitingTextInputFormatter(100)],
                decoration: InputDecoration(
                  hintText: trCopy(context, 'Your full name'),
                ),
                validator: (s) =>
                    s!.trim().isEmpty ? 'Enter your full name.' : null,
              ),
              label('Phone number'),
              TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9 ()-]')),
                  LengthLimitingTextInputFormatter(24),
                ],
                validator: (s) {
                  if (s!.trim().isEmpty) return null;
                  final digits = s.replaceAll(RegExp(r'\D'), '').length;
                  final prefix =
                      CountryCode.fromCountryCode(
                        data['country'] ?? 'CA',
                      ).dialCode!.length -
                      1;
                  return digits < 6 ||
                          digits + prefix > 15 ||
                          prefix == 1 && digits != 10
                      ? 'Check the phone number.'
                      : null;
                },
                decoration: InputDecoration(
                  hintText: trCopy(context, 'Mobile number'),
                  prefixIcon: TextButton(
                    onPressed: pickCountry,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _flag(country),
                        const SizedBox(width: 7),
                        Text(country.dialCode!),
                        const TravelIcon(TravelIcons.chevronDown, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              label('Date of birth'),
              Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(28),
                child: ListTile(
                  onTap: birthday,
                  title: Text(
                    dob == null
                        ? trCopy(context, 'Select date')
                        : MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(dob),
                  ),
                  trailing: dob == null
                      ? const TravelIcon(TravelIcons.calendar, size: 20)
                      : IconButton(
                          tooltip: 'Clear date',
                          onPressed: () => setState(() => data.remove('dob')),
                          icon: const TravelIcon(TravelIcons.close),
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 0),
                child: Text(
                  trCopy(
                    context,
                    'Saved on this device only. To change booking information, open Traveler details.',
                  ),
                  style: TextStyle(height: 1.45, fontSize: 14),
                ),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ],
      footer: FilledButton(
        onPressed: saving ? null : save,
        child: Text(trCopy(context, saving ? 'Saving…' : 'Save changes')),
      ),
    );
  }
}

Widget _flag(CountryCode entry) => ClipRRect(
  borderRadius: BorderRadius.circular(3),
  child: Image.asset(
    entry.flagUri!,
    package: 'country_code_picker',
    width: 25,
    height: 17,
    fit: BoxFit.cover,
    excludeFromSemantics: true,
  ),
);

class _Countries extends StatefulWidget {
  const _Countries(this.selected);
  final String selected;
  @override
  State<_Countries> createState() => _CountriesState();
}

class _CountriesState extends State<_Countries> {
  String query = '';
  final countries = codes.map(CountryCode.fromJson).toList();
  CountryLocalizations? names;
  String name(CountryCode country) =>
      names?.translate(country.code) ?? country.name!;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    load(Localizations.localeOf(context));
  }

  Future<void> load(Locale locale) async {
    final source = CountryLocalizations(locale);
    try {
      await source.load();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() {
      names = source;
      countries.sort((a, b) => name(a).compareTo(name(b)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtered = countries
        .where(
          (country) => [
            name(country),
            country.code!,
            country.name!,
            country.dialCode!,
          ].any((value) => value.toLowerCase().contains(query)),
        )
        .toList();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compact = keyboard || MediaQuery.sizeOf(context).height < 535;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Column(
        children: [
          if (!compact)
            Row(
              children: [
                const SizedBox(width: 20),
                Expanded(
                  child: Text(
                    trCopy(context, 'Country or region'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 21,
                      letterSpacing: -.55,
                    ),
                  ),
                ),
                TweenAnimationBuilder<double>(
                  duration: DjlMotion.of(context, DjlMotion.enter),
                  tween: Tween(begin: -.24, end: 0),
                  curve: DjlMotion.ease,
                  builder: (_, angle, child) =>
                      Transform.rotate(angle: angle, child: child),
                  child: Image.asset(
                    'assets/images/home/profile-globe.webp',
                    height: 76,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(width: 20),
              ],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
            child: TextField(
              onChanged: (s) => setState(() => query = s.trim().toLowerCase()),
              decoration: InputDecoration(
                fillColor: Theme.of(context).scaffoldBackgroundColor,
                prefixIcon: const TravelIcon(TravelIcons.search),
                hintText: trCopy(context, 'Country or calling code'),
              ),
            ),
          ),
          if (filtered.isEmpty)
            Expanded(
              child: Center(
                child: Text(trCopy(context, 'No matching country')),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                key: ValueKey(query),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: filtered.length,
                itemBuilder: (c, i) {
                  final row = filtered[i];
                  return ListTile(
                    leading: _flag(row),
                    title: Text(name(row)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (row.code == widget.selected)
                          const TravelIcon(TravelIcons.check),
                        const SizedBox(width: 8),
                        Text(row.dialCode!),
                      ],
                    ),
                    onTap: () => Navigator.pop(c, row.code),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
