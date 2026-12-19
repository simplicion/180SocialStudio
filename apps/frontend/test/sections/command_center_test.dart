import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fixtures.dart';

Map<String, dynamic> _overview(Map<String, dynamic> data) => {'success': true, 'data': data};

const _empty = {
  'platform': 'instagram',
  'connected': false,
  'accounts': [],
  'pipeline': {'published30d': 0, 'scheduledUpcoming': 0, 'failed30d': 0},
  'queue': [],
  'queueCraftScoreAvg': null,
  'inbox': {'unread': 0, 'sampled': 0, 'bucketCounts': {}, 'priority': []},
  'metrics': [],
  'metricsError': null,
  'rewardedSignals': ['saves'],
  'playbook': ['Max 5 hashtags.'],
};

void main() {
  group('Unified Analytics & Channel Bottom Sheets', () {
    appTest('All Channels Analytics renders Monthly Capacity and Publishing by Channel', (tester) async {
      final b = seededBackend()
        ..json('GET', '$sm/projects/:id/analytics', {
          'success': true,
          'analytics': {
            'postsPublished': 5,
            'postsCreated': 12,
            'postsScheduledInRange': 3,
            'postsScheduledUpcoming': 3,
            'postsFailed': 0,
            'published_instagram': 3,
            'published_linkedin': 2,
          },
        });
      await pumpApp(tester, b, location: '/analytics');
      expect(find.text('Analytics'), findsOneWidget);
      expect(find.text('Monthly Content & Script Capacity'), findsOneWidget);
      expect(find.text('18 scripts remaining for this month\'s target'), findsOneWidget);
      expect(find.textContaining('24-Hour AI Agent Intelligence Pulse'), findsNothing);
      expect(find.text('Failed / Blocked'), findsNothing);
    });

    appTest('tapping Instagram opens scrollable bottom sheet with clean disconnected state', (tester) async {
      final b = seededBackend()
        ..json('GET', '$sm/projects/:id/analytics', {
          'success': true,
          'analytics': {'postsPublished': 1, 'postsCreated': 2, 'postsScheduledInRange': 1, 'postsScheduledUpcoming': 1},
        })
        ..json('GET', '$sm/platform-team/:platform/overview', _overview(_empty));
      await pumpApp(tester, b, location: '/analytics');

      await tapVisible(tester, find.text('Instagram'));

      expect(find.text('No Instagram account connected'), findsOneWidget);
      expect(find.text('Connect Instagram'), findsOneWidget);
    });

    appTest('connected channel sheet shows identity, Analyze Competitors CTA, Published & Scheduled (no Failed)', (tester) async {
      final b = seededBackend()
        ..json('GET', '$sm/projects/:id/analytics', {
          'success': true,
          'analytics': {'postsPublished': 4, 'postsCreated': 5, 'postsScheduledInRange': 2, 'postsScheduledUpcoming': 2},
        })
        ..json('GET', '$sm/platform-team/linkedin/overview', _overview({
          ..._empty,
          'platform': 'linkedin',
          'connected': true,
          'accounts': [
            {
              'id': 'a1',
              'platform': 'linkedin',
              'accountName': 'Northwind Dental',
              'username': 'northwind',
              'reauthRequired': true,
            }
          ],
          'pipeline': {'published30d': 4, 'scheduledUpcoming': 2, 'failed30d': 1},
          'queue': [
            {'postId': 'post1', 'title': 'Gum health', 'status': 'scheduled', 'craftScore': 59, 'feedCutout': 'Hello everyone', 'problems': [], 'warnings': []},
          ],
          'queueCraftScoreAvg': 59,
          'inbox': {
            'unread': 1,
            'sampled': 2,
            'bucketCounts': {'LEAD': 1, 'SUPPORT': 1},
            'priority': [
              {
                'conversationId': 'cv1',
                'author': 'ana',
                'text': 'What is the price for a cleaning?',
                'bucket': 'LEAD',
                'nextStep': 'Answer in public, then continue in DM.',
              }
            ],
          },
        }));
      await pumpApp(tester, b, location: '/analytics');
      await tapVisible(tester, find.text('LinkedIn'));

      expect(find.text('Analyze Competitors'), findsOneWidget);
      expect(find.text('Northwind Dental'), findsOneWidget);
      expect(find.text('Published'), findsWidgets);
      expect(find.text('Scheduled'), findsWidgets);
      expect(find.text('Failed'), findsNothing);
      expect(find.text('What LinkedIn rewards'), findsNothing);
    });

    appTest('Trend Lab hook tool scores a hook with the server rules for the selected platform', (tester) async {
      final b = seededBackend()
        ..json('GET', '$sm/platform-team/:platform/overview', _overview(_empty))
        ..json('POST', '$sm/platform-team/:platform/hooks/score', {
          'success': true,
          'data': {
            'spoken': true,
            'ranked': [
              {'hook': 'Stop flossing less when your gums bleed', 'totalScore': 74, 'grade': 'STRONG', 'formulaName': 'Negative Command', 'recommendations': ['Add an exact number, dollar cost, or named entity.']},
            ],
          },
        });
      await pumpApp(tester, b, location: '/trend-lab/check/hook?projectId=p1');
      await tester.enterText(find.widgetWithText(TextField, 'Hook or opening line'), 'Stop flossing less when your gums bleed');
      await tester.tap(find.text('Score'));
      await settle(tester);
      expect(find.text('74/100 · strong'), findsOneWidget);
      expect(find.text('Shape: Negative Command'), findsOneWidget);
    });
  });
}
