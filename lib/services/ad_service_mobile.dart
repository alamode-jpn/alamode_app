import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:app_tracking_transparency/app_tracking_transparency.dart';

const bool adsSupportedOnThisPlatform = true;

/// iOSは本番用（AdMobで作成したバナー広告ユニット）。
/// AndroidはまだAdMobにアプリ登録していないため、Googleのテスト用IDの
/// ままにしてある（登録済みの本番用IDが発行されたら差し替えること）。
String get _bannerAdUnitId => Platform.isIOS
    ? 'ca-app-pub-2843604014881882/4952129997'
    : 'ca-app-pub-3940256099942544/6300978111';

Future<void> initializeAds() async {
  await MobileAds.instance.initialize();
}

/// iOSのみATT（App Tracking Transparency）の許可ダイアログを表示する。
/// 許可されなかった場合、AdMob SDKが自動的に非パーソナライズ広告に切り替える
/// ため、ここでの結果分岐は不要。
Future<void> requestTrackingAuthorizationIfNeeded() async {
  if (!Platform.isIOS) return;
  final status = await AppTrackingTransparency.trackingAuthorizationStatus;
  if (status == TrackingStatus.notDetermined) {
    await AppTrackingTransparency.requestTrackingAuthorization();
  }
}

Widget buildBannerAdWidget() => const _BannerAdWidget();

class _BannerAdWidget extends StatefulWidget {
  const _BannerAdWidget();

  @override
  State<_BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<_BannerAdWidget> {
  BannerAd? _bannerAd;

  @override
  void initState() {
    super.initState();
    final ad = BannerAd(
      adUnitId: _bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) setState(() => _bannerAd = ad as BannerAd);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );
    ad.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _bannerAd;
    if (ad == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      alignment: Alignment.center,
      child: AdWidget(ad: ad),
    );
  }
}
