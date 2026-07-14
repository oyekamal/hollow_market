import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// A ghost customer. The needed potion is chosen by Dart BEFORE the LLM runs —
/// the model only invents the character around it, so it can never break fairness.
class Ghost {
  final String name;
  final String story;
  final String request;
  final String neededPotionId;
  final bool aiGenerated;
  Ghost(this.name, this.story, this.request, this.neededPotionId, {this.aiGenerated = false});
}

class Potion {
  final String id, name, emoji, essence;
  const Potion(this.id, this.name, this.emoji, this.essence);
}

const potions = [
  Potion('memory', 'Draught of Remembrance', '🫙', 'recovering a lost memory'),
  Potion('love', 'Elixir of Old Love', '💗', 'feeling a lost love once more'),
  Potion('courage', 'Tincture of Courage', '🦁', 'finding courage for something unfinished'),
  Potion('sleep', 'Nightshade Lullaby', '🌙', 'finally resting in peace'),
  Potion('warmth', 'Ember Cordial', '🔥', 'feeling warmth again in the cold beyond'),
  Potion('silence', 'Hushwater', '🤫', 'quieting a voice that torments them'),
  Potion('luck', 'Clover Ferment', '🍀', 'changing the fortune of someone left behind'),
  Potion('farewell', 'Last Goodbye Tonic', '🕊️', 'saying a goodbye they never got to say'),
];

Potion potionById(String id) => potions.firstWhere((p) => p.id == id);

/// Template fallbacks — the game must never block on the model.
const _fallbackGhosts = {
  'memory': ['Elsbeth the Faded', 'I once knew a song… my mother\'s… it slips away like water.', 'Something to bring back what the fog has taken from me.'],
  'love': ['Tomas of the Bridge', 'She waited for me at the harbor. I never came home from the sea.', 'I wish to feel her hand in mine, just once more.'],
  'courage': ['Wren the Unspoken', 'I died with the words still in my throat.', 'Give me the strength to say what I could not in life.'],
  'sleep': ['Old Man Harrow', 'Three hundred years I have wandered these stalls.', 'I am so tired, shopkeeper. Help me lie down at last.'],
  'warmth': ['The Frost Child', 'I remember a hearth, and hands that tucked me in.', 'It is so cold where I am. Have you anything like a fire?'],
  'silence': ['Marguerite the Haunted', 'Even the dead can be haunted. His voice follows me still.', 'I need quiet. Blessed, endless quiet.'],
  'luck': ['Piper Vane', 'My daughter still plays my old fiddle on the corner where I died.', 'Not for me — for her. Let the coins fall kinder for her.'],
  'farewell': ['Captain Ilse', 'The storm took me before I could turn the ship around.', 'One chance to wave from the shore. That is all I ask.'],
};

Ghost fallbackGhost(String potionId) {
  final f = _fallbackGhosts[potionId]!;
  return Ghost(f[0], f[1], f[2], potionId);
}

/// Lenient extraction of {name, story, request} from small-model output.
/// Tiny models often wrap JSON in prose or malform it — scrape what we can.
Ghost? parseGhost(String raw, String potionId, String potionName) {
  Map<String, dynamic> j = {};
  final m = RegExp(r'\{[\s\S]*?\}').firstMatch(raw);
  if (m != null) {
    try {
      j = jsonDecode(m.group(0)!) as Map<String, dynamic>;
    } catch (_) {}
  }
  String? field(String key) {
    final v = j[key];
    if (v is String && v.trim().isNotEmpty) return v.trim();
    final rx = RegExp('"?$key"?\\s*[:=]\\s*"([^"]{2,160})"').firstMatch(raw);
    return rx?.group(1)?.trim();
  }

  final name = field('name');
  final story = field('story');
  final request = field('request');
  if (name == null || story == null || request == null) return null;
  // small models sometimes parrot the schema placeholders back
  if (RegExp(r'evocative|ghost name|one tragic|cryptic sentence', caseSensitive: false)
      .hasMatch('$name $story $request')) {
    return null;
  }
  // The request must stay cryptic — reject if the model blurted the potion name.
  if (request.toLowerCase().contains(potionName.toLowerCase())) return null;
  return Ghost(_clip(name, 40), _clip(story, 200), _clip(request, 200), potionId, aiGenerated: true);
}

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

abstract class LlmDirector {
  Future<Ghost> summonGhost(String potionId);
}

/// Talks to a local Ollama server. Fully offline; swap this class for a
/// flutter_gemma implementation on mobile without touching game code.
class OllamaDirector implements LlmDirector {
  final String model;
  final String host;
  // llama3.2 3B: much better instruction-following than sub-1B models, and
  // ghosts generate between nights so ~15s/ghost never blocks play.
  OllamaDirector({this.model = 'llama3.2:latest', this.host = 'http://127.0.0.1:11434'});

  @override
  Future<Ghost> summonGhost(String potionId) async {
    final potion = potionById(potionId);
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final req = await client.postUrl(Uri.parse('$host/api/generate'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'model': model,
        'stream': false,
        'format': 'json',
        'options': {'temperature': 0.9, 'num_predict': 160},
        'prompt': 'Invent a ghost customer for a haunted night-market potion shop. '
            'The ghost secretly needs help with: ${potion.essence}. '
            'Reply ONLY with JSON: {"name":"evocative ghost name","story":"one tragic sentence about their death or unfinished business","request":"one cryptic sentence asking the shopkeeper for help WITHOUT naming any potion"}. '
            'The request must hint at ${potion.essence} but never say "${potion.name}".',
      }));
      final res = await req.close().timeout(const Duration(seconds: 60));
      final body = await res.transform(utf8.decoder).join();
      client.close();
      final raw = (jsonDecode(body) as Map<String, dynamic>)['response'] as String? ?? '';
      return parseGhost(raw, potionId, potion.name) ?? fallbackGhost(potionId);
    } catch (_) {
      return fallbackGhost(potionId);
    }
  }
}

/// Deterministic director for tests / no-Ollama machines.
class TemplateDirector implements LlmDirector {
  @override
  Future<Ghost> summonGhost(String potionId) async => fallbackGhost(potionId);
}

/// Picks which potions tonight's ghosts need. Pure Dart — never the model.
List<String> rollNightNeeds(int count, Random rng) {
  final ids = potions.map((p) => p.id).toList()..shuffle(rng);
  return ids.take(count).toList();
}
