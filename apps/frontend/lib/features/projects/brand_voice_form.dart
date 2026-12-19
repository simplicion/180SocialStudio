import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/brand_voice.dart';
import 'brand_input_widgets.dart';

/// Curated designer color palette for one-tap visual brand styling.
class BrandColorOption {
  const BrandColorOption({
    required this.name,
    required this.hex,
    required this.color,
  });

  final String name;
  final String hex;
  final Color color;
}

const brandPalette = [
  BrandColorOption(name: 'Deep Indigo', hex: '#4F46E5', color: Color(0xFF4F46E5)),
  BrandColorOption(name: 'Electric Blue', hex: '#2563EB', color: Color(0xFF2563EB)),
  BrandColorOption(name: 'Cyber Cyan', hex: '#06B6D4', color: Color(0xFF06B6D4)),
  BrandColorOption(name: 'Royal Violet', hex: '#7C3AED', color: Color(0xFF7C3AED)),
  BrandColorOption(name: 'Vivid Purple', hex: '#9333EA', color: Color(0xFF9333EA)),
  BrandColorOption(name: 'Neon Fuchsia', hex: '#D946EF', color: Color(0xFFD946EF)),
  BrandColorOption(name: 'Crimson Rose', hex: '#E11D48', color: Color(0xFFE11D48)),
  BrandColorOption(name: 'Bold Red', hex: '#DC2626', color: Color(0xFFDC2626)),
  BrandColorOption(name: 'Sunset Coral', hex: '#F97316', color: Color(0xFFF97316)),
  BrandColorOption(name: 'Warm Amber', hex: '#D97706', color: Color(0xFFD97706)),
  BrandColorOption(name: 'Golden Sun', hex: '#EAB308', color: Color(0xFFEAB308)),
  BrandColorOption(name: 'Emerald Growth', hex: '#059669', color: Color(0xFF059669)),
  BrandColorOption(name: 'Mint Jade', hex: '#10B981', color: Color(0xFF10B981)),
  BrandColorOption(name: 'Teal Modern', hex: '#0D9488', color: Color(0xFF0D9488)),
  BrandColorOption(name: 'Navy Midnight', hex: '#1E3A8A', color: Color(0xFF1E3A8A)),
  BrandColorOption(name: 'Obsidian Slate', hex: '#0F172A', color: Color(0xFF0F172A)),
  BrandColorOption(name: 'Charcoal Grey', hex: '#334155', color: Color(0xFF334155)),
  BrandColorOption(name: 'Silver Mist', hex: '#64748B', color: Color(0xFF64748B)),
  BrandColorOption(name: 'Terracotta', hex: '#C2410C', color: Color(0xFFC2410C)),
  BrandColorOption(name: 'Lime Energy', hex: '#65A30D', color: Color(0xFF65A30D)),
];

/// Enforces mandatory Style DNA fields and 100–1000 character bounds during project creation.
String? validateMandatoryBrandVoice(BrandVoice v) {
  if ((v.industry ?? '').trim().isEmpty) {
    return 'Select 1 or 2 industries.';
  }
  final pitchLen = (v.mission ?? '').trim().length;
  if (pitchLen < 100 || pitchLen > 1000) {
    return 'What You Do & Who You Help must be 100 to 1000 characters (currently $pitchLen).';
  }
  if ((v.primaryGoal ?? '').trim().isEmpty) {
    return 'Select or enter a Primary Social Goal.';
  }
  if (v.tone.trim().isEmpty) {
    return 'Select or enter at least one Tone of Voice.';
  }
  final audienceLen = v.targetAudience.trim().length;
  if (audienceLen < 100 || audienceLen > 1000) {
    return 'Target Audience must be 100 to 1000 characters (currently $audienceLen).';
  }
  if (v.contentPillars.isEmpty) {
    return 'Add at least one Content Pillar.';
  }
  if (v.forbiddenWords.isEmpty) {
    return 'Add at least one Restricted Word (or choose "None").';
  }
  return null;
}

/// Strategic brand identity form for Social Studio.
class BrandVoiceForm extends StatefulWidget {
  const BrandVoiceForm({
    super.key,
    required this.initial,
    required this.onChanged,
    this.onUploadLogo,
    this.onLogoPicked,
    this.showBrandTypeSelector = true,
  });

