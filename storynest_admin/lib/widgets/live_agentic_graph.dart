// Interactive LangGraph Multi-Agent Pipeline Presentation Widget
// Renders the StoryNest StateGraph DAG + Conditional Vocabulary Refinement Loop
// with animated data packets flowing along directed Bezier edges and detailed
// clickable documentation about each agent in the workflow.

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lottie/lottie.dart';

class PipelineNodeSpec {
  final String id;
  final String shortTitle;
  final String title;
  final String subtitle;
  final String model;
  final String description;
  final String iconAsset;
  final IconData fallbackIcon;
  final Color color;
  final int defaultLatencyMs;
  final Offset normPosDesktop; // Normalized (0..1, 0..1) inside wide graph canvas
  final Offset normPosMobile;  // Normalized (0..1, 0..1) inside portrait mobile 2D graph
  final bool isTerminal;
  final bool isRouter;

  const PipelineNodeSpec({
    required this.id,
    required this.shortTitle,
    required this.title,
    required this.subtitle,
    required this.model,
    required this.description,
    required this.iconAsset,
    required this.fallbackIcon,
    required this.color,
    required this.defaultLatencyMs,
    required this.normPosDesktop,
    required this.normPosMobile,
    this.isTerminal = false,
    this.isRouter = false,
  });
}

class PipelineEdgeSpec {
  final String fromId;
  final String toId;
  final Color color;
  final String? label;
  final bool isDashed;
  final bool isLoopBack;
  final double curveOffset; // Perpendicular Bezier bend in pixels

  const PipelineEdgeSpec({
    required this.fromId,
    required this.toId,
    required this.color,
    this.label,
    this.isDashed = false,
    this.isLoopBack = false,
    this.curveOffset = 0.0,
  });
}

class LiveAgenticGraphWidget extends StatefulWidget {
  final List<Map<String, dynamic>> stories;
  final bool backendOnline;
  final int backendLatencyMs;
  final VoidCallback? onProbeBackend;

  const LiveAgenticGraphWidget({
    super.key,
    required this.stories,
    required this.backendOnline,
    required this.backendLatencyMs,
    this.onProbeBackend,
  });

  @override
  State<LiveAgenticGraphWidget> createState() => _LiveAgenticGraphWidgetState();
}

