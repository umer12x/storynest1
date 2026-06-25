import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'story_view_screen.dart';
import '../widgets/bouncy_animations.dart';
import '../utils/api_config.dart';

class StoryPromptScreen extends StatefulWidget {
  final Map<String, dynamic> childData;

  const StoryPromptScreen({super.key, required this.childData});

  @override
  State<StoryPromptScreen> createState() => _StoryPromptScreenState();
}

class _StoryPromptScreenState extends State<StoryPromptScreen> {
  final TextEditingController _promptController = TextEditingController();
  bool _isGenerating = false;

  final List<String> _promptIdeas = [
    "A brave knight finding a lost dragon",
    "A spaceship that runs on ice cream",
    "A magical forest where trees sing",
    "A detective puppy solving a mystery"
  ];

  Future<void> _generateStory() async {
    if (_promptController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please enter a story idea!', style: GoogleFonts.baloo2(fontSize: 18, fontWeight: FontWeight.bold)),
          backgroundColor: Colors.orange,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _isGenerating = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception("User not logged in");

      final requestBody = {
        "prompt": _promptController.text.trim(),
        "child_age": widget.childData['age'] ?? 5,
        "gender": widget.childData['gender'] ?? 'boy',
        "favorite_theme": widget.childData['favorite_theme'] ?? 'magic',
        "reading_level": widget.childData['reading_level'] ?? 'Beginner',
        "child_id": widget.childData['id'].toString(),
        "parent_id": user.id,
      };

      // Call the FastAPI backend
      final response = await http.post(
        Uri.parse(ApiConfig.storyGenerateUrl),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        if (mounted) {
          setState(() { _isGenerating = false; });
          Navigator.push(
            context,
            BouncyPageRoute(
              page: StoryViewScreen(
                title: data['title'] ?? 'A New Adventure',
                introductionPages: List<String>.from(data['introduction_pages'] ?? []),
                choices: List<Map<String, dynamic>>.from(data['choices'] ?? []),
                childName: widget.childData['name'],
              ),
            ),
          );
        }
      } else {
        throw Exception("Failed to generate story: ${response.statusCode}");
      }
    } catch (e) {
      if (mounted) {
        setState(() { _isGenerating = false; });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error generating story: $e', style: GoogleFonts.baloo2(fontSize: 16)),
            backgroundColor: Colors.redAccent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16.0, top: 8.0, bottom: 8.0),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
              ),
              child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 14),
            ),
          ),
        ),
        title: Text(
          'New Adventure',
          style: GoogleFonts.baloo2(fontWeight: FontWeight.bold, fontSize: 24, color: Colors.white),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          // 1. Soft Bedtime Night Sky Gradient Background
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF0F172A), // Deep night sky
                  Color(0xFF1E1B4B), // Twilight purple
                  Color(0xFF312E81), // Deep space indigo
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          // Animated stars/sparkles in background
          Positioned(
            top: size.height * 0.04,
            left: size.width * 0.15,
            child: const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 16)
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .fade(duration: 1.5.seconds, begin: 0.2, end: 0.8),
          ),
          Positioned(
            top: size.height * 0.08,
            right: size.width * 0.1,
            child: const Icon(Icons.star_rounded, color: Color(0xFFA78BFA), size: 18)
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .fade(duration: 2.seconds, begin: 0.3, end: 0.9),
          ),

          // 2. Overlay container and interactive elements
          SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Container(
                        margin: const EdgeInsets.only(top: 16),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.06),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(40),
                            topRight: Radius.circular(40),
                          ),
                          border: Border.all(color: Colors.white.withOpacity(0.12), width: 1.5),
                        ),
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Header Magic Wand Icon
                              const Center(
                                child: Text('🪄', style: TextStyle(fontSize: 56)),
                              ).animate(onPlay: (c) => c.repeat(reverse: true))
                               .moveY(begin: -5, end: 5, duration: 2.seconds)
                               .rotate(begin: -0.05, end: 0.05, duration: 3.seconds),
                              
                              const SizedBox(height: 16),
                              
                              Text(
                                'What should we write about today?',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.baloo2(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.2,
                                ),
                              ).animate().fade().slideY(begin: 0.2),

                              const SizedBox(height: 8),

                              Text(
                                'I will make sure it is perfect for a ${widget.childData['age']} year old ${widget.childData['gender']} who loves ${widget.childData['favorite_theme'] ?? "magic"}!',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.nunito(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withOpacity(0.7),
                                ),
                              ).animate().fade(delay: 200.ms),

                              const SizedBox(height: 28),

                              // Text Field Card Container
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.3), width: 2),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF7C3AED).withOpacity(0.1),
                                      blurRadius: 15,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: TextField(
                                  controller: _promptController,
                                  maxLines: 4,
                                  maxLength: 150,
                                  style: GoogleFonts.nunito(
                                    fontSize: 16, 
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Enter a fun story idea here...',
                                    hintStyle: GoogleFonts.nunito(color: Colors.white.withOpacity(0.35)),
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.all(20),
                                    counterStyle: GoogleFonts.nunito(fontWeight: FontWeight.bold, color: Colors.white60),
                                  ),
                                ),
                              ).animate().fade(delay: 400.ms).scale(curve: Curves.easeOutBack),

                              const SizedBox(height: 28),

                              // Suggestion Chips
                              Text(
                                'Need an idea?',
                                style: GoogleFonts.baloo2(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ).animate().fade(delay: 600.ms),
                              
                              const SizedBox(height: 12),
                              
                              Wrap(
                                spacing: 8,
                                runSpacing: 10,
                                children: _promptIdeas.map((idea) {
                                  return ActionChip(
                                    label: Text(
                                      idea, 
                                      style: GoogleFonts.nunito(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        fontSize: 13,
                                      ),
                                    ),
                                    backgroundColor: Colors.white.withOpacity(0.05),
                                    side: BorderSide(color: Colors.white.withOpacity(0.12)),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                    onPressed: () {
                                      setState(() {
                                        _promptController.text = idea;
                                      });
                                    },
                                  );
                                }).toList(),
                              ).animate().fade(delay: 700.ms).slideY(begin: 0.1),

                              const SizedBox(height: 36),

                              // Bouncy Create Story Button
                              BouncyButton(
                                onTap: _isGenerating ? null : _generateStory,
                                child: Container(
                                  height: 58,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF7C3AED),
                                    borderRadius: BorderRadius.circular(24),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF7C3AED).withOpacity(0.3),
                                        blurRadius: 12,
                                        offset: const Offset(0, 6),
                                      )
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: _isGenerating
                                      ? Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const SizedBox(
                                              width: 24,
                                              height: 24,
                                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                                            ),
                                            const SizedBox(width: 16),
                                            Text(
                                              'Writing Magic...',
                                              style: GoogleFonts.baloo2(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                                            ),
                                          ],
                                        )
                                      : Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const Icon(Icons.auto_awesome, color: Colors.white, size: 24),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Create Story!',
                                              style: GoogleFonts.baloo2(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                                            ),
                                          ],
                                        ),
                                ),
                              ).animate().fade(delay: 800.ms),
                                  
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
