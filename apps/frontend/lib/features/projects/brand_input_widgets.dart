import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';

/// Multi-select checkbox dropdown for choosing 1–2 industries, plus custom additions.
class MultiSelectIndustryDropdown extends StatelessWidget {
  const MultiSelectIndustryDropdown({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.maxSelections = 2,
    this.errorText,
  });

  final List<String> options;
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;
  final int maxSelections;
  final String? errorText;

  Future<void> _openPicker(BuildContext context) async {
    final current = List<String>.from(selected);
    final customCtl = TextEditingController();

    final picked = await AppBottomSheet.show<List<String>>(
      context: context,
      title: 'Select Industry (Max $maxSelections)',
      subtitle: 'Pick 1 or 2 checkboxes, or type a custom industry below.',
      icon: Icon(Icons.category_outlined, color: AppTheme.primary, size: 20),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void toggle(String item) {
            if (current.any((e) => e.toLowerCase() == item.toLowerCase())) {
              current.removeWhere((e) => e.toLowerCase() == item.toLowerCase());
            } else {
              if (current.length >= maxSelections) {
                current.removeAt(0);
              }
              current.add(item);
            }
            setSheet(() {});
          }

          void addCustom() {
            final v = customCtl.text.trim();
            if (v.isEmpty) return;
            customCtl.clear();
            if (!current.any((e) => e.toLowerCase() == v.toLowerCase())) {
              if (current.length >= maxSelections) {
                current.removeAt(0);
              }
              current.add(v);
            }
            setSheet(() {});
          }

          final mergedOptions = <String>[
            ...options,
            for (final s in current)
              if (!options.any((o) => o.toLowerCase() == s.toLowerCase())) s,
          ];

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: customCtl,
                      decoration: fieldDecoration(
                        'Add custom industry',
                        hint: 'e.g. Tech AI, E-Commerce',
                      ),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => addCustom(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: addCustom,
                      child: const Text('Add'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.42,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: mergedOptions.length,
                  itemBuilder: (_, idx) {
                    final item = mergedOptions[idx];
                    final isChecked = current
                        .any((e) => e.toLowerCase() == item.toLowerCase());
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: isChecked,
                      title: Text(item, style: const TextStyle(fontSize: 13.5)),
                      onChanged: (_) => toggle(item),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.of(ctx).pop(current),
                child: Text(
                  current.isEmpty
                      ? 'Confirm'
                      : 'Done (${current.length}/$maxSelections selected)',
                ),
              ),
            ],
          );
        },
      ),
    );

    customCtl.dispose();
    if (picked != null) {
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const Key('brand.industryDropdown'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _openPicker(context),
          child: InputDecorator(
            decoration: fieldDecoration(
              'Industry (Select 1–$maxSelections) *',
              suffix: const Icon(Icons.keyboard_arrow_down_rounded),
            ).copyWith(errorText: errorText),
            child: Text(
              selected.isEmpty
                  ? 'Tap to select 1 or 2 industries'
                  : selected.join(', '),
              style: TextStyle(
                fontSize: 14,
                color: selected.isEmpty
                    ? AppTheme.textMuted
                    : AppTheme.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (selected.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in selected)
                InputChip(
                  label: Text('• $item', style: const TextStyle(fontSize: 12)),
                  onDeleted: () {
                    final next = List<String>.from(selected)..remove(item);
                    onChanged(next);
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Consistent full-width input field that shows clickable suggestions while typing
/// or focusing, supports custom entries, and renders added selections as removable
/// bullet pills directly below the text box.
class TagSuggestionField extends StatefulWidget {
  const TagSuggestionField({
    super.key,
    required this.label,
    required this.hint,
    required this.suggestions,
    required this.values,
    required this.onChanged,
    this.singleSelect = false,
    this.maxLength = 1000,
    this.fieldKey,
  });

  final Key? fieldKey;
  final String label;
  final String hint;
  final List<String> suggestions;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;
  final bool singleSelect;
  final int maxLength;

  @override
  State<TagSuggestionField> createState() => _TagSuggestionFieldState();
}

class _TagSuggestionFieldState extends State<TagSuggestionField> {
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (mounted) {
        setState(() => _showSuggestions = _focus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _addTag(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    _ctl.clear();
    if (widget.singleSelect) {
      widget.onChanged([trimmed]);
      return;
    }
    if (widget.values.any((e) => e.toLowerCase() == trimmed.toLowerCase())) {
      return;
    }
    final next = [...widget.values, trimmed];
    if (next.join(', ').length <= widget.maxLength) {
      widget.onChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _ctl.text.trim().toLowerCase();
    final filtered = widget.suggestions.where((s) {
      final matchesQuery = q.isEmpty || s.toLowerCase().contains(q);
      final notPicked =
          widget.singleSelect || !widget.values.any((v) => v.toLowerCase() == s.toLowerCase());
      return matchesQuery && notPicked;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: widget.fieldKey,
          controller: _ctl,
          focusNode: _focus,
          maxLength: widget.maxLength,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() => _showSuggestions = true),
          onSubmitted: _addTag,
          decoration: fieldDecoration(
            widget.label,
            hint: widget.hint,
            suffix: IconButton(
              tooltip: 'Add entry',
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
              onPressed: () {
                if (_ctl.text.trim().isNotEmpty) {
                  _addTag(_ctl.text);
                } else {
                  setState(() => _showSuggestions = !_showSuggestions);
                }
              },
            ),
          ).copyWith(counterText: ''),
        ),
        if (_showSuggestions && filtered.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in filtered)
                  ActionChip(
                    label: Text(s, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _addTag(s),
                  ),
              ],
            ),
          ),
        ],
        if (widget.values.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final val in widget.values)
                InputChip(
                  label: Text('• $val', style: const TextStyle(fontSize: 12)),
                  onDeleted: () {
                    final next = List<String>.from(widget.values)..remove(val);
                    widget.onChanged(next);
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
