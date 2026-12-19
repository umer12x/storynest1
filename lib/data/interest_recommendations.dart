import 'dart:math';

class KidInterestItem {
  final String title;
  final String emoji;
  final String iconAsset;
  final List<String> keywords;

  const KidInterestItem({
    required this.title,
    required this.emoji,
    required this.iconAsset,
    required this.keywords,
  });
}

class InterestRecommendations {
  static const List<KidInterestItem> allInterests = [
    KidInterestItem(
      title: 'Dinosaurs',
      emoji: '🦕',
      iconAsset: 'assets/images/icons8-interest-dinosaurs.png',
      keywords: ['dinosaur', 'dino', 't-rex', 'fossil', 'prehistoric'],
    ),
    KidInterestItem(
      title: 'Space & Rockets',
      emoji: '🚀',
      iconAsset: 'assets/images/icons8-interest-space.png',
      keywords: ['space', 'rocket', 'planet', 'moon', 'star', 'astronaut', 'galaxy'],
    ),
    KidInterestItem(
      title: 'Dragons',
      emoji: '🐉',
      iconAsset: 'assets/images/icons8-interest-dragons.png',
      keywords: ['dragon', 'drake', 'fire', 'wings', 'scale'],
    ),
    KidInterestItem(
      title: 'Unicorns',
      emoji: '🦄',
      iconAsset: 'assets/images/icons8-interest-unicorns.png',
      keywords: ['unicorn', 'rainbow', 'sparkle', 'horn'],
    ),
    KidInterestItem(
      title: 'Superheroes',
      emoji: '🦸',
      iconAsset: 'assets/images/icons8-interest-superheroes.png',
      keywords: ['superhero', 'hero', 'cape', 'power', 'rescue'],
    ),
    KidInterestItem(
      title: 'Princesses & Castles',
      emoji: '👑',
      iconAsset: 'assets/images/icons8-interest-princesses.png',
      keywords: ['princess', 'prince', 'castle', 'kingdom', 'crown', 'royal'],
    ),
    KidInterestItem(
      title: 'Cute Animals',
      emoji: '🐾',
      iconAsset: 'assets/images/icons8-interest-animals.png',
      keywords: ['animal', 'puppy', 'kitten', 'cat', 'bunny', 'bear', 'fox', 'panda', 'owl', 'squirrel'],
    ),
    KidInterestItem(
      title: 'Robots',
      emoji: '🤖',
      iconAsset: 'assets/images/icons8-interest-robots.png',
      keywords: ['robot', 'gear', 'invention', 'machine', 'gadget'],
    ),
    KidInterestItem(
      title: 'Pirates & Treasure',
      emoji: '🏴‍☠️',
      iconAsset: 'assets/images/icons8-interest-pirates.png',
      keywords: ['pirate', 'treasure', 'island', 'ship', 'map', 'captain'],
    ),
    KidInterestItem(
      title: 'Ocean & Mermaids',
      emoji: '🧜',
      iconAsset: 'assets/images/icons8-interest-ocean.png',
      keywords: ['ocean', 'mermaid', 'dolphin', 'whale', 'sea', 'underwater', 'coral', 'turtle'],
    ),
    KidInterestItem(
      title: 'Fairies & Magic',
      emoji: '🧚',
      iconAsset: 'assets/images/icons8-interest-magic.png',
      keywords: ['fairy', 'magic', 'wizard', 'spell', 'wand', 'enchanted'],
    ),
    KidInterestItem(
      title: 'Cars & Trains',
      emoji: '🚂',
      iconAsset: 'assets/images/icons8-interest-trains.png',
      keywords: ['car', 'train', 'race', 'bicycle', 'truck', 'airplane', 'express'],
    ),
    KidInterestItem(
      title: 'Science & Nature',
      emoji: '🔬',
      iconAsset: 'assets/images/icons8-interest-science.png',
      keywords: ['science', 'nature', 'forest', 'garden', 'experiment', 'tree', 'butterfly'],
    ),
    KidInterestItem(
      title: 'Mystery & Detectives',
      emoji: '🕵️',
      iconAsset: 'assets/images/icons8-interest-mystery.png',
      keywords: ['mystery', 'detective', 'clue', 'secret', 'riddle', 'missing'],
    ),
    KidInterestItem(
      title: 'Baking & Candy',
      emoji: '🧁',
      iconAsset: 'assets/images/icons8-interest-baking.png',
      keywords: ['bake', 'candy', 'cupcake', 'cookie', 'ice cream', 'chocolate', 'cake'],
    ),
    KidInterestItem(
      title: 'Jungle & Safari',
      emoji: '🦁',
      iconAsset: 'assets/images/icons8-interest-jungle.png',
      keywords: ['jungle', 'safari', 'lion', 'elephant', 'monkey', 'tiger', 'giraffe'],
    ),
  ];

