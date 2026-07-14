import 'dart:math';

import 'package:flutter/material.dart';

import 'llm.dart';

void main() => runApp(const HollowMarketApp());

class HollowMarketApp extends StatelessWidget {
  const HollowMarketApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Hollow Market',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFF0d0a14),
          colorScheme: const ColorScheme.dark(primary: Color(0xFF9d7bd8), secondary: Color(0xFF5eead4)),
        ),
        home: GameScreen(director: OllamaDirector()),
      );
}

const int ghostsPerNight = 4;
const int totalNights = 7;

class GameState extends ChangeNotifier {
  final LlmDirector director;
  final Random rng;
  GameState(this.director, {int? seed}) : rng = Random(seed) {
    _prepareNight(1);
  }

  int night = 0;
  int gold = 20;
  int reputation = 5;
  int served = 0, correct = 0;
  Map<String, int> stock = {for (final p in potions) p.id: 2};
  List<Ghost> queue = [];
  Ghost? current;
  String? lastOutcome; // feedback line after serving
  bool nightOver = false, runOver = false, loadingGhosts = false;

  final Map<int, List<Ghost>> _pregen = {};

  Future<void> _prepareNight(int n) async {
    if (_pregen.containsKey(n)) return;
    loadingGhosts = night == 0; // only block UI for the very first night
    notifyListeners();
    final needs = rollNightNeeds(ghostsPerNight, rng);
    final ghosts = await Future.wait(needs.map(director.summonGhost));
    _pregen[n] = ghosts;
    loadingGhosts = false;
    if (night == 0) beginNight();
    notifyListeners();
  }

  void beginNight() {
    night++;
    queue = List.of(_pregen.remove(night) ?? [for (final id in rollNightNeeds(ghostsPerNight, rng)) fallbackGhost(id)]);
    current = queue.removeAt(0);
    nightOver = false;
    lastOutcome = null;
    _prepareNight(night + 1); // the LLM writes tomorrow's ghosts while you play tonight
    notifyListeners();
  }

  void serve(String potionId) {
    if (current == null || (stock[potionId] ?? 0) <= 0) return;
    stock[potionId] = stock[potionId]! - 1;
    served++;
    final ghost = current!;
    if (potionId == ghost.neededPotionId) {
      correct++;
      gold += 8;
      reputation = min(10, reputation + 1);
      lastOutcome = '✨ ${ghost.name} fades with a smile. +8 gold, +1 reputation.';
    } else {
      gold += 1;
      reputation -= 1;
      lastOutcome = '💨 ${ghost.name} drifts away unsatisfied… they needed the ${potionById(ghost.neededPotionId).name}. +1 gold, −1 reputation.';
    }
    if (reputation <= 0) {
      runOver = true;
      current = null;
      notifyListeners();
      return;
    }
    current = queue.isEmpty ? null : queue.removeAt(0);
    if (current == null) {
      nightOver = true;
      if (night >= totalNights) runOver = true;
    }
    notifyListeners();
  }

  void restock(String potionId) {
    if (gold < 4) return;
    gold -= 4;
    stock[potionId] = (stock[potionId] ?? 0) + 1;
    notifyListeners();
  }

  int get score => gold + reputation * 10 + correct * 5;
}

class GameScreen extends StatefulWidget {
  final LlmDirector director;
  const GameScreen({super.key, required this.director});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late GameState g;

  @override
  void initState() {
    super.initState();
    g = GameState(widget.director)..addListener(_refresh);
  }

  void _refresh() => setState(() {});

