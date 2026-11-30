/// 記録データのバックアップ用JSONダウンロード。
/// 本アプリは現状Web配布のみだがAndroid/iOSビルドも将来あり得るため、
/// dart:html専用の実装を条件付きインポートで切り替えている
/// （Web以外ではexport_service_stub.dartの未対応エラーにフォールバック）。
library;

export 'export_service_stub.dart' if (dart.library.html) 'export_service_web.dart';
