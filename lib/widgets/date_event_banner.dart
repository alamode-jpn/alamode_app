import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/services/date_event_service.dart';

/// ヘッダー(ロゴ・レース)の下、各画面の見出しの上に出す、近い日付のイベントを
/// 1行だけ示すお知らせ。装飾・アイコン・背景色は付けず、細い文字でテーマ
/// カラーの淡い色にする。複数件ある場合は20〜30秒ごとにフェードで切り替える
/// (prefers-reduced-motion相当の設定では切り替えを止め、最も近い1件を固定表示)。
class DateEventBanner extends StatefulWidget {
  final List<DateEvent> events;

  const DateEventBanner({super.key, required this.events});

  @override
  State<DateEventBanner> createState() => _DateEventBannerState();
}

class _DateEventBannerState extends State<DateEventBanner> {
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _maybeStartTimer();
  }

  @override
  void didUpdateWidget(covariant DateEventBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.events != widget.events) {
      _index = 0;
      _maybeStartTimer();
    }
  }

  void _maybeStartTimer() {
    _timer?.cancel();
    _timer = null;
    if (widget.events.length <= 1) return;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return;
    _timer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % widget.events.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.events.isEmpty) return const SizedBox.shrink();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final event = widget.events[_index.clamp(0, widget.events.length - 1)];

    // 中央(固定幅カードと同じ760px)は白、デスクトップ幅で生じる左右の
    // 側帯だけグレーにする(Header/LaceBandと同じ見せ方に揃えるため。
    // 以前は帯全体を一律グレーにしていたが、ロゴ・レースの白と地続きに
    // 見えず背景が途切れて見えてしまっていた)。
    return Container(
      width: double.infinity,
      height: 16,
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sideWidth =
              ((constraints.maxWidth - 760) / 2).clamp(0.0, double.infinity);
          return Stack(
            children: [
              if (sideWidth > 0)
                Row(
                  children: [
                    Container(width: sideWidth, color: AppColors.greyLight),
                    const Spacer(),
                    Container(width: sideWidth, color: AppColors.greyLight),
                  ],
                ),
              Positioned.fill(
                child: GestureDetector(
                  onTap: event.onTap,
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: sideWidth + 16),
                    child: Center(
                      child: reduceMotion
                          ? _buildLabel(event)
                          : AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              child:
                                  _buildLabel(event, key: ValueKey(event.label)),
                            ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLabel(DateEvent event, {Key? key}) {
    // 自動切り替えを読み上げ対象にしない(liveRegionを付けない通常のText)。
    // テーマカラーは白/淡い背景だと薄く読みにくいため、本文と同じ濃いグレーにする。
    return Text(
      event.label,
      key: key,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 12,
        color: AppColors.blackLight,
        letterSpacing: 0.6,
      ),
    );
  }
}
