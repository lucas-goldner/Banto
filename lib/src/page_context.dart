/// Understands which console, account and app the current tab is showing,
/// and turns catalog URL templates into real URLs for it.
library;

import 'models.dart';

class PageContext {
  const PageContext({
    required this.url,
    this.store,
    this.userIndex,
    this.developerId,
    this.appId,
  });

  static const none = PageContext(url: '');

  static final _play = RegExp(
      r'^https://play\.google\.com/console/(?:u/(\d+)/)?developers/(\d+)(?:/app/(\d+))?');
  static final _ascApp = RegExp(r'^https://appstoreconnect\.apple\.com/(?:.*?/)?apps/(\d+)');
  static final _ascAnalytics =
      RegExp(r'^https://appstoreconnect\.apple\.com/analytics/app/[^/]+/(\d+)');

  factory PageContext.parse(String url) {
    if (url.startsWith('https://play.google.com/console')) {
      final m = _play.firstMatch(url);
      return PageContext(
        url: url,
        store: Store.play,
        userIndex: m?.group(1),
        developerId: m?.group(2),
        appId: m?.group(3),
      );
    }
    if (url.startsWith('https://appstoreconnect.apple.com')) {
      final m = _ascApp.firstMatch(url) ?? _ascAnalytics.firstMatch(url);
      return PageContext(url: url, store: Store.asc, appId: m?.group(1));
    }
    if (url.startsWith('https://developer.apple.com/account')) {
      return PageContext(url: url, store: Store.asc);
    }
    return PageContext(url: url);
  }

  final String url;
  final Store? store;
  final String? userIndex;
  final String? developerId;
  final String? appId;

  bool get onStore => store != null;
}

/// The URL to open for an entry, and a human note when Banto had to fall
/// back to a different page (e.g. "pick an app first").
class Resolved {
  const Resolved(this.url, {this.fallback = false, this.anchors = const []});
  final String url;
  final bool fallback;
  final List<String> anchors;
}

Resolved resolve(Entry entry, PageContext ctx) {
  final store = entry.store;
  final sameStore = store != null && ctx.store == store;
  final appId = sameStore ? ctx.appId : null;

  if (store == Store.play) {
    final dev = sameStore ? ctx.developerId : null;
    final u = (sameStore ? ctx.userIndex : null) ?? '0';
    if (entry.url.contains('{dev}') && dev == null) {
      return const Resolved('https://play.google.com/console', fallback: true);
    }
    if (entry.needsApp && appId == null) {
      return Resolved(
          'https://play.google.com/console/u/$u/developers/$dev/app-list',
          fallback: true);
    }
    return Resolved(
      entry.url.replaceAll('{u}', u).replaceAll('{dev}', dev ?? '').replaceAll('{app}', appId ?? ''),
      anchors: entry.anchors,
    );
  }

  if (store == Store.asc) {
    if (entry.needsApp && appId == null) {
      return const Resolved('https://appstoreconnect.apple.com/apps', fallback: true);
    }
    return Resolved(entry.url.replaceAll('{app}', appId ?? ''), anchors: entry.anchors);
  }

  return Resolved(entry.url, anchors: entry.anchors);
}

/// Origin + path, used to decide whether a destination is the page that is
/// already open (then Banto only scrolls, it doesn't reload).
String pageKey(String url) {
  final u = Uri.tryParse(url);
  if (u == null) return url;
  return '${u.scheme}://${u.host}${u.path}'.replaceAll(RegExp(r'/+$'), '');
}
