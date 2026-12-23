import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/foundation.dart'
    show FlutterErrorDetails, PlatformDispatcher;
import 'package:logging/logging.dart';
import 'package:alamode_app/services/ad_service.dart';
import 'package:alamode_app/view/home.dart';
import 'package:alamode_app/view/favorite.dart';
import 'package:alamode_app/view/memo.dart';
import 'package:alamode_app/view/user.dart';
import 'package:alamode_app/widgets/header.dart';
import 'package:alamode_app/widgets/responsive_width.dart';
import 'package:alamode_app/services/auth_service.dart';
import 'package:alamode_app/services/date_event_service.dart';
import 'package:alamode_app/view/person_detail.dart';
import 'package:alamode_app/view/splash_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

// テーマ定義
const List<Map<String, dynamic>> appThemes = [
  {'key': 'blue', 'name': '花束に添えて', 'color': Color(0xFF1C6ECD)},
  {'key': 'pink', 'name': '愛と知る', 'color': Color(0xFFE8629A)},
  {'key': 'gold', 'name': 'オン・ユア・サイド', 'color': Color(0xFFcfb346)},
  {'key': 'green', 'name': '季節の待ち合わせ', 'color': Color(0xFFc9d406)},
];

final ValueNotifier<int> themeNotifier = ValueNotifier<int>(0);
// Settingの「日付イベントの表示」トグルを、既に開いているMainAppの画面へ
// 即座に反映するための共有状態（themeNotifierと同じ仕組み）。
final ValueNotifier<bool> dateEventBannerEnabledNotifier =
    ValueNotifier<bool>(true);
// LaceBand(各タブのレース帯)に重ねて表示する日付イベント一覧の共有状態。
// レース帯は4つの画面それぞれが個別に生成するため、MainApp側で計算した
// 結果をpropsで渡すのではなく、themeNotifier等と同じ仕組みで共有する。
final ValueNotifier<List<DateEvent>> dateEventsNotifier =
    ValueNotifier<List<DateEvent>>([]);
final scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
final globalNavigatorKey = GlobalKey<NavigatorState>();
final appLogger = Logger('App');

class AppColors {
  static const Color primaryColor = Color(0xFF1C6ECD);
  static const Color blackDark = Color(0xFF1A1A1A);
  static const Color blackLight =
      Color(0xFF666666); // 白/淡色背景でWCAG AA(4.5:1)を満たす濃さ
  static const Color greyDark = Color(0xFFCCCCCC);
  static const Color greyMedium = Color(0xFFE6E6E6);
  static const Color greyLight = Color(0xFFF5F5F5);
  static const Color errorColor = Color(0xFFB9727C);
  static const Color successColor = Color(0xFF6E9A72);
  static const Color favoriteColor = Color(0xFFB9727C);
  static const Color starColor = Colors.amber;
  static const Color inputBorderColor = Color(0xFFB8B8B8);
  static const Color inputFocusColor = primaryColor;
  static const Color dialogBackground = Color(0xFFFAFAFA);
  static const Color cardBackground = Colors.white;
  static const Color shadowColor = Color(0x1A000000);
  // 各画面のAppBar(レース帯+見出し)専用。スクロール時に出す境目の影は、
  // どんな本文が隣接していても「ここまでがヘッダー」と分かるよう、
  // カードの影(shadowColor)よりはっきり濃いめにしている。
  static const Color headerScrollShadowColor = Color(0x40000000);
  static const Color warmWhite = Colors.white; // 背景付きロゴ等と馴染むよう真っ白に統一
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // logging パッケージはRoot Loggerにリスナーを設定しない限りどこにも出力されない。
  // これが未設定だったため、アプリ各所のpresentLogger.warning()等が今まで
  // コンソールにすら出ておらず、開発者が実行時エラーに全く気づけない状態だった。
  Logger.root.level = Level.WARNING;
  Logger.root.onRecord.listen((record) {
    // ignore: avoid_print
    print('[${record.level.name}] ${record.loggerName}: ${record.message}'
        '${record.error != null ? '\n${record.error}' : ''}');
  });

  // Flutterフレームワーク内（widgetのbuild等）で起きた捕捉されない例外をログに残す。
  // 現状は外部のクラッシュ収集サービス(Sentry等)を導入していないため、最低限
  // ブラウザのコンソールから追えるようにする（本番運用開始後に導入する場合は
  // ここでサービスへの送信も追加すればよい）。
  FlutterError.onError = (FlutterErrorDetails details) {
    appLogger.severe(
        'Uncaught Flutter error', details.exception, details.stack);
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    appLogger.severe('Uncaught platform error', error, stack);
    return true;
  };

