import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/view/home.dart';
import 'package:alamode_app/view/memo.dart';
import 'package:alamode_app/services/favorite_service.dart';
import 'package:alamode_app/widgets/lace_band.dart';

class FavoriteScreen extends StatefulWidget {
  final VoidCallback? onNavigateToSearch;
  const FavoriteScreen({super.key, this.onNavigateToSearch});

  @override
  _FavoriteScreenState createState() => _FavoriteScreenState();
}

class _FavoriteScreenState extends State<FavoriteScreen> {
  final currencyFormat = NumberFormat('#,###');
  List<Map<String, dynamic>> _itemList = [];
  List<Map<String, dynamic>> _filteredList = [];
  bool _isOfflineFallback = false;
  bool _initialLoading = true;
  static const String _favoriteItemsCacheKey = 'favorite_items_cache';
  bool _selectionMode = false;
  Set<String> _selectedIds = {};
  final List<Map<String, dynamic>> _pendingRemoveItems = [];
  int _removeBatchGeneration = 0;

  // フィルター・ソート用の変数（homeと同じ）
  String _sortBy = 'item_price_low';
  Map<String, bool> _filterGenre = {};
  double _filterPriceMin = 0;
  double _filterPriceMax = 20000;
  bool _filterIndividualWrapping = false;
  bool _filterRoomTemperature = false;
  bool _filterOnline = false;
  bool _filterAlcohol = false;
  bool _filterLimited = false;
  bool _filterPhysicalStore = false;
  //double _filterRatingMin = 1;
  //double _filterRatingMax = 5;
  // 並び替えオプション（homeと同じ）
  static const List<Map<String, String>> _sortOptions = [
    //   {'value': 'item_rating', 'label': '評価が高い順'},
    {'value': 'item_price_low', 'label': '価格の安い順'},
    {'value': 'item_price_high', 'label': '価格の高い順'},
    {'value': 'item_brand', 'label': '商品名順'},
  ];

  @override
  void initState() {
    super.initState();
    _loadFavoriteItems();
  }

  bool _isLoading = false;

  Future<void> _loadFavoriteItems() async {
    if (_isLoading) return;
    _isLoading = true;

    var favoriteIds = await _getFavoriteItems();
    // Undo猶予中（まだFavoriteServiceには反映されていない）の削除対象は、
    // 他の操作（別の商品のハートタップ・引っ張って更新等）による再読み込みで
    // 一覧に復活してしまわないよう除外する。復活すると、猶予時間経過後に
    // こっそり削除されてしまったり、「元に戻す」を押した際に二重に
    // 追加されてしまう不具合につながる。
    if (_pendingRemoveItems.isNotEmpty) {
      final pendingIds =
          _pendingRemoveItems.map((item) => item['item_id']?.toString() ?? '').toSet();
      favoriteIds = favoriteIds.where((id) => !pendingIds.contains(id)).toList();
    }
    if (favoriteIds.isEmpty) {
      if (mounted) {
        setState(() {
          _itemList = [];
          _applyFiltersAndSort();
          _initialLoading = false;
        });
      }
      _isLoading = false;
      return;
    }

    try {
      final data = await supabase
          .from('item')
          .select('*, brand(brand_name)')
          .inFilter('item_id', favoriteIds);

      final fetchedIds = data.map((d) => d['item_id'].toString()).toSet();
      final invalidIds = favoriteIds.where((id) => !fetchedIds.contains(id)).toList();

      if (invalidIds.isNotEmpty) {
        await FavoriteService.instance.removeFavorites(invalidIds);
      }

      final items = List<Map<String, dynamic>>.from(data)
          .map(flattenItemBrandName)
          .toList();
      if (mounted) {
        setState(() {
          _itemList = items;
          _isOfflineFallback = false;
          _applyFiltersAndSort();
          _initialLoading = false;
        });
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_favoriteItemsCacheKey, jsonEncode(items));
    } catch (e) {
      // オフライン等で取得できない場合、直近成功時にキャッシュした商品データの
      // うち現在お気に入り登録されているものだけを表示にフォールバックする。
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_favoriteItemsCacheKey);
      if (cached != null) {
        final cachedItems = (jsonDecode(cached) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((item) => favoriteIds.contains(item['item_id']?.toString()))
            .toList();
        if (cachedItems.isNotEmpty && mounted) {
          setState(() {
            _itemList = cachedItems;
            _isOfflineFallback = true;
            _applyFiltersAndSort();
            _initialLoading = false;
          });
        }
      }
      // キャッシュも無い場合は既存の表示（前回ロード分）を維持する
    }
    if (_initialLoading && mounted) {
      setState(() => _initialLoading = false);
    }
    _isLoading = false;
  }

