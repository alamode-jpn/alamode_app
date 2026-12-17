import 'package:flutter/widgets.dart';

/// Web以外のプラットフォーム向けの何もしない実装。
/// ネイティブ(iOS/Android)はOS標準の「戻る」操作をFlutterが元々処理して
/// いるため、ブラウザ履歴との連携は不要。
void initBrowserBackIntegration(GlobalKey<NavigatorState> navigatorKey) {}

void notifyRoutePushed() {}

void notifyRoutePopped() {}
