/// Utility to split story text into pages following strict child reading rules:
/// 1. At most ~18-19 words per page.
/// 2. Whole character dialogues are kept intact on a single page (never split mid-quote).
class StoryPageSplitter {
  static List<String> splitIntoPages(String rawText, {int maxWords = 19}) {
    if (rawText.trim().isEmpty) return [];

    // Separate raw text into paragraph blocks
    final List<String> rawBlocks = rawText
        .split(RegExp(r'\n\n+|\n'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final List<String> pages = [];

    for (final rawBlock in rawBlocks) {
      final subPages = _processBlock(rawBlock, maxWords);
      pages.addAll(subPages);
    }

    return pages.isNotEmpty ? pages : [rawText];
  }

  static List<String> _processBlock(String block, int maxWords) {
    final List<String> pages = [];
    final bool hasQuote = block.contains('"') || block.contains('“') || block.contains('”') ||
        block.contains("'") || block.contains('‘') || block.contains('’');
    final words = block.split(RegExp(r'\s+'));

    // If block fits within maxWords, keep as single page
    if (words.length <= maxWords) {
      pages.add(block);
      return pages;
    }

    // If block has quotes, extract whole dialogues
    if (hasQuote) {
      final RegExp quoteRegex = RegExp(
        r'("[^"]+"|[\u201C][^\u201D]+[\u201D]|[\u2018][^\u2019]+[\u2019]|(?<=^|[\s(])\x27(.+?)\x27(?=\s|$|[.,!?;:)]))',
      );
      final matches = quoteRegex.allMatches(block);

      if (matches.isNotEmpty) {
        int lastEnd = 0;
        const speechVerbs =
            'said|asked|called|yelled|shouted|sighed|replied|cried|whispered|exclaimed|'
            'muttered|laughed|sobbed|begged|warned|promised|wondered|murmured|giggled|'
            'gasped|cheered|roared|groaned|chattered|squeaked|smiled|announced|beamed|'
            'breathed|urged|reassured|chimed|piped|growled|hooted|chirped|barked|meowed|'
            'purred|snickered|huffed|declared|pleaded|panted';

        for (final match in matches) {
          final beforeText = block.substring(lastEnd, match.start).trim();
          if (beforeText.isNotEmpty) {
            pages.addAll(_splitNarration(beforeText, maxWords));
          }

          // Full dialogue quote
          final quoteText = match.group(0)!.trim();
          
          // Capture trailing attribution like: 'Hello!' cheered Luna warmly.
          final remaining = block.substring(match.end);
          final attrMatch = RegExp(
            '^\\s*([^.!?"\u201C\u2018\x27]*?\\b(?:$speechVerbs)\\b[^.!?"\u201C\u2018\x27]*[.!?])',
            caseSensitive: false,
          ).firstMatch(remaining);
          
          if (attrMatch != null) {
            final fullDialogueWithAttr = '$quoteText ${attrMatch.group(1)!.trim()}';
            pages.add(fullDialogueWithAttr);
            lastEnd = match.end + attrMatch.end;
          } else {
            pages.add(quoteText);
            lastEnd = match.end;
          }
        }

        final afterText = block.substring(lastEnd).trim();
        if (afterText.isNotEmpty) {
          pages.addAll(_splitNarration(afterText, maxWords));
        }
        return pages.where((p) => p.trim().isNotEmpty).toList();
      }
    }

    // Otherwise split narration at sentence boundaries
    pages.addAll(_splitNarration(block, maxWords));
    return pages;
  }

  static List<String> _splitNarration(String text, int maxWords) {
    final sentences = text.split(RegExp(r'(?<=[.!?])\s+'));
    final List<String> pages = [];
    String currentPage = '';
    int currentWordCount = 0;

    for (final sentence in sentences) {
      final sWords = sentence.trim().split(RegExp(r'\s+')).length;
      if (currentWordCount + sWords <= maxWords) {
        currentPage = currentPage.isEmpty ? sentence : '$currentPage $sentence';
        currentWordCount += sWords;
      } else {
        if (currentPage.isNotEmpty) {
          pages.add(currentPage);
        }
        if (sWords > maxWords) {
          // Sub-split long sentence by word boundary
          final words = sentence.trim().split(RegExp(r'\s+'));
          for (int i = 0; i < words.length; i += maxWords) {
            final end = (i + maxWords < words.length) ? i + maxWords : words.length;
            pages.add(words.sublist(i, end).join(' '));
          }
          currentPage = '';
          currentWordCount = 0;
        } else {
          currentPage = sentence;
          currentWordCount = sWords;
        }
      }
    }
    if (currentPage.isNotEmpty) {
      pages.add(currentPage);
    }
    return pages;
  }
}
