import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/util/json.dart';
import '../../data/models/project.dart';
import '../command_center/all_channels_overview.dart';
import '../command_center/channel_analytics_sheet.dart';

final projectAnalyticsProvider = FutureProvider.autoDispose.family<Json, (String, String)>(
    (ref, key) => ref.watch(socialApiProvider).projectAnalytics(key.$1, range: key.$2));

/// Centralized Analytics screen consolidating cross-channel metrics & interactive channel sheets.
class AnalyticsTab extends StatelessWidget {
  const AnalyticsTab({super.key, required this.project});
  final Project project;

  @override
  Widget build(BuildContext context) {
    return AllChannelsOverview(
      project: project,
      onSelectPlatform: (platformId) => showChannelAnalyticsSheet(
        context,
        platform: platformId,
        projectId: project.id,
        projectName: project.name,
      ),
    );
  }
}
