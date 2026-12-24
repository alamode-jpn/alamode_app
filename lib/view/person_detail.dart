import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:alamode_app/main.dart';
import 'package:alamode_app/services/auth_service.dart';
import 'package:alamode_app/services/person_service.dart';
import 'package:alamode_app/view/memo.dart';
import 'package:alamode_app/view/person_karte_edit_screen.dart';
import 'package:alamode_app/widgets/category_placeholder.dart';
import 'package:alamode_app/widgets/person_icon.dart';
import 'package:alamode_app/widgets/responsive_width.dart';

class PersonDetailScreen extends StatefulWidget {
  final String whoId;
  final String whoName;

  const PersonDetailScreen(
      {super.key, required this.whoId, required this.whoName});

  @override
  State<PersonDetailScreen> createState() => _PersonDetailScreenState();
}

class _PersonDetailScreenState extends State<PersonDetailScreen> {
  final _presentService = PresentManagementService();
  final currencyFormat = NumberFormat('#,###');

  List<Map<String, dynamic>> _presents = [];
  DateTime? _birthday;
  Map<String, dynamic>? _person;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final presents =
          await _presentService.getPresentsForWho(widget.whoId);
      final person = await PersonService.instance.getPerson(widget.whoId);
      final bdayStr = person?['who_birthday'] as String?;
      if (!mounted) return;
      setState(() {
        _presents = presents;
        _person = person;
        _birthday = bdayStr == null ? null : DateTime.tryParse(bdayStr);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '読み込みに失敗しました: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _pickBirthday() async {
    final primary = Theme.of(context).primaryColor;
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(1990),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx)
            .copyWith(colorScheme: ColorScheme.light(primary: primary)),
        child: child!,
      ),
    );
    if (picked == null) return;
    try {
      await PersonService.instance.updateBirthday(widget.whoId, picked);
      if (!mounted) return;
      setState(() => _birthday = picked);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.error(context, '保存に失敗しました: $e');
    }
  }

  Future<void> _clearBirthday() async {
    try {
      await PersonService.instance.updateBirthday(widget.whoId, null);
      if (!mounted) return;
      setState(() => _birthday = null);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.error(context, '更新に失敗しました: $e');
    }
  }

  Future<void> _navigateToEdit(Map<String, dynamic> present) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PresentFormWidget(
          initialPresent: present,
          presentService: _presentService,
        ),
      ),
    );
    if (result == true) await _load();
  }

  Map<String, dynamic> _buildStats() {
    int sentCount = 0;
    int receivedCount = 0;
    int sentTotal = 0;
    int receivedTotal = 0;
    int sentPriceCount = 0;
    int receivedPriceCount = 0;
    int reactionSum = 0;
    int reactionCount = 0;
    DateTime? lastSentDate;
    final genreCounts = <String, int>{};

    for (final p in _presents) {
      final priceRaw = p['present_price'] as num?;
      final reaction = (p['present_reaction'] as num?)?.toInt() ?? 0;
      final isSent = p['present_type'] == 'sent';
      if (isSent) {
        sentCount++;
        if (priceRaw != null) {
          sentTotal += priceRaw.toInt();
          sentPriceCount++;
        }
        final dateStr = p['present_date'] as String?;
        final date = dateStr == null ? null : DateTime.tryParse(dateStr);
        if (date != null && (lastSentDate == null || date.isAfter(lastSentDate))) {
          lastSentDate = date;
        }
      } else {
        receivedCount++;
        if (priceRaw != null) {
          receivedTotal += priceRaw.toInt();
          receivedPriceCount++;
        }
      }
      if (reaction > 0) {
        reactionSum += reaction;
        reactionCount++;
      }
      final genre = p['present_genre'] as String? ?? '';
      for (final g in genre.split(',').map((s) => s.trim())) {
        if (g.isEmpty) continue;
        genreCounts[g] = (genreCounts[g] ?? 0) + 1;
      }
    }

    String? topGenre;
    int topGenreCount = 0;
    genreCounts.forEach((g, c) {
      if (c > topGenreCount) {
        topGenre = g;
        topGenreCount = c;
      }
    });

    return {
      'sentCount': sentCount,
      'receivedCount': receivedCount,
      'sentTotal': sentTotal,
      'receivedTotal': receivedTotal,
      'avgSentAmount': sentPriceCount == 0 ? null : sentTotal / sentPriceCount,
      'avgReceivedAmount':
          receivedPriceCount == 0 ? null : receivedTotal / receivedPriceCount,
      'avgReaction': reactionCount == 0 ? null : reactionSum / reactionCount,
      'topGenre': topGenre,
      'lastSentDate': lastSentDate,
    };
  }

  Widget _buildStatsCard() {
    final stats = _buildStats();
    final avgReaction = stats['avgReaction'] as double?;
    final avgSent = stats['avgSentAmount'] as double?;
    final avgReceived = stats['avgReceivedAmount'] as double?;
    final lastSentDate = stats['lastSentDate'] as DateTime?;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: AppColors.shadowColor, blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildStatItem(
                  '贈った',
                  '${stats['sentCount']}件 / ¥${currencyFormat.format(stats['sentTotal'])}',
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  '貰った',
                  '${stats['receivedCount']}件 / ¥${currencyFormat.format(stats['receivedTotal'])}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildStatItem(
                  '贈った平均金額',
                  avgSent == null ? '-' : '¥${currencyFormat.format(avgSent.round())}',
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  '貰った平均金額',
                  avgReceived == null
                      ? '-'
                      : '¥${currencyFormat.format(avgReceived.round())}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildStatItem(
                  'よく選ぶジャンル',
                  stats['topGenre'] as String? ?? '-',
                ),
              ),
              Expanded(
                child: _buildStatItem(
                  '平均反応',
                  avgReaction == null
                      ? '-'
                      : '★${avgReaction.toStringAsFixed(1)}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildStatItem(
            '最後に贈った日',
            lastSentDate == null
                ? '-'
                : DateFormat('yyyy/MM/dd').format(lastSentDate),
          ),
          const Divider(height: 24),
          Row(
            children: [
              const Icon(Icons.cake_outlined, size: 18, color: AppColors.blackLight),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _birthday == null
                      ? '誕生日が未設定です'
                      : '誕生日: ${_birthday!.month}月${_birthday!.day}日',
                  style: const TextStyle(fontSize: 13, color: AppColors.blackDark),
                ),
              ),
              TextButton(
                onPressed: _pickBirthday,
                child: Text(_birthday == null ? '登録する' : '変更'),
              ),
              if (_birthday != null)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: '誕生日を削除',
                  onPressed: _clearBirthday,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editKarte() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PersonKarteEditScreen(
          whoId: widget.whoId,
          whoName: widget.whoName,
          initialPerson: _person ?? const {},
        ),
      ),
    );
    if (result == true) await _load();
  }

  Widget _buildKarteTagsRow(String label, List<String> tags, String? note) {
    if (tags.isEmpty && (note == null || note.isEmpty)) {
      return _buildStatItem(label, '未設定');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.blackLight)),
        const SizedBox(height: 4),
        if (tags.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: tags
                .map((t) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.greyLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(t, style: const TextStyle(fontSize: 11, color: AppColors.blackDark)),
                    ))
                .toList(),
          ),
        if (note != null && note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(note, style: const TextStyle(fontSize: 13, color: AppColors.blackDark)),
        ],
      ],
    );
  }

  Widget _buildKarteCard() {
    if (!AuthService.instance.isLoggedIn) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          '相手カルテ(好み・苦手・アレルギー等)はログインすると使えます。',
          style: TextStyle(fontSize: 13, color: AppColors.blackLight),
        ),
      );
    }
    final person = _person ?? const {};
    final relationship = person['who_relationship'] as String?;
    final preferenceTags = (person['who_preference_tags'] as List?)?.cast<String>() ?? const [];
    final preferenceNote = person['who_preference_note'] as String?;
    final dislikeTags = (person['who_dislike_tags'] as List?)?.cast<String>() ?? const [];
    final dislikeNote = person['who_dislike_note'] as String?;
    final allergy = person['who_allergy'] as String?;
    final alcoholOk = person['who_alcohol_ok'] as String? ?? 'unknown';
    final budgetMin = (person['who_budget_min'] as num?)?.toInt();
    final budgetMax = (person['who_budget_max'] as num?)?.toInt();

    String alcoholLabel;
    switch (alcoholOk) {
      case 'yes':
        alcoholLabel = '可';
        break;
      case 'no':
        alcoholLabel = '不可';
        break;
      default:
        alcoholLabel = '未確認';
    }
    final allergyLabel = allergy == null
        ? '未入力'
        : (allergy.isEmpty ? 'なし' : allergy);
    final budgetLabel = (budgetMin == null && budgetMax == null)
        ? '未設定'
        : '¥${budgetMin != null ? currencyFormat.format(budgetMin) : '-'}'
            '〜¥${budgetMax != null ? currencyFormat.format(budgetMax) : '-'}';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: AppColors.shadowColor, blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('相手カルテ',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              TextButton.icon(
                onPressed: _editKarte,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('編集'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _buildStatItem('関係性', relationship ?? '未設定'),
          const SizedBox(height: 12),
          _buildKarteTagsRow('好み', preferenceTags, preferenceNote),
          const SizedBox(height: 12),
          _buildKarteTagsRow('苦手', dislikeTags, dislikeNote),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _buildStatItem('アレルギー', allergyLabel)),
              Expanded(child: _buildStatItem('お酒', alcoholLabel)),
            ],
          ),
          const SizedBox(height: 12),
          _buildStatItem('予算帯', budgetLabel),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 11, color: AppColors.blackLight)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildPresentCard(Map<String, dynamic> present) {
    final isSent = present['present_type'] == 'sent';
    final imageUrl = present['present_imageurl'] as String?;
    final price = (present['present_price'] as num?)?.toInt() ?? 0;
    final reaction = (present['present_reaction'] as num?)?.toInt() ?? 0;

    return GestureDetector(
      onTap: () => _navigateToEdit(present),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
                color: AppColors.shadowColor, blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 56,
                height: 56,
                child: imageUrl != null
                    ? CommonWidgets.buildImage(imageUrl, _presentService,
                        fit: BoxFit.cover)
                    : CategoryPlaceholder(
                        category: present['present_genre'] as String?,
                        height: 56),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isSent ? Icons.card_giftcard : Icons.restaurant,
                        size: 12,
                        color: Theme.of(context).primaryColor,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        isSent ? '贈った' : '貰った',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).primaryColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                          (present['present_date'] as String? ?? '')
                              .replaceAll('-', '/'),
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.blackLight)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    present['present_name'] as String? ?? '',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text('¥${currencyFormat.format(price)}',
                          style: const TextStyle(fontSize: 12, color: AppColors.blackLight)),
                      if (reaction > 0) ...[
                        const SizedBox(width: 8),
                        Icon(Icons.star, size: 12, color: AppColors.starColor),
                        Text(' $reaction',
                            style: const TextStyle(fontSize: 12, color: AppColors.blackLight)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: responsiveLeadingWidth(context),
        titleSpacing: 16,
        leading: Padding(
          padding: EdgeInsets.only(left: responsiveSidePadding(context)),
          child: const BackButton(),
        ),
        title: Row(
          children: [
            PersonAvatar(personName: widget.whoName, radius: 16),
            const SizedBox(width: 10),
            Text(widget.whoName),
          ],
        ),
      ),
      body: ResponsiveWidthBox(
        child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    children: [
                      _buildStatsCard(),
                      const SizedBox(height: 8),
                      _buildKarteCard(),
                      const SizedBox(height: 8),
                      if (_presents.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 40),
                          child: Center(
                            child: Text('まだ記録がありません',
                                style: TextStyle(color: AppColors.blackLight)),
                          ),
                        )
                      else
                        ..._presents.map(_buildPresentCard),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
      ),
    );
  }
}
