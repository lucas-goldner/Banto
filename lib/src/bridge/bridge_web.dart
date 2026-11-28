import 'dart:convert';
import 'dart:js_interop';

import '../models.dart';
import 'bridge.dart';

@JS('banto')
external _BantoJs get _banto;

extension type _BantoJs._(JSObject _) implements JSObject {
  external JSPromise<JSString> init();
  external JSPromise<JSString> pageIndex();
  external JSPromise<JSString> learned();
  external JSPromise<JSAny?> reveal(JSString id);
  external JSPromise<JSAny?> open(JSString url, JSString anchorsJson, JSBoolean newTab);
  external void close();
  external void onShow(JSFunction callback);
}

Bridge createBridge() => WebBridge();

/// Calls into `web/bridge.js`, which owns all browser/extension APIs.
class WebBridge implements Bridge {
  @override
  Future<BridgeInit> init() async {
    final j = jsonDecode((await _banto.init().toDart).toDart) as Map<String, dynamic>;
    final mode = BridgeMode.values.firstWhere(
      (m) => m.name == j['mode'],
      orElse: () => BridgeMode.dev,
    );
    return BridgeInit(mode: mode, url: (j['url'] as String?) ?? '');
  }

  @override
  Future<List<PageItem>> pageIndex() async {
    try {
      final list = jsonDecode((await _banto.pageIndex().toDart).toDart) as List;
      return [for (final i in list) PageItem.fromJson(i as Map<String, dynamic>)];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<LearnedLink>> learned() async {
    try {
      final j = jsonDecode((await _banto.learned().toDart).toDart) as Map<String, dynamic>;
      final out = <LearnedLink>[];
      for (final store in Store.values) {
        final m = (j[store.name] as Map<String, dynamic>?) ?? const {};
        m.forEach((template, v) =>
            out.add(LearnedLink.fromJson(store, template, v as Map<String, dynamic>)));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> reveal(String itemId) => _banto.reveal(itemId.toJS).toDart;

  @override
  Future<void> open(String url, {List<String> anchors = const [], bool newTab = false}) =>
      _banto.open(url.toJS, jsonEncode(anchors).toJS, newTab.toJS).toDart;

  @override
  void close() => _banto.close();

  @override
  void onShow(void Function(String url) callback) =>
      _banto.onShow(((JSString url) => callback(url.toDart)).toJS);
}
