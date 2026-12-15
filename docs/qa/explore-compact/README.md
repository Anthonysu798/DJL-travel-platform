# Compact Explore card

Local build a4323a107c8e301e, December 14, 2026. [iPhone SE comparison](se-comparison.jpg) with a guest using the local mock service on iOS 18. The left side is the previous build. The right side is the compact card.

The feature uses a wider crop in portrait at widths up to 375 logical pixels or heights up to 740. The SE image went from 240 to 168 points, revealing about 80 points of weekend photography. Larger text can increase the height. Existing page controls keep their 48-point targets. Long location labels can move below the photo.

91 targeted tests passed, including the guide, place sheets, navigation, loading geometry, and responsive renders. The new tests in explore_edition_test.dart check loading and loaded heights, touch areas, visibility of the next collection and a swipe to Tokyo at 320 × 568, 375 × 667, 375 × 812 and 390 × 844. Scoped analysis reported no issues. Native verification used the SE simulator only.
