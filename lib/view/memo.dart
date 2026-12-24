import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/widgets/card_image_band.dart';
import 'package:alamode_app/widgets/lace_band.dart';
import 'package:alamode_app/widgets/person_icon.dart';
import 'package:alamode_app/widgets/end_of_list_footer.dart';
import 'package:alamode_app/services/auth_service.dart';
import 'package:alamode_app/view/auth.dart';
import 'package:alamode_app/view/person_management.dart';
import 'package:alamode_app/view/person_detail.dart';
import 'package:alamode_app/services/person_service.dart';
import 'package:alamode_app/widgets/responsive_width.dart';

final presentLogger = Logger('PresentManagement');

class Constants {
  static const String presentListKey = 'present_list';
  static const String pendingSyncPresentsKey = 'pending_sync_presents';
  static const int maxImageSize = 1024 * 1024; // 1MB
  static const int targetImageWidth = 1024;
  static const int memoMaxLength = 200;
  static const double maxPriceFilter = 20000;
  static const int nameMaxLength = 40;
  static const int brandMaxLength = 30;
  static const int maxPrice = 9999999;
}

class Utils {
  static String formatCurrency(dynamic value) {
    if (value == null) return '';
    return NumberFormat('#,###').format(value);
  }

  static String normalizeString(String input) {
    String katakana = input.replaceAllMapped(RegExp(r'[ぁ-ん]'),
        (match) => String.fromCharCode(match.group(0)!.codeUnitAt(0) + 0x60));

    return katakana.toLowerCase().replaceAll(RegExp(r'[、。，．・：；？！～ー\s]'), '');
  }

  static String generateUniqueId() {
    final now = DateTime.now();
    final datePart = '${now.year}${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final randomPart = _generateRandomString(6);
    return '$datePart$randomPart';
  }

  static String _generateRandomString(int length) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return String.fromCharCodes(Iterable.generate(
        length, (_) => chars.codeUnitAt(random.nextInt(chars.length))));
  }

  static void showSnackBar(BuildContext context, String message,
      {Duration? duration}) {
    final messenger = ScaffoldMessenger.of(context);
    // 前のトーストが表示中/表示待ちのまま残っていると、既定では新しいトーストが
    // その後ろに列を作ってしまい、トーストがいつまでも消えないように見えて
    // しまうため、新しいものを出す前に必ず前のものを即時消去する。
    // (注意: clearSnackBars()を直後のshowSnackBar()と同じフレームで呼ぶと、
    // 新しいSnackBarの表示アニメーションが完了扱いにならず、
    // duration経過後の自動消去タイマーが一度も動かない不具合があったため、
    // 「現在表示中の1件だけを閉じる」hideCurrentSnackBar()を使う。)
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration ?? const Duration(milliseconds: 4000),
      ),
    );
  }
}

class CommonWidgets {
  /// 残り文字数に応じた文字数カウンターの色・太さ。
  /// 残り僅かになると警告色、上限に達すると強調色になる。
  static ({Color color, FontWeight weight}) lengthCounterStyle(
      int remaining, int maxLength) {
    final warnAt = (maxLength * 0.1).ceil().clamp(1, 20);
    if (remaining <= 0) {
      return (color: AppColors.errorColor, weight: FontWeight.w600);
    }
    if (remaining <= warnAt) {
      // 残り僅かを知らせる警告色（オレンジ系）
      return (color: const Color(0xFFC9843E), weight: FontWeight.normal);
    }
    return (color: AppColors.blackLight, weight: FontWeight.normal);
  }

  /// 入力欄の標準の文字数カウンター（0/40など）の代わりに使う。
  static Widget? buildLengthCounter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    required int? maxLength,
  }) {
    if (maxLength == null || maxLength == 0) return null;
    final style = lengthCounterStyle(maxLength - currentLength, maxLength);
    return Text(
      '$currentLength/$maxLength',
      style: TextStyle(
          fontSize: 12, color: style.color, fontWeight: style.weight),
    );
  }

  static Widget buildReactionStar(int presentReaction,
      {double size = 40, Function(int)? onTap}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final starNumber = index + 1;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: onTap != null ? 8.0 : 0),
          child: GestureDetector(
            onTap: onTap != null ? () => onTap(starNumber) : null,
            child: Icon(
              Icons.star,
              color: presentReaction >= starNumber
                  ? AppColors.starColor
                  : AppColors.greyMedium,
              size: size,
            ),
          ),
        );
      }),
    );
  }

  static Widget buildGenreSelector({
    required BuildContext context,
    required Set<String> selectedGenres,
    required Function(Set<String>) onSelectionChanged,
    bool multiSelect = false,
  }) {
    const genres = ['クッキー', 'ショコラ', '和菓子', '焼き菓子', 'ゼリー・プリン', 'その他'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'カテゴリー',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.blackLight,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: genres.map((genre) {
            final isSelected = selectedGenres.contains(genre);
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  Set<String> newSelection = Set.from(selectedGenres);
                  if (isSelected) {
                    newSelection.remove(genre);
                  } else {
                    if (!multiSelect) {
                      newSelection.clear(); // 単一選択の場合
                    }
                    newSelection.add(genre);
                  }
                  onSelectionChanged(newSelection);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : AppColors.greyLight,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : AppColors.greyDark,
                      width: 1,
                    ),
                  ),
                  child: Text(
                    genre,
                    style: TextStyle(
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : AppColors.blackLight,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.normal,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  static const List<String> conditionKeys = ['個包装', '常温', 'オンライン購入', '洋酒'];

  static const Map<String, Map<String, String>> conditionLabels = {
    '個包装':       {'unknown': '個包装',       'yes': '個包装あり',     'no': '個包装なし'},
    '常温':         {'unknown': '常温',         'yes': '常温保存',       'no': '要冷蔵・冷凍'},
    'オンライン購入': {'unknown': 'オンライン購入', 'yes': 'オンライン購入可', 'no': 'オンライン購入不可'},
    '洋酒':         {'unknown': '洋酒',         'yes': '洋酒不使用',     'no': '洋酒使用'},
    // 以下2つはitemテーブルのみ（管理者が設定）の項目で、useritemの条件選択には含まれない
    '限定':         {'unknown': '限定',         'yes': '数量・期間限定',  'no': '通常販売'},
    '実店舗':       {'unknown': '実店舗',       'yes': '実店舗あり',     'no': 'オンライン限定'},
  };

  static Map<String, String> parseConditionString(String? raw) {
    final result = {for (final k in conditionKeys) k: 'unknown'};
    if (raw == null || raw.isEmpty) return result;
    for (final part in raw.split(',')) {
      final trimmed = part.trim();
      if (trimmed.contains(':')) {
        final idx = trimmed.indexOf(':');
        final key = trimmed.substring(0, idx);
        final val = trimmed.substring(idx + 1);
        if (result.containsKey(key)) result[key] = val;
      } else if (trimmed.isNotEmpty) {
        // 旧形式との後方互換
        if (trimmed == '個包装') result['個包装'] = 'yes';
        else if (trimmed == '常温') result['常温'] = 'yes';
        else if (trimmed == 'オンライン購入') result['オンライン購入'] = 'yes';
        else if (trimmed == '洋酒不使用') result['洋酒'] = 'yes';
        else if (trimmed == '洋酒使用') result['洋酒'] = 'no';
      }
    }
    return result;
  }

  static String serializeConditionStates(Map<String, String> states) {
    return states.entries
        .where((e) => e.value != 'unknown')
        .map((e) => '${e.key}:${e.value}')
        .join(',');
  }

  /// 「贈った/貰った」のような2択のピル型セグメントコントロール
  static Widget buildTypeToggle({
    required BuildContext context,
    required bool isFirstSelected,
    required String firstLabel,
    required IconData firstIcon,
    required VoidCallback onFirstTap,
    required String secondLabel,
    required IconData secondIcon,
    required VoidCallback onSecondTap,
  }) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: AppColors.greyMedium.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          _buildToggleOption(
            context: context,
            label: firstLabel,
            icon: firstIcon,
            isSelected: isFirstSelected,
            onTap: onFirstTap,
          ),
          _buildToggleOption(
            context: context,
            label: secondLabel,
            icon: secondIcon,
            isSelected: !isFirstSelected,
            onTap: onSecondTap,
          ),
        ],
      ),
    );
  }

  // 選択状態は塗りつぶしではなく、テーマカラーの細い下線で示す
  // (共通トークン: タブの選択状態は下線、非選択は薄いグレー文字のみ)。
  static Widget _buildToggleOption({
    required BuildContext context,
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final primary = Theme.of(context).primaryColor;
    final unselectedColor = AppColors.blackLight.withValues(alpha: 0.6);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected ? primary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? primary : unselectedColor,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected ? primary : unselectedColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget buildConditionChip(
    BuildContext context,
    String key,
    String state, {
    VoidCallback? onTap,
    bool constrainText = false,
  }) {
    final label = conditionLabels[key]?[state] ?? key;
    final primary = Theme.of(context).primaryColor;
    Color borderColor;
    Color bgColor;
    Color textColor;
    bool showIcon;

    bool isDashed = false;
    switch (state) {
      case 'yes':
      case 'no':
        // 「あり/なし」のどちらも明示的に選択済みの状態として同じ見た目(実線の枠+
        // チェックマーク+テーマ色12%の塗り)にする。値の違いはラベルの文言で示す。
        borderColor = primary;
        bgColor = primary.withValues(alpha: 0.12);
        textColor = AppColors.blackDark;
        showIcon = true;
        break;
      default:
        borderColor = AppColors.greyDark;
        bgColor = Colors.transparent;
        textColor = AppColors.blackLight;
        showIcon = false;
        isDashed = true;
    }

    final labelText = Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 13, color: textColor),
    );

    // アイコン分の幅を状態によらず常に確保し、ラベルの位置がずれないようにする。
    // 高さも常に固定し、ラベルの長さで他のボタンの位置がずれないようにする。
    // アイコン枠と同じ幅のダミー枠を右側にも置き、左右対称にすることで
    // チェックの有無に関わらずラベル自体が常にボタン中央に来るようにする。
    // constrainText=trueの場合（Expandedなど幅が確定している文脈）はボタン自体を
    // 常に枠いっぱいの幅にし（mainAxisSize.max + 中央寄せ）、文字の長さでボタンの
    // 見た目のサイズが変わらないようにする。あわせてFlexibleで実際の幅を確保して
    // からellipsisを効かせる。Row自体が非確定幅を渡す文脈（Wrap内など）では
    // Flexibleや幅いっぱい指定を使うとRenderFlexが壊れるため使わない。
    Widget chipContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: SizedBox(
        height: 18,
        child: Row(
          mainAxisSize: constrainText ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 17,
              child: showIcon ? Icon(Icons.check, size: 13, color: primary) : null,
            ),
            constrainText ? Flexible(child: labelText) : labelText,
            const SizedBox(width: 17),
          ],
        ),
      ),
    );

    // 常に同じウィジェット構造を維持してレイアウトシフトを防ぐ。
    // clipBehaviorではみ出た分を切り取り、隣のチップの位置がずれないようにする。
    // 枠線はBoxDecoration.borderではなく常にCustomPaintで描画する。
    // BoxDecoration.borderを使うと状態によって（実線あり/なしで）Containerの
    // 暗黙のpaddingが変わり、タップのたびにボタンの高さがガクッと変わってしまうため。
    Widget chip = Stack(
      children: [
        Container(
          width: constrainText ? double.infinity : null,
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: chipContent,
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: _DashedBorderPainter(color: borderColor, radius: 20, dashed: isDashed),
          ),
        ),
      ],
    );

    if (onTap == null) return chip;
    return GestureDetector(onTap: onTap, child: chip);
  }

  static Widget buildConditionDisplayChips(BuildContext context, String? raw) {
    final states = parseConditionString(raw);
    final chips = conditionKeys
        .where((k) => states[k] != 'unknown')
        .map((k) => buildConditionChip(context, k, states[k]!))
        .toList();
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 4, children: chips);
  }

  static Widget buildOtherConditionSelector({
    required BuildContext context,
    required Map<String, String> conditionStates,
    required Function(Map<String, String>) onStateChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'その他',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.blackLight),
        ),
        const SizedBox(height: 8),
        Column(
          children: [
            Row(
              children: [
                for (int i = 0; i < 2; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: Builder(builder: (ctx) {
                    final key = conditionKeys[i];
                    final state = conditionStates[key] ?? 'unknown';
                    return SizedBox(
                      width: double.infinity,
                      child: buildConditionChip(ctx, key, state, constrainText: true, onTap: () {
                        final next = state == 'unknown' ? 'yes' : state == 'yes' ? 'no' : 'unknown';
                        final newStates = Map<String, String>.from(conditionStates);
                        newStates[key] = next;
                        onStateChanged(newStates);
                      }),
                    );
                  })),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (int i = 2; i < 4; i++) ...[
                  if (i > 2) const SizedBox(width: 8),
                  Expanded(child: Builder(builder: (ctx) {
                    final key = conditionKeys[i];
                    final state = conditionStates[key] ?? 'unknown';
                    return SizedBox(
                      width: double.infinity,
                      child: buildConditionChip(ctx, key, state, constrainText: true, onTap: () {
                        final next = state == 'unknown' ? 'yes' : state == 'yes' ? 'no' : 'unknown';
                        final newStates = Map<String, String>.from(conditionStates);
                        newStates[key] = next;
                        onStateChanged(newStates);
                      }),
                    );
                  })),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'タップするたびに「未設定 → はい → いいえ → 未設定」の順に切り替わります。',
          style: TextStyle(fontSize: 10, color: AppColors.blackLight),
        ),
      ],
    );
  }

  static Widget buildInfoRow(IconData icon, String? text) {
    return Row(
      children: [
        Icon(icon, color: AppColors.blackDark, size: 16),
        const SizedBox(width: 4),
        Text(text ?? '',
            style: const TextStyle(color: AppColors.blackDark, fontSize: 14)),
      ],
    );
  }

  static Widget buildImage(String? imageUrl, PresentManagementService service,
      {BoxFit fit = BoxFit.contain}) {
    if (imageUrl == null) {
      return Container(
        color: AppColors.greyLight,
        child: const Icon(Icons.image, color: AppColors.greyLight),
      );
    }

    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return Container(
        color: AppColors.warmWhite,
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          fit: fit,
          fadeInDuration: const Duration(milliseconds: 250),
          errorWidget: (context, url, error) => Container(
            color: AppColors.greyLight,
            child: const Icon(Icons.image, color: AppColors.greyLight),
          ),
        ),
      );
    }

    return FutureBuilder<String?>(
      future: service.getImage(imageUrl),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.hasData) {
          return Container(
            color: AppColors.warmWhite,
            child: kIsWeb
                ? Image.memory(base64Decode(snapshot.data!), fit: fit)
                : Image.file(File(snapshot.data!), fit: fit),
          );
        }
        return Container(
          color: AppColors.greyLight,
          child: const Icon(Icons.image, color: AppColors.greyLight),
        );
      },
    );
  }

  static InputDecoration buildInputDecoration(String labelText,
      {Widget? suffixIcon, BuildContext? context}) {
    final focusColor = context != null
        ? Theme.of(context).primaryColor
        : AppColors.inputFocusColor;
    return InputDecoration(
      labelText: labelText,
      labelStyle: const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 14,
        color: AppColors.blackLight,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.inputBorderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AppColors.inputBorderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: focusColor, width: 2),
      ),
      filled: true,
      fillColor: AppColors.cardBackground,
      suffixIcon: suffixIcon,
    );
  }
}

enum SortOrder {
  registrationOrderNew,
  dateNew,
  dateOld,
  reactionHigh,
  priceLow,
  priceHigh,
  brand
}

enum SearchType { name, brand }

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;
  final bool dashed;
  const _DashedBorderPainter({required this.color, required this.radius, this.dashed = true});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, size.width - 1, size.height - 1),
      Radius.circular(radius),
    );
    if (!dashed) {
      canvas.drawRRect(rrect, paint);
      return;
    }
    const dashLen = 4.0;
    const gapLen = 3.0;
    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      double dist = 0;
      while (dist < metric.length) {
        canvas.drawPath(metric.extractPath(dist, dist + dashLen), paint);
        dist += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color || old.dashed != dashed;
}

