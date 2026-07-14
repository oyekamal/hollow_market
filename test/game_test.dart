import 'package:flutter_test/flutter_test.dart';
import 'package:hollow_market/llm.dart';
import 'package:hollow_market/main.dart';

void main() {
  group('parseGhost (lenient parsing of small-model output)', () {
    test('clean JSON parses', () {
      final g = parseGhost(
          '{"name":"Vera of the Well","story":"She fell in 1892.","request":"Something to make the whispers stop."}',
          'silence',
          'Hushwater');
      expect(g, isNotNull);
      expect(g!.name, 'Vera of the Well');
      expect(g.aiGenerated, isTrue);
    });

    test('JSON wrapped in prose still parses', () {
      final g = parseGhost(
          'Sure! Here is your ghost: {"name":"Tam","story":"Died cold.","request":"I miss the hearth."} Hope you like it!',
          'warmth',
          'Ember Cordial');
      expect(g, isNotNull);
      expect(g!.request, 'I miss the hearth.');
    });

    test('malformed JSON falls back to field scraping', () {
      final g = parseGhost(
          'name: "Old Bren" story: "Lost at sea." request: "Let me wave to the shore once more."',
          'farewell',
          'Last Goodbye Tonic');
      expect(g, isNotNull);
      expect(g!.name, 'Old Bren');
    });

    test('rejects output that names the potion (spoils the puzzle)', () {
      final g = parseGhost(
          '{"name":"X","story":"Y.","request":"Please give me the Hushwater now."}', 'silence', 'Hushwater');
      expect(g, isNull);
    });

    test('rejects schema-parroting (real smollm2 output)', () {
      final g = parseGhost(
          '{"name":"evocative ghost name","story":"a sad tale of a loved one\'s passing","request":"an intriguing sentence that needs to be heard"}',
          'silence',
          'Hushwater');
      expect(g, isNull);
    });

    test('garbage returns null (caller uses fallback)', () {
      expect(parseGhost('the the the potion good', 'luck', 'Clover Ferment'), isNull);
    });

    test('every potion has a fallback ghost', () {
      for (final p in potions) {
        final g = fallbackGhost(p.id);
        expect(g.neededPotionId, p.id);
        expect(g.request, isNotEmpty);
      }
    });
  });

  group('GameState (full run with template director)', () {
    Future<GameState> newGame() async {
      final g = GameState(TemplateDirector(), seed: 42);
      // first night prep is async; pump until ready
      while (g.night == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return g;
    }

    test('night 1 begins with a customer and full queue', () async {
      final g = await newGame();
      expect(g.night, 1);
      expect(g.current, isNotNull);
      expect(g.queue.length, ghostsPerNight - 1);
    });

    test('correct serve pays out, wrong serve costs reputation', () async {
      final g = await newGame();
      final rep = g.reputation, gold = g.gold;
      g.serve(g.current!.neededPotionId); // correct
      expect(g.gold, gold + 8);
      expect(g.reputation, rep + 1);
      final wrong = potions.firstWhere((p) => p.id != g.current!.neededPotionId && (g.stock[p.id] ?? 0) > 0);
      final rep2 = g.reputation;
      g.serve(wrong.id);
      expect(g.reputation, rep2 - 1);
    });

    test('serving with zero stock is a no-op', () async {
      final g = await newGame();
      final id = g.current!.neededPotionId;
      g.stock[id] = 0;
      final servedBefore = g.served;
      g.serve(id);
      expect(g.served, servedBefore);
    });

    test('run ends when reputation hits zero', () async {
      final g = await newGame();
      while (!g.runOver) {
        if (g.current != null) {
          final wrongId = potions.firstWhere((p) => p.id != g.current!.neededPotionId).id;
          g.stock[wrongId] = (g.stock[wrongId] ?? 0) + 1; // never run dry
          g.serve(wrongId);
        } else if (g.nightOver) {
          g.beginNight();
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }
      expect(g.runOver, isTrue);
      expect(g.reputation, 0);
    });

    test('full 7-night run: serve everyone correctly, restock at dusk, survive', () async {
      final g = await newGame();
      while (!g.runOver) {
        if (g.current != null) {
          if ((g.stock[g.current!.neededPotionId] ?? 0) == 0) g.stock[g.current!.neededPotionId] = 1;
          g.serve(g.current!.neededPotionId);
        } else if (g.nightOver) {
          while (g.gold >= 4) {
            g.restock(potions.first.id);
          }
          g.beginNight();
          // let background pregen settle
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }
      expect(g.night, totalNights);
      expect(g.reputation, greaterThan(0));
      expect(g.correct, totalNights * ghostsPerNight);
      expect(g.score, greaterThan(0));
    });
  });
}