  final corinthia = FontLoader('Corinthia')
    ..addFont(rootBundle.load('assets/fonts/Corinthia/Corinthia-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Corinthia/Corinthia-Bold.ttf'));
  await corinthia.load();

  final pinyon = FontLoader('PinyonScript')
    ..addFont(
        rootBundle.load('assets/fonts/Pinyon_Script/PinyonScript-Regular.ttf'));
  await pinyon.load();

  final prefs = await SharedPreferences.getInstance();
  final savedKey = prefs.getString('theme_key') ?? 'blue';
  themeNotifier.value =
      appThemes.indexWhere((t) => t['key'] == savedKey).clamp(0, 3);
  dateEventBannerEnabledNotifier.value =
      prefs.getBool('date_event_banner_enabled') ?? true;

  await Supabase.initialize(
    url: 'https://bdmtimgiqtcximckagle.supabase.co',
    anonKey:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJkbXRpbWdpcXRjeGltY2thZ2xlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njk5NTkwNDAsImV4cCI6MjA4NTUzNTA0MH0.rolHffP2nRWabyhuJxN4Vsx7uuxaYRpaDXpcpGQ0xUw',
  );

  // Web（adsSupportedOnThisPlatform=false）では何もしないスタブが呼ばれる。
  await initializeAds();

  // メール確認リンク・マジックリンクのクリックでセッションが確立した場合など、
  // signIn()/signUp()を経由しないログイン検知にも対応するグローバルリスナー。
  // userレコード作成・データ移行はhandleSignedIn()内で冪等に処理される。
  AuthService.instance.authStateChanges.listen((data) {
    if (data.session == null) return;
    if (data.event == AuthChangeEvent.signedIn) {
      AuthService.instance.handleSignedIn();
      scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('ログインが完了しました')),
      );
      _maybeShowPhotoPublishNoticeDialog();
    } else if (data.event == AuthChangeEvent.initialSession) {
      AuthService.instance.handleSignedIn();
    }
  });

  // ブラウザの「戻る」「進む」ボタンは、MaterialApp.router + 独自の薄い
  // RouterDelegate(_AppRouterDelegate)により、既存のNavigator.push/pop
  // 呼び出しを一切変更せずに両方とも機能するようにしている。

  runApp(MyApp());
}

final supabase = Supabase.instance.client;

/// 初回ログイン後に一度だけ、投稿写真が他ユーザーにも公開されうる旨を
/// 改めてポップアップで案内する（ログイン画面の注意書きだけでは見落とす
/// 可能性があるため、二重に案内する）。
bool _photoNoticeInFlight = false;

Future<void> _maybeShowPhotoPublishNoticeDialog() async {
  final uid = AuthService.instance.userId;
  if (uid == null || _photoNoticeInFlight) return;
  _photoNoticeInFlight = true;
  try {
    await _showPhotoPublishNoticeDialogIfNeeded(uid);
  } finally {
    _photoNoticeInFlight = false;
  }
}

Future<void> _showPhotoPublishNoticeDialogIfNeeded(String uid) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'photo_publish_notice_seen_$uid';
  if (prefs.getBool(key) ?? false) return;
  await prefs.setBool(key, true);

  // ログイン画面のNavigator.popが先に終わるのを待ってから表示する
  // （でないとpop()がこのダイアログ自体を閉じてしまう）。
  await Future.delayed(const Duration(milliseconds: 500));
  final context = globalNavigatorKey.currentContext;
  if (context == null) return;
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('写真の公開について'),
      content: const Text(
        'ログイン中にMemoへ投稿した写真は、ご自身で「Searchの商品写真として公開する」を'
        '選ぶと、すぐにその商品ページに「ユーザーの写真」として'
        '表示されます（初期値は非公開）。\n\n'
        '公開を選べるのは、Searchの商品に紐づいた記録の写真のみです。'
        '不適切な写真は他のユーザーの通報により自動的に非表示になります。'
        'いつでもオフに戻せます（Memoの登録・編集画面）。',
        style: TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('わかりました'),
        ),
      ],
    ),
  );
}

