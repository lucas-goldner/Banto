import 'package:banto/src/index_builder.dart';
import 'package:banto/src/models.dart';
import 'package:banto/src/page_context.dart';
import 'package:flutter_test/flutter_test.dart';

Entry byId(String id) => builtInCatalog.firstWhere((e) => e.id == id);

void main() {
  const playUrl = 'https://play.google.com/console/u/1/developers/1234567890/app/4975000000000/app-dashboard';
  const ascUrl = 'https://appstoreconnect.apple.com/apps/6450000000/distribution/ios/version/inflight';

  test('parses Play Console urls', () {
    final c = PageContext.parse(playUrl);
    expect(c.store, Store.play);
    expect(c.userIndex, '1');
    expect(c.developerId, '1234567890');
    expect(c.appId, '4975000000000');
  });

  test('parses App Store Connect urls', () {
    final c = PageContext.parse(ascUrl);
    expect(c.store, Store.asc);
    expect(c.appId, '6450000000');
  });

  test('resolves templates with the current ids', () {
    final r = resolve(byId('play.data-safety'), PageContext.parse(playUrl));
    expect(r.url,
        'https://play.google.com/console/u/1/developers/1234567890/app/4975000000000/app-content/data-privacy-security');
    expect(r.fallback, isFalse);
  });

  test('falls back to the app list when no app is open', () {
    const noApp = 'https://play.google.com/console/u/0/developers/1234567890/users-and-permissions';
    final r = resolve(byId('play.data-safety'), PageContext.parse(noApp));
    expect(r.url, 'https://play.google.com/console/u/0/developers/1234567890/app-list');
    expect(r.fallback, isTrue);
  });

  test('ASC entries from a Play page do not borrow Play ids', () {
    final r = resolve(byId('asc.app-privacy'), PageContext.parse(playUrl));
    expect(r.url, 'https://appstoreconnect.apple.com/apps');
    expect(r.fallback, isTrue);
  });

  test('anchors travel with in-page settings', () {
    final r = resolve(byId('asc.age-rating'), PageContext.parse(ascUrl));
    expect(r.anchors, contains('Age Rating'));
  });

  group('buildEntries', () {
    final ctx = PageContext.parse(playUrl);

    test('learned link with a matching title replaces the guessed URL', () {
      const real = 'https://play.google.com/console/u/{u}/developers/{dev}/app/{app}/real-dashboard';
      final entries = buildEntries(ctx: ctx, learned: [
        const LearnedLink(store: Store.play, label: 'Dashboard', template: real),
      ]);
      expect(entries.firstWhere((e) => e.id == 'play.dashboard').url, real);
    });

    test('unknown learned links become their own entries', () {
      final entries = buildEntries(ctx: ctx, learned: [
        const LearnedLink(
            store: Store.play,
            label: 'Brand new page',
            template: 'https://play.google.com/console/u/{u}/developers/{dev}/app/{app}/brand-new'),
      ]);
      expect(entries.where((e) => e.source == EntrySource.learned).single.title, 'Brand new page');
    });

    test('learned links for another app are ignored', () {
      final entries = buildEntries(ctx: ctx, learned: [
        const LearnedLink(store: Store.play, label: 'Closed track', template: 'x', appId: '999'),
      ]);
      expect(entries.where((e) => e.source == EntrySource.learned), isEmpty);
    });

    test('page items become searchable entries', () {
      final entries = buildEntries(ctx: ctx, pageItems: const [
        PageItem(id: '7', text: 'Start declaration', kind: 'button'),
      ]);
      final page = entries.where((e) => e.source == EntrySource.page).single;
      expect(page.pageItemId, '7');
    });
  });
}
