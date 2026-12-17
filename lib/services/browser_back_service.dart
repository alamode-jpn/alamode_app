import 'package:flutter/widgets.dart';

import 'browser_back_service_stub.dart'
    if (dart.library.html) 'browser_back_service_web.dart' as impl;

/// main()から一度だけ呼び出す。Web以外では何もしない。
void initBrowserBackIntegration(GlobalKey<NavigatorState> navigatorKey) {
  impl.initBrowserBackIntegration(navigatorKey);
}

/// 画面遷移(Navigator.push相当)のたびにBrowserBackObserver経由で呼ばれる。
void notifyRoutePushed() => impl.notifyRoutePushed();

/// 画面を戻る(Navigator.pop相当)たびにBrowserBackObserver経由で呼ばれる。
void notifyRoutePopped() => impl.notifyRoutePopped();

/// ブラウザの「戻る」ボタンでFlutterの画面遷移も戻せるようにするための
/// NavigatorObserver。MaterialAppのnavigatorObserversに登録する。
class BrowserBackObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    notifyRoutePushed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    notifyRoutePopped();
  }
}