/// 画面遷移はスライド等を使わず、200〜300ms(Routeの既定値)のフェードのみに
/// する(共通トークン)。OS/ブラウザのprefers-reduced-motion相当の設定
/// (MediaQuery.disableAnimations)が有効な場合はフェードもせず即座に切り替える。
class FadeOnlyPageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeOnlyPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return FadeTransition(opacity: animation, child: child);
  }
}

/// ブラウザの「戻る」だけでなく「進む」ボタンにも対応するための薄いRouter層。
/// アプリ全体に散らばっている既存の`Navigator.push`/`Navigator.pop`呼び出しは
/// 一切変更せず、同じ`navigatorKey`を使い続ける（このRouterDelegateは単に
/// その既存のNavigatorを包み、push/popをNavigatorObserverで監視して
/// ブラウザ履歴に1エントリずつ反映するだけ）。
/// 状態として持つのは「現在の深さ(position)」という整数だけ（ブラウザの
/// history.stateに保存できる必要があるため）。pop時にそのRouteが
/// MaterialPageRouteであれば、再度進む(forward)が押されたときに同じ
/// builderで再pushできるよう控えておく（他の種類のRoute、例えば
/// ダイアログ等は「進む」での復元は行わず、位置だけ合わせる）。
class _AppRouteInformationParser extends RouteInformationParser<int> {
  @override
  Future<int> parseRouteInformation(RouteInformation routeInformation) async {
    final state = routeInformation.state;
    if (state is num) return state.toInt();
    return 0;
  }

  @override
  RouteInformation restoreRouteInformation(int configuration) {
    // Routerは「新しい履歴エントリとして積むか(push)、現在のエントリを
    // 置き換えるか(replace)」を基本的にURIの変化で判定している。全階層で
    // 同じURI('/')のままだと常にreplace扱いになり、ブラウザ履歴が1件も
    // 増えず「進む」が機能しなくなるため、位置(configuration)をURIにも
    // 反映して毎回異なるURIにする（アプリ内で実際にこのURLを参照したり
    // 共有したりすることは想定していない）。
    return RouteInformation(
      uri: Uri(path: '/', queryParameters: {'p': '$configuration'}),
      state: configuration,
    );
  }
}

class _HistoryObserver extends NavigatorObserver {
  final _AppRouterDelegate delegate;
  _HistoryObserver(this.delegate);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    delegate._onPush();
    _clearSnackBars();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    delegate._onPop(route);
    _clearSnackBars();
  }

  // scaffoldMessengerKeyはMaterialApp直下の単一インスタンスで、画面(Route)を
  // またいで共有されるため、何もしないと削除直後の「元に戻す」等のトーストが
  // 別の画面に遷移した後もそのまま残って見えてしまう。画面遷移のたびに
  // 即時消去する(保留中の削除自体はタイマーで継続するため支障はない)。
  void _clearSnackBars() {
    scaffoldMessengerKey.currentState?.clearSnackBars();
  }
}

class _AppRouterDelegate extends RouterDelegate<int>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<int> {
  _AppRouterDelegate() {
    _observer = _HistoryObserver(this);
  }

  // main.dartの他の箇所（ログイン通知のsnackBar表示等）からも参照している
  // トップレベルのnavigatorKeyをそのまま使う（別のキーを新設しない）。
  @override
  GlobalKey<NavigatorState> get navigatorKey => globalNavigatorKey;

  late final _HistoryObserver _observer;
  int _position = 0;
  final List<WidgetBuilder?> _redoBuilders = [];
  // ブラウザ履歴側の操作(戻る/進む)に追従してこちらからpush/popしている間は
  // trueにし、その間のpush/popをさらにブラウザへ報告しないようにする
  // （二重反映や位置のズレを防ぐため）。
  bool _syncingFromBrowser = false;

  @override
  int get currentConfiguration => _position;

  void _onPush() {
    if (_syncingFromBrowser) return;
    _redoBuilders.clear();
    _position++;
    notifyListeners();
  }

  void _onPop(Route<dynamic> route) {
    _redoBuilders.add(route is MaterialPageRoute ? route.builder : null);
    if (_syncingFromBrowser) return;
    _position--;
    notifyListeners();
  }

