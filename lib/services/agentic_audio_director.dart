// ignore_for_file: avoid_print
import 'package:flutter/foundation.dart';
import 'azure_tts_service.dart';

/// 🎭 Agentic Audio Director Service (Theatrical Edition)
/// Autonomous Multi-Agent Voice Pipeline for StoryNest Narration
///
/// Pipeline Architecture:
/// ┌─────────────────────────────────────────────────────────────┐
/// │  Agent 1: ScriptSegmentationAgent                          │
/// │  → Isolates Narrator text vs. Character dialogue            │
/// │  → Extracts emotional attribution cues (e.g. "he sobbed")   │
/// │  → Assigns certified expressive voices per character gender │
/// ├─────────────────────────────────────────────────────────────┤
/// │  Agent 2: MultiFactorEmotionDirectorAgent                   │
/// │  → 3-tier analysis: Scene Atmosphere + Delivery Cue + Quote │
/// │  → Applies vivid express-as styles (styledegree up to 2.0)  │
/// │  → Modulates pitch, speech rate & volume per emotion       │
/// │  → Directs narrator atmospheric pacing to match scene mood │
/// ├─────────────────────────────────────────────────────────────┤
/// │  Agent 3: TheatricalPacingAgent                             │
/// │  → Context-sensitive breath pauses (somber, snappy, eerie)  │
/// │  → Natural speaker transitions & suspenseful ellipses       │
/// ├─────────────────────────────────────────────────────────────┤
/// │  Agent 4: SsmlAssemblyAgent                                │
/// │  → Compiles W3C/Microsoft compliant multi-voice SSML        │
/// │  → Enforces volume dynamics (shout 100%, whisper 75%)       │
/// └─────────────────────────────────────────────────────────────┘
class AgenticAudioDirectorService {

  /// Executes the full agentic audio direction pipeline for a story page.
  /// Each agent processes sequentially, passing enriched data to the next.
  static String directAndBuildSsml({
    required String pageText,
    required String storyTitle,
  }) {
    print('\n🎬 [Agentic Voice Director] ═══════════════════════════════════════');
    print('🎬 [Agentic Voice Director] Starting Multi-Agent Voice Narration for: "$storyTitle"');

    // ── AGENT 1: Character Voice Casting & Script Segmentation ───────
    print('📜 [Agent 1: Voice Casting & Script Segmentation] Analyzing script, dialogue speakers & gender...');
    final segments = _agent1CharacterVoiceCastingAndSegmentation(pageText, storyTitle);
    print('📜 [Agent 1] Extracted ${segments.length} theatrical segments with exclusive character voices.');

    // ── AGENT 2: Multi-Factor Emotion Direction ───────────────────────
    print('🎭 [Agent 2: EmotionDirector] Analyzing scene mood & character acting...');
    final emotionSegments = _agent2EmotionAnalysis(segments);
    print('🎭 [Agent 2: EmotionDirector] Emotional acoustic directing complete');

    // ── AGENT 3: Theatrical Audiobook Pacing ──────────────────────────
    print('⏱️ [Agent 3: TheatricalPacing] Sculpting dramatic pauses & breaths...');
    final pacedSegments = _agent3AudiobookPacing(emotionSegments);
    print('⏱️ [Agent 3: TheatricalPacing] Theatrical timing applied');

    // ── AGENT 4: SSML Audio Engineering ───────────────────────────────
    print('🔧 [Agent 4: SsmlAssembly] Assembling multi-voice SSML document...');
    final ssml = _agent4SsmlAssembly(pacedSegments);
    print('✅ [Agentic Voice Director] Pipeline Complete: Theatrical Audio Ready');
    print('🎬 [Agentic Voice Director] ═══════════════════════════════════════\n');

    return ssml;
  }

