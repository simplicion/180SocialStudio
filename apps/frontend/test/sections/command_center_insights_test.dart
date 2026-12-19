import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_backend.dart';
import '../support/fixtures.dart';

Map<String, dynamic> _ok(Object data) => {'success': true, 'data': data};

Map<String, dynamic> _overview({
  Map<String, dynamic>? ownPosts,
  List<Map<String, dynamic>> priority = const [],
  bool connected = true,
}) =>
    {
      'platform': 'instagram',
      'connected': connected,
      'accounts': connected
          ? [
              {'id': 'a1', 'platform': 'instagram', 'accountName': 'Northwind', 'username': 'northwind', 'reauthRequired': false}
            ]
          : [],
      'pipeline': {'published30d': 6, 'scheduledUpcoming': 0, 'failed30d': 0},
      'queue': [],
      'queueCraftScoreAvg': null,
      'inbox': {'unread': priority.length, 'sampled': priority.length, 'bucketCounts': {'LEAD': priority.length}, 'priority': priority},
      'metrics': [],
      'metricsError': null,
      'ownPosts': ownPosts ?? {'basis': 'views', 'baseline': null, 'published': 6, 'measured': 0, 'needsMore': 5, 'outliers': 0, 'provenFormulas': [], 'lastFetchedAt': null, 'top': []},
      'rewardedSignals': ['saves'],
      'playbook': ['Max 5 hashtags.'],
    };

const _ranked = {
  'basis': 'views',
  'baseline': 110,
  'published': 6,
  'measured': 6,
  'needsMore': 0,
  'outliers': 1,
  'provenFormulas': [{'formulaName': 'Nobody Tells You', 'count': 1}],
  'lastFetchedAt': '2026-10-07T10:00:00.000Z',
  'top': [
    {'postId': 'post5', 'hook': 'Nobody tells you your first 30 posts flop', 'outlierMultiple': 7.3, 'isOutlier': true, 'formulaName': 'Nobody Tells You', 'metrics': {'views': 800, 'likes': 40}},
    {'postId': 'post2', 'hook': 'A normal post', 'outlierMultiple': 1.1, 'isOutlier': false, 'formulaName': null, 'metrics': {'views': 120}},
  ],
};

const _radarEmpty = {'platform': 'instagram', 'supported': true, 'handles': [], 'scan': null, 'maxHandles': 10};

void main() {
  group('Channel Bottom Sheet & Competitor Analyzer', () {
    appTest('own posts inside channel sheet: refresh loads ranking', (tester) async {
      var loads = 0;
      final b = seededBackend()
        ..json('GET', '$sm/projects/:id/analytics', {'success': true, 'analytics': {'postsPublished': 6}})
        ..on('GET', '$sm/platform-team/:platform/overview', (_) => FakeResponse.json(_ok(_overview(ownPosts: ++loads > 1 ? _ranked : null))))
        ..json('POST', '$sm/platform-team/:platform/posts/refresh-metrics', _ok({'refresh': {'checked': 6, 'updated': 6, 'skippedFresh': 0, 'failed': []}, 'ranking': _ranked, 'remembered': 6}));
      await pumpApp(tester, b, location: '/analytics');

      await tapVisible(tester, find.text('Instagram'));

      final sheetScroll = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(find.text('Refresh numbers'), 200, scrollable: sheetScroll);
      await tester.tap(find.text('Refresh numbers'));
      await settle(tester);
      expect(find.text('Nobody tells you your first 30 posts flop'), findsOneWidget);
    });

    appTest('Analyze Competitors button opens 10-handle analyzer and shows 3 scripts + benchmarks', (tester) async {
      final b = seededBackend()
        ..json('GET', '$sm/projects/:id/analytics', {'success': true, 'analytics': {'postsPublished': 6}})
        ..json('GET', '$sm/platform-team/:platform/overview', _ok(_overview()))
        ..json('GET', '$sm/platform-team/:platform/radar', _ok(_radarEmpty))
        ..json('PUT', '$sm/platform-team/:platform/radar', _ok({..._radarEmpty, 'handles': ['rival']}))
        ..json('POST', '$sm/platform-team/:platform/radar/analyze-ideas', _ok({
          'platform': 'instagram',
          'handles': ['rival'],
          'benchmarks': {'handlesCount': 1, 'scannedPostsCount': 5, 'avgViews': 18500, 'avgLikes': 940, 'dataSource': 'scanned_competitors'},
          'ideas': [
            {
              'id': 'comp_idea_1',
              'title': 'Counter-myth Breakdown',
              'hook': 'Stop doing morning routines without this check',
              'script': 'Here is why 90% of routines stall in week one...',
              'cta': 'Comment CHECK',
              'expectedViews': 22000,
              'expectedEngagementRate': '6.4%',
              'whyItBeatsCompetitors': 'Higher specificity in first 2 seconds.',
            }
          ],
        }));
      await pumpApp(tester, b, location: '/analytics');
      await tapVisible(tester, find.text('Instagram'));

      await tester.tap(find.text('Analyze Competitors'));
      await settle(tester);

      expect(find.text('Competitor Analyzer · Instagram'), findsOneWidget);
      expect(find.text('Competitor Handles (0/10)'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Add handle'), '@rival');
      await tester.tap(find.byIcon(Icons.add_rounded));
      await settle(tester);

      expect(find.text('@rival'), findsOneWidget);
      await tester.tap(find.text('Generate 3 Top Ideas & Scripts'));
      await settle(tester);

      expect(find.text('18500 avg views'), findsOneWidget);
      expect(find.text('6.4% eng.'), findsOneWidget);
      expect(find.text('Counter-myth Breakdown'), findsOneWidget);
      expect(find.text('Save Script'), findsOneWidget);
      expect(find.text('Teleprompter'), findsOneWidget);
    });
  });
}