  @override
  Future<void> setNewRoutePath(int configuration) async {
    final diff = configuration - _position;
    if (diff == 0) return;
    final nav = navigatorKey.currentState;
    _syncingFromBrowser = true;
    try {
      if (diff < 0) {
        for (var i = 0; i < -diff; i++) {
          if (nav == null || !await nav.maybePop()) break;
        }
      } else {
        for (var i = 0; i < diff; i++) {
          if (_redoBuilders.isEmpty) break;
          final builder = _redoBuilders.removeLast();
          if (builder != null) {
            nav?.push(MaterialPageRoute(builder: builder));
          }
        }
      }
    } finally {
      _position = configuration;
      _syncingFromBrowser = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navigatorKey,
      observers: [_observer],
      onGenerateRoute: (settings) =>
          MaterialPageRoute(builder: (_) => const _AppEntryGate()),
    );
  }
}

/// 初回起動かどうかを判定し、初回のみ`SplashOnboardingScreen`を挟んでから
/// `MainApp`へ進む(SharedPreferencesの`onboarding_seen`フラグで一度だけ)。
class _AppEntryGate extends StatefulWidget {
  const _AppEntryGate();

  @override
  State<_AppEntryGate> createState() => _AppEntryGateState();
}

class _AppEntryGateState extends State<_AppEntryGate> {
  static const _prefsKey = 'onboarding_seen';
  bool? _showSplash;

  @override
  void initState() {
    super.initState();
    _checkFirstLaunch();
  }

  Future<void> _checkFirstLaunch() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool(_prefsKey) ?? false;
    if (mounted) setState(() => _showSplash = !seen);
  }

  Future<void> _dismissSplash() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, true);
    if (mounted) setState(() => _showSplash = false);
  }

  @override
  Widget build(BuildContext context) {
    // 判定が終わるまでの一瞬は白画面のみ(チラつき防止のため、ロゴ等は出さない)。
    if (_showSplash == null) {
      return const Scaffold(backgroundColor: AppColors.warmWhite);
    }
    if (_showSplash == true) {
      return SplashOnboardingScreen(onStart: _dismissSplash);
    }
    return MainApp();
  }
}

class MyApp extends StatelessWidget {
  MyApp({super.key});

  final _routerDelegate = _AppRouterDelegate();
  final _routeInformationParser = _AppRouteInformationParser();

  final ThemeData appTheme = ThemeData(
    scaffoldBackgroundColor: AppColors.warmWhite,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      iconTheme: IconThemeData(color: AppColors.blackDark),
      titleTextStyle: TextStyle(
        fontFamily: 'NotoSerifJP',
        color: AppColors.blackDark,
        fontSize: 17,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.5,
      ),
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(
        fontFamily: 'NotoSerifJP',
        color: AppColors.blackDark,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'NotoSerifJP',
        color: AppColors.blackDark,
      ),
      titleLarge: TextStyle(
        fontFamily: 'PlayfairDisplay',
        color: AppColors.blackDark,
        fontWeight: FontWeight.w500,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 2,
      shadowColor: AppColors.shadowColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.primaryColor,
      foregroundColor: Colors.white,
      elevation: 2,
    ),
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primaryColor,
      primary: AppColors.primaryColor,
      error: AppColors.errorColor,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.primaryColor,
    ),
    // デスクトップ等の広い画面でダイアログ・ボトムシートが画面幅いっぱいに
    // 広がらないよう、本体(ResponsiveWidthBox)と同じ760pxを上限にする。
    // 画面が760pxより狭い場合は自動的に画面幅に収まる。
    dialogTheme: const DialogThemeData(
      constraints: BoxConstraints(maxWidth: 760),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      constraints: BoxConstraints(maxWidth: 760),
    ),
    // 共通トークン: 画面遷移は200〜300msのフェードのみ(スライド等は使わない)。
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeOnlyPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeOnlyPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeOnlyPageTransitionsBuilder(),
        TargetPlatform.windows: FadeOnlyPageTransitionsBuilder(),
        TargetPlatform.linux: FadeOnlyPageTransitionsBuilder(),
      },
    ),
    fontFamily: 'NotoSerifJP',
  );

  static SnackBarThemeData _snackBarTheme(Color primaryColor) {
    return SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.white,
      contentTextStyle: const TextStyle(
        fontFamily: 'NotoSerifJP',
        color: AppColors.blackDark,
        fontSize: 14,
      ),
      actionTextColor: primaryColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: primaryColor, width: 1),
      ),
      elevation: 1,
      // 下側だけ大きめに確保する。Memoタブの+ボタン(FloatingActionButton)は
      // 既定で下端から16px・高さ56pxのため、その上端(画面下端から72px)より
      // 16px以上上に来るよう88pxにしている(「+ボタンに重ねない」との指摘)。
      // FABが無い画面でもトーストが下部ナビのすぐ上に収まるだけで害はない。
      insetPadding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      // デスクトップ等の広い画面でトーストが画面幅いっぱいに広がらないよう、
      // 本体を収めているResponsiveWidthBoxと同じ760pxを上限にする。
      // 画面が760pxより狭い（通常のスマホ幅）場合は自動的に画面幅に収まる。
      width: 760,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: themeNotifier,
      builder: (context, themeIndex, _) {
        final primaryColor = appThemes[themeIndex]['color'] as Color;
        return MaterialApp.router(
          title: 'a la mode－お菓子の記録帳',
          routerDelegate: _routerDelegate,
          routeInformationParser: _routeInformationParser,
          scaffoldMessengerKey: scaffoldMessengerKey,
          // 日本語ローカライズ未設定のため、戻るボタンのツールチップ等
          // Flutter標準ウィジェットの一部が英語（"Back"等）のまま表示
          // されていた不具合を修正。
          locale: const Locale('ja'),
          supportedLocales: const [Locale('ja')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (context) =>
                    SelectionArea(child: child ?? const SizedBox.shrink()),
              ),
            ],
          ),
          theme: appTheme.copyWith(
            primaryColor: primaryColor,
            colorScheme: ColorScheme.fromSeed(
              seedColor: primaryColor,
              primary: primaryColor,
              error: AppColors.errorColor,
              brightness: Brightness.light,
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
            progressIndicatorTheme:
                ProgressIndicatorThemeData(color: primaryColor),
            floatingActionButtonTheme: FloatingActionButtonThemeData(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              elevation: 2,
            ),
            snackBarTheme: _snackBarTheme(primaryColor),
          ),
        );
      },
    );
  }
}

