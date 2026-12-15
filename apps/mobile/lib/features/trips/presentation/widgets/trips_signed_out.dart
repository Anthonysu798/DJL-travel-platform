/// Guest invitation above the places board.
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../../../../core/travel_icons.dart';
import '../../../../ui/ui.dart';

class TripsSignedOut extends StatelessWidget {
  const TripsSignedOut({
    required this.onSignIn,
    required this.onCreateAccount,
    super.key,
  });

  final VoidCallback onSignIn;
  final VoidCallback onCreateAccount;

  static const lead =
      'Sign in to book, see your trips and manage cancellations.';

  @override
  Widget build(BuildContext context) => InvitationBlock(
    surface: WelcomeSurface.trips,
    lead: lead,
    onSignIn: onSignIn,
    onCreateAccount: onCreateAccount,
  );
}

/// A link row in the ledger's own shape: glyph, label, chevron, on paper.
class TripsLinkRow extends StatelessWidget {
  const TripsLinkRow({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final TravelIconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Pressable.card(
      onTap: onTap,
      semanticLabel: trCopy(context, label),
      borderRadius: BorderRadius.circular(DjlRadius.card),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: DjlColor.paper,
          borderRadius: BorderRadius.circular(DjlRadius.card),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              TravelIcon(
                icon,
                size: 20,
                color: DjlColor.ink,
                scaleWithText: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  trCopy(context, label),
                  style: t.geist(16, 620, trackingEm: -.012),
                ),
              ),
              const TravelIcon(
                TravelIcons.next,
                size: 18,
                color: DjlColor.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
