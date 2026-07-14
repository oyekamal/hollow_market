# 🏮 Hollow Market

**A ghost-shop puzzle game where every customer is written, live, by an AI running on your own machine.** Flutter + a local LLM (Ollama) — no cloud, no API keys, fully offline.

![Hollow Market — a ghost customer asks for help](docs/screenshot-night.png)

## The game, in 30 seconds

You run a potion shop in a haunted night market. **Ghosts come in, but they never say what they want.** They tell you their story and make a cryptic request — and you have to figure out which of your 8 potions their soul truly needs.

That's the whole game: **read the ghost, guess the potion.**

### A real example (from the screenshot above)

> **Kazumi's Whisper** 👻
> *"Drowned in the frozen canal on a winter's night, her spirit trapped between worlds…"*
> **"A gentle warmth can be found in the spaces where darkness gathers, yet the shadows seem to swallow it whole, and I fear I am losing myself in the cold darkness that awaits."**

She drowned in ice. She keeps talking about cold and warmth. The answer is the **🔥 Ember Cordial** — the potion for *feeling warmth again*. Click it and she fades with a smile.

This ghost wasn't written by a human. **A local LLM invented her** — name, death, and riddle — seconds before she walked in.

### Rules

- **Guess right** → +8 gold, +1 ⭐ reputation
- **Guess wrong** → +1 gold, **−1 ⭐** (the ghost tells you what they actually needed, so you learn)
- Each potion you serve is gone — **restock at dusk** for 4 gold each
- **Reputation hits 0 → game over.** Survive all **7 nights** for your final legacy score

### The 8 potions

| | Potion | A ghost needs it when… |
|---|---|---|
| 🫙 | Draught of Remembrance | they've lost a memory |
| 💗 | Elixir of Old Love | they long for someone they loved |
| 🦁 | Tincture of Courage | they left something unsaid or undone |
| 🌙 | Nightshade Lullaby | they're tired of wandering and want to rest |
| 🔥 | Ember Cordial | they're cold and miss warmth |
| 🤫 | Hushwater | a voice or memory torments them |
| 🍀 | Clover Ferment | they want luck for someone still alive |
| 🕊️ | Last Goodbye Tonic | they never got to say farewell |

## 🚀 Run it

```bash
# 1. A local LLM via Ollama (free): https://ollama.com
ollama pull llama3.2

# 2. Run the game
git clone https://github.com/oyekamal/hollow_market.git
cd hollow_market
flutter run -d linux        # or: flutter build linux --release
```

No Ollama running? The game still works — it quietly falls back to hand-written template ghosts (marked 📜).

## 🧠 How the AI is wired in (the interesting part)

Local small models are **slow** (seconds per response) and **unreliable** (malformed output, schema parroting). The game is designed so neither matters:

```
Dart picks the ghost's secret needed potion  ←  fairness never depends on the model
        ↓
LLM invents the character around it           ←  name + death story + cryptic request
        ↓
Lenient parse → reject spoilers/parroting → template fallback if garbage
        ↓
Next night's ghosts generate WHILE you play tonight  ←  latency is invisible
```

- `lib/llm.dart` — `LlmDirector` interface, Ollama implementation, parser, fallbacks. Swap in a [flutter_gemma](https://pub.dev/packages/flutter_gemma) implementation for on-device mobile without touching game code.
- `lib/main.dart` — all game state and UI. The model is never in the loop for rules, scoring, or economy.
- `test/game_test.dart` — 12 tests: parser edge cases (including real captured model garbage) and full simulated 7-night runs.

**Pattern:** *LLM as content director, code as referee.* The model writes the fiction; deterministic code owns the game.

## 🗺️ Roadmap

- Ingredient crafting (brew potions instead of buying)
- LLM-written ghost reactions when served right/wrong
- Difficulty: vaguer riddles at higher reputation
- Android/iOS via flutter_gemma (fully on-device)
- Run modifiers & meta-progression (it's a roguelike at heart)

## 📄 License

MIT

---

`#flutter` `#local-llm` `#ollama` `#llama` `#offline-ai` `#game` `#roguelike` `#procedural-generation` `#ai-game` `#dart`
