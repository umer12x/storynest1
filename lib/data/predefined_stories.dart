import 'package:flutter/material.dart';

class PredefinedStory {
  final String id;
  final String title;
  final String description;
  final String category;
  final String coverEmoji;
  final Color themeColor;
  final List<String> pages;
  final List<String>? pageImages;
  final Map<int, String>? pageAssetImages;
  final List<Map<String, dynamic>>? characters;

  const PredefinedStory({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.coverEmoji,
    required this.themeColor,
    required this.pages,
    this.pageImages,
    this.pageAssetImages,
    this.characters,
  });

  /// Returns the story's first scene illustration to use as its book cover.
  String? get firstSceneCoverImage {
    final assets = pageAssetImages;
    if (assets != null && assets.isNotEmpty) {
      final zero = assets[0]?.trim() ?? '';
      if (zero.isNotEmpty) return zero;
      final sortedKeys = assets.keys.toList()..sort();
      for (final k in sortedKeys) {
        final v = assets[k]?.trim() ?? '';
        if (v.isNotEmpty) return v;
      }
    }
    final imgs = pageImages;
    if (imgs != null) {
      for (final img in imgs) {
        final trimmed = img.trim();
        if (trimmed.isNotEmpty) return trimmed;
      }
    }
    return null;
  }
}

Map<int, String> _sixSceneMap(String prefix) {
  final Map<int, String> map = {};
  for (int i = 0; i < 24; i++) {
    final sceneNum = (i ~/ 4) + 1;
    map[i] = 'assets/images/${prefix}_scene_$sceneNum.jpg';
  }
  return map;
}