  // ══════════════════════════════════════════════════════════════════════
  // AGENT 1: AUTONOMOUS CHARACTER VOICE CASTING & SCRIPT SEGMENTATION
  // 1. Isolates narrator prose and character dialogue blocks.
  // 2. Identifies every speaker and verifies their gender (male vs female).
  // 3. Strictly assigns EACH character their OWN distinct neural voice:
  //    - Male character   → Assigned exclusive MALE neural voice
  //    - Female character → Assigned exclusive FEMALE neural voice
  //    - Enforces 100% voice exclusivity (no characters share the same voice).
  // ══════════════════════════════════════════════════════════════════════
  static List<Map<String, String>> _agent1CharacterVoiceCastingAndSegmentation(String text, String storyTitle) {
    final narratorVoice = AzureTtsService.getNarratorVoice(storyTitle);
    final RegExp quoteRegex = RegExp(
      r'("[^"]+"|[\u201C][^\u201D]+[\u201D]|[\u2018][^\u2019]+[\u2019]|(?<=^|[\s(])\x27(.+?)\x27(?=\s|$|[.,!?;:)]))',
    );
    final matches = quoteRegex.allMatches(text);

    final List<Map<String, String>> segments = [];
    final Map<String, String> characterCastTable = {};

    if (matches.isEmpty) {
      // Pure narration — no dialogue detected
      segments.add({
        'type': 'narration',
        'speaker': 'Narrator',
        'voice': narratorVoice,
        'gender': 'narrator',
        'text': text,
        'attribution': '',
      });
      print('   -> [Agent 1] Pure narration passage (Narrator Voice: $narratorVoice)');
    } else {
      int lastEnd = 0;
      for (final match in matches) {
        // Narration preceding the quote
        final beforeText = text.substring(lastEnd, match.start).trim();
        if (beforeText.isNotEmpty) {
          segments.add({
            'type': 'narration',
            'speaker': 'Narrator',
            'voice': narratorVoice,
            'gender': 'narrator',
            'text': beforeText,
            'attribution': '',
          });
        }

        // The dialogue itself
        final rawQuote = match.group(0)!.trim();
        final cleanQuoteText = rawQuote.replaceAll(RegExp(r'^["\u201C\u2018\x27]|["\u201D\u2019\x27]$'), '').trim();

        // Extract ONLY this quote's immediate pre/post attribution clause (never bleed into adjacent quotes/sentences)
        final String afterRaw = text.substring(match.end);
        final postEndMatch = RegExp(r'[.!?]|["\u201C\u2018]|\s\x27').firstMatch(afterRaw);
        final String postClause = postEndMatch != null
            ? afterRaw.substring(0, postEndMatch.end).trim()
            : afterRaw.substring(0, afterRaw.length.clamp(0, 65)).trim();

        final String beforeRaw = text.substring(0, match.start);
        final preParts = beforeRaw.split(RegExp(r'[.!?]["\u201D\u2019\x27]?|\s+["\u201D\u2019\x27]\s+'));
        final String preClause = preParts.isNotEmpty ? preParts.last.trim() : beforeRaw.trim();
        final String attributionWindow = postClause.isNotEmpty ? postClause : preClause;

        // Detect speaker name using exact quote offsets
        final speakerName = AzureTtsService.detectSpeakerName(
          text,
          rawQuote,
          storyTitle: storyTitle,
          quoteStart: match.start,
          quoteEnd: match.end,
        );
        // Determine gender (male vs female)
        final gender = AzureTtsService.getCharacterGender(storyTitle, speakerName, contextText: text);
        // Assign / retrieve exclusive gender-matched voice
        final charVoice = AzureTtsService.getCharacterVoice(storyTitle, speakerName, contextText: text);

        characterCastTable[speakerName] = '$charVoice (${gender == 'female' ? 'Female Neural' : 'Male Neural'})';

        segments.add({
          'type': 'dialogue',
          'speaker': speakerName,
          'voice': charVoice,
          'gender': gender,
          'text': cleanQuoteText,
          'attribution': attributionWindow,
        });

        lastEnd = match.end;
      }

      // Narration following the last quote
      final afterText = text.substring(lastEnd).trim();
      if (afterText.isNotEmpty) {
        segments.add({
          'type': 'narration',
          'speaker': 'Narrator',
          'voice': narratorVoice,
          'gender': 'narrator',
          'text': afterText,
          'attribution': '',
        });
      }

      // Display Scene Character Voice Casting Table
      print('   ┌────────────────────────────────────────────────────────────────────────┐');
      print('   │ 🎭 [Agent 1: Voice Casting Agent] Active Scene Voice Cast Assignments:   │');
      final narratorLine = '   │ 🎙️ Narrator                 | Voice: $narratorVoice'.padRight(75);
      print('$narratorLine│');
      characterCastTable.forEach((name, voiceInfo) {
        final icon = voiceInfo.contains('Female') ? '👧' : '👦';
        final nameCol = '   │ $icon $name'.padRight(32);
        final voiceCol = '| Voice: $voiceInfo'.padRight(43);
        print('$nameCol$voiceCol│');
      });
      print('   └────────────────────────────────────────────────────────────────────────┘');
    }

    return segments;
  }