  void _applyFiltersAndSort() {
    _filteredList = _itemList.where((item) {
      // 価格フィルター
      final price = (item['item_price10percent'] as num?)?.toDouble() ?? 0;
      if (price < _filterPriceMin || price > _filterPriceMax) {
        return false;
      }

      // カテゴリーフィルター
      if (_filterGenre.isNotEmpty) {
        final selectedGenres = _filterGenre.entries
            .where((entry) => entry.value)
            .map((entry) => entry.key)
            .toList();
        if (selectedGenres.isNotEmpty) {
          final itemCategory = item['item_category'] as String?;
          if (itemCategory == null) return false;
          final itemGenres = itemCategory.split(',').map((e) => e.trim()).toList();
          if (!itemGenres.any((g) => selectedGenres.contains(g))) {
            return false;
          }
        }
      }

      if (_filterIndividualWrapping) {
        final value = item['item_individualwrapping'];
        if (value != "1" && value != 1 && value != true) return false;
      }

      if (_filterRoomTemperature) {
        final value = item['item_roomtemperature'];
        if (value != "1" && value != 1 && value != true) return false;
      }

      if (_filterOnline) {
        final value = item['item_online'];
        if (value != "1" && value != 1 && value != true) return false;
      }

      if (_filterAlcohol) {
        final value = item['item_alcohol'];
        if (value != "1" && value != 1 && value != true) return false;
      }

      if (_filterLimited) {
        final value = item['item_limited'];
        if (value != "1" && value != 1 && value != true) return false;
      }

      if (_filterPhysicalStore) {
        final value = item['item_physicalstore'];
        if (value != "1" && value != 1 && value != true) return false;
      }

      return true;
    }).toList();

    // ソート
    _filteredList.sort((a, b) {
      switch (_sortBy) {
/*        case 'item_rating':
          return (b['item_rating'] ?? 0).compareTo(a['item_rating'] ?? 0);*/
        case 'item_price_low':
          return (a['item_price10percent'] ?? 0).compareTo(b['item_price10percent'] ?? 0);
        case 'item_price_high':
          return (b['item_price10percent'] ?? 0).compareTo(a['item_price10percent'] ?? 0);
        case 'item_brand':
          return (a['item_name'] ?? '').compareTo(b['item_name'] ?? '');
        default:
          return 0;
      }
    });

    // フィルター・ソートの変更で表示が変わった際、選択中の項目が画面から
    // 消えてしまうことがある。選択中のまま気づかず一括削除すると、見えて
    // いない項目を誤って操作してしまうため、表示されなくなった項目は選択
    // から外す。
    if (_selectionMode) {
      final visibleIds =
          _filteredList.map((item) => item['item_id']?.toString() ?? '').toSet();
      _selectedIds.removeWhere((id) => !visibleIds.contains(id));
      if (_selectedIds.isEmpty) _selectionMode = false;
    }

    setState(() {});
  }

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      _selectedIds.clear();
    });
  }

  void _toggleItemSelection(String itemId) {
    setState(() {
      if (_selectedIds.contains(itemId)) {
        _selectedIds.remove(itemId);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectedIds.add(itemId);
      }
    });
  }

  /// 選択中のお気に入りをまとめて削除する。「元に戻す」付きのSnackBarを数秒
  /// 表示し、その間にタップされなければ実際の削除を実行する（Undo対応）。
  Future<void> _bulkRemoveFavorites() async {
    final ids = Set<String>.from(_selectedIds);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${ids.length}件をお気に入りから削除しますか？'),
        content: const Text('削除後、数秒以内なら取り消せます。'),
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

    final removed = _itemList
        .where((item) => ids.contains(item['item_id']?.toString()))
        .toList();
    _itemList.removeWhere((item) => ids.contains(item['item_id']?.toString()));
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
    _applyFiltersAndSort();
    _queuePendingRemove(removed);
  }

  /// 数秒以内に連続して削除すると、後から表示したSnackBarが前のSnackBarを
  /// 上書きしてしまい、前の削除の「元に戻す」が押せなくなる問題を避けるため、
  /// 未確定の削除を1つのバッチにまとめ、最新のSnackBarが全件分の「元に戻す」
  /// を担うようにする（memo.dartの削除Undoと同じ考え方）。
  void _queuePendingRemove(List<Map<String, dynamic>> items) {
    _pendingRemoveItems.addAll(items);
    final myGeneration = ++_removeBatchGeneration;
    const undoWindow = Duration(seconds: 4);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    // 注意: SnackBarAction付きのSnackBarはこのFlutterビルドではduration経過後の
    // 自動消去タイマーが機能しないため(memo.dartの削除Undoと同じ不具合を
    // Playwrightで確認済み)、下のFuture.delayed(undoWindow)側で明示的に
    // hideCurrentSnackBar()を呼んで強制的に閉じることで確実に4秒で消す。
    messenger.showSnackBar(
      SnackBar(
        content: Text('${_pendingRemoveItems.length}件をお気に入りから削除しました'),
        duration: undoWindow,
        action: SnackBarAction(
          label: '元に戻す',
          onPressed: () {
            if (!mounted) return;
            _itemList.addAll(_pendingRemoveItems);
            _pendingRemoveItems.clear();
            _removeBatchGeneration++;
            _applyFiltersAndSort();
          },
        ),
      ),
    );

    Future.delayed(undoWindow, () async {
      if (myGeneration != _removeBatchGeneration) return;
      messenger.hideCurrentSnackBar();
      final toRemove = List<Map<String, dynamic>>.from(_pendingRemoveItems);
      _pendingRemoveItems.clear();
      final ids = toRemove
          .map((item) => item['item_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
      try {
        await FavoriteService.instance.removeFavorites(ids);
      } catch (e) {
        appLogger.warning('お気に入りの一括削除の確定に失敗しました: $e');
      }
    });
  }

  Future<void> _openFilterDialog() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => HomeFilterDialog(
        currentFilterGenre: _filterGenre,
        currentPriceMin: _filterPriceMin,
        currentPriceMax: _filterPriceMax,
        currentIndividualWrapping: _filterIndividualWrapping,
        currentRoomTemperature: _filterRoomTemperature,
        currentOnline: _filterOnline,
        currentAlcohol: _filterAlcohol,
        currentLimited: _filterLimited,
        currentPhysicalStore: _filterPhysicalStore,
/*        currentFilterRatingMin: _filterRatingMin,
        currentFilterRatingMax: _filterRatingMax, */
        isAllTab: true, // お気に入りではカテゴリーフィルターを表示
      ),
    );
    if (result != null) {
      setState(() {
        _filterGenre = result['filterGenre'];
        _filterPriceMin = result['filterPriceMin'];
        _filterPriceMax = result['filterPriceMax'];
        _filterIndividualWrapping = result['filterIndividualWrapping'] ?? false;
        _filterRoomTemperature = result['filterRoomTemperature'] ?? false;
        _filterOnline = result['filterOnline'] ?? false;
        _filterAlcohol = result['filterAlcohol'] ?? false;
        _filterLimited = result['filterLimited'] ?? false;
        _filterPhysicalStore = result['filterPhysicalStore'] ?? false;
/*        _filterRatingMin = result['filterRatingMin'];
        _filterRatingMax = result['filterRatingMax'];*/
      });
      _applyFiltersAndSort();
    }
  }

  // homeから使用するフィルターチップの表示判定
  bool _hasActiveFilters() {
    final hasGenreFilter = _filterGenre.values.any((selected) => selected);
    final hasPriceFilter = _filterPriceMin > 0 || _filterPriceMax < 20000;
    final hasOtherFilter = _filterIndividualWrapping ||
        _filterRoomTemperature ||
        _filterOnline ||
        _filterAlcohol ||
        _filterLimited ||
        _filterPhysicalStore;
//    final hasRatingFilter = _filterRatingMin > 1 || _filterRatingMax < 5;
    return hasGenreFilter || hasPriceFilter || hasOtherFilter /*|| hasRatingFilter*/;
  }

  // homeからアクティブフィルターチップを借用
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
          _applyFiltersAndSort();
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
          _applyFiltersAndSort();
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
          _applyFiltersAndSort();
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
          _applyFiltersAndSort();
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
          _applyFiltersAndSort();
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
          _applyFiltersAndSort();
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
          _applyFiltersAndSort();
        },
      ));
    }

