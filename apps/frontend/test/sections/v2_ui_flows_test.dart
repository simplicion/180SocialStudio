import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:social_studio_mobile/core/widgets/common.dart';
import 'package:social_studio_mobile/data/models/project.dart';
import 'package:social_studio_mobile/features/planner/autopilot_generator.dart';
import 'package:social_studio_mobile/features/projects/brand_voice_form.dart';

import '../support/app_harness.dart';
import '../support/fixtures.dart';

void main() {
  appTest('Home empty state shows zero mock days left and removes Overview / In progress', (tester) async {
    final zeroProj = {
      ...projectJson(),
      'metrics': {'scheduledPosts': 0, 'publishedPosts': 0},
    };
    final b = seededBackend()
      ..json('GET', '$sm/projects', {'success': true, 'projects': [zeroProj]})
      ..json('GET', '$sm/projects/p1', {'success': true, 'project': zeroProj})
      ..json('GET', '$sm/projects/p1/dashboard', {
        'success': true,
        'project': zeroProj,
        'metrics': {
          'postsPublishedThisMonth': 0,
          'postsScheduledThisMonth': 0,
          'postsScheduledThisWeek': 0,
          'pendingApproval': 0,
        },
      });
    await pumpApp(tester, b);

    expect(find.text('Overview'), findsNothing);
    expect(find.text('In progress'), findsNothing);
    expect(find.textContaining('days left'), findsNothing);
    expect(find.text('No posts queued yet'), findsOneWidget);
  });

  appTest('CreateProjectScreen asks Personal vs Business first and validates mandatory Style DNA', (tester) async {
    await pumpApp(tester, seededBackend(), location: '/projects/new');

    expect(find.text('New Project'), findsOneWidget);
    expect(find.text('New Channel / Project'), findsNothing);
    expect(find.byKey(const Key('project.type.personal')), findsOneWidget);
    expect(find.byKey(const Key('project.type.business')), findsOneWidget);

    await tester.tap(find.byKey(const Key('project.type.business')));
    await settle(tester);

    expect(find.byKey(const Key('project.nameField')), findsOneWidget);
    expect(find.text('Description'), findsNothing);

    await tester.enterText(find.byKey(const Key('project.nameField')), 'Acme Studios');
    await tester.tap(find.byKey(const Key('project.nextBtn')));
    await settle(tester);

    expect(find.byKey(const Key('brand.avatarUpload')), findsOneWidget);
    expect(find.text('Upload'), findsNothing);
    expect(find.byKey(const Key('brand.industryDropdown')), findsOneWidget);
    expect(find.byKey(const Key('brand.positioningField')), findsOneWidget);
    expect(find.byKey(const Key('brand.audienceField')), findsOneWidget);

    // Tapping Create with incomplete mandatory fields surfaces clear validation without crashing.
    await tester.drag(find.byType(Stepper), const Offset(0, -800));
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('project.createBtn')));
    await tester.tap(find.byKey(const Key('project.createBtn')));
    await settle(tester);
    expect(find.byType(BrandVoiceForm), findsOneWidget);
  });

  testWidgets('AutopilotGenerator removes Master SOP card, uses dropdowns and single-row platforms', (tester) async {
    final project = Project.fromJson(projectJson());
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 390,
              child: AutopilotGenerator(project: project),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Master SOP Creative Studio'), findsNothing);
    expect(find.byKey(const Key('planner.durationDropdown')), findsOneWidget);
    expect(find.byKey(const Key('planner.slidesDropdown')), findsOneWidget);

    final platRow = find.byKey(const Key('planner.platformsRow'));
    expect(platRow, findsOneWidget);
    for (final p in ['Instagram', 'Facebook', 'YouTube', 'LinkedIn']) {
      expect(find.descendant(of: platRow, matching: find.text(p)), findsOneWidget);
    }
    // Single Row must remain compact vertically (well under 80px height).
    expect(tester.getSize(platRow).height, lessThan(80));
  });

  testWidgets('errorText redacts leaked sk-proj API keys and ErrorView prompts clean AI Settings recovery', (tester) async {
    const leaked = 'AI provider (openai) request failed: Incorrect API key provided: sk-proj-abc1234567890SECRETDi0A.';
    final sanitized = errorText(leaked);
    expect(sanitized.contains('sk-proj'), isFalse);
    expect(sanitized.contains('Secret') || sanitized.contains('Di0A'), isFalse);
    expect(sanitized, contains('Cloud AI key is missing or expired'));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ErrorView(error: leaked),
        ),
      ),
    );
    expect(find.text('Connect AI to continue'), findsOneWidget);
    expect(find.textContaining('sk-proj'), findsNothing);
  });
}
