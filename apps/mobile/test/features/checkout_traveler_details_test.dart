// Contract v1.2.6: checkout asks for the traveler details a supplier needs
// (Quote.travelerRequirements) and only then. Synthetic people only.

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/core/validation/traveler_detail_rules.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart';
import '../support/fixtures.dart';

const _flightRequirements = TravelerRequirements(
  travelers: 2,
  fields: ['title', 'givenName', 'familyName', 'gender', 'bornOn'],
  contact: ['contactEmail', 'contactPhone'],
  bornOnEarliest: '1900-01-01',
  bornOnLatest: '2009-02-07',
);

const _hotelRequirements = TravelerRequirements(
  travelers: 1,
  fields: ['givenName', 'familyName'],
  contact: ['contactEmail', 'contactPhone'],
);

Quote _quoteWith(Offer offer, TravelerRequirements? requirements) => Quote(
  id: 'synthetic-quote',
  offerId: offer.id,
  currency: offer.currency,
  totalMinor: offer.totalMinor,
  expiresAt: '2027-01-01T00:00:00Z',
  terms: offer.terms,
  travelerRequirements: requirements,
);

Finder _input(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextField),
);

void main() {
  late FakeTransport transport;
  late TravelerSession session;

  Future<void> open(
    WidgetTester tester, {
    required Offer offer,
    TravelerRequirements? requirements,
    Account saved = const Account(saved: false),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 3200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    transport = FakeTransport();
    session = await testSession(transport: transport, signedInAs: 'traveler_A');
    final services = testServices(
      session,
      checkout: FakeCheckoutRepository(
        onQuote: (offer) async => _quoteWith(offer, requirements),
        onSaved: () async => saved,
      ),
    );
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: CheckoutPage(
          session: session,
          repository: services.checkout,
          offer: offer,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> consentAndPay(WidgetTester tester, String total) async {
    await tester.ensureVisible(find.byKey(const ValueKey('checkout-consent')));
    await tester.tap(find.byKey(const ValueKey('checkout-consent')));
    await tester.pump();
    final pay = action('Pay $total', kind: ActionKind.primary);
    await tester.ensureVisible(pay);
    await tester.tap(pay);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    final option = find.bySemanticsLabel(label).first;
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pump();
  }

  testWidgets('a quote without requirements keeps the usual fields only', (
    tester,
  ) async {
    await open(tester, offer: flightOffer);
    expect(field('Traveler name (optional)'), findsOneWidget);
    expect(field('Contact email (optional)'), findsOneWidget);
    expect(find.text('Passenger details'), findsNothing);
    expect(find.text('Passenger 1'), findsNothing);
    expect(find.text('Date of birth'), findsNothing);
    expect(find.text('Phone number'), findsNothing);
  });

  testWidgets('a flight asks every passenger for every listed field', (
    tester,
  ) async {
    await open(tester, offer: flightOffer, requirements: _flightRequirements);
    expect(find.text('Passenger details'), findsOneWidget);
    expect(
      find.text(
        'Enter each name as it appears on the passport or ID used to travel.',
      ),
      findsOneWidget,
    );
    expect(find.text('Passenger 1'), findsOneWidget);
    expect(find.text('Passenger 2'), findsOneWidget);
    expect(find.text('Given names'), findsNWidgets(2));
    expect(find.text('Family name'), findsNWidgets(2));
    expect(find.text('Date of birth'), findsNWidgets(2));
    expect(find.text('Title'), findsNWidgets(2));
    expect(find.text('Gender'), findsNWidgets(2));
    expect(find.text('Mrs'), findsNWidgets(2));
    expect(find.text('Female'), findsNWidgets(2));
    expect(field('Phone number'), findsOneWidget);
    expect(
      find.text('Include the country code, for example +1 416 555 0100.'),
      findsOneWidget,
    );
    // The required contact email loses "(optional)"; the old name is gone.
    expect(field('Contact email'), findsOneWidget);
    expect(field('Traveler name (optional)'), findsNothing);
  });

  testWidgets('a hotel asks the lead guest for names and a phone, never a '
      'date of birth', (tester) async {
    await open(tester, offer: hotelOffer, requirements: _hotelRequirements);
    expect(find.text('Lead guest'), findsOneWidget);
    expect(find.text('Passenger 1'), findsNothing);
    expect(find.text('Given names'), findsOneWidget);
    expect(find.text('Family name'), findsOneWidget);
    expect(find.text('Date of birth'), findsNothing);
    expect(find.text('Title'), findsNothing);
    expect(find.text('Gender'), findsNothing);
    expect(field('Phone number'), findsOneWidget);
  });

  testWidgets('the client refuses missing details with the API sentences', (
    tester,
  ) async {
    await open(tester, offer: flightOffer, requirements: _flightRequirements);
    var purchases = 0;
    transport.on('POST', '/v1/bookings', (_) {
      purchases++;
      return trip().toJson();
    });
    await tester.enterText(_input('passenger-0-bornOn'), '2015-01-01');
    await tester.enterText(field('Phone number'), '416 555');
    await consentAndPay(tester, 'USD 445.00');
    expect(purchases, 0);
    expect(
      find.text(TravelerDetailMessages.givenNameMissing),
      findsNWidgets(2),
    );
    expect(
      find.text(TravelerDetailMessages.familyNameMissing),
      findsNWidgets(2),
    );
    expect(find.text(TravelerDetailMessages.titleMissing), findsNWidgets(2));
    expect(find.text(TravelerDetailMessages.genderMissing), findsNWidgets(2));
    expect(find.text(TravelerDetailMessages.bornOnTooLate), findsOneWidget);
    expect(find.text(TravelerDetailMessages.bornOnInvalid), findsOneWidget);
    expect(find.text(TravelerDetailMessages.phoneInvalid), findsOneWidget);
    expect(
      find.text(TravelerDetailMessages.contactEmailMissing),
      findsOneWidget,
    );
    // The first invalid input, the first passenger's title, takes focus.
    final focused = tester.binding.focusManager.primaryFocus!.context!;
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('passenger-0-title')),
        matching: find.byWidget(focused.widget),
        matchRoot: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('a complete flight purchase sends travelers and the phone', (
    tester,
  ) async {
    await open(
      tester,
      offer: flightOffer,
      requirements: _flightRequirements,
      saved: const Account(
        saved: true,
        name: 'Ada Example Traveler',
        email: 'ada@example.com',
      ),
    );
    Map<String, dynamic>? sent;
    transport.on('POST', '/v1/bookings', (request) {
      sent = request.body;
      return trip(kind: 'flight').toJson();
    });
    transport.on(
      'GET',
      '/v1/trips/synthetic-trip',
      (_) => trip(kind: 'flight').toJson(),
    );
    // Saved details fill the first passenger's names and the email.
    await tester.tap(find.text('Use saved details'));
    await tester.pump();
    expect(find.text('Ada Example'), findsOneWidget);
    expect(find.text('Traveler'), findsOneWidget);
    await tester.enterText(_input('passenger-0-bornOn'), '1980-07-24');
    await tester.enterText(_input('passenger-1-givenName'), ' Grace ');
    await tester.enterText(_input('passenger-1-familyName'), 'Example');
    await tester.enterText(_input('passenger-1-bornOn'), '1985-01-02');
    await choose(tester, 'Mrs');
    await choose(tester, 'Female');
    final dr = find.bySemanticsLabel('Dr').last;
    await tester.ensureVisible(dr);
    await tester.tap(dr);
    await tester.pump();
    final male = find.bySemanticsLabel('Male').last;
    await tester.ensureVisible(male);
    await tester.tap(male);
    await tester.pump();
    await tester.enterText(field('Phone number'), '+1 (416) 555-0100');
    await consentAndPay(tester, 'USD 445.00');

    expect(sent, {
      'quoteId': 'synthetic-quote',
      'paymentToken': 'tok_mock_success',
      'acceptedTotalMinor': 44500,
      'contactEmail': 'ada@example.com',
      'contactPhone': '+14165550100',
      'travelers': [
        {
          'title': 'mrs',
          'givenName': 'Ada Example',
          'familyName': 'Traveler',
          'gender': 'f',
          'bornOn': '1980-07-24',
        },
        {
          'title': 'dr',
          'givenName': 'Grace',
          'familyName': 'Example',
          'gender': 'm',
          'bornOn': '1985-01-02',
        },
      ],
    });
  });

  testWidgets('a hotel purchase sends the lead guest and no date of birth', (
    tester,
  ) async {
    await open(tester, offer: hotelOffer, requirements: _hotelRequirements);
    Map<String, dynamic>? sent;
    transport.on('POST', '/v1/bookings', (request) {
      sent = request.body;
      return trip().toJson();
    });
    transport.on('GET', '/v1/trips/synthetic-trip', (_) => trip().toJson());
    await tester.enterText(_input('passenger-0-givenName'), 'Ada');
    await tester.enterText(_input('passenger-0-familyName'), 'Guest');
    await tester.enterText(field('Contact email'), 'ada@example.com');
    await tester.enterText(field('Phone number'), '+44 20 7946 0000');
    await consentAndPay(tester, 'USD 316.00');
    expect(sent!['travelers'], [
      {'givenName': 'Ada', 'familyName': 'Guest'},
    ]);
    expect(sent!['contactPhone'], '+442079460000');
    expect(sent!.containsKey('passengerName'), isFalse);
  });

  testWidgets('a server refusal naming a traveler field shows under it', (
    tester,
  ) async {
    await open(tester, offer: hotelOffer, requirements: _hotelRequirements);
    transport.on(
      'POST',
      '/v1/bookings',
      (_) => throw TravelFailure.fromResponse(400, {
        'error': {
          'code': 'INVALID_TRAVELER',
          'message': 'Enter a name of up to 60 characters.',
          'field': 'travelers[0].familyName',
        },
      }),
    );
    await tester.enterText(_input('passenger-0-givenName'), 'Ada');
    await tester.enterText(_input('passenger-0-familyName'), 'Guest');
    await tester.enterText(field('Contact email'), 'ada@example.com');
    await tester.enterText(field('Phone number'), '+442079460000');
    await consentAndPay(tester, 'USD 316.00');
    expect(find.text('Enter a name of up to 60 characters.'), findsOneWidget);
    final family = tester.widget<TextField>(_input('passenger-0-familyName'));
    expect(family.focusNode!.hasFocus, isTrue);
  });

  test('the rules match the API wording and normalize the phone', () {
    expect(TravelerDetailRules.phoneValue('+1 (416) 555-0100'), '+14165550100');
    expect(TravelerDetailRules.phone('+1 416.555.0100'), isNull);
    expect(
      TravelerDetailRules.phone('4165550100'),
      TravelerDetailMessages.phoneInvalid,
    );
    expect(
      TravelerDetailRules.name('x' * 61, missing: 'm'),
      TravelerDetailMessages.nameLong,
    );
    expect(
      TravelerDetailRules.name('A​da', missing: 'm'),
      TravelerDetailMessages.nameHidden,
    );
    expect(
      TravelerDetailRules.bornOn(
        '2023-02-30',
        earliest: '1900-01-01',
        latest: '2009-01-01',
      ),
      TravelerDetailMessages.bornOnInvalid,
    );
    expect(
      TravelerDetailRules.bornOn(
        '2009-01-02',
        earliest: '1900-01-01',
        latest: '2009-01-01',
      ),
      TravelerDetailMessages.bornOnTooLate,
    );
    expect(
      TravelerDetailRules.bornOn(
        '2009-01-01',
        earliest: '1900-01-01',
        latest: '2009-01-01',
      ),
      isNull,
    );
  });
}