  @override
  void dispose() {
    g.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: g.loadingGhosts
                ? const _Splash()
                : g.runOver
                    ? _endScreen()
                    : g.nightOver
                        ? _duskScreen()
                        : _nightScreen(),
          ),
        ),
      ),
    );
  }

  Widget _hud() => Row(
        children: [
          Text('🏮 Hollow Market', style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          Text('Night ${g.night}/$totalNights   🪙 ${g.gold}   ⭐ ${g.reputation}/10',
              style: const TextStyle(fontSize: 15, color: Color(0xFFc9b8e8))),
        ],
      );

  Widget _nightScreen() {
    final ghost = g.current!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hud(),
        const SizedBox(height: 18),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: Card(
            key: ValueKey(ghost.name + g.served.toString()),
            color: const Color(0xFF1a1426),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const Text('👻', style: TextStyle(fontSize: 34)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(ghost.name,
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: Color(0xFFd8c9f5))),
                    ),
                    if (!ghost.aiGenerated)
                      const Tooltip(message: 'template ghost (LLM unavailable or output rejected)', child: Text('📜', style: TextStyle(fontSize: 14))),
                  ]),
                  const SizedBox(height: 10),
                  Text(ghost.story, style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xFF9a8fb0), height: 1.4)),
                  const SizedBox(height: 10),
                  Text('“${ghost.request}”', style: const TextStyle(fontSize: 16, height: 1.45)),
                ],
              ),
            ),
          ),
        ),
        if (g.lastOutcome != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(g.lastOutcome!, style: const TextStyle(fontSize: 13, color: Color(0xFF5eead4))),
          ),
        const SizedBox(height: 14),
        const Text('Choose the potion this soul truly needs:', style: TextStyle(color: Color(0xFF9a8fb0))),
        const SizedBox(height: 8),
        Expanded(child: _potionGrid(onTap: g.serve, showStock: true)),
        Text('${g.queue.length} more soul${g.queue.length == 1 ? '' : 's'} waiting in the mist…',
            style: const TextStyle(fontSize: 12, color: Color(0xFF6a5f80))),
      ],
    );
  }

  Widget _potionGrid({required void Function(String) onTap, required bool showStock}) {
    return GridView.count(
      crossAxisCount: 4,
      childAspectRatio: 1.35,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: [
        for (final p in potions)
          _PotionTile(
            potion: p,
            count: g.stock[p.id] ?? 0,
            enabled: !showStock || (g.stock[p.id] ?? 0) > 0,
            onTap: () => onTap(p.id),
          ),
      ],
    );
  }

  Widget _duskScreen() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hud(),
          const SizedBox(height: 24),
          Text('🌒 Dawn approaches…', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          const Text('Restock your shelves (4 🪙 each) before the next night falls.',
              style: TextStyle(color: Color(0xFF9a8fb0))),
          const SizedBox(height: 12),
          Expanded(child: _potionGrid(onTap: g.restock, showStock: false)),
          FilledButton(
            onPressed: g.beginNight,
            child: Text('Open the shop — Night ${g.night + 1}'),
          ),
        ],
      );

  Widget _endScreen() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(g.reputation <= 0 ? '🕯️ The market forgets you.' : '🌅 Seven nights survived.',
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          Text('Souls served: ${g.served}   ·   Truly helped: ${g.correct}', style: const TextStyle(color: Color(0xFF9a8fb0))),
          const SizedBox(height: 6),
          Text('Final legacy: ${g.score}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF9d7bd8))),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => setState(() {
              g.removeListener(_refresh);
              g = GameState(widget.director)..addListener(_refresh);
            }),
            child: const Text('Open a new shop'),
          ),
        ],
      );
}

class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('🏮', style: TextStyle(fontSize: 60)),
          SizedBox(height: 14),
          Text('Hollow Market', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
          SizedBox(height: 8),
          Text('The spirits are writing tonight\'s stories…', style: TextStyle(color: Color(0xFF9a8fb0))),
          SizedBox(height: 18),
          SizedBox(width: 180, child: LinearProgressIndicator()),
        ],
      );
}

class _PotionTile extends StatelessWidget {
  final Potion potion;
  final int count;
  final bool enabled;
  final VoidCallback onTap;
  const _PotionTile({required this.potion, required this.count, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: enabled ? const Color(0xFF201936) : const Color(0xFF15101f),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(potion.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(height: 4),
                Text(potion.name,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: enabled ? const Color(0xFFd8c9f5) : const Color(0xFF554a6a))),
                Text('×$count', style: const TextStyle(fontSize: 11, color: Color(0xFF6a5f80))),
              ],
            ),
          ),
        ),
      );
}