  final BrandVoice initial;
  final ValueChanged<BrandVoice> onChanged;
  final VoidCallback? onUploadLogo;
  final ValueChanged<String?>? onLogoPicked;
  final bool showBrandTypeSelector;

  @override
  State<BrandVoiceForm> createState() => _BrandVoiceFormState();
}

class _BrandVoiceFormState extends State<BrandVoiceForm> {
  late String _brandType = widget.initial.brandType ?? 'creator';
  late List<String> _industries = splitList(widget.initial.industry ?? '');
  late final _mission = TextEditingController(text: widget.initial.mission ?? '');
  late List<String> _goalTags = widget.initial.primaryGoal != null &&
          widget.initial.primaryGoal!.trim().isNotEmpty
      ? [widget.initial.primaryGoal!.trim()]
      : <String>[];
  late List<String> _toneTags = splitList(widget.initial.tone);
  late final _audience = TextEditingController(text: widget.initial.targetAudience);
  late List<String> _pillarTags = List<String>.from(widget.initial.contentPillars);
  late List<String> _restrictedTags = List<String>.from(widget.initial.forbiddenWords);

  late String? _primaryColorHex = widget.initial.primaryColor;
  late String? _accentColorHex = widget.initial.accentColor;
  String? _localLogoPath;

  static const _personalPillarSuggestions = [
    'Behind the scenes',
    'Daily workflows',
    'Lessons & failures',
    'Hot takes & myths',
    'Tool breakdowns',
    'Founder diary',
  ];

  static const _companyPillarSuggestions = [
    'Product workflows',
    'Customer case studies',
    'Industry benchmarks',
    'Feature walkthroughs',
    'Team culture',
    'ROI teardowns',
  ];

  static const _restrictedSuggestions = [
    'None',
    'Guaranteed results',
    'Get rich quick',
    'Cheap / Discount',
    'Competitor names',
    'Politics',
  ];

