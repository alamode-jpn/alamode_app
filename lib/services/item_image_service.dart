import 'package:alamode_app/main.dart';

/// Searchの商品写真を解決するサービス。
/// 公式画像(itemテーブル)に加えて、運営が承認したユーザー投稿写真
/// （useritem_public_imageビュー経由。Searchの商品(item_id)に紐づき、
/// 運営が確認して公開中(approved)のものだけ）も取得し、商品写真を
/// 充実させる。自由入力（商品に紐づいていない）記録の写真は、
/// useritem_public_imageビュー自体がitem_id is not nullで絞っているため
/// ここには出てこない。
class ItemImageService {
  static List<String> ownImageUrls(Map<String, dynamic> item) {
    final urls = <String>[];
    for (final key in ['item_imageurl1', 'item_imageurl2', 'item_imageurl3']) {
      final url = item[key] as String?;
      if (url != null && url.isNotEmpty) urls.add(url);
    }
    return urls;
  }

  /// 旧来の呼び出し元（一覧カードの小さいサムネイル等）向けに、URLの
  /// リストだけを返す簡易版。公式画像が無い場合のみ、承認済みの
  /// コミュニティ写真（最新のもの）で代用する。
  static Future<List<String>> resolveImageUrls(Map<String, dynamic> item) async {
    if (ownImageUrls(item).isNotEmpty) return [];
    final photos = await resolveApprovedCommunityPhotos(item);
    if (photos.isEmpty) return [];
    return photos.first.urls;
  }

  /// 商品詳細画面向け: 運営が承認した、Searchの商品(item_id)に紐づく
  /// ユーザー投稿写真をすべて取得する（複数ユーザー分あり得る）。
  /// それぞれに価格・年月（お菓子の状態のおおよその目安）を添えて返す。
  static Future<List<CommunityPhoto>> resolveApprovedCommunityPhotos(
      Map<String, dynamic> item) async {
    final itemId = item['item_id']?.toString();
    if (itemId == null) return [];
    try {
      // useritemテーブル自体ではなく、公開してよい列だけに絞ったビュー
      // (useritem_public_image、運営承認済み＝approvedの行のみ)経由で
      // 取得する。他ユーザーの名前・感想・評価などが混ざって見える
      // ことがないようにするため。
      final rows = await supabase
          .from('useritem_public_image')
          .select('useritem_id, useritem_image, useritem_image2, '
              'useritem_image3, useritem_price, useritem_year_month')
          .eq('item_id', itemId)
          .order('useritem_update', ascending: false);
      return (rows as List)
          .map((row) {
            final urls = [
              row['useritem_image'],
              row['useritem_image2'],
              row['useritem_image3'],
            ].whereType<String>().where((u) => u.isNotEmpty).toList();
            return CommunityPhoto(
              useritemId: row['useritem_id'].toString(),
              urls: urls,
              price: (row['useritem_price'] as num?)?.toInt(),
              yearMonth: row['useritem_year_month'] as String?,
            );
          })
          .where((p) => p.urls.isNotEmpty)
          .toList();
    } catch (_) {
      // フォールバック取得に失敗してもデフォルト画像表示に委ねる
      return [];
    }
  }
}

/// 運営承認済みのユーザー投稿写真1件分（複数枚の場合あり）。
class CommunityPhoto {
  final String useritemId;
  final List<String> urls;
  final int? price;
  final String? yearMonth;

  const CommunityPhoto({
    required this.useritemId,
    required this.urls,
    this.price,
    this.yearMonth,
  });
}