// トースト（SnackBar）は共通テーマで白地+テーマカラー枠が基本だが、エラー・成功など
// 色で区別したい場合もここを経由させ、黒背景には戻さず枠・文字色のみ変える。
class AppSnackBar {
  static void error(BuildContext context, String message, {Duration? duration}) {
    _show(context, message, color: AppColors.errorColor, duration: duration);
  }

  static void success(BuildContext context, String message, {Duration? duration}) {
    _show(context, message, color: AppColors.successColor, duration: duration);
  }

  static void _show(
    BuildContext context,
    String message, {
    required Color color,
    Duration? duration,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    // 前のトーストが表示中/表示待ちのまま残っていると、既定では新しいトーストが
    // その後ろに列を作ってしまい(前のものが消えるまで表示されない)、連続操作時に
    // トーストがいつまでも消えないように見えてしまう。新しいトーストを出す前に
    // 必ず前のものを即時消去する。
    // (注意: clearSnackBars()を直後のshowSnackBar()と同じフレームで呼ぶと、
    // 新しいSnackBarの表示アニメーションが完了扱いにならず、duration経過後の
    // 自動消去タイマーが一度も動かずトーストが消えなくなる不具合があったため、
    // 「現在表示中の1件だけを閉じる」hideCurrentSnackBar()を使う。)
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(
            fontFamily: 'NotoSerifJP',
            color: color,
            fontSize: 14,
          ),
        ),
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: color, width: 1),
        ),
        behavior: SnackBarBehavior.floating,
        duration: duration ?? const Duration(seconds: 4),
      ),
    );
  }
}

Widget buildStarRating(BuildContext context, num rating, {double size = 20}) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: List.generate(5, (index) {
      return Icon(
        Icons.star_rounded,
        size: size,
        color: index < rating
            ? AppColors.starColor
            : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1),
      );
    }),
  );
}

class AdUtils {
  // モバイル（iOS/Android）ではtrue、Web（google_mobile_ads未対応）ではfalse。
  static const bool adsEnabled = adsSupportedOnThisPlatform;

  static int calculateListItemCount(int itemCount) {
    if (itemCount <= 3) return itemCount;
    return itemCount + ((itemCount - 1) ~/ 3);
  }

  static bool shouldShowAdAt(int index) {
    return index > 0 && (index + 1) % 4 == 0;
  }

  static int getActualItemIndex(int listIndex) {
    final adCount = (listIndex) ~/ 4;
    return listIndex - adCount;
  }

  static Widget buildAdBanner() => buildBannerAdWidget();
}

