import 'package:djl_languages/booking_help.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_router.dart';
import '../../../../core/travel_icons.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';

/// All answers ship with the app. The only handoff is to the signed-in
/// traveler's own trips. An offline article never starts a service action.
typedef SupportTopic = ({String title, String body, TravelIconData icon});

final supportTopics = List<SupportTopic>.unmodifiable([
  for (final topic in BookingHelpTopic.values)
    (
      title: topic.title,
      body: topic.body,
      icon: switch (topic) {
        BookingHelpTopic.receipt => TravelIcons.receipt,
        BookingHelpTopic.cancellation => TravelIcons.excluded,
        BookingHelpTopic.pending => TravelIcons.time,
        BookingHelpTopic.refund => TravelIcons.deposit,
        BookingHelpTopic.checkIn => TravelIcons.flight,
        BookingHelpTopic.carReturn => TravelIcons.car,
      },
    ),
]);

class TravelSupportPage extends StatelessWidget {
  const TravelSupportPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Scaffold(
      backgroundColor: DjlColor.desk,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DjlNavBar(title: trCopy(context, 'Travel support')),
          Expanded(
            child: Align(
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
                  children: [
                    Text(
                      trCopy(
                        context,
                        'Help with an existing booking starts from the trip itself.',
                      ),
                      style: t.geist(18, 450, height: 1.45),
                    ),
                    const SizedBox(height: DjlSpace.xl),
                    LayoutBuilder(
                      builder: (context, bounds) {
                        // Below 13 em, reserving both icon columns can split
                        // words such as “remboursement” across two lines.
                        final size = MediaQuery.textScalerOf(
                          context,
                        ).scale(t.caption.fontSize!);
                        return InsetGroup(
                          children: [
                            for (final topic in supportTopics)
                              InsetRow(
                                title: topic.title,
                                value: topic.body,
                                icon: topic.icon,
                                textBelowIcons: bounds.maxWidth < 13 * size,
                                onTap: () => AppNavigator.openMyTrips(context),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
