import 'package:flutter/material.dart';

import '../../core/theme/app_decorations.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import 'more_info_catalog.dart';

/// Centralized, searchable, category-filtered documentation hub (`/more-info?topic=...`).
class MoreInfoScreen extends StatefulWidget {
  const MoreInfoScreen({super.key, this.initialTopicId});

  final String? initialTopicId;

  @override
  State<MoreInfoScreen> createState() => _MoreInfoScreenState();
}

class _MoreInfoScreenState extends State<MoreInfoScreen> {
  final _searchCtl = TextEditingController();
  String _selectedCategory = 'All';
  late String? _highlightedTopicId;
  final Map<String, GlobalKey> _itemKeys = {};

  @override
  void initState() {
    super.initState();
    _highlightedTopicId = widget.initialTopicId;
    for (final t in MoreInfoCatalog.topics) {
      _itemKeys[t.id] = GlobalKey();
    }
    if (_highlightedTopicId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToHighlighted());
    }
  }

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  void _scrollToHighlighted() {
    final id = _highlightedTopicId;
    if (id == null) return;
    final ctx = _itemKeys[id]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: 0.15,
      );
    }
  }

  List<MoreInfoTopic> get _filteredTopics {
    final q = _searchCtl.text.trim().toLowerCase();
    return MoreInfoCatalog.topics.where((t) {
      if (_selectedCategory != 'All' && t.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.summary.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.bullets.any((b) => b.toLowerCase().contains(q)) ||
          t.tags.any((tag) => tag.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredTopics;

    return Scaffold(
      appBar: AppBar(
        title: const Text('More Info'),
        centerTitle: false,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.xs),
            child: TextField(
              controller: _searchCtl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search features, AI, Teleprompter, Competitors...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchCtl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtl.clear();
                          setState(() {});
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppTheme.surface,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: AppRadius.mdAll,
                  borderSide: BorderSide(color: AppTheme.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadius.mdAll,
                  borderSide: BorderSide(color: AppTheme.border),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 4),
              itemCount: MoreInfoCatalog.categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final cat = MoreInfoCatalog.categories[i];
                final selected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  onSelected: (_) => setState(() {
                    _selectedCategory = cat;
                    _highlightedTopicId = null;
                  }),
                  selectedColor: AppTheme.primary.withValues(alpha: 0.2),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppTheme.primary : AppTheme.textSecondary,
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      'No matching guides found.',
                      style: AppTextStyles.body(AppTheme.textSecondary),
                    ),
                  )
                : ListView.separated(
                    padding: AppSpacing.screenPadding,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, i) {
                      final topic = items[i];
                      final highlighted = _highlightedTopicId == topic.id;
                      return Container(
                        key: _itemKeys[topic.id],
                        padding: AppSpacing.cardPadding,
                        decoration: AppDecorations.card(
                          color: highlighted
                              ? AppTheme.primary.withValues(alpha: 0.08)
                              : AppTheme.surface,
                          borderColor: highlighted
                              ? AppTheme.primary
                              : AppTheme.border,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: AppDecorations.iconBadge(AppTheme.primary),
                                  child: Icon(topic.icon, size: 18, color: AppTheme.primary),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        topic.title,
                                        style: AppTextStyles.sectionTitle(AppTheme.textPrimary),
                                      ),
                                      Text(
                                        topic.category,
                                        style: AppTextStyles.caption(AppTheme.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              topic.summary,
                              style: AppTextStyles.body(AppTheme.textSecondary),
                            ),
                            if (topic.bullets.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.xs),
                              for (final b in topic.bullets)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('• ', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                                      Expanded(
                                        child: Text(b, style: AppTextStyles.caption(AppTheme.textSecondary)),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
