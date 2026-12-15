// A profile-only workload for the Explore feed. No network, booking or account.
// Run with flutter run --profile -t tool/guide_profile.dart on a test target.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/home/presentation/pages/explore_page.dart';
import 'package:djl_travel/features/home/presentation/widgets/explore_boards.dart';
import '../test/support/guide_fixture.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final api = TravelApi(
    origin: Uri.https('guide.invalid'),
    transport: (method, path, body, headers) async {
      if (method == 'GET' && Uri.parse(path).path == '/v1/discovery/guide') {
        return guideFixture;
      }
      throw StateError('Only the public guide is available.');
    },
  );
  final session = TravelerSession(api);
  final services = AppServices.live(session, namespace: 'guide-profile');
  final controller = ScrollController();
  runApp(
    AppScope(
      services: services,
      child: MaterialApp(
        theme: TravelTheme.light(),
        home: Scaffold(
          body: SafeArea(
            child: PrimaryScrollController(
              controller: controller,
              child: ExplorePage(
                services: services,
                boards: HomeBoardsSource(browse: null),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  unawaited(measure(controller));
}

Future<void> measure(ScrollController controller) async {
  final frames = <FrameTiming>[];
  final scheduler = SchedulerBinding.instance;
  await Future<void>.delayed(const Duration(seconds: 3));
  if (!controller.hasClients || controller.position.maxScrollExtent < 400) {
    debugPrint('GUIDE_RESULT no scrollable content');
    return;
  }
  final distance = math.min(1100.0, controller.position.maxScrollExtent);
  scheduler.addTimingsCallback(frames.addAll);
  for (int i = 0; i < 4; i++) {
    frames.clear();
    for (final target in [distance, 0.0]) {
      await controller.animateTo(
        target,
        duration: const Duration(milliseconds: 1500),
        curve: Curves.linear,
      );
    }
    // Let the engine deliver the final batch of timings.
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (frames.isEmpty) {
      debugPrint('GUIDE_RESULT no timings');
      break;
    }
    Map<String, int> stats(int Function(FrameTiming) read) {
      final times = frames.map(read).toList()..sort();
      return {
        'medianUs': times[times.length ~/ 2],
        'p95Us': times[(times.length * .95).ceil() - 1],
        'overBudget': times.where((t) => t > 16667).length,
      };
    }

    debugPrint(
      'GUIDE_RESULT ${jsonEncode({'pass': i, 'distance': distance, 'frames': frames.length, 'ui': stats((f) => f.buildDuration.inMicroseconds), 'raster': stats((f) => f.rasterDuration.inMicroseconds), 'imageBytes': PaintingBinding.instance.imageCache.currentSizeBytes})}',
    );
  }
  scheduler.removeTimingsCallback(frames.addAll);
}
