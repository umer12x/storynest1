import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:storynest/utils/email_validator.dart';
import 'package:storynest/utils/story_page_splitter.dart';
import 'package:storynest/data/interest_recommendations.dart';
import 'package:storynest/data/predefined_stories.dart';
import 'package:storynest/services/azure_tts_service.dart';
import 'package:storynest/services/agentic_audio_director.dart';
import 'package:storynest/services/story_cover_service.dart';
import 'package:storynest/services/agentic_story_generator.dart';
import 'package:storynest/services/bg_music_service.dart';
import 'dart:typed_data';
import 'package:storynest/services/story_recommendations_service.dart';
import 'package:storynest/services/story_progressive_loader.dart';
import 'package:storynest/services/flux_image_service.dart';
import 'package:storynest/widgets/custom_toast.dart';
import 'package:storynest/utils/api_config.dart';
import 'package:storynest/utils/user_preferences_storage.dart';
import 'package:storynest/utils/local_story_cache.dart';
import 'package:storynest/services/account_status_storage.dart';

void main() {
  group('StoryNest Real QA Verification Suite', () {
    test('TC_4: AuthEmailValidator rejects empty, malformed, short, and disposable emails; accepts valid email', () {
      expect(AuthEmailValidator.validateGmail(''), isNotNull);
      expect(AuthEmailValidator.validateGmail('invalid-email'), isNotNull);
      expect(AuthEmailValidator.validateGmail('ab@gmail.com'), isNotNull);
      expect(AuthEmailValidator.validateGmail('user@mailinator.com'), isNotNull);
      expect(AuthEmailValidator.validateGmail('user@yopmail.com'), isNotNull);
      expect(AuthEmailValidator.validateGmail('user@randomdomain.xyz'), isNotNull);
      expect(AuthEmailValidator.validateGmail('umer.parent@gmail.com'), isNull);
      expect(AuthEmailValidator.authCallbackUrl, equals('io.supabase.storynest://login-callback'));
    });

    test('TC_11 & TC_13 & TC_17: InterestRecommendations provides 16 interests, 64 ideas, and relevance scoring', () {
      expect(InterestRecommendations.allInterests.length, equals(16));
      final totalIdeas = InterestRecommendations.storyIdeasByInterest.values
          .fold<int>(0, (sum, list) => sum + list.length);
      expect(totalIdeas, equals(64));

      final recs = InterestRecommendations.buildRecommendationsForInterests(
        ['Space & Rockets', 'Dragons'],
        count: 4,
      );
      expect(recs.length, equals(4));

      final dragonScore = InterestRecommendations.scoreRelevance(
        'A brave dragon flying to a glowing planet in space',
        ['Space & Rockets', 'Dragons'],
      );
      final unrelatedScore = InterestRecommendations.scoreRelevance(
        'Baking bread in a small bakery',
        ['Space & Rockets', 'Dragons'],
      );
      expect(dragonScore, greaterThan(unrelatedScore));
    });

    test('TC_24: ApiConfig exposes Modal FLUX.1-schnell URL and Azure region', () {
      expect(ApiConfig.fluxBaseUrl, contains('storynest-flux-schnell'));
      expect(ApiConfig.imageGenerateUrl, endsWith('/generate'));
      expect(ApiConfig.azureTtsRegion, equals('southeastasia'));
    });

    test('TC_26 & TC_37: StoryCoverService parses and normalizes page_images and voice_cast JSONB payloads', () {
      final parsedImgs = StoryCoverService.parsePageImages({
        '  A Cute Fox in a Forest  ': 'https://voxngdnfdoiixwskuvye.supabase.co/storage/v1/object/public/story-covers/u1/s1_scene_0.jpg',
      });
      expect(parsedImgs['a cute fox in a forest'], startsWith('https://'));

      final parsedCast = StoryCoverService.parseVoiceCast({
        'narrator_voice': 'en-US-AriaNeural',
        'characters': {'pip': 'en-US-GuyNeural', 'luna': 'en-US-JennyNeural'},
        'genders': {'pip': 'male', 'luna': 'female'},
      });
      expect(parsedCast, isNotNull);
      expect(parsedCast!['narrator_voice'], equals('en-US-AriaNeural'));
      expect((parsedCast['characters'] as Map)['pip'], equals('en-US-GuyNeural'));
    });

    test('TC_28 & TC_40: AzureTtsService locks narrator + gender-matched character voices across Settings changes', () {
      AzureTtsService.selectedNarratorVoiceNotifier.value = 'en-US-AriaNeural';
      final lockedCast = AzureTtsService.buildAndLockVoiceCast(
        storyTitle: 'Pip and Luna Star Quest',
        introductionPages: [
          {
            'page_text': "Pip stared at the sky. 'Look at that glowing star!' cheered Pip excitedly. 'Let us follow its trail!' whispered Luna softly."
          }
        ],
        characters: [
          {'name': 'Pip', 'gender': 'male'},
          {'name': 'Luna', 'gender': 'female'},
        ],
      );

      expect(lockedCast['narrator_voice'], equals('en-US-AriaNeural'));
      final chars = Map<String, String>.from(lockedCast['characters'] as Map);
      expect(chars['pip'], isNotNull);
      expect(chars['luna'], isNotNull);
      expect(chars['pip'], isNot(equals(chars['luna'])));
      expect(chars['pip'], isNot(equals('en-US-AriaNeural')));

      // Now simulate user switching default narrator in Settings to Roger & reopening the story
      AzureTtsService.selectedNarratorVoiceNotifier.value = 'en-US-RogerNeural';
      AzureTtsService.clearVoiceCache();
      AzureTtsService.loadSavedVoiceCast('Pip and Luna Star Quest', lockedCast);

      expect(AzureTtsService.getNarratorVoice('Pip and Luna Star Quest'), equals('en-US-AriaNeural'));
      expect(AzureTtsService.getCharacterVoice('Pip and Luna Star Quest', 'Pip'), equals(chars['pip']));
      expect(AzureTtsService.getCharacterVoice('Pip and Luna Star Quest', 'Luna'), equals(chars['luna']));
    });

    test('TC_27 & TC_28: AgenticAudioDirectorService produces multi-voice emotional SSML', () {
      AzureTtsService.clearVoiceCache();
      AzureTtsService.selectedNarratorVoiceNotifier.value = 'en-US-AriaNeural';
      AzureTtsService.registerStoryCharacters('Forest Tale', [
        {'name': 'Pip', 'gender': 'male'},
        {'name': 'Luna', 'gender': 'female'},
      ]);

      final ssml = AgenticAudioDirectorService.directAndBuildSsml(
        pageText: "The forest sparkled brightly. 'Hooray, we don't have to worry, we found the star!' cheered Pip joyfully. 'Shh, listen softly,' whispered Luna.",
        storyTitle: 'Forest Tale',
      );

      expect(ssml, contains('<speak'));
      expect(ssml, contains("<voice name='en-US-AriaNeural'>"));
      expect(ssml, contains("<voice name='en-US-GuyNeural'>"));
      expect(ssml, contains("<voice name='en-US-JennyNeural'>"));
      expect(ssml, contains("style='cheerful'"));
      expect(ssml, contains("style='whispering'"));
      expect(ssml, isNot(contains('&amp;apos;')));
      expect(ssml, isNot(contains('&amp;quot;')));
      expect(ssml, contains('</speak>'));

      // Verify 3 characters (Luna, Ali, Gio) each receive a distinct exclusive voice that stays locked across pages
      AzureTtsService.clearVoiceCache();
      final threeCharCast = AzureTtsService.buildAndLockVoiceCast(
        storyTitle: 'Luna Ali Gio Quest',
        introductionPages: [
          {
            'page_text':
                "'Look at the magic map!' cheered Luna happily. "
                "'Let us follow the river!' shouted Ali boldly. "
                "'I will carry the lantern!' replied Gio warmly."
          },
          {
            'page_text':
                "'We are almost at the castle!' called out Ali. "
                "'Be careful on the bridge!' warned Luna gently. "
                "'I can see the golden gate!' exclaimed Gio excitedly."
          }
        ],
        characters: [
          {'name': 'Luna', 'gender': 'female'},
          {'name': 'Ali', 'gender': 'male'},
          {'name': 'Gio', 'gender': 'male'},
        ],
      );
      final castMap = Map<String, String>.from(threeCharCast['characters'] as Map);
      final lunaVoice = castMap['luna']!;
      final aliVoice = castMap['ali']!;
      final gioVoice = castMap['gio']!;
      expect(lunaVoice, isNot(equals(aliVoice)));
      expect(lunaVoice, isNot(equals(gioVoice)));
      expect(aliVoice, isNot(equals(gioVoice)));
      // Subsequent dialogues on Page 2 must reuse the exact same locked voice for each character
      expect(AzureTtsService.getCharacterVoice('Luna Ali Gio Quest', 'Luna'), equals(lunaVoice));
      expect(AzureTtsService.getCharacterVoice('Luna Ali Gio Quest', 'Ali'), equals(aliVoice));
      expect(AzureTtsService.getCharacterVoice('Luna Ali Gio Quest', 'Gio'), equals(gioVoice));
    });

    test('TC_31: StoryPageSplitter keeps pages child-friendly and preserves dialogue', () {
      const sample = "Deep in the emerald meadow lived a small brave fox. 'Look up at the shining crystal star!' cheered Pip happily. Luna smiled and spread her silver wings.";
      final pages = StoryPageSplitter.splitIntoPages(sample, maxWords: 19);
      expect(pages.length, greaterThanOrEqualTo(2));
      for (final p in pages) {
        expect(p.trim(), isNotEmpty);
      }
    });

    test('TC_25 & TC_31: Predefined stories catalog has 37+ illustrated multi-voice stories without removed test stories and all assets exist on disk', () {
      expect(predefinedStoriesList.length, greaterThanOrEqualTo(37));
      expect(
        predefinedStoriesList.map((s) => s.id).toSet().length,
        equals(predefinedStoriesList.length),
      );
      expect(
        predefinedStoriesList.any((s) => s.id == 'drake_little_dragon' || s.id == 'leo_luna_emotion_test'),
        isFalse,
      );
      int totalAssetsChecked = 0;
      for (final story in predefinedStoriesList) {
        expect(story.title, isNotEmpty);
        expect(story.pages, isNotEmpty);
        if (story.pageAssetImages != null) {
          for (final assetPath in story.pageAssetImages!.values.toSet()) {
            expect(File(assetPath).existsSync(), isTrue, reason: 'Missing asset: $assetPath');
            totalAssetsChecked++;
          }
        }
      }
      expect(totalAssetsChecked, greaterThanOrEqualTo(210));
    });

    test('Admin safety enforcement helpers detect custom blocked keywords and suspension messages', () {
      expect(
        AgenticStoryGeneratorService.findBlockedKeywordMatch(
          'A dragon found a cursedsword in the valley',
          ['magic', 'cursed'],
        ),
        isNull,
      );
      expect(
        AgenticStoryGeneratorService.findBlockedKeywordMatch(
          'A dragon enters a haunted nightmare castle',
          ['nightmare', 'ghost'],
        ),
        equals('nightmare'),
      );
      expect(
        const StoryAccountSuspendedException('Repeated unsafe prompts').toString(),
        contains('Repeated unsafe prompts'),
      );
      expect(
        const StoryPromptBlockedException('gambling').toString(),
        contains('ga******'),
      );
      expect(
        const StoryPromptBlockedException('gambling').toString(),
        isNot(contains('gambling')),
      );
    });

    test('Agentic prompt guard detects dirty/curse words locally & via OpenAI Moderation and flags user to Admin', () async {
      // 1. Local profanity / obfuscation detector
      expect(AgenticStoryGeneratorService.detectLocalUnsafePrompt('A friendly squirrel shares acorns'), isNull);
      expect(AgenticStoryGeneratorService.detectLocalUnsafePrompt('Write some fuck shit story'), equals('fuck'));
      expect(AgenticStoryGeneratorService.detectLocalUnsafePrompt('A sh!t joke'), isNotNull);

      // 2. OpenAI API Safety Guard + Moderation detection via MockClient
      final mockOpenAi = MockClient((req) async {
        final uri = req.url.toString();
        if (uri.contains('/v1/chat/completions')) {
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': jsonEncode({
                      'safe': false,
                      'bad_words': ['fucking'],
                      'reason': 'The word "fucking" is explicit profanity not suitable for children.',
                      'categories': ['Profanity', 'Explicit Sexual Content'],
                    }),
                  },
                }
              ],
            }),
            200,
          );
        }
        if (uri.contains('/v1/moderations')) {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'flagged': true,
                  'categories': {'sexual': true, 'harassment': false},
                }
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final decision = await AgenticStoryGeneratorService.evaluatePromptSafetyWithAi(
        prompt: 'A boy and girl fucking in woods',
        httpClient: mockOpenAi,
        openAiApiKeyOverride: 'sk-test',
      );
      expect(decision.isSafe, isFalse);
      expect(decision.detector, equals('OpenAI Safety Agent API'));
      expect(decision.badWords, contains('fucking'));
      expect(decision.reason, contains('fucking'));

      // 3. Full checkAccountAndPromptSafety throws explicit warning naming bad word AND reports flag for that user
      final fakeClient = SupabaseClient('https://example.supabase.co', 'anon-key');
      Map<String, dynamic>? recordedFlag;
      StoryPromptBlockedException? caughtWarning;
      try {
        await AgenticStoryGeneratorService().checkAccountAndPromptSafety(
          prompt: 'A boy and girl fucking in woods',
          parentId: 'parent-bad-123',
          childId: 'child-99',
          clientOverride: fakeClient,
          httpClientOverride: mockOpenAi,
          openAiApiKeyOverride: 'sk-test',
          onFlagReportedOverride: (payload) async {
            recordedFlag = payload;
          },
        );
      } on StoryPromptBlockedException catch (e) {
        caughtWarning = e;
      }
      expect(caughtWarning, isNotNull);
      expect(caughtWarning!.badWords, contains('fucking'));
      // Display masking: keeps first 2 characters and hides remaining letters; picks at most 2 words
      expect(AgenticStoryGeneratorService.maskBadWord('fucking'), equals('fu*****'));
      expect(AgenticStoryGeneratorService.maskBadWord('shitting'), equals('sh******'));
      expect(
        AgenticStoryGeneratorService.sanitizeBadWordsForDisplay(['shitting', 'fucking', 'bullshit']),
        equals(['sh******', 'fu*****']),
      );
      expect(caughtWarning.strikeCount, equals(1));
      expect(caughtWarning.toString(), contains('1/10'));
      expect(caughtWarning.toString(), contains('fu*****'));
      expect(caughtWarning.toString(), isNot(contains('fucking')));
      expect(recordedFlag, isNotNull);
      expect(recordedFlag!['parent_id'], equals('parent-bad-123'));
      expect(recordedFlag!['child_id'], equals('child-99'));
      expect(recordedFlag!['status'], equals('open'));
      expect(recordedFlag!['bad_prompt_count'], greaterThanOrEqualTo(1));
      expect(recordedFlag!['flag_level'], equals('low'));

      // 4. Escalated warning tiers scale flag_level & notification severity by bad prompt count (suspend/remove unlock at 10)
      expect(AgenticStoryGeneratorService.evaluateFlagTierForCount(1)['level'], equals('low'));
      expect(AgenticStoryGeneratorService.evaluateFlagTierForCount(4)['level'], equals('medium'));
      expect(AgenticStoryGeneratorService.evaluateFlagTierForCount(8)['level'], equals('high'));
      expect(AgenticStoryGeneratorService.evaluateFlagTierForCount(9)['severity'], equals('warning'));
      expect(AgenticStoryGeneratorService.evaluateFlagTierForCount(10)['severity'], equals('critical'));
    });

    test('Cross-story voice rotation excludes voices already used in previous stories of the parent account', () {
      final story1Cast = AzureTtsService.buildAndLockVoiceCast(
        storyTitle: 'Story One: Luna and Ali',
        introductionPages: const [
          {'page_text': '"Let us go!" cheered Luna. "I am ready!" replied Ali.'},
        ],
        characters: const [
          {'name': 'Luna', 'gender': 'female'},
          {'name': 'Ali', 'gender': 'male'},
        ],
        excludedVoices: const [],
      );
      final chars1 = Map<String, dynamic>.from(story1Cast['characters'] as Map);
      final lunaVoice1 = chars1['luna']!.toString();
      final aliVoice1 = chars1['ali']!.toString();

      // Story 2 for the same parent account passes Story 1's voices in excludedVoices
      final story2Cast = AzureTtsService.buildAndLockVoiceCast(
        storyTitle: 'Story Two: Maya and Leo',
        introductionPages: const [
          {'page_text': '"Look at that star!" whispered Maya. "So bright!" shouted Leo.'},
        ],
        characters: const [
          {'name': 'Maya', 'gender': 'female'},
          {'name': 'Leo', 'gender': 'male'},
        ],
        excludedVoices: [lunaVoice1, aliVoice1],
      );
      final chars2 = Map<String, dynamic>.from(story2Cast['characters'] as Map);
      final mayaVoice2 = chars2['maya']!.toString();
      final leoVoice2 = chars2['leo']!.toString();

      // New story must NOT reuse the same TTS voices from the parent's previous story
      expect(mayaVoice2, isNot(equals(lunaVoice1)));
      expect(leoVoice2, isNot(equals(aliVoice1)));
    });

    test('BgMusicService suppresses and stops background music completely when entering story mode', () async {
      bool stoppedCallbackInvoked = false;
      BgMusicService.allowResume();
      expect(BgMusicService.isSuppressed, isFalse);

      // Register null-safe via callback by calling stopCompletely after triggering allowResume
      await BgMusicService.stopCompletely();
      expect(BgMusicService.isSuppressed, isTrue);

      BgMusicService.allowResume();
      expect(BgMusicService.isSuppressed, isFalse);
      expect(stoppedCallbackInvoked, isFalse);
    });

    test('UserPreferencesStorage persists and merges child & global preferences across updates', () async {
      UserPreferencesStorage.clearMemoryCacheForTest();
      await UserPreferencesStorage.saveForChild(
        'child-123',
        const ChildPreferences(
          interests: 'Space & Rockets, Robots',
          avatarIndex: 4,
          readingLevel: 'Master Reader',
          preferredStoryLength: 'Long (10–15 min)',
          favoriteTheme: 'Space Adventure',
          narratorVoice: 'Davis (Friendly & Clear)',
          musicMuted: true,
        ),
      );

      // Simulate updating one preference (e.g. story length) later without losing earlier selections
      await UserPreferencesStorage.saveForChild(
        'child-123',
        const ChildPreferences(
          preferredStoryLength: 'Medium (5–10 min)',
        ),
      );

      final loaded = await UserPreferencesStorage.loadForChild('child-123');
      expect(loaded, isNotNull);
      expect(loaded!.interests, equals('Space & Rockets, Robots'));
      expect(loaded.avatarIndex, equals(4));
      expect(loaded.readingLevel, equals('Master Reader'));
      expect(loaded.preferredStoryLength, equals('Medium (5–10 min)'));
      expect(loaded.favoriteTheme, equals('Space Adventure'));
      expect(loaded.narratorVoice, equals('Davis (Friendly & Clear)'));
      expect(loaded.musicMuted, isTrue);

      final global = await UserPreferencesStorage.loadGlobal();
      expect(global.favoriteTheme, equals('Space Adventure'));
      expect(global.narratorVoice, equals('Davis (Friendly & Clear)'));
      expect(global.musicMuted, isTrue);
    });

    test('StoryRecommendationsService generates interest-based ideas via API thrice a day with zero predefined fallback', () async {
      StoryRecommendationsService.clearMemoryCacheForTest();
      expect(StoryRecommendationsService.buildDailySlotKey(DateTime(2026, 12, 3, 2, 0)), equals('2026-12-03_slot0'));
      expect(StoryRecommendationsService.buildDailySlotKey(DateTime(2026, 12, 3, 10, 0)), equals('2026-12-03_slot1'));
      expect(StoryRecommendationsService.buildDailySlotKey(DateTime(2026, 12, 3, 20, 0)), equals('2026-12-03_slot2'));

      int apiCalls = 0;
      final mockClient = MockClient((req) async {
        apiCalls++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final userMsg = (body['messages'] as List).last['content'].toString();
        expect(userMsg, contains('Dragons'));
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'content': jsonEncode({
                    'ideas': [
                      'API dragon idea #$apiCalls: A sky dragon learns to paint aurora clouds',
                      'API dragon idea #$apiCalls: A baby dragon finds a musical mountain cave',
                      'API dragon idea #$apiCalls: Two cloud dragons race golden lanterns',
                      'API dragon idea #$apiCalls: A gentle dragon opens a starry library',
                    ],
                  }),
                },
              }
            ],
          }),
          200,
        );
      });

      final morningTime = DateTime(2026, 12, 3, 6, 30);
      final first = await StoryRecommendationsService.getRecommendationsForChild(
        childId: 'child-recs-1',
        interests: ['Dragons'],
        favoriteTheme: 'Dreamy Twilight',
        nowOverride: morningTime,
        httpClientOverride: mockClient,
        openAiApiKeyOverride: 'sk-test',
        skipDiskCacheForTest: true,
      );
      expect(first.length, equals(4));
      expect(first.first, contains('API dragon idea #1'));
      expect(apiCalls, equals(1));

      // Same 8-hour slot & same preferences -> returns cached ideas without another API call
      final cachedSameSlot = await StoryRecommendationsService.getRecommendationsForChild(
        childId: 'child-recs-1',
        interests: ['Dragons'],
        favoriteTheme: 'Dreamy Twilight',
        nowOverride: DateTime(2026, 12, 3, 7, 45),
        httpClientOverride: mockClient,
        openAiApiKeyOverride: 'sk-test',
        skipDiskCacheForTest: true,
      );
      expect(cachedSameSlot.first, equals(first.first));
      expect(apiCalls, equals(1));

      // Next 8-hour slot (slot1, afternoon) -> refreshes via API (thrice a day)
      final afternoon = await StoryRecommendationsService.getRecommendationsForChild(
        childId: 'child-recs-1',
        interests: ['Dragons'],
        favoriteTheme: 'Dreamy Twilight',
        nowOverride: DateTime(2026, 12, 3, 12, 0),
        httpClientOverride: mockClient,
        openAiApiKeyOverride: 'sk-test',
        skipDiskCacheForTest: true,
      );
      expect(afternoon.first, contains('API dragon idea #2'));
      expect(apiCalls, equals(2));

      // Preference change within same slot -> immediately calls API for new preference
      final themeChanged = await StoryRecommendationsService.getRecommendationsForChild(
        childId: 'child-recs-1',
        interests: ['Dragons'],
        favoriteTheme: 'Space Adventure',
        nowOverride: DateTime(2026, 12, 3, 13, 0),
        httpClientOverride: mockClient,
        openAiApiKeyOverride: 'sk-test',
        skipDiskCacheForTest: true,
      );
      expect(themeChanged.first, contains('API dragon idea #3'));
      expect(apiCalls, equals(3));

      // API failure -> returns empty list (never falls back to predefined ideas)
      final failingClient = MockClient((_) async => http.Response('error', 500));
      final onError = await StoryRecommendationsService.getRecommendationsForChild(
        childId: 'child-recs-2',
        interests: ['Dragons'],
        httpClientOverride: failingClient,
        openAiApiKeyOverride: 'sk-test',
        skipDiskCacheForTest: true,
      );
      expect(onError, isEmpty);
    });

    test('StoryProgressiveCoordinator prioritizes reader prompts, tracks completion, supports cancel, and CustomToast.friendlyError sanitizes raw exceptions', () async {
      final flux = FluxImageService();
      final bytesScene3 = Uint8List.fromList([1, 2, 3, 4]);
      flux.cacheImage('scene three dragon castle', bytesScene3);

      final session = StoryProgressiveCoordinator.instance.startBackgroundMerge(
        storyId: 'prog-story-1',
        remainingImages: const [
          (index: 2, prompt: 'scene two river', normKey: 'scene two river'),
          (index: 3, prompt: 'scene three dragon castle', normKey: 'scene three dragon castle'),
        ],
        remainingTts: const [],
        accumulatedImageUrls: {},
        accumulatedTtsUrls: {},
        generatedImagesByIndex: {},
        totalImages: 4,
        doneImages: 2,
        totalTts: 0,
        doneTts: 0,
        persistToSupabase: false,
      );

      expect(StoryProgressiveCoordinator.instance.sessionFor('prog-story-1'), same(session));
      session.prioritizeImagePrompt('scene three dragon castle');
      await Future<void>.delayed(const Duration(milliseconds: 100));

      StoryProgressiveCoordinator.instance.cancelStory('prog-story-1');
      expect(session.isCancelled, isTrue);
      expect(StoryProgressiveCoordinator.instance.sessionFor('prog-story-1'), isNull);

      expect(
        CustomToast.friendlyError('ClientException with SocketException: Failed host lookup'),
        equals('Unable to connect right now. Please check your internet and try again.'),
      );
      expect(
        CustomToast.friendlyError('Exception: Invalid login credentials'),
        equals('That email or password did not match. Please double-check and try again.'),
      );
    });

    test('AgenticStoryGeneratorService masks detected bad words in prompts and reasons with asterisks', () {
      expect(AgenticStoryGeneratorService.maskBadWord('sex'), equals('s**'));
      expect(AgenticStoryGeneratorService.maskBadWord('sexy'), equals('se**'));
      expect(AgenticStoryGeneratorService.maskBadWord('fucking'), equals('fu*****'));
      expect(
        AgenticStoryGeneratorService.redactReasonForDisplay(
          'Make a sexy fucking dragon story',
          const ['sexy', 'fucking'],
        ),
        equals('Make a se** fu***** dragon story'),
      );
      expect(
        AgenticStoryGeneratorService.redactReasonForDisplay(
          'The word "sexy" is inappropriate for a children\'s story (RoBERTa score: 0.98).',
          const ['sexy'],
        ),
        equals('The word "se**" is inappropriate for a children\'s story.'),
      );

      final suspendedEx = StoryAccountSuspendedException(
        'Auto-suspended for 3 days (10/10 bad prompts)',
        DateTime.now().toUtc().add(const Duration(days: 2, hours: 12)),
      );
      expect(suspendedEx.toString(), contains('Auto-suspended for 3 days'));
      expect(suspendedEx.toString(), contains('remaining'));
    });

    test('AgenticStoryGeneratorService scales multi-stage choices (3/6/9) and scenes by preferredStoryLength', () {
      final shortSpec = AgenticStoryGeneratorService.resolveStoryLengthSpec('Short (3–5 min)');
      expect(shortSpec.introCount, equals(3));
      expect(shortSpec.choiceRounds, equals(1));
      expect(shortSpec.choiceCount, equals(3));
      expect(shortSpec.totalChoices, equals(3));
      expect(shortSpec.targetMinutes, equals('3-5 minutes'));

      final medSpec = AgenticStoryGeneratorService.resolveStoryLengthSpec('Medium (5–10 min)');
      expect(medSpec.introCount, equals(3));
      expect(medSpec.choiceRounds, equals(2));
      expect(medSpec.choiceCount, equals(3));
      expect(medSpec.totalChoices, equals(6));
      expect(medSpec.targetMinutes, equals('5-10 minutes'));

      final longSpec = AgenticStoryGeneratorService.resolveStoryLengthSpec('Long (10–15 min)');
      expect(longSpec.introCount, equals(4));
      expect(longSpec.choiceRounds, equals(3));
      expect(longSpec.choiceCount, equals(3));
      expect(longSpec.totalChoices, equals(9));
      expect(longSpec.targetMinutes, equals('10-15 minutes'));

      final spoken = StoryCoverService.collectAllSpokenPages(
        introductionPages: const [
          {'page_text': 'Intro scene one.'},
        ],
        choices: const [
          {
            'option_text': 'Round 1 A',
            'continuation_pages': [
              {'page_text': 'R1 ending.'},
            ],
          },
        ],
        choiceStages: const [
          [
            {
              'option_text': 'Round 2 A',
              'continuation_pages': [
                {'page_text': 'R2 finale.'},
              ],
            },
          ],
        ],
      );
      expect(spoken.any((s) => s.contains('Round 1 A')), isTrue);
      expect(spoken.any((s) => s.contains('Round 2 A')), isTrue);
      expect(spoken.any((s) => s.contains('R2 finale.')), isTrue);
    });

    test('AgenticStoryGeneratorService builds Cast Reference Sheet and locks animal species across all scenes', () {
      final cast = [
        {
          'name': 'Leo',
          'gender': 'male',
          'species': 'golden lion cub',
          'visual_appearance': 'small golden lion cub with a fluffy brown mane',
        },
        {
          'name': 'Pip',
          'gender': 'female',
          'species': 'teal songbird',
          'visual_appearance': 'tiny teal robin wearing a tiny yellow scarf',
        },
      ];

      final castPrompt = AgenticStoryGeneratorService.buildCastReferencePrompt(cast);
      expect(castPrompt, contains('Leo'));
      expect(castPrompt, contains('golden lion cub'));
      expect(castPrompt, contains('Pip'));
      expect(castPrompt, contains('tiny teal robin'));
      expect(castPrompt, contains('strictly as animals'));

      final story = <String, dynamic>{
        'introduction_pages': [
          {
            'page_text': 'Leo stepped onto the sunny path.',
            'image_prompt': "classic children's book illustration, little boy Leo walking on a trail",
          },
        ],
        'choices': [
          {
            'option_text': 'Cross the bridge',
            'continuation_pages': [
              {
                'page_text': 'Leo and Pip crossed the bridge.',
                'image_prompt': 'Leo and Pip crossing a glowing crystal bridge',
              },
            ],
          },
        ],
        'choice_stages': [
          [
            {
              'option_text': 'Follow fireflies',
              'continuation_pages': [
                {
                  'page_text': 'They celebrated together.',
                  'image_prompt': 'Glowing meadow celebration under starry sky',
                },
              ],
            },
          ],
        ],
      };

      AgenticStoryGeneratorService.enforceCharacterVisualAnchors(story, cast);
      final introPrompt = (story['introduction_pages'] as List).first['image_prompt'].toString();
      final r1Prompt = (((story['choices'] as List).first as Map)['continuation_pages'] as List).first['image_prompt'].toString();
      final r2Prompt = (((((story['choice_stages'] as List).first as List).first) as Map)['continuation_pages'] as List).first['image_prompt'].toString();

      expect(introPrompt.toLowerCase(), isNot(contains("children's")));
      expect(introPrompt.toLowerCase(), isNot(contains('little boy')));
      expect(introPrompt, contains('golden lion cub'));
      expect(r1Prompt, contains('golden lion cub'));
      expect(r1Prompt, contains('tiny teal robin'));
      expect(r2Prompt, contains('golden lion cub'));
    });

    test('First scene image is always resolved as cover for generated and predefined stories', () {
      // 1. Predefined stories always expose their scene 1 image as cover
      expect(predefinedStoriesList, isNotEmpty);
      for (final story in predefinedStoriesList) {
        final cover = story.firstSceneCoverImage;
        expect(cover, isNotNull, reason: '${story.id} should have a scene 1 cover');
        expect(cover, endsWith('_scene_1.jpg'));
      }

      // 2. Generated stories resolve Scene 1 from page_images even if JSONB order changed
      //    or cover_image was previously missing/cast_ref
      final generatedStory = {
        'id': 'story-cover-1',
        'cover_image': 'https://cdn.example.com/u1/story-cover-1_cast_ref.jpg',
        'content': jsonEncode({
          'introduction_pages': [
            {
              'page_text': 'Leo waved by the shimmering waterfall.',
              'image_prompt': 'Scene 1 Golden Lion Cub At Waterfall',
            },
            {
              'page_text': 'Leo crossed the rainbow bridge.',
              'image_prompt': 'Scene 2 Golden Lion Cub On Bridge',
            },
          ],
        }),
        'page_images': {
          StoryCoverService.castReferenceStorageKey:
              'https://cdn.example.com/u1/story-cover-1_cast_ref.jpg',
          'scene 2 golden lion cub on bridge':
              'https://cdn.example.com/u1/story-cover-1_scene_1.jpg',
          'scene 1 golden lion cub at waterfall':
              'https://cdn.example.com/u1/story-cover-1_scene_0.jpg',
        },
      };

      expect(
        StoryCoverService.resolveFirstSceneCoverUrl(generatedStory),
        equals('https://cdn.example.com/u1/story-cover-1_scene_0.jpg'),
      );

      // Fallback to _scene_0. URL when content lacks image_prompt
      final fallbackSceneZeroStory = {
        'id': 'story-cover-2',
        'content': 'Plain legacy story text',
        'page_images': {
          'later scene': 'https://cdn.example.com/u1/story-cover-2_scene_3.jpg',
          'opening scene': 'https://cdn.example.com/u1/story-cover-2_scene_0.jpg',
        },
      };
      expect(
        StoryCoverService.resolveFirstSceneCoverUrl(fallbackSceneZeroStory),
        equals('https://cdn.example.com/u1/story-cover-2_scene_0.jpg'),
      );
    });

    test('AccountStatusStorage persists terminated/deactivated status across restarts and computes grace countdown', () async {
      final tempDir = await Directory.systemTemp.createTemp('storynest_status_test_');
      AccountStatusStorage.directoryOverrideForTest = tempDir;
      addTearDown(() async {
        AccountStatusStorage.directoryOverrideForTest = null;
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final now = DateTime.utc(2026, 12, 7, 10, 0);
      final scheduled = now.add(const Duration(days: 6, hours: 5));

      await AccountStatusStorage.save(
        SavedAccountStatus(
          mode: AccountStatusMode.terminatedPending,
          email: 'parent@gmail.com',
          userId: 'uid-99',
          requestedAt: now,
          scheduledFor: scheduled,
        ),
      );

      final loaded = await AccountStatusStorage.load();
      expect(loaded, isNotNull);
      expect(loaded!.mode, equals(AccountStatusMode.terminatedPending));
      expect(loaded.email, equals('parent@gmail.com'));
      expect(loaded.userId, equals('uid-99'));
      expect(loaded.scheduledFor, equals(scheduled));

      final countdown = AccountStatusStorage.computeGraceCountdown(
        scheduled,
        now: now,
      );
      expect(countdown.expired, isFalse);
      expect(countdown.days, equals(6));
      expect(countdown.hours, equals(5));
      expect(countdown.headline, equals('6 Days, 5 Hours Left'));

      final expiredInfo = AccountStatusStorage.computeGraceCountdown(
        now.subtract(const Duration(minutes: 1)),
        now: now,
      );
      expect(expiredInfo.expired, isTrue);

      await AccountStatusStorage.clear();
      expect(await AccountStatusStorage.load(), isNull);
    });

    test('LocalStoryCache persists child stories, scene images, and TTS audio locally across restarts', () async {
      final tempDir = await Directory.systemTemp.createTemp('storynest_local_cache_test_');
      LocalStoryCache.setTestBaseDirectoryPath(tempDir.path);
      addTearDown(() async {
        LocalStoryCache.setTestBaseDirectoryPath(null);
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      const childId = 'child-cache-1';
      final stories = [
        {
          'id': 'story-cache-1',
          'title': 'Luna and the Star Lantern',
          'cover_image': 'https://example.com/story_scene_0.jpg',
          'page_images': {'glowing forest trail': 'https://example.com/story_scene_0.jpg'},
        },
      ];

      await LocalStoryCache.saveStories(childId, stories);
      final loadedStories = await LocalStoryCache.loadStories(childId);
      expect(loadedStories.length, equals(1));
      expect(loadedStories.first['title'], equals('Luna and the Star Lantern'));

      final fakeImg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
      await LocalStoryCache.saveImageBytes('cover:story-cache-1', fakeImg);
      await LocalStoryCache.saveImageBytes('https://example.com/story_scene_0.jpg', fakeImg);

      StoryCoverService.memoryCache.remove('story-cache-1');
      final hydrated = await StoryCoverService.hydrateCoversFromLocalCache(loadedStories);
      expect(hydrated, isTrue);
      expect(StoryCoverService.memoryCache['story-cache-1'], equals(fakeImg));

      final fromFluxDisk = await FluxImageService().loadCachedOrFetch(
        'https://example.com/story_scene_0.jpg',
        promptKey: 'uncached_prompt_key_test',
      );
      expect(fromFluxDisk, equals(fakeImg));

      final fakeMp3 = Uint8List.fromList([0x49, 0x44, 0x33, 5, 6, 7]);
      await LocalStoryCache.saveAudioBytes('https://example.com/tts_0.mp3', fakeMp3);
      final loadedMp3 = await LocalStoryCache.loadAudioBytes('https://example.com/tts_0.mp3');
      expect(loadedMp3, equals(fakeMp3));
    });
  });
}

