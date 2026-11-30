/// Web以外（将来のAndroid/iOSビルド）でコンパイルされた場合のフォールバック。
/// dart:htmlはWeb専用のため、条件付きインポートでこちらが選ばれる。
Future<void> downloadJson(String filename, String content) async {
  throw UnsupportedError('この端末ではバックアップのダウンロードに対応していません。');
}
