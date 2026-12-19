import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/admin_incident.dart';
import 'aesthetic_telemetry.dart';
import 'icons8_icon.dart';

/// Admin panel to add, toggle, and delete custom blocked keywords stored in Supabase.
class BlockedKeywordsCard extends StatefulWidget {
  final List<BlockedKeywordRule> keywords;
  final bool isBusy;
  final Future<void> Function(String word, String severity) onAddKeyword;
  final Future<void> Function(BlockedKeywordRule rule, bool isActive) onToggleKeyword;
  final Future<void> Function(BlockedKeywordRule rule) onDeleteKeyword;

  const BlockedKeywordsCard({
    super.key,
    required this.keywords,
    required this.isBusy,
    required this.onAddKeyword,
    required this.onToggleKeyword,
    required this.onDeleteKeyword,
  });

  @override
  State<BlockedKeywordsCard> createState() => _BlockedKeywordsCardState();
}

class _BlockedKeywordsCardState extends State<BlockedKeywordsCard> {
  final TextEditingController _wordController = TextEditingController();
  String _selectedSeverity = 'HIGH';

  @override
  void dispose() {
    _wordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final word = _wordController.text.trim();
    if (word.isEmpty || widget.isBusy) return;
    await widget.onAddKeyword(word, _selectedSeverity);
    if (mounted) {
      _wordController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeCount = widget.keywords.where((k) => k.isActive).length;

    return GlassSurfaceCard(
      padding: const EdgeInsets.all(18),
      borderRadius: 20,
      accentColor: const Color(0xFF7C3AED),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xFFD8B4FE)),
                    ),
                    child: Image.asset(
                      'assets/images/icons8-lock-96.png',
                      width: 21,
                      height: 21,
                      errorBuilder: (c, e, s) => const Icon(
                        Icons.block_rounded,
                        color: Color(0xFF7C3AED),
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dynamic Blocked Keywords',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1E1038),
                          ),
                        ),
                        Text(
                          'Custom words blocked live across parent story prompts and Admin audits.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$activeCount Active Rule${activeCount == 1 ? '' : 's'}',
                  style: GoogleFonts.jetBrainsMono(
                    color: const Color(0xFF6D28D9),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Add custom keyword form
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 520;
              final inputField = TextField(
                controller: _wordController,
                enabled: !widget.isBusy,
                onSubmitted: (_) => _submit(),
                style: const TextStyle(color: Color(0xFF1E1038), fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Add blocked keyword or phrase...',
                  hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  filled: true,
                  fillColor: const Color(0xFFFAF7FF),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
                  ),
                ),
              );

              final controls = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    label: Text('HIGH', style: GoogleFonts.jetBrainsMono(fontSize: 11, fontWeight: FontWeight.bold)),
                    selected: _selectedSeverity == 'HIGH',
                    selectedColor: Colors.redAccent,
                    backgroundColor: const Color(0xFFFAF7FF),
                    labelStyle: TextStyle(color: _selectedSeverity == 'HIGH' ? Colors.white : const Color(0xFF475569)),
                    onSelected: (_) => setState(() => _selectedSeverity = 'HIGH'),
                  ),
                  ChoiceChip(
                    label: Text('MEDIUM', style: GoogleFonts.jetBrainsMono(fontSize: 11, fontWeight: FontWeight.bold)),
                    selected: _selectedSeverity == 'MEDIUM',
                    selectedColor: const Color(0xFFD97706),
                    backgroundColor: const Color(0xFFFAF7FF),
                    labelStyle: TextStyle(color: _selectedSeverity == 'MEDIUM' ? Colors.white : const Color(0xFF475569)),
                    onSelected: (_) => setState(() => _selectedSeverity = 'MEDIUM'),
                  ),
                  ElevatedButton.icon(
                    onPressed: widget.isBusy ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF7C3AED),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icons8Icon(
                      assetPath: 'assets/images/icons8-fluency-add.png',
                      fallback: Icons.add_circle_outline_rounded,
                      size: 16,
                    ),
                    label: Text('Block Word', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 12.5)),
                  ),
                ],
              );

              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    inputField,
                    const SizedBox(height: 10),
                    controls,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: inputField),
                  const SizedBox(width: 10),
                  controls,
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          if (widget.keywords.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFAF7FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFEDE9FE)),
              ),
              child: Text(
                'No custom blocked keywords added yet. Built-in profanity & violence filters remain active automatically.',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF64748B)),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.keywords.map((rule) {
                final accent = rule.severity == 'HIGH' ? Colors.redAccent : const Color(0xFFD97706);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: rule.isActive ? accent.withValues(alpha: 0.08) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: rule.isActive ? accent.withValues(alpha: 0.35) : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: rule.isActive ? accent : const Color(0xFF94A3B8),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          rule.severity,
                          style: GoogleFonts.jetBrainsMono(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          rule.word,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: rule.isActive ? const Color(0xFF1E1038) : const Color(0xFF94A3B8),
                            decoration: rule.isActive ? null : TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: widget.isBusy ? null : () => widget.onToggleKeyword(rule, !rule.isActive),
                        borderRadius: BorderRadius.circular(8),
                        child: Tooltip(
                          message: rule.isActive ? 'Pause rule' : 'Enable rule',
                          child: Icons8Icon(
                            assetPath: rule.isActive
                                ? 'assets/images/icons8-fluency-toggle-on.png'
                                : 'assets/images/icons8-fluency-toggle-off.png',
                            fallback: rule.isActive ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
                            size: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: widget.isBusy ? null : () => widget.onDeleteKeyword(rule),
                        borderRadius: BorderRadius.circular(8),
                        child: const Tooltip(
                          message: 'Delete keyword',
                          child: Icons8Icon(
                            assetPath: 'assets/images/icons8-fluency-close.png',
                            fallback: Icons.close_rounded,
                            size: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