  static const Map<String, List<String>> storyIdeasByInterest = {
    'Dinosaurs': [
      'A baby T-Rex who loves baking berry pies for his dinosaur friends',
      'A time-traveling backpack that lands in a glowing dinosaur valley',
      'A shy little Triceratops who discovers a hidden crystal dinosaur nest',
      'A friendly Stegosaurus leading a joyful parade across prehistoric hills',
    ],
    'Space & Rockets': [
      'A cardboard rocket ship that really blasts off to the Ringed Planet',
      'A brave little astronaut otter exploring a glowing candy moon',
      'A tiny star that falls from the galaxy and needs help flying home',
      'A friendly alien puppy showing a child around a sparkling space station',
    ],
    'Dragons': [
      'A baby green dragon who sneezes rainbow bubbles instead of fire',
      'A brave young explorer helping a lost cloud dragon find its mountain nest',
      'A tiny library dragon who guards magical floating storybooks',
      'Two playful twin dragons racing through golden sunset clouds',
    ],
    'Unicorns': [
      'A little unicorn who lost her glowing rainbow horn in a flower meadow',
      'A cloud-jumping unicorn painting colorful bridges across the sky',
      'A shy baby unicorn discovering a secret crystal waterfall of wishes',
      'A sparkle-hoofed unicorn hosting a moonlit forest tea party',
    ],
    'Superheroes': [
      'A superhero hamster in a red cape saving the neighborhood garden',
      'A young kid with glowing star boots who helps lost animals find home',
      'Two sibling superheroes whose kindness unlocks a magical shield',
      'A tiny superhero squirrel stopping a runaway giant snowball',
    ],
    'Princesses & Castles': [
      'A clever young princess who builds a flying wooden glider in her castle',
      'A secret door behind the castle library leading to a floating toy kingdom',
      'A kind little prince who befriends a talking owl on the castle tower',
      'A royal lantern festival where every castle tower lights up the night sky',
    ],
    'Cute Animals': [
      'A fluffy brown bunny in yellow overalls carrying an acorn lantern',
      'A curious kitten and a gentle puppy opening a cozy forest bakery',
      'A sleepy baby bear who forgets how to hibernate and discovers winter snow',
      'A clever fox and a little rabbit building a treehouse together',
    ],
    'Robots': [
      'A cheerful pocket-sized robot searching a colorful toy factory for its charger',
      'A gentle garden robot who learns how to grow singing sunflowers',
      'A kid inventor and a clockwork robot building a musical flying kite',
      'A friendly blue robot who wants to learn how to paint rainbows',
    ],
    'Pirates & Treasure': [
      'A crew of friendly pirate kittens sailing to find the Golden Fish Island',
      'A glowing treasure map hidden inside an old glass bottle on the beach',
      'A brave little wooden sailboat exploring the sparkling Sea of Candy',
      'A cheerful pirate captain who shares enchanted storybook coins with everyone',
    ],
    'Ocean & Mermaids': [
      'A friendly baby sea turtle exploring a glowing turquoise coral reef',
      'A kind little mermaid inviting a dolphin to an underwater shell concert',
      'A gentle blue whale guiding a child to a hidden sunken crystal castle',
      'A playful octopus who juggles glowing pearls to cheer up ocean friends',
    ],
    'Fairies & Magic': [
      'A tiny garden fairy learning her very first flower-blooming spell',
      'A mischievous young wizard who accidentally turns the meadow grass pink',
      'A hidden treehouse school for young fairies in a sunlit mushroom forest',
      'A magic golden paintbrush that brings every storybook drawing to life',
    ],
    'Cars & Trains': [
      'A magical silver steam train that rides high above fluffy rainbow clouds',
      'A tiny red race car that learns teamwork wins the mountain rally',
      'A flying wooden bicycle that pedals children across starry skies',
      'A cheerful twilight express train delivering magical storybooks to every town',
    ],
    'Science & Nature': [
      'A curious young explorer discovering glowing blue mushrooms in a glass greenhouse',
      'A tiny seed that grows into a sky-high talking treehouse overnight',
      'A butterfly with glittering wings showing a child how rainbows are made',
      'A backyard magnifying glass that reveals a cheerful miniature ant city',
    ],
    'Mystery & Detectives': [
      'A clever detective puppy following paw-print clues to find the missing pie',
      'A secret glowing key discovered in the back of a cozy neighborhood library',
      'Two curious friends solving the riddle of the whispering wind chimes',
      'A magnifying-glass mystery to uncover who left sparkling lanterns on the porch',
    ],
    'Baking & Candy': [
      'A cheerful little baker decorating a giant frosted gingerbread castle',
      'A friendly cloud shaped like a giant strawberry cupcake floating over town',
      'A magical garden where peppermint trees and chocolate cookies grow',
      'A friendly little ghost who loves baking warm cinnamon cookies for friends',
    ],
    'Jungle & Safari': [
      'A curious child and a talking red panda going on a sunlit jungle safari',
      'A baby elephant who learns to splash glowing rainbows with his trunk',
      'A cheerful giraffe helping tiny monkeys reach the highest sweet mangoes',
      'A little explorer following golden fireflies through an emerald rainforest',
    ],
  };

