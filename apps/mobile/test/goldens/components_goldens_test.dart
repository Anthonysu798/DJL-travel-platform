// Component goldens: every component sheet on iOS and Android at 100, 130,
// 150 and 200% text, with Bold Text, plus the latin-ext glyph sheet and an
// Increase Contrast render, and the components composed at screen size
// (components/screens.dart). Update with:
//   flutter test test/goldens/components_goldens_test.dart --update-goldens
import 'package:flutter_test/flutter_test.dart';

import 'component_sheets.dart';
import 'components/screens.dart';
import 'harness.dart';

void main() {
  for (final device in devices) {
    group(device.name, () {
      for (final spec in sheets) {
        for (final scale in textScales) {
          testWidgets('${spec.name} at ${(scale * 100).round()}% text', (
            tester,
          ) async {
            await shootSheet(
              tester,
              name: spec.name,
              device: device,
              reader: Reader(textScale: scale),
              sheet: spec.build(),
              images: spec.images,
            );
          });
        }
        testWidgets('${spec.name} with Bold Text', (tester) async {
          await shootSheet(
            tester,
            name: spec.name,
            device: device,
            reader: const Reader(boldText: true),
            sheet: spec.build(),
            images: spec.images,
          );
        });
      }
      testWidgets('latin-ext names fall back to GeistExt', (tester) async {
        await shootSheet(
          tester,
          name: 'glyphs',
          device: device,
          reader: const Reader(),
          sheet: glyphSheet(),
        );
      });
    });
  }

  testWidgets('Increase Contrast on iOS', (tester) async {
    for (final spec in sheets.where((s) => s.name == 'search')) {
      await shootSheet(
        tester,
        name: spec.name,
        device: iPhone17Pro,
        reader: const Reader(highContrast: true),
        sheet: spec.build(),
        images: spec.images,
      );
    }
  });

  screenGoldens();
}
