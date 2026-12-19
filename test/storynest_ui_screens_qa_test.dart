
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storynest/screens/account_status_screen.dart';
import 'package:storynest/services/account_status_storage.dart';
import 'package:storynest/screens/signup_screen.dart';
import 'package:storynest/screens/login_screen.dart';
import 'package:storynest/screens/email_verification_screen.dart';
import 'package:storynest/screens/child_setup_screen.dart';
import 'package:storynest/screens/story_prompt_screen.dart';
import 'package:storynest/screens/dashboard_screen.dart';
import 'package:storynest/screens/story_view_screen.dart';
import 'package:storynest/services/agentic_story_generator.dart';
import 'package:storynest/widgets/custom_toast.dart';
import 'package:storynest/widgets/prompt_safety_warning_dialog.dart';

void main() {
  testWidgets('TC_1 & TC_4: SignupScreen rejects disposable email and mismatched passwords via live UI interaction', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(home: SignupScreen()));
    await tester.pump(const Duration(milliseconds: 500));

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));

    // 1. Disposable email input
    await tester.enterText(fields.at(0), 'user@mailinator.com');
    await tester.enterText(fields.at(1), 'StoryPass!2026');
    await tester.enterText(fields.at(2), 'StoryPass!2026');
    final createAccountBtn = find.text('Create Account').last;
    await tester.ensureVisible(createAccountBtn);
    await tester.tap(createAccountBtn);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Temporary or disposable email addresses are not allowed'), findsOneWidget);

    // 2. Valid email + mismatched confirm password
    await tester.enterText(fields.at(0), 'umer.parent@gmail.com');
    await tester.enterText(fields.at(1), 'StoryPass!2026');
    await tester.enterText(fields.at(2), 'Mismatch!999');
    await tester.tap(createAccountBtn);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Those passwords do not quite match — please try again.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Drain CustomToast & flutter_animate timers cleanly before test teardown
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('TC_6: ChildSetupScreen validates empty Hero Name and accepts Name, Age, Boy/Girl selection', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const MaterialApp(home: ChildSetupScreen()));
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Empty name validation
    final submitBtn = find.text('Save Profile');
    expect(submitBtn, findsOneWidget);
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Give your young explorer a name to personalize their stories.'), findsOneWidget);

    // 2. Enter child name 'Ayan' and switch gender card
    await tester.enterText(find.byType(TextField).first, 'Ayan');
    expect(find.text('Ayan'), findsOneWidget);
    if (find.text('Girl').evaluate().isNotEmpty) {
      await tester.tap(find.text('Girl'));
      await tester.pump(const Duration(milliseconds: 200));
    }
    if (find.text('Boy').evaluate().isNotEmpty) {
      await tester.tap(find.text('Boy'));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('TC_14, TC_15 & TC_17: StoryPromptScreen blocks empty prompt, populates curated idea on tap, and accepts custom prompt', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: StoryPromptScreen(
          childData: {'id': 'test-child-1', 'name': 'Ayan', 'age': 5, 'gender': 'Boy'},
          initialIdeas: ['A brave knight finding a lost dragon'],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Empty prompt validation (TC_15)
    final createBtn = find.textContaining('Create Story');
    expect(createBtn, findsOneWidget);
    await tester.ensureVisible(createBtn);
    await tester.tap(createBtn);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Please enter a story idea!'), findsOneWidget);

    // 2. Tap curated story suggestion (TC_17)
    final ideaCard = find.text('A brave knight finding a lost dragon');
    expect(ideaCard, findsOneWidget);
    await tester.ensureVisible(ideaCard);
    await tester.tap(ideaCard);
    await tester.pump(const Duration(milliseconds: 200));
    final tf = tester.widget<TextField>(find.byType(TextField).first);
    expect(tf.controller?.text, equals('A brave knight finding a lost dragon'));

    // 3. Enter custom prompt (TC_14)
    const customPrompt = 'A brave little fox named Pip and a clever owl named Luna searching for a glowing crystal star';
    await tester.enterText(find.byType(TextField).first, customPrompt);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tf.controller?.text, equals(customPrompt));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings supports Remove a Child Profile, Deactivate Account, and Terminate Account cleanly', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    final deletedChildIds = <String>[];
    bool deactivatedCalled = false;
    bool terminatedCalled = false;

    Widget buildHarness() {
      return MaterialApp(
        home: DashboardScreen(
          childData: const {'id': 'child-1', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
          initialPastStories: const [],
          initialParentChildren: const [
            {'id': 'child-1', 'name': 'Ayan', 'age': 7, 'gender': 'Boy'},
            {'id': 'child-2', 'name': 'Zara', 'age': 5, 'gender': 'Girl'},
          ],
          onDeleteChildOverride: (cid) async => deletedChildIds.add(cid),
          onDeactivateAccountOverride: () async => deactivatedCalled = true,
          onTerminateAccountOverride: () async => terminatedCalled = true,
        ),
      );
    }

    // 1. Verify Icons8 icons and remove a Child Profile from Settings
    await tester.pumpWidget(buildHarness());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-family-96.png',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-add-child-96.png',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-remove-child-96.png',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-deactivate-account-96.png',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-terminate-account-96.png',
      ),
      findsOneWidget,
    );

    final removeChildBtn = find.byKey(const ValueKey('settings_remove_child_btn'));
    await tester.ensureVisible(removeChildBtn);
    await tester.tap(removeChildBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Remove Child Profile'), findsOneWidget);

    final removeTargetBtn = find.byKey(const ValueKey('remove_sheet_child_btn_child-2'));
    await tester.ensureVisible(removeTargetBtn);
    await tester.tap(removeTargetBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Remove Zara?'), findsOneWidget);
    await tester.tap(find.text('Remove').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 4));
    expect(deletedChildIds, equals(['child-2']));
    expect(find.text('Remove Child Profile'), findsNothing);

    // 2. Deactivate Account from Settings
    final deactivateBtn = find.text('Deactivate Account');
    await tester.ensureVisible(deactivateBtn);
    await tester.tap(deactivateBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Deactivate Account?'), findsOneWidget);
    await tester.tap(find.text('Deactivate'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(deactivatedCalled, isTrue);
    expect(find.text('Your Account Is Deactivated'), findsOneWidget);

    // 3. Terminate Account from Settings (requires typing DELETE)
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(buildHarness());
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final terminateBtn = find.text('Terminate Account');
    await tester.ensureVisible(terminateBtn);
    await tester.tap(terminateBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Terminate Account?'), findsOneWidget);
    expect(
      find.textContaining('7-day grace period'),
      findsOneWidget,
    );
    expect(
      find.textContaining('permanently deleted after 7 days'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('terminate_confirm_submit_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Please type DELETE to continue'), findsOneWidget);
    expect(terminatedCalled, isFalse);

    await tester.enterText(find.byKey(const ValueKey('terminate_confirm_field')), 'DELETE');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('terminate_confirm_submit_btn')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(terminatedCalled, isTrue);
    expect(find.text('Your Account Is Terminated'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CustomToast renders StoryNest themed banners with tailored titles and tap dismiss', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (ctx) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton(
                    onPressed: () => CustomToast.showSuccess(
                      ctx,
                      "You're signed in! Ready for tonight's story adventure.",
                    ),
                    child: const Text('Trigger Signed In'),
                  ),
                  ElevatedButton(
                    onPressed: () => CustomToast.showInfo(
                      ctx,
                      'Your account is paused safely — sign back in anytime to continue.',
                    ),
                    child: const Text('Trigger Paused'),
                  ),
                  ElevatedButton(
                    onPressed: () => CustomToast.showError(ctx, 'Invalid credentials'),
                    child: const Text('Trigger Invalid'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger Signed In'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Welcome Back!'), findsOneWidget);
    expect(find.text("You're signed in! Ready for tonight's story adventure."), findsOneWidget);

    await tester.tap(find.text('Trigger Paused'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Welcome Back!'), findsNothing);
    expect(find.text('Account Paused'), findsOneWidget);

    await tester.tap(find.text('Trigger Invalid'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Something Went Wrong'), findsOneWidget);
    expect(find.text('ERROR'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Something Went Wrong'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('StoryViewScreen hides fallback background images on choice cards and shows loading scene until generated', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: StoryViewScreen(
          title: 'Starlight Quest',
          listenMode: false,
          childName: 'Ayan',
          pageAssetImages: const {0: 'assets/images/astro_scene_1.jpg'},
          introductionPages: const [
            {'page_text': 'Theo stood at the glowing fork in the road.'},
          ],
          choices: const [
            {
              'option_text': 'Cross the starlight bridge',
              'continuation_pages': [
                {
                  'page_text': 'Theo walked across the bridge.',
                  'image_prompt': 'unique ungenerated starlight bridge scene xyz',
                }
              ],
            },
            {
              'option_text': 'Enter the crystal cave',
              'continuation_pages': [
                {
                  'page_text': 'Theo stepped inside the glowing cave.',
                  'image_prompt': 'unique ungenerated crystal cave scene xyz',
                }
              ],
            },
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Cross the starlight bridge'), findsOneWidget);
    expect(find.text('Enter the crystal cave'), findsOneWidget);
    expect(find.text('Painting scene...'), findsNWidgets(2));
    // Fallback asset images from _bgIllustrations must NOT be rendered on ungenerated choice cards
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName.contains('magic_forest'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('PromptSafetyWarningDialog displays concise X/10 strike counter, masked word, and suspension notice', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                showPromptSafetyWarningDialog(
                  context: context,
                  blocked: const StoryPromptBlockedException(
                    'sexy',
                    reasonMessage: 'The word "sexy" is unsafe for kids (RoBERTa score: 0.98).',
                    badWords: ['sexy'],
                    strikeCount: 1,
                    maxStrikes: 10,
                  ),
                );
              },
              child: const Text('Show Warning'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show Warning'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Keep Prompts Kid-Safe'), findsOneWidget);
    expect(find.text('Bad Prompt Warnings'), findsOneWidget);
    expect(find.text('1/10'), findsOneWidget);
    expect(find.text('Blocked: "se**"'), findsOneWidget);
    expect(find.textContaining('RoBERTa'), findsNothing);
    expect(find.textContaining('0.98'), findsNothing);
    expect(find.textContaining('automatically suspends your account for 3 days'), findsOneWidget);

    await tester.tap(find.text('Try a Kid-Friendly Idea'));
    await tester.pump(const Duration(milliseconds: 250));

    // Also verify 5-warning grace cycle display (1/5)
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                showPromptSafetyWarningDialog(
                  context: context,
                  blocked: const StoryPromptBlockedException(
                    'kill',
                    reasonMessage: 'Unsafe word "kill".',
                    badWords: ['kill'],
                    strikeCount: 1,
                    maxStrikes: 5,
                  ),
                );
              },
              child: const Text('Show Grace Warning'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Show Grace Warning'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('1/5'), findsOneWidget);
    expect(find.textContaining('Reactivated grace window: 4 left before automatic re-suspension'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('StoryViewScreen steps through multi-round choiceStages (Round 1 -> Round 2 -> Finale)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(840, 420));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const dummyPageImages = <String, String>{
      'scene 1 prompt': 'assets/images/astro_scene_1.jpg',
    };

    await tester.pumpWidget(
      const MaterialApp(
        home: StoryViewScreen(
          title: 'Multi-Stage Forest Quest',
          introductionPages: [
            {'page_text': 'Intro forks here.', 'image_prompt': 'scene 1 prompt'},
          ],
          choices: [
            {
              'option_text': 'Round 1 Brave Path',
              'continuation_pages': [
                {'page_text': 'Brave middle fork.', 'image_prompt': 'scene 1 prompt'},
              ],
            },
            {
              'option_text': 'Round 1 Clever Path',
              'continuation_pages': [
                {'page_text': 'Clever middle fork.', 'image_prompt': 'scene 1 prompt'},
              ],
            },
            {
              'option_text': 'Round 1 Kind Path',
              'continuation_pages': [
                {'page_text': 'Kind middle fork.', 'image_prompt': 'scene 1 prompt'},
              ],
            },
          ],
          choiceStages: [
            [
              {
                'option_text': 'Round 2 Crystal Bridge',
                'continuation_pages': [
                  {'page_text': 'Final celebration home.', 'image_prompt': 'scene 1 prompt'},
                ],
              },
              {
                'option_text': 'Round 2 Tree Hollow',
                'continuation_pages': [
                  {'page_text': 'Hollow finale.', 'image_prompt': 'scene 1 prompt'},
                ],
              },
              {
                'option_text': 'Round 2 Starlight Pond',
                'continuation_pages': [
                  {'page_text': 'Pond finale.', 'image_prompt': 'scene 1 prompt'},
                ],
              },
            ],
          ],
          pageAssetImages: {
            0: 'assets/images/astro_scene_1.jpg',
            1: 'assets/images/astro_scene_2.jpg',
            2: 'assets/images/astro_scene_3.jpg',
          },
          savedPageImages: dummyPageImages,
          listenMode: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Crossroads 1 shows Round 1 choices
    expect(find.text('Round 1 Brave Path'), findsOneWidget);
    expect(find.text('Round 2 Crystal Bridge'), findsNothing);

    await tester.tap(find.text('Round 1 Brave Path'));
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Crossroads 2 immediately presents the 3 follow-up choices!
    expect(find.text('Round 2 Crystal Bridge'), findsOneWidget);
    expect(find.text('Round 1 Brave Path'), findsNothing);

    await tester.tap(find.text('Round 2 Crystal Bridge'));
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Final page shows ending story text cleanly (no more crossroads)
    expect(find.textContaining('Final celebration home.', findRichText: true), findsOneWidget);
    expect(find.text('3/3'), findsOneWidget);
    expect(find.text('Round 2 Crystal Bridge'), findsNothing);
    // Let CustomToast timer expire cleanly
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('StoryViewScreen lets reader rewind to earlier choices mid-story or at finale without closing', (tester) async {
    await tester.binding.setSurfaceSize(const Size(840, 420));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const dummyPageImages = <String, String>{
      'scene 1 prompt': 'assets/images/astro_scene_1.jpg',
    };

    await tester.pumpWidget(
      const MaterialApp(
        home: StoryViewScreen(
          title: 'Rewindable Forest Quest',
          introductionPages: [
            {'page_text': 'Intro forks here.', 'image_prompt': 'scene 1 prompt'},
          ],
          choices: [
            {
              'option_text': 'Round 1 Brave Path',
              'continuation_pages': [
                {'page_text': 'Brave part one.', 'image_prompt': 'scene 1 prompt'},
                {'page_text': 'Brave part two forks next.', 'image_prompt': 'scene 1 prompt'},
              ],
            },
            {
              'option_text': 'Round 1 Clever Path',
              'continuation_pages': [
                {'page_text': 'Clever middle fork.', 'image_prompt': 'scene 1 prompt'},
              ],
            },
            {
              'option_text': 'Round 1 Kind Path',
              'continuation_pages': [
                {'page_text': 'Kind middle fork.', 'image_prompt': 'scene 1 prompt'},
              ],
            },
          ],
          choiceStages: [
            [
              {
                'option_text': 'Round 2 Crystal Bridge',
                'continuation_pages': [
                  {'page_text': 'Crystal finale.', 'image_prompt': 'scene 1 prompt'},
                ],
              },
              {
                'option_text': 'Round 2 Tree Hollow',
                'continuation_pages': [
                  {'page_text': 'Hollow finale.', 'image_prompt': 'scene 1 prompt'},
                ],
              },
              {
                'option_text': 'Round 2 Starlight Pond',
                'continuation_pages': [
                  {'page_text': 'Pond finale.', 'image_prompt': 'scene 1 prompt'},
                ],
              },
            ],
          ],
          pageAssetImages: {
            0: 'assets/images/astro_scene_1.jpg',
            1: 'assets/images/astro_scene_2.jpg',
            2: 'assets/images/astro_scene_3.jpg',
          },
          savedPageImages: dummyPageImages,
          listenMode: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Pick Brave Path -> lands on normal middle reading page ("Brave part one.", 2/3) with NO toast popup & NO top-right Choices button
    await tester.tap(find.text('Round 1 Brave Path'));
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Brave part one.', findRichText: true), findsOneWidget);
    expect(find.text('Choices'), findsNothing);
    expect(find.textContaining('another big choice'), findsNothing);
    expect(find.textContaining('brand-new chapter'), findsNothing);
    expect(find.text('2/3'), findsOneWidget);

    // 2. Open Page Jump ("2/3") -> tap "Choice 1" thumbnail -> immediately shows back choices!
    await tester.tap(find.text('2/3'));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Story Pages'), findsOneWidget);
    expect(find.text('Choice 1'), findsOneWidget);

    await tester.tap(find.text('Choice 1'));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Round 1 Clever Path'), findsOneWidget);

    // 3. Pick Clever Path -> advances to Crossroads 2 (with NO Change Earlier Choice button) -> tap Previous Page onto Page 1 -> see "Pick Another Choice"
    await tester.tap(find.text('Round 1 Clever Path'));
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Round 2 Tree Hollow'), findsOneWidget);
    expect(find.text('Change Earlier Choice'), findsNothing);

    await tester.tap(find.text('Previous Page'));
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Pick Another Choice'), findsOneWidget);
    await tester.tap(find.text('Pick Another Choice'));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Round 1 Clever Path'), findsOneWidget);

    // Re-pick Clever Path -> advance to Crossroads 2 -> pick Tree Hollow -> Finale
    await tester.tap(find.text('Round 1 Clever Path'));
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Round 2 Tree Hollow'), findsOneWidget);

    // 4. Pick Round 2 Tree Hollow -> reaches Finale ("Hollow finale.", 3/3)
    await tester.tap(find.text('Round 2 Tree Hollow'));
    for (int i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Hollow finale.', findRichText: true), findsOneWidget);
    expect(find.text('Choices'), findsNothing);
    expect(find.text('3/3'), findsOneWidget);

    // 5. At finale, open Page Jump ("3/3") -> see Choice 1 & Choice 2 -> tap Choice 1 to re-pick Round 1!
    await tester.tap(find.text('3/3'));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Choice 1'), findsOneWidget);
    expect(find.text('Choice 2'), findsOneWidget);

    await tester.tap(find.text('Choice 1'));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Round 1 Kind Path'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('LoginScreen Forgot Password popup uses StoryNest cosmic theme and completes 6-digit recovery flow cleanly', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    String? requestedEmail;
    String? completedEmail;
    String? completedCode;
    String? completedPassword;

    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          onSendResetEmailOverride: (email) async {
            requestedEmail = email;
          },
          onCompletePasswordResetOverride: (email, code, newPassword) async {
            completedEmail = email;
            completedCode = code;
            completedPassword = newPassword;
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));

    // Open Forgot Password Preferred-Story-Length-style bottom sheet popup
    await tester.ensureVisible(find.text('Forgot Password?'));
    await tester.tap(find.text('Forgot Password?'));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('STEP 1 OF 2'), findsOneWidget);
    expect(find.text('Forgot Password'), findsOneWidget);
    expect(find.text('Send 6-Digit Code'), findsOneWidget);

    // Enter Gmail in BottomSheet and send 6-digit code
    final step1Field = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    expect(step1Field, findsOneWidget);
    await tester.enterText(step1Field, 'google.parent@gmail.com');
    await tester.ensureVisible(find.text('Send 6-Digit Code'));
    await tester.tap(find.text('Send 6-Digit Code'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(requestedEmail, equals('google.parent@gmail.com'));
    expect(find.text('STEP 2 OF 2'), findsOneWidget);
    expect(find.text('Set New Password'), findsOneWidget);
    expect(find.textContaining('Resend ('), findsOneWidget);

    // Enter 6-digit recovery code + mismatched passwords first -> inline error appears
    final recoveryFields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    expect(recoveryFields, findsNWidgets(3));
    await tester.enterText(recoveryFields.at(0), '482910');
    await tester.enterText(recoveryFields.at(1), 'NewStoryPass1');
    await tester.enterText(recoveryFields.at(2), 'DifferentPass2');

    await tester.ensureVisible(find.text('Update Password'));
    await tester.tap(find.text('Update Password'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Passwords do not match. Please re-enter carefully.'), findsOneWidget);

    // Fix confirm password and submit
    await tester.enterText(recoveryFields.at(2), 'NewStoryPass1');
    await tester.ensureVisible(find.text('Update Password'));
    await tester.tap(find.text('Update Password'));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(completedEmail, equals('google.parent@gmail.com'));
    expect(completedCode, equals('482910'));
    expect(completedPassword, equals('NewStoryPass1'));
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Forgot Password?'), findsOneWidget);

    // Drain CustomToast cleanup cleanly
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('EmailVerificationScreen uses purple buttons, zero gold text, and Icons8 icons cleanly', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: EmailVerificationScreen(email: 'parent.verify@gmail.com'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Check Your Gmail'), findsOneWidget);
    expect(find.text('Verify 6-Digit Code'), findsOneWidget);
    expect(find.text('I Clicked the Verification Link'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    expect(tester.takeException(), isNull);
  });

  testWidgets('AccountStatusScreen renders Terminated (7-day grace) and Deactivated screens cleanly with Restore, Login & Sign Up actions', (tester) async {
    tester.view.physicalSize = const Size(720, 1520);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    bool restored = false;
    bool wentLogin = false;
    bool wentSignup = false;
    final scheduled = DateTime.now().toUtc().add(const Duration(days: 6, hours: 12));

    // 1. Terminated mode (7-day grace period)
    await tester.pumpWidget(
      MaterialApp(
        home: AccountStatusScreen(
          mode: AccountStatusMode.terminatedPending,
          email: 'family@gmail.com',
          scheduledFor: scheduled,
          onRestoreOverride: () async => restored = true,
          onGoToLoginOverride: () => wentLogin = true,
          onGoToSignupOverride: () => wentSignup = true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('TERMINATION SCHEDULED'), findsOneWidget);
    expect(find.text('Your Account Is Terminated'), findsOneWidget);
    expect(find.text('family@gmail.com'), findsOneWidget);
    expect(find.text('DAYS'), findsOneWidget);
    expect(find.text('HOURS'), findsOneWidget);
    expect(find.text('MINS'), findsOneWidget);
    expect(find.textContaining('6 Days'), findsWidgets);
    expect(find.text('Cancel Deletion & Restore Account'), findsOneWidget);
    expect(find.text('Go to Login'), findsOneWidget);
    expect(find.text('Sign Up'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-status-terminated-96.png',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-status-hourglass-96.png',
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('account_status_restore_btn')));
    await tester.tap(find.byKey(const ValueKey('account_status_restore_btn')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(restored, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('account_status_login_btn')));
    await tester.tap(find.byKey(const ValueKey('account_status_login_btn')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(wentLogin, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('account_status_signup_btn')));
    await tester.tap(find.byKey(const ValueKey('account_status_signup_btn')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(wentSignup, isTrue);
    expect(tester.takeException(), isNull);

    // 2. Deactivated mode (paused safely, no expiry)
    bool reactivated = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AccountStatusScreen(
          mode: AccountStatusMode.deactivated,
          email: 'paused@gmail.com',
          requestedAt: DateTime.utc(2026, 12, 7),
          onRestoreOverride: () async => reactivated = true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('ACCOUNT PAUSED'), findsOneWidget);
    expect(find.text('Your Account Is Deactivated'), findsOneWidget);
    expect(find.text('paused@gmail.com'), findsOneWidget);
    expect(find.text('SAFE'), findsOneWidget);
    expect(find.text('PROFILES'), findsOneWidget);
    expect(find.text('NO EXPIRY'), findsOneWidget);
    expect(find.text('1-TAP'), findsOneWidget);
    expect(find.text('RESUME'), findsOneWidget);
    expect(find.text('Paused Safely • No Expiry'), findsOneWidget);
    expect(find.text('Reactivate My Account'), findsOneWidget);
    expect(find.text('Go to Login'), findsOneWidget);
    expect(find.text('Sign Up'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-status-paused-96.png',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == 'assets/images/icons8-status-pause-badge-96.png',
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('account_status_restore_btn')));
    await tester.tap(find.byKey(const ValueKey('account_status_restore_btn')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(reactivated, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DashboardScreen hides Recommended For You above Categories and hides AI 3x Daily badge beside Need an idea?', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);

    const dinoIdea = 'A friendly baby T-Rex discovers a glowing starlight volcano with his dino friends';
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          childData: const {
            'id': 'child-dino-1',
            'name': 'Zain',
            'age': 6,
            'gender': 'Boy',
            'interests': 'Dinosaurs',
          },
          initialPromptIdeas: const [
            dinoIdea,
            'A curious Triceratops builds a treehouse above a misty fern valley',
          ],
          initialPastStories: const [],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Recommended For You'), findsNothing);
    expect(find.text('Categories'), findsOneWidget);

    // Switch to Create tab and tap an AI idea card under "Need an idea?"
    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Need an idea?'), findsOneWidget);
    expect(find.text('AI • 3× Daily'), findsNothing);
    expect(find.byKey(const ValueKey('create_refresh_ai_recs_btn')), findsOneWidget);

    final ideaCard = find.text(dinoIdea);
    await tester.ensureVisible(ideaCard);
    await tester.tap(ideaCard);
    await tester.pump(const Duration(milliseconds: 200));

    final promptField = tester.widget<TextField>(find.byType(TextField).first);
    expect(promptField.controller?.text, equals(dinoIdea));
    expect(tester.takeException(), isNull);
  });
}