  /// Returns [count] personalized story ideas tailored specifically to [selectedInterests].
  static List<String> buildRecommendationsForInterests(
    List<String> selectedInterests, {
    int count = 4,
  }) {
    final rng = Random();
    final List<String> normalized = selectedInterests
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final List<List<String>> matchedBuckets = [];
    for (final raw in normalized) {
      final lower = raw.toLowerCase();
      String? matchedKey;
      for (final key in storyIdeasByInterest.keys) {
        if (key.toLowerCase() == lower ||
            key.toLowerCase().contains(lower) ||
            lower.contains(key.toLowerCase())) {
          matchedKey = key;
          break;
        }
      }
      if (matchedKey == null) {
        for (final item in allInterests) {
          if (item.keywords.any((kw) => lower.contains(kw) || kw.contains(lower))) {
            matchedKey = item.title;
            break;
          }
        }
      }

      if (matchedKey != null && storyIdeasByInterest.containsKey(matchedKey)) {
        final bucket = List<String>.from(storyIdeasByInterest[matchedKey]!);
        bucket.shuffle(rng);
        matchedBuckets.add(bucket);
      }
    }

    final List<String> picked = [];
    if (matchedBuckets.isNotEmpty) {
      matchedBuckets.shuffle(rng);
      int round = 0;
      while (picked.length < count && round < 5) {
        bool addedAny = false;
        for (final bucket in matchedBuckets) {
          if (picked.length >= count) break;
          if (round < bucket.length) {
            final idea = bucket[round];
            if (!picked.contains(idea)) {
              picked.add(idea);
              addedAny = true;
            }
          }
        }
        if (!addedAny) break;
        round++;
      }
    }

    if (picked.length < count) {
      final List<String> fallback = storyIdeasByInterest.values
          .expand((list) => list)
          .where((idea) => !picked.contains(idea))
          .toList()
        ..shuffle(rng);
      picked.addAll(fallback.take(count - picked.length));
    }

    return picked;
  }

  static int scoreRelevance(String text, List<String> selectedInterests) {
    final lowerText = text.toLowerCase();
    int score = 0;
    for (final interest in selectedInterests) {
      final lowerInterest = interest.trim().toLowerCase();
      if (lowerInterest.isEmpty) continue;
      if (lowerText.contains(lowerInterest)) score += 3;
      for (final item in allInterests) {
        if (item.title.toLowerCase() == lowerInterest ||
            item.title.toLowerCase().contains(lowerInterest)) {
          for (final kw in item.keywords) {
            if (lowerText.contains(kw)) score += 2;
          }
        }
      }
    }
    return score;
  }

  static String getEmojiForIdea(String idea) {
    final lower = idea.toLowerCase();
    for (final item in allInterests) {
      if (item.keywords.any((kw) => lower.contains(kw))) {
        return item.emoji;
      }
    }
    return '✨';
  }
}
