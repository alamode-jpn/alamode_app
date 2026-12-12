/// AdMob（google_mobile_ads）はiOS/Androidのみ対応でWebには対応していない
/// プラグインのため、Web向けビルド（flutter build web）がこれを直接import
/// すると実行時エラーで落ちる。dart:ioの有無でWeb/モバイルを切り分ける条件付き
/// importにより、Web側は何もしないスタブに差し替えている
/// （export_service.dartと同じ考え方）。
library;

export 'ad_service_stub.dart' if (dart.library.io) 'ad_service_mobile.dart';
