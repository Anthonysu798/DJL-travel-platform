// The finder contract (docs/design/mobile.md 11): each helper matches the
// stock widget a test reads, whether a screen shows it directly or a DJL
// component builds on it, so `tester.widget<FilterChip>(chip(…))` and
// `tester.widget<TextButton>(action(…))` keep working as screens move to the
// "Ticket and Ledger" components.
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/ui/actions.dart';
import 'package:djl_travel/ui/chips.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'finders.dart';

void main() {
  testWidgets('chip() and action() return the stock widget, inside a DJL '
      'component or not', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              DjlChip(
                label: 'Refundable only',
                selected: true,
                onSelected: (_) {},
              ),
              FilterChip(
                label: const Text('Lowest total'),
                selected: false,
                onSelected: (_) {},
              ),
              TextAction('Retry', onPressed: () {}),
              DjlPill('Pay USD 316.00', onPressed: () {}),
              DjlPill(
                'Show more cars',
                tone: PillTone.outline,
                onPressed: () {},
              ),
              FilledButton(
                onPressed: () {},
                child: const Text('Create account'),
              ),
              TextButton(onPressed: () {}, child: const Text('Create account')),
            ],
          ),
        ),
      ),
    );

    expect(tester.widget<FilterChip>(chip('Refundable only')).selected, isTrue);
    expect(tester.widget<FilterChip>(chip('Lowest total')).selected, isFalse);
    expect(
      tester
          .widget<TextButton>(action('Retry', kind: ActionKind.quiet))
          .onPressed,
      isNotNull,
    );
    expect(tester.widget<TextButton>(action('Retry')).onPressed, isNotNull);
    expect(
      tester
          .widget<FilledButton>(
            action('Pay USD 316.00', kind: ActionKind.primary),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      action('Show more cars', kind: ActionKind.secondary),
      findsOneWidget,
    );
    expect(action('Show more cars', kind: ActionKind.primary), findsNothing);
    // One label on two buttons: the kind tells them apart.
    expect(action('Create account'), findsNWidgets(2));
    expect(action('Create account', kind: ActionKind.primary), findsOneWidget);
    expect(action('Create account', kind: ActionKind.quiet), findsOneWidget);
  });

  // P7 removed the old-widget branches (mobile.md 11): a stock control that
  // no screen shows any more is not mistaken for the component that
  // replaced it.
  testWidgets('the retired Material controls are not matched', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ChoiceChip(
                label: const Text('Flights'),
                selected: true,
                onSelected: (_) {},
              ),
              OutlinedButton(
                onPressed: () {},
                child: const Text('Pick-up · YYZ'),
              ),
              SwitchListTile(
                value: false,
                onChanged: (_) {},
                title: const Text('Return to a different location'),
              ),
              const TextField(
                decoration: InputDecoration(labelText: 'Destination'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(ChoiceChip), findsOneWidget);
    expect(chip('Flights'), findsNothing);
    expect(vertical('Flights'), findsNothing);
    expect(cell('Pick-up · YYZ'), findsNothing);
    // A switch row reads as one merged node, so the Switch itself is found,
    // never the retired SwitchListTile around it.
    expect(
      tester.widget(toggle('Return to a different location')),
      isA<Switch>(),
    );
    expect(field('Destination'), findsNothing);
    expect(fieldBlock('Destination'), findsNothing);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform: backControl() finds the one Back of a pushed '
        'screen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: travelAppTheme(platform: platform),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    body: Column(children: [DjlNavBar(title: 'Fare details')]),
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      expect(backControl(), findsNothing);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(backControl(), findsOneWidget);
      await tester.tap(backControl());
      await tester.pumpAndSettle();
      expect(find.text('Fare details'), findsNothing);
    });
  }
}
