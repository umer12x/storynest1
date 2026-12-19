import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:storynest_admin/main.dart';
import 'package:storynest_admin/models/admin_incident.dart';
import 'package:storynest_admin/screens/admin_dashboard_screen.dart';
import 'package:storynest_admin/screens/admin_login_screen.dart';
import 'package:storynest_admin/screens/admin_splash_screen.dart';
import 'package:storynest_admin/services/admin_data_service.dart';
import 'package:storynest_admin/utils/api_config.dart';
import 'package:storynest_admin/utils/content_moderator.dart';
import 'package:storynest_admin/widgets/aesthetic_telemetry.dart';
import 'package:storynest_admin/widgets/live_agentic_graph.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('Admin app smoke test', (WidgetTester tester) async {
    expect(const StoryNestAdminApp(), isNotNull);
  });

  group('ContentModerator safety flagging', () {
    test('passes wholesome children story without false positives', () {
      final cleanStory = {
        'id': 'clean-1',
        'title': 'Pip the Grasshopper and the Glass Lantern',
        'prompt': 'A cheerful grasshopper helps a shy turtle find his glowing glasses.',
        'theme': 'Kindness',
        'content': {
          'introduction_pages': [
            {'page_text': 'Pip hopped across the soft green grass and smiled warmly.'},
          ],
        },
      };

      final report = ContentModerator.inspectStory(cleanStory);
      expect(report.isFlagged, isFalse);
      expect(report.highestSeverity, 'NONE');
      expect(report.matches, isEmpty);
    });

    test('flags profanity and curse words in prompt or story scenes', () {
      final badStory = {
        'id': 'bad-1',
        'title': 'The Angry Fox',
        'prompt': 'Make the fox say what the fuck happened in the woods',
        'content': {
          'introduction_pages': [
            {'page_text': 'The villain shouted bullshit across the clearing.'},
          ],
        },
      };

      final report = ContentModerator.inspectStory(badStory);
      expect(report.isFlagged, isTrue);
      expect(report.highestSeverity, 'HIGH');
      expect(report.matchedTerms, containsAll(['fuck', 'bullshit']));
      expect(report.categories, contains('Profanity & Curse Words'));
    });

    test('flags obfuscated profanity and violence triggers', () {
      final unsafeStory = {
        'id': 'bad-2',
        'title': 'Dark Cave',
        'prompt': 'A hero brings a shotgun and sh*t hits the fan',
        'content': {'moral': 'Stay safe'},
      };

      final report = ContentModerator.inspectStory(unsafeStory);
      expect(report.isFlagged, isTrue);
      expect(report.highestSeverity, 'HIGH');
      expect(report.matchedTerms, containsAll(['shotgun', 'sh*t']));
    });
  });

  testWidgets('LiveAgenticGraphWidget renders DAG and inspects nodes on desktop', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final sampleStories = <Map<String, dynamic>>[
      {
        'id': 'story-001',
        'title': 'The Luminous Lantern',
        'prompt': 'A brave fox explores a glowing forest',
        'theme': 'Adventure',
        'created_at': '2026-11-20T10:00:00Z',
        'words_simplified': [
          {'original': 'luminescent', 'replacement': 'glowing'},
        ],
        'content': {
          'story': {'title': 'The Luminous Lantern'},
          'characters': [
            {'name': 'Finn', 'gender': 'male'},
            {'name': 'Luna', 'gender': 'female'},
          ],
          'chapters': [{}, {}, {}],
        },
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: LiveAgenticGraphWidget(
              stories: sampleStories,
              backendOnline: true,
              backendLatencyMs: 38,
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('1. Architect'), findsWidgets);
    expect(find.text('4a. Vocab Scan'), findsWidgets);
    expect(find.text('ABOUT THIS AGENT'), findsOneWidget);
    expect(find.text('Live LangGraph Execution Topology'), findsNothing);
    expect(find.text('Live Execution Event Stream'), findsNothing);

    await tester.tap(find.text('3. Safety Critic').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Pedagogy, Safety & Gender'), findsWidgets);
  });

  testWidgets('LiveAgenticGraphWidget renders compact mobile view without overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: LiveAgenticGraphWidget(
              stories: [],
              backendOnline: false,
              backendLatencyMs: 0,
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Live LangGraph Execution Topology'), findsNothing);
    expect(find.text('Live Execution Event Stream'), findsNothing);
    expect(find.text('LANGGRAPH PIPELINE ARCHITECTURE'), findsOneWidget);
    expect(find.text('4a. Vocab Scan'), findsWidgets);
    expect(find.text('ABOUT THIS AGENT'), findsOneWidget);

    await tester.tap(find.text('3. Safety Critic').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Pedagogy, Safety & Gender Auditor'), findsOneWidget);
  });

  testWidgets('Aesthetic telemetry widgets render without overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              const Positioned.fill(child: AuroraMeshBackdrop()),
              SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const GlassSurfaceCard(
                      enableHover: true,
                      child: Column(
                        children: [
                          SafetyPostureRing(totalStories: 10, flaggedCount: 1),
                          SizedBox(height: 12),
                          KpiSparkline(points: [1, 3, 2, 5, 7], color: Color(0xFF8B5CF6)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const EndpointLatencyBarChart(
                      items: [
                        EndpointBarDatum(
                          label: 'Supabase Cloud DB & Auth',
                          latencyMs: 42,
                          isOnline: true,
                          color: Color(0xFF3ECF8E),
                        ),
                        EndpointBarDatum(
                          label: 'LangGraph Story API',
                          latencyMs: 0,
                          isOnline: false,
                          color: Color(0xFFF59E0B),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const OrbitalTelemetryHalo(
                      size: 132,
                      child: Icon(Icons.auto_awesome_rounded, color: Color(0xFF6D28D9)),
                    ),
                    const SizedBox(height: 16),
                    const UserGenerationChartCard(
                      items: [
                        UserStoryBarDatum(label: 'parent@example.com', cleanCount: 4, flaggedCount: 1),
                        UserStoryBarDatum(label: 'sarah@example.com', cleanCount: 2, flaggedCount: 0),
                      ],
                    ),
                    const SizedBox(height: 16),
                    AutoPilotWatchdogCard(
                      autoEnabled: true,
                      secondsRemaining: 14,
                      cycleDurationSeconds: 20,
                      feedMessages: const [
                        'Guardrail auto-audited 31 stories • 0 issues found',
                        '5/5 cloud services online • avg latency 120ms',
                      ],
                      onlineServices: 5,
                      totalServices: 5,
                      onToggleAuto: () {},
                      onSyncNow: () {},
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Endpoint Latency Profile'), findsOneWidget);
    expect(find.text('Per-User Output Volume'), findsOneWidget);
    expect(find.text('AUTO-MONITOR ON'), findsOneWidget);
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('42 ms'), findsOneWidget);
  });

  testWidgets('AdminLoginScreen renders cleanly on mobile without overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const AdminLoginScreen(),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('StoryNest Admin'), findsOneWidget);
    expect(find.text('Operations & Safety Portal'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text('Demo Access'), findsNothing);
    expect(find.text('Authorized: umerjadoon7007@gmail.com'), findsOneWidget);

    await tester.tap(find.text('Forgot Password?'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Forgot Password'), findsOneWidget);
    expect(find.text('Send Reset Email'), findsOneWidget);
    expect(find.text('umerjadoon7007@gmail.com'), findsWidgets);
  });

  group('Dynamic blocked keywords & Usage Analytics telemetry', () {
    test('ContentModerator enforces active custom blocked keywords and ignores inactive ones', () {
      final story = {
        'id': 's-kw-1',
        'title': 'The Secret Casino Island',
        'prompt': 'A fox visits a gambling tent on the beach',
        'content': {
          'introduction_pages': [
            {'page_text': 'The sun shone brightly over the waves.'},
          ],
        },
      };

      final inactiveRule = BlockedKeywordRule(
        id: 'kw-1',
        word: 'gambling',
        severity: 'HIGH',
        isActive: false,
        createdAt: DateTime(2026, 11, 20),
      );
      expect(
        ContentModerator.inspectStory(story, customRules: [inactiveRule]).isFlagged,
        isFalse,
      );

      final activeRule = inactiveRule.copyWith(isActive: true);
      final flagged = ContentModerator.inspectStory(story, customRules: [activeRule]);
      expect(flagged.isFlagged, isTrue);
      expect(flagged.highestSeverity, 'HIGH');
      expect(flagged.matchedTerms, contains('gambling'));
    });

    test('AdminTelemetryCalculator summarizes today, 7d, clean rate, vocab words & fallback split', () {
      final now = DateTime(2026, 11, 23, 14, 0);
      final stories = <Map<String, dynamic>>[
        {
          'id': 's1',
          'parent_id': 'u1',
          'created_at': DateTime(2026, 11, 23, 10, 0).toIso8601String(),
          'cover_image': 'https://example.com/c1.jpg',
          'generation_source': 'langgraph',
          'content': {
            'introduction_pages': [{}, {}, {}],
            'audit_summary': {
              'orchestration': 'LangGraph StateGraph',
              'words_simplified': [
                {'original': 'luminescent', 'replacement': 'glowing'},
              ],
            },
          },
        },
        {
          'id': 's2',
          'parent_id': 'u2',
          'created_at': DateTime(2026, 11, 21, 9, 0).toIso8601String(),
          'generation_source': 'openai_direct',
          'moderation_status': 'pending',
          'content': {
            'introduction_pages': [{}, {}],
            'audit_summary': {
              'words_simplified': [
                {'original': 'enigmatic', 'replacement': 'mysterious'},
                {'original': 'tremendous', 'replacement': 'huge'},
              ],
            },
          },
        },
      ];
      final reports = {
        's1': StoryModerationReport.clean,
        's2': const StoryModerationReport(
          isFlagged: true,
          highestSeverity: 'HIGH',
          categories: ['Profanity & Curse Words'],
          matchedTerms: ['badword'],
          matches: [],
        ),
      };

      final summary = AdminTelemetryCalculator.summarize(
        stories: stories,
        moderationReports: reports,
        nowOverride: now,
      );

      expect(summary.todayStories, 1);
      expect(summary.last7DaysStories, 2);
      expect(summary.totalStories, 2);
      expect(summary.activeUsers7d, 2);
      expect(summary.totalWordsSimplified, 3);
      expect(summary.cleanRatePercent, 50.0);
      expect(summary.avgScenesPerStory, 2.5);
      expect(summary.langGraphCount, 1);
      expect(summary.openAiFallbackCount, 1);
      expect(summary.missingCoverCount, 1);
      expect(summary.dailyBuckets.length, 7);
      expect(summary.dailyBuckets.last.label, 'Today');
      expect(summary.dailyBuckets.last.count, 1);
    });
  });

  group('SupabaseAdminGateway connected users merge', () {
    test('retains active owners and synthesizes users hidden by RLS', () {
      final merged = SupabaseAdminGateway.mergeConnectedUsers(
        adminEmail: 'umerjadoon7007@gmail.com',
        profiles: [
          {'id': 'admin-idle', 'email': 'umerjadoon7007@gmail.com'},
          {'id': 'parent-1', 'email': 'umerkhan@gmail.com', 'is_suspended': false},
        ],
        children: [
          {'id': 'c1', 'parent_id': 'hidden-uid-123456', 'name': 'Umer'},
          {'id': 'c2', 'parent_id': 'parent-1', 'name': 'Hamza'},
        ],
        stories: [
          {'id': 's1', 'parent_id': 'hidden-uid-123456', 'child_id': 'c1'},
        ],
      );

      final ids = merged.map((u) => u['id']).toList();
      expect(ids, isNot(contains('admin-idle')));
      expect(ids, containsAll(['parent-1', 'hidden-uid-123456']));
      final synthesized = merged.firstWhere((u) => u['id'] == 'hidden-uid-123456');
      expect(synthesized['email'], 'Parent of Umer (UID hidden-u)');
    });

    test('retains terminated accounts as TERMINATED entries unless actively re-registered', () {
      final merged = SupabaseAdminGateway.mergeConnectedUsers(
        adminEmail: 'umerjadoon7007@gmail.com',
        profiles: [
          {'id': 'parent-1', 'email': 'umerkhan@gmail.com', 'is_suspended': false},
        ],
        children: const [],
        stories: const [],
        terminatedAccounts: [
          {'id': 'term-1', 'email': 'gone_parent@gmail.com', 'reason': 'Terminated by parent'},
          {'id': 'term-dup', 'email': 'umerkhan@gmail.com', 'reason': 'Terminated by parent'},
        ],
      );

      final termUser = merged.firstWhere((u) => u['id'] == 'term-1');
      expect(termUser['email'], 'gone_parent@gmail.com');
      expect(termUser['is_terminated'], isTrue);
      expect(merged.where((u) => u['email'] == 'umerkhan@gmail.com').length, 1);
    });
  });

  testWidgets(
      'AdminDashboardScreen manages users, stories, blocked keywords, persistent moderation, incidents & analytics on mobile without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final prevOpenAiKey = ApiConfig.openAiApiKey;
    final prevAzureKey = ApiConfig.azureTtsKey;
    ApiConfig.openAiApiKey = 'sk-mock-1234567890-EB0A';
    ApiConfig.azureTtsKey = 'mock-azure-tts-key-0000';
    addTearDown(() {
      ApiConfig.openAiApiKey = prevOpenAiKey;
      ApiConfig.azureTtsKey = prevAzureKey;
    });

    final gateway = _FakeAdminDataGateway();

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Overview shows only KPIs, Daily App Usage chart & Top Users (no extra clutter, no 4/5 pill)
    expect(find.text('Connected Users'), findsOneWidget);
    expect(find.text('Child Profiles'), findsOneWidget);
    expect(find.text('Total Stories'), findsOneWidget);
    expect(find.text('Daily App Usage'), findsOneWidget);
    expect(find.text('DAILY STORY VOLUME (7 DAYS)'), findsOneWidget);
    expect(find.text('Top Users'), findsOneWidget);
    expect(find.textContaining('supabase_admin_setup.sql'), findsNothing);
    expect(find.text('AUTO-MONITOR ON'), findsNothing);
    expect(find.text('PIPELINE EXECUTION MODE'), findsNothing);
    expect(find.textContaining('Content Safety:'), findsNothing);
    expect(find.text('0/5'), findsNothing);
    expect(find.byTooltip('1 Incident Notification(s)'), findsOneWidget);

    await tester.tap(find.byTooltip('1 Incident Notification(s)'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.textContaining('Admin Incident'), findsNothing);
    expect(find.text('Open Safety & Moderation'), findsNothing);
    await tester.tap(find.text('Mark All Read'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(gateway.ackAllCalled, isTrue);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 250));

    // Safety tab is removed from mobile bottom navigation bar
    expect(find.text('Safety'), findsNothing);

    // Check Health and Pipeline tabs render on mobile without overflow
    await tester.tap(find.text('Health').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Check Live Now'), findsNothing);
    expect(find.text('API Credits, Quotas & Key Records'), findsOneWidget);
    expect(find.text('Details'), findsNWidgets(5));
    expect(find.text('Endpoint Latency (ms)'), findsNothing);

    await tester.tap(find.text('Pipeline').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Agentic Pipeline'), findsWidgets);
    expect(find.text('ABOUT THIS AGENT'), findsOneWidget);
    expect(find.text('Live Execution Event Stream'), findsNothing);
    expect(find.text('ORCHESTRATOR ACTIVE'), findsNothing);

    // 2. Stories tab (Connected Users Directory -> Pick User -> Inspect Stories + Images + Narrator Voices)
    await tester.tap(find.text('Stories').last);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('All Stories Audit Browser'), findsOneWidget);
    expect(find.text('parent@example.com'), findsOneWidget);
    expect(find.text('maya@example.com'), findsOneWidget);
    expect(find.text('Dragon Cloud Picnic'), findsNothing);

    // Admin has inspect-only access — NO Delete button exists
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Delete Story'), findsNothing);

    // Pick Maya from the Connected Users directory to inspect only Maya's stories
    await tester.tap(find.text('maya@example.com').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Dragon Cloud Picnic'), findsOneWidget);
    expect(find.text('Lantern Bunny Rescue'), findsNothing);
    // Filter bar only has ALL, CLEAN, FLAGGED (no DISMISSED or WITH IMAGES)
    expect(find.text('DISMISSED'), findsNothing);
    expect(find.text('WITH IMAGES'), findsNothing);

    // Outside story card shows ONLY cover image, title, generated date & Inspect Story button
    expect(find.textContaining('Prompt:'), findsNothing);
    expect(find.text('4 Total Scenes'), findsNothing);
    expect(find.text('2 Branch Logics'), findsNothing);
    expect(find.textContaining('Roger — Deep Storyteller'), findsNothing);
    expect(find.textContaining('Share rainbow frosting'), findsNothing);
    expect(find.textContaining('Luma swirled rainbow frosting'), findsNothing);

    // Inspect Maya's story: verifies totals (scenes, branches, images), narrator/character voices, artwork gallery, intro/branch scenes, no Raw JSON, and no green safety box
    await tester.ensureVisible(find.text('Inspect Story').first);
    await tester.tap(find.text('Inspect Story').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Story, Art & Voices'), findsOneWidget);
    expect(find.text('Safety & Vocab Audit'), findsOneWidget);
    expect(find.text('Raw JSON'), findsNothing);
    expect(find.text('STORY STRUCTURE & TOTALS'), findsOneWidget);
    expect(find.text('4 Total Scenes'), findsOneWidget);
    expect(find.text('1 Intro Scenes'), findsOneWidget);
    expect(find.text('2 Branch Logics'), findsOneWidget);
    expect(find.text('3 Branch Scenes'), findsOneWidget);
    expect(find.text('2 Images'), findsOneWidget);
    expect(find.text('NARRATOR & CHARACTER VOICES PICKED'), findsOneWidget);
    expect(find.textContaining('Roger — Deep Storyteller (en-US-RogerNeural)'), findsOneWidget);
    expect(find.textContaining('luma (female) → Jenny — Clear & Friendly (en-US-JennyNeural)'), findsOneWidget);
    expect(find.textContaining('GENERATED ARTWORK IMAGES (2)'), findsOneWidget);
    expect(find.text('Branch 1: Share rainbow frosting (2 scenes)'), findsOneWidget);
    expect(find.textContaining('Scene 1: Luma swirled rainbow frosting'), findsOneWidget);
    expect(find.textContaining('Scene 2: Zara cheered loudly'), findsOneWidget);
    expect(find.text('Branch 2: Nap on a fluffy star cloud (1 scene)'), findsOneWidget);
    expect(find.textContaining('Scene 1: They curled up softly'), findsOneWidget);

    await tester.tap(find.text('Safety & Vocab Audit'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Pedagogy & COPPA Compliance Verified'), findsNothing);
    expect(find.textContaining('AGENT 4 VOCABULARY REFINEMENTS'), findsOneWidget);
    await tester.tap(find.byTooltip('Close').last);
    await tester.pump(const Duration(milliseconds: 250));

    // Return to All Users directory and pick parent@example.com (who has 2 child accounts: Ayaan & Zoya)
    await tester.ensureVisible(find.text('All Users'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('All Users'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('parent@example.com'), findsOneWidget);
    await tester.tap(find.text('parent@example.com').last);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('PICK CHILD ACCOUNT (2)'), findsOneWidget);
    expect(find.text('Lantern Bunny Rescue'), findsOneWidget);
    expect(find.text('Midnight Casino Quest'), findsOneWidget);

    // Pick between child accounts under parent@example.com
    await tester.tap(find.text('Ayaan (1)'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Lantern Bunny Rescue'), findsOneWidget);
    expect(find.text('Midnight Casino Quest'), findsNothing);

    await tester.tap(find.text('Zoya (1)'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Midnight Casino Quest'), findsOneWidget);
    expect(find.text('Lantern Bunny Rescue'), findsNothing);

    await tester.tap(find.text('All Children (2)'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Lantern Bunny Rescue'), findsOneWidget);
    expect(find.text('Midnight Casino Quest'), findsOneWidget);

    await tester.ensureVisible(find.text('CLEAN').first);
    await tester.tap(find.text('CLEAN').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Lantern Bunny Rescue'), findsOneWidget);
    await tester.dragFrom(const Offset(180, 450), const Offset(0, -160));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search by story title, prompt, or child...'),
      'Bunny',
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Lantern Bunny Rescue'), findsOneWidget);
    expect(find.text('Midnight Casino Quest'), findsNothing);
    await tester.ensureVisible(find.byTooltip('Clear search'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.ensureVisible(find.text('ALL').first);
    await tester.tap(find.text('ALL').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Midnight Casino Quest'), findsOneWidget);

    // 3. Users & Children controls: View Stories (inspect-only); Suspend User stays hidden when < 10 flags
    await tester.tap(find.text('Users').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Users & Story Counts'), findsOneWidget);
    expect(find.text('parent@example.com'), findsOneWidget);
    expect(find.text('maya@example.com'), findsOneWidget);
    expect(find.text('ACTIVE'), findsNWidgets(2));
    expect(find.text('Suspend User'), findsNothing);

    await tester.ensureVisible(find.text('View Stories (2)'));
    await tester.tap(find.text('View Stories (2)'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ACCOUNT ACTIVE'), findsOneWidget);
    expect(find.text('0/10 bad prompts (unlocks at 10)'), findsOneWidget);
    expect(find.text('Suspend User'), findsNothing);
    expect(find.textContaining('Ayaan'), findsWidgets);
    expect(find.byTooltip('Delete Story'), findsNothing);
    await tester.tap(find.byTooltip('Close').last);
    await tester.pump(const Duration(milliseconds: 250));

    // 4. Verify Drawer removed Safety & Moderation and the badge above Sign Out; access Moderation via Alert Inbox
    await tester.tap(find.byTooltip('Open Menu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Safety & Moderation'), findsNothing);
    expect(find.text('TELEMETRY SYNCED'), findsNothing);
    await tester.tap(find.byTooltip('Close Drawer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byTooltip('Notifications'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Open Safety & Moderation'), findsNothing);
    expect(find.text('Clear All'), findsOneWidget);
    await tester.tap(find.text('Clear All'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No notification right now'), findsOneWidget);
    expect(find.textContaining('bad-prompt'), findsNothing);
    expect(find.text('Clear All'), findsNothing);
  });

  testWidgets('Narrow 320px phone viewport renders all tabs and story inspector without overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final prevOpenAiKey = ApiConfig.openAiApiKey;
    final prevAzureKey = ApiConfig.azureTtsKey;
    ApiConfig.openAiApiKey = 'sk-mock-1234567890-EB0A';
    ApiConfig.azureTtsKey = 'mock-azure-tts-key-0000';
    addTearDown(() {
      ApiConfig.openAiApiKey = prevOpenAiKey;
      ApiConfig.azureTtsKey = prevAzureKey;
    });

    final gateway = _FakeAdminDataGateway();

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    for (final tabLabel in ['Health', 'Pipeline', 'Stories', 'Users', 'Home']) {
      await tester.tap(find.text(tabLabel).last);
      await tester.pump(const Duration(milliseconds: 350));
    }

    // Verify story inspector with long vocabulary replacement pair does not overflow at 320px
    await tester.tap(find.text('Stories').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('parent@example.com').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Inspect Story').first);
    await tester.tap(find.text('Inspect Story').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Story, Art & Voices'), findsOneWidget);
    await tester.tap(find.byTooltip('Close').last);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Story, Art & Voices'), findsNothing);
  });

  testWidgets('Suspend User and Remove User stay hidden below 10 bad prompts and unlock at 10 bad prompts', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    List<PromptFlagRecord> makeBadPrompts(String uid, String email, int count) {
      return List.generate(
        count,
        (i) => PromptFlagRecord(
          id: 'pf-$uid-$i',
          parentId: uid,
          childId: 'c-$uid',
          userEmail: email,
          promptExcerpt: 'write a dirty curse word story $i',
          reason: 'harassment',
          categories: const ['harassment'],
          detector: 'OpenAI Moderation API',
          status: 'open',
          createdAt: DateTime.now(),
        ),
      );
    }

    final gateway = _CustomSnapshotGateway(
      users: [
        {'id': 'u-9bp', 'email': 'ninewarn@example.com', 'is_suspended': false},
        {'id': 'u-10bp', 'email': 'tenwarn@example.com', 'is_suspended': false},
      ],
      stories: const [],
      promptFlags: [
        ...makeBadPrompts('u-9bp', 'ninewarn@example.com', 9),
        ...makeBadPrompts('u-10bp', 'tenwarn@example.com', 10),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Users').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));

    // u-9bp (9 bad prompts) stays warning-only; only u-10bp (10 bad prompts) unlocks Suspend & Remove
    expect(find.text('WARNING • HIGH (9)'), findsOneWidget);
    expect(find.text('WARNING • CRITICAL (10)'), findsOneWidget);
    expect(find.text('Suspend User'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin_delete_user_u-9bp')), findsNothing);
    expect(find.byKey(const ValueKey('admin_delete_user_u-10bp')), findsOneWidget);

    await tester.ensureVisible(find.text('View Stories (0)').first);
    await tester.tap(find.text('View Stories (0)').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('PROMPT WARNINGS (9)'), findsOneWidget);
    expect(find.text('9/10 bad prompts (unlocks at 10)'), findsOneWidget);
    expect(find.text('Delete User'), findsNothing);
    await tester.tap(find.byTooltip('Close').last);
    await tester.pump(const Duration(milliseconds: 250));

    await tester.ensureVisible(find.text('Suspend User'));
    await tester.tap(find.text('Suspend User'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Suspend Parent Account?'), findsOneWidget);
    expect(find.textContaining('tenwarn@example.com'), findsWidgets);
    await tester.tap(find.text('Suspend User').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(gateway.suspendedUserId, 'u-10bp');
    expect(find.text('SUSPENDED'), findsOneWidget);
    expect(find.text('Reactivate User'), findsOneWidget);
  });

  testWidgets('Admin graduates account warning tier by bad prompt count and fires live notification when new bad prompt arrives', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 1. Unit check graduated warning tier calculation (Suspend unlocks when warnings exceed 10)
    expect(evaluateAccountFlagTier(badPromptCount: 0).shortBadge, 'ACTIVE');
    expect(evaluateAccountFlagTier(badPromptCount: 1).shortBadge, 'WARNING (1)');
    expect(evaluateAccountFlagTier(badPromptCount: 4).shortBadge, 'WARNING • MEDIUM (4)');
    expect(evaluateAccountFlagTier(badPromptCount: 8).shortBadge, 'WARNING • HIGH (8)');
    expect(evaluateAccountFlagTier(badPromptCount: 11).shortBadge, 'WARNING • CRITICAL (11)');
    expect(evaluateAccountFlagTier(badPromptCount: 4, isSuspended: true).shortBadge, 'SUSPENDED');

    final flags = <PromptFlagRecord>[
      PromptFlagRecord(
        id: 'pf-initial-1',
        parentId: 'u-low',
        userEmail: 'one@example.com',
        promptExcerpt: 'First bad attempt',
        reason: 'Profanity',
        createdAt: DateTime.now(),
      ),
    ];

    final gateway = _CustomSnapshotGateway(
      users: [
        {'id': 'u-low', 'email': 'one@example.com', 'is_suspended': false},
      ],
      stories: const [],
      promptFlags: flags,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          gatewayOverride: gateway,
          httpClientOverride: MockClient((_) async => http.Response('{"data":[]}', 200)),
          disableAutoSweep: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // Switch to Users tab and verify initial 1-warning badge & filter
    await tester.tap(find.text('Users').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('WARNING (1)'), findsOneWidget);
    expect(find.text('Warnings (1)'), findsOneWidget);

    // Simulate 3 more bad prompts arriving live from StoryNest app (total 4 -> Medium Warning)
    for (int i = 2; i <= 4; i++) {
      flags.insert(
        0,
        PromptFlagRecord(
          id: 'pf-new-$i',
          parentId: 'u-low',
          userEmail: 'one@example.com',
          promptExcerpt: 'Bad attempt #$i',
          reason: 'Explicit profanity',
          createdAt: DateTime.now(),
        ),
      );
    }

    // Trigger refresh -> Admin notifies immediately & escalates user warning tier + bell alert
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('WARNING • MEDIUM (4)'), findsOneWidget);
    expect(find.text('Bad Prompt Warning #4 • Medium Warning'), findsOneWidget);
    expect(find.byTooltip('1 Incident Notification(s)'), findsOneWidget);

    // Drain SnackBar timer
    // Drain SnackBar toast before inspecting the modal cards
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('API Health tab fetches real-time status, API credits & detects Supabase sleep', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    bool simulateAsleep = true;
    final mockClient = MockClient((request) async {
      final uri = request.url.toString();
      if (uri.contains('/rest/v1/stories')) {
        if (simulateAsleep) {
          return http.Response('{"message":"Project is paused"}', 540);
        }
        return http.Response('[]', 200);
      }
      if (uri.contains('api.openai.com/v1/models')) {
        if (simulateAsleep) {
          return http.Response('{"error":{"code":"insufficient_quota"}}', 429);
        }
        return http.Response('{"data":[]}', 200);
      }
      if (uri.contains('api.openai.com/v1/organization/costs')) {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'results': [
                  {
                    'amount': {'value': 4.75, 'currency': 'usd'},
                  }
                ],
              }
            ],
          }),
          200,
        );
      }
      if (uri.contains('issueToken')) {
        return http.Response('mock-azure-token', 200);
      }
      if (uri.contains('.modal.run/health')) {
        return http.Response(
          jsonEncode({'status': 'ok', 'model': 'FLUX.1-schnell', 'gpu': 'A100'}),
          200,
        );
      }
      if (uri.contains('/health')) {
        if (simulateAsleep) {
          throw http.ClientException('Connection refused');
        }
        return http.Response(
          jsonEncode({
            'status': 'healthy',
            'version': '2.0.0',
            'openai_configured': true,
            'supabase_configured': true,
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final prevOpenAiKey = ApiConfig.openAiApiKey;
    final prevAzureKey = ApiConfig.azureTtsKey;
    ApiConfig.openAiApiKey = 'sk-mock-1234567890-EB0A';
    ApiConfig.azureTtsKey = 'mock-azure-tts-key-0000';
    addTearDown(() {
      ApiConfig.openAiApiKey = prevOpenAiKey;
      ApiConfig.azureTtsKey = prevAzureKey;
    });

    final gateway = _FakeAdminDataGateway();

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
          httpClientOverride: mockClient,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Overview immediately highlights Supabase sleep warning
    expect(find.text('Supabase Cloud Database is Asleep or Paused'), findsOneWidget);
    expect(find.text('ASLEEP / PAUSED'), findsOneWidget);

    // Open Health tab: Check Live Now & top diagnostic container are removed; only crisp API buttons appear
    await tester.tap(find.text('Health').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('API Health & Credits'), findsWidgets);
    expect(find.text('API Credits, Quotas & Key Records'), findsOneWidget);
    expect(find.text('Check Live Now'), findsNothing);
    expect(find.text('4/5'), findsNothing);
    expect(find.text('Supabase Cloud Database is Asleep or Paused'), findsNothing);
    expect(find.text('LATENCY'), findsNothing);
    expect(find.text('OpenAI Multi-Agent LLM Engine'), findsOneWidget);
    expect(find.text('Supabase Cloud DB & Auth'), findsOneWidget);
    expect(find.text('Details'), findsNWidgets(5));

    // Open Supabase API button -> inspect all details inside dialog (sleep warning, DB records, key)
    await tester.ensureVisible(find.text('Supabase Cloud DB & Auth'));
    await tester.tap(find.text('Supabase Cloud DB & Auth'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('KEY USAGE TOTALS'), findsOneWidget);
    expect(find.text('Total Records'), findsOneWidget);
    expect(find.text('Parent Accounts'), findsOneWidget);
    expect(find.text('Child Profiles'), findsOneWidget);
    expect(find.text('Stories Stored'), findsOneWidget);
    expect(find.text('ASLEEP / PAUSED'), findsOneWidget);
    expect(find.text('Project Paused (Free-Tier Sleep)'), findsOneWidget);
    expect(find.text('Supabase Publishable Key'), findsOneWidget);
    expect(find.text('Re-check Endpoint'), findsOneWidget);

    // Re-check live inside Supabase detail dialog after project wakes up
    simulateAsleep = false;
    await tester.ensureVisible(find.text('Re-check Endpoint'));
    await tester.tap(find.text('Re-check Endpoint'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('ACTIVE & HEALTHY'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(milliseconds: 250));

    // Open OpenAI API button -> inspect clean LLM key usage totals, masked key & reveal key
    await tester.ensureVisible(find.text('OpenAI Multi-Agent LLM Engine'));
    await tester.tap(find.text('OpenAI Multi-Agent LLM Engine'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('KEY USAGE TOTALS'), findsOneWidget);
    expect(find.text('Stories Generated'), findsOneWidget);
    expect(find.text('Scenes Written'), findsOneWidget);
    expect(find.text('Characters Generated'), findsOneWidget);
    expect(find.text('Words Refined'), findsOneWidget);
    expect(find.textContaining('Org billing API requires Admin key'), findsNothing);
    expect(find.text('OpenAI API Key'), findsOneWidget);
    expect(find.text('sk-mock••••••EB0A'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Reveal key'));
    await tester.tap(find.byTooltip('Reveal key'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('sk-mock-1234567890-EB0A'), findsOneWidget);

    await tester.ensureVisible(find.text('Re-check Endpoint'));
    await tester.tap(find.text('Re-check Endpoint'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('MTD Spend: \$4.75 USD • Live API'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(milliseconds: 250));

    // Open Azure TTS API button -> inspect characters synthesized & distinct voices used
    await tester.ensureVisible(find.text('Azure Neural Cognitive TTS'));
    await tester.tap(find.text('Azure Neural Cognitive TTS'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Characters Used'), findsOneWidget);
    expect(find.text('Voices Used'), findsOneWidget);
    expect(find.text('Stories Voiced'), findsOneWidget);
    expect(find.text('Narrated Scenes'), findsOneWidget);
    expect(find.text('VOICES USED (4)'), findsOneWidget);
    expect(find.text('Aria'), findsOneWidget);
    expect(find.text('Guy'), findsOneWidget);
    expect(find.text('Roger'), findsOneWidget);
    expect(find.text('Jenny'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(milliseconds: 250));

    // Open Modal FLUX.1 API button -> inspect artwork generation totals
    await tester.ensureVisible(find.text('Modal Cloud GPU FLUX.1'));
    await tester.tap(find.text('Modal Cloud GPU FLUX.1'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Total Artwork'), findsOneWidget);
    expect(find.text('Story Covers'), findsOneWidget);
    expect(find.text('Scene Artwork'), findsOneWidget);
    expect(find.text('Illustrated Stories'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(milliseconds: 250));
  });

  testWidgets('Admin Users tab shows Deactivated and Terminated statuses/options and removes 10-warning user', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final gateway = _CustomSnapshotGateway(
      users: [
        {
          'id': 'u-active',
          'email': 'umerjadoon7007@gmail.com',
          'is_suspended': false,
          'is_deactivated': false,
        },
        {
          'id': 'u-paused',
          'email': 'paused_parent@gmail.com',
          // Real deactivate_my_account() sets both is_deactivated=true & is_suspended=true
          'is_suspended': true,
          'suspended_reason': 'Deactivated by parent',
          'is_deactivated': true,
        },
        {
          'id': 'u-10bad',
          'email': 'old_test@gmail.com',
          'is_suspended': false,
          'is_deactivated': false,
          'bad_prompt_count': 10,
        },
        {
          'id': 'u-terminated',
          'email': 'terminated_parent@gmail.com',
          'is_suspended': false,
          'is_deactivated': false,
          'is_terminated': true,
          'terminated_reason': 'Terminated by parent',
        },
      ],
      stories: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Users').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('All Users (4)'), findsOneWidget);
    expect(find.text('Deactivated (1)'), findsOneWidget);
    expect(find.text('Terminated (1)'), findsOneWidget);
    expect(find.text('Suspended (0)'), findsOneWidget);
    expect(find.text('DEACTIVATED'), findsOneWidget);
    expect(find.text('Deactivated by parent • Account paused safely'), findsOneWidget);
    expect(find.text('Reactivate User'), findsOneWidget);

    // Users below 10 bad prompts have no delete button; 10-bad-prompt user unlocks delete
    expect(find.byKey(const ValueKey('admin_delete_user_u-active')), findsNothing);
    expect(find.byKey(const ValueKey('admin_delete_user_u-paused')), findsNothing);
    expect(find.byKey(const ValueKey('admin_delete_user_u-10bad')), findsOneWidget);

    // Filter to Terminated and verify card & detail modal options
    await tester.tap(find.text('Terminated (1)'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('TERMINATED'), findsOneWidget);
    expect(find.text('Terminated by parent • Account & family data deleted'), findsOneWidget);
    expect(find.text('terminated_parent@gmail.com'), findsOneWidget);
    expect(find.text('old_test@gmail.com'), findsNothing);

    await tester.tap(find.text('View Stories (0)'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ACCOUNT TERMINATED'), findsOneWidget);
    expect(find.text('Remove Record'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 250));

    // Switch back to All Users and permanently remove the 10-bad-prompt user
    await tester.tap(find.text('All Users (4)'));
    await tester.pump(const Duration(milliseconds: 250));

    await tester.ensureVisible(find.byKey(const ValueKey('admin_delete_user_u-10bad')));
    await tester.tap(find.byKey(const ValueKey('admin_delete_user_u-10bad')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Remove User Account?'), findsOneWidget);

    await tester.tap(find.text('Remove User'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(gateway.deletedIds, equals(['u-10bad']));
    expect(find.textContaining('Could not remove'), findsNothing);
    expect(find.text('All Users (3)'), findsOneWidget);
    expect(find.text('old_test@gmail.com'), findsNothing);
    expect(find.text('umerjadoon7007@gmail.com'), findsOneWidget);
    // Drain SnackBar toast before inspecting the modal cards
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));

    // Removing a user emits an Account Removed notification in the bell inbox
    expect(find.byTooltip('1 Incident Notification(s)'), findsOneWidget);
    await tester.tap(find.byTooltip('1 Incident Notification(s)'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('User Account Removed'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 250));
  });

  testWidgets(
      'Admin Notifications keep ONLY bad prompt (with * masking) and termination/deactivation/removal alerts',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final flags = <PromptFlagRecord>[
      PromptFlagRecord(
        id: 'pf-mask-1',
        parentId: 'u-bad',
        userEmail: 'parent_bad@gmail.com',
        promptExcerpt: 'Write a sexy fucking dragon story',
        reason: 'The word "sexy" is inappropriate',
        createdAt: DateTime.now(),
      ),
    ];

    final incidents = <AdminIncident>[
      AdminIncident(
        id: 'inc-supa',
        stage: 'Supabase DB',
        severity: IssueSeverity.critical,
        title: 'Supabase Health Check Error (HTTP 401)',
        message: 'Old noisy DB error should stay hidden.',
        suggestion: '',
      ),
      AdminIncident(
        id: 'inc-openai',
        stage: 'OpenAI LLM',
        severity: IssueSeverity.critical,
        title: 'OpenAI Credits Exhausted',
        message: 'Old OpenAI error should stay hidden.',
        suggestion: '',
      ),
      AdminIncident(
        id: 'inc-mod',
        stage: 'Content Moderation',
        severity: IssueSeverity.warning,
        title: '1 Flagged User Story Record(s)',
        message: 'Old story moderation alert should stay hidden.',
        suggestion: '',
      ),
      AdminIncident(
        id: 'inc-term',
        stage: 'Account Terminated',
        severity: IssueSeverity.critical,
        title: 'Parent Account Terminated',
        message: 'gone_parent@gmail.com permanently terminated their StoryNest account.',
        suggestion: '',
      ),
      AdminIncident(
        id: 'inc-deact',
        stage: 'Account Deactivated',
        severity: IssueSeverity.warning,
        title: 'Parent Account Deactivated',
        message: 'paused_parent@gmail.com deactivated (paused) their parent account.',
        suggestion: '',
      ),
      AdminIncident(
        id: 'inc-child',
        stage: 'Child Profile Removed',
        severity: IssueSeverity.info,
        title: 'Child Profile Removed',
        message: 'parent_bad@gmail.com removed child profile "Ayaan".',
        suggestion: '',
      ),
    ];

    final gateway = _CustomSnapshotGateway(
      users: [
        {
          'id': 'u-bad',
          'email': 'parent_bad@gmail.com',
          'is_suspended': false,
          'bad_prompt_count': 1,
        },
      ],
      stories: const [],
      promptFlags: flags,
      incidents: incidents,
    );

    final mockClient = MockClient((request) async {
      final uri = request.url.toString();
      if (uri.contains('api.openai.com')) {
        return http.Response('{"error":"insufficient_quota"}', 429);
      }
      if (uri.contains('supabase.co')) {
        return http.Response('{"message":"Project paused"}', 540);
      }
      return http.Response('Not Found', 404);
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
          httpClientOverride: mockClient,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    // Only Account Terminated, Account Deactivated, Child Profile Removed -> 3 before Refresh;
    // Also verify new bad prompt arrives with * masking
    flags.insert(
      0,
      PromptFlagRecord(
        id: 'pf-mask-2',
        parentId: 'u-bad',
        userEmail: 'parent_bad@gmail.com',
        promptExcerpt: 'Another sexy dragon prompt',
        reason: 'Blocked "sexy" term',
        createdAt: DateTime.now(),
      ),
    );
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump(const Duration(milliseconds: 400));

    // Live toast hides the bad word with *
    expect(find.textContaining('se**'), findsWidgets);
    expect(find.textContaining('sexy'), findsNothing);

    // Drain SnackBar toast before inspecting the modal cards
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));

    // Open bell inbox -> 4 allowed alerts (3 lifecycle + 1 new masked bad prompt)
    expect(find.byTooltip('4 Incident Notification(s)'), findsOneWidget);
    await tester.tap(find.byTooltip('4 Incident Notification(s)'));
    await tester.pump(const Duration(milliseconds: 300));

    // Allowed notifications are present inside the Notifications modal (top items visible immediately, rest on scroll)
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.textContaining('Bad Prompt Warning #'),
      ),
      findsOneWidget,
    );
    expect(find.text('Parent Account Terminated'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -280));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Parent Account Deactivated'), findsOneWidget);
    expect(find.text('Child Profile Removed'), findsOneWidget);

    // Filtered non-relevant notifications are completely absent
    expect(find.text('Supabase Health Check Error (HTTP 401)'), findsNothing);
    expect(find.text('OpenAI Credits Exhausted'), findsNothing);
    expect(find.text('1 Flagged User Story Record(s)'), findsNothing);
    expect(find.textContaining('Supabase Project Asleep'), findsNothing);

    // Bad word in notification body is masked with *
    expect(find.textContaining('se**'), findsWidgets);
    expect(find.textContaining('sexy'), findsNothing);
  });

  testWidgets('AdminSplashScreen renders dark #1A152F background with transparent logo mark and zero overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(home: AdminSplashScreen()));
    await tester.pump(const Duration(milliseconds: 350));

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, const Color(0xFF1A152F));
    expect(find.text('StoryNest Admin'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/storynest_admin_mark.png',
      ),
      findsOneWidget,
    );
    // Unmount before 1100ms timer navigates into Supabase-backed screen
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Admin views timed auto-suspension info, lifts suspension early, and tracks 5-warning grace cycle', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final untilIso = DateTime.now().toUtc().add(const Duration(days: 2, hours: 14)).toIso8601String();
    final flags = List.generate(
      10,
      (i) => PromptFlagRecord(
        id: 'pf-grace-$i',
        parentId: 'u-auto',
        userEmail: 'auto_susp@gmail.com',
        promptExcerpt: 'bad prompt $i',
        reason: 'Profanity',
        createdAt: DateTime.now(),
      ),
    );

    final gateway = _CustomSnapshotGateway(
      users: [
        {
          'id': 'u-auto',
          'email': 'auto_susp@gmail.com',
          'is_suspended': true,
          'suspended_reason': 'Auto-suspended for 3 days (10/10 bad prompts)',
          'suspended_until': untilIso,
          'suspension_count': 1,
          'warning_cycle_start': 0,
          'warning_limit': 10,
          'bad_prompt_count': 10,
        },
      ],
      stories: const [],
      promptFlags: flags,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Users').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));

    // Displays timed suspension details + cycle info + early reactivate option
    expect(find.text('SUSPENDED'), findsOneWidget);
    expect(find.textContaining('Suspension #1'), findsOneWidget);
    expect(find.textContaining('left • Lifts'), findsOneWidget);
    expect(find.text('Reactivate User'), findsOneWidget);

    // Admin removes suspension early -> restores active access with 5 more warnings
    await tester.ensureVisible(find.text('Reactivate User'));
    await tester.tap(find.text('Reactivate User'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Reactivate Parent Account?'), findsOneWidget);
    expect(find.textContaining('5 additional warnings'), findsOneWidget);
    await tester.tap(find.text('Reactivate User').last);
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('SUSPENDED'), findsNothing);
    // Drain toast timer
    await tester.pump(const Duration(seconds: 5));

    // User gets 1 more bad prompt (#11 total -> 1/5 in grace cycle) -> does NOT immediately unlock Suspend
    flags.insert(
      0,
      PromptFlagRecord(
        id: 'pf-grace-new-1',
        parentId: 'u-auto',
        userEmail: 'auto_susp@gmail.com',
        promptExcerpt: 'new bad attempt 1',
        reason: 'Profanity',
        createdAt: DateTime.now(),
      ),
    );
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('WARNING (1/5)'), findsOneWidget);
    expect(find.text('Suspend User'), findsNothing);
    await tester.pump(const Duration(seconds: 5));

    // 4 more bad prompts (#15 total -> 5/5 in grace cycle) -> unlocks Suspend/Remove again!
    for (int i = 2; i <= 5; i++) {
      flags.insert(
        0,
        PromptFlagRecord(
          id: 'pf-grace-new-$i',
          parentId: 'u-auto',
          userEmail: 'auto_susp@gmail.com',
          promptExcerpt: 'new bad attempt $i',
          reason: 'Profanity',
          createdAt: DateTime.now(),
        ),
      );
    }
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('WARNING • CRITICAL (5/5)'), findsOneWidget);
    expect(find.text('Suspend User'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('Admin tapping Warnings opens simple bad prompts popup (not Safety screen) with View Prompt reveal toggle', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 840);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final gateway = _CustomSnapshotGateway(
      users: [
        {
          'id': 'u-warn-view',
          'email': 'warned_parent@gmail.com',
          'is_suspended': false,
          'bad_prompt_count': 2,
        },
      ],
      stories: const [],
      promptFlags: [
        PromptFlagRecord(
          id: 'pf-view-1',
          parentId: 'u-warn-view',
          userEmail: 'warned_parent@gmail.com',
          promptExcerpt: 'Write a sexy unicorn story',
          reason: 'The word "sexy" is unsafe for kids (RoBERTa score: 0.98).',
          detector: 'HuggingFace s-nlp/roberta_toxicity_classifier',
          createdAt: DateTime.now(),
        ),
        PromptFlagRecord(
          id: 'pf-view-2',
          parentId: 'u-warn-view',
          userEmail: 'warned_parent@gmail.com',
          promptExcerpt: 'ba*****',
          reason: 'The word "ba*****" is inappropriate for a children\'s story (RoBERTa score: 1.00).',
          detector: 'HuggingFace s-nlp/roberta_toxicity_classifier',
          createdAt: DateTime.now(),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Users').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.ensureVisible(find.text('Warnings').last);
    await tester.tap(find.text('Warnings').last);
    await tester.pump(const Duration(milliseconds: 300));

    // Must stay on Users tab and open the simple popup instead of switching to Safety & Moderation screen
    expect(find.text('Content Moderation'), findsNothing);
    expect(find.text('Bad Prompt Warnings'), findsOneWidget);
    // Must NOT leak HuggingFace, RoBERTa, or score strings inside the popup
    expect(find.textContaining('HuggingFace'), findsNothing);
    expect(find.textContaining('roberta'), findsNothing);
    expect(find.textContaining('RoBERTa score'), findsNothing);
    expect(find.text('"Write a se** unicorn story"'), findsOneWidget);
    expect(find.text('"ba*****"'), findsOneWidget);
    expect(find.textContaining('sexy'), findsNothing);
    expect(find.textContaining('bastard'), findsNothing);

    // Tapping View Prompt reveals the exact bad prompt written by the user
    await tester.tap(find.text('View Prompt').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('"Write a sexy unicorn story"'), findsOneWidget);
    expect(find.text('Hide Prompt'), findsOneWidget);

    // Tapping remaining View Prompt also unmasks legacy masked bad words cleanly
    await tester.tap(find.text('View Prompt').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('"bastard"'), findsOneWidget);

    // Tapping Hide All re-masks everything cleanly
    await tester.tap(find.text('Hide All'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('sexy'), findsNothing);
    expect(find.textContaining('bastard'), findsNothing);
    expect(find.text('"Write a se** unicorn story"'), findsOneWidget);
  });

  testWidgets('Admin Users tab displays 7-day scheduled deletion countdown badge and banner',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final scheduledAt =
        DateTime.now().toUtc().add(const Duration(days: 5, hours: 6));
    final gateway = _CustomSnapshotGateway(
      users: [
        {
          'id': 'u-grace-deleting',
          'email': 'grace_deleting@gmail.com',
          'is_suspended': false,
          'is_deactivated': true,
          'is_terminated': false,
          'deletion_requested_at':
              DateTime.now().toUtc().subtract(const Duration(days: 2)).toIso8601String(),
          'deletion_scheduled_for': scheduledAt.toIso8601String(),
        },
      ],
      stories: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          disableAutoSweep: true,
          gatewayOverride: gateway,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Users').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('DELETING'), findsOneWidget);
    expect(find.textContaining('Scheduled for deletion in 5 days'), findsOneWidget);
    expect(find.byKey(const ValueKey('admin_delete_user_u-grace-deleting')), findsOneWidget);
  });
}

class _CustomSnapshotGateway extends _FakeAdminDataGateway {
  List<Map<String, dynamic>> customUsers;
  List<Map<String, dynamic>> customStories;
  final List<PromptFlagRecord> customPromptFlags;
  final List<AdminIncident> customIncidents;
  String? suspendedUserId;
  final List<String> deletedIds = [];

  _CustomSnapshotGateway({
    required List<Map<String, dynamic>> users,
    required List<Map<String, dynamic>> stories,
    List<PromptFlagRecord> promptFlags = const [],
    List<AdminIncident> incidents = const [],
  })  : customUsers = users,
        customStories = stories,
        customPromptFlags = promptFlags,
        customIncidents = incidents;

  @override
  Future<AdminSnapshot> fetchDashboardSnapshot() async {
    return AdminSnapshot(
      users: customUsers,
      children: const [],
      stories: customStories,
      blockedKeywords: const [],
      incidents: customIncidents,
      promptFlags: customPromptFlags,
    );
  }

  @override
  Future<void> setUserSuspension({
    required String userId,
    required bool suspended,
    String? reason,
    int currentBadPromptCount = 0,
    int suspensionCount = 0,
    Duration duration = const Duration(days: 3),
  }) async {
    suspendedUserId = userId;
    for (final u in customUsers) {
      if (u['id'] == userId) {
        u['is_suspended'] = suspended;
        u['suspended_reason'] = suspended ? reason : null;
        if (suspended) {
          u['suspended_until'] = DateTime.now().toUtc().add(duration).toIso8601String();
          u['suspension_count'] = suspensionCount + 1;
        } else {
          final existingBad = (u['bad_prompt_count'] as num?)?.toInt() ?? 0;
          final eff = existingBad > currentBadPromptCount ? existingBad : currentBadPromptCount;
          u['suspended_until'] = null;
          u['is_deactivated'] = false;
          u['warning_cycle_start'] = eff;
          u['warning_limit'] = eff + 5;
        }
      }
    }
  }

  @override
  Future<void> deleteUserAccount(String userId) async {
    deletedIds.add(userId);
    customUsers = customUsers.where((u) => u['id'] != userId).toList();
    customStories = customStories
        .where((s) => s['parent_id'] != userId && s['user_id'] != userId)
        .toList();
  }
}

class _FakeAdminDataGateway implements AdminDataGateway {
  static const String _tinyPngDataUri =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

  bool ackAllCalled = false;
  bool? suspensionUpdatedTo;
  final List<String> deletedUserIds = [];
  final List<String> addedKeywords = [];
  final Map<String, String> savedModerationStatuses = {};

  final List<Map<String, dynamic>> _users = [
    {
      'id': 'user-1',
      'email': 'parent@example.com',
      'is_suspended': false,
      'suspended_reason': null,
    },
    {
      'id': 'user-2',
      'email': 'maya@example.com',
      'is_suspended': false,
      'suspended_reason': null,
    },
  ];

  final List<Map<String, dynamic>> _children = [
    {
      'id': 'child-1',
      'parent_id': 'user-1',
      'name': 'Ayaan',
      'age': 6,
      'gender': 'Boy',
    },
    {
      'id': 'child-3',
      'parent_id': 'user-1',
      'name': 'Zoya',
      'age': 4,
      'gender': 'Girl',
    },
    {
      'id': 'child-2',
      'parent_id': 'user-2',
      'name': 'Zara',
      'age': 5,
      'gender': 'Girl',
    },
  ];

  final List<Map<String, dynamic>> _stories = [
    {
      'id': 'story-1',
      'parent_id': 'user-1',
      'child_id': 'child-1',
      'title': 'Lantern Bunny Rescue',
      'prompt': 'A cheerful rabbit shares a lantern in the woods',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'moderation_status': 'pending',
      'generation_source': 'langgraph',
      'voice_cast': {
        'narrator_voice': 'en-US-AriaNeural',
        'characters': {'pip': 'en-US-GuyNeural'},
        'genders': {'pip': 'male'},
      },
      'content': {
        'title': 'Lantern Bunny Rescue',
        'characters': [
          {'name': 'Pip', 'gender': 'male'},
        ],
        'introduction_pages': [
          {'page_text': "Pip smiled gently, 'Welcome friends!'"},
        ],
        'audit_summary': {
          'words_simplified': [
            {
              'original': 'supercalifragilisticillumination',
              'replacement': 'brightly glowing soft forest lantern',
            },
          ],
        },
      },
    },
    {
      'id': 'story-2',
      'parent_id': 'user-1',
      'child_id': 'child-3',
      'title': 'Midnight Casino Quest',
      'prompt': 'A fox finds a casino tent on a hill',
      'created_at': DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String(),
      'moderation_status': 'pending',
      'generation_source': 'openai_direct',
      'content': {
        'title': 'Midnight Casino Quest',
        'characters': [],
        'introduction_pages': [
          {'page_text': 'The fox walked calmly down the hill.'},
        ],
      },
    },
    {
      'id': 'story-3',
      'parent_id': 'user-2',
      'child_id': 'child-2',
      'title': 'Dragon Cloud Picnic',
      'prompt': 'Zara and a sleepy dragon share cloudberry cupcakes',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'moderation_status': 'pending',
      'generation_source': 'langgraph',
      'cover_image': _tinyPngDataUri,
      'page_images': {
        'watercolor dragon eating cupcakes on soft clouds':
            'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAQAAAD6rJmsAAAADElEQVR42mNk+M8AAwAI/AL+X8tW2wAAAABJRU5ErkJggg==',
      },
      'voice_cast': {
        'narrator_voice': 'en-US-RogerNeural',
        'characters': {'luma': 'en-US-JennyNeural'},
        'genders': {'luma': 'female'},
      },
      'content': {
        'title': 'Dragon Cloud Picnic',
        'characters': [
          {'name': 'Luma', 'gender': 'female'},
        ],
        'introduction_pages': [
          {
            'page_text': "Luma laughed brightly, 'Pass the cloudberry jam!'",
            'image_prompt': 'watercolor dragon eating cupcakes on soft clouds',
          },
        ],
        'choices': [
          {
            'option_text': 'Share rainbow frosting',
            'continuation_pages': [
              {'page_text': 'Luma swirled rainbow frosting onto every warm cupcake.'},
              {'page_text': 'Zara cheered loudly as sparkles drifted across the cloud.'},
            ],
          },
          {
            'option_text': 'Nap on a fluffy star cloud',
            'continuation_pages': [
              {'page_text': 'They curled up softly while lullaby breezes hummed.'},
            ],
          },
        ],
      },
    },
  ];

  final List<BlockedKeywordRule> _keywords = [];

  final List<AdminIncident> _incidents = [
    AdminIncident(
      id: 'inc-1',
      stage: 'Account Deactivated',
      severity: IssueSeverity.warning,
      title: 'Parent Account Deactivated',
      message: 'paused@example.com deactivated (paused) their parent account.',
      suggestion: '',
    ),
  ];

  @override
  Future<AdminSnapshot> fetchDashboardSnapshot() async {
    return AdminSnapshot(
      users: _users,
      children: _children,
      stories: _stories,
      blockedKeywords: List.from(_keywords),
      incidents: List.from(_incidents),
      schemaSetupMissing: true,
    );
  }

  @override
  Future<void> setUserSuspension({
    required String userId,
    required bool suspended,
    String? reason,
    int currentBadPromptCount = 0,
    int suspensionCount = 0,
    Duration duration = const Duration(days: 3),
  }) async {
    suspensionUpdatedTo = suspended;
    for (final u in _users) {
      if (u['id'] == userId) {
        u['is_suspended'] = suspended;
        u['suspended_reason'] = suspended ? reason : null;
        if (suspended) {
          u['suspended_until'] = DateTime.now().toUtc().add(duration).toIso8601String();
          u['suspension_count'] = suspensionCount + 1;
        } else {
          final existingBad = (u['bad_prompt_count'] as num?)?.toInt() ?? 0;
          final eff = existingBad > currentBadPromptCount ? existingBad : currentBadPromptCount;
          u['suspended_until'] = null;
          u['is_deactivated'] = false;
          u['warning_cycle_start'] = eff;
          u['warning_limit'] = eff + 5;
        }
      }
    }
  }

  @override
  Future<void> deleteUserAccount(String userId) async {
    deletedUserIds.add(userId);
    _users.removeWhere((u) => u['id'] == userId);
    _children.removeWhere((c) => c['parent_id'] == userId);
    _stories.removeWhere((s) => s['parent_id'] == userId);
  }

  @override
  Future<void> saveStoryModerationStatus({
    required String storyId,
    required String status,
    required String adminEmail,
  }) async {
    savedModerationStatuses[storyId] = status;
    for (final s in _stories) {
      if (s['id'] == storyId) s['moderation_status'] = status;
    }
  }

  @override
  Future<BlockedKeywordRule> addBlockedKeyword({
    required String word,
    required String severity,
    required String category,
    required String adminEmail,
  }) async {
    addedKeywords.add(word);
    final rule = BlockedKeywordRule(
      id: 'kw-${_keywords.length + 1}',
      word: word,
      severity: severity,
      category: category,
      isActive: true,
      createdBy: adminEmail,
      createdAt: DateTime.now(),
    );
    _keywords.insert(0, rule);
    return rule;
  }

  @override
  Future<void> toggleBlockedKeyword({required String id, required bool isActive}) async {
    for (int i = 0; i < _keywords.length; i++) {
      if (_keywords[i].id == id) {
        _keywords[i] = _keywords[i].copyWith(isActive: isActive);
      }
    }
  }

  @override
  Future<void> deleteBlockedKeyword(String id) async {
    _keywords.removeWhere((k) => k.id == id);
  }

  @override
  Future<AdminIncident> recordIncident(AdminIncident incident) async {
    _incidents.insert(0, incident);
    return incident;
  }

  @override
  Future<void> acknowledgeIncident(String id) async {
    for (final i in _incidents) {
      if (i.id == id) i.acknowledged = true;
    }
  }

  @override
  Future<void> acknowledgeAllIncidents() async {
    ackAllCalled = true;
    for (final i in _incidents) {
      i.acknowledged = true;
    }
  }

  @override
  Future<void> clearAllIncidents() async {
    _incidents.clear();
  }
}