  @override
  void didUpdateWidget(covariant BrandVoiceForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initial.brandType != null &&
        widget.initial.brandType != oldWidget.initial.brandType &&
        widget.initial.brandType != _brandType) {
      _brandType = widget.initial.brandType!;
    }
  }

  @override
  void dispose() {
    _mission.dispose();
    _audience.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(widget.initial.copyWith(
      brandType: _brandType,
      industry: _industries.isEmpty ? null : _industries.join(', '),
      mission: _mission.text.trim().isEmpty ? null : _mission.text.trim(),
      primaryGoal: _goalTags.isEmpty ? null : _goalTags.first,
      tone: _toneTags.join(', '),
      targetAudience: _audience.text.trim(),
      contentPillars: _pillarTags,
      forbiddenWords: _restrictedTags,
      primaryColor: _primaryColorHex,
      accentColor: _accentColorHex,
    ));
  }

  Color? _parseColor(String? hex) {
    if (hex == null) return null;
    final clean = hex.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      if (val != null) return Color(val);
    }
    return null;
  }

  Future<void> _pickImage() async {
    if (widget.onUploadLogo != null) {
      widget.onUploadLogo!();
      return;
    }
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      setState(() => _localLogoPath = file.path);
      widget.onLogoPicked?.call(file.path);
      _emit();
    } catch (e) {
      if (mounted) showError(context, 'Could not select image: $e');
    }
  }

  void _clearImage() {
    setState(() => _localLogoPath = null);
    widget.onLogoPicked?.call(null);
    widget.onChanged(widget.initial.copyWith(logoUrl: null));
  }

  void _openColorPicker({required bool isPrimary}) {
    final currentColorHex = isPrimary ? _primaryColorHex : _accentColorHex;

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Select ${isPrimary ? "Primary" : "Accent"} Color',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  if (currentColorHex != null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() {
                          if (isPrimary) {
                            _primaryColorHex = null;
                          } else {
                            _accentColorHex = null;
                          }
                        });
                        _emit();
                      },
                      child: Text('Clear', style: TextStyle(color: AppTheme.error)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.05,
                  ),
                  itemCount: brandPalette.length,
                  itemBuilder: (_, i) {
                    final item = brandPalette[i];
                    final isSelected =
                        currentColorHex?.toUpperCase() == item.hex.toUpperCase();
                    return InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          if (isPrimary) {
                            _primaryColorHex = item.hex;
                          } else {
                            _accentColorHex = item.hex;
                          }
                        });
                        _emit();
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? AppTheme.primary : AppTheme.border,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        padding: const EdgeInsets.all(6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: item.color,
                                shape: BoxShape.circle,
                              ),
                              child: isSelected
                                  ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.name,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected ? AppTheme.textPrimary : AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildColorSelectorCard({
    required String title,
    required String? hex,
    required bool isPrimary,
  }) {
    final parsed = _parseColor(hex);
    final hasColor = parsed != null;

    return Expanded(
      child: InkWell(
        onTap: () => _openColorPicker(isPrimary: isPrimary),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasColor ? parsed.withValues(alpha: 0.5) : AppTheme.border,
              width: hasColor ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: parsed ??
                      (isPrimary
                          ? AppTheme.primary.withValues(alpha: 0.2)
                          : AppTheme.accent.withValues(alpha: 0.2)),
                  shape: BoxShape.circle,
                ),
                child: !hasColor
                    ? Icon(Icons.palette_outlined, size: 15, color: AppTheme.textSecondary)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    Text(
                      hasColor ? hex! : 'Tap to select',
                      style: TextStyle(
                        fontSize: 11,
                        color: hasColor ? AppTheme.textPrimary : AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.textMuted, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _longFormField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String hint,
  }) {
    final len = controller.text.trim().length;
    final metMin = len >= 100;
    final counterColor = len == 0
        ? AppTheme.textMuted
        : (metMin ? AppTheme.success : AppTheme.warning);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: key,
          controller: controller,
          minLines: 4,
          maxLines: 6,
          maxLength: 1000,
          onChanged: (_) {
            setState(() {});
            _emit();
          },
          decoration: fieldDecoration(label, hint: hint).copyWith(counterText: ''),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                metMin ? 'Minimum 100 characters met' : 'Min 100 characters required',
                style: TextStyle(fontSize: 11, color: counterColor),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$len / 1000',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: counterColor),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasRemoteLogo = widget.initial.logoUrl != null && widget.initial.logoUrl!.isNotEmpty;
    final hasLocalLogo = _localLogoPath != null && _localLogoPath!.isNotEmpty;
    final hasImage = hasRemoteLogo || hasLocalLogo;
    final isPersonal = _brandType != 'company';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showBrandTypeSelector) ...[
          const SectionHeader('Brand Type'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'creator',
                icon: Icon(Icons.person_outline_rounded),
                label: Text('Personal'),
              ),
              ButtonSegment(
                value: 'company',
                icon: Icon(Icons.business_outlined),
                label: Text('Business'),
              ),
            ],
            selected: {_brandType},
            onSelectionChanged: (s) {
              setState(() => _brandType = s.first);
              _emit();
            },
          ),
          const SizedBox(height: 16),
        ],

        // Directly tappable Profile Picture / Brand Logo icon (no separate Upload button)
        SectionCard(
          child: Row(
            children: [
              InkWell(
                key: const Key('brand.avatarUpload'),
                onTap: _pickImage,
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceElevated,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.45)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasLocalLogo
                          ? (kIsWeb
                              ? Image.network(_localLogoPath!, fit: BoxFit.cover)
                              : Image.file(File(_localLogoPath!), fit: BoxFit.cover))
                          : hasRemoteLogo
                              ? Image.network(widget.initial.logoUrl!, fit: BoxFit.cover)
                              : Icon(
                                  isPersonal
                                      ? Icons.account_circle_outlined
                                      : Icons.business_rounded,
                                  color: AppTheme.textSecondary,
                                  size: 32,
                                ),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppTheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.surface, width: 1.5),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: InkWell(
                  onTap: _pickImage,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isPersonal ? 'Profile Picture' : 'Brand Logo',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasImage ? 'Tap photo to replace' : 'Tap photo icon to upload',
                        style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
              ),
              if (hasImage)
                IconButton(
                  onPressed: _clearImage,
                  icon: Icon(Icons.close_rounded, size: 18, color: AppTheme.textMuted),
                  tooltip: 'Remove',
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // 2 Brand Colors (compact)
        const SectionHeader('Brand Colors'),
        Row(
          children: [
            _buildColorSelectorCard(
              title: 'Primary Color',
              hex: _primaryColorHex,
              isPrimary: true,
            ),
            const SizedBox(width: 10),
            _buildColorSelectorCard(
              title: 'Accent Color',
              hex: _accentColorHex,
              isPrimary: false,
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Industry Checkbox Dropdown (1-2 selections)
        const SectionHeader('Industry *'),
        MultiSelectIndustryDropdown(
          options: BrandVoice.industryPresets,
          selected: _industries,
          maxSelections: 2,
          onChanged: (next) {
            setState(() => _industries = next);
            _emit();
          },
        ),
        const SizedBox(height: 18),

        // Core Positioning (100-1000 chars mandatory)
        const SectionHeader('What You Do & Who You Help *'),
        _longFormField(
          key: const Key('brand.positioningField'),
          controller: _mission,
          label: 'Positioning & proposition (100–1000 chars) *',
          hint: isPersonal
              ? 'e.g. I help B2B founders turn raw product knowledge into short-form authority videos that drive inbound demos without paid ads.'
              : 'e.g. We help fast-growing e-commerce brands automate post-purchase fulfillment and retention through AI logistics workflows.',
        ),
        const SizedBox(height: 18),

        // Primary Social Goal (suggestion input + bullet pills below)
        const SectionHeader('Primary Social Goal *'),
        TagSuggestionField(
          fieldKey: const Key('brand.goalField'),
          label: 'Primary social goal *',
          hint: 'Tap to choose or type custom goal...',
          suggestions: BrandVoice.primaryGoalPresets,
          values: _goalTags,
          singleSelect: true,
          onChanged: (next) {
            setState(() => _goalTags = next);
            _emit();
          },
        ),
        const SizedBox(height: 18),

        // Tone of Voice (suggestion input + bullet pills below)
        const SectionHeader('Tone of Voice *'),
        TagSuggestionField(
          fieldKey: const Key('brand.toneField'),
          label: 'Tone of voice *',
          hint: 'Tap to pick presets or type custom tone...',
          suggestions: BrandVoice.tonePresets,
          values: _toneTags,
          onChanged: (next) {
            setState(() => _toneTags = next);
            _emit();
          },
        ),
        const SizedBox(height: 18),

        // Target Audience (separate full-width 100-1000 field)
        const SectionHeader('Target Audience *'),
        _longFormField(
          key: const Key('brand.audienceField'),
          controller: _audience,
          label: 'Target audience (100–1000 chars) *',
          hint: isPersonal
              ? 'Describe your ideal viewer in detail: role, daily frustration, skill level, and outcome they want right now.'
              : 'Describe your buyer persona in detail: company size, decision makers, urgent pain points, and buying objections.',
        ),
        const SizedBox(height: 18),

        // Content Pillars (separate suggestion input + bullet pills below)
        const SectionHeader('Content Pillars *'),
        TagSuggestionField(
          fieldKey: const Key('brand.pillarsField'),
          label: 'Content pillars & core topics *',
          hint: 'Tap for suggestions or type topic & press Enter...',
          suggestions: isPersonal ? _personalPillarSuggestions : _companyPillarSuggestions,
          values: _pillarTags,
          onChanged: (next) {
            setState(() => _pillarTags = next);
            _emit();
          },
        ),
        const SizedBox(height: 18),

        // Restricted Words (suggestion input + bullet pills below)
        const SectionHeader('Restricted Words *'),
        TagSuggestionField(
          fieldKey: const Key('brand.restrictedField'),
          label: 'Restricted words or topics *',
          hint: 'Add forbidden terms or tap "None"...',
          suggestions: _restrictedSuggestions,
          values: _restrictedTags,
          onChanged: (next) {
            setState(() => _restrictedTags = next);
            _emit();
          },
        ),
      ],
    );
  }
}
