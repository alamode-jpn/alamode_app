import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/services/date_event_service.dart';

/// 各タブの見出し上部に表示する装飾レース帯。
/// assets/images/lace.webpは単色(黒)の塗りつぶし柄として作ってあり、
/// ColorFilteredで現在のテーマカラーに着色して表示する(テーマ変更に
/// 追従させるため。着色しないと黒のまま出てしまう)。塗りつぶし柄は
/// ほぼ不透明なため、alphaを上げすぎるとテーマカラーより濃く・黒に
/// 近く見えてしまう。淡いテーマカラーの装飾に留めるため0.6程度にする。
/// 1つの柄(アーチ状モチーフ)が画像の端から端まで隙間なく収まっており、
/// 横に繰り返しても柄がつながるように作られているため、
/// ImageRepeat.repeatXで横一面にループ表示する(縦横の比率は
/// BoxFit.fitHeightで維持し、引き伸ばさない)。
///
/// 2026-12-22: 以前はヘッダー(ロゴ)とレース帯の間に別行として日付イベント
/// バナーを置いていたが、「日付をレースの上に移動して」との指摘で、
/// レース帯に重ねて中央に表示する方式に変更した(ヘッダー全体の高さを
/// 1行分詰めるため)。レースの着色(ColorFiltered)は帯画像のみに適用し、
/// 日付テキストとその背景はStackの別レイヤーに置くことで着色の影響を
/// 受けないようにしている。背景は柄の上でも文字が読めるよう、白の半透明
/// ピル形にした("文字の下に薄い背景"という指摘に対応)。
class LaceBand extends StatefulWidget {
  final double height;

  const LaceBand({super.key, this.height = 40});

  @override
  State<LaceBand> createState() => _LaceBandState();
}

class _LaceBandState extends State<LaceBand> {
  int _index = 0;
  Timer? _timer;
  List<DateEvent> _lastEvents = const [];

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _maybeStartTimer(List<DateEvent> events) {
    if (events.length <= 1) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return;
    _timer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % events.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        ColorFiltered(
          colorFilter: ColorFilter.mode(
            Theme.of(context).primaryColor.withValues(alpha: 0.6),
            BlendMode.srcIn,
          ),
          child: Container(
            height: widget.height,
            width: double.infinity,
            decoration: const BoxDecoration(
              image: DecorationImage(
                image: AssetImage('assets/images/lace.webp'),
                repeat: ImageRepeat.repeatX,
                fit: BoxFit.fitHeight,
              ),
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: dateEventBannerEnabledNotifier,
          builder: (context, enabled, _) {
            if (!enabled) return const SizedBox.shrink();
            return ValueListenableBuilder<List<DateEvent>>(
              valueListenable: dateEventsNotifier,
              builder: (context, events, _) => _buildOverlay(events),
            );
          },
        ),
      ],
    );
  }

  Widget _buildOverlay(List<DateEvent> events) {
    if (events.isEmpty) return const SizedBox.shrink();
    if (!identical(events, _lastEvents)) {
      _lastEvents = events;
      _index = 0;
    }
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _maybeStartTimer(events));
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final event = events[_index.clamp(0, events.length - 1)];
    return GestureDetector(
      onTap: event.onTap,
      child: reduceMotion
          ? _buildLabel(event)
          : AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _buildLabel(event, key: ValueKey(event.label)),
            ),
    );
  }

  Widget _buildLabel(DateEvent event, {Key? key}) {
    // 自動切り替えを読み上げ対象にしない(liveRegionを付けない通常のText)。
    // 柄の上でも読めるよう、白の半透明ピル背景を敷く("薄い背景"の指摘に対応)。
    // 不透明度は90%以上を確保し、柄が濃い位置でも文字が沈まないようにする。
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        event.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          color: AppColors.blackLight,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
