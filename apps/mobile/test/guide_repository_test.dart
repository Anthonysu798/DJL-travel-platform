import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:djl_travel/features/home/data/guide_repository.dart';
import 'support/fake_transport.dart';
import 'support/fakes.dart';
import 'support/guide_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'preview stops at first page and resumes without fetching it twice',
    () async {
      final fake = FakeTransport();
      final repo = GuideRepository.of(
        testServices(await testSession(transport: fake)),
      );
      final cursors = <String?>[];
      fake.on('GET', '/v1/discovery/guide', (r) async {
        final cursor = r.uri.queryParameters['cursor'];
        cursors.add(cursor);
        return {
          ...guideFixture,
          'items': (guideFixture['items'] as List).sublist(
            cursor == null ? 0 : 6,
            cursor == null ? 6 : 12,
          ),
          'nextCursor': cursor == null ? 'more' : null,
        };
      });
      await repo.load(preview: true);
      expect(cursors, [null]);
      expect(repo.items, hasLength(6));
      await Future.wait([repo.load(), repo.load()]);
      expect(cursors, [null, 'more']);
      expect(repo.items, hasLength(12));
    },
  );
  test(
    'guide joins loads, follows the cursor, deduplicates and retains usable content on failure',
    () async {
      final fake = FakeTransport();
      final services = testServices(await testSession(transport: fake));
      final repo = GuideRepository.of(services);
      final wait = Completer<void>();
      int calls = 0;
      fake.on('GET', '/v1/discovery/guide', (r) async {
        calls++;
        await wait.future;
        final first = !r.uri.queryParameters.containsKey('cursor');
        return {
          ...guideFixture,
          'items': (guideFixture['items'] as List).sublist(
            first ? 0 : 5,
            first ? 6 : 12,
          ),
          'nextCursor': first ? 'more' : null,
        };
      });
      final a = repo.load();
      final b = repo.load();
      wait.complete();
      await Future.wait([a, b]);
      expect(calls, 2);
      expect(repo.items, hasLength(12));
      fake.on('GET', '/v1/discovery/guide', (_) => throw Exception('offline'));
      await repo.load(force: true);
      expect(repo.failed, isTrue);
      expect(repo.items, hasLength(12));
    },
  );
}