class PresentManagementService {
  Future<String?> saveImageLocally(XFile pickedFile) async {
    try {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      final bytes = await pickedFile.readAsBytes();
      final image = img.decodeImage(bytes);
      if (image == null) throw Exception('画像のデコードに失敗しました');
      final imageData = _processImage(bytes, image);
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('image_$fileName', base64Encode(imageData));
        return 'image_$fileName';
      } else {
        final directory = await getApplicationDocumentsDirectory();
        final file = File('${directory.path}/$fileName');
        await file.writeAsBytes(imageData);
        return file.path;
      }
    } catch (e) {
      presentLogger.warning('画像の保存に失敗しました: $e');
      return null;
    }
  }

  Uint8List _compressImage(img.Image image) {
    final targetHeight =
        (image.height * Constants.targetImageWidth / image.width).round();
    final resizedImage = img.copyResize(image,
        width: Constants.targetImageWidth, height: targetHeight);
    return Uint8List.fromList(img.encodeJpg(resizedImage, quality: 85));
  }

  /// サイズ超過時は圧縮し、そうでなくても撮影位置情報(EXIF)を保存時に
  /// 確実に除去するため、常にデコード→再エンコードを通す
  /// （image.decodeImage/encodeJpgのサイクルはEXIFを引き継がない）。
  Uint8List _processImage(Uint8List originalBytes, img.Image image) {
    if (originalBytes.length > Constants.maxImageSize) {
      return _compressImage(image);
    }
    return Uint8List.fromList(img.encodeJpg(image, quality: 90));
  }

  /// ログイン中ユーザーが選んだ画像をSupabase Storageへアップロードし、
  /// 公開URLを返す（他ユーザーにも表示するため、端末ローカル保存ではなく
  /// 実URLとして永続化する）。
  Future<String?> uploadImageToStorage(XFile pickedFile) async {
    final uid = AuthService.instance.userId;
    if (uid == null) return null;
    try {
      final bytes = await pickedFile.readAsBytes();
      final image = img.decodeImage(bytes);
      if (image == null) throw Exception('画像のデコードに失敗しました');
      final imageData = _processImage(bytes, image);
      return await _uploadBytesToStorage(imageData, uid);
    } catch (e) {
      presentLogger.warning('画像のアップロードに失敗しました: $e');
      return null;
    }
  }

  /// ゲスト時代に端末ローカル保存された画像を、ログイン時の移行処理で
  /// Supabase Storageへアップロードし直す。
  Future<String?> migrateLocalImageToStorage(
      String localKeyOrPath, String uid) async {
    if (localKeyOrPath.startsWith('http://') ||
        localKeyOrPath.startsWith('https://')) {
      return localKeyOrPath;
    }
    try {
      Uint8List bytes;
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        final base64Str = prefs.getString(localKeyOrPath);
        if (base64Str == null) return null;
        bytes = base64Decode(base64Str);
      } else {
        final file = File(localKeyOrPath);
        if (!await file.exists()) return null;
        bytes = await file.readAsBytes();
      }
      return await _uploadBytesToStorage(bytes, uid);
    } catch (e) {
      presentLogger.warning('画像の移行アップロードに失敗しました: $e');
      return null;
    }
  }

  Future<String> _uploadBytesToStorage(Uint8List bytes, String uid) async {
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await supabase.storage.from('useritem-images').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return supabase.storage.from('useritem-images').getPublicUrl(path);
  }

  Future<String?> getImage(String key) async {
    try {
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        return prefs.getString(key);
      } else {
        return await File(key).exists() ? key : null;
      }
    } catch (e) {
      presentLogger.warning('画像の読み込みに失敗しました: $e');
      return null;
    }
  }

  /// 戻り値はtrueの場合、通信エラーのためオフラインキューに保存したことを示す
  /// （データ自体は失われておらず、次回オンライン時に自動で同期される）。
  Future<bool> savePresent(Map<String, dynamic> presentData) async {
    if (AuthService.instance.isLoggedIn) {
      try {
        await _savePresentToSupabase(presentData);
        await syncPendingPresents();
        return false;
      } catch (e) {
        presentLogger.warning('保存に失敗したためオフラインキューに保存します: $e');
        await _queuePendingOperation('create', presentData);
        return true;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final presentList = prefs.getStringList(Constants.presentListKey) ?? [];
      presentData['present_id'] ??= Utils.generateUniqueId();
      presentData['present_createdate'] ??= DateTime.now().toIso8601String();
      presentList.add(jsonEncode(presentData));
      await prefs.setStringList(Constants.presentListKey, presentList);
      return false;
    } catch (e) {
      throw Exception('保存に失敗しました: $e');
    }
  }

  Future<void> _queuePendingOperation(String op, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(Constants.pendingSyncPresentsKey) ?? [];
    final entry = {'_op': op, ...data};
    entry['present_id'] ??= Utils.generateUniqueId();
    if (op == 'create') {
      entry['present_createdate'] ??= DateTime.now().toIso8601String();
    }
    pending.add(jsonEncode(entry));
    await prefs.setStringList(Constants.pendingSyncPresentsKey, pending);
  }

  /// まだ同期されていない新規作成（create）データ自体を編集・削除しようとした場合、
  /// サーバー側にまだ行が存在しないため通常のupdate/delete APIは使えない。
  /// このような場合はキュー内のcreateエントリ自体を書き換える／取り除く。
  /// newDataがnullなら削除、そうでなければ内容を差し替える。該当エントリが
  /// 見つからなかった場合はfalseを返す（＝通常のupdate/delete処理を続行してよい）。
  Future<bool> _mutatePendingCreate(
      String presentId, Map<String, dynamic>? newData) async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(Constants.pendingSyncPresentsKey) ?? [];
    final idx = pending.indexWhere((raw) {
      final data = Map<String, dynamic>.from(jsonDecode(raw));
      final op = data['_op'] as String? ?? 'create';
      return op == 'create' && data['present_id']?.toString() == presentId;
    });
    if (idx == -1) return false;
    if (newData == null) {
      pending.removeAt(idx);
    } else {
      pending[idx] = jsonEncode({'_op': 'create', ...newData});
    }
    await prefs.setStringList(Constants.pendingSyncPresentsKey, pending);
    return true;
  }

  /// オフラインキューに溜まった未同期データをSupabaseへ反映する。
  /// 保存や一覧取得のたびに（＝通信の機会があるたびに）呼び出すことで、
  /// connectivity_plus等の追加パッケージなしに「オンライン復帰時の自動同期」を実現する。
  Future<void> syncPendingPresents() async {
    if (!AuthService.instance.isLoggedIn) return;
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(Constants.pendingSyncPresentsKey) ?? [];
    if (pending.isEmpty) return;
    final remaining = <String>[];
    for (final raw in pending) {
      try {
        final data = Map<String, dynamic>.from(jsonDecode(raw));
        switch (data['_op'] as String? ?? 'create') {
          case 'update':
            await _updatePresentInSupabase(data);
            break;
          case 'delete':
            await _deletePresentFromSupabase(data['present_id'].toString());
            break;
          default:
            await _savePresentToSupabase(data);
        }
      } catch (e) {
        presentLogger.warning('保留中データの同期に失敗しました: $e');
        remaining.add(raw);
      }
    }
    await prefs.setStringList(Constants.pendingSyncPresentsKey, remaining);
  }

  Future<List<Map<String, dynamic>>> _loadPendingQueueEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList(Constants.pendingSyncPresentsKey) ?? [];
    return pending.map((raw) => Map<String, dynamic>.from(jsonDecode(raw))).toList();
  }

  Future<bool> updatePresent(Map<String, dynamic> presentData) async {
    if (AuthService.instance.isLoggedIn) {
      final presentId = presentData['present_id']?.toString();
      if (presentId != null && await _mutatePendingCreate(presentId, presentData)) {
        return true;
      }
      try {
        await _updatePresentInSupabase(presentData);
        await syncPendingPresents();
        return false;
      } catch (e) {
        presentLogger.warning('更新に失敗したためオフラインキューに保存します: $e');
        await _queuePendingOperation('update', presentData);
        return true;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final presentList = prefs.getStringList(Constants.presentListKey) ?? [];
      final presentId = presentData['present_id'];

      final index = presentList.indexWhere((item) {
        final data = jsonDecode(item) as Map<String, dynamic>;
        return data['present_id'] == presentId;
      });

      if (index != -1) {
        presentList[index] = jsonEncode(presentData);
        await prefs.setStringList(Constants.presentListKey, presentList);
      }
      return false;
    } catch (e) {
      presentLogger.warning('更新に失敗しました: $e');
      rethrow;
    }
  }

  Future<bool> deletePresent(String presentId) async {
    if (AuthService.instance.isLoggedIn) {
      if (await _mutatePendingCreate(presentId, null)) {
        return false; // 未同期のまま削除したためサーバー側には何も残っていない
      }
      try {
        await _deletePresentFromSupabase(presentId);
        await syncPendingPresents();
        return false;
      } catch (e) {
        presentLogger.warning('削除に失敗したためオフラインキューに保存します: $e');
        await _queuePendingOperation('delete', {'present_id': presentId});
        return true;
      }
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final presentList = prefs.getStringList(Constants.presentListKey) ?? [];

      presentList.removeWhere((item) {
        final data = jsonDecode(item) as Map<String, dynamic>;
        return data['present_id'] == presentId;
      });

      await prefs.setStringList(Constants.presentListKey, presentList);
      return false;
    } catch (e) {
      presentLogger.warning('削除に失敗しました: $e');
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getAllPresents() async {
    if (AuthService.instance.isLoggedIn) {
      await syncPendingPresents();
      return _getAllPresentsFromSupabase();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final presentList = prefs.getStringList(Constants.presentListKey) ?? [];
      return presentList
          .map((item) => Map<String, dynamic>.from(jsonDecode(item)))
          .toList();
    } catch (e) {
      presentLogger.warning('データの読み込みに失敗しました: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> _getAllPresentsFromSupabase() async {
    final uid = AuthService.instance.userId!;
    final cacheKey = 'presents_cache_$uid';
    final prefs = await SharedPreferences.getInstance();
    List<Map<String, dynamic>> results;
    try {
      final data = await supabase
          .from('event')
          .select('event_id, event_how, event_reaction_rating, event_date, event_memo, event_createdate, useritem(useritem_id, useritem_name, useritem_brand, useritem_category, useritem_price, useritem_roomtemperature, useritem_individualwrapping, useritem_online, useritem_alcohol, useritem_memo, useritem_image, useritem_image2, useritem_image3, useritem_public, useritem_public_status, useritem_best_before, useritem_eaten, useritem_return_done, item_id, useritem_approved), who(who_id, who_name)')
          .eq('user_id', uid)
          .order('event_createdate', ascending: false);
      results = (data as List).map((e) => _supabaseToPresent(e as Map<String, dynamic>)).toList();
      // 次回オフライン時に表示するためのローカルキャッシュ。
      await prefs.setString(cacheKey, jsonEncode(results));
    } catch (e) {
      presentLogger.warning('Supabaseからの読み込みに失敗。ローカルキャッシュを表示します: $e');
      final cached = prefs.getString(cacheKey);
      results = cached == null
          ? []
          : (jsonDecode(cached) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
    }
    final pendingEntries = await _loadPendingQueueEntries();
    final pendingCreates = pendingEntries.where((e) => (e['_op'] as String? ?? 'create') == 'create');
    final pendingUpdatesById = <String, Map<String, dynamic>>{
      for (final e in pendingEntries.where((e) => e['_op'] == 'update'))
        e['present_id'].toString(): e,
    };
    final pendingDeleteIds = pendingEntries
        .where((e) => e['_op'] == 'delete')
        .map((e) => e['present_id'].toString())
        .toSet();

    // 未同期の削除・更新をサーバーから取得した一覧にも反映する
    // （そうしないとオフライン中に削除/編集したはずのデータが元のまま表示され続けてしまう）。
    final merged = results
        .where((p) => !pendingDeleteIds.contains(p['present_id']?.toString()))
        .map((p) {
          final override = pendingUpdatesById[p['present_id']?.toString()];
          if (override == null) return p;
          return {...p, ...override, '_pendingSync': true};
        })
        .toList();

    return [
      ...pendingCreates.map((e) => {...e, '_pendingSync': true}),
      ...merged,
    ];
  }

  static Map<String, dynamic> _supabaseToPresent(Map<String, dynamic> event) {
    final useritem = event['useritem'] as Map<String, dynamic>? ?? {};
    final who = event['who'] as Map<String, dynamic>?;
    String _dbVal(String? v) => v == 'yes' ? 'yes' : v == 'no' ? 'no' : 'unknown';
    final conditions = {
      '個包装': _dbVal(useritem['useritem_individualwrapping'] as String?),
      '常温': _dbVal(useritem['useritem_roomtemperature'] as String?),
      'オンライン購入': _dbVal(useritem['useritem_online'] as String?),
      '洋酒': _dbVal(useritem['useritem_alcohol'] as String?),
    };
    return {
      'present_id': event['event_id'],
      'present_type': event['event_how'] == 'treat' ? 'received' : 'sent',
      'present_name': useritem['useritem_name'] ?? '',
      'present_brand': useritem['useritem_brand'] ?? '',
      'present_genre': useritem['useritem_category'] ?? '',
      // 金額は未入力(null)と0円を区別するため、ここでは既定値を与えない。
      'present_price': useritem['useritem_price'],
      'present_date': event['event_date'] ?? '',
      'present_who': who?['who_name'] ?? '',
      'present_who_id': who?['who_id']?.toString(),
      'present_reaction': event['event_reaction_rating'] ?? 0,
      'present_other_conditions': CommonWidgets.serializeConditionStates(conditions),
      'present_memo': useritem['useritem_memo'] ?? '',
      'present_imageurl': useritem['useritem_image'],
      'present_imageurl2': useritem['useritem_image2'],
      'present_imageurl3': useritem['useritem_image3'],
      'present_public': useritem['useritem_public'] ?? true,
      'present_public_status': useritem['useritem_public_status'] ?? 'private',
      'present_best_before': useritem['useritem_best_before'],
      'present_eaten': useritem['useritem_eaten'] ?? false,
      'present_return_done': useritem['useritem_return_done'] ?? false,
      'present_createdate': event['event_createdate'] ?? DateTime.now().toIso8601String(),
      '_event_id': event['event_id'],
      '_useritem_id': useritem['useritem_id'],
      '_who_id': who?['who_id'],
      '_item_id': useritem['item_id'],
      '_useritem_approved': useritem['useritem_approved'],
    };
  }

  Future<void> _savePresentToSupabase(Map<String, dynamic> data) async {
    final uid = AuthService.instance.userId!;
    final whoName = data['present_who'] as String? ?? '';
    String? whoId;
    if (whoName.isNotEmpty) {
      whoId = await AuthService.instance.getOrCreateWho(uid, whoName);
    }
    final condStates = CommonWidgets.parseConditionString(data['present_other_conditions'] as String?);
    final useritemResult = await supabase.from('useritem').insert({
      'user_id': uid,
      'useritem_name': data['present_name'] ?? '',
      'useritem_brand': data['present_brand'] ?? '',
      'useritem_category': data['present_genre'] ?? '',
      'useritem_price': data['present_price'],
      'useritem_roomtemperature': condStates['常温'] == 'unknown' ? null : condStates['常温'],
      'useritem_individualwrapping': condStates['個包装'] == 'unknown' ? null : condStates['個包装'],
      'useritem_online': condStates['オンライン購入'] == 'unknown' ? null : condStates['オンライン購入'],
      'useritem_alcohol': condStates['洋酒'] == 'unknown' ? null : condStates['洋酒'],
      'useritem_memo': data['present_memo'] ?? '',
      'useritem_URL': '',
      'useritem_image': data['present_imageurl'],
      'useritem_image2': data['present_imageurl2'],
      'useritem_image3': data['present_imageurl3'],
      'useritem_public': data['present_public'] ?? true,
      'useritem_public_status': data['present_public_status'] ?? 'private',
      'useritem_best_before': data['present_best_before'],
      'useritem_eaten': data['present_eaten'] ?? false,
      'useritem_return_done': data['present_return_done'] ?? false,
      'useritem_createdate': DateTime.now().toIso8601String(),
      'useritem_update': DateTime.now().toIso8601String(),
    }).select('useritem_id').single();
    await supabase.from('event').insert({
      'user_id': uid,
      'useritem_id': useritemResult['useritem_id'],
      'event_how': data['present_type'] == 'received' ? 'treat' : 'present',
      'event_reaction_rating': data['present_reaction'] ?? 0,
      'event_taste_rating': 0,
      'event_memo': data['present_memo'] ?? '',
      'who_id': whoId,
      'event_date': data['present_date'],
      'event_createdate': DateTime.now().toIso8601String(),
      'event_update': DateTime.now().toIso8601String(),
    });
  }

  Future<void> _updatePresentInSupabase(Map<String, dynamic> data) async {
    final uid = AuthService.instance.userId!;
    final eventId = data['_event_id'] ?? data['present_id'];
    final useritemId = data['_useritem_id'];
    if (eventId == null || useritemId == null) return;
    final whoName = data['present_who'] as String? ?? '';
    String? whoId;
    if (whoName.isNotEmpty) {
      whoId = await AuthService.instance.getOrCreateWho(uid, whoName);
    }
    final condStates2 = CommonWidgets.parseConditionString(data['present_other_conditions'] as String?);
    await supabase.from('useritem').update({
      'useritem_name': data['present_name'] ?? '',
      'useritem_brand': data['present_brand'] ?? '',
      'useritem_category': data['present_genre'] ?? '',
      'useritem_price': data['present_price'],
      'useritem_roomtemperature': condStates2['常温'] == 'unknown' ? null : condStates2['常温'],
      'useritem_individualwrapping': condStates2['個包装'] == 'unknown' ? null : condStates2['個包装'],
      'useritem_online': condStates2['オンライン購入'] == 'unknown' ? null : condStates2['オンライン購入'],
      'useritem_alcohol': condStates2['洋酒'] == 'unknown' ? null : condStates2['洋酒'],
      'useritem_memo': data['present_memo'] ?? '',
      'useritem_image': data['present_imageurl'],
      'useritem_image2': data['present_imageurl2'],
      'useritem_image3': data['present_imageurl3'],
      'useritem_public': data['present_public'] ?? true,
      'useritem_public_status': data['present_public_status'] ?? 'private',
      'useritem_best_before': data['present_best_before'],
      'useritem_eaten': data['present_eaten'] ?? false,
      'useritem_return_done': data['present_return_done'] ?? false,
      'useritem_update': DateTime.now().toIso8601String(),
    }).eq('useritem_id', useritemId).eq('user_id', uid);
    await supabase.from('event').update({
      'event_how': data['present_type'] == 'received' ? 'treat' : 'present',
      'event_reaction_rating': data['present_reaction'] ?? 0,
      'event_memo': data['present_memo'] ?? '',
      'who_id': whoId,
      'event_date': data['present_date'],
      'event_update': DateTime.now().toIso8601String(),
    }).eq('event_id', eventId).eq('user_id', uid);
  }

  // user_idでの絞り込みはRLSに加えたクライアント側の多重防御。
  // RLSの設定に不備があっても、このアプリ自身が他ユーザーの行を
  // 更新・削除できないようにする。
  Future<void> _deletePresentFromSupabase(String presentId) async {
    final uid = AuthService.instance.userId!;
    final eventData = await supabase
        .from('event')
        .select('useritem_id')
        .eq('event_id', presentId)
        .eq('user_id', uid)
        .maybeSingle();
    await supabase.from('event').delete().eq('event_id', presentId).eq('user_id', uid);
    if (eventData != null) {
      final useritemId = eventData['useritem_id'];
      if (useritemId != null) {
        final others = await supabase.from('event').select('event_id').eq('useritem_id', useritemId);
        if ((others as List).isEmpty) {
          await supabase.from('useritem').delete().eq('useritem_id', useritemId).eq('user_id', uid);
        }
      }
    }
  }

  /// 人物管理画面（個人詳細ページ）用。指定したwho_idに紐づく記録だけを取得する。
  /// 返り値のMapの形は_getAllPresentsFromSupabaseと同じなので、そのまま
  /// PresentFormWidgetのinitialPresentに渡して編集画面を開ける。
  Future<List<Map<String, dynamic>>> getPresentsForWho(String whoId) async {
    if (!AuthService.instance.isLoggedIn) {
      final all = await getAllPresents();
      final filtered = all
          .where((p) => (p['present_who'] as String?)?.trim() == whoId)
          .toList();
      filtered.sort((a, b) =>
          (b['present_date'] ?? '').toString().compareTo((a['present_date'] ?? '').toString()));
      return filtered;
    }
    final uid = AuthService.instance.userId!;
    final data = await supabase
        .from('event')
        .select('event_id, event_how, event_reaction_rating, event_date, event_memo, event_createdate, useritem(useritem_id, useritem_name, useritem_brand, useritem_category, useritem_price, useritem_roomtemperature, useritem_individualwrapping, useritem_online, useritem_alcohol, useritem_memo, useritem_image, useritem_image2, useritem_image3, useritem_public, useritem_public_status, useritem_best_before, useritem_eaten, useritem_return_done, item_id, useritem_approved), who(who_id, who_name)')
        .eq('user_id', uid)
        .eq('who_id', whoId)
        .order('event_date', ascending: false);
    return (data as List)
        .map((e) => _supabaseToPresent(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<String>> getWhoNamesFromSupabase() async {
    final uid = AuthService.instance.userId!;
    final data = await supabase
        .from('who')
        .select('who_name')
        .eq('user_id', uid)
        .order('who_name');
    return (data as List).map((e) => e['who_name'] as String).toList();
  }
}

class PresentList extends StatefulWidget {
  final PresentManagementService presentService;

  const PresentList({
    super.key,
    required this.presentService,
  });

  @override
  State<PresentList> createState() => _PresentListState();
}

class _PresentListState extends State<PresentList> {
  List<Map<String, dynamic>> _presentList = [];
  List<Map<String, dynamic>> _filteredList = [];
  SortOrder _currentSortOrder = SortOrder.registrationOrderNew;
  Map<String, bool> _filterWho = {};
  Map<String, bool> _filterReaction = {};
  Map<String, bool> _filterGenre = {};
  double _filterPriceMin = 0;
  double _filterPriceMax = Constants.maxPriceFilter;
  bool _isLoading = false;
  final currencyFormat = NumberFormat('#,###');
  Map<String, bool> _filterOtherCondition = {};
  bool _showSentPresents = true;
  bool _selectionMode = false;
  // 一覧末尾の飾り(機能7)は、スクロールしないと辿り着けないほどの件数が
  // ある時だけ表示する(home.dartのbuildTwoColumnCardGridと同じ方式)。
  bool _showEndFooter = false;
  Set<String> _selectedIds = {};
  Set<String> _duplicateIds = {};
  final List<Map<String, dynamic>> _pendingDeleteItems = [];
  int _deleteBatchGeneration = 0;
  List<String>? _brandDuplicatePair;
  static const String _ignoredDuplicateBrandPairsKey =
      'ignored_duplicate_brand_pairs';

  // 賞味期限の見守り(機能7)・お返しのリマインド(機能3)。Webではプッシュ通知の
  // 代わりに、起動時にここで一覧表示する(Settingで初期値オフ、オンの場合のみ)。
  bool _expiryNotifEnabled = false;
  bool _returnNotifEnabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitialData());
  }

  Future<void> _loadInitialData() async {
    await _loadTabState();
    await _loadPresentList();
    await _loadSortOrder();
    await _loadNotificationSettings();
  }

  Future<void> _loadNotificationSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _expiryNotifEnabled = prefs.getBool('expiry_notification_enabled') ?? false;
      _returnNotifEnabled = prefs.getBool('return_reminder_enabled') ?? false;
    });
  }

  List<Map<String, dynamic>> get _duePresentsForExpiry {
    final now = DateTime.now();
    return _presentList.where((p) {
      if (p['present_type'] != 'received') return false;
      if (p['present_eaten'] == true) return false;
      final bestBeforeStr = p['present_best_before'] as String?;
      if (bestBeforeStr == null) return false;
      final bestBefore = DateTime.tryParse(bestBeforeStr);
      if (bestBefore == null) return false;
      final days = DateTime(bestBefore.year, bestBefore.month, bestBefore.day)
          .difference(DateTime(now.year, now.month, now.day))
          .inDays;
      return days <= 3;
    }).toList();
  }

  List<Map<String, dynamic>> get _duePresentsForReturn {
    final now = DateTime.now();
    return _presentList.where((p) {
      if (p['present_type'] != 'received') return false;
      if (p['present_return_done'] == true) return false;
      final dateStr = p['present_date'] as String?;
      if (dateStr == null) return false;
      final date = DateTime.tryParse(dateStr);
      if (date == null) return false;
      return now.difference(date).inDays >= 14;
    }).toList();
  }

  Widget _buildNotificationBanner() {
    final expiryDue = _expiryNotifEnabled ? _duePresentsForExpiry : <Map<String, dynamic>>[];
    final returnDue = _returnNotifEnabled ? _duePresentsForReturn : <Map<String, dynamic>>[];
    if (expiryDue.isEmpty && returnDue.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (expiryDue.isNotEmpty)
            Text(
              '⏰ 賞味期限が近い記録が${expiryDue.length}件あります',
              style: const TextStyle(fontSize: 12, color: AppColors.blackDark),
            ),
          if (returnDue.isNotEmpty)
            Text(
              '🎁 お返しがまだの記録が${returnDue.length}件あります',
              style: const TextStyle(fontSize: 12, color: AppColors.blackDark),
            ),
        ],
      ),
    );
  }

  /// アプリ起動直後に無条件でログイン案内を出すのをやめ、ゲストが最初の
  /// 記録を保存した直後（＝アプリの価値を体験した直後）に1度だけ案内する
  /// ようにする。「今後表示しない」や既にログイン済みの場合は出さない。
  Future<void> _maybeShowLoginInviteAfterFirstSave() async {
    if (AuthService.instance.isLoggedIn) return;
    final prefs = await SharedPreferences.getInstance();
    final dismissed = prefs.getBool('login_popup_dismissed') ?? false;
    if (dismissed || !mounted) return;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (_) => const LoginPromptDialog(),
    );
    if (result == 'login' && mounted) {
      final loggedIn = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      if (loggedIn == true) await _loadPresentList();
    }
  }

  Future<void> _loadTabState() async {
    final prefs = await SharedPreferences.getInstance();
    final showSent = prefs.getBool('memo_show_sent') ?? true;
    if (mounted) setState(() => _showSentPresents = showSent);
  }

  Future<void> _saveTabState(bool showSent) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('memo_show_sent', showSent);
  }

  Future<void> _loadSortOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final savedOrderIndex = prefs.getInt('sortOrder');
    if (savedOrderIndex != null &&
        savedOrderIndex < SortOrder.values.length &&
        mounted) {
      setState(() {
        _currentSortOrder = SortOrder.values[savedOrderIndex];
      });
    }
  }

  Future<void> _loadPresentList() async {
    if (mounted) setState(() => _isLoading = true);
    try {
      _presentList = await widget.presentService.getAllPresents();
      // Undo猶予中（まだバックエンドには反映されていない）の削除対象は、
      // 他の操作（別の記録の保存・引っ張って更新等）による再読み込みで
      // 一覧に復活してしまわないよう除外する。復活すると、猶予時間経過後に
      // こっそり削除されてしまったり、「元に戻す」を押した際に二重に
      // 追加されてしまう不具合につながる。
      if (_pendingDeleteItems.isNotEmpty) {
        final pendingIds =
            _pendingDeleteItems.map((p) => p['present_id'].toString()).toSet();
        _presentList
            .removeWhere((p) => pendingIds.contains(p['present_id'].toString()));
      }
      _applyFiltersAndSort();
      await _checkForBrandDuplicates();
    } catch (e) {
      presentLogger.warning('読み込みに失敗しました: $e');
      if (mounted) {
        Utils.showSnackBar(context, '読み込みに失敗しました: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openFilterDialog() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => PresentFilterDialog(
        presentList: _presentList,
        currentFilterGenre: _filterGenre,
        currentFilterWho: _filterWho,
        currentFilterReaction: _filterReaction,
        currentFilterOtherCondition: _filterOtherCondition,
        currentPriceMin: _filterPriceMin,
        currentPriceMax: _filterPriceMax,
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _filterGenre = result['filterGenre'];
        _filterWho = result['filterWho'];
        _filterReaction = result['filterReaction'];
        _filterOtherCondition = result['filterOtherCondition'];
        _filterPriceMin = result['filterPriceMin'];
        _filterPriceMax = result['filterPriceMax'];
      });
      _applyFiltersAndSort();
    }
  }

  Future<void> _saveSortOrder(SortOrder order) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('sortOrder', order.index);
  }

  void _applyFiltersAndSort() {
    _filteredList = _presentList.where(_meetsFilterCriteria).toList();
    _filteredList.sort(_comparePresents);
    _computeDuplicateIds();
    // タブ切り替え・フィルター変更・並び替えなどで表示が変わった際、選択中の
    // 項目が画面から消えてしまうことがある。選択中のまま気づかず一括削除・
    // 一括ジャンル変更すると、見えていない（別タブ等の）記録を誤って
    // 操作してしまうため、表示されなくなった項目は選択から外す。
    if (_selectionMode) {
      final visibleIds =
          _filteredList.map((p) => p['present_id'].toString()).toSet();
      _selectedIds.removeWhere((id) => !visibleIds.contains(id));
      if (_selectedIds.isEmpty) _selectionMode = false;
    }
    if (mounted) setState(() {});
  }

  /// 同じ日・同じ相手・似た商品名（表記ゆれを吸収した上で一致）の記録が
  /// 複数あるものを「重複かもしれない記録」として検出する。贈った/貰った
  /// は別の出来事なので区別し、誤って警告してしまわないようにしている。
  void _computeDuplicateIds() {
    final groups = <String, List<String>>{};
    for (final p in _presentList) {
      final date = (p['present_date'] ?? '').toString();
      final who = (p['present_who'] as String? ?? '').trim();
      final name = Utils.normalizeString(p['present_name'] as String? ?? '');
      final type = (p['present_type'] ?? '').toString();
      if (date.isEmpty || name.isEmpty) continue;
      final key = '$type|$date|$who|$name';
      groups.putIfAbsent(key, () => []).add(p['present_id'].toString());
    }
    final dup = <String>{};
    for (final ids in groups.values) {
      if (ids.length >= 2) dup.addAll(ids);
    }
    _duplicateIds = dup;
  }

  /// ブランド名の表記ゆれ（例:「くろあめ」と「クロアメ」）の可能性がある
  /// 組を探し、まだ「違います」と答えていない最初の1組だけをバナーで提案する。
  /// 出現回数が多い方を統一先候補（variants[0]）として先に提示する。
  Future<void> _checkForBrandDuplicates() async {
    final groups = <String, Map<String, int>>{};
    for (final p in _presentList) {
      final brand = (p['present_brand'] as String?)?.trim() ?? '';
      if (brand.isEmpty) continue;
      final key = Utils.normalizeString(brand);
      final counts = groups.putIfAbsent(key, () => {});
      counts[brand] = (counts[brand] ?? 0) + 1;
    }
    for (final counts in groups.values) {
      if (counts.length < 2) continue;
      final variants = counts.keys.toList()
        ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
      final a = variants[0];
      final b = variants[1];
      final ignored = await _isBrandPairIgnored(a, b);
      if (!ignored) {
        if (mounted) setState(() => _brandDuplicatePair = [a, b]);
        return;
      }
    }
    if (mounted) setState(() => _brandDuplicatePair = null);
  }

  String _brandPairKey(String a, String b) {
    final sorted = [a, b]..sort();
    return '${sorted[0]}||${sorted[1]}';
  }

  Future<bool> _isBrandPairIgnored(String a, String b) async {
    final prefs = await SharedPreferences.getInstance();
    final ignored = prefs.getStringList(_ignoredDuplicateBrandPairsKey) ?? [];
    return ignored.contains(_brandPairKey(a, b));
  }

  Future<void> _dismissBrandDuplicateSuggestion() async {
    final pair = _brandDuplicatePair;
    if (pair == null) return;
    final prefs = await SharedPreferences.getInstance();
    final ignored = prefs.getStringList(_ignoredDuplicateBrandPairsKey) ?? [];
    final key = _brandPairKey(pair[0], pair[1]);
    if (!ignored.contains(key)) {
      ignored.add(key);
      await prefs.setStringList(_ignoredDuplicateBrandPairsKey, ignored);
    }
    // 他にも未確認の組があれば続けて提案する。
    await _checkForBrandDuplicates();
  }

  /// `variant`表記の`present_brand`を全て`canonical`に統一する。
  Future<void> _mergeBrandNames(String canonical, String variant) async {
    final targets = _presentList.where((p) =>
        ((p['present_brand'] as String?)?.trim() ?? '') == variant);
    var failCount = 0;
    for (final p in targets) {
      try {
        final updated = Map<String, dynamic>.from(p);
        updated['present_brand'] = canonical;
        await widget.presentService.updatePresent(updated);
      } catch (e) {
        failCount++;
        presentLogger.warning('ブランド名の統合に失敗しました: $e');
      }
    }
    if (!mounted) return;
    setState(() => _brandDuplicatePair = null);
    await _loadPresentList();
    if (!mounted) return;
    Utils.showSnackBar(
        context,
        failCount == 0
            ? 'ブランド名を「$canonical」に統一しました'
            : '一部の変更に失敗しました（$failCount件）');
  }

  Widget _buildBrandDuplicateBanner() {
    final pair = _brandDuplicatePair!;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFCC80)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ブランド名「${pair[0]}」と「${pair[1]}」の表記が混在しているようです。',
            style: const TextStyle(fontSize: 13, color: AppColors.blackLight),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => _mergeBrandNames(pair[0], pair[1]),
                child: Text('「${pair[0]}」に統一'),
              ),
              TextButton(
                onPressed: () => _mergeBrandNames(pair[1], pair[0]),
                child: Text('「${pair[1]}」に統一'),
              ),
              TextButton(
                onPressed: _dismissBrandDuplicateSuggestion,
                child: const Text('違います'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  int _comparePresents(Map<String, dynamic> a, Map<String, dynamic> b) {
    switch (_currentSortOrder) {
      case SortOrder.registrationOrderNew:
        return (b['present_createdate'] ?? '')
            .compareTo(a['present_createdate'] ?? '');
      case SortOrder.dateNew:
        return (b['present_date'] ?? '').compareTo(a['present_date'] ?? '');
      case SortOrder.dateOld:
        return (a['present_date'] ?? '').compareTo(b['present_date'] ?? '');
      case SortOrder.reactionHigh:
        return (b['present_reaction'] ?? 0)
            .compareTo(a['present_reaction'] ?? 0);
      case SortOrder.priceLow:
        return (a['present_price'] ?? 0).compareTo(b['present_price'] ?? 0);
      case SortOrder.priceHigh:
        return (b['present_price'] ?? 0).compareTo(a['present_price'] ?? 0);
      case SortOrder.brand:
        return (a['present_brand'] ?? '').compareTo(b['present_brand'] ?? '');
    }
  }

  bool _meetsFilterCriteria(Map<String, dynamic> present) {
    // 送った/貰ったフィルタリング
    final presentType = present['present_type'] ?? 'sent';
    if (_showSentPresents && presentType != 'sent') return false;
    if (!_showSentPresents && presentType != 'received') return false;

    // カテゴリーフィルタリング
    // （チップの「×」で解除すると値がfalseになるだけでキー自体は残るため、
    // isNotEmptyではなく「true=選択中のものが実際にあるか」で判定する。
    // でないと一度でも選んだフィルターを解除した後、何も選ばれていないのに
    // 絞り込みが効いたままになり一覧が空のままになってしまう）。
    final selectedGenres =
        _filterGenre.entries.where((e) => e.value).map((e) => e.key).toSet();
    if (selectedGenres.isNotEmpty &&
        !selectedGenres.contains(present['present_genre'])) {
      return false;
    }

    // 相手フィルタリング
    final selectedWho =
        _filterWho.entries.where((e) => e.value).map((e) => e.key).toSet();
    if (selectedWho.isNotEmpty &&
        !selectedWho.contains(present['present_who'])) {
      return false;
    }

    // 反応フィルタリング
    final selectedReactions = _filterReaction.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toSet();
    if (selectedReactions.isNotEmpty &&
        !selectedReactions.contains(present['present_reaction'].toString())) {
      return false;
    }

// その他条件フィルタリング（キー形式: "個包装:yes" など）
    final selectedOtherConditions = _filterOtherCondition.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();
    if (selectedOtherConditions.isNotEmpty) {
      final condStates = CommonWidgets.parseConditionString(present['present_other_conditions'] as String?);
      final matchesOtherCondition = selectedOtherConditions.any((condKey) {
        final parts = condKey.split(':');
        return parts.length == 2 && condStates[parts[0]] == parts[1];
      });
      if (!matchesOtherCondition) return false;
    }

    // 価格フィルタリング。価格フィルターが実際に有効な場合のみ、金額未入力
    // （null）の記録を除外する。フィルターが初期値（絞り込みなし）の場合は
    // 金額未入力の記録も常に表示する。
    final hasPriceFilterActive =
        _filterPriceMin > 0 || _filterPriceMax < Constants.maxPriceFilter;
    if (hasPriceFilterActive) {
      final presentPrice = present['present_price'] as int?;
      if (presentPrice == null ||
          presentPrice < _filterPriceMin ||
          presentPrice > _filterPriceMax) {
        return false;
      }
    }
    return true;
  }

  Widget _buildTypeToggle() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: CommonWidgets.buildTypeToggle(
        context: context,
        isFirstSelected: _showSentPresents,
        firstLabel: '贈った',
        firstIcon: Icons.card_giftcard,
        onFirstTap: () {
          if (!_showSentPresents) {
            setState(() => _showSentPresents = true);
            _saveTabState(true);
            _applyFiltersAndSort();
          }
        },
        secondLabel: '貰った',
        secondIcon: Icons.restaurant,
        onSecondTap: () {
          if (_showSentPresents) {
            setState(() => _showSentPresents = false);
            _saveTabState(false);
            _applyFiltersAndSort();
          }
        },
      ),
    );
  }

  Widget _buildFilterAndSortRow() {
    if (_presentList.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          // アクティブフィルターの横スクロール表示
          if (_hasActiveFilters())
            Expanded(child: _buildActiveFilters())
          else
            const Expanded(child: SizedBox()),
          // フィルター・ソートボタン行
          IconButton(
            icon: const Icon(
              Icons.filter_list_alt,
              color: AppColors.blackLight,
            ),
            tooltip: 'フィルタリング',
            onPressed: _openFilterDialog,
          ),
          PopupMenuButton<SortOrder>(
            icon: const Icon(
              Icons.sort,
              color: AppColors.blackLight,
            ),
            tooltip: '並び替え',
            onSelected: (value) async {
              setState(() => _currentSortOrder = value);
              await _saveSortOrder(value);
              _applyFiltersAndSort();
            },
            itemBuilder: (context) => [
              _buildSortMenuItem(SortOrder.registrationOrderNew, '登録日が新しい順'),
              _buildSortMenuItem(SortOrder.dateNew, '日付が新しい順'),
              _buildSortMenuItem(SortOrder.dateOld, '日付が古い順'),
              _buildSortMenuItem(SortOrder.reactionHigh, '反応が高い順'),
              _buildSortMenuItem(SortOrder.priceLow, '価格の安い順'),
              _buildSortMenuItem(SortOrder.priceHigh, '価格の高い順'),
              _buildSortMenuItem(SortOrder.brand, 'ブランド名順'),
            ],
          ),
        ],
      ),
    );
  }

  PopupMenuItem<SortOrder> _buildSortMenuItem(SortOrder value, String label) {
    return PopupMenuItem<SortOrder>(
      value: value,
      child: Row(
        children: [
          Icon(
            Icons.check,
            size: 16,
            color: _currentSortOrder == value
                ? Theme.of(context).primaryColor
                : Colors.transparent,
          ),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  bool _hasActiveFilters() {
    final hasGenreFilter = _filterGenre.values.any((selected) => selected);
    final hasWhoFilter = _filterWho.values.any((selected) => selected);
    final hasReactionFilter =
        _filterReaction.values.any((selected) => selected);
    final hasOtherConditionFilter =
        _filterOtherCondition.values.any((selected) => selected);
    final hasPriceFilter =
        _filterPriceMin > 0 || _filterPriceMax < Constants.maxPriceFilter;
    return hasGenreFilter ||
        hasWhoFilter ||
        hasReactionFilter ||
        hasOtherConditionFilter ||
        hasPriceFilter;
  }

  Widget _buildActiveFilters() {
    List<Widget> filterChips = [];

    // カテゴリーフィルター
    _filterGenre.forEach((genre, isSelected) {
      if (isSelected) {
        filterChips.add(_buildFilterChip(
          label: genre,
          onRemove: () {
            setState(() {
              _filterGenre[genre] = false;
            });
            _applyFiltersAndSort();
          },
        ));
      }
    });

    // 相手フィルター
    _filterWho.forEach((who, isSelected) {
      if (isSelected) {
        filterChips.add(_buildFilterChip(
          label: who,
          onRemove: () {
            setState(() {
              _filterWho[who] = false;
            });
            _applyFiltersAndSort();
          },
        ));
      }
    });

    // 反応フィルター
    _filterReaction.forEach((reaction, isSelected) {
      if (isSelected) {
        filterChips.add(_buildFilterChip(
          label: '★$reaction',
          onRemove: () {
            setState(() {
              _filterReaction[reaction] = false;
            });
            _applyFiltersAndSort();
          },
        ));
      }
    });

// その他条件フィルター（キー: "個包装:yes" など）
    _filterOtherCondition.forEach((condKey, isSelected) {
      if (isSelected) {
        final parts = condKey.split(':');
        final label = parts.length == 2
            ? (CommonWidgets.conditionLabels[parts[0]]?[parts[1]] ?? condKey)
            : condKey;
        filterChips.add(_buildFilterChip(
          label: label,
          onRemove: () {
            setState(() {
              _filterOtherCondition[condKey] = false;
            });
            _applyFiltersAndSort();
          },
        ));
      }
    });

    // 価格フィルター
    if (_filterPriceMin > 0 || _filterPriceMax < Constants.maxPriceFilter) {
      String priceLabel = '';
      if (_filterPriceMin > 0 && _filterPriceMax < Constants.maxPriceFilter) {
        priceLabel =
            '¥${NumberFormat('#,###').format(_filterPriceMin.toInt())} - ¥${NumberFormat('#,###').format(_filterPriceMax.toInt())}';
      } else if (_filterPriceMin > 0) {
        priceLabel =
            '¥${NumberFormat('#,###').format(_filterPriceMin.toInt())}以上';
      } else {
        priceLabel =
            '¥${NumberFormat('#,###').format(_filterPriceMax.toInt())}以下';
      }

      filterChips.add(_buildFilterChip(
        label: priceLabel,
        onRemove: () {
          setState(() {
            _filterPriceMin = 0;
            _filterPriceMax = Constants.maxPriceFilter;
          });
          _applyFiltersAndSort();
        },
      ));
    }

    return SizedBox(
      height: 32,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          ...filterChips.map((chip) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: chip,
              )),
        ],
      ),
    );
  }

  Widget _buildFilterChip(
      {required String label, required VoidCallback onRemove}) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.greyLight.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.greyLight),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.blackDark,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          GestureDetector(
            onTap: onRemove,
            child: Container(
              padding: const EdgeInsets.all(4),
              margin: const EdgeInsets.only(left: 4, right: 4),
              child: const Icon(
                Icons.close,
                size: 14,
                color: AppColors.blackLight,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresentItem(Map<String, dynamic> present) {
    final id = present['present_id'].toString();
    final selected = _selectedIds.contains(id);
    return GestureDetector(
      onTap: () {
        if (_selectionMode) {
          setState(() {
            if (selected) {
              _selectedIds.remove(id);
              if (_selectedIds.isEmpty) _selectionMode = false;
            } else {
              _selectedIds.add(id);
            }
          });
        } else {
          _navigateToEdit(present);
        }
      },
      onLongPress: () {
        if (!_selectionMode) {
          setState(() {
            _selectionMode = true;
            _selectedIds = {id};
          });
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: selected
              ? Border.all(color: Theme.of(context).primaryColor, width: 2)
              : null,
          boxShadow: const [
            BoxShadow(
              color: AppColors.shadowColor,
              spreadRadius: 0,
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(right: _selectionMode ? 32 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPresentHeader(present),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: _buildPresentImages(present),
                  ),
                  _buildExpiryBadge(present),
                  _buildPresentFooter(present),
                ],
              ),
            ),
            if (_selectionMode)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? Theme.of(context).primaryColor : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected
                          ? Theme.of(context).primaryColor
                          : AppColors.greyDark,
                    ),
                  ),
                  child: selected
                      ? const Icon(Icons.check, size: 15, color: Colors.white)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPresentImages(Map<String, dynamic> present) {
    final imageUrls = [
      present['present_imageurl'],
      present['present_imageurl2'],
      present['present_imageurl3'],
    ].whereType<String>().toList();

    final genre = present['present_genre'] as String?;
    final categories = (genre == null || genre.isEmpty)
        ? const <String?>[null]
        : genre.split(', ').where((s) => s.isNotEmpty).take(3).toList();

    return CardImageBand(
      imageUrls: imageUrls,
      categories: categories.isEmpty ? const [null] : categories,
      // 画像高さ=カラム内幅×0.38(aspectRatio=width/height=1/0.38)。
      aspectRatio: 1 / 0.38,
      imageBuilder: (context, url) =>
          CommonWidgets.buildImage(url, widget.presentService, fit: BoxFit.cover),
    );
  }

  Widget _buildPresentHeader(Map<String, dynamic> present) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: name + date
          Row(
            children: [
              Expanded(
                child: Text(
                  present['present_name'] ?? '',
                  style: const TextStyle(
                    fontFamily: 'NotoSerifJP',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (_duplicateIds.contains(present['present_id'].toString())) ...[
                const Tooltip(
                  message: '同じ日・同じ相手に似た記録があります',
                  child: Icon(Icons.content_copy, size: 13, color: Color(0xFFC9843E)),
                ),
                const SizedBox(width: 6),
              ],
              const Icon(Icons.calendar_month, size: 13, color: AppColors.blackLight),
              const SizedBox(width: 3),
              Text(
                (present['present_date'] as String? ?? '').replaceAll('-', '/'),
                style: const TextStyle(fontSize: 12, color: AppColors.blackLight),
              ),
              if (present['_pendingSync'] == true) ...[
                const SizedBox(width: 6),
                const Tooltip(
                  message: 'オフライン保存中（オンラインになると自動で同期されます）',
                  child: Icon(Icons.cloud_off, size: 13, color: AppColors.blackLight),
                ),
              ],
            ],
          ),
          const SizedBox(height: 3),
          // Row 2: brand + genre badge flush right
          Row(
            children: [
              const Icon(Icons.storefront, size: 13, color: AppColors.blackLight),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  present['present_brand'] ?? '',
                  style: const TextStyle(fontSize: 13, color: AppColors.blackLight),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (present['present_genre'] != null &&
                  present['present_genre'].toString().isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.greyDark, width: 1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    present['present_genre'],
                    style: const TextStyle(fontSize: 10, color: AppColors.blackLight),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          // Row 3: person avatar + name（タップで相手カルテへ）
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              final whoName = present['present_who'] as String? ?? '';
              if (whoName.isEmpty) return;
              final whoId = present['present_who_id'] as String? ?? whoName;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PersonDetailScreen(whoId: whoId, whoName: whoName),
                ),
              );
            },
            child: Row(
              children: [
                PersonAvatar(personName: present['present_who'] ?? '', radius: 9),
                const SizedBox(width: 4),
                Text(
                  present['present_who'] ?? '',
                  style: const TextStyle(fontSize: 13, color: AppColors.blackLight),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ],
            ),
          ),
          Builder(builder: (ctx) {
            final chips = CommonWidgets.buildConditionDisplayChips(ctx, present['present_other_conditions'] as String?);
            final hasChips = present['present_other_conditions'] != null &&
                CommonWidgets.parseConditionString(present['present_other_conditions'] as String?)
                    .values.any((v) => v != 'unknown');
            if (!hasChips) return const SizedBox.shrink();
            return Padding(padding: const EdgeInsets.only(top: 4), child: chips);
          }),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  // 賞味期限の見守り(機能7): 食べ終わっておらず、賞味期限が入力されている
  // 「貰った」記録に、残り日数を静かに(責める表現を使わず)表示する。
  Widget _buildExpiryBadge(Map<String, dynamic> present) {
    // 賞味期限のお知らせをオフにしている場合は、一覧バナーと同様にカード上の
    // 残り日数表示も出さない(オフにしたのに見え方が変わらないという不統一を
    // 解消するため)。
    if (!_expiryNotifEnabled) return const SizedBox.shrink();
    if (present['present_type'] != 'received') return const SizedBox.shrink();
    if (present['present_eaten'] == true) return const SizedBox.shrink();
    final bestBeforeStr = present['present_best_before'] as String?;
    if (bestBeforeStr == null) return const SizedBox.shrink();
    final bestBefore = DateTime.tryParse(bestBeforeStr);
    if (bestBefore == null) return const SizedBox.shrink();
    final today = DateTime.now();
    final days = DateTime(bestBefore.year, bestBefore.month, bestBefore.day)
        .difference(DateTime(today.year, today.month, today.day))
        .inDays;
    // 見た目がうるさくならないよう、近い場合(前後30日)のみ表示する。
    if (days.abs() > 30) return const SizedBox.shrink();
    final String label;
    if (days > 0) {
      label = '賞味期限まであと$days日';
    } else if (days == 0) {
      label = '賞味期限は今日までです';
    } else {
      label = '賞味期限を${-days}日過ぎています';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Row(
        children: [
          const Icon(Icons.schedule, size: 12, color: AppColors.blackLight),
          const SizedBox(width: 4),
          // 半透明(alpha<1)だと白背景に対してコントラスト比4.5:1を割り込む
          // ため、賞味期限の補助テキストは不透明のblackLightで表示する。
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.blackLight)),
        ],
      ),
    );
  }

  Widget _buildPresentFooter(Map<String, dynamic> present) {
    final price = present['present_price'] as int?;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Row(
        children: [
          buildStarRating(context, present['present_reaction'] ?? 0, size: 15),
          const Spacer(),
          if (price == null)
            const Text('金額未入力', style: TextStyle(fontSize: 12, color: AppColors.blackLight))
          else ...[
            const Icon(Icons.currency_yen, size: 16, color: AppColors.blackLight),
            const SizedBox(width: 2),
            Text(
              Utils.formatCurrency(price),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.blackDark),
            ),
            const SizedBox(width: 2),
            const Text('（税込）', style: TextStyle(fontSize: 10, color: AppColors.blackLight)),
          ],
        ],
      ),
    );
  }

  Future<void> _navigateToEdit(Map<String, dynamic> present) async {
    final result = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (context) => PresentFormWidget(
          initialPresent: present,
          presentService: widget.presentService,
        ),
      ),
    );
    if (result is Map && result['_pendingDelete'] == true) {
      _handlePendingDelete(result['present'] as Map<String, dynamic>);
      return;
    }
    if (result == true) {
      await _loadPresentList();
      if (mounted) {
        Utils.showSnackBar(context, '保存しました');
      }
    }
  }

  /// 削除の確定前に「元に戻す」付きのSnackBarを数秒表示し、その間にタップ
  /// されなければ実際の削除を実行する（Undo対応）。タップ中にこの画面が
  /// 破棄されて（タブ切り替え等）も、実際の削除自体は予定通り行われる
  /// （setStateやcontextを使わない処理のみ継続する）。
  void _handlePendingDelete(Map<String, dynamic> present) {
    if (!mounted) return;
    final presentId = present['present_id'].toString();
    _presentList.removeWhere((p) => p['present_id'].toString() == presentId);
    _applyFiltersAndSort();
    _queuePendingDelete([present]);
  }

  /// 数秒以内に連続して削除すると、後から表示したSnackBarが前のSnackBarを
  /// 上書きしてしまい、前の削除の「元に戻す」が押せなくなる問題があった。
  /// 未確定の削除を1つのバッチにまとめ、最新のSnackBarが全件分の「元に戻す」
  /// を担うようにすることで、常に直近のSnackBarから全てを取り消せるようにする。
  void _queuePendingDelete(List<Map<String, dynamic>> presents) {
    _pendingDeleteItems.addAll(presents);
    final myGeneration = ++_deleteBatchGeneration;
    const undoWindow = Duration(seconds: 4);

    final messenger = ScaffoldMessenger.of(context);
    // 連続して削除すると、前のバッチ用SnackBarがまだ表示中/表示待ちのまま
    // 新しいSnackBarが後ろに列を作ってしまい、何件も削除するとトーストが
    // 何十秒も消えないように見えていた。常に前のものを即時消去してから
    // 最新の合算件数のSnackBarだけを出す。
    messenger.hideCurrentSnackBar();
    // 注意: SnackBarAction付きのSnackBarは、このFlutterビルドではdurationによる
    // 自動消去タイマーが機能しない(action無しの単純なSnackBarは正しく消えるが、
    // actionを付けた途端、表示されたまま二度と自動では消えなくなる。
    // Playwrightで条件を1つずつ切り分けて確認済み)。Flutter/CanvasKit側の
    // 挙動に依存せず、下のFuture.delayed(undoWindow)側で明示的に
    // hideCurrentSnackBar()を呼んで強制的に閉じることで確実に4秒で消す。
    messenger.showSnackBar(
      SnackBar(
        content: Text('${_pendingDeleteItems.length}件削除しました'),
        duration: undoWindow,
        action: SnackBarAction(
          label: '元に戻す',
          onPressed: () {
            if (!mounted) return;
            _presentList.addAll(_pendingDeleteItems);
            _pendingDeleteItems.clear();
            _deleteBatchGeneration++;
            _applyFiltersAndSort();
          },
        ),
      ),
    );

    Future.delayed(undoWindow, () async {
      if (myGeneration != _deleteBatchGeneration) return;
      messenger.hideCurrentSnackBar();
      final toDelete = List<Map<String, dynamic>>.from(_pendingDeleteItems);
      _pendingDeleteItems.clear();
      var queuedOffline = false;
      for (final present in toDelete) {
        try {
          final wasQueuedOffline = await widget.presentService
              .deletePresent(present['present_id'].toString());
          if (wasQueuedOffline) queuedOffline = true;
        } catch (e) {
          presentLogger.warning('削除の確定に失敗しました: $e');
        }
      }
      if (queuedOffline && mounted) {
        Utils.showSnackBar(context, 'オフラインのため削除を保留しました。オンラインになると自動で反映されます。');
      }
    });
  }

  Widget _buildSelectionBar() {
    final hasSelection = _selectedIds.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.greyMedium)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${_selectedIds.length}件選択中',
              style: const TextStyle(fontSize: 13, color: AppColors.blackLight),
            ),
          ),
          TextButton.icon(
            onPressed: hasSelection ? _bulkChangeGenre : null,
            icon: const Icon(Icons.category_outlined, size: 18),
            label: const Text('ジャンル変更'),
          ),
          TextButton.icon(
            onPressed: hasSelection ? _bulkDelete : null,
            icon: const Icon(Icons.delete_outline,
                size: 18, color: AppColors.errorColor),
            label:
                const Text('削除', style: TextStyle(color: AppColors.errorColor)),
          ),
        ],
      ),
    );
  }

  /// 選択中の記録をまとめて削除する。単体削除と同じく即座には確定せず、
  /// 一覧から楽観的に非表示にした上で「元に戻す」付きのSnackBarを数秒
  /// 表示し、その間にタップされなければ実際の削除を実行する。
  Future<void> _bulkDelete() async {
    final ids = Set<String>.from(_selectedIds);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${ids.length}件を削除しますか？'),
        content: const Text('この操作は元に戻せません（削除後、数秒以内なら取り消せます）。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('削除する'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final removed = _presentList
        .where((p) => ids.contains(p['present_id'].toString()))
        .toList();
    _presentList.removeWhere((p) => ids.contains(p['present_id'].toString()));
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
    _applyFiltersAndSort();
    _queuePendingDelete(removed);
  }

  /// 選択中の記録のジャンルをまとめて1つに変更する。
  Future<void> _bulkChangeGenre() async {
    const genres = ['クッキー', 'ショコラ', '和菓子', '焼き菓子', 'ゼリー・プリン', 'その他'];
    final selectedGenre = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('${_selectedIds.length}件のジャンルを変更'),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: genres
              .map((g) => ActionChip(
                    label: Text(g),
                    onPressed: () => Navigator.pop(ctx, g),
                  ))
              .toList(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('キャンセル')),
        ],
      ),
    );
    if (selectedGenre == null || !mounted) return;

    final ids = Set<String>.from(_selectedIds);
    final targets =
        _presentList.where((p) => ids.contains(p['present_id'].toString()));
    var failCount = 0;
    for (final p in targets) {
      try {
        final updated = Map<String, dynamic>.from(p);
        updated['present_genre'] = selectedGenre;
        await widget.presentService.updatePresent(updated);
      } catch (e) {
        failCount++;
        presentLogger.warning('一括ジャンル変更に失敗しました: $e');
      }
    }
    if (!mounted) return;
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
    await _loadPresentList();
    if (!mounted) return;
    Utils.showSnackBar(context,
        failCount == 0 ? 'ジャンルを変更しました' : '一部の変更に失敗しました（$failCount件）');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68.0,
        automaticallyImplyLeading: false,
        // スクロールした時だけ影を付け、ヘッダーとスクロール中の本体との
        // 境目を分かりやすくする(「ここまでがヘッダーとわかるように」との指摘)。
        scrolledUnderElevation: 6,
        shadowColor: AppColors.headerScrollShadowColor,
        // レース帯と見出し行を縦に並べて自前で描画する。titleやactionsに
        // 任せるとtoolbarHeight全体の中央に配置されてしまい間隔を
        // 制御できないため。
        flexibleSpace: Column(
          children: [
            const LaceBand(height: 40),
            const SizedBox(height: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _selectionMode
                            ? '${_selectedIds.length}件選択中'
                            : (_showSentPresents ? '贈ったお菓子' : '貰ったお菓子'),
                        style: Theme.of(context)
                            .appBarTheme
                            .titleTextStyle
                            ?.copyWith(fontSize: 18),
                      ),
                    ),
                    if (_filteredList.isNotEmpty)
                      IconButton(
                        icon: Icon(_selectionMode ? Icons.close : Icons.checklist,
                            color: AppColors.blackDark),
                        tooltip: _selectionMode ? '選択を終了' : 'まとめて操作',
                        onPressed: () {
                          setState(() {
                            _selectionMode = !_selectionMode;
                            _selectedIds.clear();
                          });
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildTypeToggle(),
          _buildNotificationBanner(),
          _buildFilterAndSortRow(),
          if (_brandDuplicatePair != null) _buildBrandDuplicateBanner(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadPresentList,
                    child: _filteredList.isEmpty
                        ? ListView(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 80),
                                child: Text(
                                  _hasActiveFilters()
                                      ? '絞り込み条件に合う記録が見つかりませんでした'
                                      : '右下の＋ボタンから登録してください',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 16),
                                ),
                              ),
                            ],
                          )
                        : NotificationListener<ScrollMetricsNotification>(
                            onNotification: (notification) {
                              final canScroll =
                                  notification.metrics.maxScrollExtent > 0;
                              if (canScroll != _showEndFooter) {
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  if (mounted) {
                                    setState(() => _showEndFooter = canScroll);
                                  }
                                });
                              }
                              return false;
                            },
                            child: ListView.builder(
                              // FloatingActionButton(右下)にカード本文が隠れない
                              // よう、下部に最低96pxの余白を確保する。
                              padding: const EdgeInsets.only(bottom: 96),
                              itemCount: (AdUtils.adsEnabled
                                      ? AdUtils.calculateListItemCount(
                                          _filteredList.length)
                                      : _filteredList.length) +
                                  1,
                              itemBuilder: (context, index) {
                                final baseCount = AdUtils.adsEnabled
                                    ? AdUtils.calculateListItemCount(
                                        _filteredList.length)
                                    : _filteredList.length;
                                if (index == baseCount) {
                                  return _showEndFooter
                                      ? const EndOfListFooter()
                                      : const SizedBox.shrink();
                                }
                                if (AdUtils.adsEnabled &&
                                    AdUtils.shouldShowAdAt(index)) {
                                  return AdUtils.buildAdBanner();
                                }
                                final itemIndex = AdUtils.adsEnabled
                                    ? AdUtils.getActualItemIndex(index)
                                    : index;
                                if (itemIndex >= _filteredList.length) {
                                  return const SizedBox.shrink();
                                }
                                return _buildPresentItem(_filteredList[itemIndex]);
                              },
                            ),
                          ),
                  ),
          ),
          if (_selectionMode) _buildSelectionBar(),
        ],
      ),
      floatingActionButton: _selectionMode ? null : FloatingActionButton(
        foregroundColor: Colors.white,
        onPressed: () async {
          final wasFirstEverRecord = _presentList.isEmpty;
          final result = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (context) => PresentFormWidget(
                presentService: widget.presentService,
                initialType: _showSentPresents ? 'sent' : 'received',
              ),
            ),
          );
          if (result == true) {
            await _loadPresentList();
            if (mounted) {
              Utils.showSnackBar(context, '保存しました');
            }
            if (wasFirstEverRecord) {
              await _maybeShowLoginInviteAfterFirstSave();
            }
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

class PresentFilterDialog extends StatefulWidget {
  final List<Map<String, dynamic>> presentList;
  final Map<String, bool> currentFilterGenre;
  final Map<String, bool> currentFilterWho;
  final Map<String, bool> currentFilterReaction;
  final Map<String, bool> currentFilterOtherCondition;
  final double currentPriceMin;
  final double currentPriceMax;

  const PresentFilterDialog({
    super.key,
    required this.presentList,
    required this.currentFilterGenre,
    required this.currentFilterWho,
    required this.currentFilterReaction,
    required this.currentFilterOtherCondition,
    required this.currentPriceMin,
    required this.currentPriceMax,
  });

  @override
  State<PresentFilterDialog> createState() => _PresentFilterDialogState();
}

class _PresentFilterDialogState extends State<PresentFilterDialog> {
  late Map<String, bool> _tempFilterGenre;
  late Map<String, bool> _tempFilterWho;
  late Map<String, bool> _tempFilterReaction;
  late Map<String, bool> _tempFilterOtherCondition;
  late RangeValues _tempFilterPriceRange;
  Set<String> _selectedGenres = {};

  @override
  void initState() {
    super.initState();
    _tempFilterGenre = Map.from(widget.currentFilterGenre);
    _tempFilterWho = Map.from(widget.currentFilterWho);
    _tempFilterReaction = Map.from(widget.currentFilterReaction);
    _tempFilterOtherCondition = Map.from(widget.currentFilterOtherCondition);
    _tempFilterPriceRange =
        RangeValues(widget.currentPriceMin, widget.currentPriceMax);
    _selectedGenres = Set.from(
        _tempFilterGenre.keys.where((key) => _tempFilterGenre[key] == true));
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 700),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ヘッダー部分
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'フィルタリング',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).primaryColor,
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        child: const Icon(
                          Icons.close,
                          color: Colors.black54,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.greyLight),
            // コンテンツ部分
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildGenreSelector(),
                    const SizedBox(height: 16),
                    _buildOtherConditionSelector(),
                    const SizedBox(height: 16),
                    _buildPriceFilter(),
                    const SizedBox(height: 16),
                    _buildWhoFilter(),
                    const SizedBox(height: 16),
                    _buildReactionFilter(),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: AppColors.greyLight),
            // ボタン部分
            Container(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: const Text(
                          'キャンセル',
                          style: TextStyle(
                            color: AppColors.blackLight,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Material(
                    color: Theme.of(context).primaryColor,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        Navigator.of(context).pop({
                          'filterGenre': _tempFilterGenre,
                          'filterWho': _tempFilterWho,
                          'filterReaction': _tempFilterReaction,
                          'filterOtherCondition': _tempFilterOtherCondition,
                          'filterPriceMin': _tempFilterPriceRange.start
                              .clamp(0, Constants.maxPriceFilter),
                          'filterPriceMax': _tempFilterPriceRange.end
                              .clamp(0, Constants.maxPriceFilter),
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        child: const Text(
                          '適用',
                          style: TextStyle(
                              fontWeight: FontWeight.w600, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGenreSelector() {
    return CommonWidgets.buildGenreSelector(
      context: context,
      selectedGenres: _selectedGenres,
      onSelectionChanged: (newSelection) {
        setState(() {
          _selectedGenres = newSelection;
          // フィルター用の Map も更新
          _tempFilterGenre.clear();
          for (String genre in newSelection) {
            _tempFilterGenre[genre] = true;
          }
        });
      },
      multiSelect: true, // 複数選択可能
    );
  }

  Widget _buildOtherConditionSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('その他', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.blackLight)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: CommonWidgets.conditionKeys.expand((key) {
            return ['yes', 'no'].map((state) {
              final filterKey = '$key:$state';
              final isSelected = _tempFilterOtherCondition[filterKey] ?? false;
              final label = CommonWidgets.conditionLabels[key]?[state] ?? key;
              final primary = Theme.of(context).primaryColor;
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() {
                    _tempFilterOtherCondition[filterKey] = !isSelected;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white : AppColors.greyLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected ? primary : AppColors.greyDark,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          child: isSelected ? Icon(Icons.check, size: 11, color: primary) : null,
                        ),
                        Text(label, style: TextStyle(fontSize: 11, color: isSelected ? AppColors.blackDark : AppColors.blackLight)),
                      ],
                    ),
                  ),
                ),
              );
            });
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildWhoFilter() {
    final uniqueWhoList = widget.presentList
        .map((p) => p['present_who'] as String?)
        .where((who) => who != null && who.isNotEmpty)
        .toSet()
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '相手',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.blackLight,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: uniqueWhoList.map((who) {
            final isSelected = _tempFilterWho[who.toString()] ?? false;
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => setState(
                    () => _tempFilterWho[who.toString()] = !isSelected),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : AppColors.greyLight,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : AppColors.greyLight,
                      width: 1,
                    ),
                  ),
                  child: Text(
                    who.toString(),
                    style: TextStyle(
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : AppColors.blackLight,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.normal,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildReactionFilter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Text(
              '反応',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.blackLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          children: List.generate(5, (i) {
            final rating = i + 1;
            final isSelected = _tempFilterReaction[rating.toString()] ?? true;
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(
                    () => _tempFilterReaction[rating.toString()] = !isSelected),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : AppColors.greyLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color:
                          isSelected ? AppColors.greyDark : AppColors.greyLight,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...List.generate(
                        rating,
                        (index) => Icon(
                          Icons.star_rounded,
                          color: isSelected
                              ? AppColors.starColor
                              : AppColors.greyDark,
                          size: 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildPriceFilter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '金額範囲',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.blackLight,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.greyLight.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.greyLight.withValues(alpha: 0.5)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.greyMedium),
                    ),
                    child: Text(
                      _tempFilterPriceRange.start == 0
                          ? '指定しない'
                          : '¥${_tempFilterPriceRange.start.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.blackLight,
                      ),
                    ),
                  ),
                  const Text(
                    '〜',
                    style: TextStyle(color: AppColors.blackLight, fontSize: 16),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.greyMedium),
                    ),
                    child: Text(
                      _tempFilterPriceRange.end >= 20000
                          ? '指定しない'
                          : '¥${_tempFilterPriceRange.end.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.blackLight,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SliderTheme(
                data: SliderThemeData(
                  activeTrackColor: Theme.of(context).primaryColor,
                  thumbColor: Theme.of(context).primaryColor,
                  overlayColor: Theme.of(context).primaryColor.withValues(alpha: 0.2),
                  inactiveTrackColor: AppColors.greyLight,
                  trackHeight: 4,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 8),
                ),
                child: RangeSlider(
                  min: 0,
                  max: 20000,
                  divisions: 20,
                  values: RangeValues(
                    _tempFilterPriceRange.start.clamp(0, 20000),
                    _tempFilterPriceRange.end.clamp(0, 20000),
                  ),
                  onChanged: (values) =>
                      setState(() => _tempFilterPriceRange = values),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class PresentFormWidget extends StatefulWidget {
  final Map<String, dynamic>? initialPresent;
  final PresentManagementService presentService;
  final String initialType;
  // 商品詳細画面の「このお菓子を記録する」ボタンから遷移した際、item_*形式の
  // 商品データ(item_name/brand_name/item_category/item_price10percent/
  // item_imageurl1)を渡して新規フォームの初期値として引き継ぐ。
  // initialPresent(既存記録の編集)とは異なり、これは新規作成のままにする
  // (削除ボタンを出さない・保存時はinsertになる)ため別パラメータにしている。
  final Map<String, dynamic>? prefillFromItem;

  const PresentFormWidget({
    super.key,
    this.initialPresent,
    required this.presentService,
    this.initialType = 'sent',
    this.prefillFromItem,
  });

  @override
  State<PresentFormWidget> createState() => _PresentFormWidgetState();
}

/// 重複警告(機能2)1件分。同一商品/同一ブランドの過去の贈答、または
/// 相手カルテ由来の注意(アレルギー・お酒不可)のいずれか。
class _DuplicateWarning {
  final bool isStrong;
  final String message;
  final DateTime? date;
  final bool isKarteCaution;
  final Map<String, dynamic>? matchedPresent;

  const _DuplicateWarning({
    required this.isStrong,
    required this.message,
    required this.date,
    this.isKarteCaution = false,
    this.matchedPresent,
  });
}

class _PresentFormWidgetState extends State<PresentFormWidget> {
  final _formKey = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  DateTime? _selectedDate;
  Set<String> _selectedGenres = {};
  Map<String, String> _conditionStates = {for (final k in CommonWidgets.conditionKeys) k: 'unknown'};
  int _presentReaction = 0;
  List<XFile> _pickedFiles = [];
  List<Uint8List> _webImages = [];
  List<String> _existingImageUrls = [];
  int _remainingChars = Constants.memoMaxLength;
  late String _presentType;
  List<String> _allWhoNames = [];
  bool _showWhoSuggestions = false;
  int? _whoIconIndex;
  final _whoFieldController = TextEditingController();
  final _whoFocusNode = FocusNode();
  final _nameFocusNode = FocusNode();
  final _brandFocusNode = FocusNode();
  Map<String, dynamic>? _linkedItem;
  bool _showApprovalPrompt = false;
  // 初期値は非公開。ユーザーが明示的にオンにした場合のみ公開対象になる。
  bool _isPublic = false;
  // Searchへの実際の掲載状態。private=非公開 / approved=公開中。
  // 事前審査は行わないため、_isPublicをオンにした時点でapprovedになる
  // (多くの通報を受けた写真はDB側のビューで自動的に除外される)。
  String _publicStatus = 'private';
  bool _isSaving = false;
  late String _initialSnapshot;
  List<String> _recentBrands = [];

  // 賞味期限の見守り(機能7)・お返しの目安と時期(機能3)。
  DateTime? _bestBeforeDate;
  bool _isEaten = false;
  bool _isReturnDone = false;

  // 重複警告(機能2): 過去に同じ相手へ贈った記録(「贈った」のみが対象)。
  List<Map<String, dynamic>> _sentPresents = [];
  // 現在入力中の相手のカルテ(お酒可否・アレルギー)。該当する人物が
  // 見つからない(新規の名前等)場合はnull。
  Map<String, dynamic>? _whoKarte;
  String? _whoKarteLookupName;

  @override
  void initState() {
    super.initState();
    _initializeForm();
    _initialSnapshot = _formSnapshot();
    _loadAllWhoNames();
    _loadRecentBrands();
    _loadLinkedItemIfNeeded();
    _loadSentPresentsForDuplicateCheck();
    _whoFocusNode.addListener(() {
      if (_whoFocusNode.hasFocus) {
        setState(() => _showWhoSuggestions = true);
      } else {
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted) setState(() => _showWhoSuggestions = false);
        });
      }
    });
    _whoFieldController.addListener(_onWhoOrItemChanged);
    _controllers['present_name']!.addListener(_onWhoOrItemChanged);
    _controllers['present_brand']!.addListener(_onWhoOrItemChanged);
    // 初期表示時点(編集時など、既に相手・商品が入っている場合)にも反映する。
    WidgetsBinding.instance.addPostFrameCallback((_) => _onWhoOrItemChanged());
  }

  /// 重複警告(機能2)のため、自分の「贈った」記録を一度だけ読み込む。
  Future<void> _loadSentPresentsForDuplicateCheck() async {
    try {
      final all = await widget.presentService.getAllPresents();
      if (!mounted) return;
      setState(() {
        _sentPresents = all.where((p) => p['present_type'] == 'sent').toList();
      });
    } catch (_) {
      // 失敗しても警告機能が使えないだけで、記録自体はできるようにする。
    }
  }

  void _onWhoOrItemChanged() {
    setState(() {}); // 重複警告バナーを再計算させる
    _lookupWhoKarte();
  }

  Future<void> _lookupWhoKarte() async {
    final name = _whoFieldController.text.trim();
    if (name.isEmpty) {
      if (mounted) setState(() {
        _whoKarte = null;
        _whoKarteLookupName = null;
      });
      return;
    }
    if (name == _whoKarteLookupName) return;
    _whoKarteLookupName = name;
    try {
      final whoId = widget.initialPresent?['present_who_id'] as String? ??
          await PersonService.instance.findWhoIdByName(name);
      final person = whoId == null ? null : await PersonService.instance.getPerson(whoId);
      if (!mounted || name != _whoFieldController.text.trim()) return;
      setState(() => _whoKarte = person);
    } catch (_) {
      // カルテが引けなくても記録自体はできるようにする。
    }
  }

  /// 重複警告(機能2)の判定結果。強い警告(同一商品名)・弱い注意(同一ブランド)・
  /// カルテ由来の注意(アレルギー・お酒不可)をまとめて返す。
  List<_DuplicateWarning> _computeDuplicateWarnings() {
    // 「贈った」記録を作成/編集している場合のみ警告する(これから贈ろうと
    // している相手への注意のため、「貰った」記録では意味がない)。
    if (_presentType != 'sent') return const [];
    // 表記ゆれ(全角/半角・ひらがな/カタカナ・区切り記号・前後の空白等)で
    // 一致判定を取りこぼさないよう、既存の正規化関数(Utils.normalizeString)
    // を名前・ブランド・相手の比較すべてに使う(以前は単純な.trim()==だけ
    // だったため、名前検索ダイアログ経由で選んだ表記と手入力の表記が
    // 微妙に違うだけで警告が出ない不具合があった)。
    final whoName = Utils.normalizeString(_whoFieldController.text);
    final presentName = Utils.normalizeString(_controllers['present_name']!.text);
    final brandName = Utils.normalizeString(_controllers['present_brand']!.text);
    if (whoName.isEmpty || (presentName.isEmpty && brandName.isEmpty)) {
      return const [];
    }
    final selfId = widget.initialPresent?['present_id'];
    final warnings = <_DuplicateWarning>[];
    final now = DateTime.now();
    // 「1年以内」の贈答のみを重複候補とする(大分昔の記録まで毎回警告される
    // と煩わしいため)。日付が無い記録は対象外。
    const duplicateWindow = Duration(days: 365);

    for (final p in _sentPresents) {
      if (p['present_id'] == selfId) continue;
      if (Utils.normalizeString(p['present_who'] as String? ?? '') != whoName) {
        continue;
      }
      final date = DateTime.tryParse(p['present_date'] as String? ?? '');
      if (date == null || now.difference(date) > duplicateWindow) continue;
      final pName = Utils.normalizeString(p['present_name'] as String? ?? '');
      final pBrand = Utils.normalizeString(p['present_brand'] as String? ?? '');
      if (presentName.isNotEmpty && pName == presentName) {
        warnings.add(_DuplicateWarning(
          isStrong: true,
          message: '同じ商品を贈っています',
          date: date,
          matchedPresent: p,
        ));
      } else if (brandName.isNotEmpty && pBrand == brandName) {
        warnings.add(_DuplicateWarning(
          isStrong: false,
          message: '同じブランドのお菓子を贈っています',
          date: date,
          matchedPresent: p,
        ));
      }
    }
    // 新しい記録を優先して表示する(同種の警告が複数あっても代表1件のみ)。
    warnings.sort((a, b) {
      if (a.date == null) return 1;
      if (b.date == null) return -1;
      return b.date!.compareTo(a.date!);
    });
    final deduped = <_DuplicateWarning>[];
    for (final w in warnings) {
      if (deduped.any((d) => d.isStrong == w.isStrong)) continue;
      deduped.add(w);
    }

    final karte = _whoKarte;
    if (karte != null) {
      final alcoholOk = karte['who_alcohol_ok'] as String?;
      if (alcoholOk == 'no') {
        deduped.add(const _DuplicateWarning(
          isStrong: true,
          message: 'この相手はお酒が不可と登録されています',
          date: null,
          isKarteCaution: true,
        ));
      }
      final allergy = karte['who_allergy'] as String?;
      if (allergy != null && allergy.isNotEmpty) {
        deduped.add(_DuplicateWarning(
          isStrong: true,
          message: 'アレルギー登録があります: $allergy',
          date: null,
          isKarteCaution: true,
        ));
      }
    }
    return deduped;
  }

  Widget _buildDuplicateWarningBanner() {
    final warnings = _computeDuplicateWarnings();
    if (warnings.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: warnings.map((w) {
          final now = DateTime.now();
          final isRecent = w.date != null &&
              now.difference(w.date!).inDays <= 365;
          final color = w.isKarteCaution
              ? AppColors.errorColor
              : (w.isStrong ? AppColors.errorColor : AppColors.blackLight);
          final text = w.isKarteCaution
              ? w.message
              : (w.date == null
                  ? 'この相手には${w.message}'
                  : 'この相手には${w.date!.year}年${w.date!.month}月に${w.message}');
          final content = Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isRecent || w.isKarteCaution ? 0.1 : 0.05),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  color: color.withValues(alpha: isRecent || w.isKarteCaution ? 0.4 : 0.2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 16, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(text, style: TextStyle(fontSize: 12, color: color)),
                ),
                if (w.matchedPresent != null)
                  Icon(Icons.chevron_right, size: 16, color: color),
              ],
            ),
          );
          if (w.matchedPresent == null) return content;
          return GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PresentFormWidget(
                  initialPresent: w.matchedPresent,
                  presentService: widget.presentService,
                ),
              ),
            ),
            child: content,
          );
        }).toList(),
      ),
    );
  }

  Future<void> _loadAllWhoNames() async {
    if (AuthService.instance.isLoggedIn) {
      try {
        final names = await widget.presentService.getWhoNamesFromSupabase();
        if (mounted) setState(() => _allWhoNames = names);
      } catch (_) {}
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final presentList = prefs.getStringList(Constants.presentListKey) ?? [];
    final names = <String>{};
    for (final item in presentList) {
      final data = Map<String, dynamic>.from(jsonDecode(item));
      final who = data['present_who'] as String?;
      if (who != null && who.isNotEmpty) names.add(who);
    }
    if (mounted) setState(() => _allWhoNames = names.toList()..sort());
  }

  /// ブランド・会社名の入力欄に出す「最近使った」候補。毎回手入力し直さず
  /// 済むよう、自分の過去の記録から登録日時が新しい順に重複なしで最大3件
  /// 取り出す（新規にローカルへ別途記録を溜めるのではなく、既存の記録
  /// そのものから毎回導出するため、記録を編集・削除しても自動的に追従する）。
  Future<void> _loadRecentBrands() async {
    try {
      final presents = await widget.presentService.getAllPresents();
      presents.sort((a, b) => (b['present_createdate'] ?? '')
          .toString()
          .compareTo((a['present_createdate'] ?? '').toString()));
      final seen = <String>{};
      final recents = <String>[];
      for (final p in presents) {
        final brand = (p['present_brand'] as String?)?.trim() ?? '';
        if (brand.isEmpty || seen.contains(brand)) continue;
        seen.add(brand);
        recents.add(brand);
        if (recents.length >= 3) break;
      }
      if (mounted) setState(() => _recentBrands = recents);
    } catch (_) {
      // 候補が取得できなくても入力自体には支障がないため、静かに諦める。
    }
  }

  Widget _buildRecentBrandChips() {
    final current = _controllers['present_brand']!.text.trim();
    final chips = _recentBrands.where((b) => b != current).toList();
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              '最近使った:',
              style: TextStyle(fontSize: 12, color: AppColors.blackLight),
            ),
          ),
          for (final brand in chips)
            ActionChip(
              label: Text(brand, style: const TextStyle(fontSize: 12)),
              backgroundColor: AppColors.greyLight,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onPressed: () {
                setState(() {
                  _controllers['present_brand']!.text = brand;
                });
              },
            ),
        ],
      ),
    );
  }

  // 管理者が昇格作業でこのuseritemにitem_idを紐づけ、まだユーザーが
  // 確認(yes/no)していない場合、確認カードを表示するために該当itemを読み込む。
  Future<void> _loadLinkedItemIfNeeded() async {
    final itemId = widget.initialPresent?['_item_id'];
    final approved = widget.initialPresent?['_useritem_approved'];
    if (itemId == null || approved != null) return;
    try {
      final data = await supabase.from('item').select().eq('item_id', itemId).maybeSingle();
      if (mounted && data != null) {
        setState(() {
          _linkedItem = data;
          _showApprovalPrompt = true;
        });
      }
    } catch (_) {}
  }

  Future<void> _respondToApproval(bool approved) async {
    final useritemId = widget.initialPresent?['_useritem_id'];
    if (useritemId == null) return;
    try {
      final uid = AuthService.instance.userId!;
      await supabase
          .from('useritem')
          .update({'useritem_approved': approved})
          .eq('useritem_id', useritemId)
          .eq('user_id', uid);
      if (mounted) setState(() => _showApprovalPrompt = false);
    } catch (_) {
      if (mounted) {
        Utils.showSnackBar(context, '通信エラーのため反映できませんでした。もう一度お試しください。');
      }
    }
  }

  Widget _buildApprovalPrompt() {
    if (!_showApprovalPrompt || _linkedItem == null) return const SizedBox.shrink();
    final imageUrl = _linkedItem!['item_imageurl1'] as String?;
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.greyLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).primaryColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (imageUrl != null && imageUrl.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(imageUrl, width: 56, height: 56, fit: BoxFit.cover),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('このお菓子じゃない？',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.blackDark)),
                    const SizedBox(height: 4),
                    Text(_linkedItem!['item_name'] as String? ?? '',
                        style: const TextStyle(fontSize: 13, color: AppColors.blackDark)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '「はい」にすると公式情報に紐づけられます',
            style: TextStyle(fontSize: 11, color: AppColors.blackLight),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _respondToApproval(false),
                  child: const Text('いいえ'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _respondToApproval(true),
                  child: const Text('はい'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _initializeForm() {
    _presentType = widget.initialPresent?['present_type'] ?? widget.initialType;

    final fields = [
      'present_name',
      'present_brand',
      'present_price',
      'present_memo'
    ];

    for (final field in fields) {
      String value = widget.initialPresent?[field]?.toString() ?? '';
      if (field == 'present_price') {
        value = Utils.formatCurrency(widget.initialPresent?[field]);
      }
      _controllers[field] = TextEditingController(text: value);
    }
    // 編集時、メモ欄の残り文字数が初期表示のまま(200文字固定)になって
    // しまっていたのを、既に入っている文字数を反映するよう修正。
    _remainingChars = Constants.memoMaxLength -
        _controllers['present_memo']!.text.characters.length;

    final initialWho = widget.initialPresent?['present_who']?.toString() ?? '';
    _whoFieldController.text = initialWho;
    if (initialWho.isNotEmpty) {
      PersonIconService.getIconIndex(initialWho).then((idx) {
        if (mounted) setState(() => _whoIconIndex = idx);
      });
    }
    String? initialGenre = widget.initialPresent?['present_genre'];
    if (initialGenre != null && initialGenre.isNotEmpty) {
      _selectedGenres = Set.from(initialGenre.split(', ').where((s) => s.isNotEmpty));
    }
    _conditionStates = CommonWidgets.parseConditionString(
        widget.initialPresent?['present_other_conditions'] as String?);
    _selectedDate = widget.initialPresent?['present_date'] != null
        ? DateTime.parse(widget.initialPresent!['present_date'])
        : DateTime.now();
    _presentReaction = widget.initialPresent?['present_reaction'] ?? 0;
    _publicStatus = widget.initialPresent?['present_public_status'] ?? 'private';
    _isPublic = _publicStatus != 'private';
    final bestBeforeStr = widget.initialPresent?['present_best_before'] as String?;
    _bestBeforeDate = bestBeforeStr == null ? null : DateTime.tryParse(bestBeforeStr);
    _isEaten = widget.initialPresent?['present_eaten'] ?? false;
    _isReturnDone = widget.initialPresent?['present_return_done'] ?? false;

    // 画像URLの初期化（複数対応）
    if (widget.initialPresent?['present_imageurl'] != null) {
      String imageUrl = widget.initialPresent!['present_imageurl'];
      _existingImageUrls = [imageUrl];
    }
    if (widget.initialPresent?['present_imageurl2'] != null) {
      _existingImageUrls.add(widget.initialPresent!['present_imageurl2']);
    }
    if (widget.initialPresent?['present_imageurl3'] != null) {
      _existingImageUrls.add(widget.initialPresent!['present_imageurl3']);
    }

    _controllers['present_memo']!.addListener(_updateRemainingChars);

    // 商品詳細画面の「このお菓子を記録する」ボタンからの新規作成時、
    // 商品データ(item_*)を名称・ブランド・カテゴリ・金額・写真に引き継ぐ。
    // 既存記録の編集(initialPresent)とは排他。
    final prefill = widget.prefillFromItem;
    if (prefill != null && widget.initialPresent == null) {
      _controllers['present_name']!.text = prefill['item_name'] ?? '';
      _controllers['present_brand']!.text = prefill['_brandName'] ?? '';
      if (prefill['item_price10percent'] != null) {
        _controllers['present_price']!.text =
            Utils.formatCurrency(prefill['item_price10percent']);
      }
      final itemGenre = prefill['item_category'] as String?;
      if (itemGenre != null && itemGenre.isNotEmpty) {
        _selectedGenres = {itemGenre};
      }
      final itemImage = prefill['item_imageurl1'] as String?;
      if (itemImage != null && itemImage.isNotEmpty) {
        _existingImageUrls = [itemImage];
      }
    }
  }

  String _formSnapshot() {
    return [
      _controllers['present_name']?.text ?? '',
      _controllers['present_brand']?.text ?? '',
      _controllers['present_price']?.text ?? '',
      _controllers['present_memo']?.text ?? '',
      _whoFieldController.text,
      _selectedDate?.toIso8601String() ?? '',
      (_selectedGenres.toList()..sort()).join(','),
      CommonWidgets.serializeConditionStates(_conditionStates),
      _presentReaction.toString(),
      _isPublic.toString(),
      _existingImageUrls.join(','),
      _pickedFiles.length.toString(),
      _bestBeforeDate?.toIso8601String() ?? '',
      _isEaten.toString(),
      _isReturnDone.toString(),
    ].join('|');
  }

  bool get _isDirty => _formSnapshot() != _initialSnapshot;

  Future<void> _attemptClose({dynamic result}) async {
    if (!_isDirty) {
      if (mounted) Navigator.of(context).pop(result);
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('保存せずに閉じますか？'),
        content: const Text('入力した内容はまだ保存されていません。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('入力を続ける'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存せず閉じる'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      Navigator.of(context).pop(result);
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _whoFieldController.dispose();
    _whoFocusNode.dispose();
    _nameFocusNode.dispose();
    _brandFocusNode.dispose();
    super.dispose();
  }

  void _updateRemainingChars() {
    setState(() {
      _remainingChars = Constants.memoMaxLength -
          _controllers['present_memo']!.text.characters.length;
    });
  }

  Future<void> _pickImage() async {
    if (_pickedFiles.length + _existingImageUrls.length >= 3) {
      Utils.showSnackBar(context, '画像は最大3枚まで選択できます');
      return;
    }

    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null && mounted) {
      setState(() => _pickedFiles.add(pickedFile));
      if (kIsWeb) {
        final imageBytes = await pickedFile.readAsBytes();
        if (mounted) setState(() => _webImages.add(imageBytes));
      }
    }
  }

  void _removeImage(int index) {
    setState(() {
      if (index < _existingImageUrls.length) {
        // 既存画像の削除
        _existingImageUrls.removeAt(index);
      } else {
        // 新規画像の削除
        int newImageIndex = index - _existingImageUrls.length;
        _pickedFiles.removeAt(newImageIndex);
        if (kIsWeb && newImageIndex < _webImages.length) {
          _webImages.removeAt(newImageIndex);
        }
      }
    });
  }

  /// Searchの商品(item_id)に紐づき、かつその紐づけをユーザー自身が確認
  /// 済み(useritem_approved=true)の記録だけが、写真の公開対象になり得る。
  bool get _isEligibleForPublicPhoto =>
      widget.initialPresent?['_item_id'] != null &&
      widget.initialPresent?['_useritem_approved'] == true;

  Widget _buildPublicToggle() {
    final bubbleColor = AppColors.greyLight.withValues(alpha: 0.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: bubbleColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'この写真をSearchの商品写真として公開する',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.blackDark),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'オンにすると、すぐにSearchの商品ページに「ユーザーの写真」'
                          'として、金額と年月と一緒に表示されます。多くの通報を受けた'
                          '写真は自動的に非表示になります。\n'
                          '相手の名前・感想は公開されません。人物や個人情報が写っていない'
                          '写真を選んでください。',
                          style: TextStyle(fontSize: 12, color: AppColors.blackDark),
                        ),
                      ],
                    ),
                  ),
                  // 吹き出しの先端（右のスイッチを指すように）
                  Positioned(
                    right: -5,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Transform.rotate(
                        angle: 0.785398,
                        child: Container(width: 10, height: 10, color: bubbleColor),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Switch(
              value: _isPublic,
              onChanged: (value) => setState(() {
                _isPublic = value;
                // 事前審査は行わず、オンにした時点で即座に公開状態にする
                // (承認待ち=pendingは使わない。通報3件で自動非表示になる)。
                _publicStatus = value ? 'approved' : 'private';
              }),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _buildPublicStatusBadge(),
      ],
    );
  }

  Widget _buildPublicStatusBadge() {
    final String label;
    final Color color;
    if (_isPublic) {
      label = '公開中';
      color = Theme.of(context).primaryColor;
    } else {
      label = '非公開';
      color = AppColors.blackLight;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(label, style: TextStyle(fontSize: 11, color: color)),
    );
  }

  // カードの画像帯(1枚目が主役、2・3枚目は均等な脇役)と同じ並びで見せる、
  // 常に3枠固定のアップロードUI。空いている枠はタップで次の写真を追加できる。
  Widget _buildImageWidget() {
    final totalImages = _existingImageUrls.length + _pickedFiles.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 200,
          child: Row(
            children: [
              Expanded(flex: 3, child: _buildImageSlot(0, totalImages, isMain: true)),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Column(
                  children: [
                    Expanded(child: _buildImageSlot(1, totalImages)),
                    const SizedBox(height: 8),
                    Expanded(child: _buildImageSlot(2, totalImages)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          '画像は最大3枚まで登録できます。1枚目がメインの写真として使われます。',
          style: TextStyle(
            fontSize: 12,
            color: AppColors.blackLight,
          ),
        ),
      ],
    );
  }

  Widget _buildImageSlot(int index, int totalImages, {bool isMain = false}) {
    final filled = index < totalImages;
    if (!filled) {
      return GestureDetector(
        onTap: totalImages < 3 ? _pickImage : null,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.inputBorderColor),
            borderRadius: BorderRadius.circular(6),
            color: AppColors.cardBackground,
          ),
          child: Center(
            child: Icon(
              Icons.add_photo_alternate,
              size: isMain ? 36 : 22,
              color: AppColors.greyDark,
            ),
          ),
        ),
      );
    }
    return Stack(
      children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: _buildImageAtIndex(index),
          ),
        ),
        if (isMain)
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'メイン',
                style: TextStyle(fontSize: 10, color: Colors.white),
              ),
            ),
          ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () => _removeImage(index),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: AppColors.errorColor,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close,
                color: Colors.white,
                size: 16,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildImageAtIndex(int index) {
    if (index < _existingImageUrls.length) {
      // 既存画像
      return CommonWidgets.buildImage(
          _existingImageUrls[index], widget.presentService,
          fit: BoxFit.cover);
    } else {
      // 新規画像
      int newImageIndex = index - _existingImageUrls.length;
      if (kIsWeb) {
        return Image.memory(_webImages[newImageIndex], fit: BoxFit.cover);
      } else {
        return Image.file(File(_pickedFiles[newImageIndex].path),
            fit: BoxFit.cover);
      }
    }
  }

  Widget _buildWhoField(String label) {
    final suggestions = _allWhoNames.where((name) {
      final query = _whoFieldController.text;
      return query.isEmpty || name.contains(query);
    }).toList();
    final whoName = _whoFieldController.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: whoName.isEmpty ? null : () async {
                final result = await showDialog<int>(
                  context: context,
                  builder: (_) => PersonIconPickerDialog(
                    personName: whoName,
                    currentIndex: _whoIconIndex,
                  ),
                );
                if (result != null) {
                  await PersonIconService.saveIconIndex(whoName, result);
                  setState(() => _whoIconIndex = result);
                }
              },
              child: whoName.isEmpty
                  ? CircleAvatar(
                      radius: 20,
                      backgroundColor: AppColors.greyMedium,
                      child: const Icon(Icons.person, size: 20, color: AppColors.greyDark),
                    )
                  : _buildInlineAvatar(whoName),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _whoFieldController,
                focusNode: _whoFocusNode,
                decoration: CommonWidgets.buildInputDecoration(label, context: context),
                maxLength: Constants.brandMaxLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                buildCounter: CommonWidgets.buildLengthCounter,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (value) {
                  if (value == null || value.isEmpty) return '必須項目です';
                  if (value.characters.length > Constants.brandMaxLength) {
                    return '${Constants.brandMaxLength}文字以内にしてください';
                  }
                  return null;
                },
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (whoName.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.badge_outlined),
                tooltip: '相手カルテ',
                onPressed: () async {
                  final whoId = widget.initialPresent?['present_who_id']
                          as String? ??
                      await PersonService.instance.findWhoIdByName(whoName);
                  if (whoId == null) {
                    if (!mounted) return;
                    Utils.showSnackBar(
                        context, '保存すると相手カルテを見られるようになります');
                    return;
                  }
                  if (!mounted) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          PersonDetailScreen(whoId: whoId, whoName: whoName),
                    ),
                  );
                },
              ),
            IconButton(
              icon: const Icon(Icons.manage_accounts_outlined),
              tooltip: '人物管理',
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                      builder: (_) => const PersonManagementScreen()),
                );
                if (mounted) await _loadAllWhoNames();
              },
            ),
          ],
        ),
        if (_showWhoSuggestions && suggestions.isNotEmpty)
          Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: suggestions.length,
                itemBuilder: (context, index) {
                  return ListTile(
                    dense: true,
                    leading: PersonAvatar(personName: suggestions[index], radius: 14),
                    title: Text(suggestions[index],
                        style: const TextStyle(fontSize: 14)),
                    onTap: () {
                      _whoFieldController.text = suggestions[index];
                      setState(() => _showWhoSuggestions = false);
                      _whoFocusNode.unfocus();
                      // load icon index for selected person
                      PersonIconService.getIconIndex(suggestions[index]).then((idx) {
                        if (mounted) setState(() => _whoIconIndex = idx);
                      });
                    },
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildInlineAvatar(String name) {
    if (_whoIconIndex != null && _whoIconIndex! >= 0 && _whoIconIndex! < kPersonIcons.length) {
      final def = kPersonIcons[_whoIconIndex!];
      return Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: def.bgColor,
            child: Text(def.emoji, style: const TextStyle(fontSize: 18)),
          ),
          _editBadge(),
        ],
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: Theme.of(context).primaryColor.withValues(alpha: 0.15),
          child: Text(
            name.isNotEmpty ? name[0] : '?',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Theme.of(context).primaryColor,
            ),
          ),
        ),
        _editBadge(),
      ],
    );
  }

  Widget _editBadge() => Positioned(
    bottom: -4,
    right: -8,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.blackDark.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text('編集', style: TextStyle(fontSize: 8, color: Colors.white, fontWeight: FontWeight.w500)),
    ),
  );

  Widget _buildGenreSelector() {
    return CommonWidgets.buildGenreSelector(
      context: context,
      selectedGenres: _selectedGenres,
      onSelectionChanged: (newSelection) {
        setState(() {
          _selectedGenres = newSelection;
        });
      },
      multiSelect: true, // 複数選択可能
    );
  }

  Widget _buildOtherConditionSelector() {
    return CommonWidgets.buildOtherConditionSelector(
      context: context,
      conditionStates: _conditionStates,
      onStateChanged: (newStates) => setState(() => _conditionStates = newStates),
    );
  }

  /// 必須項目が未入力のまま保存しようとした際、最初のエラー項目までスクロール
  /// してフォーカスを移し、「未入力が○件あります」とまとめて知らせる。
  /// 各TextFormFieldのautovalidateMode: onUserInteractionにより、正しく
  /// 入力し直せばエラー表示はその場で即座に消える。
  void _scrollToFirstErrorAndSummarize() {
    final requiredFields = <FocusNode, bool>{
      _nameFocusNode: _controllers['present_name']!.text.isEmpty,
      _brandFocusNode: _controllers['present_brand']!.text.isEmpty,
      _whoFocusNode: _whoFieldController.text.isEmpty,
    };
    final invalidCount = requiredFields.values.where((isEmpty) => isEmpty).length;
    if (invalidCount == 0) return;
    final firstInvalid =
        requiredFields.entries.firstWhere((e) => e.value).key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final errorContext = firstInvalid.context;
      if (errorContext != null) {
        Scrollable.ensureVisible(
          errorContext,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: 0.2,
        );
      }
      firstInvalid.requestFocus();
    });
    if (mounted) {
      Utils.showSnackBar(context, '未入力の項目が$invalidCount件あります');
    }
  }

  /// Searchへの公開状態（private/approved）を保存内容から決める。
  /// 事前審査は行わないため、公開をオンにした時点で常にapprovedになる
  /// (多くの通報を受けた場合のみDB側で一時的に非表示になる)。
  /// 公開をオフにした場合は常にprivateに戻す。
  String _computeNextPublicStatus() => _isPublic ? 'approved' : 'private';

  Future<void> _savePresent() async {
    if (!_formKey.currentState!.validate()) {
      _scrollToFirstErrorAndSummarize();
      return;
    }
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      // 新しい画像を保存（ログイン中は他ユーザーにも見えるようStorageへ、
      // ゲストは端末ローカルへ保存する）
      List<String> newImageUrls = [];
      for (XFile pickedFile in _pickedFiles) {
        String? imageUrl = AuthService.instance.isLoggedIn
            ? await widget.presentService.uploadImageToStorage(pickedFile)
            : await widget.presentService.saveImageLocally(pickedFile);
        if (imageUrl != null) {
          newImageUrls.add(imageUrl);
        }
      }

      // 既存画像と新規画像を結合
      List<String> allImageUrls = [..._existingImageUrls, ...newImageUrls];

      final newPrice = int.tryParse(
          _controllers['present_price']!.text.replaceAll(',', ''));
      final newDateStr = _selectedDate != null
          ? DateFormat('yyyy-MM-dd').format(_selectedDate!)
          : null;
      final publicStatus = _computeNextPublicStatus();

      final presentData = {
        'present_id': widget.initialPresent?['present_id'] ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        'present_createdate': widget.initialPresent?['present_createdate'] ??
            DateTime.now().toIso8601String(),
        '_event_id': widget.initialPresent?['_event_id'],
        '_useritem_id': widget.initialPresent?['_useritem_id'],
        '_who_id': widget.initialPresent?['_who_id'],
        'present_type': _presentType,
        'present_name': _controllers['present_name']!.text,
        'present_brand': _controllers['present_brand']!.text,
        'present_imageurl': allImageUrls.isNotEmpty ? allImageUrls[0] : null,
        'present_imageurl2': allImageUrls.length > 1 ? allImageUrls[1] : null,
        'present_imageurl3': allImageUrls.length > 2 ? allImageUrls[2] : null,
        // 未入力時はnullのまま保存する（0円との区別を保つため、ここで
        // ??0のように既定値を与えない）。
        'present_price': newPrice,
        'present_date': newDateStr,
        'present_who': _whoFieldController.text,
        'present_reaction': _presentReaction,
        'present_genre': _selectedGenres.join(', '),
        'present_other_conditions': CommonWidgets.serializeConditionStates(_conditionStates),
        'present_memo': _controllers['present_memo']!.text,
        'present_public': _isPublic,
        'present_public_status': publicStatus,
        'present_best_before': _bestBeforeDate != null
            ? DateFormat('yyyy-MM-dd').format(_bestBeforeDate!)
            : null,
        'present_eaten': _isEaten,
        'present_return_done': _isReturnDone,
      };

      bool wasQueuedOffline;
      if (widget.initialPresent != null) {
        wasQueuedOffline = await widget.presentService.updatePresent(presentData);
      } else {
        wasQueuedOffline = await widget.presentService.savePresent(presentData);
      }
      if (!mounted) return;
      if (wasQueuedOffline) {
        Utils.showSnackBar(context, 'オフラインのため保存を保留しました。オンラインになると自動で反映されます。');
      }
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        Utils.showSnackBar(context, '保存に失敗しました: $e');
      }
    }
  }

  Future<void> _showDeleteConfirmation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('確認'),
        content: const Text('このデータを削除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('削除'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      // ここでは実際の削除を行わず、一覧側に委ねる。一覧で「削除しました」
      // （元に戻すボタン付き）のSnackBarを表示し、数秒の猶予時間が過ぎてから
      // 実際の削除を実行することで、誤削除をすぐに取り消せるようにしている。
      Navigator.pop(context, {
        '_pendingDelete': true,
        'present': widget.initialPresent,
      });
    }
  }

  void _showDatePicker(BuildContext context) {
    // 「貰った」は未来の出来事ではあり得ないため今日までに制限する。
    // 「贈った」は先の予定も記録したい場合があるため1年先まで許容する。
    final lastDate = _presentType == 'received'
        ? DateTime.now()
        : DateTime.now().add(const Duration(days: 365));
    final calendarKey = GlobalKey<_StyledMonthCalendarState>();
    DateTime? stagedDate = _selectedDate;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.dialogBackground,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 0),
          content: SizedBox(
            height: 340,
            width: 300,
            child: _StyledMonthCalendar(
              key: calendarKey,
              selectedDate: stagedDate,
              firstDate: DateTime(2000),
              lastDate: lastDate,
              onDateChanged: (date) => setDialogState(() => stagedDate = date),
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceBetween,
          actions: [
            TextButton(
              child: const Text('今日へ戻る'),
              onPressed: () => calendarKey.currentState?.goToToday(),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (stagedDate != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.errorColor,
                    ),
                    child: const Text('クリア'),
                    onPressed: () => setDialogState(() => stagedDate = null),
                  ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.blackLight,
                  ),
                  child: const Text('キャンセル'),
                  onPressed: () => Navigator.pop(context),
                ),
                TextButton(
                  child: const Text('決定'),
                  onPressed: () {
                    setState(() => _selectedDate = stagedDate);
                    Navigator.pop(context);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showSearchDialog(SearchType searchType) async {
    // 名称・ブランドの各欄に既に入力済みの文字列があれば、検索欄にそのまま
    // 引き継いで開く(毎回ゼロから入力し直さずに済むようにするため)。
    final fieldKey =
        searchType == SearchType.name ? 'present_name' : 'present_brand';
    final initialQuery = _controllers[fieldKey]!.text.trim();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => ItemSearchDialog(
        searchType: searchType,
        initialQuery: initialQuery,
      ),
    );

    if (result != null) {
      setState(() {
        _controllers['present_name']!.text = result['item_name'] ?? '';
        _controllers['present_brand']!.text = result['_brandName'] ?? '';
        _controllers['present_price']!.text =
            Utils.formatCurrency(result['item_price10percent']);
        String? genre = result['item_category'];
        if (genre != null && genre.isNotEmpty) {
          _selectedGenres = {genre};
        }
        if (result['item_imageurl1'] != null &&
            result['item_imageurl1'].toString().isNotEmpty) {
          _existingImageUrls = [result['item_imageurl1']];
          _pickedFiles.clear();
          _webImages.clear();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNewRecord = widget.initialPresent == null;
    String title;
    if (!isNewRecord) {
      title = '編集';
    } else if (_presentType == 'sent') {
      title = '贈ったお菓子を記録';
    } else {
      title = '貰ったお菓子を記録';
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _attemptClose(result: result);
      },
      child: Scaffold(
        appBar: AppBar(
          // デスクトップ等の広い画面では戻る矢印・ゴミ箱が画面の物理的な端
          // (ResponsiveWidthBoxのカラムの外側)に出てしまうため、カラム幅と
          // 揃うパディングを足して内側に寄せる。
          leadingWidth: responsiveLeadingWidth(context),
          titleSpacing: 16,
          leading: Padding(
            padding: EdgeInsets.only(left: responsiveSidePadding(context)),
            child: const BackButton(),
          ),
          title: Text(
            title,
            style: TextStyle(
              color: Theme.of(context).primaryColor,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          elevation: 0,
          iconTheme: IconThemeData(color: Theme.of(context).primaryColor),
          actions: [
            if (widget.initialPresent != null)
              IconButton(
                icon: const Icon(Icons.delete),
                tooltip: '削除',
                onPressed: _showDeleteConfirmation,
              ),
            SizedBox(width: responsiveSidePadding(context)),
          ],
        ),
        body: ResponsiveWidthBox(child: _buildForm()),
      ),
    );
  }

  /// フォームのセクション見出し。下部ナビの英字表記(PinyonScript)と
  /// 世界観をそろえるため、小さな筆記体の英語ラベルを和文見出しに添える。
  Widget _buildSectionHeading(String english, String japanese) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            english,
            style: TextStyle(
              fontFamily: 'PinyonScript',
              fontSize: 20,
              color: Theme.of(context).primaryColor.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            japanese,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.blackLight,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  // 賞味期限の見守り(機能7)。「貰った」記録にのみ表示する。
  Widget _buildExpirySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeading('Best Before', '賞味期限(任意)'),
        GestureDetector(
          onTap: () async {
            final primary = Theme.of(context).primaryColor;
            final picked = await showDatePicker(
              context: context,
              initialDate: _bestBeforeDate ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              builder: (ctx, child) => Theme(
                data: Theme.of(ctx).copyWith(colorScheme: ColorScheme.light(primary: primary)),
                child: child!,
              ),
            );
            if (picked != null) setState(() => _bestBeforeDate = picked);
          },
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              border: Border.all(color: AppColors.inputBorderColor),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _bestBeforeDate != null
                      ? DateFormat('yyyy/MM/dd').format(_bestBeforeDate!)
                      : '未設定',
                  style: TextStyle(
                    fontSize: 16,
                    color: _bestBeforeDate != null ? AppColors.blackDark : AppColors.blackLight,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_bestBeforeDate != null)
                      GestureDetector(
                        onTap: () => setState(() => _bestBeforeDate = null),
                        child: const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Icon(Icons.clear, size: 20, color: AppColors.blackLight),
                        ),
                      ),
                    const Icon(Icons.calendar_month, color: AppColors.blackLight),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Checkbox(
              value: _isEaten,
              onChanged: (v) => setState(() => _isEaten = v ?? false),
            ),
            const Text('食べ終わった', style: TextStyle(fontSize: 13, color: AppColors.blackLight)),
          ],
        ),
      ],
    );
  }

  // お返しの目安と時期(機能3)。「貰った」記録にのみ表示する。
  Widget _buildReturnGiftSection() {
    final price = int.tryParse(_controllers['present_price']!.text.replaceAll(',', ''));
    final receivedDate = _selectedDate;
    final currencyFormat = NumberFormat('#,###');

    String? amountLabel;
    if (price != null && price > 0) {
      final min = (price / 2).round();
      amountLabel = '¥${currencyFormat.format(min)}〜¥${currencyFormat.format(price)}程度';
    }
    String? timingLabel;
    if (receivedDate != null) {
      final deadline = receivedDate.add(const Duration(days: 30));
      timingLabel = '${deadline.month}月頃まで(貰ってから1か月以内が目安)';
    }

    if (amountLabel == null && timingLabel == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.greyLight,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('お返しの目安',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.blackDark)),
          const SizedBox(height: 6),
          if (amountLabel != null)
            Text('金額: $amountLabel', style: const TextStyle(fontSize: 13, color: AppColors.blackDark)),
          if (timingLabel != null) ...[
            const SizedBox(height: 2),
            Text('時期: $timingLabel', style: const TextStyle(fontSize: 13, color: AppColors.blackDark)),
          ],
          const SizedBox(height: 4),
          const Text(
            '※ あくまで目安です。関係性により異なります。',
            style: TextStyle(fontSize: 11, color: AppColors.blackLight),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Checkbox(
                value: _isReturnDone,
                onChanged: (v) => setState(() => _isReturnDone = v ?? false),
              ),
              const Text('お返し済み', style: TextStyle(fontSize: 13, color: AppColors.blackLight)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFormTypeToggle() {
    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: CommonWidgets.buildTypeToggle(
        context: context,
        isFirstSelected: _presentType == 'sent',
        firstLabel: '贈った',
        firstIcon: Icons.card_giftcard,
        onFirstTap: () => setState(() => _presentType = 'sent'),
        secondLabel: '貰った',
        secondIcon: Icons.restaurant,
        onSecondTap: () => setState(() => _presentType = 'received'),
      ),
    );
  }

  Widget _buildForm() {
    final whoLabel = _presentType == 'sent' ? '贈った相手 *' : '贈ってくれた人 *';
    final nameLabel = _presentType == 'sent' ? '贈ったお菓子の名称 *' : '貰ったお菓子の名称 *';
    final reactionLabel = _presentType == 'sent' ? '相手の反応' : '評価';

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildApprovalPrompt(),
            _buildFormTypeToggle(),
            _buildSectionHeading('Name', 'お菓子の名前'),
            TextFormField(
              controller: _controllers['present_name']!,
              focusNode: _nameFocusNode,
              decoration: CommonWidgets.buildInputDecoration(
                nameLabel,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => _showSearchDialog(SearchType.name),
                ),
                context: context,
              ),
              maxLength: Constants.nameMaxLength,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              buildCounter: CommonWidgets.buildLengthCounter,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              validator: (value) {
                if (value!.isEmpty) return '必須項目です';
                if (value.characters.length > Constants.nameMaxLength) {
                  return '${Constants.nameMaxLength}文字以内にしてください';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            _buildSectionHeading('Brand', 'ブランド・会社名'),
            TextFormField(
              controller: _controllers['present_brand']!,
              focusNode: _brandFocusNode,
              decoration: CommonWidgets.buildInputDecoration(
                'ブランド・会社名 *',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => _showSearchDialog(SearchType.brand),
                ),
                context: context,
              ),
              maxLength: Constants.brandMaxLength,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              buildCounter: CommonWidgets.buildLengthCounter,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onChanged: (_) => setState(() {}),
              validator: (value) {
                if (value!.isEmpty) return '必須項目です';
                if (value.characters.length > Constants.brandMaxLength) {
                  return '${Constants.brandMaxLength}文字以内にしてください';
                }
                return null;
              },
            ),
            _buildRecentBrandChips(),
            const SizedBox(height: 24),
            _buildGenreSelector(),
            const SizedBox(height: 24),
            _buildSectionHeading('Price', '金額'),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _controllers['present_price']!,
                    decoration: CommonWidgets.buildInputDecoration('金額（税込）', context: context),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      _ThousandsSeparatorInputFormatter(),
                    ],
                    validator: (value) {
                      final raw = int.tryParse((value ?? '').replaceAll(',', ''));
                      if (raw != null && raw > Constants.maxPrice) {
                        return '¥${Utils.formatCurrency(Constants.maxPrice)}以下にしてください';
                      }
                      return null;
                    },
                  ),
                ),
                const Padding(
                    padding: EdgeInsets.only(left: 16.0, right: 16.0),
                    child: Text('円',
                        style: TextStyle(
                            fontSize: 16,
                            color: AppColors.blackLight,
                            fontWeight: FontWeight.bold))),
              ],
            ),
            const SizedBox(height: 24),
            _buildOtherConditionSelector(),
            const SizedBox(height: 24),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSectionHeading('Photo', '画像'),
                _buildImageWidget(),
                if (AuthService.instance.isLoggedIn) ...[
                  const SizedBox(height: 12),
                  if (_isEligibleForPublicPhoto)
                    _buildPublicToggle()
                  else if (_pickedFiles.isNotEmpty || _existingImageUrls.isNotEmpty)
                    const Text(
                      '※ この記録はSearchの商品に紐づいていないため、'
                      '写真をSearchに公開することはできません。',
                      style: TextStyle(fontSize: 12, color: AppColors.blackLight),
                    ),
                ] else if (_pickedFiles.isNotEmpty ||
                    _existingImageUrls.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(
                    '※ 未ログインのため、写真はこの端末にのみ保存され、'
                    '他のユーザーには表示されません。',
                    style: TextStyle(fontSize: 12, color: AppColors.blackLight),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            _buildSectionHeading('Who', _presentType == 'sent' ? '贈った相手' : '贈ってくれた人'),
            _buildWhoField(whoLabel),
            _buildDuplicateWarningBanner(),
            const SizedBox(height: 24),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSectionHeading('Date', '日付'),
                GestureDetector(
                  onTap: () => _showDatePicker(context),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.cardBackground,
                      border: Border.all(color: AppColors.inputBorderColor),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _selectedDate != null
                              ? DateFormat('yyyy/MM/dd').format(_selectedDate!)
                              : '未設定',
                          style: TextStyle(
                            fontSize: 16,
                            color: _selectedDate != null
                                ? AppColors.blackDark
                                : AppColors.blackLight,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_selectedDate != null)
                              GestureDetector(
                                onTap: () => setState(() => _selectedDate = null),
                                child: const Padding(
                                  padding: EdgeInsets.only(right: 8),
                                  child: Icon(
                                    Icons.clear,
                                    size: 20,
                                    color: AppColors.blackLight,
                                  ),
                                ),
                              ),
                            const Icon(
                              Icons.calendar_month,
                              color: AppColors.blackLight,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_presentType == 'received') ...[
              const SizedBox(height: 24),
              _buildExpirySection(),
              const SizedBox(height: 24),
              _buildReturnGiftSection(),
            ],
            const SizedBox(height: 24),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSectionHeading('Rating', reactionLabel),
                CommonWidgets.buildReactionStar(
                  _presentReaction,
                  onTap: (starNumber) =>
                      setState(() => _presentReaction = starNumber),
                ),
              ],
            ),
            const SizedBox(height: 24),
            _buildSectionHeading('Note', 'メモ'),
            TextFormField(
              controller: _controllers['present_memo']!,
              decoration: InputDecoration(
                labelText: 'メモ',
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                  color: AppColors.blackLight,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                      const BorderSide(color: AppColors.inputBorderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                      const BorderSide(color: AppColors.inputBorderColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                      color: Theme.of(context).primaryColor, width: 2),
                ),
                filled: true,
                fillColor: AppColors.cardBackground,
                counterText: '残り $_remainingChars 文字',
                counterStyle: TextStyle(
                  color: CommonWidgets.lengthCounterStyle(
                          _remainingChars, Constants.memoMaxLength)
                      .color,
                  fontSize: 12,
                ),
              ),
              maxLength: 200,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              minLines: 3,
              maxLines: 5,
            ),
            const SizedBox(height: 30),
            Center(
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _savePresent,
                      style: ElevatedButton.styleFrom(
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: 2,
                        shadowColor: AppColors.shadowColor,
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                        '保存',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _attemptClose(result: false),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.greyMedium,
                        foregroundColor: AppColors.blackLight,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: 2,
                        shadowColor: AppColors.shadowColor,
                      ),
                      child: const Text(
                        'キャンセル',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (widget.initialPresent != null) ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => _showDeleteConfirmation(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.errorColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          elevation: 2,
                          shadowColor: AppColors.shadowColor,
                        ),
                        child: const Text(
                          '削除',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 日付選択ダイアログ用の、アプリのテーマに合わせたシンプルな月間カレンダー。
/// Flutter標準のCalendarDatePicker/英語ロケールの素朴な見た目ではなく、
/// 「yyyy / mm」表記・日本語の曜日・テーマカラーで選択日を柔らかく見せる
/// 独自実装（flutter_localizationsを追加せずに済むメリットもある）。
class _StyledMonthCalendar extends StatefulWidget {
  final DateTime? selectedDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onDateChanged;

  const _StyledMonthCalendar({
    super.key,
    required this.selectedDate,
    required this.firstDate,
    required this.lastDate,
    required this.onDateChanged,
  });

  @override
  State<_StyledMonthCalendar> createState() => _StyledMonthCalendarState();
}

class _StyledMonthCalendarState extends State<_StyledMonthCalendar> {
  // 月曜始まり
  static const _weekdayLabels = ['月', '火', '水', '木', '金', '土', '日'];
  late DateTime _visibleMonth;
  bool _showYearPicker = false;
  final GlobalKey _selectedYearKey = GlobalKey();

  int _nthWeekdayOfMonth(int year, int month, int weekday, int n) {
    final first = DateTime(year, month, 1);
    final offset = (weekday - first.weekday + 7) % 7;
    return 1 + offset + (n - 1) * 7;
  }

  /// 日本の祝日（固定日・第n月曜日・春分/秋分の近似式・振替休日）。
  /// 春分/秋分は天文計算の近似式のため稀にずれる可能性があるが、
  /// カレンダー上の色分け用途としては十分な精度。
  Set<DateTime> _fixedHolidays(int year) {
    final holidays = <DateTime>{};
    void add(int m, int d) => holidays.add(DateTime(year, m, d));
    add(1, 1); // 元日
    holidays.add(
        DateTime(year, 1, _nthWeekdayOfMonth(year, 1, DateTime.monday, 2))); // 成人の日
    add(2, 11); // 建国記念の日
    add(2, 23); // 天皇誕生日
    final shunbun =
        (20.8431 + 0.242194 * (year - 1980) - ((year - 1980) / 4).floor())
            .floor();
    add(3, shunbun); // 春分の日
    add(4, 29); // 昭和の日
    add(5, 3); // 憲法記念日
    add(5, 4); // みどりの日
    add(5, 5); // こどもの日
    holidays.add(
        DateTime(year, 7, _nthWeekdayOfMonth(year, 7, DateTime.monday, 3))); // 海の日
    add(8, 11); // 山の日
    holidays.add(DateTime(
        year, 9, _nthWeekdayOfMonth(year, 9, DateTime.monday, 3))); // 敬老の日
    final shuubun =
        (23.2488 + 0.242194 * (year - 1980) - ((year - 1980) / 4).floor())
            .floor();
    add(9, shuubun); // 秋分の日
    holidays.add(DateTime(
        year, 10, _nthWeekdayOfMonth(year, 10, DateTime.monday, 2))); // スポーツの日
    add(11, 3); // 文化の日
    add(11, 23); // 勤労感謝の日
    return holidays;
  }

  bool _isHoliday(DateTime date) {
    final base = DateTime(date.year, date.month, date.day);
    final holidays = <DateTime>{
      ..._fixedHolidays(date.year - 1),
      ..._fixedHolidays(date.year),
      ..._fixedHolidays(date.year + 1),
    };
    if (holidays.contains(base)) return true;
    // 振替休日: 日曜の祝日の次の平日
    if (base.weekday != DateTime.sunday) {
      var cursor = base.subtract(const Duration(days: 1));
      if (!holidays.contains(cursor)) return false;
      while (holidays.contains(cursor.subtract(const Duration(days: 1)))) {
        cursor = cursor.subtract(const Duration(days: 1));
      }
      if (cursor.weekday == DateTime.sunday) return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    final base = widget.selectedDate ?? DateTime.now();
    _visibleMonth = DateTime(base.year, base.month);
  }

  bool get _canGoPrev {
    final prevMonthEnd = DateTime(_visibleMonth.year, _visibleMonth.month, 0);
    return !prevMonthEnd.isBefore(widget.firstDate);
  }

  bool get _canGoNext {
    final nextMonthStart =
        DateTime(_visibleMonth.year, _visibleMonth.month + 1, 1);
    return !nextMonthStart.isAfter(widget.lastDate);
  }

  void _changeMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  /// 「今日へ戻る」: 選択状態は変えず、表示している月だけ今月に戻す。
  void goToToday() {
    final now = DateTime.now();
    setState(() {
      _showYearPicker = false;
      _visibleMonth = DateTime(now.year, now.month);
    });
  }

  void _toggleYearPicker() {
    setState(() => _showYearPicker = !_showYearPicker);
    if (_showYearPicker) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _selectedYearKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.5,
            duration: const Duration(milliseconds: 200),
          );
        }
      });
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _inRange(DateTime day) {
    final first =
        DateTime(widget.firstDate.year, widget.firstDate.month, widget.firstDate.day);
    final last =
        DateTime(widget.lastDate.year, widget.lastDate.month, widget.lastDate.day);
    return !day.isBefore(first) && !day.isAfter(last);
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final today = DateTime.now();
    final daysInMonth =
        DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    // 月曜始まり: 月曜(1)が列0になるようにする
    final firstWeekday =
        DateTime(_visibleMonth.year, _visibleMonth.month, 1).weekday - 1;

    const saturdayColor = Color(0xFF4C7CC9);

    final cells = <Widget>[
      for (int i = 0; i < firstWeekday; i++) const SizedBox.shrink(),
    ];

    for (int d = 1; d <= daysInMonth; d++) {
      final day = DateTime(_visibleMonth.year, _visibleMonth.month, d);
      final isSelected =
          widget.selectedDate != null && _isSameDay(day, widget.selectedDate!);
      final isToday = _isSameDay(day, today);
      final enabled = _inRange(day);
      final isSunday = day.weekday == DateTime.sunday;
      final isSaturday = day.weekday == DateTime.saturday;
      final isHoliday = isSunday || _isHoliday(day);
      final weekendColor = isHoliday
          ? AppColors.errorColor
          : isSaturday
              ? saturdayColor
              : null;

      final dayCircle = Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isSelected ? primary : null,
          border: (!isSelected && isToday)
              ? Border.all(color: primary, width: 1.3)
              : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          '$d',
          style: TextStyle(
            fontSize: 13,
            fontWeight:
                isSelected || isToday ? FontWeight.w600 : FontWeight.normal,
            color: !enabled
                ? AppColors.greyDark
                : isSelected
                    ? Colors.white
                    : isToday
                        ? primary
                        : weekendColor ?? AppColors.blackDark,
          ),
        ),
      );

      cells.add(
        Padding(
          padding: const EdgeInsets.all(2),
          child: AspectRatio(
            aspectRatio: 1,
            child: enabled
                ? GestureDetector(
                    onTap: () => widget.onDateChanged(day),
                    child: dayCircle,
                  )
                : dayCircle,
          ),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              _navButton(
                Icons.chevron_left,
                !_showYearPicker && _canGoPrev,
                () => _changeMonth(-1),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleYearPicker,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _showYearPicker
                            ? '年を選択'
                            : '${_visibleMonth.year} / ${_visibleMonth.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          fontFamily: 'NotoSerifJP',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.0,
                          color: AppColors.blackDark,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _showYearPicker
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 18,
                        color: AppColors.blackLight,
                      ),
                    ],
                  ),
                ),
              ),
              _navButton(
                Icons.chevron_right,
                !_showYearPicker && _canGoNext,
                () => _changeMonth(1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_showYearPicker)
          Expanded(child: _buildYearGrid())
        else ...[
          Row(
            children: _weekdayLabels.asMap().entries.map((entry) {
              // 月曜始まり: index5=土, index6=日
              final color = entry.key == 6
                  ? AppColors.errorColor
                  : entry.key == 5
                      ? const Color(0xFF4C7CC9)
                      : AppColors.blackLight;
              return Expanded(
                child: Center(
                  child: Text(
                    entry.value,
                    style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: GridView.count(
                crossAxisCount: 7,
                physics: const NeverScrollableScrollPhysics(),
                children: cells,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildYearGrid() {
    final primary = Theme.of(context).primaryColor;
    final years = [
      for (int y = widget.firstDate.year; y <= widget.lastDate.year; y++) y,
    ];
    return ClipRect(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: GridView.count(
        crossAxisCount: 3,
        childAspectRatio: 2.4,
        children: years.map((y) {
          final isSelected = y == _visibleMonth.year;
          return Padding(
            key: isSelected ? _selectedYearKey : null,
            padding: const EdgeInsets.all(4),
            child: GestureDetector(
              onTap: () => setState(() {
                // 年だけ切り替えると、選択していた月がその年の有効範囲
                // （firstDate/lastDate）からはみ出し、月送りでは抜け出せない
                // 行き止まりの月になってしまうことがあるため、範囲内に収める。
                var month = _visibleMonth.month;
                if (y == widget.lastDate.year && month > widget.lastDate.month) {
                  month = widget.lastDate.month;
                }
                if (y == widget.firstDate.year && month < widget.firstDate.month) {
                  month = widget.firstDate.month;
                }
                _visibleMonth = DateTime(y, month);
                _showYearPicker = false;
              }),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? primary : null,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: primary.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  '$y',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    color: isSelected ? Colors.white : AppColors.blackDark,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
        ),
      ),
    );
  }

  Widget _navButton(IconData icon, bool enabled, VoidCallback onTap) {
    return SizedBox(
      width: 32,
      height: 32,
      child: enabled
          ? IconButton(
              padding: EdgeInsets.zero,
              icon: Icon(icon, size: 20, color: AppColors.blackLight),
              onPressed: onTap,
            )
          : Icon(icon, size: 20, color: AppColors.greyLight),
    );
  }
}

class _ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.isEmpty) {
      return newValue.copyWith(text: '');
    }

    final int selectionIndex =
        newValue.text.length - newValue.selection.extentOffset;
    final parts = newValue.text.replaceAll(',', '');
    final formatter = NumberFormat('#,###', 'en_US');
    final parsed = int.tryParse(parts);
    final formatted = parsed != null ? formatter.format(parsed) : parts;

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: formatted.length - selectionIndex,
      ),
    );
  }
}

class ItemSearchDialog extends StatefulWidget {
  final SearchType searchType;
  final String initialQuery;

  const ItemSearchDialog(
      {super.key, required this.searchType, this.initialQuery = ''});

  @override
  _ItemSearchDialogState createState() => _ItemSearchDialogState();
}

class _ItemSearchDialogState extends State<ItemSearchDialog> {
  late final TextEditingController _searchController =
      TextEditingController(text: widget.initialQuery);
  List<Map<String, dynamic>> _searchResults = [];
  bool _hasSearched = false;
  bool _isLoading = false;
  Timer? _debounce;
  int _searchRequestId = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.isNotEmpty) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _performSearch(widget.initialQuery));
    }
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _performSearch(query));
  }

  void _performSearch(String query) async {
    if (!mounted) return;
    final requestId = ++_searchRequestId;
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _hasSearched = false;
        _isLoading = false;
      });
      return;
    }
    setState(() {
      _hasSearched = true;
      _isLoading = true;
    });
    try {
      final results = await Future.wait([
        Supabase.instance.client.from('item').select().limit(5000),
        Supabase.instance.client.from('brand').select(),
      ]);
      final allItems = results[0];
      final brands = results[1];
      final brandById = {
        for (final b in brands)
          if (b['brand_id'] != null) b['brand_id'].toString(): b,
      };
      final normalizedQuery = Utils.normalizeString(query);

      final filteredResults = List<Map<String, dynamic>>.from(allItems)
          .map((data) {
            final brand = brandById[data['brand_id']?.toString()];
            return {
              ...data,
              '_brandName': brand?['brand_name'],
              '_brandCompany': brand?['brand_company'],
            };
          })
          .where((data) {
            final targetField = widget.searchType == SearchType.name
                ? data['item_name']
                : (data['_brandName'] ?? data['_brandCompany']);
            if (targetField == null) return false;

            final normalizedTarget =
                Utils.normalizeString(targetField.toString());
            return normalizedTarget.contains(normalizedQuery);
          })
          .toList();

      presentLogger.info('検索結果件数: ${filteredResults.length}');

      if (mounted && requestId == _searchRequestId) {
        setState(() {
          _searchResults = filteredResults;
          _isLoading = false;
        });
      }
    } catch (error) {
      presentLogger.severe('検索エラー詳細: $error');
      if (mounted && requestId == _searchRequestId) {
        setState(() {
          _searchResults = [];
          _isLoading = false;
        });
        Utils.showSnackBar(context, '検索エラー: ${error.toString()}',
            duration: const Duration(seconds: 5));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.dialogBackground,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        widget.searchType == SearchType.name ? 'お菓子名で検索' : 'ブランド・会社名で検索',
        style: const TextStyle(
          color: AppColors.blackLight,
          fontWeight: FontWeight.w600,
          fontSize: 18,
        ),
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: '検索',
                labelStyle: const TextStyle(
                  color: AppColors.blackLight,
                  fontSize: 14,
                ),
                suffixIcon:
                    const Icon(Icons.search, color: AppColors.blackLight),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                      const BorderSide(color: AppColors.inputBorderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide:
                      const BorderSide(color: AppColors.inputBorderColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                      color: Theme.of(context).primaryColor, width: 2),
                ),
                filled: true,
                fillColor: AppColors.cardBackground,
              ),
              onChanged: _onSearchChanged,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(
                        color: Theme.of(context).primaryColor,
                      ),
                    )
                  : !_hasSearched
                      ? const Center(
                          child: Text(
                            '検索してください',
                            style: TextStyle(
                              color: AppColors.blackLight,
                              fontSize: 16,
                            ),
                          ),
                        )
                      : _searchResults.isEmpty
                          ? const Center(
                              child: Text(
                                '検索結果がありません',
                                style: TextStyle(
                                  color: AppColors.blackLight,
                                  fontSize: 16,
                                ),
                              ),
                            )
                          : ListView.builder(
                              itemCount: _searchResults.length,
                              itemBuilder: (context, index) {
                                final item = _searchResults[index];
                                return Card(
                                  margin:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  color: AppColors.cardBackground,
                                  elevation: 2,
                                  shadowColor: AppColors.shadowColor,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.all(12),
                                    leading: item['item_imageurl1'] != null
                                        ? ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: Image.network(
                                              item['item_imageurl1'],
                                              width: 60,
                                              height: 60,
                                              fit: BoxFit.cover,
                                              errorBuilder:
                                                  (context, error, stackTrace) {
                                                return Container(
                                                  width: 60,
                                                  height: 60,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.greyLight,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            6),
                                                  ),
                                                  child: const Icon(
                                                    Icons.image,
                                                    size: 30,
                                                    color: AppColors.greyDark,
                                                  ),
                                                );
                                              },
                                            ),
                                          )
                                        : Container(
                                            width: 60,
                                            height: 60,
                                            decoration: BoxDecoration(
                                              color: AppColors.greyLight,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Icon(
                                              Icons.image,
                                              size: 30,
                                              color: AppColors.greyDark,
                                            ),
                                          ),
                                    title: Text(
                                      item['item_name'] ?? '',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: AppColors.blackDark,
                                      ),
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item['_brandName'] ?? '',
                                            style: const TextStyle(
                                              color: AppColors.blackLight,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '¥${Utils.formatCurrency(item['item_price10percent'])}',
                                            style: const TextStyle(
                                              color: AppColors.blackDark,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          if (item['_brandCompany'] != null &&
                                              item['_brandCompany']
                                                  .toString()
                                                  .isNotEmpty)
                                            Text(
                                              item['_brandCompany'],
                                              style: const TextStyle(
                                                color: AppColors.blackLight,
                                                fontSize: 11,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    onTap: () {
                                      Navigator.of(context).pop(item);
                                    },
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: AppColors.blackLight,
          ),
          child: const Text('キャンセル'),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }
}