  // ══════════════════════════════════════════════════════════════════════
  // AGENT 2: MULTI-FACTOR EMOTIONAL VOICE DIRECTOR
  // Evaluates scene atmosphere, character delivery cue, and text sentiment.
  // Directs character voices with vivid express-as styles (degree up to 2.0)
  // and acoustically tunes pitch, rate, and volume.
  // Also gives the Narrator subtle atmospheric coloring to set the mood.
  // ══════════════════════════════════════════════════════════════════════
  static List<Map<String, String>> _agent2EmotionAnalysis(List<Map<String, String>> rawSegments) {
    final List<Map<String, String>> enriched = [];

    // Analyze whole page atmosphere for narrator context
    final String pageSummary = rawSegments.map((s) => s['text']!).join(' ').toLowerCase();
    final String overallAtmosphere = _detectAtmosphere(pageSummary);

    for (int i = 0; i < rawSegments.length; i++) {
      final seg = rawSegments[i];
      final rawText = seg['text']!;
      final isNarration = seg['type'] == 'narration';

      if (isNarration) {
        // ── NARRATOR: Professional storytelling with atmospheric mood ─
        // The narrator maintains their consistent warm voice, but adapts
        // tempo and subtle pitch to fit the scene's emotional gravity.
        final narratorTuning = _tuneNarratorForAtmosphere(overallAtmosphere);
        enriched.add({
          ...seg,
          'style': 'narration-professional',
          'rate': narratorTuning['rate']!,
          'pitch': narratorTuning['pitch']!,
          'styledegree': '1.5',
          'volume': narratorTuning['volume']!,
        });
        debugPrint('   → [Narrator] Consistent storytelling style (${narratorTuning['mood']})');
      } else {
        // ── CHARACTER DIALOGUE: Full theatrical emotional acting ───────
        final attributionCue = seg['attribution'] ?? '';
        final emotion = _detectTheatricalEmotion(
          dialogueText: rawText,
          attributionCue: attributionCue,
          sceneAtmosphere: overallAtmosphere,
        );

        enriched.add({
          ...seg,
          'style': emotion['style']!,
          'rate': emotion['rate']!,
          'pitch': emotion['pitch']!,
          'styledegree': emotion['styledegree']!,
          'volume': emotion['volume']!,
        });
        debugPrint('   → [${seg['speaker']}] Acting Emotion: ${emotion['style']!.toUpperCase()} (degree: ${emotion['styledegree']}, rate: ${emotion['rate']}, pitch: ${emotion['pitch']})');
      }
    }

    return enriched;
  }

  /// Detects the prevailing emotional atmosphere of the entire page
  static String _detectAtmosphere(String text) {
    if (RegExp(r'sob|tear|cried|crying|sad|lost|alone|heartbroken|grief|farewell|sorrow|gloomy').hasMatch(text)) {
      return 'somber';
    }
    if (RegExp(r'monster|dark|spooky|creepy|shadow|terror|terrified|scared|fear|trembl|shiver|nightmare').hasMatch(text)) {
      return 'suspenseful';
    }
    if (RegExp(r'shout|scream|hurry|run!|danger|fire|escape|dive|blast|alarm|rush').hasMatch(text)) {
      return 'intense';
    }
    if (RegExp(r'laugh|smile|happy|cheer|wonder|sparkl|magic|delight|joy|celebrat|sunshine').hasMatch(text)) {
      return 'joyful';
    }
    return 'neutral';
  }

