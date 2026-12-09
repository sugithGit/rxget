// Checks line coverage in an lcov file against a minimum percentage.
//
//   dart scripts/check_coverage.dart <lcov.info> [--min=100] [--name=rxget]
//
// Only files under `lib/` are counted. Prints every file below 100% with its
// uncovered line numbers, then exits with code 1 if the total is below --min.
// No dependencies, so it runs before `pub get`.
import 'dart:io';

void main(List<String> args) {
  final paths = args.where((a) => !a.startsWith('--')).toList();
  if (paths.length != 1) {
    stderr.writeln(
      'usage: dart scripts/check_coverage.dart <lcov.info> [--min=100] [--name=pkg]',
    );
    exit(64);
  }
  final min = double.parse(_option(args, 'min') ?? '100');
  final name = _option(args, 'name') ?? paths.single;

  final file = File(paths.single);
  if (!file.existsSync()) {
    stderr.writeln('$name: ${file.path} not found (did the tests run?)');
    exit(1);
  }

  // file -> line -> hit count (a line can appear more than once when
  // several test isolates report it; any hit counts).
  final lines = <String, Map<int, int>>{};
  String? current;
  for (final raw in file.readAsLinesSync()) {
    if (raw.startsWith('SF:')) {
      final source = raw.substring(3);
      current = _isLib(source) ? _relative(source) : null;
      if (current != null) {
        lines.putIfAbsent(current, () => <int, int>{});
      }
    } else if (raw.startsWith('DA:') && current != null) {
      final parts = raw.substring(3).split(',');
      final line = int.parse(parts[0]);
      final hits = int.parse(parts[1]);
      final byLine = lines[current]!;
      byLine[line] = (byLine[line] ?? 0) + hits;
    }
  }

  var total = 0;
  var hit = 0;
  final misses = <String, List<int>>{};
  for (final entry in lines.entries) {
    for (final l in entry.value.entries) {
      total++;
      if (l.value > 0) {
        hit++;
      } else {
        (misses[entry.key] ??= <int>[]).add(l.key);
      }
    }
  }

  final pct = total == 0 ? 100.0 : hit * 100 / total;
  final keys = misses.keys.toList()..sort();
  for (final key in keys) {
    final missed = misses[key]!..sort();
    stdout.writeln('  $key: ${missed.length} uncovered (${_ranges(missed)})');
  }
  final ok = pct + 1e-9 >= min;
  stdout.writeln(
    '${ok ? 'OK  ' : 'FAIL'} $name: ${pct.toStringAsFixed(2)}% '
    '($hit/$total lines, ${lines.length} files, minimum $min%)',
  );
  if (!ok) {
    exit(1);
  }
}

String? _option(List<String> args, String key) {
  for (final a in args) {
    if (a.startsWith('--$key=')) {
      return a.substring(key.length + 3);
    }
  }
  return null;
}

bool _isLib(String source) =>
    source.startsWith('lib/') || source.contains('/lib/');

String _relative(String source) {
  final i = source.lastIndexOf('/lib/');
  return i < 0 ? source : source.substring(i + 1);
}

/// `[1, 2, 3, 7, 9, 10]` -> `1-3, 7, 9-10`.
String _ranges(List<int> sorted) {
  final out = <String>[];
  var start = sorted.first;
  var prev = start;
  for (final n in sorted.skip(1)) {
    if (n == prev + 1) {
      prev = n;
      continue;
    }
    out.add(start == prev ? '$start' : '$start-$prev');
    start = prev = n;
  }
  out.add(start == prev ? '$start' : '$start-$prev');
  return out.join(', ');
}
