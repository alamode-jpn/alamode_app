import 'package:flutter/material.dart';

/// Web向けスタブ（広告機能は現状モバイル版のみ対応）。
const bool adsSupportedOnThisPlatform = false;

Future<void> initializeAds() async {}

Future<void> requestTrackingAuthorizationIfNeeded() async {}

Widget buildBannerAdWidget() => const SizedBox.shrink();
