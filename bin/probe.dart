// ponytail: manual smoke probe — `dart run bin/probe.dart` hits the real local LLM.
import 'package:hollow_market/llm.dart';

Future<void> main() async {
  final director = OllamaDirector();
  for (final id in ['silence', 'love']) {
    final sw = Stopwatch()..start();
    final g = await director.summonGhost(id);
    print('[$id] ${sw.elapsed.inSeconds}s  ai=${g.aiGenerated}');
    print('  ${g.name} — ${g.story}');
    print('  "${g.request}"\n');
  }
}