/*    // 評価フィルター
    if (_filterRatingMin > 1 || _filterRatingMax < 5) {
      String ratingLabel = '';
      if (_filterRatingMin > 1 && _filterRatingMax < 5) {
        ratingLabel =
            '★${_filterRatingMin.toInt()} - ★${_filterRatingMax.toInt()}';
      } else if (_filterRatingMin > 1) {
        ratingLabel = '★${_filterRatingMin.toInt()}以上';
      } else {
        ratingLabel = '★${_filterRatingMax.toInt()}以下';
      }

      filterChips.add(_buildFilterChip(
        label: ratingLabel,
        onRemove: () {
          setState(() {
            _filterRatingMin = 1;
            _filterRatingMax = 5;
          });
          _applyFiltersAndSort();
        },
      ));
    }
*/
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68.0,
        automaticallyImplyLeading: false,
        scrolledUnderElevation: 6,
        shadowColor: AppColors.headerScrollShadowColor,
        // レース帯と見出し行を縦に並べて自前で描画する(詳細はmemo.dartの
        // PresentList.buildの同様の実装を参照)。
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
                        _selectionMode ? '${_selectedIds.length}件選択中' : 'お気に入り',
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
                        tooltip: _selectionMode ? '選択を終了' : 'まとめて削除',
                        onPressed: _toggleSelectionMode,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_isOfflineFallback)
              Container(
                width: double.infinity,
                color: AppColors.greyLight,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: const Text(
                  'オフラインのため最新の情報を取得できません。前回表示時のデータを表示しています。',
                  style: TextStyle(fontSize: 11, color: AppColors.blackLight),
                ),
              ),
            // フィルター・ソート行（homeから借用）
            if (_itemList.isNotEmpty) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Text(
                      '${_filteredList.length}件',
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.blackLight),
                    ),
                    const SizedBox(width: 8),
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
                    PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.sort,
                        color: AppColors.blackLight,
                      ),
                      tooltip: '並び替え',
                      onSelected: (value) {
                        setState(() => _sortBy = value);
                        _applyFiltersAndSort();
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
                  ],
                ),
              ),
            ],
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadFavoriteItems,
                child: _initialLoading
                  ? buildItemListSkeleton()
                  : _filteredList.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 80),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'まだお気に入りがありません',
                                style: TextStyle(fontSize: 15, color: AppColors.blackDark),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Search からハートを押して登録できます',
                                style: TextStyle(fontSize: 13, color: AppColors.blackLight),
                              ),
                              const SizedBox(height: 20),
                              if (widget.onNavigateToSearch != null)
                                ElevatedButton.icon(
                                  onPressed: widget.onNavigateToSearch,
                                  icon: const Icon(Icons.search, size: 18),
                                  label: const Text('お菓子を探す'),
                                ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : AdUtils.adsEnabled
                      // 広告(現状Webでは常に無効)が有効な場合は、2列グリッドでの
                      // 広告挿入を作り込む価値が薄いため、従来の1列+広告に戻す。
                      ? ListView.builder(
                          itemCount: AdUtils.calculateListItemCount(
                              _filteredList.length),
                          itemBuilder: (context, index) {
                            if (AdUtils.shouldShowAdAt(index)) {
                              return AdUtils.buildAdBanner();
                            }
                            final itemIndex =
                                AdUtils.getActualItemIndex(index);
                            if (itemIndex >= _filteredList.length) {
                              return const SizedBox.shrink();
                            }
                            final item = _filteredList[itemIndex];
                            final itemId = item['item_id']?.toString() ?? '';
                            return ItemCard(
                              item: item,
                              itemId: itemId,
                              index: itemIndex,
                              isDesktop: true,
                              selectionMode: _selectionMode,
                              selected: _selectedIds.contains(itemId),
                              onFavoriteChanged: _loadFavoriteItems,
                              onTap: () => _handleItemTap(item, itemId),
                              onLongPress: () => _handleItemLongPress(itemId),
                            );
                          },
                        )
                      : buildTwoColumnCardGrid([
                          for (int itemIndex = 0;
                              itemIndex < _filteredList.length;
                              itemIndex++)
                            (isDesktop) {
                              final item = _filteredList[itemIndex];
                              final itemId =
                                  item['item_id']?.toString() ?? '';
                              return ItemCard(
                                item: item,
                                itemId: itemId,
                                index: itemIndex,
                                isDesktop: isDesktop,
                                selectionMode: _selectionMode,
                                selected: _selectedIds.contains(itemId),
                                onFavoriteChanged: _loadFavoriteItems,
                                onTap: () => _handleItemTap(item, itemId),
                                onLongPress: () =>
                                    _handleItemLongPress(itemId),
                              );
                            },
                        ]),
              ),
            ),
            if (_selectionMode) _buildSelectionBar(),
          ],
        ),
      ),
    );
  }

  void _handleItemTap(Map<String, dynamic> item, String itemId) {
    if (_selectionMode) {
      _toggleItemSelection(itemId);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ItemDetailScreen(itemId: itemId),
      ),
    );
  }

  void _handleItemLongPress(String itemId) {
    if (!_selectionMode) {
      setState(() {
        _selectionMode = true;
        _selectedIds = {itemId};
      });
    } else {
      _toggleItemSelection(itemId);
    }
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
            onPressed: hasSelection ? _bulkRemoveFavorites : null,
            icon: const Icon(Icons.delete_outline,
                size: 18, color: AppColors.errorColor),
            label:
                const Text('削除', style: TextStyle(color: AppColors.errorColor)),
          ),
        ],
      ),
    );
  }

  Future<List<String>> _getFavoriteItems() async {
    return FavoriteService.instance.getFavoriteIds();
  }
}