class MainApp extends StatefulWidget {
  final PresentManagementService presentService = PresentManagementService();
  MainApp({super.key});

  @override
  _MainAppState createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> {
  int _selectedIndex = 2;

  @override
  void initState() {
    super.initState();
    // 以前はここでアプリ起動直後に無条件でログイン案内ダイアログを表示して
    // いたが、何ができるアプリかも分からないうちにログインを迫られ離脱の
    // 原因になっていたため撤去した。ログイン案内は、ゲストが最初の記録を
    // 保存した後（PresentList側）に表示するよう変更している。
    WidgetsBinding.instance
        .addPostFrameCallback((_) => requestTrackingAuthorizationIfNeeded());
    _loadDateEvents();
  }

  // 表示オン/オフは dateEventBannerEnabledNotifier(buildのValueListenableBuilder)
  // 側で判定するため、ここでは設定の値に関わらず常にイベント一覧を計算して
  // おく。そうしないと、起動時にオフだった場合にSettingで後からオンに
  // しても一覧が空のまま（リロードするまでイベントが出ない）になってしまう。
  Future<void> _loadDateEvents() async {
    try {
      final events = await computeUpcomingDateEvents(
        presentService: widget.presentService,
        onOpenSearch: () {
          if (mounted) setState(() => _selectedIndex = 0);
        },
        onOpenPerson: (whoId, whoName) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PersonDetailScreen(whoId: whoId, whoName: whoName),
            ),
          );
        },
        onOpenPresent: (present) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PresentFormWidget(
                initialPresent: present,
                presentService: widget.presentService,
              ),
            ),
          );
        },
      );
      if (mounted) dateEventsNotifier.value = events;
    } catch (_) {
      // 失敗してもアプリ自体は通常通り使えるようにする。
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const Header(),
      // 日付イベントは各タブのレース帯(LaceBand)に重ねて表示するため、
      // ここでは専用の行を設けない(dateEventsNotifier経由で共有)。
      body: ResponsiveWidthBox(child: _getSelectedScreen(_selectedIndex)),
      bottomNavigationBar: Container(
        // デスクトップ幅では、バー自体は画面全幅のまま(白背景)にし、上辺に
        // 細い罫線を1本だけ引く(影を付けると、固定幅760pxのカード+グレー
        // 側帯というレイアウトに対してバーだけ存在感が強くなり過ぎるため)。
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(
            top: BorderSide(
                color: AppColors.greyMedium.withValues(alpha: 0.6), width: 0.5),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(0, 5, 0, 8),
        // デスクトップ等の広い画面では、本体(ResponsiveWidthBox)と同じ760px
        // に幅を合わせる。bottomNavigationBarの中身をCenter+ConstrainedBox
        // で絞ると(スロット自体を差し替えていなくても)アプリ全体の描画が
        // 止まることが判明したため、ヘッダーの左右グレー帯と同じ
        // LayoutBuilderで必要な左右paddingだけを計算するパターンで
        // 幅を絞る。左右の余白はContainerの白背景のまま(模様は敷かない)。
        child: LayoutBuilder(
          builder: (context, constraints) {
            final sidePadding =
                ((constraints.maxWidth - 760) / 2).clamp(0.0, double.infinity);
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: sidePadding),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildFooterIconWithText(Icons.search_rounded, "Search", 0),
                  _buildFooterIconWithText(Icons.favorite_rounded, "Fav", 1),
                  _buildFooterIconWithText(Icons.edit_rounded, "Memo", 2),
                  _buildFooterIconWithText(Icons.settings_rounded, "Setting", 3),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFooterIconWithText(IconData icon, String label, int index) {
    final isSelected = _selectedIndex == index;
    final primary = Theme.of(context).primaryColor;
    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color:
              isSelected ? primary.withValues(alpha: 0.06) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 25,
              color: isSelected
                  ? primary
                  : AppColors.blackLight.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 0),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'PinyonScript',
                fontSize: 22,
                color: isSelected
                    ? primary
                    : AppColors.blackLight.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _getSelectedScreen(int index) {
    switch (index) {
      case 0:
        return const HomeScreen();
      case 1:
        return FavoriteScreen(
          onNavigateToSearch: () => setState(() => _selectedIndex = 0),
        );
      case 2:
        return PresentList(
          presentService: widget.presentService,
        );
      case 3:
        return const UserScreen();
      default:
        return Container();
    }
  }
}