  /// Tunes narrator prosody to complement the scene atmosphere
  static Map<String, String> _tuneNarratorForAtmosphere(String atmosphere) {
    switch (atmosphere) {
      case 'somber':
        return {'rate': '-4%', 'pitch': '-2%', 'volume': '88%', 'mood': 'somber gravity'};
      case 'suspenseful':
        return {'rate': '-6%', 'pitch': '-1%', 'volume': '88%', 'mood': 'suspenseful buildup'};
      case 'intense':
        return {'rate': '+5%', 'pitch': '+2%', 'volume': '94%', 'mood': 'urgent momentum'};
      case 'joyful':
        return {'rate': '+3%', 'pitch': '+2%', 'volume': '92%', 'mood': 'warm celebration'};
      default:
        return {'rate': '+0%', 'pitch': '+1%', 'volume': '90%', 'mood': 'warm classic bedtime'};
    }
  }

  /// 3-Tier Emotion Detection Engine for Character Acting
  /// Tier 1: Spoken Delivery Action Cues (highest precedence)
  /// Tier 2: Sentiment Words inside the dialogue itself
  /// Tier 3: Scene Atmosphere & Punctuation
  static Map<String, String> _detectTheatricalEmotion({
    required String dialogueText,
    required String attributionCue,
    required String sceneAtmosphere,
  }) {
    final combined = '$attributionCue $dialogueText'.toLowerCase();
    final dText = dialogueText.toLowerCase();

    // 1. SADNESS / WEEPING / GRIEF
    // Triggered by crying verbs, tears, heartbreak, or loss
    if (RegExp(r'cried|crying|tears|sobbed|sobbing|sniffled|wept|weeping|grief|sad|sadly|sorrow|lonely|alone|lost my|heartbroken|never find|miss my|farewell|goodbye forever|hurts|hopeless|slumped down').hasMatch(combined)) {
      return {
        'style': 'sad',
        'styledegree': '2.0',   // Maximum tearful sorrow
        'rate': '-10%',         // Heavy, choked delivery
        'pitch': '-6%',         // Lowered pitch carries sorrow
        'volume': '82%',
      };
    }

    // 2. TERROR / PARALYZING FEAR
    // Triggered by monsters, trembling, screaming in fear, horror
    if (RegExp(r'terrified|terror|horror|scared|frightened|afraid|creepy monster|dark shadow|shivered|trembled|trembling with fear|gasped in fear|panic|shaking|trapped|what if it eats|crept across').hasMatch(combined)) {
      return {
        'style': 'terrified',
        'styledegree': '2.0',   // Vivid trembling terror
        'rate': '+7%',          // Breathless, rapid fear
        'pitch': '+9%',         // High-tension vocal cords
        'volume': '92%',
      };
    }

    // 3. WHISPERING / SNEAKING / SECRETS
    // Triggered by quiet cues, secrets, sneaking, hush
    if (RegExp(r'whisper|whispered|whispering|secret|quietly|quiet|hush|tiptoe|tiptoed|sneaked|crept|softly|shh|shhh|silent|murmur|murmured|breathed|sleeping giant|don.t make a sound').hasMatch(combined)) {
      return {
        'style': 'whispering',
        'styledegree': '2.0',   // Intimate vocalized whisper
        'rate': '-8%',          // Slow, secretive cadence
        'pitch': '-3%',
        'volume': '75%',        // Gentle whisper volume
      };
    }

    // 4. SHOUTING / URGENT ACTION / RESCUE
    // Triggered by yelling, calling out, danger, alarms, urgent commands
    if (RegExp(r'shouted|shouting|yelled|yelling|screamed|roared|bellowed|called out|cried out|run!|hurry!|look out!|watch out!|danger!|help!|grab my|hold on!|stop!|jump!|before it snaps').hasMatch(combined)) {
      return {
        'style': 'shouting',
        'styledegree': '2.0',   // Full acoustic projection
        'rate': '+12%',         // Urgent, high tempo
        'pitch': '+10%',        // High projecting register
        'volume': '100%',       // Maximum dynamic volume
      };
    }

    // 5. ANGRY / DEFIANT / BRAVE CONFRONTATION
    // Triggered by rage, growling, clenched fists, defiance
    if (RegExp(r'angry|angrily|furious|rage|stomped|glared|growled|grumbled|snarled|slammed|how dare you|leave him alone|not fair|fight back').hasMatch(combined)) {
      return {
        'style': 'angry',
        'styledegree': '1.8',
        'rate': '+7%',
        'pitch': '+4%',
        'volume': '98%',
      };
    }

    // 6. CHEERFUL / JUBILANT / LAUGHTER
    // Triggered by laughing, giggling, celebrating, pure joy
    if (RegExp(r'laughed|laughing|laughter|giggled|giggling|chuckle|chuckled|smiled|grinned|happy|happily|delighted|joy|yay|hooray|hurray|cheered|we did it|found the|best friend|celebrate|pure joy').hasMatch(combined)) {
      return {
        'style': 'cheerful',
        'styledegree': '1.9',   // Upbeat bubbling laughter
        'rate': '+6%',          // Bouncy, bright tempo
        'pitch': '+6%',         // Melodic smiling pitch
        'volume': '94%',
      };
    }

    // 7. EXCITED / WONDER / DISCOVERY
    // Triggered by magic, amazing discoveries, adventurous awe
    if (RegExp(r'excited|excitedly|amazing|incredible|wow|wonder|magic|magical|sparkling|treasure|adventure|flying|flew|soared|discovered|look at that|breathtaking').hasMatch(combined)) {
      return {
        'style': 'excited',
        'styledegree': '2.0',   // High-energy wonder
        'rate': '+8%',
        'pitch': '+8%',
        'volume': '96%',
      };
    }

    // 8. HOPEFUL / TENDER / INSPIRING
    // Triggered by dreams, promises, future hopes, sunrise
    if (RegExp(r'hope|hoped|hopeful|dream|wish|believe|promise|promised|someday|one day|tomorrow|sunrise|rainbow|together forever|gentle|peace').hasMatch(combined)) {
      return {
        'style': 'hopeful',
        'styledegree': '1.8',   // Uplifting, tender delivery
        'rate': '-2%',
        'pitch': '+3%',
        'volume': '88%',
      };
    }

    // Fallback based on punctuation intensity
    if (dText.contains('!') || dText.contains('¡')) {
      return {
        'style': 'excited',
        'styledegree': '1.7',
        'rate': '+6%',
        'pitch': '+5%',
        'volume': '94%',
      };
    }

    // Default friendly conversational tone
    return {
      'style': 'cheerful',
      'styledegree': '1.4',
      'rate': '+2%',
      'pitch': '+2%',
      'volume': '90%',
    };
  }

