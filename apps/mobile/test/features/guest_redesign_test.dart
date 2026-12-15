import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/flights/presentation/widgets/destination.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/fakes.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final scale in [1.0, 2.0, 3.12]) {
      testWidgets('Guest screens, 320 logical pixels, $platform at $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 720);
        addTearDown(tester.view.reset);
        final services = testServices(await testSession());
        final chosen = <String>[];
        await tester.pumpWidget(
          TestApp(
            services: services,
            platform: platform,
            disableAnimations: true,
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  boldText: true,
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        for (final surface in WelcomeSurface.values)
                          InvitationBlock(
                            surface: surface,
                            lead:
                                'Save your traveler details for faster checkout.',
                            onSignIn: () {},
                            onCreateAccount: () {},
                          ),
                        FlightIdeas(onPick: (idea) => chosen.add(idea.to)),
                        TravelActionRow(
                          icon: TravelIcons.time,
                          label: 'Recent searches',
                          subtitle: 'Manage searches on this device',
                          onTap: () {},
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final first = find.text('Tokyo');
        await tester.ensureVisible(first);
        await tester.pumpAndSettle();
        await tester.tap(first);
        await tester.pumpAndSettle();
        expect(chosen, ['HND']);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
