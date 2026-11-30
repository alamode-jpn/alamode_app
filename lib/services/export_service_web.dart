import 'dart:convert';
import 'dart:html' as html;

/// ブラウザにJSONファイルとしてダウンロードさせる。
Future<void> downloadJson(String filename, String content) async {
  final bytes = utf8.encode(content);
  final blob = html.Blob([bytes], 'application/json');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}
