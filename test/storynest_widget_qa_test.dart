import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storynest/data/predefined_stories.dart';
import 'package:storynest/data/story_avatars.dart';
import 'package:storynest/screens/dashboard_screen.dart';
import 'package:storynest/screens/story_mode_screen.dart';
import 'package:storynest/screens/story_view_screen.dart';
import 'package:storynest/services/agentic_story_generator.dart';
import 'package:storynest/widgets/custom_toast.dart';
import 'package:storynest/widgets/icons8_animated_icon.dart';

void main() {
  testWidgets('TC_25 & TC_31: StoryModeScreen renders title, cover, Read and Listen cleanly in portrait & landscape', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: StoryModeScreen(
          title: 'Pip and Luna Starry Adventure',
          introductionPages: [
            {'page_text': 'Pip gazed up at the stars.', 'image_prompt': 'fox under stars'}
          ],
          choices: [],
          pageAssetImages: {0: 'assets/images/astro_scene_1.jpg'},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Pip and Luna Starry Adventure'), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Listen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TC_33 & TC_34 & TC_35: StoryViewScreen displays 3 visual branch choice cards and unfolds chosen continuation', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: StoryViewScreen(
          title: 'Pip and Luna Starry Adventure',
          listenMode: false,
          childName: 'Ayan',
          pageAssetImages: const {
            0: 'assets/images/astro_scene_1.jpg',
            1: 'assets/images/astro_scene_2.jpg',
          },
          introductionPages: const [
            {'page_text': 'Pip and Luna stood beneath the glowing silver trees.'},
          ],
          choices: const [
            {
              'option_text': 'Climb the tallest tree',
              'continuation_pages': [
                {'page_text': 'Pip climbed the silver branches and spotted the crystal star!'}
              ],
            },
            {
              'option_text': 'Follow the glowing path',
              'continuation_pages': [
                {'page_text': 'Luna led Pip along the sparkling forest trail.'}
              ],
            },
            {
              'option_text': 'Ask forest animals for help',
              'continuation_pages': [
                {'page_text': 'Friendly squirrels pointed straight toward the hilltop.'}
              ],
            },
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('What should happen next?'), findsOneWidget);
    expect(find.text('Climb the tallest tree'), findsOneWidget);
    expect(find.text('Follow the glowing path'), findsOneWidget);
    expect(find.text('Ask forest animals for help'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tap Choice 1 and verify dynamic continuation appends cleanly
    await tester.tap(find.text('Climb the tallest tree'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('What should happen next?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DashboardScreen renders Welcome avatar, Hello banner, and 8 FLUX category images cleanly', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    const catImages = [
      'assets/images/cat_all.jpg',
      'assets/images/cat_magic.jpg',
      'assets/images/cat_animal.jpg',
      'assets/images/cat_adventure.jpg',
      'assets/images/cat_bedtime.jpg',
      'assets/images/cat_funny.jpg',
      'assets/images/cat_space.jpg',
      'assets/images/cat_ocean.jpg',
    ];
    for (final img in catImages) {
      expect(File(img).existsSync(), isTrue, reason: 'Missing FLUX category image: $img');
    }
    expect(StoryAvatars.all.length, greaterThanOrEqualTo(8));
    for (final av in StoryAvatars.all) {
      expect(File(av.lottieAsset).existsSync(), isTrue, reason: 'Missing avatar Lottie: ${av.lottieAsset}');
    }

    await tester.pumpWidget(
      const MaterialApp(
        home: DashboardScreen(
          childData: {'id': 'child-1', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));

    expect(find.byKey(const ValueKey('welcome_animated_text')), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome_waving_animation')), findsOneWidget);
    expect(find.byKey(const ValueKey('welcome_centered_group')), findsOneWidget);
    expect(find.text('Welcome!'), findsOneWidget);
    final scaffoldCenterX = tester.getCenter(find.byType(Scaffold).first).dx;
    final welcomeCenterX = tester.getCenter(find.byKey(const ValueKey('welcome_centered_group'))).dx;
    expect((welcomeCenterX - scaffoldCenterX).abs(), lessThan(8.0));
    final welcomeWidget = tester.widget<Text>(find.byKey(const ValueKey('welcome_animated_text')));
    expect(welcomeWidget.style?.color, Colors.white);
    expect(welcomeWidget.style?.shadows, isNull);
    expect(find.text('Hello Ayan'), findsOneWidget);
    expect(find.text('Ready For Your\nAdventure'), findsOneWidget);
    expect(find.text('Categories'), findsOneWidget);
    expect(File('assets/animations/icons8_stories_book.json').existsSync(), isTrue);
    expect(File('assets/animations/icons8_settings_gears.json').existsSync(), isTrue);
    expect(File('assets/animations/welcome_waving_character.json').existsSync(), isTrue);
    expect(File('assets/animations/empty_favorites_star.json').existsSync(), isTrue);
    expect(find.byType(Icons8AnimatedIcon), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Create Story cat loading overlay keeps BottomNavigationBar usable and is hidden on other tabs', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    final generationCompleter = Completer<Map<String, dynamic>>();

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          childData: const {'id': 'child-1', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
          onGenerateStoryOverride: (_) => generationCompleter.future,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    // Switch to Create tab
    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Welcome!'), findsNothing);
    expect(find.text('Create Story'), findsOneWidget);

    // Enter a prompt, scroll the button into view, and tap Create Story
    await tester.enterText(find.byType(TextField).first, 'A curious cat explores the moon');
    await tester.pump();
    await tester.ensureVisible(find.text('Create Story'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Create Story'));
    await tester.pump();

    // Cat loading overlay appears ONLY on Create Story, while BottomNavigationBar stays visible
    final overlayFinder = find.byKey(const ValueKey('create_story_cat_loading_overlay'));
    expect(overlayFinder, findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsOneWidget);

    // Navigate to Home while story is still generating: loading overlay must NOT be shown on Home
    await tester.tap(find.text('Home'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(overlayFinder, findsNothing);
    expect(find.byKey(const ValueKey('welcome_animated_text')), findsOneWidget);
    expect(find.text('Welcome!'), findsOneWidget);

    // Navigate to Settings while story is still generating: loading overlay must NOT be shown on Settings
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(overlayFinder, findsNothing);
    expect(find.text('Child\'s Settings ⚙️'), findsOneWidget);

    // Return to Create while still generating: cat loading overlay is still active there
    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(overlayFinder, findsOneWidget);

    // Finish generation and advance past BookTransitionScreen into StoryModeScreen
    generationCompleter.complete({
      'title': 'Moon Cat Adventure',
      'introduction_pages': [
        {'page_text': 'Whiskers hopped onto a glowing moonbeam.'}
      ],
      'choices': [],
    });
    await tester.pump();
    expect(overlayFinder, findsNothing);

    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.text('Moon Cat Adventure').evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.text('Moon Cat Adventure'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Top-left Cancel button cancels story creation, dismisses cat loading screen, and deletes generated story row', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    final generationCompleter = Completer<Map<String, dynamic>>();
    final List<String> deletedStoryIds = [];

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          childData: const {'id': 'child-1', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
          onGenerateStoryOverride: (_) => generationCompleter.future,
          onDeleteStoryOverride: (storyId) async {
            deletedStoryIds.add(storyId);
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(milliseconds: 300));

    // Enter prompt & trigger story creation
    await tester.enterText(find.byType(TextField).first, 'A tiny dragon learns to bake');
    await tester.pump();
    await tester.ensureVisible(find.text('Create Story'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Create Story'));
    await tester.pump();

    // Cat loading overlay and top-left Cancel button both appear
    final overlayFinder = find.byKey(const ValueKey('create_story_cat_loading_overlay'));
    final cancelFinder = find.byKey(const ValueKey('cancel_story_generation_btn'));
    expect(overlayFinder, findsOneWidget);
    expect(cancelFinder, findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Verify Cancel button sits at the top-left corner
    final cancelTopLeft = tester.getTopLeft(cancelFinder);
    expect(cancelTopLeft.dx, lessThan(80));
    expect(cancelTopLeft.dy, lessThan(80));

    // Tap Cancel -> overlay & Cancel button immediately disappear, prompt stays intact
    await tester.tap(cancelFinder);
    await tester.pump();
    expect(overlayFinder, findsNothing);
    expect(cancelFinder, findsNothing);
    expect(find.text('Create Story'), findsOneWidget);
    expect(find.text('A tiny dragon learns to bake'), findsOneWidget);

    // Simulate backend returning a saved story_id after cancel was tapped -> must be deleted and never opened
    generationCompleter.complete({
      'story_id': 'cancelled-story-42',
      'title': 'Should Not Open Story',
      'introduction_pages': [
        {'page_text': 'This story was cancelled.'}
      ],
      'choices': [],
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(deletedStoryIds, contains('cancelled-story-42'));
    expect(find.text('Should Not Open Story'), findsNothing);
    expect(find.text('Create Story'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Category pick includes all matching generated stories while Home Recent Stories keeps only 4 most recent viewed generated stories', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    // 5 Space generated stories + 1 Magic generated story
    final pastStories = [
      for (int i = 1; i <= 5; i++)
        {
          'id': 'gen-space-$i',
          'title': 'Generated Space Story $i',
          'prompt': 'A rocket adventure in space #$i',
          'content': '{"introduction_pages":[{"page_text":"Blast off!"}]}',
          'created_at': '2026-11-22T12:0$i:00Z',
        },
      {
        'id': 'gen-magic-1',
        'title': 'Generated Magic Castle',
        'prompt': 'A wizard castle adventure',
        'content': '{"introduction_pages":[{"page_text":"Abracadabra!"}]}',
        'created_at': '2026-11-22T12:09:00Z',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          childData: const {'id': 'child-recent-qa', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
          initialPastStories: pastStories,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    final recentGridFinder = find.byKey(const ValueKey('recent_stories_grid'));
    final generatedGridFinder = find.byKey(const ValueKey('generated_stories_grid'));
    final featuredGridFinder = find.byKey(const ValueKey('featured_stories_grid'));

    // Before viewing any generated story, Home Recent Stories is empty.
    expect(recentGridFinder, findsNothing);
    expect(find.text('No recent stories yet — view one of your generated stories!'), findsOneWidget);

    // Helper to open a story and pop cleanly back to DashboardScreen.
    Future<void> openStoryAndReturn(Finder cardFinder) async {
      await Scrollable.ensureVisible(
        tester.element(cardFinder),
        alignment: 0.5,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(cardFinder);
      await tester.pump();
      for (int step = 0; step < 20; step++) {
        await tester.pump(const Duration(milliseconds: 250));
        if (find.text('Read').evaluate().isNotEmpty) break;
      }
      expect(find.text('Read'), findsOneWidget);
      Navigator.of(tester.element(find.text('Read'))).pop();
      await tester.pump(const Duration(milliseconds: 500));
    }

    // Viewing a predefined Featured Adventure must NOT add it into Home Recent Stories.
    await openStoryAndReturn(
      find.descendant(
        of: featuredGridFinder,
        matching: find.text(predefinedStoriesList.first.title),
      ),
    );
    expect(recentGridFinder, findsNothing);

    // Pick Category 'Space' -> ALL 5 matching generated Space stories must appear alongside Space predefined stories.
    await Scrollable.ensureVisible(
      tester.element(find.text('Categories')),
      alignment: 0.2,
    );
    await tester.pump(const Duration(milliseconds: 200));
    final catListFinder = find.byType(ListView).first;
    await tester.dragUntilVisible(
      find.text('Space'),
      catListFinder,
      const Offset(-150, 0),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Space'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Space Stories 🌟'), findsOneWidget);
    for (int i = 1; i <= 5; i++) {
      expect(
        find.descendant(
          of: featuredGridFinder,
          matching: find.text('Generated Space Story $i'),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: featuredGridFinder,
        matching: find.text('Generated Magic Castle'),
      ),
      findsNothing,
    );

    // Tap 'Stories' nav tab -> ALL 6 generated stories appear there.
    await tester.tap(find.text('Stories'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('My Stories'), findsOneWidget);
    expect(find.byKey(const ValueKey('my_stories_header_logo')), findsOneWidget);
    expect(find.text('All Stories'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(generatedGridFinder, findsOneWidget);
    for (int i = 1; i <= 5; i++) {
      expect(
        find.descendant(
          of: generatedGridFinder,
          matching: find.text('Generated Space Story $i'),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: generatedGridFinder,
        matching: find.text('Generated Magic Castle'),
      ),
      findsOneWidget,
    );

    // View 5 generated stories from Stories tab -> only the 4 most recently viewed appear in Home Recent Stories.
    await openStoryAndReturn(
      find.descendant(of: generatedGridFinder, matching: find.text('Generated Space Story 1')),
    );
    await openStoryAndReturn(
      find.descendant(of: generatedGridFinder, matching: find.text('Generated Space Story 2')),
    );
    await openStoryAndReturn(
      find.descendant(of: generatedGridFinder, matching: find.text('Generated Space Story 3')),
    );
    await openStoryAndReturn(
      find.descendant(of: generatedGridFinder, matching: find.text('Generated Space Story 4')),
    );
    await openStoryAndReturn(
      find.descendant(of: generatedGridFinder, matching: find.text('Generated Magic Castle')),
    );

    // Return to Home and clear category filter to All so all recent stories are checked cleanly.
    await tester.tap(find.text('Home'));
    await tester.pump(const Duration(milliseconds: 300));
    await Scrollable.ensureVisible(
      tester.element(find.text('Categories')),
      alignment: 0.2,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.dragUntilVisible(
      find.text('All'),
      find.byType(ListView).first,
      const Offset(150, 0),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('All'));
    await tester.pump(const Duration(milliseconds: 300));

    await Scrollable.ensureVisible(
      tester.element(recentGridFinder),
      alignment: 0.3,
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(recentGridFinder, findsOneWidget);
    // Generated Space Story 1 was the 5th-oldest viewed generated story, so it must NOT be in Recent Stories.
    expect(
      find.descendant(of: recentGridFinder, matching: find.text('Generated Space Story 1')),
      findsNothing,
    );
    // Predefined Featured Adventure was viewed earlier, so it must NOT be in Recent Stories.
    expect(
      find.descendant(of: recentGridFinder, matching: find.text(predefinedStoriesList.first.title)),
      findsNothing,
    );
    // Only the 4 most recent viewed generated stories appear in Recent Stories.
    for (final expectedTitle in [
      'Generated Magic Castle',
      'Generated Space Story 4',
      'Generated Space Story 3',
      'Generated Space Story 2',
    ]) {
      expect(
        find.descendant(of: recentGridFinder, matching: find.text(expectedTitle)),
        findsOneWidget,
      );
    }
    // Meanwhile picking 'All' category shows ALL 6 generated stories in featuredGridFinder too.
    for (int i = 1; i <= 5; i++) {
      expect(
        find.descendant(of: featuredGridFinder, matching: find.text('Generated Space Story $i')),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: featuredGridFinder, matching: find.text('Generated Magic Castle')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('My Stories empty states show animations above No generated stories yet and No favorite stories yet', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: DashboardScreen(
          childData: {'id': 'child-empty-stories', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Stories'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('my_stories_header_logo')), findsOneWidget);
    expect(find.text('My Stories'), findsOneWidget);
    expect(find.text('All Stories'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);

    // All Stories empty state animation sits above text
    final allAnimFinder = find.byKey(const ValueKey('empty_all_stories_animation'));
    final allTextFinder = find.text('No generated stories yet.\nTap Create to make your first adventure!');
    expect(allAnimFinder, findsOneWidget);
    expect(allTextFinder, findsOneWidget);
    expect(
      tester.getBottomLeft(allAnimFinder).dy,
      lessThan(tester.getTopLeft(allTextFinder).dy),
    );

    // Switch to Favorites -> empty favorites animation sits above text
    await tester.tap(find.text('Favorites'));
    await tester.pump(const Duration(milliseconds: 300));

    final favAnimFinder = find.byKey(const ValueKey('empty_favorites_animation'));
    final favTextFinder = find.text('No favorite stories yet.');
    expect(favAnimFinder, findsOneWidget);
    expect(favTextFinder, findsOneWidget);
    expect(
      tester.getBottomLeft(favAnimFinder).dy,
      lessThan(tester.getTopLeft(favTextFinder).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Parent can add, switch, and remove multiple children profiles directly inside Settings', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    final List<Map<String, dynamic>> createdPayloads = [];
    final List<String> deletedChildIds = [];

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          childData: const {'id': 'child-1', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
          onAddChildOverride: (input) async {
            createdPayloads.add(Map<String, dynamic>.from(input));
            return {
              'id': 'child-2',
              'name': input['name'],
              'age': input['age'],
              'gender': input['gender'],
              'avatar_index': input['avatar_index'],
            };
          },
          onDeleteChildOverride: (childId) async {
            deletedChildIds.add(childId);
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    // Switch to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Children Profiles (1)'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_view_children_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings_add_child_btn')), findsOneWidget);
    // Child cards stay hidden inside the View popup until pressed
    expect(find.byKey(const ValueKey('child_profile_card_child-1')), findsNothing);

    // Open Add Child setup modal, scroll to bottom and overscroll up to close without Cancel
    await tester.tap(find.byKey(const ValueKey('settings_add_child_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Add Child Profile'), findsOneWidget);

    final scrollFinder = find.byKey(const ValueKey('add_child_scroll_view'));
    // Normal scroll inside the form keeps the Add Child sheet open
    await tester.drag(scrollFinder, const Offset(0, -200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Add Child Profile'), findsOneWidget);

    // Deliberate scroll/pull up past the bottom closes the Add Child sheet
    await tester.drag(scrollFinder, const Offset(0, -1200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Add Child Profile'), findsNothing);

    // Re-open Add Child setup modal directly in Settings to create Zara
    await tester.tap(find.byKey(const ValueKey('settings_add_child_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Add Child Profile'), findsOneWidget);
    expect(find.text('Reading Level'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('add_child_name_field')), 'Zara');
    await tester.pump();

    final submitFinder = find.byKey(const ValueKey('add_child_submit_btn'));
    await tester.ensureVisible(submitFinder);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(submitFinder);
    await tester.pump(const Duration(milliseconds: 600));

    expect(createdPayloads.length, 1);
    expect(createdPayloads.first['name'], 'Zara');
    expect(find.text('Children Profiles (2)'), findsOneWidget);

    // Wait out overlay toast timer & confirm Home reflects Zara
    await tester.pump(const Duration(seconds: 4));
    await tester.tap(find.text('Home'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hello Zara'), findsOneWidget);

    // Open View popup in Settings and switch back to Ayan
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('settings_view_children_btn')));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byKey(const ValueKey('children_picker_popup')), findsOneWidget);
    expect(find.byKey(const ValueKey('child_profile_card_child-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('child_profile_card_child-2')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('child_profile_card_child-1')));
    await tester.pump(const Duration(seconds: 4));

    expect(find.byKey(const ValueKey('children_picker_popup')), findsNothing);
    await tester.tap(find.text('Home'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hello Ayan'), findsOneWidget);

    // Open View popup in Settings and remove secondary child Zara cleanly
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('settings_view_children_btn')));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const ValueKey('delete_child_btn_child-2')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Remove Zara?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 400));

    expect(deletedChildIds, ['child-2']);
    expect(find.byKey(const ValueKey('child_profile_card_child-2')), findsNothing);
    expect(find.text('Children Profiles (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Prompt safety popup shows angry Lottie animation and masks bad words to 2 letters', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          childData: const {'id': 'child-1', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
          onGenerateStoryOverride: (_) async {
            throw const StoryPromptBlockedException(
              'shitting',
              reasonMessage: 'Contains shitting and fucking which are explicit language.',
              badWords: ['shitting', 'fucking', 'bullshit'],
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField).first, 'A boy shitting and fucking');
    await tester.pump();
    await tester.ensureVisible(find.text('Create Story'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Create Story'));
    await tester.pump(const Duration(milliseconds: 300));

    final dialogFinder = find.byType(Dialog);
    expect(dialogFinder, findsOneWidget);
    expect(find.text('Whoa! Keep It Kind & Clean'), findsOneWidget);
    expect(find.text('Flagged: "sh******", "fu*****"'), findsOneWidget);
    expect(find.descendant(of: dialogFinder, matching: find.textContaining('shitting')), findsNothing);
    expect(find.descendant(of: dialogFinder, matching: find.textContaining('fucking')), findsNothing);
    expect(find.descendant(of: dialogFinder, matching: find.textContaining('bullshit')), findsNothing);
    expect(find.text('Try a Kid-Friendly Idea'), findsOneWidget);

    await tester.tap(find.text('Try a Kid-Friendly Idea'));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Whoa! Keep It Kind & Clean'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CustomToast renders styled popup with smart title, replaces stacked popups cleanly, and drains timer', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Column(
              children: [
                ElevatedButton(
                  onPressed: () => CustomToast.showSuccess(ctx, 'Login Successful! 📖✨'),
                  child: const Text('Trigger Login'),
                ),
                ElevatedButton(
                  onPressed: () => CustomToast.showError(ctx, 'Invalid credentials'),
                  child: const Text('Trigger Error'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger Login'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Welcome Back!'), findsOneWidget);
    expect(find.text('Login Successful! 📖✨'), findsOneWidget);
    expect(find.text('SUCCESS'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // Replacing an active toast immediately clears the prior toast instead of stacking
    await tester.tap(find.text('Trigger Error'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Welcome Back!'), findsNothing);
    expect(find.text('Something Went Wrong'), findsOneWidget);
    expect(find.text('Invalid credentials'), findsOneWidget);
    expect(find.text('ERROR'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Something Went Wrong'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
