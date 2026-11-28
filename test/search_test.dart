import 'package:banto/src/index_builder.dart';
import 'package:banto/src/models.dart';
import 'package:banto/src/search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final index = [for (final e in builtInCatalog) IndexedEntry(e)];

  String top(String q, {Store? store}) => search(index, q, currentStore: store).first.entry.id;

  group('normalize', () {
    test('folds katakana, full-width and case', () {
      expect(normalize('データ'), normalize('でーた'));
      expect(normalize('ＡＢＣ'), 'abc');
    });
  });

  group('search ranks the obvious answer first', () {
    final cases = <String, String>{
      'data safety': 'play.data-safety',
      'データセーフティ': 'play.data-safety',
      'データ セーフティ': 'play.data-safety',
      'signing key': 'play.app-signing',
      'sha-1': 'play.app-signing',
      '署名鍵': 'play.app-signing',
      'content rating': 'play.content-rating',
      'iarc': 'play.content-rating',
      'staged rollout': 'play.staged-rollout',
      'store listing': 'play.main-store-listing',
      'screenshots': 'play.graphics',
      'users and permissions': 'play.users',
      'service account': 'play.api-access',
      'base plan': 'play.subscriptions',
      'rtdn': 'play.monetization-setup',
      'sign in details': 'play.app-access',
      'price experiments': 'play.price-experiments',
      'license testing': 'play.license-testing',
    };
    cases.forEach((q, id) => test('Play: "$q"', () => expect(top(q, store: Store.play), id)));

    final asc = <String, String>{
      'age rating': 'asc.age-rating',
      '年齢制限': 'asc.age-rating',
      'phased release': 'asc.phased-release',
      '段階的リリース': 'asc.phased-release',
      'keywords': 'asc.keywords',
      'privacy nutrition label': 'asc.app-privacy',
      'app-specific shared secret': 'asc.app-shared-secret',
      'primary shared secret': 'asc.shared-secret-primary',
      'testflight': 'asc.testflight-builds',
      'p8': 'asc.api-keys',
      'bundle id': 'asc.app-info',
      'demo account': 'asc.app-review-info',
      'remove from sale': 'asc.remove-from-sale',
      'webhooks': 'asc.webhooks',
      'asset library': 'asc.asset-library',
      'nominations': 'asc.featuring-nominations',
    };
    asc.forEach((q, id) => test('ASC: "$q"', () => expect(top(q, store: Store.asc), id)));
  });

  test('current store comes first for shared concepts', () {
    expect(search(index, 'subscriptions', currentStore: Store.asc).first.entry.store, Store.asc);
    expect(search(index, 'subscriptions', currentStore: Store.play).first.entry.store, Store.play);
  });

  test('fuzzy typos still find things', () {
    expect(top('dta sfty', store: Store.play), 'play.data-safety');
  });

  group('help & documentation', () {
    test('has help for both stores and the review guidelines', () {
      final help = builtInCatalog.where((e) => e.source == EntrySource.help).toList();
      expect(help.where((e) => e.store == Store.play).length, greaterThan(200));
      expect(help.where((e) => e.store == Store.asc && e.kind == EntryKind.help).length, greaterThan(200));
      expect(help.where((e) => e.kind == EntryKind.guideline).length, greaterThan(30));
      expect(help.every((e) => e.url.startsWith('https://') && e.urlJa != null), isTrue);
    });

    test('console destinations outrank help articles', () {
      expect(search(index, 'data safety', currentStore: Store.play).first.entry.kind,
          isNot(EntryKind.help));
    });

    test('kind words narrow to help', () {
      final r = search(index, 'help data safety', currentStore: Store.play).first.entry;
      expect(r.kind, EntryKind.help);
    });

    test('guideline numbers are searchable', () {
      expect(top('5.1.1', store: Store.asc), 'guideline.5.1.1');
      expect(top('guideline 4.3', store: Store.asc), 'guideline.4.3');
    });

    test('Japanese help titles are searchable', () {
      final r = search(index, 'ヘルプ 年齢', currentStore: Store.asc);
      expect(r, isNotEmpty);
      expect(r.first.entry.kind, anyOf(EntryKind.help, EntryKind.guideline));
    });
  });

  test('nonsense matches nothing', () {
    expect(search(index, 'zzqqxx'), isEmpty);
  });

  test('matchPositions highlights the matched substring', () {
    expect(matchPositions('safe', 'Data safety'), {5, 6, 7, 8});
  });

  test('catalog ids are unique', () {
    final ids = builtInCatalog.map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length);
  });
}
