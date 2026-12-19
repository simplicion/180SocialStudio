import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/social_api_client.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/models/brand_voice.dart';
import '../../data/models/project.dart';
import 'brand_voice_form.dart';
import 'project_provider.dart';

/// New project wizard:
/// 1. Ask Brand Type (Personal vs Business) FIRST.
/// 2. Full-page wizard: Project Name -> Mandatory Style DNA & Voice -> Create.
class CreateProjectScreen extends ConsumerStatefulWidget {
  const CreateProjectScreen({super.key});

  @override
  ConsumerState<CreateProjectScreen> createState() => _CreateProjectScreenState();
}

class _CreateProjectScreenState extends ConsumerState<CreateProjectScreen> {
  String? _selectedBrandType; // null = gate screen ('creator' | 'company')
  int _step = 0;
  bool _saving = false;
  final _name = TextEditingController();
  BrandVoice _voice = BrandVoice(projectId: '');
  String? _pickedLogoPath;
  String _tz = 'UTC';

  @override
  void initState() {
    super.initState();
    final local = DateTime.now().timeZoneName;
    _tz = timezoneOptions.firstWhere((t) => t.endsWith(local), orElse: () => 'UTC');
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _pickBrandType(String brandType) {
    setState(() {
      _selectedBrandType = brandType;
      _voice = _voice.copyWith(brandType: brandType);
    });
  }

  String? _validateStep() {
    if (_step == 0) {
      if (_name.text.trim().length < 2) {
        return 'Enter a project name (at least 2 characters).';
      }
      return null;
    }
    return validateMandatoryBrandVoice(_voice);
  }

  Future<void> _create() async {
    setState(() => _saving = true);
    final input = CreateProjectInput(
      name: _name.text.trim(),
      description: '',
      clientId: null,
      clientName: null,
      clientEmail: null,
      socialServices: const ['content_calendar', 'short_form_video', 'publishing'],
      brandVoice: _voice,
      connectedAccountIds: const [],
      settings: ProjectSettings(approvalRequired: false, defaultTimezone: _tz),
    );
    final project = await guarded(
      context,
      () => ref.read(socialApiProvider).createProject(input),
    );
    if (!mounted) return;
    if (project == null) {
      setState(() => _saving = false);
      return;
    }

    if (_pickedLogoPath != null) {
      try {
        await ref.read(socialApiProvider).uploadBrandLogo(project.id, _pickedLogoPath!);
      } catch (_) {}
    }

    setState(() => _saving = false);
    ref.invalidate(allProjectsProvider);
    ref.invalidate(projectListProvider);
    await ref.read(activeProjectIdProvider.notifier).select(project.id);
    if (!mounted) return;
    showInfo(context, '${project.name} created');
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedBrandType == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('New Project')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choose Project Type',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Select whether this project is for a personal creator brand or a company / business.',
                  style: TextStyle(fontSize: 13.5, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 20),
                _BrandTypeCard(
                  key: const Key('project.type.personal'),
                  icon: Icons.person_outline_rounded,
                  title: 'Personal',
                  subtitle: 'Creator, founder, coach, or personal flagship voice.',
                  onTap: () => _pickBrandType('creator'),
                ),
                const SizedBox(height: 12),
                _BrandTypeCard(
                  key: const Key('project.type.business'),
                  icon: Icons.business_outlined,
                  title: 'Business',
                  subtitle: 'Company, SaaS, e-commerce brand, or multi-seat client.',
                  onTap: () => _pickBrandType('company'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isPersonal = _selectedBrandType == 'creator';

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Project'),
        actions: [
          TextButton.icon(
            onPressed: _saving ? null : () => setState(() => _selectedBrandType = null),
            icon: Icon(
              isPersonal ? Icons.person_outline_rounded : Icons.business_outlined,
              size: 16,
            ),
            label: Text(isPersonal ? 'Personal' : 'Business'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Stepper(
        currentStep: _step,
        onStepTapped: (i) => i < _step ? setState(() => _step = i) : null,
        onStepCancel: _step == 0 ? null : () => setState(() => _step--),
        onStepContinue: () {
          final err = _validateStep();
          if (err != null) return showError(context, err);
          if (_step < 1) {
            setState(() => _step++);
          } else {
            _create();
          }
        },
        controlsBuilder: (context, d) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton(
                key: Key(d.stepIndex == 1 ? 'project.createBtn' : 'project.nextBtn'),
                onPressed: _saving ? null : d.onStepContinue,
                child: _saving && d.stepIndex == 1
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(d.stepIndex == 1 ? 'Create Project' : 'Next'),
              ),
              if (d.onStepCancel != null)
                TextButton(
                  onPressed: _saving ? null : d.onStepCancel,
                  child: const Text('Back'),
                ),
            ],
          ),
        ),
        steps: [
          Step(
            title: const Text('Project Details'),
            isActive: _step >= 0,
            content: TextField(
              key: const Key('project.nameField'),
              controller: _name,
              autofocus: true,
              textInputAction: TextInputAction.next,
              decoration: fieldDecoration(
                'Project name *',
                hint: isPersonal
                    ? 'e.g. Prince Daily, Founder Studio'
                    : 'e.g. Acme Labs, Brand Growth',
              ),
            ),
          ),
          Step(
            title: const Text('Style DNA & Voice'),
            subtitle: const Text('All fields required'),
            isActive: _step >= 1,
            content: BrandVoiceForm(
              initial: _voice,
              showBrandTypeSelector: false,
              onChanged: (v) => _voice = v,
              onLogoPicked: (path) => setState(() => _pickedLogoPath = path),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandTypeCard extends StatelessWidget {
  const _BrandTypeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppTheme.primary, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios_rounded, size: 16, color: AppTheme.textMuted),
          ],
        ),
      ),
    );
  }
}
