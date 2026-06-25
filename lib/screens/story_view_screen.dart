import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../widgets/bouncy_animations.dart';
import '../widgets/custom_toast.dart';

class StoryViewScreen extends StatefulWidget {
  final String title;
  final List<String> introductionPages;
  final List<Map<String, dynamic>> choices;
  final String? childName;

  const StoryViewScreen({
    super.key,
    required this.title,
    required this.introductionPages,
    required this.choices,
    this.childName,
  });

  @override
  State<StoryViewScreen> createState() => _StoryViewScreenState();
}

class _StoryViewScreenState extends State<StoryViewScreen> {
  List<String> _pages = [];
  int _currentPage = 0;
  String? selectedContinuation;
  bool _isSpeaking = false;
  late PageController _pageController;

  // Reading state customization settings
  double _fontSize = 20.0;
  String _selectedFontFamily = 'Nunito'; // 'Nunito', 'Merriweather', 'Baloo 2'
  String _selectedTheme = 'Midnight'; // 'Midnight', 'Light', 'Sepia', 'Dark'
  bool _isBookmarked = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _pages = List<String>.from(widget.introductionPages);
    if (_pages.isEmpty) {
      _pages = ['Once upon a time...'];
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<String> _parseTextTo2SentencePages(String text) {
    // Normalize string by cleaning line breaks and multiple spaces
    final normalized = text.replaceAll('\r', '').replaceAll('\n', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    
    // Regex matching full sentences ending with . ! or ?
    final RegExp sentenceRegex = RegExp(r'[^.!?]+[.!?]+');
    final matches = sentenceRegex.allMatches(normalized);
    List<String> sentences = matches.map((m) => m.group(0)!.trim()).toList();
    
    if (sentences.isEmpty) {
      sentences = normalized.split(RegExp(r'(?<=[.!?])\s+')).where((s) => s.trim().isNotEmpty).toList();
    }
    if (sentences.isEmpty) {
      sentences = [normalized];
    }

    // Group sentences: maximum of 2 sentences per card (page)
    List<String> tempPages = [];
    for (int i = 0; i < sentences.length; i += 2) {
      int end = i + 2;
      if (end > sentences.length) end = sentences.length;
      tempPages.add(sentences.sublist(i, end).join(' '));
    }
    
    final parsed = tempPages.where((p) => p.trim().isNotEmpty).toList();
    return parsed.isEmpty ? [text] : parsed;
  }

  // --- Dynamic Styling Properties Based on Theme Selection ---
  LinearGradient? get _themeBgGradient {
    switch (_selectedTheme) {
      case 'Midnight':
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF1E1B4B),
            Color(0xFF312E81),
          ],
        );
      case 'Rose':
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF1F2), Color(0xFFFFE4E6)],
        );
      case 'Forest':
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
        );
      case 'Ocean':
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE0F7FA), Color(0xFFB2EBF2)],
        );
      case 'Lavender':
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF5F3FF), Color(0xFFEDE9FE)],
        );
      default:
        return null;
    }
  }

  Color get _themeBgColor {
    switch (_selectedTheme) {
      case 'Midnight':
        return const Color(0xFF0F172A);
      case 'Rose':
        return const Color(0xFFFFF1F2);
      case 'Forest':
        return const Color(0xFFECFDF5);
      case 'Ocean':
        return const Color(0xFFE0F7FA);
      case 'Lavender':
        return const Color(0xFFF5F3FF);
      case 'Sepia':
        return const Color(0xFFF6F0DF); // Elegant soft sepia background
      case 'Dark':
        return const Color(0xFF0F172A); // Deep slate background
      case 'Light':
      default:
        return const Color(0xFFF9F8FD); // Light lavender/grey background
    }
  }

  Color get _cardBgColor {
    switch (_selectedTheme) {
      case 'Midnight':
        return Colors.white.withOpacity(0.06); // Frosted glass card
      case 'Rose':
      case 'Forest':
      case 'Ocean':
      case 'Lavender':
        return Colors.white.withOpacity(0.9);
      case 'Sepia':
        return const Color(0xFFFDF6E3); // Warm cream card
      case 'Dark':
        return const Color(0xFF1E293B); // Slate grey card
      case 'Light':
      default:
        return Colors.white; // Solid white card
    }
  }

  Color get _textColor {
    switch (_selectedTheme) {
      case 'Midnight':
        return const Color(0xFFCBD5E1); // Soft slate grey
      case 'Rose':
        return const Color(0xFF881337); // Deep maroon/rose text
      case 'Forest':
        return const Color(0xFF064E3B); // Forest green
      case 'Ocean':
        return const Color(0xFF1E3A8A); // Soft navy
      case 'Lavender':
        return const Color(0xFF4C1D95); // Deep lavender
      case 'Sepia':
        return const Color(0xFF4A4B4D); // Soft dark grey/brown
      case 'Dark':
        return const Color(0xFFCBD5E1); // Soft grey-white
      case 'Light':
      default:
        return const Color(0xFF334155); // Premium legibility slate
    }
  }

  Color get _titleColor {
    switch (_selectedTheme) {
      case 'Midnight':
        return Colors.white;
      case 'Rose':
        return const Color(0xFFBE123C); // Deep pink
      case 'Forest':
        return const Color(0xFF047857); // Woodland green
      case 'Ocean':
        return const Color(0xFF0E7490); // Deep teal
      case 'Lavender':
        return const Color(0xFF6D28D9); // Purple
      case 'Sepia':
        return const Color(0xFF2C2415); // Dark sepia headings
      case 'Dark':
        return Colors.white; // Crisp white
      case 'Light':
      default:
        return const Color(0xFF1E1B4B); // Deep indigo
    }
  }

  Color get _dividerColor {
    switch (_selectedTheme) {
      case 'Midnight':
        return Colors.white.withOpacity(0.12);
      case 'Rose':
        return const Color(0xFFFDA4AF).withOpacity(0.4);
      case 'Forest':
        return const Color(0xFFA7F3D0).withOpacity(0.4);
      case 'Ocean':
        return const Color(0xFFBAE6FD).withOpacity(0.4);
      case 'Lavender':
        return const Color(0xFFDDD6FE).withOpacity(0.4);
      case 'Sepia':
        return const Color(0xFFEEE8D5);
      case 'Dark':
        return Colors.white.withOpacity(0.08);
      case 'Light':
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  LinearGradient _getChoiceGradient() {
    switch (_selectedTheme) {
      case 'Midnight':
        return const LinearGradient(
          colors: [Color(0xFFEC4899), Color(0xFFD946EF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case 'Rose':
        return const LinearGradient(
          colors: [Color(0xFFEC4899), Color(0xFFFB7185)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case 'Forest':
        return const LinearGradient(
          colors: [Color(0xFF059669), Color(0xFF34D399)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case 'Ocean':
        return const LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF06B6D4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case 'Lavender':
        return const LinearGradient(
          colors: [Color(0xFF7C3AED), Color(0xFFC084FC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case 'Sepia':
        return const LinearGradient(
          colors: [Color(0xFFD97706), Color(0xFFFBBF24)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
      case 'Light':
      default:
        return const LinearGradient(
          colors: [Color(0xFF4F46E5), Color(0xFF818CF8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
    }
  }

  Color _getChoiceShadowColor() {
    switch (_selectedTheme) {
      case 'Midnight':
        return const Color(0xFFEC4899);
      case 'Rose':
        return const Color(0xFFEC4899);
      case 'Forest':
        return const Color(0xFF059669);
      case 'Ocean':
        return const Color(0xFF1D4ED8);
      case 'Lavender':
        return const Color(0xFF7C3AED);
      case 'Sepia':
        return const Color(0xFFD97706);
      case 'Light':
      default:
        return const Color(0xFF4F46E5);
    }
  }

  TextStyle _getTextStyle(double fontSize, Color color) {
    switch (_selectedFontFamily) {
      case 'Merriweather':
        return GoogleFonts.merriweather(
          fontSize: fontSize,
          height: 1.8,
          color: color,
          fontWeight: FontWeight.w500,
        );
      case 'Baloo 2':
        return GoogleFonts.baloo2(
          fontSize: fontSize + 2, // Baloo2 reads slightly smaller
          height: 1.6,
          color: color,
          fontWeight: FontWeight.w600,
        );
      case 'Nunito':
      default:
        return GoogleFonts.nunito(
          fontSize: fontSize,
          height: 1.8,
          color: color,
          fontWeight: FontWeight.w600,
        );
    }
  }

  Widget _buildRichText(String text, String name) {
    final style = _getTextStyle(_fontSize, _textColor);
    const highlightColor = Color(0xFF7C3AED);

    if (name.isEmpty) {
      return Text(text, style: style);
    }
    
    final regExp = RegExp(RegExp.escape(name), caseSensitive: false);
    final matches = regExp.allMatches(text);
    if (matches.isEmpty) {
      return Text(text, style: style);
    }

    final List<TextSpan> spans = [];
    int start = 0;
    for (final match in matches) {
      if (match.start > start) {
        spans.add(TextSpan(
          text: text.substring(start, match.start),
          style: style,
        ));
      }
      spans.add(TextSpan(
        text: text.substring(match.start, match.end),
        style: _getTextStyle(_fontSize + 1, highlightColor).copyWith(
          fontWeight: FontWeight.w800,
        ),
      ));
      start = match.end;
    }
    if (start < text.length) {
      spans.add(TextSpan(
        text: text.substring(start),
        style: style,
      ));
    }

    return RichText(
      text: TextSpan(children: spans),
    );
  }

  // --- Bottom Action Sheets ---
  void _showContentsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: _cardBgColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _textColor.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Story Contents 📖',
                style: GoogleFonts.baloo2(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: _titleColor,
                ),
              ),
              const SizedBox(height: 16),
              Flexible(
                child: ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: _pages.length,
                  itemBuilder: (context, index) {
                    final isCurrent = index == _currentPage;
                    final textSnippet = _pages[index].length > 40
                        ? '${_pages[index].substring(0, 40)}...'
                        : _pages[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: isCurrent
                            ? const Color(0xFF7C3AED).withOpacity(0.08)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isCurrent
                              ? const Color(0xFF7C3AED).withOpacity(0.3)
                              : Colors.transparent,
                        ),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isCurrent
                              ? const Color(0xFF7C3AED)
                              : _textColor.withOpacity(0.1),
                          child: Text(
                            '${index + 1}',
                            style: GoogleFonts.baloo2(
                              color: isCurrent ? Colors.white : _textColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          'Page ${index + 1}',
                          style: GoogleFonts.baloo2(
                            color: _textColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          textSnippet,
                          style: GoogleFonts.nunito(
                            color: _textColor.withOpacity(0.7),
                            fontSize: 14,
                          ),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _pageController.animateToPage(
                            index,
                            duration: const Duration(milliseconds: 400),
                            curve: Curves.easeInOut,
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showThemeSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _cardBgColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: _textColor.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Reading Theme & Options 🎨',
                      style: GoogleFonts.baloo2(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: _titleColor,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          children: [
                            _buildThemeSelector(
                              setSheetState,
                              themeName: 'Midnight',
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF0F172A), Color(0xFF1E1B4B), Color(0xFF312E81)],
                              ),
                              border: Border.all(color: const Color(0xFFEC4899), width: 2.5),
                            ),
                            const SizedBox(width: 16),
                            _buildThemeSelector(
                              setSheetState,
                              themeName: 'Rose',
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFCE7F3), Color(0xFFFBCFE8)],
                              ),
                              border: Border.all(color: const Color(0xFFEC4899), width: 2.5),
                            ),
                            const SizedBox(width: 16),
                            _buildThemeSelector(
                              setSheetState,
                              themeName: 'Forest',
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFECFDF5), Color(0xFFD1FAE5)],
                              ),
                              border: Border.all(color: const Color(0xFF059669), width: 2.5),
                            ),
                            const SizedBox(width: 16),
                            _buildThemeSelector(
                              setSheetState,
                              themeName: 'Ocean',
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFE0F7FA), Color(0xFFB2EBF2)],
                              ),
                              border: Border.all(color: const Color(0xFF1D4ED8), width: 2.5),
                            ),
                            const SizedBox(width: 16),
                            _buildThemeSelector(
                              setSheetState,
                              themeName: 'Lavender',
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFF5F3FF), Color(0xFFEDE9FE)],
                              ),
                              border: Border.all(color: const Color(0xFF7C3AED), width: 2.5),
                            ),
                            const SizedBox(width: 16),
                            _buildThemeSelector(
                              setSheetState,
                              themeName: 'Sepia',
                              color: const Color(0xFFFDF6E3),
                              border: Border.all(color: Colors.orange.shade300, width: 2.5),
                            ),
                            const SizedBox(width: 16),
                            _buildThemeSelector(
                              setSheetState,
                              themeName: 'Light',
                              color: Colors.white,
                              border: Border.all(color: const Color(0xFF4F46E5), width: 2.5),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Font Size 📏',
                          style: GoogleFonts.nunito(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: _textColor,
                          ),
                        ),
                        Text(
                          '${_fontSize.toInt()} px',
                          style: GoogleFonts.baloo2(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF7C3AED),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: _fontSize,
                      min: 16.0,
                      max: 30.0,
                      divisions: 7,
                      activeColor: const Color(0xFF7C3AED),
                      inactiveColor: _textColor.withOpacity(0.1),
                      onChanged: (val) {
                        setSheetState(() {
                          _fontSize = val;
                        });
                        setState(() {
                          _fontSize = val;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    Text(
                      'Font Style ✍️',
                      style: GoogleFonts.nunito(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: _textColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: ['Nunito', 'Merriweather', 'Baloo 2'].map((family) {
                        final isSelected = _selectedFontFamily == family;
                        return ChoiceChip(
                          label: Text(
                            family,
                            style: GoogleFonts.nunito(
                              fontWeight: FontWeight.bold,
                              color: isSelected ? Colors.white : _textColor,
                            ),
                          ),
                          selected: isSelected,
                          selectedColor: const Color(0xFF7C3AED),
                          backgroundColor: _textColor.withOpacity(0.05),
                          onSelected: (val) {
                            if (val) {
                              setSheetState(() {
                                _selectedFontFamily = family;
                              });
                              setState(() {
                                _selectedFontFamily = family;
                              });
                            }
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),
                    // Voice Narration Toggle
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        _isSpeaking ? Icons.volume_up_rounded : Icons.volume_mute_rounded,
                        color: const Color(0xFF7C3AED),
                      ),
                      title: Text(
                        'Voice Narration 🎧',
                        style: GoogleFonts.nunito(
                          fontWeight: FontWeight.bold,
                          color: _textColor,
                        ),
                      ),
                      subtitle: Text(
                        'Read story out loud with audio helper',
                        style: GoogleFonts.nunito(color: _textColor.withOpacity(0.6)),
                      ),
                      trailing: Switch(
                        activeColor: const Color(0xFF7C3AED),
                        value: _isSpeaking,
                        onChanged: (val) {
                          setSheetState(() {
                            _isSpeaking = val;
                          });
                          setState(() {
                            _isSpeaking = val;
                          });
                          if (_isSpeaking) {
                            CustomToast.showSuccess(context, 'Voice narration activated! 🎧');
                          } else {
                            CustomToast.showInfo(context, 'Audio paused.');
                          }
                        },
                      ),
                    ),
                    const Divider(),
                    // Speech Controls Toggle
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.mic_rounded,
                        color: Color(0xFF7C3AED),
                      ),
                      title: Text(
                        'Speech Controls 🎙️',
                        style: GoogleFonts.nunito(
                          fontWeight: FontWeight.bold,
                          color: _textColor,
                        ),
                      ),
                      subtitle: Text(
                        'Say "Next Page" to flip cards',
                        style: GoogleFonts.nunito(color: _textColor.withOpacity(0.6)),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        CustomToast.showSuccess(
                          context,
                          'Listening activated! Say "Next Page" to control the book! 🎙️',
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildThemeSelector(
    StateSetter setSheetState, {
    required String themeName,
    Color? color,
    Gradient? gradient,
    required BoxBorder border,
  }) {
    final isSelected = _selectedTheme == themeName;
    return GestureDetector(
      onTap: () {
        setSheetState(() {
          _selectedTheme = themeName;
        });
        setState(() {
          _selectedTheme = themeName;
        });
      },
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: color,
              gradient: gradient,
              shape: BoxShape.circle,
              border: isSelected ? border : Border.all(color: Colors.grey.shade300, width: 1),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: const Color(0xFF7C3AED).withOpacity(0.2),
                        blurRadius: 8,
                        spreadRadius: 2,
                      )
                    ]
                  : null,
            ),
            child: isSelected
                ? const Icon(
                    Icons.check,
                    color: Color(0xFF7C3AED),
                    size: 28,
                  )
                : null,
          ),
          const SizedBox(height: 8),
          Text(
            themeName,
            style: GoogleFonts.nunito(
              fontWeight: FontWeight.bold,
              color: _textColor,
              fontSize: 16,
            ),
          )
        ],
      ),
    );
  }



  // --- Bottom Action Navigation Row Widget ---
  Widget _buildBottomAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: const Color(0xFF7C3AED), size: 24),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: GoogleFonts.nunito(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF7C3AED),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomDivider() {
    return Container(
      height: 24,
      width: 1,
      color: const Color(0xFF7C3AED).withOpacity(0.15),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isMidnight = _selectedTheme == 'Midnight';
    final isDark = _selectedTheme == 'Dark' || isMidnight;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: BoxDecoration(
          gradient: _themeBgGradient,
          color: _themeBgGradient == null ? _themeBgColor : null,
        ),
        child: SafeArea(
          child: Column(
            children: [
              // 1. Top Header Bar (Matching design precisely)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            )
                          ],
                        ),
                        child: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF7C3AED), size: 16),
                      ),
                    ),
                    
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            widget.title,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.baloo2(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: _titleColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          GestureDetector(
                            onTap: _showContentsSheet,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Chapter ${_currentPage + 1} of ${_pages.length}',
                                  style: GoogleFonts.nunito(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: const Color(0xFF7C3AED),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: Color(0xFF7C3AED),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
  
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            _isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                            color: const Color(0xFF7C3AED),
                            size: 26,
                          ),
                          onPressed: () {
                            setState(() {
                              _isBookmarked = !_isBookmarked;
                            });
                            if (_isBookmarked) {
                              CustomToast.showSuccess(context, 'Story Bookmarked! 🔖');
                            } else {
                              CustomToast.showInfo(context, 'Bookmark removed.');
                            }
                          },
                        ),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: _showThemeSheet,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            child: Text(
                              'Aa',
                              style: GoogleFonts.merriweather(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF7C3AED),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            // 2. Story Card Page (Horizontal Swipe Pager)
            Expanded(
              child: PageView.builder(
                physics: const BouncingScrollPhysics(),
                controller: _pageController,
                itemCount: _pages.length,
                onPageChanged: (page) {
                  setState(() {
                    _currentPage = page;
                  });
                },
                itemBuilder: (context, index) {
                  final activeText = _pages[index];
                  final isLastPage = index == _pages.length - 1;
                  final isMidnight = _selectedTheme == 'Midnight';

                  Widget buildCardContent() {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Story Text Area (scrollable internally)
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(28.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Chapter ${index + 1}: The Mysterious Path',
                                  style: GoogleFonts.baloo2(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    color: _titleColor,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                _buildRichText(activeText, widget.childName ?? ''),
                                
                                // Branches/Choices (shows up on the last page of current branch)
                                if (isLastPage && selectedContinuation == null && widget.choices.isNotEmpty) ...[
                                  const SizedBox(height: 28),
                                  Text(
                                    'What happens next?',
                                    style: GoogleFonts.baloo2(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: isMidnight ? const Color(0xFFEC4899) : _titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  ...widget.choices.map((choice) => Padding(
                                    padding: const EdgeInsets.only(bottom: 14.0),
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: BouncyButton(
                                        onTap: () {
                                          final continuationData = choice['continuation'] ?? choice['continuation_pages'];
                                          String continuationText = '';
                                          if (continuationData is String) {
                                            continuationText = continuationData;
                                          } else if (continuationData is List) {
                                            continuationText = List<String>.from(continuationData).join(' ');
                                          }

                                          if (continuationText.isNotEmpty) {
                                            final newPages = _parseTextTo2SentencePages(continuationText);
                                            setState(() {
                                              _pages.addAll(newPages);
                                              selectedContinuation = continuationText;
                                            });
                                            Future.delayed(const Duration(milliseconds: 100), () {
                                              _pageController.nextPage(
                                                duration: const Duration(milliseconds: 600),
                                                curve: Curves.easeInOutQuad,
                                              );
                                            });
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                                          decoration: BoxDecoration(
                                            gradient: _getChoiceGradient(),
                                            borderRadius: BorderRadius.circular(24),
                                            border: Border.all(
                                              color: Colors.white.withOpacity(0.35),
                                              width: 1.5,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: _getChoiceShadowColor().withOpacity(0.3),
                                                blurRadius: 12,
                                                offset: const Offset(0, 4),
                                              )
                                            ],
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 18),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  choice['option_text'] ?? 'Make Choice',
                                                  textAlign: TextAlign.center,
                                                  style: GoogleFonts.nunito(
                                                    fontSize: 16, 
                                                    fontWeight: FontWeight.bold, 
                                                    color: Colors.white,
                                                    height: 1.2,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  )),
                                ],
                              ],
                            ),
                          ),
                        ),
                        
                        Container(
                          height: 1,
                          color: _dividerColor,
                        ),

                        // Card Navigation controls embedded inside Card bottom
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              // Previous Button
                              GestureDetector(
                                onTap: () {
                                  if (_currentPage > 0) {
                                    _pageController.previousPage(
                                      duration: const Duration(milliseconds: 400),
                                      curve: Curves.easeInOut,
                                    );
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: _currentPage == 0 
                                        ? ((_selectedTheme == 'Dark' || _selectedTheme == 'Midnight') 
                                            ? Colors.white.withOpacity(0.05) 
                                            : Colors.grey.shade100)
                                        : const Color(0xFFF3E8FF),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        size: 14,
                                        color: _currentPage == 0 ? Colors.grey : const Color(0xFF7C3AED),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Previous',
                                        style: GoogleFonts.nunito(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: _currentPage == 0 ? Colors.grey : const Color(0xFF7C3AED),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // 1 / 12 counter style
                              Text(
                                '${_currentPage + 1} / ${_pages.length}',
                                style: GoogleFonts.baloo2(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: const Color(0xFF7C3AED),
                                ),
                              ),

                              // Next Button
                              GestureDetector(
                                onTap: () {
                                  if (_currentPage < _pages.length - 1) {
                                    _pageController.nextPage(
                                      duration: const Duration(milliseconds: 400),
                                      curve: Curves.easeInOut,
                                    );
                                  } else {
                                    Navigator.pop(context);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF7C3AED),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        _currentPage == _pages.length - 1 ? 'Finish' : 'Next',
                                        style: GoogleFonts.nunito(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.arrow_forward_ios_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }

                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                      child: Container(
                        decoration: BoxDecoration(
                          color: _cardBgColor,
                          borderRadius: BorderRadius.circular(32),
                          boxShadow: [
                            BoxShadow(
                              color: isMidnight 
                                  ? const Color(0xFFEC4899).withOpacity(0.12) 
                                  : Colors.black.withOpacity(0.04),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            )
                          ],
                          border: Border.all(
                            color: isMidnight 
                                ? const Color(0xFFEC4899).withOpacity(0.3) 
                                : _dividerColor, 
                            width: 1.5
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(30),
                          child: isMidnight
                              ? BackdropFilter(
                                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                                  child: Container(
                                    color: _cardBgColor,
                                    child: buildCardContent(),
                                  ),
                                )
                              : buildCardContent(),
                        ),
                      ),
                    ),
                  ).animate().fade(duration: 300.ms).scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1), curve: Curves.easeOutBack);
                },
              ),
            ),

            // 3. Bottom Action Shelf Navigation Bar (Precisely matching the mock image)
            Container(
              margin: const EdgeInsets.only(left: 20, right: 20, bottom: 20, top: 8),
              decoration: BoxDecoration(
                color: (_selectedTheme == 'Dark' || _selectedTheme == 'Midnight')
                    ? const Color(0xFF1E293B).withOpacity(0.7)
                    : Colors.white.withOpacity(0.85),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  )
                ],
                border: Border.all(
                  color: isMidnight
                      ? const Color(0xFFEC4899).withOpacity(0.2)
                      : _dividerColor,
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                    child: Row(
                      children: [
                        _buildBottomAction(
                          icon: Icons.list_rounded,
                          label: 'Contents',
                          onTap: _showContentsSheet,
                        ),
                        _buildBottomDivider(),
                        _buildBottomAction(
                          icon: Icons.palette_rounded,
                          label: 'Theme',
                          onTap: _showThemeSheet,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
}