  // ══════════════════════════════════════════════════════════════════════
  // AGENT 3: THEATRICAL AUDIOBOOK PACING
  // Inserts emotion-sensitive breath pauses between sentences and punctuation.
  // Somber moments linger with heavy pauses; exciting moments stay snappy.
  // ══════════════════════════════════════════════════════════════════════
  static List<Map<String, String>> _agent3AudiobookPacing(List<Map<String, String>> segments) {
    final List<Map<String, String>> paced = [];

    for (final seg in segments) {
      final rawText = seg['text']!;
      final style = seg['style'] ?? 'narration-professional';

      // Clean text for safe XML insertion (escaped ONCE here; _agent4SsmlAssembly preserves it)
      final cleanText = rawText
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;')
          .replaceAll('"', '&quot;')
          .replaceAll("'", '&apos;');

      // Sculpt pauses according to emotional context
      String textWithPauses;
      if (style == 'sad') {
        // Lingering, choked pauses for sorrow
        textWithPauses = cleanText
            .replaceAll(RegExp(r'\.\s+'), '.<break time="400ms"/> ')
            .replaceAll(RegExp(r'!\s+'), '!<break time="300ms"/> ')
            .replaceAll(RegExp(r'\?\s+'), '?<break time="350ms"/> ')
            .replaceAll(RegExp(r',\s+'), ',<break time="180ms"/> ')
            .replaceAll(RegExp(r'…|\.{3}'), '…<break time="500ms"/>');
      } else if (style == 'shouting' || style == 'excited') {
        // Fast, breathless, snappy pauses for urgent excitement
        textWithPauses = cleanText
            .replaceAll(RegExp(r'\.\s+'), '.<break time="220ms"/> ')
            .replaceAll(RegExp(r'!\s+'), '!<break time="180ms"/> ')
            .replaceAll(RegExp(r'\?\s+'), '?<break time="220ms"/> ')
            .replaceAll(RegExp(r',\s+'), ',<break time="100ms"/> ')
            .replaceAll(RegExp(r'…|\.{3}'), '…<break time="300ms"/>');
      } else if (style == 'whispering') {
        // Hushed, careful pauses for stealth and quiet secrets
        textWithPauses = cleanText
            .replaceAll(RegExp(r'\.\s+'), '.<break time="320ms"/> ')
            .replaceAll(RegExp(r'!\s+'), '!<break time="250ms"/> ')
            .replaceAll(RegExp(r'\?\s+'), '?<break time="300ms"/> ')
            .replaceAll(RegExp(r',\s+'), ',<break time="150ms"/> ')
            .replaceAll(RegExp(r'…|\.{3}'), '…<break time="450ms"/>');
      } else {
        // Classic audiobook golden-ratio pacing
        textWithPauses = cleanText
            .replaceAll(RegExp(r'\.\s+'), '.<break time="300ms"/> ')
            .replaceAll(RegExp(r'!\s+'), '!<break time="240ms"/> ')
            .replaceAll(RegExp(r'\?\s+'), '?<break time="280ms"/> ')
            .replaceAll(RegExp(r',\s+'), ',<break time="130ms"/> ')
            .replaceAll(RegExp(r'…|\.{3}'), '…<break time="450ms"/>');
      }

      paced.add({
        ...seg,
        'text': textWithPauses,
      });
    }

    return paced;
  }