final List<PredefinedStory> predefinedStoriesList = [
  // ── ASTRO THE OTTER & THE STARLIGHT COMPASS (SPACE & ROCKETS) ────────────
  PredefinedStory(
    id: 'astro_otter_compass',
    title: 'Astro the Otter & the Starlight Compass',
    description: 'Join Astro the brave otter astronaut and Nova the star-sprite on an unforgettable space voyage to guide the lost constellations home!',
    category: 'Space & Rockets',
    coverEmoji: '🚀',
    themeColor: const Color(0xFF38BDF8),
    characters: const [
      {'name': 'Astro', 'gender': 'male'},
      {'name': 'Nova', 'gender': 'female'},
      {'name': 'Orion', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('astro'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'High above the sleepy blue river where he was born, a curious brown otter named Astro floated happily inside his cozy wooden spaceship, the Silver Pebble.',
      'He pressed his fuzzy paws against the round porthole window and gazed out at swirling violet clouds and golden ringed planets.\n"Look how bright Saturn looks tonight! I wonder what secrets are hiding behind those sparkling rings," Astro murmured hopefully.',
      'Suddenly, a soft metallic chime echoed across the cockpit, and the ship’s brass dashboard blinked with a gentle golden light.\n"Whoa! The Starlight Radar just picked up a tiny twinkling signal right outside my hatch!" Astro shouted excitedly.',
      'He checked the latches on his shiny glass helmet, adjusted his blue space suit, and opened the airlock door into the velvet galaxy.',

      // Scene 2 (Pages 4-7)
      'Floating right beside the wing of the Silver Pebble was a tiny glowing star-sprite named Nova, holding a cracked golden compass close to her chest.\n"Oh dear, oh dear! The Great Starlight Compass broke its crystal needle, and now the baby stars cannot find their way back to the Milky Way!" Nova cried sadly.',
      'Astro swam effortlessly through the purple stardust and offered her a gentle paw.\n"Do not cry, Nova! My name is Astro, and I am the best space navigator on this side of the moon. We will fix your compass together!" he cheered warmly.',
      'Nova wiped a tiny shimmering tear from her cheek and looked up with sparkling eyes.\n"Really? You would help a little sprite like me cross the whole Cloud Nebula?" she whispered hopefully.',
      '"Of course! A true explorer never leaves a friend lost in the dark. Hop onto my shoulder and hold on tight!" Astro laughed cheerfully.',

      // Scene 3 (Pages 8-11)
      'Together they steered the Silver Pebble down toward the Silver Crescent Moon, where shimmering crystal bridges arched over quiet glowing craters.',
      'As their boots touched the soft powdery moondust, a sudden gust of chilly comet wind whistled across the valley.\n"Shhh, listen carefully, Astro! That wind sounds spooky... what if a moon monster is hiding behind those tall crystal rocks?" Nova whispered, trembling with fear.',
      'Astro switched on the warm lantern tucked into his belt and stepped bravely in front of his little friend.\n"Stay right behind me, Nova. Look closely—those are not monsters at all, just singing moon chimes made of silver quartz!" he chuckled warmly.',
      'Nova peeked around his helmet and let out a delighted giggle as the crystal rocks hummed a sweet bedtime lullaby.\n"They sound like a lullaby from home! And look—there is the Observatory Dome shining right at the top of the ridge!" she cheered happily.',

      // Scene 4 (Pages 12-15)
      'Inside the tall glass observatory sat Captain Orion, a wise snowy owl wearing round brass spectacles and a cape woven from midnight stardust.',
      'Orion looked up from his giant antique telescope and smiled warmly at his two young visitors.\n"Welcome, young otter, and welcome, little Nova! I heard the sky humming a worried tune tonight. What brings you to my observatory?" Orion asked kindly.',
      'Nova floated forward and gently placed the cracked golden compass onto the wooden star map.\n"Captain Orion, the needle snapped when a grumpy meteor bumped my cloud! Without it, all the little constellations are drifting into the sleepy fog," she explained sadly.',
      'Orion adjusted his spectacles, inspected the compass carefully, and tapped his beak.\n"Ah! Only one treasure in the cosmos can mend a Starlight Needle—a drop of fresh Rainbow Stardust from the Comet River. You must be brave and work as a team!" he declared wisely.',

      // Scene 5 (Pages 16-19)
      'Without wasting a moment, Astro, Nova, and Captain Orion boarded a glowing comet boat and glided straight into the rushing river of Rainbow Stardust.',
      'Golden ripples splashed across the bow as swirling ribbons of turquoise, rose, and amber danced all around their sails.\n"Steer hard to the left, Astro! Catch that brightest golden ribbon before it curls past the Big Dipper!" Orion shouted loudly over the roaring stardust wind.',
      'Astro leaned back on the wooden rudder with all his strength, while Nova stretched her glowing hands out over the shimmering waves.\n"I almost have it! Just one inch closer, Astro—keep the boat steady!" Nova shouted bravely.',
      'With a triumphant swoop, Nova cupped a single radiant drop of Rainbow Stardust and pressed it right into the center of the golden compass. Instantly, a brilliant beam of starlight shot high into the dark sky!',

      // Scene 6 (Pages 20-23)
      'One by one, the wandering baby stars followed the glowing compass beam home, arranging themselves into smiling bears, leaping dolphins, and twinkling crowns across the heavens.',
      'As they floated gently back above Astro’s cozy lakeside cottage, shimmering curtains of emerald and violet aurora danced over the water.\n"Look at the sky, Astro! Every single star is safe and shining brighter than ever because of your kind heart!" Nova cheered with pure joy.',
      'Captain Orion flapped his snowy wings proudly and bowed to the little otter.\n"You have earned the title of Grand Starlight Explorer, Astro. Remember, courage shines brightest when it lights the way for others," he said warmly.',
      '"I will never forget tonight! Come visit my cottage whenever you want to sail the stars again, Nova!" Astro laughed happily, waving beneath a sky full of twinkling friends.',
    ],
  ),

  // ── 3. BARNABY THE BAKING BRONTOSAURUS (DINOSAURS & BAKING) ──────────────
  PredefinedStory(
    id: 'barnaby_baking_dino',
    title: 'Barnaby the Baking Brontosaurus',
    description: 'Follow Barnaby the gentle baby dinosaur and his friends on a delicious quest to bake the grandest berry pie in Prehistoric Valley!',
    category: 'Dinosaurs & Baking',
    coverEmoji: '🦕',
    themeColor: const Color(0xFFF59E0B),
    characters: const [
      {'name': 'Barnaby', 'gender': 'male'},
      {'name': 'Tilly', 'gender': 'female'},
      {'name': 'Rex', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('barnaby'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the sunniest corner of Fernleaf Valley lived a gentle baby green brontosaurus named Barnaby who loved baking more than stomping or roaring.',
      'Every morning, Barnaby tied on his red polka-dot apron, perched a tall white chef hat between his ears, and hummed inside his cozy treehouse kitchen.\n"Today is the Annual Valley Picnic, and I am going to bake the tastiest Sunberry Pie the dinosaurs have ever seen!" Barnaby cheered happily.',
      'He scooped golden flour with his snout, poured sweet honey from a hollowed coconut, and whisked the batter with his swishing green tail.',
      'Just as he lifted the heavy pie tin toward the shelf, his long neck wobbled—and the whole flour bowl tipped right over his head with a big puffy POOF!',

      // Scene 2 (Pages 4-7)
      'Covered from nose to toes in white flour, Barnaby slumped down beside the tilted berry pie as a big tear rolled down his dusty cheek.\n"Oh no! My neck is too wobbly and my feet are too clumsy. I ruined the pie and now everyone will laugh at me!" Barnaby sighed sadly.',
      'Just then, his best friend Tilly, a bright orange baby triceratops with a sunny smile, trotted through the wooden doorway.\n"Barnaby! Why do you look like a giant powdered donut? What happened in here?" Tilly giggled softly, then saw his sad eyes.',
      '"I wanted to make something special for the Valley Picnic, Tilly, but I cannot even keep a pie flat on the table," Barnaby sniffled quietly.',
      'Tilly nudged his shoulder gently with her smooth little frill.\n"Hey, every great chef makes a flour cloud or two! Come on—let us pick fresh Sunberries and ask Chef Rex for his secret baking trick!" she cheered warmly.',

      // Scene 3 (Pages 8-11)
      'Side by side, Barnaby and Tilly strolled out into the sunlit prehistoric meadow where towering fern trees swayed over bushes bursting with glowing purple and golden berries.',
      'Barnaby stretched his tall graceful neck high above the thorny brambles where no short dinosaur could ever reach.\n"Look up here, Tilly! The sweetest, juiciest Sunberries grow right at the very tip-top of the sunshine branches!" Barnaby shouted excitedly.',
      'Tilly held a woven wicker basket below and caught every plump berry as Barnaby gently dropped them down like purple raindrops.\n"Hooray! Your long neck is not clumsy at all—it is the best berry-picking superpower in the whole valley!" Tilly laughed cheerfully.',
      'With their basket brimming full of fragrant berries, the two friends hurried down the pebble path toward the warm stone bakery of Chef Rex.',

      // Scene 4 (Pages 12-15)
      'Standing beside a roaring brick oven was Chef Rex, a gigantic yet wonderfully jolly T-Rex wearing a striped apron and a towering baker’s hat.',
      'When Rex smelled the fresh Sunberries, his big toothy grin lit up the whole courtyard.\n"Well, bless my rolling pin! Are those top-branch Sunberries from Sunshine Ridge? Nobody has brought me berries that ripe in ten summers!" Rex boomed cheerfully.',
      'Barnaby shyly stepped forward, nervously twisting the corner of his apron.\n"Hello, Chef Rex... I tried baking a pie by myself, but my crust tore and I spilled flour everywhere. Could you teach me how to bake properly?" Barnaby whispered hopefully.',
      'Rex let out a warm, rumbling chuckle and placed a gentle claw on Barnaby’s head.\n"Little friend, my own arms are tiny—I can barely reach the top cupboard! The real secret to baking is sharing the work with friends who care," Rex said kindly.',

      // Scene 5 (Pages 16-19)
      'Together in the warm kitchen, the three dinosaurs became an unstoppable baking team.',
      'Rex rolled out a huge golden sheet of buttery pastry dough, Tilly carefully pinched tiny star-shaped flutes around the rim, and Barnaby gently poured in the sparkling Sunberry filling.\n"Steady now, Barnaby! Pour those golden berries right in the center—look how they shimmer like jewels!" Tilly cheered with joy.',
      '"Now let us cut five bright stars into the top crust so the sweet berry steam can sing while it bakes!" Rex laughed warmly as he slid the giant pie into the brick oven.',
      'Soon, the mouthwatering aroma of toasted cinnamon, honey, and warm Sunberries drifted across every hill and canyon in Prehistoric Valley.',

      // Scene 6 (Pages 20-23)
      'At golden sunset, string lights twinkled between giant palm trees as dozens of happy dinosaurs gathered around long wooden picnic tables.',
      'When Barnaby, Tilly, and Chef Rex carried out the glowing star-topped Sunberry Pie, the entire valley erupted in happy cheers and thumping tails.\n"Three cheers for Chef Barnaby and his wonderful friends! This is the most delicious pie in dinosaur history!" Rex shouted proudly.',
      'Tilly took a warm berry bite and winked at her best friend.\n"See, Barnaby? You did not need to be the loudest roarer in the valley—your kindness and patience made everyone smile!" she giggled happily.',
      '"Thank you both so much! Tomorrow, let us bake rainbow berry muffins for the whole valley!" Barnaby cheered with a full, happy heart.',
    ],
  ),

  // ── 4. CORALIA & THE SINGING PEARL (OCEAN & MERMAIDS) ────────────────────
  PredefinedStory(
    id: 'coralia_singing_pearl',
    title: 'Coralia & the Singing Pearl',
    description: 'Dive beneath sparkling turquoise waves with Coralia the mermaid and Finn the dolphin to rescue the ocean’s magical Singing Pearl!',
    category: 'Ocean & Mermaids',
    coverEmoji: '🧜',
    themeColor: const Color(0xFF06B6D4),
    characters: const [
      {'name': 'Coralia', 'gender': 'female'},
      {'name': 'Finn', 'gender': 'male'},
      {'name': 'Shell', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('coralia'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'Beneath shimmering ribbons of golden sunlight, in a sparkling reef palace built of pink and turquoise coral, lived a cheerful young mermaid named Coralia.',
      'Every evening, the entire reef gathered around the Singing Pearl—a luminous golden orb that hummed soothing ocean melodies to keep the sea calm and bright.\n"Good morning, little clownfish! Tonight is the Grand Coral Concert, and the Singing Pearl is going to shine brighter than ever!" Coralia sang happily.',
      'Her best friend Finn, a playful silver dolphin who loved doing loop-the-loops through bubble rings, zoomed right past her shoulder.\n"Race you to the Pearl Pedestal, Coralia! Last one there has to tickle a grumpy crab!" Finn laughed cheerfully.',
      'With a flick of her shimmering turquoise tail, Coralia darted after him through swaying gardens of lavender sea anemones.',

      // Scene 2 (Pages 4-7)
      'When they reached the mossy stone pedestal in the center of the reef garden, both friends skidded to a sudden halt in a swirl of bubbles.',
      'The giant iridescent clamshell was wide open—and completely empty! The Singing Pearl was gone, and the reef had fallen strangely quiet.\n"Oh no! Where is the Singing Pearl? Without its melody, the baby fish will be too scared to sleep tonight!" Coralia gasped sadly.',
      'Finn circled the pedestal twice, clicking softly as he spotted a faint trail of shimmering golden bubbles drifting toward the deep canyon.\n"Look there, Coralia! Tiny golden musical bubbles are floating straight toward the Whispering Kelp Forest!" Finn shouted excitedly.',
      '"Then we have to follow them right away! Stay close beside me, Finn, and keep your eyes sharp," Coralia said bravely.',

      // Scene 3 (Pages 8-11)
      'Tall emerald kelp ribbons towered like underwater trees, gently lit by floating lavender jellyfish glowing like soft paper lanterns.',
      'As the water grew cooler and deeper, a low echoing boom rolled across the canyon floor.\n"Whoa, Coralia! Did you hear that spooky echo? What if a giant sea dragon stole the pearl to keep it all for himself?" Finn whispered, trembling slightly.',
      'Coralia reached out and patted Finn’s smooth silver fin with a calm, reassuring smile.\n"Shhh, listen closely, Finn. That is not a growl—that is just the ocean current humming through hollow coral caves. Let us ask Grandpa Shell for help!" she whispered softly.',
      'Floating patiently beneath a canopy of glowing sea ferns was Grandpa Shell, the oldest and wisest sea turtle in the seven seas.',

      // Scene 4 (Pages 12-15)
      'Grandpa Shell blinked slowly behind his tiny sea-glass spectacles and nodded as Coralia and Finn hurried over.\n"Ah, young Coralia and speedy Finn! I saw a very shy little visitor carrying a bright golden light past my mossy rock just minutes ago," Grandpa Shell said warmly.',
      '"A visitor? Who took our Singing Pearl, Grandpa Shell?" Coralia asked eagerly.',
      'The wise turtle pointed one gentle flipper toward a sparkling sunken crystal ship resting quietly on the sandy seabed.\n"It was little Pippin, a tiny baby octopus who got separated from his family during the morning tide. He was frightened of the dark and only borrowed the glowing pearl as a nightlight," Grandpa Shell explained gently.',
      '"Poor little thing! He was not being naughty at all—he was just scared and lonely! Come on, Finn, let us go help him!" Coralia said with a kind heart.',

      // Scene 5 (Pages 16-19)
      'Swimming softly through the arched crystal windows of the sunken music hall, Coralia spotted a tiny purple baby octopus curled beside the glowing Singing Pearl.',
      'Coralia stopped gently a few feet away and hummed the pearl’s softest lullaby so she would not startle him.\n"Hello, little friend. You do not have to hide—my name is Coralia, and this is Finn. We heard you needed a warm light in the dark," she whispered sweetly.',
      'The baby octopus peeked out from behind his curled tentacles, gently nudging the Singing Pearl forward.\n"It is so pretty, and it kept the shadows away," Finn murmured kindly. "Would you like to swim back to the Coral Palace with us? It is always bright and cozy there, and Grandpa Shell can help us find your family!"',
      'With a happy blush of pink, the tiny octopus wrapped gently around Coralia’s wrist as she lifted the glowing pearl, filling the whole crystal ship with warm golden music.',

      // Scene 6 (Pages 20-23)
      'Back at the Coral Palace, the Singing Pearl settled safely inside its shimmering clamshell, sending waves of joyful chime-like harmony across the reef.',
      'Before the first song even finished, two joyful parent octopuses swam out from the coral archway and wrapped their lost baby in an eight-armed hug!\n"Look, Finn! Pippin’s family heard the Singing Pearl’s melody all the way across the bay and followed it straight home!" Coralia cheered with pure happiness.',
      'Grandpa Shell smiled proudly as dolphins leaped, jellyfish twinkled, and coral bells rang in celebration.\n"A gentle voice and a kind heart can solve mysteries that anger never could," Grandpa Shell murmured warmly.',
      '"That was the best underwater adventure ever! Let us dance to the Singing Pearl all night long!" Finn laughed joyfully beneath the sparkling waves.',
    ],
  ),

  // ── 5. BEEP-7 & THE GARDEN OF GLOWING GEARS (ROBOTS & SCIENCE) ───────────
  PredefinedStory(
    id: 'beep7_glowing_garden',
    title: 'BEEP-7 & the Garden of Glowing Gears',
    description: 'Team up with little pocket robot BEEP-7 and young inventor Maya to restore a magical glass greenhouse using clever science and friendship!',
    category: 'Robots & Science',
    coverEmoji: '🤖',
    themeColor: const Color(0xFF6366F1),
    characters: const [
      {'name': 'Beep', 'gender': 'male'},
      {'name': 'Maya', 'gender': 'female'},
      {'name': 'Sprout', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('beep7'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In a sunlit attic workshop filled with copper springs, colorful blueprints, and clicking brass clocks lived a curly-haired young inventor named Maya and her best creation, a cheerful blue pocket robot named Beep.',
      'Beep spun his tiny antenna happily and flashed two bright yellow glowing eyes.\n"Good morning, Maya! My curiosity battery is at one hundred percent! What wonderful machine are we inventing today?" Beep chirped cheerfully.',
      'Maya pushed her brass inventor goggles onto her forehead and held up a shimmering glass seed packet.\n"Look what Professor Sprout sent us, Beep! The magic fountain in the Royal Glass Greenhouse stopped spinning, and all the glowing crystal flowers are starting to droop!" Maya explained urgently.',
      '"Beep-boop! Flowers need water and sunlight to stay healthy! Pack your tiny wrench, Maya—Operation Greenhouse Rescue starts right now!" Beep shouted bravely.',

      // Scene 2 (Pages 4-7)
      'When Maya and Beep pushed open the tall arched glass doors of the Victorian conservatory, the air inside felt unusually hushed and chilly.',
      'Rows of towering blue moon-mushrooms and velvety orange orchids hung their petals low, waiting for the sparkling mist that normally danced through the ceiling.\n"Oh dear, look at the poor rainbow ferns... their glow has almost faded away completely," Maya whispered sadly.',
      'Beep rolled carefully along the stone tiles, scanning the dry mossy channels with a soft beam of yellow light from his eyes.\n"Do not worry, Maya! My sensors detect a gentle ticking sound coming from behind the giant lily pond. Let us follow the clue!" Beep said hopefully.',
      'Crouched beside a quiet brass waterwheel was Professor Sprout, a kind elderly badger wearing green gardening overalls and round reading glasses.',

      // Scene 3 (Pages 8-11)
      'Professor Sprout wiped his forehead with a polka-dot handkerchief and sighed as he looked at the stalled golden waterwheel.\n"Thank goodness you came, Maya and little Beep! The center Sun-Gear slipped right off its brass axle, and my big badger paws are far too wide to reach inside that narrow pipe!" Sprout sighed sadly.',
      'Maya peered closely into the tiny sparkling brass chamber and shook her head.\n"Even my hand cannot squeeze past those twisting copper springs! How will we ever place the Sun-Gear back on the pin?" she asked worriedly.',
      'Beep stepped forward, puffed out his little round sky-blue chest, and raised both tiny magnetic pincers.\n"Wait a second! Being small is not a weakness—it is my greatest superpower! I can climb inside, align the gear teeth, and restart the whole fountain!" Beep declared bravely.',
      '"Be very careful inside those dark pipes, Beep! I will shine my lantern right down the glass tube so you can see every gear clearly," Maya called softly.',

      // Scene 4 (Pages 12-15)
      'Holding the shiny golden Sun-Gear tight in his tiny hands, Beep carefully lowered himself into the echoing brass fountain chamber.',
      'Inside, mossy vines had tangled tightly around the spinning pin, making the shadows twist and creak.\n"Whoa! These slippery vines are trying to tickle my wheels! Maya, pass me the tiny silver clippers on the string!" Beep whispered nervously.',
      'Maya lowered the tiny clippers down slowly, cheering him on from above.\n"You are doing amazing, Beep! Snip the left vine gently, then slide the golden gear straight onto the center pin—you have got this!" Maya encouraged warmly.',
      'Click! Snip! With one steady, clever twist of his wrist, Beep snapped the golden Sun-Gear cleanly into place—and immediately felt the ancient brass wheels rumble to life!',

      // Scene 5 (Pages 16-19)
      'Beep zipped safely back out of the chamber just as a dazzling fountain of shimmering rainbow water erupted into the sunlit glass dome!',
      'Sparkling mist rained softly across every shelf and vine. Instantaneously, giant blue mushrooms lit up like glowing lanterns and golden orchids unfurled their velvet petals with gentle chimes.\n"Look! Look! The entire greenhouse is singing and glowing again! Science and teamwork really do work magic!" Maya cheered with pure joy.',
      'Professor Sprout clapped his furry paws together and laughed until his round glasses slid down his nose.\n"Splendid work, little Beep! You proved that even the tiniest helper can make the biggest difference in the world!" Sprout laughed warmly.',
      'Colorful emerald butterflies fluttered down from the glass rafters and landed right on top of Beep’s proud little antenna.',

      // Scene 6 (Pages 20-23)
      'Maya knelt down and wrapped her little blue robot in the warmest hug, making his yellow eyes glow in the shape of two bright golden hearts.\n"You are the bravest, smartest partner an inventor could ever wish for, Beep!" Maya laughed cheerfully.',
      '"Beep-boop! My happiness meter just went past one thousand percent! Can we come back every week to help Professor Sprout tend the glowing mushrooms?" Beep asked happily.',
      '"You two will always have your own golden key to the greenhouse," Professor Sprout smiled kindly, handing Maya a blooming crystal sunflower.',
      'Hand in shiny metal hand, Maya and Beep walked home beneath a warm afternoon sky, already dreaming up their next bright invention.',
    ],
  ),

  // ── 6. LUMI THE CLOUD-PAINTING UNICORN (UNICORNS & FAIRIES) ──────────────
  PredefinedStory(
    id: 'lumi_cloud_unicorn',
    title: 'Lumi the Cloud-Painting Unicorn',
    description: 'Soar above fluffy skies with Lumi the baby unicorn and Pip the fairy as they restore bright rainbow colors to a rainy village!',
    category: 'Unicorns & Fairies',
    coverEmoji: '🦄',
    themeColor: const Color(0xFFEC4899),
    characters: const [
      {'name': 'Lumi', 'gender': 'female'},
      {'name': 'Pip', 'gender': 'male'},
      {'name': 'Willow', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('lumi'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'High above the winding green valleys, on a meadow made entirely of soft sunlit clouds, pranced a little white unicorn named Lumi with a pastel mane and a tiny shimmering horn.',
      'Every morning, the elder unicorns painted sparkling sunrise streaks across the sky so the children down in Blossom Village would wake up smiling.\n"One day I want to paint the biggest, brightest double rainbow anyone has ever seen!" Lumi cheered happily, hopping across a fluffy cloud puff.',
      'Lumi focused hard and tapped her tiny horn against a passing cloud, but only a single tiny pink polka dot appeared before fading away.',
      'She lowered her silver ears and sighed softly, watching the elder unicorns glide effortlessly through ribbons of gold.',

      // Scene 2 (Pages 4-7)
      'Later that afternoon, heavy grumpy gray rain clouds rolled in across Blossom Village, hiding the sun and making every roof and flower look gloomy.',
      'Lumi looked down through the misty clouds with worried eyes.\n"Oh no! The storm clouds soaked up all the sunshine, and the elder unicorns are already miles away on the far side of the mountains! How will the village children see a rainbow?" Lumi cried sadly.',
      'With a tiny fluttering buzz, a cheerful boy fairy named Pip zoomed up on glowing green leaf wings, holding a wooden sky-paintbrush twice his size.\n"Do not give up yet, Lumi! I am Pip, the Cloud Painter’s apprentice, and I know where the Sky Pond keeps fresh rainbow colors!" Pip shouted excitedly.',
      '"Really, Pip? Do you think a little unicorn like me can truly paint away a whole gray storm?" Lumi whispered hopefully.',

      // Scene 3 (Pages 8-11)
      'With Pip riding snugly behind her sparkling ears, Lumi leaped bravely from cloud to cloud toward the high crystalline peaks of Sunset Ridge.',
      'Chilly raindrops splashed against their noses, and a booming rumble of thunder rolled softly across the distant sky.\n"Whoa! Hold onto my mane, Pip—that thunder sounded super loud! Are you sure we are going the right way?" Lumi whispered nervously.',
      'Pip pointed his wooden brush forward where a warm rosy shimmer pierced right through the silver mist.\n"You are doing great, Lumi! Look straight ahead—the Crystal Sky Pond is glowing like liquid gold!" Pip cheered warmly.',
      'Softly, Lumi’s hooves touched down beside a mirror-bright mountain pond where floating droplets of crimson, gold, emerald, and violet danced like fireflies.',

      // Scene 4 (Pages 12-15)
      'Gliding gracefully across the luminous water was Lady Willow, a snow-white elder swan wearing a delicate crown of silver stars.',
      'Willow dipped her elegant neck and smiled warmly at the young unicorn and her tiny fairy companion.\n"Welcome, gentle Lumi, and brave Pip. Only those who wish to brighten someone else’s day can find the Crystal Sky Pond," Willow said softly.',
      'Lumi stepped carefully to the glowing shoreline.\n"Lady Willow, Blossom Village is covered in dark gray clouds, and I want to paint them a warm rainbow—but my horn only makes tiny sparkles!" Lumi confessed shyly.',
      'Willow gently touched Lumi’s horn with a glowing feather dipped in liquid sunset light.\n"Magic does not grow from size, little Lumi—it grows from joy and courage. Dip your horn gently, run with all your heart, and let your colors fly!" Willow encouraged kindly.',

      // Scene 5 (Pages 16-19)
      'As Lumi dipped her horn into the shimmering pond, seven radiant ribbons of pure watercolor light swirled around her pastel mane like a glowing cape.',
      '"Ready, Lumi? Let us race straight across those grumpy gray storm clouds and paint the sky bright again!" Pip shouted joyfully, waving his paintbrush high.',
      'With a joyful leap, Lumi galloped right through the heavy mist! Everywhere her hooves touched, sweeping arches of ruby red, tangerine, sunshine yellow, emerald, sky blue, and violet burst across the clouds!\n"Look behind us, Pip! It is working—the gray clouds are turning into cotton candy and golden light!" Lumi laughed cheerfully.',
      'Pip swirled his brush through the trailing sparkles, scattering tiny twinkling stars along the very edge of the glowing arch.',

      // Scene 6 (Pages 20-23)
      'Down in Blossom Village, children ran out into the sunny gardens clapping and pointing up at the most breathtaking double rainbow ever painted across the heavens.',
      'Lady Willow glided gracefully beside Lumi and Pip on a glowing golden cloud.\n"Look at the smiles you brought to every home down below, Lumi. You are now a true Master Cloud Painter," Willow beamed proudly.',
      '"We did it together, Pip! I could never have found the Sky Pond without my bravest fairy friend!" Lumi cheered with pure happiness.',
      '"And whenever the rain tries to make the valley gloomy again, we will be ready to paint the sky bright together!" Pip laughed joyfully beneath the shimmering double rainbow.',
    ],
  ),

  // ── 7. CAPTAIN WHISKERS & THE GOLDEN MAP (PIRATES & MYSTERY) ─────────────
  PredefinedStory(
    id: 'captain_whiskers_map',
    title: 'Captain Whiskers & the Golden Map',
    description: 'Set sail with Captain Whiskers the brave kitten, Cleo the detective fox, and Barnacle the parrot to crack a glowing treasure mystery!',
    category: 'Pirates & Mystery',
    coverEmoji: '🏴‍☠️',
    themeColor: const Color(0xFFD97706),
    characters: const [
      {'name': 'Whiskers', 'gender': 'male'},
      {'name': 'Cleo', 'gender': 'female'},
      {'name': 'Barnacle', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('whiskers'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'Aboard a cheerful wooden sailing ship called the Sunny Paw stood the bravest orange tabby kitten on the turquoise sea—Captain Whiskers, wearing a tilted blue captain hat and a bright red bandana.',
      'Wind snapped happily through the striped sails as gentle turquoise waves rocked the deck.\n"Ahoy, crew! The morning breeze is fresh, the compass is shining, and today feels like the finest day for a grand mystery adventure!" Whiskers shouted cheerfully.',
      'Suddenly, a bright green parrot named Barnacle swooped down from the crow’s nest clutching a glowing glass bottle in his claws.\n"Squawk! Bottle ahoy, Captain Whiskers! It was bobbing right beside the Candy Reef, and there is shiny golden parchment rolled inside!" Barnacle squawked excitedly.',
      'Whiskers gently popped the cork and unrolled a gleaming golden map covered in mysterious sparkling riddles and tiny paw-print trails.',

      // Scene 2 (Pages 4-7)
      'Inside the lantern-lit captain’s cabin, clever red fox detective Cleo adjusted her plaid scarf and held her brass magnifying glass over the glowing parchment.',
      'Cleo’s amber eyes widened as hidden ink shimmered beneath the warm lantern glow.\n"Aha! Look closely, Whiskers! This is the legendary Map of Whispering Cove—it leads to the Lost Chest of Golden Storybooks!" Cleo exclaimed excitedly.',
      '"A whole chest of magical golden storybooks? Wait—why does the riddle say only clever friends who share can unlock the cave?" Whiskers asked curiously.',
      '"Squawk! Because greedy pirates always skip the clues and get tangled in palm vines! Follow Cleo’s magnifying glass and we cannot miss!" Barnacle chuckled loudly.',

      // Scene 3 (Pages 8-11)
      'With Cleo charting the course and Barnacle spotting shoals from the mast, the Sunny Paw sailed smoothly past towering emerald island cliffs and shimmering waterfalls.',
      'As they approached the sandy crescent bay of Whispering Cove, a thick mist curled mysteriously around the palm trees.\n"Ooh, this island looks awfully quiet... what if the ancient cave guards are giant ticklish crabs?" Barnacle whispered nervously, puffing out his green feathers.',
      'Captain Whiskers adjusted his blue hat and puffed out his tiny orange chest bravely.\n"Do not fret, Barnacle! A good captain stays calm in every fog—and with Cleo’s smart detective brain, no riddle can stop our crew!" Whiskers laughed warmly.',
      'Drop went the shiny brass anchor, and all three friends rowed ashore onto warm golden sand lined with pearly seashells.',

      // Scene 4 (Pages 12-15)
      'Cleo knelt down on the soft beach, squinting through her magnifying glass until she spotted faint glowing golden paw prints leading between two giant palm trees.\n"Shhh, look right here! The map’s first clue points toward the Singing Seashell Archway—every third shell hums a note when you tap it!" Cleo whispered eagerly.',
      'Whiskers tapped the giant pink shells gently—ting, tang, tong!—and immediately a glowing line of golden sand shimmered toward a hidden vine-draped crystal cave.\n"Brilliant detective work, Cleo! You solved the musical riddle on the very first try!" Whiskers cheered happily.',
      '"Squawk! Follow the golden sand trail, mateys! Adventure is right behind those sparkling emerald vines!" Barnacle shouted loudly, fluttering ahead.',
      'Stepping softly inside the sunlit crystal cavern, the friends gasped in wonder at rainbow light bouncing off hundreds of sparkling quartz walls.',

      // Scene 5 (Pages 16-19)
      'Resting on a mossy stone pedestal in the center of the crystal cave sat an ornate wooden treasure chest fastened with a heart-shaped brass lock.',
      'Cleo read the golden inscription carved across the lid.\n"Listen to this final riddle, Whiskers: What treasure grows bigger every single time you give it away?" Cleo read thoughtfully.',
      'Whiskers thought for a moment, smiled at his two loyal friends, and spoke with a warm heart.\n"Friendship! And stories! When you share a story with a friend, both of you get to keep it forever!" Whiskers called out warmly.',
      'Click! With a chime like silver bells, the heart-shaped lock sprang open, and dozens of glowing golden storybooks floated gently upward in a swirl of starry light!',

      // Scene 6 (Pages 20-23)
      'As the sunset painted the beach in warm amber and rose, Captain Whiskers, Cleo, and Barnacle invited all the friendly island monkeys, turtles, and rabbits around a cozy lantern bonfire.',
      'Whiskers opened the brightest golden storybook and began reading aloud while shimmering picture clouds floated softly above the flames.\n"Look how happy everyone is, Whiskers! This truly is the greatest treasure on all the seven seas!" Cleo laughed with pure joy.',
      '"Squawk! And not a single grumpy pirate in sight—just warm cocoa, cozy lanterns, and the finest crew in the world!" Barnacle cheered happily.',
      '"To friendship, clever mysteries, and brand new horizons tomorrow—ahoy, my friends!" Captain Whiskers cheered beneath the twinkling island stars.',
    ],
  ),

  // ── 8. ZARA & THE WHISPERING EMERALD JUNGLE (JUNGLE & SUPERHEROES) ───────
  PredefinedStory(
    id: 'zara_emerald_jungle',
    title: 'Zara & the Whispering Emerald Jungle',
    description: 'Leap into action with Zara the star-boot hero, Kiko the red panda, and Queen Raya to save the Emerald Jungle’s sparkling waterfall!',
    category: 'Jungle & Superheroes',
    coverEmoji: '🦸',
    themeColor: const Color(0xFF059669),
    characters: const [
      {'name': 'Zara', 'gender': 'female'},
      {'name': 'Kiko', 'gender': 'male'},
      {'name': 'Raya', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('zara'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'At the sunlit edge of the Whispering Emerald Jungle stood a brave young girl named Zara, wearing her bright red superhero cape and magical golden star boots that glowed whenever someone needed help.',
      'Colorful toucans chattered high in the giant canopy as Zara’s golden boots suddenly pulsed with a warm amber chime.\n"Aha! My Star Boots are glowing! That means a friend deep inside the Emerald Jungle needs a helping hand!" Zara shouted bravely.',
      'She tightened her red cape, checked her compass watch, and bounded gracefully down the mossy fern trail in sparkling golden leaps.',
      'Every step left tiny twinkling footprints that faded softly into the lush green jungle mist.',

      // Scene 2 (Pages 4-7)
      'Beside a mossy fallen log surrounded by dancing golden fireflies sat a fluffy little red panda named Kiko, nervously wrapping his striped tail around his paws.',
      'Zara landed gently nearby and knelt down with a warm, friendly smile.\n"Hello there, little friend! My name is Zara. Why do you look so worried?" she asked gently.',
      'Kiko looked up with wide glistening eyes and pointed toward the distant emerald cliffs.\n"Oh, Zara! Last night’s big rainstorm rolled giant boulders right across the Sky Waterfall! Now the river is running dry, and all the jungle orchids and baby monkeys are getting so thirsty!" Kiko cried sadly.',
      '"Do not worry one bit, Kiko! Come with me—together we will climb up to the Sky Waterfall and get the river singing again!" Zara cheered warmly.',

      // Scene 3 (Pages 8-11)
      'To reach the upper cliffs, Zara and Kiko had to cross a long wooden rope bridge swaying gently above the sparkling emerald canyon.',
      'When a playful breeze rocked the wooden planks, Kiko froze halfway across and gripped the rope tightly.\n"Whoa! It is so high up here, Zara! My knees are wobbling—what if I slip?" Kiko whispered, trembling with fear.',
      'Zara turned right back, held out her steady hand, and smiled calmly.\n"Look at me, Kiko, not down at the canyon! Take one steady step at a time right beside me—real heroes feel nervous too, and we face scary bridges together!" Zara encouraged softly.',
      'Taking a deep brave breath, Kiko stepped forward paw by paw until both friends leaped safely onto the flower-covered ledge on the far side, cheered on by fluttering blue butterflies!',

      // Scene 4 (Pages 12-15)
      'Waiting peacefully beside the dry rocky riverbed was Queen Raya, a majestic gentle elephant wearing a crown woven from bright hibiscus blossoms.',
      'Raya lifted her trunk in a warm royal greeting as Zara and Kiko hurried up to the giant mossy boulder blocking the waterfall.\n"Welcome, brave Zara, and kind little Kiko! I pushed this heavy stone with all my might, yet it is wedged tightly by a hidden root underneath," Raya explained kindly.',
      'Zara inspected the boulder closely, tapping her chin as her golden boots glowed brighter.\n"Aha! If Queen Raya lifts from the left side and I boost from the right with my Star Boots, we just need someone super nimble to pull the tangled vine loose underneath!" Zara exclaimed excitedly.',
      'Kiko puffed out his fluffy chest and grinned brightly.\n"I may be small, but I am the fastest vine-untangler in the whole rainforest! Count me in!" Kiko shouted bravely.',

      // Scene 5 (Pages 16-19)
      'On the count of three, the three heroes combined their strengths in perfect harmony.',
      '"One... two... THREE—HEAVE!" Zara shouted loudly as her golden star boots blazed with bright warm light and Queen Raya leaned her mighty shoulder gently against the mossy rock.',
      'Just as the boulder tilted upward an inch, Kiko darted smoothly underneath, tugged the tangled root free with a quick pop, and rolled safely back out!\n"Got it! Let her roll, friends!" Kiko cheered triumphantly.',
      'With a mighty splash, the giant boulder rolled safely aside onto the grassy bank—and a glorious torrent of crystal-clear sparkling water rushed joyfully down the Emerald Waterfall!',

      // Scene 6 (Pages 20-23)
      'Within moments, mist painted vivid rainbows over the flowing river as thirsty orchids bloomed bright crimson and gold and baby monkeys cheered from the treetops.',
      'Queen Raya gently lifted both Zara and Kiko high on her trunk so they could see the whole sunlit emerald rainforest thriving again.\n"Today you showed that true superhero power is never about fighting alone—it is about kindness, courage, and lifting each other up!" Queen Raya declared warmly.',
      'Kiko hugged Zara’s red cape with a huge grin.\n"Thank you for helping me cross that scary bridge, Zara! I feel like a jungle superhero too now!" Kiko laughed happily.',
      '"You ARE a hero, Kiko! Anytime the Emerald Jungle calls, we will always be ready for our next adventure together!" Zara cheered proudly beneath the glowing waterfall rainbow.',
    ],
  ),

  // ── 9. MILO AND THE MOONLIGHT EXPRESS (6 FLUX SCENES) ────────────────────
  PredefinedStory(
    id: 'milo_moonlight_train',
    title: 'Milo and the Moonlight Express',
    description: 'Milo boards a glowing silver train that rides on clouds of starlight with Conductor Toby the Bear!',
    category: 'Bedtime 🌙',
    coverEmoji: '🚂',
    themeColor: const Color(0xFF4F46E5),
    characters: const [
      {'name': 'Milo', 'gender': 'male'},
      {'name': 'Maya', 'gender': 'female'},
      {'name': 'Conductor Toby', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('milo'),
    pages: const [
      'As the grandfather clock chimed nine, little Milo looked out his bedroom window and gasped with wonder. Floating right beside his balcony was a gleaming silver steam train resting on a track of fluffy silver clouds!',
      '"All aboard the Moonlight Express! Ticket holders for the Dreamland Starlight Tour, step right in!" boomed Conductor Toby, a friendly brown bear wearing a velvety red uniform and a shiny brass cap.',
      'Inside the cozy mahogany carriage, Milo sat beside his sister Maya as Conductor Toby poured cups of sparkling marshmallow cocoa.\n"Drink up, young travelers! Tonight our cloud tracks split into three magical destinations!" Maya cheered with sparkling eyes.',
      'Soon the train glided to a shimmering cloud crossroads high above the sleeping world.\n"Where shall we steer the engine tonight, Milo? The Moon-Whale Lagoon, the Candy Comet Bridge, or the Starlight Clocktower?" asked Conductor Toby, tipping his cap.',
      'Milo pointed toward the glowing Moon-Whale Lagoon, where a gentle sapphire whale swam through purple starry clouds right beside their open observation deck.\n"Look how high she jumps! She is singing a lullaby to the constellations!" Milo laughed happily.',
      'Next they crossed the Candy Comet Bridge and helped wind the golden Starlight Clocktower so morning dreams would arrive on time.\n"Thank you for keeping the night sky shining bright, Milo and Maya! Sweet dreams until our next journey!" waved Conductor Toby as the train tucked Milo safely back into bed.',
    ],
  ),

  // ── 10. PRINCESS ARIA AND THE CRYSTAL HARP (6 FLUX SCENES) ───────────────
  PredefinedStory(
    id: 'princess_aria_crystal_harp',
    title: 'Princess Aria and the Crystal Harp',
    description: 'Princess Aria and her snow-fox Frosty play a magical crystal harp to awaken the frozen aurora waterfall!',
    category: 'Magic & Fairy 🧚',
    coverEmoji: '👑',
    themeColor: const Color(0xFF9333EA),
    characters: const [
      {'name': 'Princess Aria', 'gender': 'female'},
      {'name': 'Sir Cedric', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('aria'),
    pages: const [
      'High in the Frostflower Kingdom, young Princess Aria walked through the winter palace garden carrying her heirloom crystal harp while Frosty, her tiny white snow-fox, trotted happily beside her lavender gown.',
      '"Look at the Grand Aurora Waterfall, Princess Aria! The winter wind froze its melody overnight, and without its song the northern lights cannot dance!" said Sir Cedric, pointing toward the silent glittering valley.',
      'Every time Aria plucked a string on her crystal harp, glowing musical notes drifted into the air like warm golden snowflakes.\n"The harp remembers three ancient chords, Cedric! Which path should we follow to awaken the valley?" Princess Aria asked thoughtfully.',
      'At the entrance to the Crystal Cavern, three shimmering trails awaited: the Rainbow Ice Bridge, the Silver Icicle Bell Sanctuary, and the Snowy Owl Peak.',
      'Aria stepped onto the Rainbow Ice Bridge and played a gentle, soaring arpeggio on her crystal harp.\n"Listen! The silver icicle bells are chiming back in harmony, and the frozen waterfall is beginning to sparkle and flow!" cheered Sir Cedric with joy.',
      'With one final golden chord from Starlight Peak, ribbons of emerald, violet, and rose aurora light blossomed across the night sky.\n"Music and kindness can warm even the coldest winter night!" Princess Aria smiled as Frosty curled purring in her arms.',
    ],
  ),

  // ── 11. SUNNY SQUIRREL'S GOLDEN ACORN BAKERY (6 FLUX SCENES) ─────────────
  PredefinedStory(
    id: 'sunny_squirrel_acorn_bakery',
    title: 'Sunny Squirrel\'s Golden Acorn Bakery',
    description: 'Chef Sunny the squirrel bakes warm cinnamon acorn pies inside a hollow oak tree for the Autumn Harvest Feast!',
    category: 'Animals 🐾',
    coverEmoji: '🐿️',
    themeColor: const Color(0xFFD97706),
    characters: const [
      {'name': 'Sunny', 'gender': 'male'},
      {'name': 'Pippa', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('sunny'),
    pages: const [
      'Inside the trunk of the oldest oak tree in Maplewood Forest, Sunny the red squirrel tied on his snowy white chef apron and dusted his paws with sweet golden acorn flour.',
      '"Today is the Autumn Harvest Festival, and everyone in the woodland village is counting on our warm cinnamon acorn muffins and honey-berry pies!" Sunny announced cheerfully as he opened the bakery shutters.',
      'His best friend Pippa, a cheerful pink hedgehog carrying a woven willow basket, scampered through the door.\n"Oh Sunny, they smell delicious! Wait—the wooden footbridge over Babbling Brook is flooded with autumn leaves! How will we deliver the festival pastries on time?" Pippa gasped.',
      'Standing by the sparkling forest stream, Sunny spotted three clever ways across: a giant walnut-shell sailboat, a mossy stepping-stone trail, and a whimsical maple-leaf hot-air basket.',
      '"Hop aboard the walnut-shell sailboat, Pippa! Hold the three-tier golden acorn cake steady while I steer with this cinnamon-stick paddle!" Sunny laughed as they glided smoothly across the sunlit water.',
      'Underneath a canopy of glowing forest lanterns, badgers, bunnies, and chipmunks cheered as Sunny placed the golden acorn cake at the center of the banquet table.\n"To Chef Sunny and Pippa—the sweetest bakers in Maplewood Forest!" everyone cheered together.',
    ],
  ),

  // ── 12. CAPTAIN COSMO AND THE COMET PUP (6 FLUX SCENES) ──────────────────
  PredefinedStory(
    id: 'captain_cosmo_comet_pup',
    title: 'Captain Cosmo and the Comet Pup',
    description: 'Young astronaut Captain Cosmo and Comet, a glowing stardust puppy, rescue a sleepy baby star in the Rainbow Nebula!',
    category: 'Space 🚀',
    coverEmoji: '☄️',
    themeColor: const Color(0xFF0284C7),
    characters: const [
      {'name': 'Captain Cosmo', 'gender': 'male'},
      {'name': 'Lieutenant Nova', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('cosmo'),
    pages: const [
      'On the sparkling surface of Asteroid B-612, young Captain Cosmo adjusted his bright orange spacesuit helmet and scratched behind the ears of Comet, his playful stardust puppy whose tail left trails of silver sparkles.',
      'Inside their bubble-dome starship, Lieutenant Nova pointed at the holographic star map.\n"Captain Cosmo! A tiny baby golden star drifted out of the Rainbow Nebula Nursery, and its light is getting sleepy!" she reported urgently.',
      'Comet gave a cheerful bark and pressed his glowing nose against the observation window, where three cosmic wonders floated ahead: the Musical Crystal Asteroid Ring, the Zero-Gravity Space Greenhouse, and the Purple Nebula Cradle.',
      '"Let us follow Comet across the Musical Crystal Asteroids! His stardust nose can sniff out any lost star in the galaxy!" Captain Cosmo declared, firing the gentle starlight thrusters.',
      'As Comet bounded across the floating crystal asteroids, each stone chimed like a celesta bell, guiding them straight to the zero-gravity greenhouse where the sleepy baby star was hiding among glowing rainbow space-flowers.',
      '"We found you, little star! Let us tuck you right back into your warm Purple Nebula Cradle," Lieutenant Nova smiled softly as the baby star flared with happy golden light and lit up the entire quadrant.',
    ],
  ),

  // ── 13. PROFESSOR HODGE AND THE BACKWARDS CLOCK (6 FLUX SCENES) ──────────
  PredefinedStory(
    id: 'professor_hodge_time_clock',
    title: 'Professor Hodge and the Backwards Clock',
    description: 'Professor Hodge the hedgehog and Tilly the dormouse fix the Grand Village Clocktower when time starts floating backwards!',
    category: 'Mystery 🔍',
    coverEmoji: '🕰️',
    themeColor: const Color(0xFFB45309),
    characters: const [
      {'name': 'Professor Hodge', 'gender': 'male'},
      {'name': 'Tilly', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('hodge'),
    pages: const [
      'In his cozy brass-and-mahogany workshop, Professor Hodge the hedgehog polished his round spectacles and peered closely at a pocket watch that was ticking—"Tock-tick! Tock-tick!"—completely backwards!',
      'Just then, clever little Tilly the dormouse tumbled through the doorway giggling as floating bubbles of backwards time lifted teacups, acorns, and storybooks gently toward the ceiling.\n"Professor Hodge! The Grand Village Clocktower lost its ruby balance spring, and morning is turning back into yesterday!" Tilly exclaimed.',
      'Grabbing his leather tool satchel, Professor Hodge hurried with Tilly up the spiral stairs of the Grand Clocktower until they reached three intricate clockwork doors: the Golden Pendulum Chamber, the Starlight Sundial Roof, and the Mechanical Bird Belfry.',
      '"Quickly, Tilly! Pass me the tiny brass wrench while we swing across on the Golden Pendulum to reach the center gear!" Professor Hodge called out bravely.',
      'With a nimble twist of her paws, Tilly clicked the glowing ruby gear back into place and aligned the crystal sundial on the rooftop just as the first golden rays of sunrise touched the cobblestone village.',
      '"Dong! Ding! Dong!" chimed the Grand Clocktower in cheerful forward time as mechanical songbirds showered rainbow confetti over the cheering villagers below.\n"Right on time, my brilliant young apprentice!" beamed Professor Hodge.',
    ],
  ),

  // ── 14. BELLA BUTTERFLY AND THE LANTERN TREE (6 FLUX SCENES) ─────────────
  PredefinedStory(
    id: 'bella_butterfly_lanterntree',
    title: 'Bella Butterfly and the Lantern Tree',
    description: 'Bella the glowing blue-and-gold butterfly and Jasper the firefly relight the ancient Willow Lantern Tree before twilight falls!',
    category: 'Magic & Fairy 🧚',
    coverEmoji: '🦋',
    themeColor: const Color(0xFF0D9488),
    characters: const [
      {'name': 'Bella', 'gender': 'female'},
      {'name': 'Jasper', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('bella'),
    pages: const [
      'At the heart of Whispering Willow Dell stood the ancient Lantern Tree, whose hundreds of silk paper lanterns guided nocturnal forest babies safely home every evening.',
      'Bella, a radiant blue-and-gold butterfly with shimmering wings, fluttered beside her friend Jasper the green firefly.\n"A playful evening breeze blew out the high branches of the Lantern Tree, Jasper! We need to gather three sparks of twilight glow before the stars come out!" Bella said gently.',
      'Flapping along the mossy fairy trail, Bella and Jasper arrived at three enchanted garden gates: the Mirror Lily Pond, the Whispering Mushroom Ring, and the Crystal Dewdrop Conservatory.',
      '"Let us dance across the Mirror Lily Pond first! When our wings reflect in the water, the pink water-lilies release warm golden pollen sparks!" Jasper cheered, flashing his emerald tail-light.',
      'Tiny woodland fairies joined in from the Whispering Mushroom Ring, singing a soft twilight chorus that lifted clouds of glowing golden sparkles straight up into the highest willow branches.',
      'One by one, all three hundred paper lanterns flickered to life until the ancient Lantern Tree shone like a warm miniature sun in the night forest.\n"Now every creature in the woods has a bright path home!" Bella smiled happily.',
    ],
  ),

  // ── 15. ZIGGY DINO'S VOLCANO BAND (6 FLUX SCENES) ────────────────────────
  PredefinedStory(
    id: 'ziggy_dino_volcano_band',
    title: 'Ziggy Dino\'s Volcano Band',
    description: 'Ziggy the baby T-Rex and his prehistoric dinosaur band calm a rumbling volcano with a joyful jungle rhythm!',
    category: 'Funny 😂',
    coverEmoji: '🦖',
    themeColor: const Color(0xFF16A34A),
    characters: const [
      {'name': 'Ziggy', 'gender': 'male'},
      {'name': 'Ruby', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('ziggy'),
    pages: const [
      'In the sunny Fern Valley, Ziggy wasn\'t like other T-Rexes—instead of roaring scary roars, he loved tapping cheerful melodies on a colorful xylophone made of painted hollow logs!',
      'With Ruby the purple triceratops keeping beat on her coconut drums and Pterry the yellow pterodactyl tootling a bamboo leaf-flute, the prehistoric trio practiced every afternoon.\n"Uh-oh, Ziggy! Mount Rumble is having the grumbly hiccups again!" Ruby gasped as the volcano let out a loud "BURP-RUMBLE!"',
      '"Mount Rumble isn\'t angry—he just wants to join our band, Ruby! We need to find the best stage so he can hear our rhythm!" Ziggy grinned, tapping his xylophone mallets together.',
      'At the foot of the mountain stood three concert stages: the Echoing Amethyst Crystal Cave, the Giant Redwood Log Amphitheater, and the Palm-Tree Lagoon.',
      'Ziggy led the band into the Amethyst Crystal Cave and struck up a bouncy, toe-tapping jungle marimba groove that echoed through the purple stalactites in waves of colorful light.\n"Keep drumming, Ruby! Look—the volcano is tapping along to our beat!" Ziggy shouted joyfully.',
      'Instead of smoke, Mount Rumble puffed giant sparkling rainbow bubble-rings high into the sunset sky in perfect four-four time while every dinosaur in Fern Valley danced and clapped!',
    ],
  ),

  // ── 16. MARINA DOLPHIN AND THE PEARL CROWN (6 FLUX SCENES) ───────────────
  PredefinedStory(
    id: 'marina_dolphin_pearl_crown',
    title: 'Marina Dolphin and the Pearl Crown',
    description: 'Marina the silver-blue dolphin and Sammy the seahorse search the coral kingdom for the glowing Harmony Pearl!',
    category: 'Ocean 🌊',
    coverEmoji: '🐬',
    themeColor: const Color(0xFF0891B2),
    characters: const [
      {'name': 'Marina', 'gender': 'female'},
      {'name': 'Sammy', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('marina'),
    pages: const [
      'Beneath the turquoise waves of Sunbeam Reef, Marina the silver-blue dolphin wore a tiny crown of sea-pearls as she somersaulted through the coral palace gardens with Sammy, a cheerful red seahorse.',
      'When they swam into the Royal Clam Courtyard, they found gentle old Coralie the sea-turtle looking worried.\n"Oh Marina! A playful ocean current rolled the glowing Harmony Pearl right off the clam throne just before the Undersea Lantern Parade!" Sammy cried out.',
      'Following a trail of shimmering golden bubbles, Marina and Sammy reached an underwater crossroads lit by bioluminescent jellyfish: a Sunken Pirate Galleon, a Spinning Kelp-Forest Carousel, and a Warm Bubble Geyser.',
      '"Listen with your dolphin sonar, Marina! Do you hear that giggly ticking sound coming from the Sunken Pirate Galleon?" Sammy asked excitedly.',
      'Swimming inside the coral-covered galleon cabin, Marina found Ollie the friendly eight-armed octopus juggling the glowing Harmony Pearl alongside shiny seashells.\n"We would love for you to juggle in the Royal Parade, Ollie—will you help us carry the Harmony Pearl back to the throne?" Marina asked kindly.',
      'Soon the Harmony Pearl rested back on the giant clam throne, bathing the entire coral kingdom in warm golden light while Ollie, Sammy, and Marina led the happiest Undersea Parade ever!',
    ],
  ),

  // ── 17. BOLT BUNNY'S SUPER SCOOTER RACE (6 FLUX SCENES) ──────────────────
  PredefinedStory(
    id: 'bolt_bunny_super_scooter',
    title: 'Bolt Bunny\'s Super Scooter Race',
    description: 'Speedy white rabbit Bolt and mechanic cat Daisy discover that teamwork and kindness win the Meadowbrook Grand Prix!',
    category: 'Animals 🐾',
    coverEmoji: '🛴',
    themeColor: const Color(0xFFEA580C),
    characters: const [
      {'name': 'Bolt', 'gender': 'male'},
      {'name': 'Daisy', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('bolt'),
    pages: const [
      'In Meadowbrook Village, no bunny loved speed quite like Bolt! Wearing his favorite teal racing goggles, he polished his mint-green wooden scooter at the starting line of the annual Meadowbrook Grand Prix.',
      'His pit-crew chief Daisy, a clever ginger cat wearing mechanic overalls, tightened the front axle.\n"Your carrot-powered turbo wheels are tuned to perfection, Bolt! Remember, a true champion watches out for every racer on the course!" Daisy purred encouragingly.',
      'With a wave of the checkered flag, the scooters zoomed off down the cobblestone hill toward the three-way valley split: the Tulip Windmill Shortcut, the Giant Pumpkin-Patch Jump, and the Covered Wooden Bridge.',
      'Bolt banked smoothly past the spinning Tulip Windmills as colorful petals swirled in the breeze—until he spotted Toby Tortoise stopped beside the Giant Pumpkin Patch with a wobbly wooden wheel!',
      '"Hold on, Toby! A race is only fun when everyone can finish!" Bolt called out, hopping off his scooter to share his spare cotter-pin and helping Toby steady his handlebars.',
      'Side by side, Bolt and Toby rolled across the finish line together to thunderous cheers, and Daisy presented all three friends with the giant Golden Carrot Trophy for Good Sportsmanship!',
    ],
  ),

  // ── 18. OLIVER OWL'S BEDTIME CLOUD PILLOW (6 FLUX SCENES) ────────────────
  PredefinedStory(
    id: 'oliver_owl_bedtime_cloud',
    title: 'Oliver Owl\'s Bedtime Cloud Pillow',
    description: 'Fluffy baby owl Oliver and Pip the field mouse sail a willow-basket bed across lavender dream clouds under the stars!',
    category: 'Bedtime 🌙',
    coverEmoji: '🦉',
    themeColor: const Color(0xFF6366F1),
    characters: const [
      {'name': 'Oliver', 'gender': 'male'},
      {'name': 'Mother Moon', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('oliver'),
    pages: const [
      'Up in the silver moonbeam oak tree, fluffy baby owl Oliver put on his starry blue nightcap and fluffed his marshmallow-soft cloud pillow for bedtime.',
      'Just then, his tiny neighbor Pip the field mouse climbed up carrying a woven willow basket.\n"Oliver, the evening breeze tied a silver balloon-cloud to my basket! Let us float up and collect three sweet dreams before we go to sleep!" Oliver hooted softly with delight.',
      'Drifting gently into the pastel lavender sky, Oliver and Pip glided past three sleepy sky islands: the Lullaby Harp Cloud, the Warm Starlight Dipper, and the Constellation Quilt Loom.',
      'On the pink Lullaby Harp Cloud, the night breeze strummed golden strings that hummed a peaceful melody while twinkling firefly stars swayed in rhythm.',
      'Above them, Mother Moon smiled warmly and sprinkled shimmering silver stardust over their cloud pillow.\n"Rest your wings, little Oliver and Pip, and wrap yourselves in this warm patchwork quilt of starlight," Mother Moon sang in a soothing lullaby voice.',
      'Guided by a gentle moonbeam, the willow basket floated right back into the cozy hollow of the old oak tree, where Oliver and Pip drifted fast asleep with happy smiles.',
    ],
  ),

  // ── 19. THEO THE STARGAZING TORTOISE (Space 🚀) ────────────────────
  PredefinedStory(
    id: 'theo_stargazing_tortoise',
    title: 'Theo the Stargazing Tortoise',
    description: 'Join Theo the gentle tortoise and his friends on a magical adventure through the stars to witness the Crystal Comet Shower.',
    category: 'Space 🚀',
    coverEmoji: '🐢',
    themeColor: const Color(0xFF38BDF8),
    characters: const [
      {'name': 'Theo', 'gender': 'male'},
      {'name': 'Pip', 'gender': 'female'},
      {'name': 'Commander Lyra', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('theo'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'On a tranquil evening at Starlight Ridge, Theo the tortoise gazed up with wonder. His brass goggles sparkled, reflecting the twinkling stars above. "Oh, how I dream of watching the Crystal Comet Shower!" he sighed softly.',
      'But Theo was slow, and midnight was fast approaching. "If I could only reach the stars!" he whispered. Just then, Pip, the glowing golden firefly, flickered nearby, her wings shimmering in the moonlight.',
      '"Theo!" Pip cheered excitedly, "I can help you get to the comet shower! You just need to ride a moonbeam!" Theo\'s eyes widened with hope. "A moonbeam? Oh, that sounds magical!"',
      'Just then, a wise figure appeared, Commander Lyra, the silver bunny astronaut. "I can guide you both!" she said with a warm smile. "Together, we can map the shimmering comets!"',
      // Scene 2 (Pages 4-7)
      'With excitement buzzing in the air, Pip and Lyra prepared a moonbeam glider. The glider shimmered like silver ribbons, ready for adventure. "Climb aboard, Theo!" Pip encouraged, her tiny wings glowing brightly.',
      'Theo carefully climbed onto the glider, securing his mini copper telescope backpack. "What if I fall?" he asked uncertainly. "You won’t!" Lyra replied bravely. "The moonbeam will hold you safe!"',
      'The glider lifted gently into the night sky. Theo\'s heart raced with excitement! "Woohoo! We’re flying!" he laughed warmly. Pip zipped around him, glowing brighter with each passing moment.',
      'As they soared higher, the stars began to twinkle like diamonds around them. Theo adjusted his brass goggles, marveling at the view. "Look at all the stars! It’s more beautiful than I ever imagined!"',
      // Scene 3 (Pages 8-11)
      'Suddenly, a streak of light dashed across the sky. "There it is! The Crystal Comet Shower!" Pip gasped excitedly. Commander Lyra pointed, her silver suit glinting. "Let’s map their path!"',
      'Theo pulled out his telescope, aiming at the dazzling comets. "Wow! They look like sparkling gems!" he exclaimed joyfully. Pip danced around him, her glowing wings reflecting the comet\'s brilliance.',
      '"Theo, can you see the patterns?" Lyra asked kindly, guiding him. Theo focused, breathing deeply. "Yes! They twirl and spin like a cosmic dance!" He sketched tirelessly, his heart filled with pride.',
      'The three friends worked together, laughter bubbling up like stardust. "This is the best night ever!" Theo cheered happily. "We’re a great team!" Pip sparkled, her joy lighting up the dark sky.',
      // Scene 4 (Pages 12-15)
      'Just as they finished their maps, the last comet streaked across the sky, leaving a shimmering trail. "Goodbye, comets! Thank you for showing us your beauty!" Theo waved, feeling a warm glow in his heart.',
      'Commander Lyra smiled, her wise eyes sparkling. "You did it, Theo! You reached for the stars!" She patted his shell gently. "And with friends by your side, anything is possible!"',
      'As the moonbeam glider glided back to Starlight Ridge, Theo couldn’t help but beam with happiness. "I’ll never forget this adventure!" he said gratefully. Pip twinkled, her tiny wings fluttering with delight.',
      '"And we can always dream of more adventures!" Pip replied joyfully. "Just look up at the stars, and they will guide us!" Theo nodded, remembering the magic of the night.',
      // Scene 5 (Pages 16-19)
      'Back at the ridge, the friends gathered under the starry sky. Theo looked to the heavens, feeling enchanted. "There’s so much more to discover!" he whispered softly, his heart swaying with dreams.',
      'Pip glowed warmly, her wings shimmering like the stars above. "Together, we can explore the universe!" she cheered. Commander Lyra nodded, her ears perked with excitement. "Let’s chart new paths!"',
      'As they shared their dreams, Theo felt a sense of belonging. "Thank you for believing in me!" he said, his voice filled with gratitude. "You both made this adventure unforgettable!"',
      'With a twinkle in her eye, Pip replied, "That’s what friends are for!" Commander Lyra added, "Together, we can reach for the stars and beyond!" They all looked up, ready for the next journey.',
      // Scene 6 (Pages 20-23)
      'Under the vast sky, Theo realized that even a small tortoise could dream big. "The universe is full of wonders!" he said, feeling brave. "And I have the best friends to share them with!"',
      'As the first light of dawn approached, the three friends made a promise. "We will always adventure together!" Pip declared excitedly. With hearts full of dreams, they looked toward the horizon.',
      'The sun peeked over Starlight Ridge, painting the sky with hues of pink and gold. Theo, Pip, and Commander Lyra smiled, ready for their next adventure among the stars. "To infinity and beyond!" they cheered together.',
      'And from that day on, Theo knew that with courage and friends, the stars were never too far away. Every night held a promise of new dreams and adventures, waiting just for them.',
    ],
  ),

  // ── 20. ELARA AND THE WHISPERING BRUSH (Magic & Fairy 🧚) ────────────────────
  PredefinedStory(
    id: 'elara_whispering_brush',
    title: 'Elara and the Whispering Brush',
    description: 'Join Elara and her playful ink-fox Jasper as they restore the colors of Whisper Valley for Queen Celeste\'s magical Lantern Parade.',
    category: 'Magic & Fairy 🧚',
    coverEmoji: '🎨',
    themeColor: const Color(0xFFA855F7),
    characters: const [
      {'name': 'Elara', 'gender': 'female'},
      {'name': 'Jasper', 'gender': 'male'},
      {'name': 'Queen Celeste', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('elara'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the heart of Whisper Valley, where colors danced and dreams blossomed, Elara loved to paint. With her curly brown hair bouncing as she worked, she wore her favorite lavender overalls and held a glowing golden paintbrush.',
      'One morning, a thick mist rolled in and washed all the color from the valley. Elara gasped softly, clutching her paintbrush tightly. "Where has all the magic gone?" she wondered, her heart filled with worry.',
      'Jasper, her playful turquoise ink-fox with paint-dappled paws, bounded up beside her. "Let’s find the colors, Elara!" he encouraged, his eyes sparkling with mischief. Elara smiled at her friend, feeling a spark of hope.',
      'They ventured deeper into the valley, discovering faded flowers and gray skies. As they walked, Elara whispered, "We need the Whispering Brush to bring everything back to life!" Jasper nodded eagerly, his heart racing with excitement.',
      // Scene 2 (Pages 4-7)
      'Elara and Jasper searched high and low until they found the Whispering Brush, glimmering beneath the ancient willow tree. "It looks even more magical than I imagined!" Elara exclaimed joyfully, her fingers tingling as she picked it up.',
      '"Let’s paint the valley, Jasper!" she declared, her heart filled with courage. With a swift stroke of the brush, colors began to swirl and twinkle, illuminating the once dull landscape with a gentle glow.',
      'Jasper danced around her, leaving paw prints of shimmering ink upon the ground. "Look at all the colors coming back!" he cheered happily, as flowers blossomed in radiant hues and the sky transformed into a canvas of blue.',
      'Delighted, Elara laughed warmly, and she painted a vibrant rainbow bridge that arched across the valley. "We’re creating a magical path for Queen Celeste’s Lantern Parade!" she exclaimed, her heart brimming with joy.',
      // Scene 3 (Pages 8-11)
      'As they worked, the valley filled with the songs of blooming flowers. Each brushstroke sang a note of joy, and Elara sang along, her voice mingling with the melodies. "Let’s hurry! The parade will begin soon!"',
      'Suddenly, they heard a soft voice from above. "What a beautiful sight!" It was Queen Celeste, the kind fairy queen in her shimmering teal gown, floating gracefully above them. Her eyes sparkled with delight.',
      '"Elara, you have brought back the magic!" she exclaimed, her voice filled with gratitude. "The Lantern Parade will be the brightest yet, thanks to you and your brave ink-fox!" Elara smiled, her heart swelling with pride.',
      'Elara and Jasper felt a warm glow of happiness. "We couldn’t have done it without our friends in the valley!" Elara replied bravely. The fairy queen nodded, her heart filled with love for her magical land.',
      // Scene 4 (Pages 12-15)
      'Just then, the first lanterns began to float into the sky, glowing with every color of the rainbow. Elara’s eyes widened in amazement. "Look, Jasper! They’re as vibrant as our paintings!" she cheered joyfully.',
      'Jasper jumped with excitement, his little paws dancing. "This is the best day ever!" he laughed brightly, as the lanterns twinkled like stars, illuminating the valley in a brilliant display.',
      'The valley was alive with laughter and music. Elara took a moment to admire their creation. "We painted our dreams into reality!" she said softly, feeling the warmth of the moment surround her.',
      'Queen Celeste clapped her hands in delight, her fairy magic shimmering around her. "You two have shown us the true meaning of friendship and creativity!" she declared, her smile lighting up the valley.',
      // Scene 5 (Pages 16-19)
      'As the sun began to set, casting a golden hue across the sky, Elara and Jasper watched the lanterns rise higher. "Let’s paint every color of the sunset into our hearts!" Elara suggested, her eyes sparkling.',
      'Jasper nodded, feeling inspired. "And let’s promise to always share our magic with others, just like today!" he replied, his tail flicking with excitement. Elara agreed, her heart glowing with warmth.',
      'With the Whispering Brush in hand, they painted a magnificent mural on the valley wall, capturing all the moments of their adventure. "This will remind everyone of our magical day!" Elara declared proudly.',
      'As the final lantern floated into the night sky, Queen Celeste smiled at her friends. "You have brought life back to Whisper Valley, and your hearts will forever shine as bright as these lanterns!"',
      // Scene 6 (Pages 20-23)
      'The valley was now a tapestry of colors, filled with laughter and joy. Elara took a deep breath, feeling proud of what they had accomplished together. "We did it, Jasper!"',
      'Jasper beamed with happiness, his eyes twinkling like the stars above. "Yes, Elara! We created something truly magical!" he replied excitedly, ready for more adventures ahead.',
      'As they sat on the rainbow bridge, watching the lantern parade below, Elara whispered, "This is just the beginning of our colorful journey together!" Jasper nodded, his heart full of dreams.',
      'And so, Elara and Jasper continued to paint their dreams across the canvas of Whisper Valley, knowing that magic and friendship could create a world of endless possibilities.',
    ],
  ),

  // ── 21. KOKO THE DRUMMING KOALA (Animals 🐾) ────────────────────
  PredefinedStory(
    id: 'koko_drumming_koala',
    title: 'Koko the Drumming Koala',
    description: 'Join Koko the shy koala as he discovers the magic of friendship and music in the enchanting Forest Rain Festival.',
    category: 'Animals 🐾',
    coverEmoji: '🐨',
    themeColor: const Color(0xFF10B981),
    characters: const [
      {'name': 'Koko', 'gender': 'male'},
      {'name': 'Ruby', 'gender': 'female'},
      {'name': 'Maestro Macaw', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('koko'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the heart of the bright green forest stood the Silver Eucalyptus Tree, waiting to bloom. Koko, the fluffy gray koala, sat quietly under its branches, clutching his carved bamboo bongos. He sighed, dreaming of the day he could play before a crowd.',
      'One sunny afternoon, Ruby the bright red kangaroo hopped by, her yellow scarf fluttering in the breeze. "Koko! Are you going to play at the Forest Rain Festival?" she asked with sparkling eyes. Koko looked down, his heart thumping wildly.',
      '"I get so shy when everyone watches me," Koko whispered softly, his ears drooping. Ruby smiled gently, her warm presence wrapping around him like a cozy blanket. "But your drumming can wake up the Silver Eucalyptus Tree!" she encouraged.',
      '"You\'ll never know unless you try," Ruby chirped, hopping around him excitedly. Suddenly, Maestro Macaw swooped down, his colorful feathers glistening in the sun. "I can help!" he declared, adjusting his tiny velvet conductor hat with a flourish.',
      // Scene 2 (Pages 4-7)
      'The next day, Koko, Ruby, and Maestro Macaw gathered by the Silver Eucalyptus Tree. Koko felt the weight of his bongos in his hands. "What if I freeze like before?" he asked nervously, glancing at the tree\'s sleepy branches.',
      '"Just listen to the heartbeat of the forest, Koko!" Maestro Macaw said, his wings spreading wide. "Feel the rhythm around you!" Koko took a deep breath, closing his eyes to listen to the gentle rustling leaves.',
      '"Feel that?" Ruby whispered, her eyes shining. "That\'s the magic waiting to be awakened!" Koko nodded, his heart beginning to beat in time with the soft whispers of the forest. Could he really play?',
      'With newfound courage, Koko smiled and said, "Okay! Let’s make this a team effort!" Ruby cheered, her yellow scarf dancing in the wind, while Maestro Macaw fluttered in excitement. "Together, we\'ll share the music!" he exclaimed.',
      // Scene 3 (Pages 8-11)
      'As the day of the Festival approached, they practiced every afternoon. Koko played his bongos while Ruby danced gracefully, her energy lighting up the forest. Maestro Macaw led them with dramatic flaps of his wings, his tiny conductor hat bobbing.',
      '"You’re getting better, Koko!" Ruby encouraged, clapping her paws cheerily. Koko beamed, feeling the warmth of her excitement fill him up like sunshine. "I’m still a little scared, but it’s getting easier!" he admitted with a shy smile.',
      'Then one dusky evening, Koko looked up at the glowing stars. "What if I freeze again?" he wondered aloud. Maestro Macaw perched beside him, his colorful feathers shimmering. "Trust the music in your heart, Koko! It will guide you!"',
      '"And remember, we are right here with you!" Ruby added firmly, hopping up and down in joy. Koko took a deep breath, feeling the support of his friends wrap around him like a warm hug.',
      // Scene 4 (Pages 12-15)
      'Finally, the day of the Forest Rain Festival arrived. The air was filled with excitement as forest animals gathered around the Silver Eucalyptus Tree, buzzing with anticipation. Koko felt his heart race as he stepped onto the stage.',
      'Koko looked at the crowd, his paws trembling. Suddenly, Ruby hopped beside him and smiled brightly. "Just think of us!" she whispered encouragingly. Koko nodded and glanced at Maestro Macaw, who gave him an encouraging wink.',
      'As the music began, Koko focused on the rhythm of his heartbeat, feeling the gentle thump resonate in the air. He struck the bongos, and magic flowed from his paws, wrapping around the audience like a warm blanket.',
      'The Silver Eucalyptus Tree began to shimmer as Koko played. "Look! The tree is waking up!" Maestro Macaw shouted happily. The crowd erupted into cheers, and Koko felt his heart swell with joy, realizing he was not alone.',
      // Scene 5 (Pages 16-19)
      'With each beat, the forest came alive. The leaves danced, and the animals swayed to Koko’s rhythm. Ruby twirled joyfully, and Maestro Macaw conducted with passion, his colorful feathers flashing in the sunlight.',
      'Koko felt the connection between them grow stronger, like a beautiful melody. "I’m not just playing for them; I’m playing with my friends!" he thought, a smile stretching across his face. The forest pulsed with life and laughter.',
      '"This is amazing!" Koko exclaimed, feeling the magic of the moment. Ruby cheered, jumping high into the air. "You did it, Koko!" she shouted, her yellow scarf glowing as bright as the sun.',
      '"Together, we created music that awoke the Silver Eucalyptus Tree!" Maestro Macaw declared triumphantly, his wings wide and proud. Koko grinned, realizing he had found his voice through the friendship of his two closest pals.',
      // Scene 6 (Pages 20-23)
      'As the festival ended, the Silver Eucalyptus Tree sparkled joyfully, showering everyone with colorful leaves. Koko, Ruby, and Maestro Macaw shared a warm hug, their hearts beating as one. They knew they had created something truly special.',
      '"Can you believe we did it together?" Koko asked, his eyes wide with wonder. Ruby giggled, her joyful spirit lighting up the evening. "Of course! Friendship makes the best music!" she sang.',
      '"And remember, Koko, let the rhythm of your heart guide you always!" Maestro Macaw smiled, his tiny velvet conductor hat slightly askew. Koko nodded, his heart filled with happiness and the warmth of friendship.',
      'As they watched the stars twinkle overhead, Koko knew he could share his music—shy or not. With Ruby and Maestro Macaw by his side, every beat was a celebration of the magic they created together.',
    ],
  ),

  // ── 22. PIPPIN AND THE CLOCKWORK BALLOON (Adventure 🎈) ────────────────────
  PredefinedStory(
    id: 'pippin_clockwork_balloon',
    title: 'Pippin and the Clockwork Balloon',
    description: 'Join Pippin the adventurous mouse and Wren the golden songbird as they soar through magical Cloud Islands on a clockwork balloon adventure!',
    category: 'Adventure 🎈',
    coverEmoji: '🎈',
    themeColor: const Color(0xFFF97316),
    characters: const [
      {'name': 'Pippin', 'gender': 'male'},
      {'name': 'Wren', 'gender': 'female'},
      {'name': 'Captain Brass', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('pippin'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In a cozy burrow, Pippin gazed up at the vast, blue sky, dreaming of the adventures that awaited him. His aviator leather cap sat snugly on his head, while his brass goggles sparkled in the sunlight.',
      'Nearby, Wren fluttered her golden wings, her tiny blue vest glimmering. "Pippin! Look what I found!" she chirped excitedly, holding up a sparkling patchwork balloon that shimmered with all the colors of the rainbow.',
      'Pippin’s eyes widened in delight. "A balloon! That’s perfect for an adventure!" he squeaked, his heart racing at the thought of soaring high above the fields.',
      'With a knowing smile, Wren flitted closer. "Let’s fly, Pippin! The skies are waiting!" A spark of excitement filled the burrow as they prepared for their journey.',
      // Scene 2 (Pages 4-7)
      'Up, up they went! Pippin and Wren soared through fluffy clouds, the colorful balloon lifting them higher and higher. "Look at the Cloud Islands below!" Pippin shouted, his voice filled with joy as the sunbeams danced around them.',
      'Wren chirped in delight, "It’s like a dream, Pippin!" The magical landscape below sparkled with mystery as they glided through the bright blue sky.',
      'In the distance, Captain Brass waved from his ship, a jovial badger in a patched coat. "Ahoy, young adventurers!" he called with a hearty laugh. "Enjoy your flight!"',
      'Pippin waved back, his heart swelling with excitement. "Thank you, Captain! We’re off to find treasure!" With that, their adventure truly began.',
      // Scene 3 (Pages 8-11)
      'At a shimmering brook, Pippin and Wren landed softly next to sparkling waters. Pippin knelt beside the brook, digging eagerly into the colorful rocks that glimmered like jewels beneath the surface.',
      '"Look, Wren! These rocks are beautiful!" he exclaimed, pulling out a radiant stone that sparkled in the sunlight. Wren fluttered closer, her feathers glowing with excitement.',
      '"Oh, Pippin! They’re like tiny treasures!" she gasped, her eyes wide with wonder. "Maybe we can find something special here!"',
      'Pippin nodded enthusiastically. "Let’s keep digging! There’s magic in this brook, I can feel it!" The pair continued their search, hearts full of hope.',
      // Scene 4 (Pages 12-15)
      'In a field of glowing flowers, Pippin and Wren stood amazed. The vibrant blooms swayed gently, painting the landscape with colors that sparkled like stars in the night sky.',
      '"These flowers are magical!" Wren sang, her golden voice rising above the gentle breeze. Pippin nodded, captivated by the dazzling scene around them.',
      '"Look at that one! It’s shining brighter than the others!" Pippin pointed, his eyes sparkling with curiosity. "I bet it hides the silver gear-key we need!"',
      'With determination, they approached the radiant flower. "Together, we’ll find it!" Wren cheered, her heart racing with excitement as they searched for their treasure.',
      // Scene 5 (Pages 16-19)
      'On a steep cliff against a foggy backdrop, Pippin and Wren climbed with determination etched on their faces. The wind whipped around them, but their spirits remained high as they reached the top.',
      '"We made it, Wren!" Pippin exclaimed, breathing heavily but proudly. His little heart thumped with excitement as he spotted the rusted treasure chest nestled among the rocks.',
      '"What’s inside?" Wren asked, her golden feathers ruffled by the wind. "Let’s see!" Pippin urged, rushing toward the chest, anticipation bubbling in his tummy.',
      'With a quick tug, the lid creaked open, revealing a collection of mysterious objects. "This is it! Our adventure’s climax!" he shouted, eyes shining like stars.',
      // Scene 6 (Pages 20-23)
      'At the Sky Lighthouse, a warm glow surrounded Pippin and Wren as they approached. Captain Brass stood there with open arms, a big smile on his face, ready to welcome them.',
      '"You did it, brave adventurers!" he cheered, his joyful voice echoing. Pippin and Wren exchanged glances, their hearts swelling with pride at their journey.',
      '"We had the best adventure, Captain!" Pippin squeaked, his excitement bubbling over. Wren chirped happily, "And we found treasures beyond our dreams!"',
      'As the magical sunset cast a golden hue over the scene, they celebrated their success, laughter ringing in the air. Adventure awaited them, and this was just the beginning!',
    ],
  ),

  // ── 23. NORI THE LANTERN OCTOPUS (Ocean 🌊) ────────────────────
  PredefinedStory(
    id: 'nori_lantern_octopus',
    title: 'Nori the Lantern Octopus',
    description: 'Join Nori the Lantern Octopus and her friends in a shimmering underwater adventure filled with laughter, teamwork, and glowing wonders!',
    category: 'Ocean 🌊',
    coverEmoji: '🐙',
    themeColor: const Color(0xFF06B6D4),
    characters: const [
      {'name': 'Nori', 'gender': 'female'},
      {'name': 'Coral', 'gender': 'female'},
      {'name': 'Grandpa Shell', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('nori'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the heart of the Rainbow Reef, Nori the baby octopus juggled her glowing sea-glass lanterns under the twinkling waves. "Look how they shimmer!" she cheered happily, her pearl headband shining brightly.',
      'Next to her, Coral the lavender seahorse danced with delight, her scales sparkling like diamonds in the sunlight. "Let’s make the Sunken Theater the brightest place ever!" she exclaimed, twirling gracefully.',
      'Grandpa Shell, the wise old sea turtle, watched with his tiny spectacles perched on his nose. "You girls are bringing joy to the reef!" he chuckled warmly, his voice like a gentle wave.',
      'But just then, a playful current swept through, extinguishing every sea-flower lantern in the reef. "Oh no!" gasped Nori, her tentacles drooping. "What will we do for the pageant?"',
      // Scene 2 (Pages 4-7)
      'Nori squeezed her eyes shut, thinking hard. "We can’t let the darkness win!" she declared bravely, her determination glowing like the lanterns she loved. Coral nodded, her bubbles shimmering with hope.',
      '"Let’s light up the reef using my bubbles!" Coral suggested excitedly, her voice bubbling with ideas. "With your lanterns and my glowing bubbles, we can create a magical show!"',
      'Nori grinned. "Yes! Let’s work together!" They quickly gathered all the glowing sea-glass lanterns, ready to shine brightly once more. Grandpa Shell smiled, his heart swelling with pride.',
      'With every help from Nori’s eight arms, they began to juggle and swirl the lanterns, creating a dance of light. "Look how they twinkle!" Nori laughed, her voice echoing through the water.',
      // Scene 3 (Pages 8-11)
      'As Coral released her glowing bubbles into the water, the reef lit up in shimmering bioluminescent colors. "Wow! It’s like a dream!" gasped Coral, her eyes wide with wonder.',
      '"We’re creating our own magical pageant!" cheered Nori, juggling with joy. The colors sparkled and swirled, inviting every sea creature to join in the celebration.',
      'Grandpa Shell watched with a twinkle in his eye. "You two are a perfect team!" he said, his voice warm and wise. "Together, you’ve turned a challenge into a beautiful adventure!"',
      'As the last glowing bubble popped, the entire reef pulsated with light, a dazzling display of blues, pinks, and greens. Nori and Coral gasped excitedly, their hearts full of joy!',
      // Scene 4 (Pages 12-15)
      'Finally, the time for the Sunken Theater pageant arrived. Nori and Coral stood proudly in front of their glowing creation, their hearts racing with excitement. "We did it!" whispered Nori softly.',
      'As the sea creatures gathered, gasps of awe filled the water. "Look at the shimmering lights!" sang a fish, twirling in delight. Everyone was mesmerized by the beauty of their teamwork.',
      'Grandpa Shell smiled wide. "Light shines brightest when shared with friends!" he taught, his heart swelling with love. Nori and Coral beamed, proud of what they had accomplished.',
      '"Let’s start the pageant!" Coral cheered, her voice bursting with energy. Nori nodded eagerly, ready to share their glowing creation with all their friends in the reef.',
      // Scene 5 (Pages 16-19)
      'As the pageant began, the reef sparkled with happiness. Creatures swayed and twirled, creating a symphony of colors. Nori juggled her lanterns high, each glowing with love and laughter.',
      'Coral floated beside her, releasing bubbles that burst into a thousand tiny stars. "This is the best pageant ever!" she exclaimed joyfully, her heart dancing with the lights.',
      'Grandpa Shell clapped his flippers together, proud tears glistening in his eyes. "You both illuminated our hearts and our reef!" he cheered, happiness radiating from his wise old spirit.',
      'As the final act twinkled across the reef, Nori and Coral hugged each other tightly. "We did this together!" whispered Nori softly, as the colors of their friendship glowed brighter than ever.',
      // Scene 6 (Pages 20-23)
      'With the pageant a dazzling success, Nori, Coral, and Grandpa Shell shared laughter and stories long into the night. Their hearts were full, knowing that together they could overcome anything.',
      'As stars twinkled above the ocean, Nori looked at her friends and said, "No matter how dark it gets, we’ll always find a way to shine!"',
      'Coral giggled. "And no matter how big the waves, we’ll always ride them together!" Their laughter echoed like music, wrapping the reef in warmth and unity.',
      'As they drifted into slumber, the reef shimmered with the promise of new adventures, each star a reminder of the magic they created together.',
    ],
  ),

  // ── 24. BRAMBLE BEAR'S STARLIGHT BLANKET (Bedtime 🌙) ────────────────────
  PredefinedStory(
    id: 'bramble_starlight_blanket',
    title: 'Bramble Bear\'s Starlight Blanket',
    description: 'Join Bramble Bear and Mae on a magical journey under the northern lights to create the coziest starlight blanket for Mama Tundra.',
    category: 'Bedtime 🌙',
    coverEmoji: '🐻‍❄️',
    themeColor: const Color(0xFF6366F1),
    characters: const [
      {'name': 'Bramble', 'gender': 'male'},
      {'name': 'Mae', 'gender': 'female'},
      {'name': 'Mama Tundra', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('bramble'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the soft glow of twilight, little Bramble Bear nestled in his cozy den. Wrapped in his favorite silver quilt, he sighed, wishing for the gentle twinkling of the stars to lull him to sleep.',
      'But tonight, the stars seemed to play hide-and-seek behind the clouds. Bramble peeked out, his bright eyes sparkling with wonder as he whispered, "Why won\'t the stars shine for me?"',
      'Just then, his friend Mae, the fluffy snow-hare in her rose knitted hat, hopped in beside him. "Maybe if we follow the ribbons of northern light, we can catch some starlight!" Mae suggested with a twinkle in her eye.',
      'Bramble’s face lit up. "That sounds magical! Let\'s go on an adventure!" And with a brave heart, he grabbed his quilt, ready to follow Mae into the snowy night.',
      // Scene 2 (Pages 4-7)
      'As they stepped outside, the midnight sky dazzled with ribbons of emerald and azure. "Look at all the colors!" Bramble gasped, his paws dancing with joy on the crisp, powdery snow.',
      'With each leap and bound, Mae encouraged, "Let the starlight guide us!" Together, they followed the shimmering light, weaving through the snowy meadows that sparkled like diamonds.',
      'They giggled and raced beneath the waving auroras, feeling the magic envelop them. "I’ve never felt so happy!" Bramble cheered, his heart soaring like the brilliant lights above.',
      'As they reached a clearing, the stars began to sprinkle down like soft, shimmering snowflakes. "This is it!" Mae exclaimed, dancing in delight. "Let\'s catch them all for Mama Tundra\'s loom!"',
      // Scene 3 (Pages 8-11)
      'Together, they stretched out their paws and tiny paws to gather the delicate starlight threads. The threads glimmered like silver ribbons, making their hearts flutter with excitement.',
      'Bramble filled his quilt with the magical threads, whispering to each one, "You’ll be part of something special." Mae nodded, her nose twitching with excitement, "Just imagine how happy Mama Tundra will be!"',
      'Suddenly, the wind howled softly through the trees, and they heard a familiar voice call. "Bramble! Mae! Where have you two wandered off to?" It was Mama Tundra, searching for them.',
      '"We’re catching starlight for your loom, Mama!" Bramble shouted back eagerly. He could hardly wait to show her their magical treasure.',
      // Scene 4 (Pages 12-15)
      'Mama Tundra appeared, her warm lavender shawl glowing under the stars. "Oh, my dear adventurers! You’ve brought back the wonders of the night!" she smiled, her heart swelling with love.',
      'With their starlight treasure, they hurried back to their snug den. Bramble placed the shimmering threads into Mama Tundra\'s waiting paws, excitement bubbling in his heart.',
      '"Thank you, my sweet cubs," Mama Tundra said, her voice soft as a lullaby. "These threads will make the coziest starlight blanket. You’ve made this night truly magical!"',
      'As Mama Tundra wove the starlight into the quilt, the tiny threads sparkled brighter with each gentle touch. Bramble and Mae watched, their hearts glowing with warmth and joy.',
      // Scene 5 (Pages 16-19)
      'Finally, the quilt was complete—a beautiful starlight blanket that shimmered with the magic of their adventure. "Look how it glows!" Bramble exclaimed, feeling a wave of happiness wash over him.',
      '"Now, it’s time for bed," Mama Tundra said, wrapping the quilt around them. The quilt felt soft and warm, just like love itself, as they nestled together.',
      'Bramble snuggled close to Mae, whispering, "Tonight was the best adventure." Mae nodded, her eyes drifting shut, "And we’ll have the coziest dreams under this starlight blanket."',
      'Mama Tundra sang a soft lullaby, wrapping them in the warmth of her love. Under the starlit sky, they drifted off to sleep, dreaming of more adventures to come.',
      // Scene 6 (Pages 20-23)
      'The stars winked down at them, as if to say, "Your friendship shines brighter than us all." The starlight blanket glimmered, cradling their dreams until morning light.',
      'As dawn broke, the cozy cubs stirred, awakened by the gentle sun. Bramble stretched and smiled, remembering the magical night shared with Mae and Mama Tundra.',
      '"Let’s make today another adventure!" Bramble said, his eyes sparkling in the morning light. Mae hopped in excitement, "Yes! We can play in the snow!"',
      'With hearts full of joy, they ventured out into the snowy wonderland, ready to create new memories together, forever wrapped in the warmth of love.',
    ],
  ),

  // ── 25. SIR PUDDLE'S BUBBLE BOOTS (Funny 😂) ────────────────────
  PredefinedStory(
    id: 'sir_puddle_bubble_boots',
    title: 'Sir Puddle\'s Bubble Boots',
    description: 'Join Sir Puddle and his friends on a bouncy adventure filled with laughter, delicious treats, and unexpected surprises!',
    category: 'Funny 😂',
    coverEmoji: '🐸',
    themeColor: const Color(0xFF22C55E),
    characters: const [
      {'name': 'Sir Puddle', 'gender': 'male'},
      {'name': 'Dot', 'gender': 'female'},
      {'name': 'Chef Toad', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('puddle'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the bright, colorful kingdom of Tickleton, flowers bloomed in every shade. Sir Puddle, the goofy lime-green frog, smiled joyfully as he donned his shiny tin armor and magical soap-bubble boots.',
      'These giant boots glimmered with magic, ready to take Sir Puddle on his next big adventure. "Today will be the best day ever!" he exclaimed, bouncing with excitement as sunlight glinted off his armor.',
      'As he prepared for his journey, the cheerful sounds of the kingdom filled the air. Butterflies danced around him, adding even more sparkle to the sunny day.',
      'Sir Puddle took a deep breath, imagining all the fun he would have. With a spring in his step and a wide grin on his face, he set off on his grand adventure.',
      // Scene 2 (Pages 4-7)
      'With a powerful bounce, Sir Puddle soared over a royal hedge, his bubble boots propelling him into the sky. "Whee! This is amazing!" he shouted, the wind rushing past him.',
      'Below, Dot the cheerful yellow duckling gasped in excitement. "Look at him go!" she cheered, her polka-dot raincoat flapping as she jumped up and down.',
      'Nearby, Chef Toad, the plump frog baker, watched in surprise while balancing a towering blackberry trifle on his head. "Careful, Sir Puddle!" he called out, his eyes wide.',
      'But Sir Puddle was too busy bouncing to hear Chef Toad\'s warning, his laughter echoing in the bright kingdom as he floated gracefully above.',
      // Scene 3 (Pages 8-11)
      'Suddenly, with a loud "thump," Sir Puddle landed right in front of Chef Toad! The trifle wobbled precariously on the baker\'s head. "Uh-oh!" Sir Puddle gasped, realizing his mistake.',
      'With a soft "splat," the trifle tipped over and landed right on the ground, sending berries flying everywhere. Dot couldn\'t help but giggle, pointing at the dessert disaster. "That was a silly landing!"',
      '"Oh no! My trifle!" Chef Toad cried, looking both worried and amused. He shook his head, trying not to laugh at the mess.',
      'Laughter bubbled up all around them as Sir Puddle scratched his head, feeling a mix of embarrassment and joy. "I guess I should watch where I bounce!" he chuckled.',
      // Scene 4 (Pages 12-15)
      'The scene shifted to the vibrant village square, where a joyful parade filled the streets with color. Balloons floated high above, and cheers erupted from the crowd.',
      'Sir Puddle\'s big bounce landed him right in the middle of a parade float! He quickly steadied the wobbling trifle as cheers rang out, "Hooray for Sir Puddle!"',
      'Dot and Chef Toad watched in awe, their faces lighting up with excitement. "Look at him go!" Dot squealed, clapping her tiny wings.',
      '"He’s a bouncing superstar!" Chef Toad cheered, completely forgetting about his trifle disaster as the crowd roared with delight.',
      // Scene 5 (Pages 16-19)
      'After the parade, the trio settled down for a delightful picnic under a shady tree. A checkered blanket was spread out, and Chef Toad brought out slices of the remaining trifle.',
      '"This is the best trifle ever!" Dot exclaimed, her eyes sparkling as she took a bite. Sir Puddle smiled, his stomach rumbling in agreement.',
      '"I’m so glad we’re friends, even when things get a little messy!" he said, chuckling at their earlier mishap. Chef Toad nodded, a grin on his froggy face.',
      'As they enjoyed their treat, the lively sounds of the parade echoed in the background, filling the air with warmth and laughter.',
      // Scene 6 (Pages 20-23)
      'As night fell, the three friends gathered under a sky full of twinkling stars. The magical glow of the night wrapped around them like a cozy blanket.',
      '"What a wonderful day!" Dot said, her eyes sparkling like the stars above. "I can’t wait for our next adventure!"',
      '"Me too!" Sir Puddle replied, laughing as he remembered bouncing over the hedge. "We’ll just have to be careful with desserts next time!"',
      'Chef Toad chuckled, looking up at the stars. "And I’ll make sure to keep my trifle safe!" They all laughed together, their hearts full of joy and friendship.',
    ],
  ),

  // ── 26. EMBER THE ORIGAMI FOX (Magic & Fairy 🧚) ────────────────────
  PredefinedStory(
    id: 'ember_origami_fox',
    title: 'Ember the Origami Fox',
    description: 'Join Ember the clever fox and Mei the gentle girl as they weave wishes to the moon amidst a magical autumn evening.',
    category: 'Magic & Fairy 🧚',
    coverEmoji: '🦊',
    themeColor: const Color(0xFFEC4899),
    characters: const [
      {'name': 'Ember', 'gender': 'male'},
      {'name': 'Mei', 'gender': 'female'},
      {'name': 'Elder Willow', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('ember'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'The autumn leaves danced through the air, swirling like golden wishes. Ember, the clever bright-orange fox, stood beneath a grand oak tree, his patterned gold paper-craft satchel gleaming in the sun.',
      'Nearby, Mei, a gentle girl in a crimson kimono jacket, carefully folded a crisp white paper crane. "Look, Ember! My wish is for everyone to be happy this autumn!" she cheered happily.',
      'Just then, a playful gust of wind swept through the village, scattering the vibrant Wish Lanterns from Mist Lake. Ember\'s ears perked up, and he exclaimed, "Oh no! Our wishes are flying away!"',
      'Above, Elder Willow, the wise white-bearded owl, hooted softly as he watched the lanterns drift. "Fear not, my friends! Together, we can gather the wishes once more!" he advised kindly.',
      // Scene 2 (Pages 4-7)
      'Ember and Mei shared determined smiles. "Let’s fold origami boats to sail our wishes back!" Ember suggested bravely, his bright eyes sparkling. Mei nodded, her heart filled with hope.',
      'They gathered shimmering golden leaves and began folding. "Each fold brings our wishes to life!" Mei whispered softly, her fingers deftly creating paper boats. "Just like magic!" Ember replied, grinning.',
      'As the boats took shape, Elder Willow watched closely, his feathers ruffling in the breeze. "Remember, my young friends, it\'s the kindness in your hearts that powers the wishes," he reminded warmly.',
      'With a final flourish, they launched their origami boats into the shimmering lake. "Farewell, dear wishes!" Ember shouted joyfully, as the boats glided smoothly across the water.',
      // Scene 3 (Pages 8-11)
      'Suddenly, the boats began to shimmer and glow, absorbing the light of the moon above. Mei gasped excitedly, her eyes wide with wonder. "Look, Ember! They’re coming to life!"',
      'As if answering her call, the paper wings sprouted from the boats, stretching out like delicate feathers. Elder Willow hooted in delight, "Indeed! Now they can carry our wishes to the silver moon!"',
      'Ember and Mei giggled as the wings lifted from the boats, swirling into the night sky. "Wave goodbye, brave wishes!" Ember cheered, excitement bubbling in his chest.',
      'One by one, the origami creations soared into the starry night, each glimmering with hope and kindness. The lake sparkled below, reflecting their joyful journey to the moon.',
      // Scene 4 (Pages 12-15)
      'As the last of the wishes disappeared into the sky, Mei turned to Ember with sparkling eyes. "Do you think they’ll reach the moon?" she asked hopefully.',
      'Ember smiled, his bright-orange tail flicking with joy. "Of course, Mei! The moon loves all wishes, especially kind ones!" he replied, feeling the magic of the moment.',
      'Elder Willow nodded wisely, his beak curved into a gentle smile. "Indeed, every wish has wings when born from kindness. Let’s celebrate our teamwork!" he laughed warmly.',
      'They danced under the starlit sky, laughter echoing among the trees. Ember spun around, his satchel shimmering in the moonlight. Mei twirled, her crimson jacket billowing like a sunset.',
      // Scene 5 (Pages 16-19)
      'As dawn approached, the warm colors of morning began to replace the starry sky. Mei gazed at the horizon, her heart swelling with joy. "We did it, Ember! Our wishes are on their way!"',
      'Ember bounced excitedly, his clever mind brimming with ideas. "Let’s make more origami! We can create even bigger wishes!" he suggested, his eyes sparkling with inspiration.',
      'Elder Willow spread his wings, ready for a new adventure. "And I shall help you gather the finest leaves! Together, we can craft a treasure of wishes!" he encouraged kindly.',
      'With renewed energy, the trio set off on their journey, hearts full of dreams. The sun kissed the earth awake, and the world seemed to celebrate their magical adventure.',
      // Scene 6 (Pages 20-23)
      'As they explored the vibrant forest, Ember spotted a shimmering glade filled with even more colors. "Look! We can gather the most beautiful leaves here!" he whispered, eyes wide with wonder.',
      'Mei knelt down, her hands brushing against the soft grass. "Every leaf holds a special wish! Let’s pick the brightest ones to fold!" she exclaimed joyfully, her heart dancing.',
      'Elder Willow smiled, watching their excitement. "Remember, it’s not just the leaves, but the love in your wishes that makes them special!" he reminded gently, his voice warm like sunlight.',
      'As the sun began to set, they gathered their treasures, ready to send even more wishes to the moon. Ember, Mei, and Elder Willow knew that together, they could weave magic and kindness.',
    ],
  ),

  // ── 27. WAVERLY THE CLOUD-DIVING WHALE (Space 🚀) ────────────────────
  PredefinedStory(
    id: 'waverly_cloud_whale',
    title: 'Waverly the Cloud-Diving Whale',
    description: 'Join Waverly the cloud-diving whale, Leo the space-surfer, and Navigator Vega on a whimsical adventure through the cosmos!',
    category: 'Space 🚀',
    coverEmoji: '🐳',
    themeColor: const Color(0xFF3B82F6),
    characters: const [
      {'name': 'Waverly', 'gender': 'female'},
      {'name': 'Leo', 'gender': 'male'},
      {'name': 'Navigator Vega', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('waverly'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the shimmering skies above Saturn\'s rings, Waverly the pastel-blue sky-whale calf danced joyfully through dreamy pink nebula clouds, her glowing golden constellations sparkling like stars.',
      'One sunny day, Waverly giggled as she leaped high, making cloud-waves ripple beneath her fins. "Look at me! I’m a starfish in the sky!" she cheered happily.',
      'Down on a nearby comet, Leo, a young boy in a bright orange space-suit, watched with wide eyes. "Waverly! You’re amazing! Can I ride the clouds with you?" he shouted excitedly.',
      'With a graceful swirl, Waverly swooped down. "Hop on! Together, we can explore the universe!" she giggled, her fins glowing even brighter as Leo climbed onto her back.',
      // Scene 2 (Pages 4-7)
      'Just then, Navigator Vega, the friendly robot helper with glowing amber eyes, zipped in. "Greetings, cloud-dive team! Ready for a mission?" he asked, his voice full of excitement.',
      'Waverly\'s fins sparkled as she turned to Leo. "What kind of mission?" she asked eagerly, her heart racing with adventure. Leo\'s eyes twinkled with curiosity. "Let’s find some lost star-sheep!" he suggested.',
      '"Meteor-sheep, to be exact!" Navigator Vega clarified cheerfully. "They’ve wandered off into the Milky Way pasture, and we must guide them back. Will you help?"',
      'Waverly jumped with joy. "Of course! Let’s bring them home!" she proclaimed. Leo nodded enthusiastically, determination shining in his eyes. Together, they soared into the shimmering cosmos.',
      // Scene 3 (Pages 8-11)
      'As they skimmed through the Milky Way, the trio spotted a gaggle of silver meteor-sheep, their giggles echoing through the starry expanse. "Look! They’re over there!" Leo pointed.',
      'Waverly\'s heart filled with warmth. "They look so happy! But are they lost?" she asked with concern, her constellation fins flickering gently in the starlight.',
      'Navigator Vega floated closer, scanning the cosmic field. "Indeed, they seem to have wandered too far from home. It’s time for teamwork!" he announced, his amber eyes shimmering.',
      'Waverly nodded vigorously. "Let’s herd them back!" she cheered. Leo laughed warmly, "We’ll guide them with our starry light!" Together, they began to circle the merry meteor-sheep.',
      // Scene 4 (Pages 12-15)
      'The meteor-sheep giggled and danced among the stars, blissfully unaware of their predicament. Waverly sang softly, "Come play with us, sweet sheep! Let’s return to the pasture!"',
      'The fluffy sheep paused, their silvery wool shimmering. "But we love it here!" one of them bleated playfully. Leo smiled and replied bravely, "Home is where the heart is! Come join us!"',
      'Navigator Vega chimed in, "Plus, the Milky Way has the best stardust grass for grazing! You can play and munch!" The sheep\'s eyes lit up with delight.',
      '"Okay! We’ll follow!" the meteor-sheep said, their excitement bubbling like twinkling stars. Waverly and Leo cheered as the flock began to bounce toward them.',
      // Scene 5 (Pages 16-19)
      'With Waverly leading the way, her glowing fins lit up the dark sky, the meteor-sheep followed eagerly, giggling as they floated in the cosmic breeze.',
      '"Let’s make a starry train!" Leo suggested, laughing joyfully. One by one, the meteor-sheep latched onto each other, creating a sparkling chain of giggles.',
      'Navigator Vega guided them with his glowing eyes, shining brighter than the stars. "This way, everyone!" he called out, leading the merry train toward home.',
      'Waverly turned back, her heart full of joy. "We’re almost there, little ones!" she called out. The meteor-sheep gleefully bleated, ready for the adventure ahead.',
      // Scene 6 (Pages 20-23)
      'Finally, they reached the lush Milky Way pasture, where twinkling stars danced between the soft, stardust grass. The meteor-sheep leapt for joy, their voices ringing like sweet chimes.',
      '"Thank you for bringing us home!" the meteor-sheep cheered, their eyes sparkling with happiness. Waverly beamed proudly, her fins glowing like a sunrise.',
      'Leo waved goodbye, saying, "Remember, you’re never lost when you have friends!" Waverly nodded, her heart swelling with warmth. "Together, we can find our way!"',
      'As they soared back into the sky, Waverly, Leo, and Navigator Vega shared laughter and dreams, knowing that adventures awaited them among the stars.',
    ],
  ),

  // ── 28. PEBBLE THE POCKET PENGUIN (Animals 🐾) ────────────────────
  PredefinedStory(
    id: 'pebble_pocket_penguin',
    title: 'Pebble the Pocket Penguin',
    description: 'Join Pebble the Pocket Penguin on a whimsical adventure as he shows the true meaning of bravery and friendship in Crystal Bay.',
    category: 'Animals 🐾',
    coverEmoji: '🐧',
    themeColor: const Color(0xFF0EA5E9),
    characters: const [
      {'name': 'Pebble', 'gender': 'male'},
      {'name': 'Clara', 'gender': 'female'},
      {'name': 'Grandpa Gus', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('pebble'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the chilly Crystal Bay, where snowflakes danced like little stars, lived Pebble the Pocket Penguin, the tiniest penguin you ever did see. With his fluffy gray-and-white feathers and bright red knit beanie, Pebble was as cute as a button.',
      'He waddled over to his best friend Clara, the energetic puffin wearing a cheerful turquoise vest. "Are you ready for the Snow Sled Relay, Clara?" Pebble asked, his eyes sparkling with excitement.',
      '"Oh, Pebble! I can’t wait!" Clara twittered happily. "But everyone says you’re too tiny to race. I believe in you, though!" Pebble puffed out his chest, determined to prove them wrong.',
      'Grandpa Gus, the wise walrus, chuckled gently as he polished his ice-sled. \'Remember, my little ones, it\'s not the size that matters; it\'s the size of your heart.\' Pebble smiled, feeling warm inside.',
      // Scene 2 (Pages 4-7)
      'The day of the Snow Sled Relay arrived, and the icy slopes filled with cheering animals. Pebble looked up at the towering hills and whispered, "I may be small, but I can still do great things!"',
      'Clara fluttered her wings in delight. "Let’s show them what we can do together!" she exclaimed, ready to tackle the race. With a mighty push, they began to slide down the glistening snow.',
      '"Look at us go!" Pebble laughed joyfully, feeling the wind ruffle his tiny scarf. But suddenly, the icy tunnel ahead narrowed! Pebble gasped softly, "Oh no! We can’t fit!"',
      'The other animals stopped, puzzled. "What will happen now?" one of them wondered. Pebble felt a quiver of worry, but Clara patted his back. "We can work together! Let’s figure this out!"',
      // Scene 3 (Pages 8-11)
      'As they peered into the icy tunnel, they heard a soft echoing sound. "It sounds like music shells!" Clara exclaimed in wonder. Pebble’s small heart raced; everyone else was too big to help!',
      '"We have to rescue them!" cried Pebble, his determination shining bright. Clara nodded, "You’re right! Let’s use your small size to our advantage!" Together, they waddled closer to the narrow entry.',
      'Pebble squeezed through the tunnel, his tiny body navigating the twists and turns. "I can fit!" he cheered bravely, realizing how his size was a gift. Clara followed close behind, her eyes wide with excitement.',
      'Inside, they found the shimmering music shells, trapped under a pile of snow. "We did it!" Clara cheered, clapping her wings. Pebble smiled broadly, feeling the warmth of teamwork surround them.',
      // Scene 4 (Pages 12-15)
      'Carefully, they dug out the shells. "Thank you, Pebble!" the music shells sang, their voices echoing sweetly. Pebble felt like he was on top of the world, ready to take on anything with Clara.',
      'They quickly squeezed back out of the tunnel, carrying the shells. "Look what we found!" Clara shouted joyfully. The other animals gasped in surprise, their eyes wide with admiration for Pebble.',
      '"You’re so brave!" a fox exclaimed. Pebble blushed beneath his fluffy feathers. With a smile, he replied, "I couldn’t have done it without Clara!" Together, they lifted the shells high in triumph.',
      'Grandpa Gus beamed proudly from the sidelines. "You see, my little ones, it’s not about being big. It’s about having the biggest heart!" The crowd cheered, and Pebble felt a warm glow inside.',
      // Scene 5 (Pages 16-19)
      'With the music shells safely returned, the relay continued. Clara and Pebble joined in, sliding down the slopes with newfound determination. "Let’s finish this race together!" Clara called out, her wings flapping excitedly.',
      'As they soared down the hill, Pebble’s laughter echoed through the air. "We can do anything as a team!" he shouted, feeling the magic of friendship envelop them like a soft blanket.',
      'They crossed the finish line, not in first place, but with the biggest smiles. "We may not have won, but we found treasure in teamwork!" Clara laughed warmly, her wings still fluttering.',
      'Grandpa Gus welcomed them with open flippers, a proud twinkle in his eye. "You both showed everyone that heart and friendship are what truly matter!" Pebble felt a glow of happiness wash over him.',
      // Scene 6 (Pages 20-23)
      'The crowd erupted in cheers, celebrating their bravery. Pebble and Clara sat together, their hearts full. "We did it!" Pebble exclaimed, feeling proud of who he was, no matter his size.',
      '"And next year, let’s challenge that sled relay again!" Clara suggested, her eyes shining with excitement. Pebble nodded enthusiastically, knowing they could take on anything together.',
      'As the sun set over Crystal Bay, painting the sky with shades of pink and orange, Pebble snuggled up under Grandpa Gus\'s flipper. "Today was the best day ever!" he sighed contentedly.',
      'Clara smiled, her heart dancing with joy. "With friends like you, every day is an adventure!" And so, Pebble the Pocket Penguin learned that even the smallest hearts can make the biggest difference.',
    ],
  ),

  // ── 29. FELIX AND THE TREEHOUSE EXPRESS (Adventure 🎈) ────────────────────
  PredefinedStory(
    id: 'felix_treehouse_express',
    title: 'Felix and the Treehouse Express',
    description: 'Join Felix, Benji, and Aunt Mabel on a whimsical journey through treetops, innovation, and friendship in Five-Oak Village.',
    category: 'Adventure 🎈',
    coverEmoji: '🌲',
    themeColor: const Color(0xFF16A34A),
    characters: const [
      {'name': 'Felix', 'gender': 'male'},
      {'name': 'Aunt Mabel', 'gender': 'female'},
      {'name': 'Benji', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('felix'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the sunny heart of Five-Oak Village, Felix the bright-eyed boy inventor was tinkering away in his workshop. With his green overalls and wooden tool belt, he felt ready for any adventure that came his way!',
      'Just outside, Benji, the friendly striped badger in his yellow hardhat, looked up at the sky. "Felix! I smell rain!" he exclaimed, his nose twitching happily. Felix grinned, adjusting his goggles, "Let’s finish our project before it starts!"',
      'Meanwhile, Aunt Mabel, the warm rabbit carpenter with round glasses, was measuring planks of wood. "Come help me build something special!" she called out, her voice full of cheer. Felix and Benji rushed over, eager to assist.',
      'Suddenly, a gust of wind sent a shiver through the trees. "Oh no!" gasped Aunt Mabel. "The old vine bridge is gone! We can\'t get to the market!" Felix thought hard, his imagination sparking like a firefly.',
      // Scene 2 (Pages 4-7)
      'Felix scratched his chin, eyes sparkling. "What if we create a zip-basket cableway to help us?" he asked excitedly. Benji nodded vigorously, "That sounds amazing! Let’s do it!" Aunt Mabel smiled, filled with pride in her clever inventors.',
      'With tools in hand, they started gathering materials. Aunt Mabel sawed and shaped wood, while Felix and Benji secured ropes and baskets. "Teamwork makes the dream work!" cheered Felix as he hammered with determination.',
      'As the clouds darkened, Aunt Mabel said reassuringly, "We can finish this! It will be our best adventure yet!" They worked tirelessly until, at last, the cableway shimmered in the dimming light like a wish upon a star.',
      'Just as the first raindrops began to fall, Felix took a deep breath, adjusting his goggles. "Let’s test it out!" he declared. The three friends climbed into the zip-basket, laughter ringing through the air as they soared into the treetops.',
      // Scene 3 (Pages 8-11)
      'Waving through the branches, they felt as if they were flying! "Woohoo!" Benji cheered, gripping the sides tightly. Aunt Mabel laughed warmly, her glasses glinting as they zipped past leaves and twinkling fireflies.',
      'They glided over streams and meadows, marveling at the beauty below. Felix pointed excitedly, "Look! We can see the whole village from here!" Aunt Mabel smiled, "And the market is just ahead!"',
      'As they approached the market, they spotted villagers gathering. Felix waved joyously, "We did it! We made it in time!" Benji echoed, "Let’s show everyone our zip-basket!" Their hearts swelled with pride and happiness.',
      'The villagers cheered as they landed gracefully, filled with joy and laughter. "What a marvelous invention!" exclaimed a neighbor. Felix and Benji grinned, Aunt Mabel’s eyes shimmering with delight as she said, "This is just the beginning!"',
      // Scene 4 (Pages 12-15)
      'After their successful adventure, Felix, Benji, and Aunt Mabel shared treats at the market. "Let’s celebrate our teamwork!" suggested Felix, his eyes shining. Together, they devoured sweet pies and juicy fruits, thoroughly enjoying their victory.',
      'While munching on a slice of pie, Aunt Mabel said, "Today was extraordinary! Imagine what we can create next!" Benji\'s eyes sparkled with excitement, "I can’t wait! How about a flying machine?" Felix laughed, "That would be fantastic!"',
      'As the sun began to set, casting a golden glow over Five-Oak Village, Felix felt a warm sense of belonging. "Together, we can achieve anything!" he declared bravely, his spirit soaring high in the twinkling twilight.',
      'Benji nodded enthusiastically, "With friendship and fun, nothing can stop us!" Aunt Mabel adjusted her glasses, her heart brimming with joy. "Let’s keep dreaming and building!" Together, they made a pact to dream big, adventure always.',
      // Scene 5 (Pages 16-19)
      'The next day, under a bright blue sky, the trio began sketching plans for their next invention. Felix said, "Let’s combine a hot air balloon with a treehouse!" Benji clapped in delight, "That will be the ultimate adventure!"',
      'Aunt Mabel nodded, her round glasses glinting in the sunlight. "I love it! We’ll need lots of fabric and some sturdy wood. Let’s get to work!" Her heart swelled with the promise of more adventures ahead.',
      'They gathered their materials once more, laughter echoing through the village. "Can you even imagine soaring over the clouds?" Felix asked. Benji sighed dreamily, "Oh, it would be like dancing with the stars!"',
      'As they began their next creation, the sky filled with whispers of possibility. Aunt Mabel smiled knowingly, "Every good invention starts with a dream!" They all looked at each other, hearts filled with love and excitement for their journey.',
      // Scene 6 (Pages 20-23)
      'And so, Felix, Benji, and Aunt Mabel became the best of friends and inventors, crafting new adventures in the heart of Five-Oak Village. Together, they learned that with imagination, kindness, and teamwork, magic was always within reach.',
      'As the sun dipped below the horizon, casting hues of orange and purple, they hugged tightly. "Here’s to many more adventures!" Felix beamed, a promise of friendship sparkling in his bright eyes.',
      'Benji nodded, his heart full, "And to the magic of creativity!" Aunt Mabel chuckled, her glasses gleaming, "And to our wonderful imagination!" Together, they watched the stars twinkle, ready for whatever tomorrow would bring.',
      'With their dreams soaring high, their laughter echoed through the village, filling the air with joy. For in Five-Oak Village, every day was an adventure, ignited by friendship, creativity, and love.',
    ],
  ),

  // ── 30. SHELLY THE TIDEPOOL DETECTIVE (Ocean 🌊) ────────────────────
  PredefinedStory(
    id: 'shelly_tidepool_detective',
    title: 'Shelly the Tidepool Detective',
    description: 'Join Shelly the Tidepool Detective and her friend Nina as they solve the mystery of the missing Moon-Conch under the sparkling ocean waves!',
    category: 'Ocean 🌊',
    coverEmoji: '🐚',
    themeColor: const Color(0xFF14B8A6),
    characters: const [
      {'name': 'Shelly', 'gender': 'female'},
      {'name': 'Nina', 'gender': 'female'},
      {'name': 'Uncle Barnaby', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('shelly'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In a sparkling tidepool, cheerful Shelly the crimson hermit crab adjusted her plaid detective cap, ready for the Grand Tidepool Talent Show. "This is going to be the best show ever!" she cheered happily, her brass magnifying glass glinting in the sunlight.',
      'Just then, her bright pink friend Nina, a curious sea-star with a tiny satchel, floated nearby. "What if someone needed our help, Shelly?" she asked kindly, her eyes sparkling with excitement. The ocean shimmered around them, filled with the promise of adventure.',
      'Suddenly, Uncle Barnaby, a jovial blue lobster, rushed over, his claws waving dramatically. "Oh dear! The singing Moon-Conch has gone missing!" he gasped excitedly, his antennae twitching with worry. "Without it, the show can\'t start!"',
      'Shelly\'s eyes sparkled with determination. "Don’t worry, Uncle Barnaby! We’ll find the Moon-Conch!" she replied bravely, gripping her magnifying glass tightly. Nina nodded eagerly, ready to join her friend on this important quest.',
      // Scene 2 (Pages 4-7)
      'The duo began their investigation, scanning the sandy shoreline for clues. "Look! There are tiny footprints!" Nina pointed out, her excitement bubbling. They followed the trail leading into the shimmering tidal caves, each ripple inviting them deeper.',
      'As they explored, Shelly noticed a bubbly clue nearby. "What’s this?" she wondered aloud, kneeling to inspect. Nina leaned closer, her eyes growing wide. "It smells like the ocean! Maybe it’s a clue from the Moon-Conch itself!"',
      'With a determined nod, the friends continued onward. "If we follow these footprints, we will surely find it!" Shelly said confidently. They felt excitement dancing in their hearts, ready for whatever lay ahead.',
      'As they ventured deeper, colorful coral and shimmering fish surrounded them. "This place is magical!" Nina gasped in awe. "I bet the Moon-Conch is hiding somewhere near here!" She twirled gracefully, sparkling like the ocean itself.',
      // Scene 3 (Pages 8-11)
      'Suddenly, they stumbled upon a sparkling cave filled with glittering shells. "Look at all these treasures!" Shelly exclaimed. But, their excitement was short-lived when they saw no sign of the Moon-Conch. "What if it’s lost forever?" Nina whispered softly, her cheerful spirit dimming a little.',
      'Just then, they heard a soft, echoing sound. "Is that... a song?" Shelly asked with curiosity. Nina\'s eyes widened. "It must be the Moon-Conch!" she replied with renewed hope, both of them racing towards the source of the melody.',
      'As they entered a brightly lit chamber, they gasped in wonder. There, nestled among shimmering shells, was the shy Moon-Conch, vibrant and glowing! "Don’t be scared, dear shell! We are your friends!" Nina cheered warmly, hoping to comfort the delicate shell.',
      'The Moon-Conch peeked out, its shy echo breaking the silence. "I was too nervous to sing in front of everyone," it whispered softly, its voice a gentle breeze. Shelly smiled gently, understanding the shell\'s fear.',
      // Scene 4 (Pages 12-15)
      '"Everyone feels shy sometimes!" Shelly assured, lifting her magnifying glass like a microphone. "But together, we can make beautiful music!" Nina chimed in, her cheerful tone echoing the warmth of the tidepool.',
      'With a newfound sense of courage, the Moon-Conch began to sing. The sound resonated through the cave, filling their hearts with joy. "What a beautiful melody!" Uncle Barnaby’s voice boomed from outside, his excitement infectious.',
      'The three friends, joined together in harmony, began to dance. "Let’s bring this song back to the show!" Shelly cheered happily, her spirit lively and bright. One by one, the ocean creatures joined them, enchanted by the Moon-Conch’s sweet sound.',
      'Together, they created a dazzling performance, filled with laughter and cheer. The tidepool glimmered as they all swayed to the music, the shimmering colors capturing their joyful hearts. Shelly, Nina, and the Moon-Conch had found magic in teamwork!',
      // Scene 5 (Pages 16-19)
      'As they returned to the Grand Tidepool Talent Show, Uncle Barnaby’s eyes twinkled. "You did it! You found the Moon-Conch!" he exclaimed, joy radiating from his smile. Shelly and Nina beamed with pride, their hearts filled with warmth.',
      'As the Moon-Conch took center stage, it looked out at the crowd, confidence blooming like a pearl. "I am ready to sing!" it declared bravely, its voice ringing out like a delicate melody. The audience erupted in cheers!',
      'Shelly and Nina watched proudly as their friend sang beautifully, the tidepool glowing with wonder. Everyone danced along, filled with joy and happiness as the song filled the air. They had turned nervousness into a celebration!',
      'After the performance, the crowd erupted in applause. "You were magnificent!" Uncle Barnaby praised, his voice booming with pride. The Moon-Conch\'s shy smile said it all—the magic of the tidepool had brought them all together.',
      // Scene 6 (Pages 20-23)
      'As the stars twinkled above, Shelly turned to Nina. "What an adventure!" she said, her eyes sparkling with joy. Nina nodded, her heart full. "And we made a new friend along the way!" she added, her voice bright and gleeful.',
      'Under the shimmering moonlight, the friends celebrated together, their laughter echoing through the tidepool. Shelly giggled, "Let’s always be detectives of joy!" They all agreed, their hearts united in the magic of friendship and adventure.',
      'As the tide rolled in, carrying with it the warmth of the ocean, Shelly, Nina, and Uncle Barnaby promised to always support one another. "Together, we can solve anything!" they cheered in unison, their voices harmonizing like a beautiful song.',
      'And so, with hearts full of joy and the melody of the Moon-Conch guiding them, the tidepool friends swayed in harmony, ready for their next adventure beneath the shimmering waves!',
    ],
  ),

  // ── 31. WILLOW'S DREAM-CATCHING WINDMILL (Bedtime 🌙) ────────────────────
  PredefinedStory(
    id: 'willow_dream_windmill',
    title: 'Willow\'s Dream-Catching Windmill',
    description: 'Join Willow and Mimi on a magical night adventure to keep dreams afloat with dandelion fluff and lullabies.',
    category: 'Bedtime 🌙',
    coverEmoji: '🐑',
    themeColor: const Color(0xFF8B5CF6),
    characters: const [
      {'name': 'Willow', 'gender': 'female'},
      {'name': 'Mimi', 'gender': 'female'},
      {'name': 'Shepherd Sam', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('willow'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'As twilight draped its soft blanket over Meadowhill, the silver Dream-Catching Windmill started to glow. Gentle cream-white lamb Willow, adorned with lavender ribbon bells, gazed in wonder at its shimmering beauty.',
      'Floating beside her was sleepy gray cloud-kitten Mimi, resting on a fluffy starry pillow. Together, they watched dandelions sway gracefully in the warm evening breeze, dancing to a lullaby only they could hear.',
      'The air was filled with a sweet scent of dreams waiting to be caught. \'Isn\'t it magical, Mimi?\' Willow whispered, her eyes sparkling with excitement.',
      'Mimi nodded and yawned, "I can almost hear the dreams calling us!" as they settled into their cozy spot beneath the windmill.',
      // Scene 2 (Pages 4-7)
      'Suddenly, a friendly figure approached, carrying a warm glowing brass lantern. It was Shepherd Sam, the kind elderly hedgehog, who always had a smile for everyone.',
      '"Good evening, Willow and Mimi!" he greeted, his eyes twinkling like the stars above. "What are you two up to tonight?"',
      '\'We\'re gathering dandelion fluff to catch our dreams!\' Willow replied cheerfully, her excitement bubbling over.',
      'As the windmill began to turn, the gentle sound of spinning blended with the soft whispers of the night, inviting them to dream.',
      // Scene 3 (Pages 8-11)
      'On a hilltop, Willow twirled joyfully, tossing dandelion fluff high into the air. "Look at them dance, Mimi!" she laughed, her heart filled with glee.',
      'Mimi floated above, her fluffy cloud-like form glowing softly as she watched her friend. \'It\'s like magic!\' she gasped, surrounded by twinkling fireflies lighting up the night sky.',
      'The magical windmill spun cheerfully, casting shadows that danced along the hill. "Let’s make a wish!" Willow suggested, throwing her fluff even higher.',
      'Together, they closed their eyes, imagining the stars capturing their dreams.',
      // Scene 4 (Pages 12-15)
      'Nestled beside the windmill, Willow and Mimi began to sing a sweet lullaby. Their voices mingled with the soft sounds of the wind, creating a melody that warmed the night.',
      '"Dreams are like wishes," Mimi whispered softly, her eyes sparkling in the glow of the lantern.',
      '"And we are here to catch them!" Willow replied with a smile, snuggling closer to her friend.',
      'A gentle breeze carried their dreams skyward, as the lantern light illuminated their happy faces.',
      // Scene 5 (Pages 16-19)
      'Suddenly, the dandelion fluff swirled around them, creating a whirlwind of dreams. The windmill spun faster, sending a cascade of fluff into the air.',
      '"This is exhilarating!" Willow cheered, her laughter ringing out like chimes in the night.',
      '"I can feel the magic!" Mimi gasped, her fluffy form spinning with delight as the gentle night breeze wrapped around them.',
      'Hope filled the air, and Willow\'s heart danced along with the swirling fluff.',
      // Scene 6 (Pages 20-23)
      'As the night wore on, Willow and Mimi snuggled beneath the stars, feeling safe and content. The warm glow of Shepherd Sam\'s lantern flickered nearby.',
      '"Look at all the dreams floating by," Mimi said quietly, her eyes filled with wonder as they watched them drift.',
      '\'It\'s like a river of wishes,\' Willow replied, closing her eyes, letting the soothing night embrace her.',
      'The wind whispered sweet lullabies, carrying their dreams into the sky, as the stars twinkled and watched over them.',
    ],
  ),

  // ── 32. PROFESSOR PICKLES AND THE BOUNCING JELLY (Funny 😂) ────────────────────
  PredefinedStory(
    id: 'professor_pickles_jelly',
    title: 'Professor Pickles and the Bouncing Jelly',
    description: 'Join Professor Pickles, Ollie, and Mayor Paws on a wobbly, giggly adventure filled with bouncing jelly and magical laughter!',
    category: 'Funny 😂',
    coverEmoji: '🍮',
    themeColor: const Color(0xFFF43F5E),
    characters: const [
      {'name': 'Professor Pickles', 'gender': 'male'},
      {'name': 'Ollie', 'gender': 'male'},
      {'name': 'Mayor Paws', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('pickles'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the heart of Sunnyside Plaza, Professor Pickles, the eccentric white pelican, was busy in his laboratory. "I’m going to invent the most super-bouncy picnic pudding ever!" he declared, adjusting his crooked spectacles. Ollie, the cheeky spotted otter, peeked curiously over the lab table. "What’s your secret ingredient, Professor?"',
      'With a mischievous twinkle in his eye, Professor Pickles answered, "Giggle-berry powder! One spoonful makes everything wiggly!" Ollie giggled, imagining all the bouncing fun. "Can I help?" he asked eagerly. Professor Pickles nodded, handing Ollie a wooden spoon covered in vibrant colors.',
      'Together, they mixed and measured, laughter echoing in the air. Just then, Mayor Paws, the stylish calico cat with her tiny top hat, strolled by. "What delightful chaos are you two concocting?" she asked, her eyes sparkling with curiosity. "Bouncing pudding!" they cheered happily together.',
      'Excited, Mayor Paws joined them, her clever mind spinning with ideas. "Let’s make it extra special!" she suggested, her whiskers twitching with delight. "How about two extra spoonfuls of giggle-berry powder?" The trio burst into laughter, ready for their fun experiment!',
      // Scene 2 (Pages 4-7)
      'In the center of the square fountain, Professor Pickles raised his spoon high. "To the most bounciest pudding ever!" he declared and poured the giggle-berry powder into the bubbling water. Ollie watched in amazement, his eyes wide, and exclaimed, "It’s going to be the best summer surprise!"',
      'As the giggle-berry powder swirled around, colorful sparkles erupted from the fountain. "Oh, look!" Mayor Paws gasped excitedly, "The water is shimmering like a rainbow! This is magical!" All three friends leaned closer, eyes glued to the bubbling wonder before them.',
      'Suddenly, a loud POP! echoed through the plaza, and the fountain burst into a jubilant explosion of jelly. Professor Pickles, Ollie, and Mayor Paws were sent bouncing back, landing softly on their backs, giggling uncontrollably. "What just happened?" Ollie laughed, trying to catch his breath.',
      'As they stood up, they realized the magic had spread throughout Sunnyside Plaza! "We’ve turned the whole plaza into a giant wiggling rainbow trampoline!" Professor Pickles shouted with delight. Everyone nearby began to bounce, their laughter rising into the sky!',
      // Scene 3 (Pages 8-11)
      'Bouncing and jiggling, the townsfolk of Sunnyside Plaza joined in the fun. Mayor Paws declared cheerfully, "Let’s organize a bouncing competition!" Ollie’s eyes sparkled with excitement. "I’ll be the judge!" he announced, raising his wooden spoon triumphantly, ready to measure the highest bounces.',
      'Children and critters took turns springing into the air, laughter echoing like music through the plaza. "One, two, three... jump!" cheered Ollie, and up they went! "Look at me!" shouted a joyful bunny as they soared higher than the fountain.',
      'The whole town came alive with energy, and Mayor Paws guided the festivities. "Let’s crown the Bouncing Champion!" she proclaimed, her tiny top hat bobbing with each joyful leap. Everyone cheered, their hearts filled with warmth and unity in this magical moment.',
      'As the bouncing continued, Ollie giggled and said, "This is the best day ever! Who knew pudding could cause such fun?" Professor Pickles, filled with joy, replied, "Just a sprinkle of magic can turn the ordinary into extraordinary!"',
      // Scene 4 (Pages 12-15)
      'But suddenly, the bounciness began to fade away, and the town felt a little less jolly. "Oh no!" Mayor Paws said worriedly, "Is the magic wearing off?" Professor Pickles scratched his head, pondering what to do next. "We must find a way to keep the fun alive!"',
      'Ollie thought hard, his whiskers twitching with determination. "What if we add even MORE giggle-berry powder?" he suggested excitedly. "Yes!" Professor Pickles replied bravely, "Let’s give it one last try!" Together, they raced back to the fountain, ready for another magical splash.',
      'Back at the fountain, they gathered all their courage and poured in every last spoonful of giggle-berry powder they could find. "Here we go!" Ollie cheered, and with a whoosh, the water bubbled and glimmered brighter than ever before. The plaza held its breath.',
      'With a giant SPLASH, the fountain erupted into a rainbow of colors, and the air filled with giggles and cheer. "Hooray!" Mayor Paws shouted joyfully, "The magic is back!" Everyone bounced high and hard, their spirits soaring with renewed delight.',
      // Scene 5 (Pages 16-19)
      'The laughter echoed across the plaza as Ollie bounced cheerfully, declaring, "It’s the happiest trampoline in the world!" Mayor Paws made a grand announcement, "Let’s have a grand picnic right here!" Everyone clapped their paws and flippers in excitement, ready for a new adventure.',
      'They spread picnic blankets under the twinkling sunlight, filling them with jelly treats and delicious snacks. "Yummy!" Ollie exclaimed, munching on a jelly sandwich. Mayor Paws poured sparkling lemonade, her tiny top hat tilting with joy. "To friendship and fun!" she toasted warmly.',
      'As they feasted, they shared stories of their day filled with bouncing joy. "We should do this every week!" Ollie suggested, his smile wide and bright. "Yes!" cheered Professor Pickles, "Let’s make it a special tradition!" The plaza buzzed with agreement and excitement.',
      'With hearts full of laughter and friendship, they all bounced together, creating a rhythm of joy. As the sun began to set, painting the sky in hues of orange and pink, they knew this was a day they would never forget.',
      // Scene 6 (Pages 20-23)
      'As twilight settled over Sunnyside Plaza, Professor Pickles looked at his friends. "We turned a simple day into something magical!" he said, adjusting his crooked spectacles. Ollie nodded, "And we did it together!" Their laughter melted into the evening air, warm and sweet.',
      'Mayor Paws smiled, her tiny top hat shining under the stars. "Let’s promise to keep the magic alive, no matter what!" she declared, and they all nodded in agreement. Together, they created a pact of friendship and fun, right there in the glowing twilight.',
      'As they settled on their picnic blankets, watching the stars twinkle, Ollie said softly, "Every adventure is better with friends." Professor Pickles and Mayor Paws smiled, knowing they had formed a bond that would last forever. The night was filled with dreams of bouncing jelly.',
      'And so, in the enchanting Sunnyside Plaza, where magic danced in laughter and friendship, they all lived happily ever after, together bouncing into countless new adventures. "To more giggles and jelly!" they cheered, their hearts wiggling with joy under the starlit sky.',
    ],
  ),

  // ── 33. LYRA AND THE GLASSHOUSE DRAGON (Magic & Fairy 🧚) ────────────────────
  PredefinedStory(
    id: 'lyra_glasshouse_dragon',
    title: 'Lyra and the Glasshouse Dragon',
    description: 'Join Lyra and Beck as they seek to save a magical plant with the help of a tiny dragon friend.',
    category: 'Magic & Fairy 🧚',
    coverEmoji: '🐉',
    themeColor: const Color(0xFF9333EA),
    characters: const [
      {'name': 'Lyra', 'gender': 'female'},
      {'name': 'Moss', 'gender': 'male'},
      {'name': 'Master Cedric', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('lyra'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In a world filled with whispering flowers and singing leaves, young Lyra tended to her magical garden, her emerald apron gleaming as she watered her precious plants with a copper watering can.',
      'One sunny afternoon, she stumbled upon a mysterious crystal greenhouse, shimmering in the light, beckoning her closer with its enchanting glow.',
      'Inside, the air danced with sparkles, and there, shivering in the corner, was a teacup-sized dragon with leafy wings and glowing amber eyes. "Are you lost, little one?" Lyra whispered softly.',
      'The tiny dragon looked up, his delicate wings quivering. "I\'m Moss," he replied bravely, "and I’m trying to keep the Moon-Orchid warm, but my spark is fading."',
      // Scene 2 (Pages 4-7)
      'Lyra felt a flutter of determination. "We can help you, Moss!" she cheered happily. "What does the Moon-Orchid need?"',
      'Moss\'s eyes glimmered with hope. "We need golden sun-dew, but the sun is setting, and I’m too weak to gather it!"',
      'Just then, Master Cedric, the kind wizard gardener, stepped into the greenhouse, his long robe flowing like vines. "I heard a call for help!" he said warmly. "What can I do?"',
      'Lyra explained the urgent quest, her voice filled with excitement. Master Cedric nodded thoughtfully. "Together, we shall find the golden sun-dew before nightfall!"',
      // Scene 3 (Pages 8-11)
      'With the sunset painting the sky, the trio ventured into the shimmering woods, where flowers sang and trees whispered secrets of the golden sun-dew that bloomed at dusk.',
      'Moss fluttered ahead, his tiny wings sparkling. "Look! There it is!" he laughed warmly, pointing to a soft, glowing flower with golden dew glistening like jewels.',
      'Lyra knelt beside the flower, carefully collecting the golden sun-dew in her watering can. "This will surely help the Moon-Orchid!" she said with a sparkling smile.',
      'As they hurried back, Lyra felt a gentle breeze, whispering encouragement. "We’re almost there, Moss!" she assured him, her heart full of hope.',
      // Scene 4 (Pages 12-15)
      'Back at the greenhouse, the Moon-Orchid drooped sadly, its petals wilting. "Don’t worry!" Lyra said softly, pouring the golden sun-dew around it.',
      'Moss nestled close, his tiny spark flickering back to life. "Together, we can do this!" he cheered, his wings glowing brightly as he breathed warmth onto the flower.',
      'Master Cedric waved his wand gently, whispering a spell of encouragement. The room filled with warm light, and the Moon-Orchid began to perk up, its petals unfurling in delight.',
      'Lyra clapped her hands in joy. "Look! It’s blooming!" She laughed excitedly, her eyes sparkling like the dew on the petals.',
      // Scene 5 (Pages 16-19)
      'As the Moon-Orchid bloomed, a soft glow enveloped the greenhouse, wrapping them in warmth and magic. Moss danced about joyfully, wings fluttering like falling leaves.',
      'Master Cedric smiled at the blooming flower. "Nature’s wonders are best when shared, my friends," he said kindly, his heart swelling with pride for his little team.',
      '"Thank you, Lyra and Moss!" he beamed. "You’ve saved the Moon-Orchid, and in turn, it will spread magic throughout the garden!"',
      'Moss squeaked happily, "We did it together!" The three friends laughed, their hearts twinkling like the stars as they celebrated their magical adventure.',
      // Scene 6 (Pages 20-23)
      'As dusk settled, the greenhouse glowed softly, and the Moon-Orchid stood proud and radiant. Lyra knew they had created something truly special together.',
      'Moss nestled in Lyra\'s apron, sleepy but content. "I feel warm and loved, thanks to you both!" he whispered, closing his eyes.',
      'Master Cedric smiled, "Let’s always remember the magic of friendship and teamwork, for they can bloom even in the darkest of times."',
      'With hearts full of joy and laughter, Lyra, Moss, and Master Cedric looked forward to many more adventures together in their magical garden.',
    ],
  ),

  // ── 34. TANGO THE ROCKET CHAMELEON (Space 🚀) ────────────────────
  PredefinedStory(
    id: 'tango_rocket_chameleon',
    title: 'Tango the Rocket Chameleon',
    description: 'Join Tango the Rocket Chameleon on a cosmic adventure with Zara and Commander Rex, as they shine bright amidst the stars!',
    category: 'Space 🚀',
    coverEmoji: '🦎',
    themeColor: const Color(0xFF0284C7),
    characters: const [
      {'name': 'Tango', 'gender': 'male'},
      {'name': 'Zara', 'gender': 'female'},
      {'name': 'Commander Rex', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('tango'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In a twinkling corner of space, Tango the rainbow-striped chameleon bounced with joy! His glass bubble helmet glimmered as he said, "Look at those stars! They dance like fireflies!"',
      'His colorful scales flashed red and blue, turning into a big grin. "Let’s explore the cosmos!" Tango cheered, his neon orange rocket boots sparkling like stardust.',
      'Zara, the cheerful girl space-mechanic with twin braids, adjusted her space goggles. "Ready for an adventure, Tango?" she asked excitedly, tightening her rocket wrench.',
      'With a swirl of excitement, Tango replied, "Absolutely! Let the stars be our guide!" They took off, leaving behind a trail of colorful light.',
      // Scene 2 (Pages 4-7)
      'Soon, they arrived at Saturn’s crystal moon, where the magnificent Prism Beacons flickered dimly. Commander Rex, the courageous husky astronaut, flew in with a determined look.',
      '"We need to find out why the beacons are dimming!" Commander Rex said firmly, his eyes scanning the shimmering landscape.',
      'Tango\'s scales sparkled with worry. "What if we get lost in the diamond asteroid fog?" he asked, his voice quivering slightly.',
      'Zara smiled reassuringly, saying, "Together, we can do anything! Let’s stick together and shine bright!" They nodded, determination glowing in their eyes.',
      // Scene 3 (Pages 8-11)
      'As they ventured deeper, the fog grew thicker, twinkling like a galaxy of stars. Tango\'s colors began to shift in all shades of blue as he concentrated.',
      '"I see a glimmer through the fog!" Tango exclaimed, his neon orange boots glowing. With a burst of bravery, he shot ahead, leading the way.',
      'Zara followed closely, clutching her wrench tightly. "You can do it, Tango!" she cheered warmly, her spirit shining as bright as the stars around them.',
      'Commander Rex barked encouragingly, "Just a bit further, team! The beacons need our help!" Together, they pressed on through the sparkling fog.',
      // Scene 4 (Pages 12-15)
      'Suddenly, they reached a clearing filled with dazzling crystals! But the Prism Beacons flickered weakly, dim and sad. Tango gasped excitedly, "We must fix them!"',
      'Zara examined the beacons curiously. "They need a boost of energy!" she declared, her eyes sparkling with inspiration. "Tango, can your colors help?"',
      'With excitement building, Tango said, "I can light them up!" He took a deep breath, his colors swirling into a radiant rainbow as he concentrated.',
      'With a burst of shimmering light, Tango\'s colors flared vibrantly! The beacons began to glow brighter, casting rainbows across the sky.',
      // Scene 5 (Pages 16-19)
      'Zara cheered happily, "Look, it’s working! Keep going, Tango!" Commander Rex howled with joy as the beacons began to pulse with energy.',
      'With one last dazzling flash of colors, the Prism Beacons exploded into brilliance, lighting up the moon like a massive star! Tango smiled widely.',
      '"We did it!" he shouted excitedly, his scales shifting into every color of the rainbow as he danced in delight. "Together, we made it happen!"',
      'Zara hugged Tango tightly, laughing joyfully. "You were fantastic! The stars will shine brighter than ever now!" Commander Rex nodded proudly.',
      // Scene 6 (Pages 20-23)
      'As they floated back into space, the glowing beacons twinkled down at them in gratitude. Tango’s heart soared with happiness.',
      '"I’m so glad we’re friends, Zara and Rex!" Tango declared, his colors shifting with joy. "We can conquer anything together!"',
      'Zara smiled warmly, saying, "And every adventure is better with friends!" Commander Rex added, "Let’s always shine bright together in the universe!"',
      'With their hearts full of joy, the trio soared through the starry sky, knowing they were ready for whatever adventure awaited them next!',
    ],
  ),

  // ── 35. MAPLE THE POSTMAN DEER (Animals 🐾) ────────────────────
  PredefinedStory(
    id: 'maple_postman_deer',
    title: 'Maple the Postman Deer',
    description: 'Join Maple the Postman Deer and her friend Hugo on a magical journey to deliver heartfelt letters before winter\'s first snowflake touches Whispering Woods.',
    category: 'Animals 🐾',
    coverEmoji: '🦌',
    themeColor: const Color(0xFFD97706),
    characters: const [
      {'name': 'Maple', 'gender': 'female'},
      {'name': 'Hugo', 'gender': 'male'},
      {'name': 'Auntie Hazel', 'gender': 'female'},
    ],
    pageAssetImages: _sixSceneMap('maple'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the vibrant autumn scene of Whispering Woods, golden leaves danced in the warm sunlight. Maple, the graceful spotted fawn, playfully hopped across a mossy log bridge.',
      'With a blue postman cap perched on her head, she wore an overflowing leather satchel. Beside her, Hugo, the cozy brown hedgehog, rode in a woven basket, his eyes sparkling with joy.',
      '"This is the best day ever!" Hugo exclaimed, his tiny paws clinging to the basket as they journeyed through the woods.',
      'Maple giggled, "Just wait until we deliver these letters! It’s going to be an adventure!"',
      // Scene 2 (Pages 4-7)
      'They reached a picturesque thicket, with a wise old oak tree standing tall at its center. Maple stood beside Auntie Hazel, the cheerful badger, who wore round glasses and had a welcoming smile.',
      'Hugo peeked up from his basket, his excitement bubbling over. "Are we going to see Mrs. Squirrel?" he asked eagerly.',
      '"Yes, indeed!" Auntie Hazel chuckled, her eyes twinkling. "And I have some goodies for her little ones as well!"',
      'Swirling leaves danced around them, swirling in the crisp breeze, as the friends prepared for their next stop.',
      // Scene 3 (Pages 8-11)
      'Next, they arrived at the tall tree where Mrs. Squirrel lived, adorned in bright, colorful foliage. Maple stood on her hind legs, holding a letter carefully in her mouth.',
      'Hugo peeked over the edge of the basket, his eyes wide with anticipation. "Do you think they’re home?" he whispered excitedly.',
      '"I hope so!" Maple replied, her heart racing with joy. "Let’s find out!"',
      'The squirrel family watched from their cozy nest, their eyes sparkling as they prepared for a friendly visit.',
      // Scene 4 (Pages 12-15)
      'The beautiful autumn path led them to Old Mr. Toad’s home, surrounded by vibrant colors. Maple knocked softly at the door, her heart fluttering with excitement.',
      'Hugo stood beside her, his eager eyes shining. "I wonder what Mr. Toad will say!" he gasped, bouncing on his tiny feet.',
      '"Let’s find out together!" Maple replied with a smile, as the door creaked open.',
      'Mr. Toad appeared, his face lighting up with a warm smile. "Ah, my dear friends! What a lovely surprise!" he greeted.',
      // Scene 5 (Pages 16-19)
      'Suddenly, a magical moment unfolded as the first snowflakes began to fall softly from the sky. Maple and Hugo giggled, surrounded by colorful autumn leaves, feeling the enchantment in the air.',
      '"Look, Hugo! It’s snowing!" Maple laughed, her eyes wide with delight.',
      '"This is so beautiful!" Hugo exclaimed, twirling in the gentle snowfall. "Can we catch a snowflake?"',
      'As the snowflakes danced around them, the friends felt the joy of adventure and the warmth of their friendship.',
      // Scene 6 (Pages 20-23)
      'In a heartwarming ending scene, Maple and Hugo sat side by side, surrounded by falling snowflakes. The forest had transformed into a snowy wonderland, glistening under the soft light.',
      '"Isn’t this perfect?" Maple sighed contentedly, her heart full of happiness.',
      '"Yes! I love this place!" Hugo replied, snuggling closer to his friend. "And I love our adventures together!"',
      'With smiles on their faces, they enjoyed the magic of winter, knowing that their friendship was the greatest adventure of all.',
    ],
  ),

  // ── 36. FINN AND THE WHISPERING ISLAND (Adventure 🎈) ────────────────────
  PredefinedStory(
    id: 'finn_sunken_compass',
    title: 'Finn and the Whispering Island',
    description: 'Join Finn, Ruby, and Captain Barnacle on an enchanting adventure to a whispering island filled with wonders beyond dreams.',
    category: 'Adventure 🎈',
    coverEmoji: '🧭',
    themeColor: const Color(0xFF0D9488),
    characters: const [
      {'name': 'Finn', 'gender': 'male'},
      {'name': 'Ruby', 'gender': 'female'},
      {'name': 'Captain Barnacle', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('finn'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'On a sun-kissed morning at Driftwood Cove, Finn discovered an old bottle bobbing in the waves. Inside was a treasure map that glimmered with secrets. "Look, Ruby!" he exclaimed, his eyes wide with wonder.',
      'Ruby fluffed her scarlet feathers, perched on Finn\'s shoulder. "What do you think it leads to?" she chirped. Finn grinned, holding his glowing brass compass close. "Adventure awaits, my feathery friend!"',
      'They sailed on their trusty ship, the Sea Breeze, where Captain Barnacle the gentle giant sea-otter awaited. "Ready for the journey, young explorers?" he asked warmly. "Aye, Captain!" Finn cheered excitedly.',
      'As they passed under singing mist arches, shimmering melodies floated through the air. Finn laughed, \'It\'s like the wind is telling us secrets!\' Ruby swooped around joyfully, her laughter ringing like tiny bells.',
      // Scene 2 (Pages 4-7)
      'Suddenly, the map led them to a glimmering coastline where the waves whispered. "This must be the Whispering Island!" Finn exclaimed, heart racing with excitement. \'Let\'s explore!\' Ruby flapped her wings in agreement.',
      'As they stepped onto the warm, sandy shore, colorful flowers danced in the breeze. Captain Barnacle smiled, "Keep your eyes open; this island is full of surprises." Finn nodded, ready for the magic ahead.',
      'Exploring deeper, they found crystal waterfalls cascading like liquid light. "Look at the colors!" Finn gasped excitedly. \'It\'s as if the rainbows have come to play!\' Ruby chirped, "Can we taste the water?"',
      'They filled their cups with the sparkling water, and it tasted like dreams come true. Finn grinned, "This is the best adventure ever!" Ruby twirled in delight, "Let’s find more treasures!"',
      // Scene 3 (Pages 8-11)
      'Next, they discovered towering trees that hummed sweet melodies. "What makes them sing?" Finn wondered, intrigued. Captain Barnacle replied thoughtfully, "Perhaps they’re telling the stories of this magical island."',
      'Suddenly, a fruity message from a nearby tree caught Ruby\'s eye. "Look, Finn! Humming fruits!" she cried happily. "Let’s pick some and see what they taste like!" Finn nodded eagerly, plucking a shimmering fruit.',
      'As they took a bite, the flavors burst like fireworks in their mouths. "Yum!" Finn cheered. "It’s like eating happiness!" Ruby flapped her wings, "These are the tastiest treats ever!"',
      'But then, they noticed something odd; the fruits began to fade! "Oh no!" Finn gasped. "We need to help them!" Captain Barnacle said with determination, "Together, we can save this enchanted island."',
      // Scene 4 (Pages 12-15)
      'They gathered all their courage, ready to find out how to restore the fruits\' glow. \'Maybe the waterfall\'s magic can help us!\' Finn suggested bravely. Ruby nodded, "Let’s hurry!"',
      'At the shimmering waterfall, they met a wise old fish. "To bring life back to the fruits, you must sing your hearts out!" he instructed kindly. Finn smiled, "We can do that!"',
      'As Finn, Ruby, and Captain Barnacle sang with all their might, the island resonated in harmony. "Feel the magic grow!" cheered Ruby. The fruits began to glow even brighter, filling the air with joy.',
      'With one final note, the fruits sparkled brilliantly again. "We did it!" Finn shouted with joy. Captain Barnacle laughed heartily, "Your teamwork saved the day!"',
      // Scene 5 (Pages 16-19)
      'The island celebrated, and the trees danced in delight. "Thank you for believing in the magic!" the wise fish said with a joyful twinkle in his eye. Finn beamed, "We’ll always cherish this adventure!"',
      'As they boarded the Sea Breeze, the fruit trees sang a final song of gratitude. "You’ll always be welcome here!" they echoed. Finn waved back, feeling warmth in his heart.',
      'On the way home, Finn looked at Ruby and Captain Barnacle. "What a magical place!" he said, reflecting on their adventure. Ruby chirped, "Let’s tell everyone about our journey!"',
      'Captain Barnacle nodded enthusiastically, "Stories of adventure are the best treasures of all!" They sailed back, the setting sun painting the sky with dreams of tomorrow.',
      // Scene 6 (Pages 20-23)
      'As they reached Driftwood Cove, Finn felt grateful for the friends he’d made and the magic they’d shared. "Let’s keep exploring together!" he declared. Ruby smiled, "Always!"',
      'They promised to return to the Whispering Island one day. "Adventure is always out there, waiting for us!" Finn said excitedly. Captain Barnacle laughed gently, "Let’s make it our mission!"',
      'With hearts full of laughter and hope, they set sail toward the horizon. Finn, Ruby, and Captain Barnacle knew their adventures were just beginning. "To more magical days ahead!" they cheered together.',
      'And so, under the glow of the stars, they drifted homeward, ready for whatever wonders awaited them next. Adventure, friendship, and a touch of magic would always guide their way.',
    ],
  ),

  // ── 37. CAPTAIN BUBBLE AND THE RAINBOW REEF (Ocean 🌊) ────────────────────
  PredefinedStory(
    id: 'captain_bubble_rainbow_reef',
    title: 'Captain Bubble and the Rainbow Reef',
    description: 'Join Captain Bubble, Cleo, and Professor Ink on a heartwarming ocean adventure to help a shy whale shine at the Rainbow Reef Concert!',
    category: 'Ocean 🌊',
    coverEmoji: '🐠',
    themeColor: const Color(0xFF2563EB),
    characters: const [
      {'name': 'Captain Bubble', 'gender': 'male'},
      {'name': 'Cleo', 'gender': 'female'},
      {'name': 'Professor Ink', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('bubble'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'In the shimmering waters of Rainbow Reef, colorful fish danced around a coral stage. Today was the day of the grand concert, and all sea creatures buzzed with excitement. Captain Bubble, the playful orange-and-white clownfish, swished his tail in glee.',
      '"I can hardly wait!" he cheered happily. Beside him floated Cleo, the graceful turquoise manta ray, gliding like a delicate ribbon through the waves. "It’s going to be a magical day!" she replied with a twinkle in her eye.',
      'Professor Ink, the cheerful purple squid, juggled coral flutes, his eyes sparkling. "Who will take center stage?" he asked, his voice bubbling with joy. Just then, they noticed a shy baby humpback whale peeking from behind the reef.',
      'The little whale trembled with fear. "I want to sing, but what if I mess up?" he whispered softly. Captain Bubble floated closer, determination sparkling in his eyes. "You can do it! We’ll help you!"',
      // Scene 2 (Pages 4-7)
      'As the sun rose higher, golden rays kissed the ocean’s surface. The concert was about to start, but the baby whale was still too shy. Cleo swam gently to him. "Wait! Let’s make it special together!" she suggested.',
      '"How can we do that?" asked the whale, his voice barely above a bubble. Professor Ink waved his tentacles and said, "With the ocean as our orchestra! Let’s gather the sea-anemones and conch horns!"',
      'The baby whale blinked, eyes widening. "You really think that will help?" Cleo nodded, her smile radiant. "Together, we can create a beautiful melody!" Captain Bubble swirled around them, filled with enthusiasm. "Let’s go!"',
      'With laughter and teamwork, they set out to gather the sea-anemones, waving their colorful arms in rhythms. Bubbles floated joyously as the conch horns began to bubble and hum. "This is going to be amazing!" Captain Bubble cheered.',
      // Scene 3 (Pages 8-11)
      'As they arranged the instruments, the shy baby whale watched. "Will I really be able to sing?" he asked, uncertainty still in his voice. "Absolutely!" Cleo encouraged, her soothing presence encircling him like a warm hug.',
      '"Just remember," Professor Ink added, "the music comes from your heart." The whale took a deep breath, the waves dancing with hope. "Okay, let’s give it a try!"',
      'With all the sea-anemones swaying and the conch horns bubbling, they formed a harmonious sea symphony. The shy whale began to sing, his voice timid but true. Captain Bubble cheered, "That’s it! Let the ocean hear you!"',
      'Cleo glided gracefully, encouraging him with her soft movements. "Feel the rhythm! You’re not alone!" she whispered gently, her smile gleaming like sunlight on water. The baby whale smiled back, his confidence growing like seaweed in the waves.',
      // Scene 4 (Pages 12-15)
      'As the concert finally began, creatures from all around the reef gathered. The baby whale took a deep breath, his friends by his side. With Captain Bubble leading the orchestra, the sea-anemones danced and swayed.',
      '"Let’s make music together!" Professor Ink announced with excitement. The conch horns blared in a cheerful tune, filling the ocean with bubbling notes. "It’s time to shine!" Captain Bubble encouraged.',
      'As the baby whale opened his mouth to sing, his voice echoed beautifully through the watery depths. The audience gasped excitedly! "Oh, what a lovely song!" Cleo exclaimed, her wings shimmering with pride.',
      'With every note, the baby whale felt lighter. "I can do this!" he bellowed joyfully, his shyness melting away. "Thank you for believing in me!" The crowd erupted in applause, the ocean sparkling with admiration.',
      // Scene 5 (Pages 16-19)
      'At the end of the concert, the sea creatures cheered and clapped. Captain Bubble beamed with pride as the baby whale glided through the water, happiness radiating from him. Cleo waved her fins, her heart soaring.',
      'Professor Ink wiggled with joy, "You were magnificent!" he grinned. The baby whale beamed, feeling a warmth inside. "I couldn’t have done it without my friends!" he replied gratefully, his voice now filled with confidence.',
      '"Friendship makes everything possible!" Captain Bubble cheered, his miniature captain hat perched atop his head. Cleo twirled around them, her movement graceful, as the sparkling ocean surrounded the trio in a magical embrace.',
      'The concert was a success, filled with laughter and joy. The baby whale learned he could do anything with his friends by his side. "Let’s do this again next year!" he suggested excitedly.',
      // Scene 6 (Pages 20-23)
      'Captain Bubble and Cleo agreed, their eyes shining bright. "Every concert will be a masterpiece!" she promised, her wings fluttering in delight. Professor Ink smiled, "And I’ll bring even more coral flutes!"',
      'As they swam back home, the ocean glimmered with possibilities. The baby whale felt a sense of belonging, ready to embrace new adventures. "Thank you for helping me find my voice!" he said, his heart overflowing with gratitude.',
      'Captain Bubble, Cleo, and Professor Ink shared stories of their day, laughter echoing through the waves. Together, they made a pact to always support each other, in music and in life. "To friendship!" they cheered in unison.',
      'And from that day on, the Rainbow Reef was never just a place for concerts; it became a home where dreams blossomed and friendships sparkled like the sea. Every wave whispered, ‘You are never alone!’',
    ],
  ),

  // ── 38. SNOOZE SLOTH'S MIDNIGHT PICNIC (Bedtime 🌙) ────────────────────
  PredefinedStory(
    id: 'snooze_midnight_picnic',
    title: 'Snooze Sloth\'s Midnight Picnic',
    description: 'Join Snooze the baby sloth on a magical midnight picnic filled with glowing fireflies and warm cocoa under the stars.',
    category: 'Bedtime 🌙',
    coverEmoji: '🦥',
    themeColor: const Color(0xFF4F46E5),
    characters: const [
      {'name': 'Snooze', 'gender': 'male'},
      {'name': 'Bea', 'gender': 'female'},
      {'name': 'Papa Moss', 'gender': 'male'},
    ],
    pageAssetImages: _sixSceneMap('snooze'),
    pages: const [
      // Scene 1 (Pages 0-3)
      'Snooze the gentle smiling baby sloth lay comfortably in his star-patterned green pajamas. His cozy woven hammock swayed gently in the moonlight, where twinkling stars and distant fireflies sparkled like tiny jewels above.',
      'As he gazed out at the magical canopy, he whispered, "Look at all those stars! They\'re dancing just for me!" His heart filled with wonder as he cuddled deeper into his hammock.',
      'With a soft sigh, he closed his eyes for just a moment, feeling the warmth of his dreams wrap around him like a cozy blanket.',
      'The moon shone brightly, casting a silvery glow over the sleepy forest, while Snooze\'s peaceful breaths matched the gentle rhythm of the night.',
      // Scene 2 (Pages 4-7)
      'In the treetops, Bea, the tiny glowing firefly, zipped around excitedly. "Papa Moss! Can we have a midnight picnic?" she asked with a bright shimmer in her eyes.',
      'Papa Moss, warm and fluffy, smiled and adjusted his leafy crown. "A picnic sounds delightful, dear Bea! Let\'s share some tasty treats under the stars!"',
      'Bea twirled in the air, her glowing light flickering like a tiny lantern. "I can gather some yummy snacks! Will you help me, Papa?"',
      'With a chuckle, Papa Moss replied, "Of course, little one! Together, we’ll make it a night to remember!" The leaves rustled softly around them, ready for adventure.',
      // Scene 3 (Pages 8-11)
      'Soon, they spread a colorful blanket beneath the glowing lanterns made of banana leaves. Snooze beamed as he held a honey-chamomile cocoa teacup in his tiny paws.',
      '"This cocoa is the best!" Snooze cheered, taking a happy sip. The warmth spread through him like sunshine on a chilly day.',
      'Bea flitted around him, her light illuminating the surrounding trees. "And look at how beautiful everything is! It\'s like a fairytale!" she exclaimed.',
      'The night buzzed with excitement as fireflies joined the picnic, their bright lights twinkling like stars come down to play.',
      // Scene 4 (Pages 12-15)
      'Under the starry sky, Papa Moss began to tell his favorite tales. "Once upon a time, in a land far away, lived a brave little sloth..." he began.',
      'Snooze listened with delight, his eyes wide with wonder. "What happened next, Papa?" he gasped, hanging onto every word.',
      'Bea glowed brighter with each story, her excitement fueling the magic of the moment. "Tell us more, please!" she pleaded, her tiny voice full of eagerness.',
      'As the stars twinkled above, their hearts filled with warmth, friendship, and the magic that stories create.',
      // Scene 5 (Pages 16-19)
      'The trio sat close together, laughter bubbling like sweet cocoa. Snooze smiled contentedly, surrounded by the dancing fireflies that sparkled in the night.',
      '"I love our picnics!" he exclaimed joyfully, raising his cup in a toast. "To friendship!"',
      '"To friendship!" Bea and Papa Moss echoed, their hearts shining bright with love.',
      'As the fireflies danced around them, the air was filled with a sense of joy and togetherness that wrapped them up like a warm hug.',
      // Scene 6 (Pages 20-23)
      'As the night began to fade, Snooze snuggled back into his hammock. The gentle light of the fading fireflies surrounded him like a soft glow.',
      '"Goodnight, dear friends," he whispered, his eyes growing heavy. "Thank you for the best picnic ever!"',
      'Papa Moss and Bea nestled close by, sharing smiles and warmth. "Sweet dreams, Snooze! We’ll have more adventures tomorrow!" Bea chimed softly.',
      'With a contented sigh, Snooze drifted off to sleep, enveloped in warmth, love, and the sweet memories of a magical midnight picnic.',
    ],
  ),
];
