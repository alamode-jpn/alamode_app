import 'dart:html' as html;
import 'package:flutter/widgets.dart';

// Flutter WebはNavigator.push/popをブラウザ履歴(URL/戻るボタン)に反映しない
// ため、ブラウザの「戻る」ボタンを押すとアプリごと離脱してしまう。
// ここでは画面遷移のたびにダミーの履歴エントリを積み(history.pushState)、
// ブラウザの「戻る」操作(popstate)を検知してFlutter側のNavigatorを
// 1画面分だけ戻すことで、ブラウザバックで画面を戻れるようにする。
// URL自体は変えない(この時点ではディープリンクは対象外のため同一URLのまま
// pushStateする)。

bool _initialized = false;
bool _ignoreNextPopState = false;
int _depth = 0;

void initBrowserBackIntegration(GlobalKey<NavigatorState> navigatorKey) {
  if (_initialized) return;
  _initialized = true;
  html.window.onPopState.listen((event) {
    if (_ignoreNextPopState) {
      _ignoreNextPopState = false;
      return;
    }
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    if (nav.canPop()) {
      if (_depth > 0) _depth--;
      // maybePop()はPopScope/WillPopScope(未保存確認ダイアログ等)を
      // 尊重する。ユーザーが確認ダイアログでキャンセルした場合、
      // 実際にはpopされないため履歴エントリ数とのずれが一時的に生じうるが、
      // 大きな実害はないため許容する。
      nav.maybePop();
    }
    // canPop()がfalse(アプリのルート画面)の場合は何もしない。
    // ブラウザの既定の戻る動作(履歴がそれ以上無ければ何も起きない)に任せる。
  });
}

void notifyRoutePushed() {
  if (!_initialized) return;
  _depth++;
  html.window.history.pushState(_depth, '', html.window.location.href);
}

void notifyRoutePopped() {
  if (!_initialized) return;
  if (_depth <= 0) return;
  _depth--;
  // アプリ内操作(画面内の戻るボタン・スワイプ等)によるpopなので、
  // 対応する履歴エントリもここで消費する。history.back()が発火させる
  // popstateイベントは、二重にNavigatorを戻さないよう無視する。
  _ignoreNextPopState = true;
  html.window.history.back();
}
