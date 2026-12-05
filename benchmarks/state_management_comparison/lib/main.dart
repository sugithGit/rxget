// Release-mode comparison of rxget, GetX, Bloc, Riverpod and MobX.
//
//   flutter build macos --release
//   build/macos/Build/Products/Release/state_management_comparison.app/Contents/MacOS/state_management_comparison
//
// Prints one `BENCH {...}` JSON line and exits. See README.md.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:vm_service/vm_service_io.dart';

import 'harness.dart';
import 'libs/bloc_bench.dart';
import 'libs/getx_bench.dart';
import 'libs/mobx_bench.dart';
import 'libs/riverpod_bench.dart';
import 'libs/rxget_bench.dart';

const rounds = 7;
const notifyWrites = 1000000;
const createCount = 100000;
const diLookups = 1000000;
const widgetCount = 1000;
const widgetUpdates = 60;
const dynamicSources = 100;

/// `--dart-define=MODE=memory` (profile build) measures heap per state
/// object instead of running the timing suite.
const mode = String.fromEnvironment('MODE');

final libs = <LibBench>[
  RxgetBench(),
  GetxBench(),
  BlocBench(),
  RiverpodBench(),
  MobxBench(),
];

final frameTimings = <FrameTiming>[];

double median(List<num> xs) {
  final s = [...xs]..sort();
  final m = s.length ~/ 2;
  return s.length.isOdd ? s[m].toDouble() : (s[m - 1] + s[m]) / 2;
}

double percentile(List<num> xs, double p) {
  final s = [...xs]..sort();
  return s[((s.length - 1) * p).round()].toDouble();
}