  // ══════════════════════════════════════════════════════════════════════
  // AGENT 4: SSML AUDIO ENGINEERING & ASSEMBLY
  // Builds multi-voice SSML document with:
  //   - Certified mstts:express-as emotion styling
  //   - Dynamic styledegree (up to 2.0 for vivid emotions)
  //   - Acoustic prosody modeling: rate, pitch, volume
  //   - Natural speaker transition pauses
  // ══════════════════════════════════════════════════════════════════════
  static String _agent4SsmlAssembly(List<Map<String, String>> segments) {
    final StringBuffer ssml = StringBuffer();
    ssml.writeln("<speak version='1.0' xml:lang='en-US' xmlns='http://www.w3.org/2001/10/synthesis' xmlns:mstts='https://www.w3.org/2001/mstts'>");

    for (int i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final voice = seg['voice']!;
      final rawText = seg['text']!;
      final style = seg['style']!;
      final rate = seg['rate']!;
      final pitch = seg['pitch']!;
      final styledegree = seg['styledegree'] ?? '1.5';
      final volume = seg['volume'] ?? '90%';

      // rawText is already XML-escaped with <break .../> tags inserted by _agent3AudiobookPacing
      final String cleanText = rawText;

      ssml.writeln("  <voice name='$voice'>");
      // Add natural transition pause inside the voice tag (Azure W3C compliance)
      if (i > 0) {
        ssml.writeln("    <break time='260ms'/>");
      }
      ssml.writeln("    <mstts:express-as style='$style' styledegree='$styledegree'>");
      ssml.writeln("      <prosody rate='$rate' pitch='$pitch' volume='$volume'>");
      ssml.writeln("        $cleanText");
      ssml.writeln("      </prosody>");
      ssml.writeln("    </mstts:express-as>");
      ssml.writeln("  </voice>");
    }

    ssml.writeln("</speak>");
    return ssml.toString();
  }
}