class _LiveAgenticGraphWidgetState extends State<LiveAgenticGraphWidget>
    with TickerProviderStateMixin {
  late final AnimationController _flowController;
  String _selectedNodeId = 'concept_architect';

  static const List<PipelineNodeSpec> _nodes = [
    PipelineNodeSpec(
      id: 'start',
      shortTitle: 'START',
      title: 'Story Request Trigger',
      subtitle: 'Prompt & Child Profile',
      model: 'Flutter / FastAPI Trigger',
      description:
          'Receives the child profile (name, age, gender, interests), story length (Short/Medium/Long), and user story prompt to initialize the LangGraph pipeline.',
      iconAsset: 'assets/images/icons8-child-profile-96.png',
      fallbackIcon: Icons.play_arrow_rounded,
      color: Color(0xFF94A3B8),
      defaultLatencyMs: 12,
      normPosDesktop: Offset(0.08, 0.20),
      normPosMobile: Offset(0.24, 0.08),
      isTerminal: true,
    ),
    PipelineNodeSpec(
      id: 'prompt_guard',
      shortTitle: '0. Safety Gate',
      title: 'Prompt Safety Guard',
      subtitle: 'RoBERTa + Blocked Words',
      model: 's-nlp/roberta_toxicity + GPT-4o-mini',
      description:
          'Screens the incoming prompt before generation using Supabase blocked_keywords, Hugging Face RoBERTa toxicity classifier (threshold 0.60), OpenAI Safety Agent, and omni-moderation-latest, logging strikes to prompt_flags.',
      iconAsset: 'assets/images/icons8-fluency-shield.png',
      fallbackIcon: Icons.shield_rounded,
      color: Color(0xFFEF4444),
      defaultLatencyMs: 280,
      normPosDesktop: Offset(0.24, 0.20),
      normPosMobile: Offset(0.76, 0.08),
    ),
    PipelineNodeSpec(
      id: 'concept_architect',
      shortTitle: '1. Architect',
      title: 'Concept & Character Architect',
      subtitle: 'Cast + 3/6/9 Choice Beats',
      model: 'gpt-4o-mini (temp 0.7)',
      description:
          'Casts 2–3 characters with explicit male/female gender (for TTS voice locking) and 8–12 word visual anchors (for FLUX continuity), plus branching plot beats scaled to Short (3), Medium (6), or Long (9) choices.',
      iconAsset: 'assets/images/icons8-ai-brain-96.png',
      fallbackIcon: Icons.psychology_rounded,
      color: Color(0xFF8B5CF6),
      defaultLatencyMs: 1420,
      normPosDesktop: Offset(0.40, 0.20),
      normPosMobile: Offset(0.24, 0.25),
    ),
    PipelineNodeSpec(
      id: 'narrative_dramatist',
      shortTitle: '2. Dramatist',
      title: 'Narrative Dramatist & Visual Director',
      subtitle: 'Dialogue + FLUX Prompts',
      model: 'gpt-4o-mini + Visual Anchor Guard',
      description:
          'Expands every intro and choice branch into dialogue-heavy fairytale scenes with explicit speaker/emotion tags for Azure TTS, paired with 1024×576 watercolor image prompts guarded by _enforce_character_visual_anchors.',
      iconAsset: 'assets/images/icons8-sparkles-96.png',
      fallbackIcon: Icons.auto_awesome_rounded,
      color: Color(0xFFF59E0B),
      defaultLatencyMs: 2850,
      normPosDesktop: Offset(0.56, 0.20),
      normPosMobile: Offset(0.76, 0.25),
    ),
    PipelineNodeSpec(
      id: 'safety_critic',
      shortTitle: '3. Safety Critic',
      title: 'Pedagogy, Safety & Gender Auditor',
      subtitle: 'Zero-Fear + Pronoun Diffs',
      model: 'Deterministic Filter + GPT-4o-mini Diff',
      description:
          'Runs deterministic safety sanitization followed by a fast diff-based GPT-4o-mini audit to verify he/she pronoun alignment with character genders and soften any scary or harsh phrasing.',
      iconAsset: 'assets/images/icons8-security-shield-96.png',
      fallbackIcon: Icons.verified_user_rounded,
      color: Color(0xFF10B981),
      defaultLatencyMs: 650,
      normPosDesktop: Offset(0.72, 0.20),
      normPosMobile: Offset(0.24, 0.42),
    ),
    PipelineNodeSpec(
      id: 'vocab_scanner',
      shortTitle: '4a. Vocab Scan',
      title: 'Adaptive Zipf & T5 Vocabulary Scanner',
      subtitle: 'Age 3–12 Zipf + T5 + LLM',
      model: 'wordfreq + T5-small + GPT-4o-mini',
      description:
          'Scans words against age-calibrated Zipf frequency cutoffs (3.75 for age ≤5, 3.45 for ≤8, 3.10 for 9–12), simplifies rare words via mrm8488/t5-small-finetuned-text-simplification, and runs a Cycle-1 GPT-4o-mini contextual check.',
      iconAsset: 'assets/images/icons8-lexile-vocab-96.png',
      fallbackIcon: Icons.spellcheck_rounded,
      color: Color(0xFF06B6D4),
      defaultLatencyMs: 520,
      normPosDesktop: Offset(0.88, 0.20),
      normPosMobile: Offset(0.76, 0.42),
    ),
    PipelineNodeSpec(
      id: 'vocab_simplifier',
      shortTitle: '4b. Simplifier Loop',
      title: 'Vocabulary Simplifier Agent',
      subtitle: 'Conditional Loop (Max 2 Passes)',
      model: 'LangGraph Conditional Edge',
      description:
          'Replaces all flagged difficult words across intro pages and choice branches with kid-friendly synonyms, then loops back to the Vocabulary Scanner to verify readability (up to 2 passes).',
      iconAsset: 'assets/images/icons8-workflow-96.png',
      fallbackIcon: Icons.loop_rounded,
      color: Color(0xFFEC4899),
      defaultLatencyMs: 220,
      normPosDesktop: Offset(0.88, 0.54),
      normPosMobile: Offset(0.76, 0.59),
      isRouter: true,
    ),
    PipelineNodeSpec(
      id: 'emotion_director',
      shortTitle: '5. Emotion Dir.',
      title: 'Dialogue Emotion Director',
      subtitle: 'Per-Scene Emotion Tagging',
      model: 'bhadresh-savani/distilbert-emotion',
      description:
          'Classifies dialogue and scene text in parallel across all intro and continuation pages using Hugging Face DistilBERT, tagging detected_emotion and emotion_confidence before persistence.',
      iconAsset: 'assets/images/icons8-fluency-wave.png',
      fallbackIcon: Icons.mood_rounded,
      color: Color(0xFF6366F1),
      defaultLatencyMs: 390,
      normPosDesktop: Offset(0.60, 0.54),
      normPosMobile: Offset(0.24, 0.59),
    ),
    PipelineNodeSpec(
      id: 'persistence',
      shortTitle: 'Persistence & DB',
      title: 'Supabase Persistence & Assets',
      subtitle: 'stories + story-covers + TTS',
      model: 'Supabase RLS + JSONB + Storage',
      description:
          'Stores the verified story JSON, locked voice_cast, cover_image, page_images, and page_tts_audio inside Supabase PostgreSQL (stories) and Storage buckets (story-covers, story-tts).',
      iconAsset: 'assets/images/icons8-database-96.png',
      fallbackIcon: Icons.storage_rounded,
      color: Color(0xFF3ECF8E),
      defaultLatencyMs: 145,
      normPosDesktop: Offset(0.26, 0.84),
      normPosMobile: Offset(0.24, 0.76),
    ),
    PipelineNodeSpec(
      id: 'flux_gpu',
      shortTitle: 'Modal FLUX.1',
      title: 'Serverless A100 FLUX.1-schnell',
      subtitle: '1024×576 Watercolor Art',
      model: 'YuCollection/FLUX.1-schnell (A100)',
      description:
          'Generates 1024×576 watercolor storybook illustrations with a 20px white frame on Modal serverless NVIDIA A100 GPUs, maintaining character continuity via locked visual anchors in each prompt.',
      iconAsset: 'assets/images/icons8-gpu-art-96.png',
      fallbackIcon: Icons.palette_rounded,
      color: Color(0xFFA855F7),
      defaultLatencyMs: 4960,
      normPosDesktop: Offset(0.55, 0.84),
      normPosMobile: Offset(0.76, 0.76),
    ),
    PipelineNodeSpec(
      id: 'azure_tts',
      shortTitle: 'Azure TTS',
      title: 'Azure Neural Multi-Voice Sync',
      subtitle: 'SSML Cast + Voice Locking',
      model: '4-Agent Dart SSML + Azure Speech',
      description:
          'Locks one narrator and exclusive gender-matched Azure Neural voices per character, applies regex emotion/pacing SSML tags (<voice>, <mstts:express-as>, <prosody>, <break>), and synthesizes MP3 read-along audio.',
      iconAsset: 'assets/images/icons8-voice-tts-96.png',
      fallbackIcon: Icons.record_voice_over_rounded,
      color: Color(0xFF38BDF8),
      defaultLatencyMs: 410,
      normPosDesktop: Offset(0.84, 0.84),
      normPosMobile: Offset(0.50, 0.92),
    ),
  ];

  static const List<PipelineEdgeSpec> _edges = [
    PipelineEdgeSpec(fromId: 'start', toId: 'prompt_guard', color: Color(0xFFEF4444)),
    PipelineEdgeSpec(fromId: 'prompt_guard', toId: 'concept_architect', color: Color(0xFF8B5CF6)),
    PipelineEdgeSpec(fromId: 'concept_architect', toId: 'narrative_dramatist', color: Color(0xFFF59E0B)),
    PipelineEdgeSpec(fromId: 'narrative_dramatist', toId: 'safety_critic', color: Color(0xFF10B981)),
    PipelineEdgeSpec(fromId: 'safety_critic', toId: 'vocab_scanner', color: Color(0xFF06B6D4)),
    // Conditional refinement loop between vocab_scanner and vocab_simplifier
    PipelineEdgeSpec(
      fromId: 'vocab_scanner',
      toId: 'vocab_simplifier',
      color: Color(0xFFEC4899),
      label: '!clean && iter<2',
      isDashed: true,
      curveOffset: 36,
    ),
    PipelineEdgeSpec(
      fromId: 'vocab_simplifier',
      toId: 'vocab_scanner',
      color: Color(0xFFF472B6),
      label: 're-scan',
      isLoopBack: true,
      curveOffset: 36,
    ),
    // Verified exit -> Emotion Director -> DB, GPU art, and Neural TTS
    PipelineEdgeSpec(
      fromId: 'vocab_scanner',
      toId: 'emotion_director',
      color: Color(0xFF6366F1),
      label: 'clean',
      curveOffset: -14,
    ),
    PipelineEdgeSpec(
      fromId: 'emotion_director',
      toId: 'persistence',
      color: Color(0xFF3ECF8E),
      label: 'saved',
      curveOffset: -16,
    ),
    PipelineEdgeSpec(
      fromId: 'emotion_director',
      toId: 'flux_gpu',
      color: Color(0xFFA855F7),
    ),
    PipelineEdgeSpec(
      fromId: 'emotion_director',
      toId: 'azure_tts',
      color: Color(0xFF38BDF8),
      curveOffset: 18,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _flowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _flowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeNodeId = _selectedNodeId;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFAF7FF), Color(0xFFF5F0FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFDDD6FE), width: 1.3),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820;
                if (isWide) {
                  return _build2DGraphCanvas(
                    totalWidth: constraints.maxWidth,
                    canvasHeight: 500.0,
                    cardWidth: math.min(144.0, math.max(114.0, constraints.maxWidth * 0.125)),
                    cardHeight: 90.0,
                    isMobile: false,
                    activeNodeId: activeNodeId,
                  );
                }

                final double mobileCardWidth = ((constraints.maxWidth - 28) / 2.22).clamp(116.0, 162.0);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'LANGGRAPH PIPELINE ARCHITECTURE',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.jetBrainsMono(
                                color: const Color(0xFF6D28D9),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ),
                          Text(
                            'TAP ANY AGENT',
                            style: GoogleFonts.jetBrainsMono(
                              color: const Color(0xFF64748B),
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InteractiveViewer(
                      minScale: 0.9,
                      maxScale: 2.0,
                      child: _build2DGraphCanvas(
                        totalWidth: constraints.maxWidth,
                        canvasHeight: 760.0,
                        cardWidth: mobileCardWidth,
                        cardHeight: 82.0,
                        isMobile: true,
                        activeNodeId: activeNodeId,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        _buildSelectedNodeInspector(),
      ],
    );
  }

  Widget _build2DGraphCanvas({
    required double totalWidth,
    required double canvasHeight,
    required double cardWidth,
    required double cardHeight,
    required bool isMobile,
    required String activeNodeId,
  }) {
    return SizedBox(
      height: canvasHeight,
      width: totalWidth,
      child: AnimatedBuilder(
        animation: _flowController,
        builder: (context, _) {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Animated dot grid + glowing Bezier directed edges + moving data packets
              Positioned.fill(
                child: CustomPaint(
                  painter: _LangGraphEdgePainter(
                    nodes: _nodes,
                    edges: _edges,
                    phase: _flowController.value,
                    activeNodeId: activeNodeId,
                    selectedNodeId: _selectedNodeId,
                    canvasSize: Size(totalWidth, canvasHeight),
                    isMobile: isMobile,
                  ),
                ),
              ),
              // Interactive graph nodes positioned in 2D space
              ..._nodes.map((node) {
                final norm = isMobile ? node.normPosMobile : node.normPosDesktop;
                final center = Offset(norm.dx * totalWidth, norm.dy * canvasHeight);
                final left = (center.dx - cardWidth / 2).clamp(8.0, totalWidth - cardWidth - 8.0);
                final top = (center.dy - cardHeight / 2).clamp(8.0, canvasHeight - cardHeight - 8.0);
                final isActive = node.id == activeNodeId;
                final isSelected = node.id == _selectedNodeId;

                return Positioned(
                  left: left,
                  top: top,
                  width: cardWidth,
                  height: cardHeight,
                  child: _buildGraphNodeTile(
                    node,
                    isActive: isActive,
                    isSelected: isSelected,
                    compact: isMobile,
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGraphNodeTile(
    PipelineNodeSpec node, {
    required bool isActive,
    required bool isSelected,
    bool compact = false,
  }) {
    final statusColor = node.color;
    final statusText = isSelected ? 'SELECTED' : 'AGENT';
    final subtitleText = node.subtitle;
    final latencyText = '~${node.defaultLatencyMs}ms';

    final borderColor = isActive
        ? node.color
        : isSelected
            ? const Color(0xFF1E1038).withValues(alpha: 0.65)
            : const Color(0xFFCBD5E1);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() {
          _selectedNodeId = node.id;
        }),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            color: isActive
                ? Color.alphaBlend(statusColor.withValues(alpha: 0.11), Colors.white)
                : Colors.white,
            borderRadius: BorderRadius.circular(compact ? 12 : 14),
            border: Border.all(
              color: borderColor,
              width: isActive ? 2.0 : 1.15,
            ),
            boxShadow: [
              BoxShadow(
                color: (isActive || isSelected)
                    ? statusColor.withValues(alpha: isActive ? 0.28 : 0.14)
                    : const Color(0xFF1E1038).withValues(alpha: 0.06),
                blurRadius: isActive ? 16 : 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Image.asset(
                    node.iconAsset,
                    width: compact ? 16 : 20,
                    height: compact ? 16 : 20,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      node.fallbackIcon,
                      size: compact ? 15 : 18,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      node.shortTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        color: const Color(0xFF1E1038),
                        fontWeight: FontWeight.bold,
                        fontSize: compact ? 11.2 : 12.5,
                        height: 1.05,
                      ),
                    ),
                  ),
                  if (isActive)
                    SizedBox(
                      width: compact ? 15 : 18,
                      height: compact ? 15 : 18,
                      child: Lottie.asset(
                        'assets/animations/admin_live_pulse.json',
                        fit: BoxFit.contain,
                        errorBuilder: (c, e, s) => Container(
                          width: compact ? 6.5 : 8,
                          height: compact ? 6.5 : 8,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                subtitleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF475569),
                  fontSize: compact ? 9.2 : 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.jetBrainsMono(
                        color: isActive ? statusColor : const Color(0xFF94A3B8),
                        fontSize: compact ? 8.5 : 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    latencyText,
                    style: GoogleFonts.jetBrainsMono(
                      color: const Color(0xFF64748B),
                      fontSize: compact ? 8.5 : 9,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectedNodeInspector() {
    final node = _nodes.firstWhere(
      (n) => n.id == _selectedNodeId,
      orElse: () => _nodes.first,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: node.color.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E1038).withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ABOUT THIS AGENT',
            style: GoogleFonts.jetBrainsMono(
              color: const Color(0xFF6D28D9),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: node.color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Image.asset(
                        node.iconAsset,
                        width: 24,
                        height: 24,
                        errorBuilder: (context, error, stackTrace) => Icon(node.fallbackIcon, color: node.color, size: 22),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            node.title,
                            style: GoogleFonts.spaceGrotesk(
                              color: const Color(0xFF1E1038),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            '${node.model} • Avg ~${node.defaultLatencyMs} ms',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.jetBrainsMono(
                              color: node.color,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: node.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: node.color.withValues(alpha: 0.3)),
                ),
                child: Text(
                  node.shortTitle,
                  style: GoogleFonts.jetBrainsMono(
                    color: node.color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(color: Color(0xFFEDE9FE), height: 1),
          const SizedBox(height: 12),
          Text(
            node.description,
            style: GoogleFonts.plusJakartaSans(
              color: const Color(0xFF334155),
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _infoTag('Focus: ${node.subtitle}', node.color),
              _infoTag('Engine: ${node.model}', const Color(0xFF6D28D9)),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'PIPELINE STAGES',
            style: GoogleFonts.jetBrainsMono(
              color: const Color(0xFF64748B),
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _nodes.map((agent) {
              final selected = agent.id == _selectedNodeId;
              return ChoiceChip(
                label: Text(
                  agent.shortTitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : const Color(0xFF334155),
                  ),
                ),
                selected: selected,
                selectedColor: agent.color,
                backgroundColor: const Color(0xFFF8FAFC),
                side: BorderSide(
                  color: selected ? agent.color : const Color(0xFFE2E8F0),
                ),
                onSelected: (_) => setState(() => _selectedNodeId = agent.id),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _infoTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          color: const Color(0xFF1E1038),
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _LangGraphEdgePainter extends CustomPainter {
  final List<PipelineNodeSpec> nodes;
  final List<PipelineEdgeSpec> edges;
  final double phase;
  final String activeNodeId;
  final String selectedNodeId;
  final Size canvasSize;
  final bool isMobile;

  const _LangGraphEdgePainter({
    required this.nodes,
    required this.edges,
    required this.phase,
    required this.activeNodeId,
    required this.selectedNodeId,
    required this.canvasSize,
    required this.isMobile,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle StoryNest light-purple dot-grid backdrop
    final dotPaint = Paint()..color = const Color(0xFFC4B5FD).withValues(alpha: 0.72);
    for (double x = 18; x < size.width; x += 26) {
      for (double y = 18; y < size.height; y += 26) {
        canvas.drawCircle(Offset(x, y), 1.1, dotPaint);
      }
    }

    final nodeMap = {for (final n in nodes) n.id: n};

    // 2. Draw directed Bezier edges + directional arrows + live flowing energy pulses
    for (int i = 0; i < edges.length; i++) {
      final edge = edges[i];
      final n1 = nodeMap[edge.fromId];
      final n2 = nodeMap[edge.toId];
      if (n1 == null || n2 == null) continue;

      final pos1 = isMobile ? n1.normPosMobile : n1.normPosDesktop;
      final pos2 = isMobile ? n2.normPosMobile : n2.normPosDesktop;
      final p1 = Offset(pos1.dx * size.width, pos1.dy * size.height);
      final p2 = Offset(pos2.dx * size.width, pos2.dy * size.height);

      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      final dx = p2.dx - p1.dx;
      final dy = p2.dy - p1.dy;
      final len = math.max(1.0, math.sqrt(dx * dx + dy * dy));
      final nx = -dy / len;
      final ny = dx / len;
      final double effectiveCurve = isMobile && (edge.isDashed || edge.isLoopBack)
          ? edge.curveOffset * 2.85
          : edge.curveOffset;
      final ctrl = Offset(mid.dx + nx * effectiveCurve, mid.dy + ny * effectiveCurve);

      final isHot = edge.fromId == activeNodeId ||
          edge.toId == activeNodeId ||
          edge.fromId == selectedNodeId ||
          edge.toId == selectedNodeId;

      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, p2.dx, p2.dy);

      final linePaint = Paint()
        ..color = edge.color.withValues(alpha: isHot ? 0.92 : 0.48)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHot ? 2.8 : 1.9
        ..strokeCap = StrokeCap.round;

      if (edge.isDashed || edge.isLoopBack) {
        _drawDashedPath(canvas, path, linePaint);
      } else {
        canvas.drawPath(path, linePaint);
      }

      // Draw animated glowing data packet + directional chevron on curve midpoint
      final metrics = path.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final metric = metrics.first;
        // Directional chevron at t=0.5 (or t=0.72 for labeled arcs so arrow never clashes with label)
        final arrowT = edge.label != null ? 0.72 : 0.50;
        final arrowTangent = metric.getTangentForOffset(metric.length * arrowT);
        if (arrowTangent != null) {
          final angle = math.atan2(-arrowTangent.vector.dy, arrowTangent.vector.dx);
          const double aSize = 6.0;
          final tip = arrowTangent.position + Offset(math.cos(angle) * aSize * 0.6, math.sin(angle) * aSize * 0.6);
          final leftWing = arrowTangent.position + Offset(math.cos(angle + 2.5) * aSize, math.sin(angle + 2.5) * aSize);
          final rightWing = arrowTangent.position + Offset(math.cos(angle - 2.5) * aSize, math.sin(angle - 2.5) * aSize);
          final arrowPath = Path()
            ..moveTo(tip.dx, tip.dy)
            ..lineTo(leftWing.dx, leftWing.dy)
            ..lineTo(rightWing.dx, rightWing.dy)
            ..close();
          canvas.drawPath(
            arrowPath,
            Paint()..color = edge.color.withValues(alpha: isHot ? 0.95 : 0.6),
          );
        }

        for (int pIdx = 0; pIdx < (isHot ? 2 : 1); pIdx++) {
          final t = (phase + i * 0.14 + pIdx * 0.5) % 1.0;
          final tangent = metric.getTangentForOffset(metric.length * t);
          if (tangent != null) {
            final glowPaint = Paint()
              ..color = edge.color.withValues(alpha: isHot ? 0.35 : 0.22)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
            canvas.drawCircle(tangent.position, isHot ? 7.5 : 5.2, glowPaint);
            canvas.drawCircle(
              tangent.position,
              isHot ? 4.2 : 3.0,
              Paint()..color = edge.color,
            );
            canvas.drawCircle(
              tangent.position,
              isHot ? 1.8 : 1.3,
              Paint()..color = Colors.white,
            );
          }
        }
      }

      // Edge label pill anchored directly on curve midpoint (t=0.5)
      if (edge.label != null) {
        final curveMid = Offset(
          0.25 * p1.dx + 0.5 * ctrl.dx + 0.25 * p2.dx,
          0.25 * p1.dy + 0.5 * ctrl.dy + 0.25 * p2.dy,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: edge.label,
            style: TextStyle(
              color: edge.color,
              fontSize: 9.0,
              fontWeight: FontWeight.w700,
              fontFamily: 'monospace',
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final lPos = Offset(curveMid.dx - tp.width / 2, curveMid.dy - tp.height / 2);
        final pill = RRect.fromRectAndRadius(
          Rect.fromLTWH(lPos.dx - 5, lPos.dy - 2, tp.width + 10, tp.height + 4),
          const Radius.circular(6),
        );
        canvas.drawRRect(pill, Paint()..color = Colors.white.withValues(alpha: 0.96));
        canvas.drawRRect(
          pill,
          Paint()
            ..color = edge.color.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
        tp.paint(canvas, lPos);
      }
    }
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      double dist = 0.0;
      const double dash = 7.0;
      const double gap = 5.0;
      while (dist < metric.length) {
        final next = math.min(metric.length, dist + dash);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LangGraphEdgePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.activeNodeId != activeNodeId ||
      oldDelegate.selectedNodeId != selectedNodeId ||
      oldDelegate.canvasSize != canvasSize ||
      oldDelegate.isMobile != isMobile;
}