/// Each round visits the libraries in a rotated order, so none of them always
/// runs first (cold) or last.
Future<Map<String, List<double>>> roundsOf(
  Future<double?> Function(LibBench lib) body,
) async {
  final out = <String, List<double>>{};
  for (var r = 0; r < rounds; r++) {
    for (var k = 0; k < libs.length; k++) {
      final lib = libs[(k + r) % libs.length];
      final v = await body(lib);
      if (v != null) {
        (out[lib.name] ??= []).add(v);
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
  return out;
}

/// Frames that never arrived (the window was hidden, so macOS stopped vsync).
/// Any non-zero count makes that run's widget numbers invalid.
int frameTimeouts = 0;

Future<void> nextFrame() async {
  await Future<void>.delayed(Duration.zero);
  SchedulerBinding.instance.scheduleFrame();
  try {
    await SchedulerBinding.instance.endOfFrame.timeout(
      const Duration(seconds: 2),
    );
  } on TimeoutException {
    frameTimeouts++;
  }
}

Future<Map<String, Object>> runWidgets(WidgetScenario s) async {
  runApp(s.build());
  for (var i = 0; i < 5; i++) {
    await nextFrame();
  }
  for (var i = 0; i < 10; i++) {
    s.update(i);
    await nextFrame();
  }
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  frameTimings.clear();
  leafBuilds = 0;
  for (var i = 10; i < 10 + widgetUpdates; i++) {
    s.update(i);
    await nextFrame();
  }
  await Future<void>.delayed(const Duration(milliseconds: 1500));
  final builds = [
    for (final t in frameTimings) t.buildDuration.inMicroseconds / 1000,
  ];
  final rebuiltPerUpdate = leafBuilds / widgetUpdates;
  runApp(const SizedBox());
  await nextFrame();
  await s.dispose();
  return {
    'buildMsMedian': median(builds),
    'buildMsP90': percentile(builds, 0.9),
    'frames': builds.length,
    'widgetsRebuiltPerUpdate': rebuiltPerUpdate,
  };
}

Future<Map<String, Object>> runDynamic(DynamicScenario s) async {
  runApp(s.build());
  await nextFrame();
  for (var k = 0; k < dynamicSources; k++) {
    s.select(k);
    await nextFrame();
  }
  final current = dynamicSources - 1;
  leafBuilds = 0;
  for (var j = 0; j < dynamicSources; j++) {
    if (j == current) {
      continue;
    }
    s.poke(j);
    await nextFrame();
  }
  final stale = leafBuilds;
  leafBuilds = 0;
  s.poke(current);
  await nextFrame();
  final live = leafBuilds;
  runApp(const SizedBox());
  await nextFrame();
  await s.dispose();
  return {
    'rebuildsFromUnreadSources': stale,
    'unreadSourcesWritten': dynamicSources - 1,
    'rebuildsFromCurrentSource': live,
  };
}

/// Heap bytes per state object (with one listener), measured after a forced
/// GC through the VM service. Needs a profile build.
Future<void> runMemory() async {
  final info = await developer.Service.getInfo();
  final uri = info.serverWebSocketUri;
  if (uri == null) {
    throw StateError('VM service unavailable: run a profile build');
  }
  final service = await vmServiceConnectUri(uri.toString());
  final isolateId = developer.Service.getIsolateId(Isolate.current)!;
  Future<int> heap() async {
    final p = await service.getAllocationProfile(isolateId, gc: true);
    return p.memoryUsage!.heapUsage!;
  }

  final out = <String, List<double>>{};
  for (var r = 0; r < 5; r++) {
    for (var k = 0; k < libs.length; k++) {
      final lib = libs[(k + r) % libs.length];
      final before = await heap();
      final handles = await lib.createAll(createCount);
      final after = await heap();
      (out[lib.name] ??= []).add((after - before) / createCount);
      await lib.disposeAll(handles);
    }
  }
  // ignore: avoid_print
  print('BENCH ${jsonEncode({
    'heapBytesPerState': {for (final e in out.entries) e.key: median(e.value)},
  })}');
  await service.dispose();
  exit(0);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    // ignore: avoid_print
    print('BENCH_ERROR ${details.exceptionAsString()}\n${details.stack}');
    exit(1);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    // ignore: avoid_print
    print('BENCH_ERROR $e\n$st');
    exit(1);
  };
  if (mode == 'memory') {
    try {
      await runMemory().timeout(const Duration(minutes: 5));
    } catch (e, st) {
      // ignore: avoid_print
      print('BENCH_ERROR $e\n$st');
      exit(1);
    }
    return;
  }
  SchedulerBinding.instance.addTimingsCallback(frameTimings.addAll);
  runApp(const SizedBox());
  await nextFrame();

  final results = <String, Object>{
    'config': {
      'rounds': rounds,
      'notifyWrites': notifyWrites,
      'createCount': createCount,
      'diLookups': diLookups,
      'widgetCount': widgetCount,
      'widgetUpdates': widgetUpdates,
      'os': Platform.operatingSystemVersion,
      'cpus': Platform.numberOfProcessors,
      'dart': Platform.version,
    },
  };

  // 1. Notification throughput: 1M writes, one listener.
  final notify = await roundsOf((lib) async {
    final sw = Stopwatch()..start();
    await lib.notify(notifyWrites);
    return sw.elapsedMicroseconds / 1000;
  });
  results['notifyMs'] = {
    for (final e in notify.entries) e.key: median(e.value),
  };

  // 2. Create 100k states with a listener each, then dispose.
  final create = <String, List<double>>{};
  final dispose = <String, List<double>>{};
  await roundsOf((lib) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final sw = Stopwatch()..start();
    final handles = await lib.createAll(createCount);
    (create[lib.name] ??= []).add(sw.elapsedMicroseconds / 1000);
    sw
      ..reset()
      ..start();
    await lib.disposeAll(handles);
    (dispose[lib.name] ??= []).add(sw.elapsedMicroseconds / 1000);
    return null;
  });
  results['createMs'] = {
    for (final e in create.entries) e.key: median(e.value),
  };
  results['disposeMs'] = {
    for (final e in dispose.entries) e.key: median(e.value),
  };

  // 3. Dependency lookup: 1M resolutions of a registered singleton.
  final di = await roundsOf((lib) async {
    final lookup = lib.diLookup;
    if (lookup == null) {
      return null;
    }
    final sw = Stopwatch()..start();
    lookup(diLookups);
    return sw.elapsedMicroseconds / 1000;
  });
  results['diLookupMs'] = {for (final e in di.entries) e.key: median(e.value)};

  // 4. Widget rebuilds, measured as real frame build time.
  final sharedRes = <String, Object>{};
  final manyRes = <String, Object>{};
  for (final lib in libs) {
    sharedRes[lib.name] = await runWidgets(lib.shared(widgetCount));
    manyRes[lib.name] = await runWidgets(lib.many(widgetCount));
  }
  results['widgetsShared'] = sharedRes;
  results['widgetsOneOfMany'] = manyRes;

  // 5. Stale subscriptions: one widget reads sources[selector]. Point it at
  // every source in turn, then write once to every source it no longer reads.
  // A widget that dropped its old subscriptions rebuilds 0 times.
  final staleRes = <String, Object>{};
  for (final lib in libs) {
    // ignore: avoid_print
    print('progress: stale ${lib.name}');
    staleRes[lib.name] = await runDynamic(lib.dynamicDeps(dynamicSources));
  }
  results['staleRebuilds'] = staleRes;
  results['frameTimeouts'] = frameTimeouts;

  // ignore: avoid_print
  print('BENCH ${jsonEncode(results)}');
  exit(0);
}
