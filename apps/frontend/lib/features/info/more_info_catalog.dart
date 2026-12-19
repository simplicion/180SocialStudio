import 'package:flutter/material.dart';

class MoreInfoTopic {
  const MoreInfoTopic({
    required this.id,
    required this.category,
    required this.title,
    required this.summary,
    required this.bullets,
    required this.icon,
    this.tags = const [],
  });

  final String id;
  final String category;
  final String title;
  final String summary;
  final List<String> bullets;
  final IconData icon;
  final List<String> tags;
}

abstract final class MoreInfoCatalog {
  static const categories = <String>[
    'All',
    'Home & Analytics',
    'Trend Lab',
    'Studio & Camera',
    'Library',
    'Competitors',
    'AI & Billing',
  ];

  static const topics = <MoreInfoTopic>[
    MoreInfoTopic(
      id: 'home_overview',
      category: 'Home & Analytics',
      title: '180 Manager & Workspace Metrics',
      summary:
          'Your home workspace tracks real posts, scheduled runway, and live engagement metrics across linked social channels.',
      bullets: [
        'All counts reflect actual saved posts and linked accounts (zero placeholder data).',
        'Use the top AI sparkle button to ask 180 Manager AI to audit growth or draft content.',
      ],
      icon: Icons.dashboard_rounded,
      tags: ['home', 'overview', 'manager', 'runway'],
    ),
    MoreInfoTopic(
      id: 'agent_24h',
      category: 'Home & Analytics',
      title: '24-Hour AI Growth Agents',
      summary:
          'Autonomous agents monitor connected profiles, comment velocity, unanswered inbox threads, and schedule gaps.',
      bullets: [
        'Checks queue health before publishing windows open.',
        'Surfaces unread DMs and comments needing replies inside each channel sheet.',
      ],
      icon: Icons.smart_toy_rounded,
      tags: ['agent', '24h', 'autonomous', 'monitoring', 'analytics'],
    ),
    MoreInfoTopic(
      id: 'platform_rewards_instagram',
      category: 'Home & Analytics',
      title: 'What Instagram Rewards',
      summary:
          'Reels with high 3-second retention, replays, and sends per reach rank highest across Explore and non-follower feeds.',
      bullets: [
        'Open the hook in under 2 seconds with direct payoff.',
        'Use 5–7 punchy carousel slides for saves and shares.',
      ],
      icon: Icons.camera_alt_rounded,
      tags: ['instagram', 'reels', 'carousels', 'algorithm'],
    ),
    MoreInfoTopic(
      id: 'platform_rewards_linkedin',
      category: 'Home & Analytics',
      title: 'What LinkedIn Rewards',
      summary:
          'Dwell time, document carousel swipes, and thoughtful first-hour comments drive extended B2B feed distribution.',
      bullets: [
        'Put real frameworks or teardown metrics in the opening 3 lines.',
        'Respond to early comments within 60 minutes.',
      ],
      icon: Icons.work_rounded,
      tags: ['linkedin', 'b2b', 'carousel', 'dwell time'],
    ),
    MoreInfoTopic(
      id: 'platform_rewards_youtube',
      category: 'Home & Analytics',
      title: 'What YouTube Rewards',
      summary:
          'Shorts favor loop completion rate (>85%) while long-form prioritizes click-through rate paired with average percentage viewed.',
      bullets: [
        'Keep Shorts transitions tight with zero dead air.',
        'Match title promise directly in the first 10 seconds.',
      ],
      icon: Icons.play_circle_fill_rounded,
      tags: ['youtube', 'shorts', 'retention', 'ctr'],
    ),
    MoreInfoTopic(
      id: 'platform_rewards_facebook',
      category: 'Home & Analytics',
      title: 'What Facebook Rewards',
      summary:
          'Shareable vertical Reels and conversation-starting Page posts maximize organic Page distribution.',
      bullets: [
        'Avoid engagement bait phrases; ask specific opinion questions.',
        'Cross-post Reels natively with clean captions inside safe zones.',
      ],
      icon: Icons.public_rounded,
      tags: ['facebook', 'reels', 'page', 'reach'],
    ),
    MoreInfoTopic(
      id: 'competitor_analyzer',
      category: 'Competitors',
      title: 'Competitor Watch & Counter-Scripts',
      summary:
          'Track up to 10 competitor handles per channel to extract winning post formats, average views/engagement benchmarks, and 3 ready-to-shoot counter-scripts.',
      bullets: [
        'Open Analytics -> tap any channel -> tap Analyze Competitors.',
        'Add up to 10 public/creator handles per platform; the analyzer persists your list per project.',
        'Shows 3 top viral script ideas plus average benchmark numbers from scanned posts.',
      ],
      icon: Icons.query_stats_rounded,
      tags: ['competitors', 'radar', 'scripts', 'instagram', 'benchmarks'],
    ),
    MoreInfoTopic(
      id: 'trend_lab_research',
      category: 'Trend Lab',
      title: 'Create from Trends (30-Day Research)',
      summary:
          'Researches what audiences actually engaged with over the past 30 days, scores breakout velocity vs saturation, and turns winners into full scripts.',
      bullets: [
        'Every claim links back to scanned discussion/platform sources.',
        'Produces complete hooks, shot lists, captions, and Studio teleprompter scripts.',
      ],
      icon: Icons.travel_explore_rounded,
      tags: ['trends', 'research', '30d', 'script'],
    ),
    MoreInfoTopic(
      id: 'trend_lab_checks',
      category: 'Trend Lab',
      title: 'Check My Content',
      summary:
          'Score hooks against craft rubrics, simulate audience reactions, lint captions for readability, and audit your connected profile.',
      bullets: [
        'Hook Lab evaluates curiosity gap, specificity, and stop-scroll punch.',
        'Profile audit identifies cadence drops and top winning formats.',
      ],
      icon: Icons.fact_check_rounded,
      tags: ['check', 'hook', 'audit', 'reaction'],
    ),
    MoreInfoTopic(
      id: 'draft_from_idea',
      category: 'Trend Lab',
      title: 'Draft from Idea or Repurpose',
      summary:
          'Turn a quick bullet idea, pasted article, newsletter, or transcript directly into platform-native Reels, Carousels, or LinkedIn posts.',
      bullets: [
        'Preserves your saved Brand Voice, forbidden words, and positioning.',
        'Runs on connected BYOK or automatically on Local Gemma 4 offline.',
      ],
      icon: Icons.edit_note_rounded,
      tags: ['idea', 'repurpose', 'draft', 'transcript'],
    ),
    MoreInfoTopic(
      id: 'teleprompter_workflow',
      category: 'Studio & Camera',
      title: 'Teleprompter Camera & External Editing',
      summary:
          'Shoot smooth scrolling script takes with screen wakelock enabled so your phone never sleeps mid-take, organize clips into folders, or open clips in Instagram Edits and other apps.',
      bullets: [
        'Screen stays awake automatically during Teleprompter Camera sessions.',
        'Tap Add Clip to Folder after any take to search and file clips into any Library folder.',
        'Export from Studio or tap any video in Library -> Open in Instagram Edits or Share to edit externally.',
      ],
      icon: Icons.videocam_rounded,
      tags: ['teleprompter', 'camera', 'wakelock', 'instagram edits', 'export'],
    ),
    MoreInfoTopic(
      id: 'library_workspace',
      category: 'Library',
      title: 'Monochrome Library & Folder Actions',
      summary:
          'Organize scripts, notes, and camera takes inside compact folders. Long-press any folder for actions or tap to enter focused full-screen folder view.',
      bullets: [
        'Hold any folder icon for Studio, Teleprompter, Note, Rename, or Delete options.',
        'Tap a folder to view its files distraction-free without bottom navigation clutter.',
      ],
      icon: Icons.folder_rounded,
      tags: ['library', 'folders', 'clips', 'scripts'],
    ),
    MoreInfoTopic(
      id: 'hybrid_ai',
      category: 'AI & Billing',
      title: 'Hybrid AI Routing (BYOK + Local Gemma 4)',
      summary:
          'Uses your verified cloud API key first when connected; if no API key is connected or cloud is offline, automatically runs downloaded on-device Gemma 4.',
      bullets: [
        'Downloading Gemma 4 (E2B for 8 GB+ or E4B for 16 GB+) automatically activates offline AI.',
        'Local LLM session automatically frees RAM during Media3 video export and reloads afterward.',
        '1–30 day flexible creator pass auto-upgrades to the \$20/mo plan at 28–30 days.',
      ],
      icon: Icons.memory_rounded,
      tags: ['gemma', 'local ai', 'byok', 'billing', 'slider'],
    ),
  ];

  static MoreInfoTopic? byId(String id) =>
      topics.where((t) => t.id == id).firstOrNull;
}
