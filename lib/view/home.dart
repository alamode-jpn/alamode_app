import 'dart:async' as async;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:flutter/material.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/view/memo.dart';
import 'package:alamode_app/widgets/category_placeholder.dart';
import 'package:alamode_app/widgets/card_image_band.dart';
import 'package:alamode_app/widgets/lace_band.dart';
import 'package:alamode_app/widgets/end_of_list_footer.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:alamode_app/services/favorite_service.dart';
import 'package:alamode_app/services/item_image_service.dart';
import 'package:alamode_app/services/person_service.dart';
import 'package:alamode_app/view/person_detail.dart';
import 'package:alamode_app/widgets/responsive_width.dart';
import 'package:shared_preferences/shared_preferences.dart';

final homeLogger = Logger('Home');

/// itemテーブルを`select('*, brand(brand_name)')`のように結合取得した結果の
/// 入れ子になった`brand: {brand_name: ...}`を`brand_name`に平坦化する。
/// カード・詳細画面はこの平坦化済みの形を前提に表示するため、ブランド名の
/// 表示のたびに個別でbrandテーブルを取得する必要が無くなる（N+1クエリ・
/// スケルトン表示の解消）。ブランドが未登録・結合できなかった場合はnullのまま。
Map<String, dynamic> flattenItemBrandName(Map<String, dynamic> item) {
  final result = Map<String, dynamic>.from(item);
  final brand = result.remove('brand');
  if (brand is Map) {
    result['brand_name'] = brand['brand_name'];
  }
  return result;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  List<String> _tabs = ['all'];
  late TabController _tabController;
  late PageController _pageViewController;
  late ScrollController _scrollController;
  bool _showLeftArrow = false;
  bool _showRightArrow = true; // 初期状態では右矢印を表示
  bool _isLoadingGenres = true;
  bool _controllersInitialized = false;
  List<Map<String, dynamic>> _upcomingBirthdays = [];

  @override
  void initState() {
    super.initState();
    _loadGenresFromSupabase();
    _loadUpcomingBirthdays();
  }

  Future<void> _loadUpcomingBirthdays() async {
    try {
      final result = await PersonService.instance.getUpcomingBirthdays();
      if (mounted) setState(() => _upcomingBirthdays = result);
    } catch (e) {
      homeLogger.warning('誕生日リマインダーの取得に失敗: $e');
    }
  }

  Widget _buildBirthdayBanner() {
    if (_upcomingBirthdays.isEmpty) return const SizedBox.shrink();
    final nearest = _upcomingBirthdays.first;
    final others = _upcomingBirthdays.length - 1;
    final daysUntil = nearest['days_until'] as int;
    final label = daysUntil == 0
        ? '🎂 今日は${nearest['who_name']}さんの誕生日です！'
        : '🎂 もうすぐ${nearest['who_name']}さんの誕生日です（あと$daysUntil日）';
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PersonDetailScreen(
            whoId: nearest['who_id'] as String,
            whoName: nearest['who_name'] as String,
          ),
        ),
      ),
      child: Container(
        width: double.infinity,
        color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                others > 0 ? '$label（ほか$others人）' : label,
                style: const TextStyle(fontSize: 12, color: AppColors.blackDark),
              ),
            ),
            const Icon(Icons.chevron_right, size: 16, color: AppColors.blackLight),
          ],
        ),
      ),
    );
  }

  Future<void> _loadGenresFromSupabase() async {
    try {
      final data = await supabase.from('item').select('item_category');
      Set<String> genres = {};

      for (var item in data) {
        final genreString = item['item_category'] as String?;
        if (genreString != null && genreString.isNotEmpty) {
          final genreList =
              genreString.split(',').map((e) => e.trim()).toList();
          genres.addAll(genreList);
        }
      }

      final sortedGenres = genres.toList()..sort();

      if (!mounted) return;
      setState(() {
        _tabs = ['all', ...sortedGenres];
        _isLoadingGenres = false;
        // カテゴリー読み込み完了後にコントローラーを初期化
        _initializeControllers();
      });
    } catch (e) {
      homeLogger.warning('Error loading genres: $e');
      if (!mounted) return;
      setState(() {
        _isLoadingGenres = false;
        _initializeControllers();
      });
    }
  }

  void _initializeControllers() {
    _tabController = TabController(length: _tabs.length, vsync: this);
    _pageViewController = PageController();
    _scrollController = ScrollController();
    _controllersInitialized = true;

    _tabController.addListener(() {
      if (_tabController.indexIsChanging) {
        setState(() {});
        _pageViewController.animateToPage(
          _tabController.index,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            final tabWidth = 80.0;
            final viewportWidth = _scrollController.position.viewportDimension;
            final targetOffset = _tabController.index * tabWidth -
                (viewportWidth / 2 - tabWidth / 2);
            final clampedOffset = targetOffset.clamp(
                0.0, _scrollController.position.maxScrollExtent);
            if ((clampedOffset - _scrollController.offset).abs() > 10) {
              _scrollController.animateTo(
                clampedOffset,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              );
            }
          }
        });
      }
    });

    _initScrollController();
    _checkInitialArrowState();
  }

  void _initScrollController() {
    _scrollController.addListener(() {
      if (mounted) {
        setState(() {
          _showLeftArrow = _scrollController.offset > 0;
          _showRightArrow = _scrollController.hasClients &&
              _scrollController.offset <
                  _scrollController.position.maxScrollExtent;
        });
      }
    });
  }

  void _checkInitialArrowState() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        setState(() {
          _showRightArrow = _scrollController.position.maxScrollExtent > 0;
        });
      }
    });
  }

  @override
  void dispose() {
    if (_controllersInitialized) {
      _tabController.dispose();
      _pageViewController.dispose();
      _scrollController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingGenres) {
      return Scaffold(
        appBar: AppBar(toolbarHeight: 67.0),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        // toolbarHeight自体をレース(40px)+間隔(4px)+タブ行(32px)の
        // 合計に合わせ、flexibleSpaceとして中身を敷くことで、他タブと
        // 同じく隙間なく詰める。
        toolbarHeight: 76.0,
        // スクロールした時だけ影を付け、ヘッダーとスクロール中の本体との
        // 境目を分かりやすくする(「ここまでがヘッダーとわかるように」との指摘)。
        scrolledUnderElevation: 6,
        shadowColor: AppColors.headerScrollShadowColor,
        flexibleSpace: _buildTabBarWithArrow(context),
      ),
      body: Column(
        children: [
          _buildBirthdayBanner(),
          Expanded(
            child: PageView.builder(
              controller: _pageViewController,
              onPageChanged: (index) {
                if (!_tabController.indexIsChanging) {
                  _tabController.animateTo(index);
                }
              },
              itemCount: _tabs.length,
              itemBuilder: (context, index) {
                return ItemList(key: ValueKey(_tabs[index]), genre: _tabs[index]);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBarWithArrow(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LaceBand(height: 40),
        const SizedBox(height: 4),
        _buildTabRow(context),
      ],
    );
  }

  Widget _buildTabRow(BuildContext context) {
    // カテゴリタブ左端をカード左端(カラム左端+20px)と揃える。この画面は
    // MainApp側で既にResponsiveWidthBox(760px)に収められているため、
    // AppBar自体は既にカラム幅に収まっている。"all"タブ自体が内側に15pxの
    // パディングを持つため、外側は残りの5px分だけ足せばよい
    // (responsiveSidePaddingは物理画面幅基準のため、ここでは使わない)。
    return Stack(
      children: [
        Container(
          height: 32.0,
          width: double.infinity,
          color: Colors.white,
          padding: const EdgeInsets.only(left: 5),
          child: Stack(
            children: [
              SingleChildScrollView(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _tabs.asMap().entries.map((entry) {
                    return _buildTab(entry.key, entry.value);
                  }).toList(),
                ),
              ),
              if (_showLeftArrow) _buildArrowButton(true),
              if (_showRightArrow) _buildArrowButton(false),
            ],
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            height: 1.0,
            color: AppColors.greyMedium,
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            height: 2.0,
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: AppColors.greyMedium.withValues(alpha: 0.3),
                  spreadRadius: 0,
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTab(int index, String name) {
    bool isSelected = _tabController.index == index;
    bool isAllTab = index == 0;

    return GestureDetector(
      onTap: () {
        _tabController.animateTo(index);
        _updateArrowState();
      },
      child: Container(
        height: 32.0,
        padding: EdgeInsets.symmetric(horizontal: isAllTab ? 15.0 : 10.0),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? Theme.of(context).primaryColor : Colors.transparent,
              width: 2.0,
            ),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.only(
            top: isAllTab ? 0.0 : 2.0,
            bottom: 0.0, // 下の余白を統一
          ),
          child: Text(
            name,
            style: TextStyle(
              fontSize: isAllTab ? 16.0 : 14.0, // 'all'のみ大きく
              fontWeight: FontWeight.normal,
              // 共通トークン: 非選択のタブは薄いグレー文字のみ。
              color: isSelected
                  ? Theme.of(context).primaryColor
                  : AppColors.blackLight.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
    );
  }

  // 左端の矢印マーク
  Widget _buildArrowButton(bool isLeft) {
    return Positioned(
      left: isLeft ? 0 : null,
      right: isLeft ? null : 0,
      top: 0,
      bottom: 0,
      child: GestureDetector(
        onTap: () => _scrollTabBar(isLeft),
        child: Container(
          width: 40,
          alignment: Alignment.center,
          child: Icon(
            isLeft ? Icons.arrow_circle_left : Icons.arrow_circle_right,
            color: AppColors.blackLight.withValues(alpha: 0.7),
            size: 24,
          ),
        ),
      ),
    );
  }

  // 右端の矢印マーク
  void _scrollTabBar(bool isLeft) {
    const double scrollAmount = 100.0;
    final double currentOffset = _scrollController.offset;
    final double maxScrollExtent = _scrollController.position.maxScrollExtent;

    final double targetOffset = isLeft
        ? (currentOffset - scrollAmount).clamp(0.0, maxScrollExtent)
        : (currentOffset + scrollAmount).clamp(0.0, maxScrollExtent);

    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  void _updateArrowState() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        setState(() {
          _showLeftArrow = _scrollController.offset > 0;
          _showRightArrow = _scrollController.offset <
              _scrollController.position.maxScrollExtent;
        });
      }
    });
  }
}

/*  Widget _buildRatingFilter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '評価',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.blackLight,
          ),
        ),
        RangeSlider(
          min: 1,
          max: 5,
          divisions: 4,
          values: _tempFilterRatingRange,
          onChanged: (values) =>
              setState(() => _tempFilterRatingRange = values),
        ),
      ],
    );
  }
*/
class ItemList extends StatefulWidget {
  final String genre;
  const ItemList({super.key, required this.genre});

  @override
  _ItemListState createState() => _ItemListState();
}

class _ItemListState extends State<ItemList>
    with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>>? _cachedDocs;
  // _getFilteredQuery()をFutureBuilderのfutureへ直接書くと、ロード中に
  // 祖先側でのsetState（例: ジャンルタブの横スクロール位置更新）が起きる
  // たびにbuild()が再実行され、そのたびに新しいFutureが生成され直して
  // Supabaseへの問い合わせが何度も重複発生してしまう。Futureをフィールドに
  // 保持し、キャッシュクリア（_cachedDocs = null）のタイミングでのみ
  // 作り直すようにする。
  async.Future<List<Map<String, dynamic>>>? _queryFuture;
  bool _isOfflineFallback = false;
  DateTime? _offlineFallbackFetchedAt;
  final currencyFormat = NumberFormat('#,###');
  String _sortBy = 'display_order';
  static Map<String, bool> _globalFilterGenre = {};
  static double _globalFilterPriceMin = 0;
  static double _globalFilterPriceMax = 20000;
  static bool _globalFilterIndividualWrapping = false;
  static bool _globalFilterRoomTemperature = false;
  static bool _globalFilterOnline = false;
  static bool _globalFilterAlcohol = false;
  static bool _globalFilterLimited = false;
  static bool _globalFilterPhysicalStore = false;
  @override
  bool get wantKeepAlive => true;

// ローカル変数をglobal変数で初期化
  Map<String, bool> get _filterGenre => _globalFilterGenre;
  set _filterGenre(Map<String, bool> value) => _globalFilterGenre = value;

  double get _filterPriceMin => _globalFilterPriceMin;
  set _filterPriceMin(double value) => _globalFilterPriceMin = value;

  double get _filterPriceMax => _globalFilterPriceMax;
  set _filterPriceMax(double value) => _globalFilterPriceMax = value;

  bool get _filterIndividualWrapping => _globalFilterIndividualWrapping;
  set _filterIndividualWrapping(bool value) =>
      _globalFilterIndividualWrapping = value;

  bool get _filterRoomTemperature => _globalFilterRoomTemperature;
  set _filterRoomTemperature(bool value) =>
      _globalFilterRoomTemperature = value;

  bool get _filterOnline => _globalFilterOnline;
  set _filterOnline(bool value) => _globalFilterOnline = value;

  bool get _filterAlcohol => _globalFilterAlcohol;
  set _filterAlcohol(bool value) => _globalFilterAlcohol = value;

  bool get _filterLimited => _globalFilterLimited;
  set _filterLimited(bool value) => _globalFilterLimited = value;

  bool get _filterPhysicalStore => _globalFilterPhysicalStore;
  set _filterPhysicalStore(bool value) => _globalFilterPhysicalStore = value;

  static bool _globalFilterPrefsLoaded = false;
  static const String _filterPrefsKey = 'home_filter_prefs_v1';

  @override
  void initState() {
    super.initState();
    _loadFilterPrefs();
  }

  // 前回使ったフィルター・並び替え条件を復元する（genreごとのタブ全てで呼ばれるが、
  // フィルター本体はタブ間で共有のstatic変数のため最初の1回だけ反映すればよい。
  // 並び替えはタブごとに独立した状態なので毎回反映する）。
  Future<void> _loadFilterPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_filterPrefsKey);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;

      if (!_globalFilterPrefsLoaded) {
        _globalFilterPrefsLoaded = true;
        _globalFilterPriceMin =
            (data['filterPriceMin'] as num?)?.toDouble() ?? _globalFilterPriceMin;
        _globalFilterPriceMax =
            (data['filterPriceMax'] as num?)?.toDouble() ?? _globalFilterPriceMax;
        _globalFilterIndividualWrapping =
            data['filterIndividualWrapping'] as bool? ?? false;
        _globalFilterRoomTemperature =
            data['filterRoomTemperature'] as bool? ?? false;
        _globalFilterOnline = data['filterOnline'] as bool? ?? false;
        _globalFilterAlcohol = data['filterAlcohol'] as bool? ?? false;
        _globalFilterLimited = data['filterLimited'] as bool? ?? false;
        _globalFilterPhysicalStore = data['filterPhysicalStore'] as bool? ?? false;
        final genreMap = data['filterGenre'] as Map<String, dynamic>?;
        if (genreMap != null) {
          _globalFilterGenre = genreMap.map((k, v) => MapEntry(k, v as bool));
        }
      }

      final savedSort = data['sortBy'] as String?;
      if (savedSort != null && mounted) {
        setState(() {
          _sortBy = savedSort;
          _cachedDocs = null;
          _queryFuture = null;
        });
      }
    } catch (e) {
      homeLogger.warning('フィルター条件の復元に失敗: $e');
    }
  }

  Future<void> _saveFilterPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = {
        'filterGenre': _filterGenre,
        'filterPriceMin': _filterPriceMin,
        'filterPriceMax': _filterPriceMax,
        'filterIndividualWrapping': _filterIndividualWrapping,
        'filterRoomTemperature': _filterRoomTemperature,
        'filterOnline': _filterOnline,
        'filterAlcohol': _filterAlcohol,
        'filterLimited': _filterLimited,
        'filterPhysicalStore': _filterPhysicalStore,
        'sortBy': _sortBy,
      };
      await prefs.setString(_filterPrefsKey, jsonEncode(data));
    } catch (e) {
      homeLogger.warning('フィルター条件の保存に失敗: $e');
    }
  }

// 並び替えオプション
  static const List<Map<String, String>> _sortOptions = [
    //   {'value': 'item_rating', 'label': '評価が高い順'},
    {'value': 'display_order', 'label': 'おすすめ順'},
    {'value': 'item_price_low', 'label': '価格の安い順'},
    {'value': 'item_price_high', 'label': '価格の高い順'},
    {'value': 'brand_name', 'label': 'ブランド名順'},
  ];

// ソートフィールドを取得
  String get _sortField {
    if (_sortBy.startsWith('item_price')) return 'item_price10percent';
    if (_sortBy == 'display_order') return 'item_display_order';
    return _sortBy;
  }

  bool get _sortDescending {
    switch (_sortBy) {
      case 'item_price_high':
        return true; // 降順
      case 'brand_name':
      case 'item_price_low':
      case 'display_order':
        return false; // 昇順
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        _buildFilterAndSortRow(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _handleRefresh,
            child: _cachedDocs == null
                ? FutureBuilder<List<Map<String, dynamic>>>(
                    future: _queryFuture ??= _getFilteredQuery(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return buildItemListSkeleton();
                      }
                      if (snapshot.hasError) {
                        return const Center(child: Text('エラーが発生しました'));
                      }
                      if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.only(top: 80),
                            child: Text(
                              '該当する商品が見つかりませんでした',
                              style: TextStyle(
                                  fontSize: 15, color: AppColors.blackLight),
                            ),
                          ),
                        );
                      }

                      _cachedDocs = snapshot.data!;
                      return Column(
                        children: [
                          _buildOfflineFallbackBanner(),
                          Expanded(child: _buildItemList(_cachedDocs!)),
                        ],
                      );
                    },
                  )
                : Column(
                    children: [
                      _buildOfflineFallbackBanner(),
                      Expanded(child: _buildItemList(_cachedDocs!)),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  async.Future<void> _handleRefresh() async {
    setState(() {
      _cachedDocs = null; // キャッシュをクリア
      _queryFuture = null;
    });

    await async.Future.delayed(const Duration(milliseconds: 500)); // ローディング表示
  }

  Widget _buildItemList(List<Map<String, dynamic>> docs) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _applyClientSideFilters(docs),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return buildItemListSkeleton();
        }

        if (snapshot.hasError) {
          return const Center(child: Text('エラーが発生しました'));
        }

        final filteredDocs = snapshot.data ?? [];

        if (filteredDocs.isEmpty) {
          return const Center(child: Text('条件に合う商品が見つかりません'));
        }

        // 広告(現状Webでは常に無効)が有効な場合は、2列グリッドでの広告挿入を
        // 作り込む価値が薄いため、従来通りの1列+広告リストにフォールバックする。
        if (AdUtils.adsEnabled) {
          return ListView.builder(
            itemCount: AdUtils.calculateListItemCount(filteredDocs.length),
            itemBuilder: (context, index) {
              if (AdUtils.shouldShowAdAt(index)) {
                return AdUtils.buildAdBanner();
              }
              final itemIndex = AdUtils.getActualItemIndex(index);
              if (itemIndex >= filteredDocs.length) {
                return const SizedBox.shrink();
              }
              final item = filteredDocs[itemIndex];
              return ItemCard(
                item: item,
                itemId: item['item_id']?.toString() ?? '',
                index: itemIndex,
                isDesktop: true,
                onFavoriteChanged: () {},
                onTap: () => _openItemDetail(item),
              );
            },
          );
        }

        return buildTwoColumnCardGrid([
          for (int itemIndex = 0; itemIndex < filteredDocs.length; itemIndex++)
            (isDesktop) {
              final item = filteredDocs[itemIndex];
              return ItemCard(
                item: item,
                itemId: item['item_id']?.toString() ?? '',
                index: itemIndex,
                isDesktop: isDesktop,
                onFavoriteChanged: () {},
                onTap: () => _openItemDetail(item),
              );
            },
        ]);
      },
    );
  }

  Future<void> _openItemDetail(Map<String, dynamic> item) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ItemDetailScreen(itemId: item['item_id']?.toString() ?? ''),
      ),
    );
    if (result == true) setState(() {});
  }

  async.Future<List<Map<String, dynamic>>> _applyClientSideFilters(
      List<Map<String, dynamic>> docs) async {
    return _filterDocsSync(docs);
  }

  // _applyClientSideFiltersの同期版（実際には待機処理を含まないため、
  // 件数表示などbuild内から同期的に呼べるようロジックを共通化している）。
  List<Map<String, dynamic>> _filterDocsSync(List<Map<String, dynamic>> docs) {
    List<Map<String, dynamic>> filteredDocs = [];
    for (var item in docs) {
// カテゴリーフィルタリング（特定のカテゴリータブの場合）
      if (widget.genre != 'all') {
        final category = item['item_category'] as String? ?? '';
        final categoryList = category.split(',').map((e) => e.trim()).toList();
        if (!categoryList.contains(widget.genre)) {
          continue;
        }
      }

      // 追加のカテゴリーフィルタリング（allタブでフィルタが適用されている場合）
      if (widget.genre == 'all' && _filterGenre.isNotEmpty) {
        final selectedGenres = _filterGenre.entries
            .where((entry) => entry.value)
            .map((entry) => entry.key)
            .toList();
        if (selectedGenres.isNotEmpty) {
          final category = item['item_category'] as String? ?? '';
          final categoryList =
              category.split(',').map((e) => e.trim()).toList();
          bool hasMatchingGenre =
              selectedGenres.any((g) => categoryList.contains(g));
          if (!hasMatchingGenre) {
            continue;
          }
        }
      }

      // 価格フィルター
      final price = (item['item_price10percent'] as num?)?.toDouble() ?? 0;
      if (price < _filterPriceMin || price > _filterPriceMax) {
        continue;
      }

      if (_filterIndividualWrapping) {
        final value = item['item_individualwrapping'];
        if (value != "1" && value != 1 && value != true) continue;
      }

      if (_filterRoomTemperature) {
        final value = item['item_roomtemperature'];
        if (value != "1" && value != 1 && value != true) continue;
      }

      if (_filterOnline) {
        final value = item['item_online'];
        if (value != "1" && value != 1 && value != true) continue;
      }

      if (_filterAlcohol) {
        final value = item['item_alcohol'];
        if (value != "1" && value != 1 && value != true) continue;
      }

      if (_filterLimited) {
        final value = item['item_limited'];
        if (value != "1" && value != 1 && value != true) continue;
      }

      if (_filterPhysicalStore) {
        final value = item['item_physicalstore'];
        if (value != "1" && value != 1 && value != true) continue;
      }

      filteredDocs.add(item);
    }

    return filteredDocs;
  }

  Widget _buildFilterAndSortRow() {
    final count =
        _cachedDocs != null ? _filterDocsSync(_cachedDocs!).length : null;
    return Container(
      // カード左右端(20px)と揃える。下の余白はカードグリッド側にほぼ
      // 任せ、ここでは最小限(タップ領域44pxが確保できる上だけ)にする。
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Row(
        children: [
          if (count != null) ...[
            Text(
              '$count件',
              style: const TextStyle(fontSize: 12, color: AppColors.blackLight),
            ),
            const SizedBox(width: 8),
          ],
          // アクティブフィルターの横スクロール表示
          if (_hasActiveFilters())
            Expanded(child: _buildActiveFilters())
          else
            const Expanded(child: SizedBox()),
          // フィルター・ソートボタン行(アイコンのみ。日本語ラベルは付けない。
          // タップ領域は44×44px以上を確保する)。
          Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Tooltip(
                  message: 'フィルタリング',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _openFilterDialog,
                    child: const Center(
                      child: Icon(
                        Icons.filter_list_alt,
                        color: AppColors.blackLight,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 44,
                height: 44,
                child: PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.sort,
                    color: AppColors.blackLight,
                    size: 20,
                  ),
                  tooltip: '並び替え',
                  padding: EdgeInsets.zero,
                  onSelected: (value) {
                    setState(() {
                      _sortBy = value;
                      _cachedDocs = null;
                      _queryFuture = null;
                    });
                    _saveFilterPrefs();
                  },
                  itemBuilder: (context) => _sortOptions.map((option) {
                    return PopupMenuItem<String>(
                      value: option['value'],
                      child: Row(
                        children: [
                          Icon(
                            Icons.check,
                            size: 16,
                            color: _sortBy == option['value']
                                ? Theme.of(context).primaryColor
                                : Colors.transparent,
                          ),
                          const SizedBox(width: 8),
                          Text(option['label']!,
                              style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool _hasActiveFilters() {
    final hasGenreFilter = _filterGenre.values.any((selected) => selected);
    final hasPriceFilter = _filterPriceMin > 0 || _filterPriceMax < 20000;
    final hasOtherFilter =
        _filterIndividualWrapping ||
            _filterRoomTemperature ||
            _filterOnline ||
            _filterAlcohol ||
            _filterLimited ||
            _filterPhysicalStore;
//    final hasRatingFilter = _filterRatingMin > 1 || _filterRatingMax < 5;
    return hasGenreFilter || hasPriceFilter || hasOtherFilter /*|| hasRatingFilter*/;
  }

  Widget _buildActiveFilters() {
    List<Widget> filterChips = [];

    // カテゴリーフィルター（allタブの時のみ表示）
    if (widget.genre == 'all') {
      _filterGenre.forEach((genre, isSelected) {
        if (isSelected) {
          filterChips.add(_buildFilterChip(
            label: genre,
            onRemove: () {
              setState(() {
                _filterGenre[genre] = false;
              });
              _saveFilterPrefs();
            },
          ));
        }
      });
    }

    // 価格フィルター
    if (_filterPriceMin > 0 || _filterPriceMax < 20000) {
      String priceLabel = '';
      if (_filterPriceMin > 0 && _filterPriceMax < 20000) {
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
            _filterPriceMax = 20000;
          });
          _saveFilterPrefs();
        },
      ));
    }

    if (_filterIndividualWrapping) {
      filterChips.add(_buildFilterChip(
        label: CommonWidgets.conditionLabels['個包装']!['yes']!,
        onRemove: () {
          setState(() {
            _filterIndividualWrapping = false;
          });
          _saveFilterPrefs();
        },
      ));
    }

    if (_filterRoomTemperature) {
      filterChips.add(_buildFilterChip(
        label: CommonWidgets.conditionLabels['常温']!['yes']!,
        onRemove: () {
          setState(() {
            _filterRoomTemperature = false;
          });
          _saveFilterPrefs();
        },
      ));
    }

    if (_filterOnline) {
      filterChips.add(_buildFilterChip(
        label: CommonWidgets.conditionLabels['オンライン購入']!['yes']!,
        onRemove: () {
          setState(() {
            _filterOnline = false;
          });
          _saveFilterPrefs();
        },
      ));
    }

    if (_filterAlcohol) {
      filterChips.add(_buildFilterChip(
        label: CommonWidgets.conditionLabels['洋酒']!['yes']!,
        onRemove: () {
          setState(() {
            _filterAlcohol = false;
          });
          _saveFilterPrefs();
        },
      ));
    }

    if (_filterLimited) {
      filterChips.add(_buildFilterChip(
        label: CommonWidgets.conditionLabels['限定']!['yes']!,
        onRemove: () {
          setState(() {
            _filterLimited = false;
          });
          _saveFilterPrefs();
        },
      ));
    }

    if (_filterPhysicalStore) {
      filterChips.add(_buildFilterChip(
        label: CommonWidgets.conditionLabels['実店舗']!['yes']!,
        onRemove: () {
          setState(() {
            _filterPhysicalStore = false;
          });
          _saveFilterPrefs();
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
    final primary = Theme.of(context).primaryColor;
    return Container(
      decoration: BoxDecoration(
        color: primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          GestureDetector(
            onTap: onRemove,
            child: Container(
              padding: const EdgeInsets.all(4),
              margin: const EdgeInsets.only(left: 4, right: 4),
              child: Icon(
                Icons.close,
                size: 14,
                color: primary.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // フィルター・並び替えは取得済みの全件に対してクライアント側で行っているため、
  // 現状は真のページングではなく安全のための上限のみ設定している
  // （価格帯フィルターの上下限や利用可能なカテゴリー一覧などをクライアント側で
  // 算出しているため、サーバー側ページングにするには設計変更が必要）。
  static const int _maxItemsFetched = 1000;

  // Home一覧はジャンル・タブに関わらず同じ「表示対象の全件」を取得し、
  // ジャンル絞り込みは_applyClientSideFiltersでクライアント側に行っているため、
  // オフラインキャッシュもタブごとに分けず単一のキーで共有する。
  static const String _itemsCacheKey = 'home_items_cache';
  static const String _itemsCacheFetchedAtKey = 'home_items_cache_fetched_at';

  int _compareForCache(Map<String, dynamic> a, Map<String, dynamic> b) {
    final field = _sortField;
    final av = a[field];
    final bv = b[field];
    int cmp;
    if (av == null && bv == null) {
      cmp = 0;
    } else if (av == null) {
      cmp = -1;
    } else if (bv == null) {
      cmp = 1;
    } else if (av is num && bv is num) {
      cmp = av.compareTo(bv);
    } else {
      cmp = av.toString().compareTo(bv.toString());
    }
    return _sortDescending ? -cmp : cmp;
  }

  async.Future<List<Map<String, dynamic>>> _getFilteredQuery() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final data = await supabase
          .from('item')
          .select('*, brand(brand_name)')
          .eq('item_show_on_home', true)
          .order(_sortField, ascending: !_sortDescending)
          .limit(_maxItemsFetched);
      final result = List<Map<String, dynamic>>.from(data)
          .map(flattenItemBrandName)
          .toList();
      _isOfflineFallback = false;
      await prefs.setString(_itemsCacheKey, jsonEncode(result));
      await prefs.setInt(
          _itemsCacheFetchedAtKey, DateTime.now().millisecondsSinceEpoch);
      return result;
    } catch (e) {
      final cached = prefs.getString(_itemsCacheKey);
      if (cached == null) rethrow;
      final list = (jsonDecode(cached) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      list.sort(_compareForCache);
      _isOfflineFallback = true;
      final fetchedAtMs = prefs.getInt(_itemsCacheFetchedAtKey);
      _offlineFallbackFetchedAt = fetchedAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(fetchedAtMs);
      return list;
    }
  }

  Widget _buildOfflineFallbackBanner() {
    if (!_isOfflineFallback) return const SizedBox.shrink();
    final fetchedAt = _offlineFallbackFetchedAt;
    final label = fetchedAt == null
        ? 'オフラインのため最新の情報を取得できません。'
        : 'オフラインのため最新の情報を取得できません（最終取得: '
            '${DateFormat('M/d HH:mm').format(fetchedAt)}）。';
    return Container(
      width: double.infinity,
      color: AppColors.greyLight,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        label,
        style: const TextStyle(fontSize: 11, color: AppColors.blackLight),
      ),
    );
  }

  async.Future<void> _openFilterDialog() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => HomeFilterDialog(
        currentFilterGenre: _filterGenre, // 常に現在のフィルター状態を渡す
        currentPriceMin: _filterPriceMin,
        currentPriceMax: _filterPriceMax,
        currentIndividualWrapping: _filterIndividualWrapping,
        currentRoomTemperature: _filterRoomTemperature,
        currentOnline: _filterOnline,
        currentAlcohol: _filterAlcohol,
        currentLimited: _filterLimited,
        currentPhysicalStore: _filterPhysicalStore,
        isAllTab: widget.genre == 'all', // allタブかどうかを新しいパラメータで渡す
      ),
    );
    if (result != null) {
      setState(() {
        if (widget.genre == 'all') {
          _filterGenre = result['filterGenre'];
        }
        _filterPriceMin = result['filterPriceMin'];
        _filterPriceMax = result['filterPriceMax'];
        _filterIndividualWrapping = result['filterIndividualWrapping'] ?? false;
        _filterRoomTemperature = result['filterRoomTemperature'] ?? false;
        _filterOnline = result['filterOnline'] ?? false;
        _filterAlcohol = result['filterAlcohol'] ?? false;
        _filterLimited = result['filterLimited'] ?? false;
        _filterPhysicalStore = result['filterPhysicalStore'] ?? false;
        _cachedDocs = null;
        _queryFuture = null;
      });
      _saveFilterPrefs();
    }
  }
}

/// 横方向に光が走るプレースホルダー矩形（読み込み中のカードの形を示す）。
class _ShimmerBox extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius borderRadius;
  const _ShimmerBox({
    this.width,
    required this.height,
    this.borderRadius = BorderRadius.zero,
  });

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final dx = (_controller.value * 3) - 1.5;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius,
            gradient: LinearGradient(
              begin: Alignment(dx - 1, 0),
              end: Alignment(dx + 1, 0),
              colors: const [
                Color(0xFFECECEC),
                Color(0xFFF6F6F6),
                Color(0xFFECECEC),
              ],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}

/// Search/Favの商品カードを2列グリッドで並べる共通レイアウト。
/// 列数は常に2列(カラム幅によらず、スマホ375pxでも2列)。カラム幅
/// (ResponsiveWidthBoxで最大760pxに制限された、この一覧自身の利用可能幅)が
/// 600px以上かどうかで「デスクトップ/スマホ」の余白・列間を切り替える。
/// デスクトップ: 左右余白なし・列間16px。スマホ: 左右余白20px・列間12px。
/// 行間はどちらも20px。
Widget buildTwoColumnCardGrid(
    List<Widget Function(bool isDesktop)> cardBuilders) {
  return _TwoColumnCardGrid(cardBuilders: cardBuilders);
}

class _TwoColumnCardGrid extends StatefulWidget {
  final List<Widget Function(bool isDesktop)> cardBuilders;
  const _TwoColumnCardGrid({required this.cardBuilders});

  @override
  State<_TwoColumnCardGrid> createState() => _TwoColumnCardGridState();
}

class _TwoColumnCardGridState extends State<_TwoColumnCardGrid> {
  // 一覧末尾の飾り(機能7)は、スクロールしないと辿り着けないほどの件数が
  // ある時だけ表示する。ScrollMetricsNotificationでmaxScrollExtentを
  // 監視し、0より大きければ(=スクロール可能であれば)表示を許可する。
  bool _showEndFooter = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 600;
        final hGap = isDesktop ? 16.0 : 12.0;
        // カラム左右余白は常に20px(カード幅約352px・列間16pxとなる値)。
        const hPad = 20.0;
        final rowCount = (widget.cardBuilders.length / 2).ceil();
        return NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            final canScroll = notification.metrics.maxScrollExtent > 0;
            if (canScroll != _showEndFooter) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _showEndFooter = canScroll);
              });
            }
            return false;
          },
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(hPad, 0, hPad, 12),
            itemCount: rowCount + 1,
            itemBuilder: (context, index) {
              if (index == rowCount) {
                return _showEndFooter
                    ? const EndOfListFooter()
                    : const SizedBox.shrink();
              }
              final rowIndex = index;
              final i = rowIndex * 2;
              final hasRight = i + 1 < widget.cardBuilders.length;
              return Padding(
                padding: EdgeInsets.only(
                    bottom: rowIndex == rowCount - 1 ? 0 : 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: widget.cardBuilders[i](isDesktop)),
                    SizedBox(width: hGap),
                    Expanded(
                      child: hasRight
                          ? widget.cardBuilders[i + 1](isDesktop)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// ItemCardと同じ寸法のプレースホルダー。読み込み完了前にカードの形を先に見せ、
/// 体感速度を上げるためのもの（内容はShimmerBoxで表現する。レイアウトシフトを
/// 避けるため、画像のアスペクト比やテキスト部の行数は実カードと揃えてある）。
class ItemCardSkeleton extends StatelessWidget {
  final bool isDesktop;
  const ItemCardSkeleton({super.key, this.isDesktop = true});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: isDesktop ? 3 / 2 : 4 / 3,
          child: const _ShimmerBox(
            width: double.infinity,
            height: double.infinity,
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
        ),
        const SizedBox(height: 12),
        _ShimmerBox(
          width: isDesktop ? 90 : 70,
          height: 11,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
        const SizedBox(height: 4),
        _ShimmerBox(
          width: double.infinity,
          height: isDesktop ? 15 : 14,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
        const SizedBox(height: 4),
        _ShimmerBox(
          width: isDesktop ? 180 : 110,
          height: isDesktop ? 15 : 14,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
        const SizedBox(height: 8),
        _ShimmerBox(
          width: 70,
          height: 13,
          borderRadius: const BorderRadius.all(Radius.circular(4)),
        ),
      ],
    );
  }
}

/// 一覧の読み込み中に表示するスケルトンリスト(実カードと同じ2列グリッド)。
Widget buildItemListSkeleton({int count = 4}) {
  return buildTwoColumnCardGrid([
    for (int i = 0; i < count; i++)
      (isDesktop) => ItemCardSkeleton(isDesktop: isDesktop),
  ]);
}

class ItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final String itemId;
  final int index;
  final bool isDesktop;
  final VoidCallback? onFavoriteChanged;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectionMode;
  final bool selected;

  const ItemCard({
    super.key,
    required this.item,
    required this.itemId,
    required this.index,
    required this.isDesktop,
    this.onFavoriteChanged,
    this.onTap,
    this.onLongPress,
    this.selectionMode = false,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final currencyFormat = NumberFormat('#,###');

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      // カード自体には枠・影を付けない(区切りはグリッドの余白のみ)。
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              _buildItemImages(context, item),
              Positioned(
                top: 4,
                right: 4,
                child: IgnorePointer(
                  ignoring: selectionMode,
                  child: FavoriteButton(
                    itemId: itemId,
                    onFavoriteChanged: onFavoriteChanged ?? () {},
                    size: 18,
                    tapTargetSize: 44,
                    circleDiameter: 32,
                  ),
                ),
              ),
              if (selectionMode)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? Theme.of(context).primaryColor
                          : Colors.white,
                      border: Border.all(
                        color: selected
                            ? Theme.of(context).primaryColor
                            : AppColors.greyDark,
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _buildItemText(context, currencyFormat, item),
        ],
      ),
    );
  }

  Widget _buildItemImages(BuildContext context, Map<String, dynamic> item) {
    final ownImages = ItemImageService.ownImageUrls(item);
    if (ownImages.isNotEmpty) {
      return _buildImageBand(context, ownImages, item);
    }
    return FutureBuilder<List<String>>(
      future: ItemImageService.resolveImageUrls(item),
      builder: (context, snapshot) {
        final imageUrls = snapshot.data ?? [];
        return _buildImageBand(context, imageUrls, item);
      },
    );
  }

  Widget _buildImageBand(
      BuildContext context, List<String> imageUrls, Map<String, dynamic> item) {
    return CardImageBand(
      imageUrls: imageUrls,
      categories: [item['item_category'] as String?],
      borderRadius: 8,
      // デスクトップは3:2、スマホは4:3。
      aspectRatio: isDesktop ? 3 / 2 : 4 / 3,
      imageBuilder: (context, url) => CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        fadeInDuration: const Duration(milliseconds: 250),
        placeholder: (context, url) => const Center(
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        errorWidget: (context, url, error) => Container(
          color: AppColors.greyLight,
          child: const Center(
            child: Icon(Icons.image_not_supported_outlined,
                size: 40, color: AppColors.greyDark),
          ),
        ),
        memCacheWidth: 400,
        memCacheHeight: 400,
        maxWidthDiskCache: 400,
        maxHeightDiskCache: 400,
      ),
    );
  }

  Widget _buildItemText(BuildContext context, NumberFormat currencyFormat,
      Map<String, dynamic> item) {
    final brandName = item['brand_name'] as String?;
    final price = item['item_price10percent'] as num?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (brandName != null && brandName.isNotEmpty)
          Text(
            brandName,
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 11 * 0.12,
              color: Theme.of(context).primaryColor.withValues(alpha: 0.7),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        const SizedBox(height: 4),
        Text(
          item['item_name'] as String? ?? '',
          style: TextStyle(
            fontSize: isDesktop ? 15 : 14,
            color: AppColors.blackDark,
            height: 1.4,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              price != null ? '¥ ${currencyFormat.format(price)}' : '—',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.blackDark,
              ),
            ),
            const SizedBox(width: 3),
            const Text(
              '（税込）',
              style: TextStyle(fontSize: 11, color: AppColors.blackLight),
            ),
          ],
        ),
      ],
    );
  }
}

class HomeFilterDialog extends StatefulWidget {
  final Map<String, bool> currentFilterGenre;
  final double currentPriceMin;
  final double currentPriceMax;
  final bool currentIndividualWrapping;
  final bool currentRoomTemperature;
  final bool currentOnline;
  final bool currentAlcohol;
  final bool currentLimited;
  final bool currentPhysicalStore;
  final bool isAllTab;

  const HomeFilterDialog({
    super.key,
    required this.currentFilterGenre,
    required this.currentPriceMin,
    required this.currentPriceMax,
    required this.currentIndividualWrapping,
    required this.currentRoomTemperature,
    required this.currentOnline,
    required this.currentAlcohol,
    required this.currentLimited,
    required this.currentPhysicalStore,
    required this.isAllTab,
  });

  @override
  State<HomeFilterDialog> createState() => _HomeFilterDialogState();
}

class _HomeFilterDialogState extends State<HomeFilterDialog> {
  late Map<String, bool> _tempFilterGenre;
  late RangeValues _tempFilterPriceRange;
  late bool _tempIndividualWrapping;
  late bool _tempRoomTemperature;
  late bool _tempOnline;
  late bool _tempAlcohol;
  late bool _tempLimited;
  late bool _tempPhysicalStore;
  late Future<List<String>> _genresFuture;
/*  late RangeValues _tempFilterRatingRange; */

  @override
  void initState() {
    super.initState();
    _tempFilterGenre = Map.from(widget.currentFilterGenre);
    _tempFilterPriceRange =
        RangeValues(widget.currentPriceMin, widget.currentPriceMax);
    _tempIndividualWrapping = widget.currentIndividualWrapping;
    _tempRoomTemperature = widget.currentRoomTemperature;
    _tempOnline = widget.currentOnline;
    _tempAlcohol = widget.currentAlcohol;
    _tempLimited = widget.currentLimited;
    _tempPhysicalStore = widget.currentPhysicalStore;
    _genresFuture = _getAvailableGenres();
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
              color: AppColors.blackDark.withValues(alpha: 0.15),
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
                      color: Theme.of(context).primaryColor,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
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
                          color: AppColors.blackLight,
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
                    // カテゴリーフィルター（allタブの時のみ表示）
                    if (widget.isAllTab) ...[
                      _buildGenreFilter(),
                      const SizedBox(height: 24),
                    ],
                    _buildPriceFilter(),
                    const SizedBox(height: 24),
                    _buildOtherConditionsFilter(),
/*                    const SizedBox(height: 24),
                    _buildRatingFilter(), */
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
                          'filterPriceMin':
                              _tempFilterPriceRange.start.clamp(0, 20000),
                          'filterPriceMax':
                              _tempFilterPriceRange.end.clamp(0, 20000),
                          'filterIndividualWrapping': _tempIndividualWrapping,
                          'filterRoomTemperature': _tempRoomTemperature,
                          'filterOnline': _tempOnline,
                          'filterAlcohol': _tempAlcohol,
                          'filterLimited': _tempLimited,
                          'filterPhysicalStore': _tempPhysicalStore,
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

  Widget _buildGenreFilter() {
    return FutureBuilder<List<String>>(
      future: _genresFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const CircularProgressIndicator();
        }

        final genres = snapshot.data ?? [];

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
            const SizedBox(height: 12),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: genres.map((genre) {
                final isSelected = _tempFilterGenre[genre] ?? false;
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () =>
                        setState(() => _tempFilterGenre[genre] = !isSelected),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Theme.of(context)
                                .primaryColor
                                .withValues(alpha: 0.12)
                            : AppColors.greyLight,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? Theme.of(context).primaryColor
                              : AppColors.greyLight,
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
      },
    );
  }

  Future<List<String>> _getAvailableGenres() async {
    try {
      final data = await supabase.from('item').select('item_category');
      Set<String> genres = {};

      for (var item in data) {
        final genreString = item['item_category'] as String?;
        if (genreString != null && genreString.isNotEmpty) {
          final genreList =
              genreString.split(',').map((e) => e.trim()).toList();
          genres.addAll(genreList);
        }
      }

      return genres.toList()..sort();
    } catch (e) {
      homeLogger.warning('Error getting available genres: $e');
      return [];
    }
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
            color: AppColors.greyLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.greyLight),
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
                          : '¥${NumberFormat('#,###').format(_tempFilterPriceRange.start.toInt())}',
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
                          : '¥${NumberFormat('#,###').format(_tempFilterPriceRange.end.toInt())}',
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

  Widget _buildOtherConditionsFilter() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'その他条件',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.blackLight,
          ),
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (context) => Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: CommonWidgets.buildConditionChip(
                      context,
                      '個包装',
                      _tempIndividualWrapping ? 'yes' : 'unknown',
                      constrainText: true,
                      onTap: () => setState(
                          () => _tempIndividualWrapping = !_tempIndividualWrapping),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CommonWidgets.buildConditionChip(
                      context,
                      '常温',
                      _tempRoomTemperature ? 'yes' : 'unknown',
                      constrainText: true,
                      onTap: () => setState(
                          () => _tempRoomTemperature = !_tempRoomTemperature),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: CommonWidgets.buildConditionChip(
                      context,
                      'オンライン購入',
                      _tempOnline ? 'yes' : 'unknown',
                      constrainText: true,
                      onTap: () => setState(() => _tempOnline = !_tempOnline),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CommonWidgets.buildConditionChip(
                      context,
                      '洋酒',
                      _tempAlcohol ? 'yes' : 'unknown',
                      constrainText: true,
                      onTap: () => setState(() => _tempAlcohol = !_tempAlcohol),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: CommonWidgets.buildConditionChip(
                      context,
                      '限定',
                      _tempLimited ? 'yes' : 'unknown',
                      constrainText: true,
                      onTap: () => setState(() => _tempLimited = !_tempLimited),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: CommonWidgets.buildConditionChip(
                      context,
                      '実店舗',
                      _tempPhysicalStore ? 'yes' : 'unknown',
                      constrainText: true,
                      onTap: () => setState(() => _tempPhysicalStore = !_tempPhysicalStore),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

}

class ItemDetailScreen extends StatefulWidget {
  final String itemId;

  const ItemDetailScreen({super.key, required this.itemId});

  @override
  _ItemDetailScreenState createState() => _ItemDetailScreenState();
}

/// 商品詳細画面のギャラリーに並ぶ1枚（公式画像／運営承認済みの
/// ユーザー投稿写真）。
class _GalleryImage {
  final String url;
  final bool isCommunity;
  final String? useritemId;
  final int? price;
  final String? yearMonth;

  const _GalleryImage({
    required this.url,
    this.isCommunity = false,
    this.useritemId,
    this.price,
    this.yearMonth,
  });
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  final NumberFormat currencyFormat = NumberFormat('#,###');
  final PageController _pageController = PageController();
  int _currentImageIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentImageIndex = 0;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (bool didPop) {
        if (!didPop) {
          Navigator.of(context).pop(true);
        }
      },
      child: FutureBuilder<Map<String, dynamic>>(
        future: supabase
            .from('item')
            .select('*, brand(brand_name)')
            .eq('item_id', widget.itemId)
            .single()
            .then(flattenItemBrandName),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Scaffold(
              backgroundColor: AppColors.greyLight,
              appBar: AppBar(
                leadingWidth: responsiveLeadingWidth(context),
                leading: Padding(
                  padding: EdgeInsets.only(left: responsiveSidePadding(context)),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ),
              ),
              body: const Center(child: CircularProgressIndicator()),
            );
          }

          if (snapshot.hasError || !snapshot.hasData) {
            return Scaffold(
              backgroundColor: AppColors.greyLight,
              appBar: AppBar(
                leadingWidth: responsiveLeadingWidth(context),
                leading: Padding(
                  padding: EdgeInsets.only(left: responsiveSidePadding(context)),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ),
              ),
              body: const Center(child: Text('商品が見つかりません')),
            );
          }

          final item = snapshot.data!;

          return Scaffold(
            backgroundColor: AppColors.greyLight,
            appBar: AppBar(
              elevation: 0,
              shadowColor: AppColors.shadowColor,
              surfaceTintColor: Colors.transparent,
              // タイトル左端をカラム左端から64px以内(矢印の右16px)に収める。
              titleSpacing: 16,
              leadingWidth: responsiveLeadingWidth(context),
              leading: Padding(
                padding: EdgeInsets.only(left: responsiveSidePadding(context)),
                child: IconButton(
                  icon: Icon(Icons.arrow_back, color: Theme.of(context).primaryColor),
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
              title: Text(
                item['item_name'] as String? ?? '',
                style: TextStyle(
                  color: Theme.of(context).primaryColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            body: ResponsiveWidthBox(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildImageSectionAsync(item),
                    _buildContentSection(item),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildImageSectionAsync(Map<String, dynamic> item) {
    final ownImages = ItemImageService.ownImageUrls(item);
    return FutureBuilder<List<CommunityPhoto>>(
      future: ItemImageService.resolveApprovedCommunityPhotos(item),
      builder: (context, snapshot) {
        final communityPhotos = snapshot.data ?? [];
        final images = <_GalleryImage>[
          for (final url in ownImages) _GalleryImage(url: url),
          for (final photo in communityPhotos)
            for (final url in photo.urls)
              _GalleryImage(
                url: url,
                isCommunity: true,
                useritemId: photo.useritemId,
                price: photo.price,
                yearMonth: photo.yearMonth,
              ),
        ];
        return _buildImageSection(item, images);
      },
    );
  }

  Future<void> _reportPhoto(String useritemId) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('写真を通報'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('不適切と思われる写真を運営に報告します。理由があればご記入ください（任意）。',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            TextField(
              controller: reasonCtrl,
              maxLength: 200,
              maxLines: 3,
              decoration: const InputDecoration(hintText: '理由（任意）'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('通報する')),
        ],
      ),
    );
    final reason = reasonCtrl.text;
    reasonCtrl.dispose();
    if (confirmed != true) return;

    try {
      await supabase.from('inquiry').insert({
        'inquiry_type': 'photo_report',
        'useritem_id': useritemId,
        'inquiry_content': 'useritem_id: $useritemId の写真を通報\n理由: ${reason.isEmpty ? '(未記入)' : reason}',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('通報しました。ご協力ありがとうございます。')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('通報に失敗しました: $e')),
      );
    }
  }

  Widget _buildImageSection(Map<String, dynamic> item, List<_GalleryImage> images) {
    final imageCount = images.length;

    if (images.isEmpty) {
      return CategoryPlaceholder(
        category: item['item_category'] as String?,
        height: 300,
      );
    }
    final current = images[_currentImageIndex.clamp(0, images.length - 1)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildImageCarousel(item, images, imageCount),
        if (current.isCommunity) _buildCommunityPhotoCaption(current),
      ],
    );
  }

  Widget _buildImageCarousel(
      Map<String, dynamic> item, List<_GalleryImage> images, int imageCount) {
    final communityUseritemId =
        images[_currentImageIndex.clamp(0, images.length - 1)].isCommunity
            ? images[_currentImageIndex.clamp(0, images.length - 1)].useritemId
            : null;
    return Container(
      color: Colors.white,
      child: Stack(
        children: [
          // メイン画像にGestureDetectorを追加
          GestureDetector(
            onTap: () {}, // タップ処理は無効
            onPanUpdate: (details) {
              // 水平方向のスワイプ検出
              if (details.delta.dx > 10) {
                // 右スワイプ（前の画像へ）
                if (_currentImageIndex > 0) {
                  final newIndex = _currentImageIndex - 1;
                  setState(() {
                    _currentImageIndex = newIndex;
                  });
                  _pageController.animateToPage(
                    newIndex,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                  );
                }
              } else if (details.delta.dx < -10) {
                // 左スワイプ（次の画像へ）
                if (_currentImageIndex < imageCount - 1) {
                  final newIndex = _currentImageIndex + 1;
                  setState(() {
                    _currentImageIndex = newIndex;
                  });
                  _pageController.animateToPage(
                    newIndex,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                  );
                }
              }
            },
            child: SizedBox(
              height: 300,
              width: double.infinity,
              child: Stack(
                children: [
                  // PageView
                  PageView.builder(
                    controller: _pageController,
                    physics: const BouncingScrollPhysics(),
                    onPageChanged: (index) {
                      setState(() {
                        _currentImageIndex = index;
                      });
                    },
                    itemCount: imageCount,
                    itemBuilder: (context, index) {
                      return CachedNetworkImage(
                        imageUrl: images[index].url,
                        fit: BoxFit.cover,
                        fadeInDuration: const Duration(milliseconds: 250),
                        placeholder: (context, url) => Container(
                          color: AppColors.greyLight,
                          child: Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).primaryColor,
                            ),
                          ),
                        ),
                        errorWidget: (context, url, error) {
                          homeLogger.warning('Image loading error for URL: $url');
                          homeLogger.warning('Error details: $error');
                          return Container(
                            color: AppColors.greyLight,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  size: 40,
                                  color: AppColors.errorColor,
                                ),
                                Text(
                                  'Error: $error',
                                  style: const TextStyle(
                                      fontSize: 10, color: Colors.red),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),

                  // 左矢印ボタン（複数画像がある場合のみ）
                  if (imageCount > 1 && _currentImageIndex > 0)
                    Positioned(
                      left: 12,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: GestureDetector(
                          onTap: () {
                            final newIndex = _currentImageIndex - 1;
                            setState(() {
                              _currentImageIndex = newIndex;
                            });
                            _pageController.animateToPage(
                              newIndex,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.blackLight.withValues(alpha: 0.5),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.blackLight.withValues(alpha: 0.2),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.chevron_left,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // 右矢印ボタン（複数画像がある場合のみ）
                  if (imageCount > 1 && _currentImageIndex < imageCount - 1)
                    Positioned(
                      right: 12,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: GestureDetector(
                          onTap: () {
                            final newIndex = _currentImageIndex + 1;
                            setState(() {
                              _currentImageIndex = newIndex;
                            });
                            _pageController.animateToPage(
                              newIndex,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeInOut,
                            );
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.blackLight.withValues(alpha: 0.5),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.blackLight.withValues(alpha: 0.2),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.chevron_right,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // オーバーレイサムネイル画像（複数画像がある場合のみ表示）
          if (imageCount > 1)
            Positioned(
              bottom: 12,
              right: 12,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.blackDark.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < imageCount; i++)
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _currentImageIndex = i;
                          });
                          _pageController.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          );
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          margin: EdgeInsets.only(
                              right: i < imageCount - 1 ? 4 : 0),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: _currentImageIndex == i
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.5),
                              width: _currentImageIndex == i ? 2.5 : 2,
                            ),
                            boxShadow: _currentImageIndex == i
                                ? [
                                    BoxShadow(
                                      color: Colors.white.withValues(alpha: 0.3),
                                      blurRadius: 6,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: CachedNetworkImage(
                              imageUrl: images[i].url,
                              fit: BoxFit.cover,
                              fadeInDuration: const Duration(milliseconds: 250),
                              placeholder: (context, url) => Container(
                                color: AppColors.greyLight.withValues(alpha: 0.8),
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1,
                                    color: Theme.of(context).primaryColor,
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => Container(
                                color: AppColors.greyLight.withValues(alpha: 0.8),
                                child: const Center(
                                  child: Icon(
                                    Icons.error_outline,
                                    size: 12,
                                    color: AppColors.errorColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

          // 画像インジケーター（複数画像がある場合のみ表示）
          if (imageCount > 1)
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.blackDark.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_currentImageIndex + 1} / $imageCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),

          // 他ユーザー投稿写真の通報ボタン（コミュニティ画像の場合のみ）
          if (communityUseritemId != null)
            Positioned(
              top: 12,
              left: 12,
              child: GestureDetector(
                onTap: () => _reportPhoto(communityUseritemId),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.blackDark.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.flag_outlined, color: Colors.white, size: 14),
                      SizedBox(width: 4),
                      Text('通報',
                          style: TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// ユーザー投稿写真を表示している間だけ出すキャプション。
  /// 投稿者名は出さず「ユーザーの写真」とだけ表示して公式写真と区別し、
  /// 公開対象の金額・年月（お菓子の状態のおおよその目安）のみ添える。
  /// 価格・常温・賞味期限などの商品情報がユーザー投稿に基づく場合がある
  /// 旨の注釈もあわせて表示する。
  Widget _buildCommunityPhotoCaption(_GalleryImage image) {
    return Container(
      width: double.infinity,
      color: AppColors.greyLight,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.greyMedium,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text('ユーザーの写真',
                    style: TextStyle(fontSize: 11, color: AppColors.blackDark)),
              ),
              const SizedBox(width: 8),
              if (image.price != null)
                Text('¥${Utils.formatCurrency(image.price)}（税込）',
                    style: const TextStyle(fontSize: 12, color: AppColors.blackDark)),
              if (image.price != null && image.yearMonth != null)
                const Text(' ・ ', style: TextStyle(fontSize: 12, color: AppColors.blackLight)),
              if (image.yearMonth != null)
                Text(_formatYearMonth(image.yearMonth!),
                    style: const TextStyle(fontSize: 12, color: AppColors.blackLight)),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            '価格や内容はユーザー投稿の情報をもとにしています。変更される場合がありますので、'
            '正確な情報は店舗・公式サイトでご確認ください。',
            style: TextStyle(fontSize: 11, color: AppColors.blackLight),
          ),
        ],
      ),
    );
  }

  String _formatYearMonth(String yearMonth) {
    final parts = yearMonth.split('-');
    if (parts.length != 2) return yearMonth;
    return '${parts[0]}年${int.tryParse(parts[1]) ?? parts[1]}月';
  }

  Widget _buildContentSection(Map<String, dynamic> item) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
      ),
      child: Padding(
        // 画像の下に24pxの余白を空けてから商品名(共通トークン)。
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item['item_name'] as String? ?? '',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.blackDark,
                      height: 1.3,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Transform.scale(
                  scale: 1.2,
                  child: FavoriteButton(
                    itemId: widget.itemId,
                    onFavoriteChanged: () {},
                    tapTargetSize: 44,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildBrandSection(item),
            const SizedBox(height: 20),
            _buildPriceSection(item, currencyFormat),
            const SizedBox(height: 20),
            _buildRecordButton(item),
            _buildProductDetails(item),
            _buildExternalLinkButton(item),
            _buildSameBrandProducts(item),
            _buildUpdatedAt(item),
          ],
        ),
      ),
    );
  }

  /// 商品名・ブランド・カテゴリー・金額・写真をMemoの新規作成フォームへ
  /// 引き継ぐ(毎回手入力し直さずに済むようにするため)。
  Widget _buildRecordButton(Map<String, dynamic> item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PresentFormWidget(
                  presentService: PresentManagementService(),
                  prefillFromItem: {
                    'item_name': item['item_name'],
                    '_brandName': item['brand_name'],
                    'item_category': item['item_category'],
                    'item_price10percent': item['item_price10percent'],
                    'item_imageurl1': item['item_imageurl1'],
                  },
                ),
              ),
            );
          },
          icon: const Icon(Icons.edit_note),
          label: const Text('このお菓子を記録する'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).primaryColor,
            side: BorderSide(color: Theme.of(context).primaryColor),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUpdatedAt(Map<String, dynamic> item) {
    final updatedAt = DateTime.tryParse(item['item_update']?.toString() ?? '');
    if (updatedAt == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        '最終更新: ${DateFormat('yyyy/MM/dd').format(updatedAt)}',
        style: const TextStyle(fontSize: 11, color: AppColors.blackLight),
      ),
    );
  }

  Widget _buildProductDetails(Map<String, dynamic> item) {
    List<Widget> details = [];
    final expiryDate = item['item_expirydate'];
    if (expiryDate != null && expiryDate is num && expiryDate > 0) {
      details.add(_buildDetailItem('賞味期限', '${expiryDate.toInt()}日'));
    }
    final flags = <String, String>{
      'item_individualwrapping': '個包装',
      'item_roomtemperature': '常温',
      'item_online': 'オンライン購入',
      'item_alcohol': '洋酒',
      'item_limited': '限定',
      'item_physicalstore': '実店舗',
    };

    final flagEntries = <MapEntry<String, String>>[];
    flags.forEach((itemKey, condKey) {
      final value = item[itemKey];
      final state = (value == true || value == 'yes' || value == '1' || value == 1)
          ? 'yes'
          : (value == false || value == 'no')
              ? 'no'
              : 'unknown';
      if (state != 'unknown') flagEntries.add(MapEntry(condKey, state));
    });

    if (flagEntries.isNotEmpty) {
      final rows = <Widget>[];
      for (int i = 0; i < flagEntries.length; i += 2) {
        rows.add(Row(
          children: [
            Expanded(child: _buildFlagChip(context, flagEntries[i].key, flagEntries[i].value)),
            if (i + 1 < flagEntries.length) ...[
              const SizedBox(width: 8),
              Expanded(child: _buildFlagChip(context, flagEntries[i + 1].key, flagEntries[i + 1].value)),
            ] else
              const Expanded(child: SizedBox()),
          ],
        ));
        if (i + 2 < flagEntries.length) rows.add(const SizedBox(height: 8));
      }
      details.add(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [const SizedBox(height: 8), ...rows],
      ));
    }
    if (item['item_description'] != null &&
        (item['item_description'] as String).isNotEmpty) {
      if (details.isNotEmpty) {
        details.add(const SizedBox(height: 16));
      }
      details.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '商品説明',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.blackLight,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item['item_description'] as String? ?? '',
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.blackDark,
                height: 1.5,
              ),
            ),
          ],
        ),
      );
    }

    if (details.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.greyLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.greyMedium),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...details,
              const SizedBox(height: 16),
              Text(
                '※情報は変更される場合があります。購入前に公式サイトや店舗でご確認ください。',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.blackLight.withValues(alpha: 0.8),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildDetailItem(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.blackLight,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.blackDark,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFlagChip(BuildContext context, String condKey, String state) {
    return CommonWidgets.buildConditionChip(context, condKey, state, constrainText: true);
  }

  Widget _buildExternalLinkButton(Map<String, dynamic> item) {
    final url = item['item_url'] as String?;
    if (url == null || url.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.greyLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.greyMedium),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '外部サイト',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.blackDark,
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => _launchURL(url),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.blackDark),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.open_in_new,
                        size: 18,
                        color: AppColors.blackDark,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          url.length > 40 ? '${url.substring(0, 40)}...' : url,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.blackDark,
                            decoration: TextDecoration.underline,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // URLを開くメソッド
  void _launchURL(String url) async {
    try {
      final Uri uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication, // 外部ブラウザで開く
        );
      } else {
        // URLを開けない場合の処理
        if (mounted) {
          AppSnackBar.error(context, 'このリンクを開くことができません');
        }
      }
    } catch (e) {
      // エラーハンドリング
      if (mounted) {
        AppSnackBar.error(context, 'リンクを開けませんでした');
      }
    }
  }

  Widget _buildPriceSection(Map<String, dynamic> item, NumberFormat currencyFormat) {
    final price10Percent = item['item_price10percent'] as num?;
    final priceExTax = item['item_price'] as num?;
    if (price10Percent == null && priceExTax == null) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.greyLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.greyMedium),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (price10Percent != null) ...[
            const Text(
              '価格',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.blackLight,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Icon(
                  Icons.currency_yen,
                  size: 20,
                  color: AppColors.blackDark,
                ),
                Text(
                  currencyFormat.format(price10Percent),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.blackDark,
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  '（税込）',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.blackLight,
                  ),
                ),
              ],
            ),
          ],
          if (priceExTax != null) ...[
            if (price10Percent != null) const SizedBox(height: 6),
            Text(
              '税抜 ¥${currencyFormat.format(priceExTax)}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.blackLight,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            '※情報は変更される場合があります。購入前に公式サイトや店舗でご確認ください。',
            style: TextStyle(
              fontSize: 11,
              color: AppColors.blackLight.withValues(alpha: 0.8),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandSection(Map<String, dynamic> item) {
    final brandName = item['brand_name'] as String?;
    final category = item['item_category'] as String?;

    if (brandName == null || brandName.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.storefront,
              size: 18,
              color: AppColors.blackLight,
            ),
            const SizedBox(width: 6),
            Text(
              brandName,
              style: const TextStyle(
                fontSize: 16,
                color: AppColors.blackLight,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        if (category != null && category.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.greyLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.greyMedium),
            ),
            child: Text(
              category,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.blackLight,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSameBrandProducts(Map<String, dynamic> item) {
    final brandId = item['brand_id']?.toString();

    if (brandId == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        const Text(
          '同じブランドの商品',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.blackDark,
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: supabase
              .from('item')
              .select()
              .eq('brand_id', brandId)
              .eq('item_show_on_home', true)
              .limit(10),
          builder: (context, snapshot) {
            if (!snapshot.hasData || snapshot.data!.isEmpty) {
              return const SizedBox.shrink();
            }

            final sameBrandItems = snapshot.data!
                .where((doc) => doc['item_id']?.toString() != widget.itemId)
                .toList();

            if (sameBrandItems.isEmpty) {
              return const Text(
                'ありません',
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.blackLight,
                ),
              );
            }

            return SizedBox(
              height: 120,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: sameBrandItems.length,
                itemBuilder: (context, index) {
                  final doc = sameBrandItems[index];
                  final itemData = doc;

                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              ItemDetailScreen(itemId: itemData['item_id']),
                        ),
                      );
                    },
                    child: Container(
                      width: 120,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.greyMedium),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.greyMedium.withValues(alpha: 0.3),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(8),
                                topRight: Radius.circular(8),
                              ),
                              child: _buildSameBrandItemImage(context, itemData),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  itemData['item_name'] as String? ?? '',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.blackDark,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '¥${NumberFormat('#,###').format(itemData['item_price10percent'] as num? ?? 0)}',
                                  style: const TextStyle(
                                    fontSize: 9,
                                    color: AppColors.blackLight,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildSameBrandItemImage(BuildContext context, Map<String, dynamic> itemData) {
    final ownImages = ItemImageService.ownImageUrls(itemData);
    if (ownImages.isNotEmpty) {
      return _buildSameBrandCachedImage(ownImages.first);
    }
    return FutureBuilder<List<String>>(
      future: ItemImageService.resolveImageUrls(itemData),
      builder: (context, snapshot) {
        final imageUrls = snapshot.data ?? [];
        if (imageUrls.isEmpty) {
          return CategoryPlaceholder(
            category: itemData['item_category'] as String?,
            height: double.infinity,
          );
        }
        return _buildSameBrandCachedImage(imageUrls.first);
      },
    );
  }

  Widget _buildSameBrandCachedImage(String imageUrl) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      width: double.infinity,
      fadeInDuration: const Duration(milliseconds: 250),
      placeholder: (context, url) => Container(
        color: AppColors.greyLight,
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Theme.of(context).primaryColor,
          ),
        ),
      ),
      errorWidget: (context, url, error) => Container(
        color: AppColors.greyLight,
        child: const Center(
          child: Icon(
            Icons.image_not_supported_outlined,
            size: 20,
            color: AppColors.greyDark,
          ),
        ),
      ),
    );
  }
}

class FavoriteButton extends StatefulWidget {
  final String itemId;
  final VoidCallback onFavoriteChanged;
  final double size;
  // 画像に重ねて表示する場合のタップ領域(44x44推奨)と、その中に敷く
  // 白い円の直径。両方nullなら従来通りアイコンそのままのサイズで表示する。
  final double? tapTargetSize;
  final double? circleDiameter;

  const FavoriteButton({
    super.key,
    required this.itemId,
    required this.onFavoriteChanged,
    this.size = 22,
    this.tapTargetSize,
    this.circleDiameter,
  });

  @override
  _FavoriteButtonState createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  late Future<bool> _isFavoriteFuture;
  bool _isToggling = false;

  @override
  void initState() {
    super.initState();
    _isFavoriteFuture = _checkFavoriteStatus();
  }

  Future<bool> _checkFavoriteStatus() async {
    return FavoriteService.instance.isFavorite(widget.itemId);
  }

  Future<void> _toggleFavorite() async {
    if (_isToggling) return;
    _isToggling = true;
    try {
      await FavoriteService.instance.toggle(widget.itemId);
      if (!mounted) return;
      setState(() {
        _isFavoriteFuture = _checkFavoriteStatus();
      });
      widget.onFavoriteChanged();
    } finally {
      _isToggling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _isFavoriteFuture,
      builder: (context, snapshot) {
        bool isFavorite = snapshot.data ?? false;
        Widget icon = Icon(
          isFavorite ? Icons.favorite : Icons.favorite_border,
          color: isFavorite ? AppColors.favoriteColor : AppColors.greyDark,
          size: widget.size,
        );
        if (widget.circleDiameter != null) {
          icon = Container(
            width: widget.circleDiameter,
            height: widget.circleDiameter,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.9),
            ),
            child: icon,
          );
        }
        return IconButton(
          icon: icon,
          tooltip: isFavorite ? 'お気に入り解除' : 'お気に入りに追加',
          onPressed: _toggleFavorite,
          padding: EdgeInsets.zero,
          constraints: widget.tapTargetSize != null
              ? BoxConstraints(
                  minWidth: widget.tapTargetSize!,
                  minHeight: widget.tapTargetSize!)
              : const BoxConstraints(),
        );
      },
    );
  }
}

