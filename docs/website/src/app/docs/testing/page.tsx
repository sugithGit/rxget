import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Testing — rxget",
  description:
    "How to test rxget code: controllers, state, reactive types, workers, dependency injection with fakes, Obx/Obl/GetBuilder/GetInWidget widget tests, lifecycle and disposal, and test isolation.",
};

function Row({ a, b, c }: { a: string; b: string; c: string }) {
  return (
    <tr className="border-b border-border/50 align-top">
      <td className="py-2 pr-4 font-mono text-xs text-foreground">{a}</td>
      <td className="py-2 pr-4">{b}</td>
      <td className="py-2">{c}</td>
    </tr>
  );
}

export default function TestingPage() {
  return (
    <>
      <h1>Testing</h1>
      <p className="lead">
        rxget&apos;s structure is what makes it easy to test: logic lives in a
        controller, state lives in a private class with plain getters, and
        dependencies come from a container you can fill with fakes. Most tests
        need no widget at all.
      </p>

      <h2>What to test where</h2>
      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Layer</th>
              <th className="py-2 pr-4 font-semibold">Test type</th>
              <th className="py-2 font-semibold">What you assert</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <Row
              a="GetxController"
              b="Unit — test()"
              c="Call a method, read controller.state.x. Lifecycle hooks, async loads, error paths."
            />
            <Row
              a="GetxState"
              b="Through the controller"
              c="Getters return the right values; onClose() closes every Rx."
            />
            <Row
              a="Workers (ever, once, everAll)"
              b="Unit — test(), fakeAsync for timers"
              c="Side effects fire on the right changes, and stop after dispose()."
            />
            <Row
              a="DI wiring"
              b="Unit — test()"
              c="Fakes are resolved; tags and permanence behave as expected."
            />
            <Row
              a="Views (Obx, GetBuilder, Obl)"
              b="Widget — testWidgets()"
              c="The right text appears, rebuilds happen after a change, effects run."
            />
            <Row
              a="Scopes (GetInWidget)"
              b="Widget — testWidgets()"
              c="The controller exists while mounted, and is deleted and closed after."
            />
          </tbody>
        </table>
      </div>

      <h2>Setup</h2>
      <CodeBlock language="yaml" title="pubspec.yaml">{`dev_dependencies:
  flutter_test:
    sdk: flutter
  # optional — controlling time for code that uses Timer
  fake_async: ^1.3.1`}</CodeBlock>

      <CodeBlock title="test/counter_controller_test.dart">{`import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

import 'package:my_app/counter/counter_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(Get.reset); // closes every controller, then empties the container

  // tests…
}`}</CodeBlock>

      <Callout variant="note" title="What Get.reset() does">
        <p>
          <code>Get.reset()</code> (an alias of{" "}
          <code>Get.resetInstance()</code>) calls <code>onClose()</code> on
          every controller that was created, permanent ones included, most
          recently registered first. Then it empties the registry. State,
          workers and streams are released between tests, not just forgotten.
        </p>
      </Callout>

      <p>
        <code>TestWidgetsFlutterBinding.ensureInitialized()</code> is not
        strictly required — rxget initialises a binding on first use — but
        calling it up front keeps plain <code>test()</code>s and{" "}
        <code>testWidgets()</code>s in the same file on the same binding.
      </p>

      <h2>The controller under test</h2>
      <p>The examples on this page all use this controller:</p>
      <CodeBlock title="lib/counter/counter_controller.dart">{`import 'dart:async';

import 'package:rxget/rxget.dart';

abstract interface class CounterRepository {
  Future<int> load();
  Future<void> save(int value);
}

class _CounterState extends GetxState {
  final _count = 0.obs;
  final _loading = false.obs;
  final _error = Rxn<String>();
  bool editing = false;            // plain field, driven by update()

  int get count => _count.value;
  bool get loading => _loading.value;
  String? get error => _error.value;

  @override
  void onClose() {
    _count.close();
    _loading.close();
    _error.close();
  }
}

class CounterController extends GetxController<_CounterState> {
  CounterController(this._repo);

  final CounterRepository _repo;
  late final Worker _autosave;
  Timer? _saveTimer;

  @override
  final state = _CounterState();

  @override
  void onInit() {
    super.onInit();
    // Debounced autosave: ever + a Timer the controller owns
    _autosave = ever<int>(state._count, (count) {
      _saveTimer?.cancel();
      _saveTimer = Timer(
        const Duration(milliseconds: 500),
        () => _repo.save(count),
      );
    });
  }

  @override
  void onClose() {
    _autosave.dispose();
    _saveTimer?.cancel();          // nothing fires after close
    super.onClose();               // closes the state
  }

  void increment() => state._count.value++;

  Future<void> load() async {
    state._loading.value = true;
    state._error.value = null;
    try {
      state._count.value = await _repo.load();
    } catch (e) {
      state._error.value = '$e';
    } finally {
      state._loading.value = false;
    }
  }

  void toggleEditing() {
    state.editing = !state.editing;
    update();
  }
}`}</CodeBlock>

      <Callout variant="note" title="Tests read state, they never write it">
        <p>
          <code>_CounterState</code> is private to the controller&apos;s
          library, so a test can read <code>controller.state.count</code> (a
          public getter) but cannot touch <code>state._count</code>. That is the
          point: a test drives state the same way the UI does — through
          controller methods — and so it tests the real write path.
        </p>
      </Callout>

      <h2>Fakes</h2>
      <p>
        Pass dependencies through the constructor where you can; resolve them
        from the container only at the edge. Then a fake is just a class:
      </p>
      <CodeBlock title="test/fakes.dart">{`class FakeCounterRepository implements CounterRepository {
  FakeCounterRepository({this.initial = 0, this.fail = false});

  final int initial;
  final bool fail;
  final saved = <int>[];

  @override
  Future<int> load() async {
    if (fail) throw StateError('offline');
    return initial;
  }

  @override
  Future<void> save(int value) async => saved.add(value);
}`}</CodeBlock>
      <p>
        If production code resolves the dependency with{" "}
        <code>Get.find&lt;CounterRepository&gt;()</code>, register the fake
        under the <em>abstract</em> type before anything asks for it:
      </p>
      <CodeBlock>{`setUp(() {
  Get.put<CounterRepository>(FakeCounterRepository(initial: 7));
});`}</CodeBlock>
      <p>
        To swap an implementation that is already registered, use{" "}
        <code>Get.replace&lt;CounterRepository&gt;(fake)</code>. It keeps the
        original&apos;s <code>permanent</code> flag.
      </p>

      <h2>Unit-testing a controller</h2>
      <CodeBlock>{`test('increment updates the count', () {
  final c = Get.put(CounterController(FakeCounterRepository()));

  c.increment();
  c.increment();

  expect(c.state.count, 2);
});

test('load: success', () async {
  final c = Get.put(CounterController(FakeCounterRepository(initial: 42)));

  final pending = c.load();
  expect(c.state.loading, isTrue);   // set synchronously

  await pending;
  expect(c.state.loading, isFalse);
  expect(c.state.count, 42);
  expect(c.state.error, isNull);
});

test('load: failure surfaces as state', () async {
  final c = Get.put(CounterController(FakeCounterRepository(fail: true)));

  await c.load();

  expect(c.state.error, contains('offline'));
  expect(c.state.loading, isFalse);
});`}</CodeBlock>

      <h3>Without the container</h3>
      <p>
        You do not need <code>Get.put</code> to test a controller. Drive the
        lifecycle by hand:
      </p>
      <CodeBlock>{`test('standalone', () {
  final c = CounterController(FakeCounterRepository())..onStart(); // runs onInit
  c.increment();
  expect(c.state.count, 1);
  c.onDelete();                                                    // runs onClose
  expect(c.isClosed, isTrue);
});`}</CodeBlock>

      <h2>Lifecycle</h2>
      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Hook</th>
              <th className="py-2 pr-4 font-semibold">Runs when</th>
              <th className="py-2 font-semibold">In a test</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <Row
              a="onInit()"
              b="First Get.find (Get.put finds immediately), or onStart()"
              c="Synchronously — assert right after Get.put."
            />
            <Row
              a="onReady()"
              b="After the next frame (post-frame callback)"
              c="Never in a plain test(). In testWidgets, after pumpWidget/pump."
            />
            <Row
              a="onClose()"
              b="Get.delete, deleteAll, GetInWidget unmount, onDelete()"
              c="Synchronously, including on Get.reset()."
            />
          </tbody>
        </table>
      </div>

      <CodeBlock>{`test('onClose closes the state', () {
  final c = Get.put(CounterController(FakeCounterRepository()));
  expect(c.initialized, isTrue);

  Get.delete<CounterController>();

  expect(c.isClosed, isTrue);
  expect(Get.isRegistered<CounterController>(), isFalse);
});`}</CodeBlock>

      <Callout variant="tip" title="Put onReady work behind a method">
        <p>
          If <code>onReady()</code> does real work (a first fetch, say), have it
          call a public method like <code>load()</code>. Unit tests call{" "}
          <code>load()</code> directly; one widget test proves{" "}
          <code>onReady</code> wires it up.
        </p>
      </Callout>

      <h2>Reactive types</h2>
      <p>
        An <code>Rx</code> is an ordinary object outside a widget — read and
        write <code>.value</code> directly.
      </p>
      <CodeBlock>{`test('RxList notifies on every mutation', () async {
  final items = <String>[].obs;
  var notifications = 0;
  final sub = items.listen((_) => notifications++);

  items.add('a');
  items.addAll(['b', 'c']);
  await Future<void>.delayed(Duration.zero);   // stream delivery is async

  expect(notifications, 2);
  expect(items, ['a', 'b', 'c']);
  await sub.cancel();
  items.close();
});

test('setting the same value does not notify', () async {
  final n = 1.obs;
  var calls = 0;
  n.listen((_) => calls++);

  n.value = 1;          // same value — skipped
  n.value = 2;
  await Future<void>.delayed(Duration.zero);

  expect(calls, 1);
  n.close();
});`}</CodeBlock>

      <Callout variant="warning" title="RxList, RxMap and RxSet emit the same instance">
        <p>
          A collection&apos;s stream event is the live collection, not a
          snapshot. By the time a listener runs, it sees every mutation made so
          far — two quick <code>add</code>s deliver the same list twice, both
          already holding both items. Count notifications, or copy the
          collection inside the listener if you need history.
        </p>
      </Callout>

      <Callout variant="note" title="A closed Rx is inert, not loud">
        <p>
          Writing to a closed <code>Rx</code> is silently ignored, and reading
          it outside a reactive widget returns the last value. Assert on{" "}
          <code>controller.isClosed</code> rather than expecting an exception.
          Observing a closed variable from an <code>Obx</code> does throw — with
          the line it was declared on and the line that closed it.
        </p>
      </Callout>

      <h2>Workers</h2>
      <p>
        <code>ever</code>, <code>everAll</code> and <code>once</code> deliver
        in a microtask after the write, so yield once before asserting. Every
        write is delivered, in order.
      </p>
      <CodeBlock>{`test('ever fires on each change', () async {
  final count = 0.obs;
  final seen = <int>[];
  final w = ever<int>(count, seen.add);

  count.value = 1;
  expect(seen, isEmpty);                       // not yet: delivered in a microtask
  await Future<void>.delayed(Duration.zero);
  expect(seen, [1]);

  w.dispose();
  count.value = 2;
  await Future<void>.delayed(Duration.zero);
  expect(seen, [1]);                           // disposed — no more calls
  count.close();
});`}</CodeBlock>

      <h3>Timers — control time</h3>
      <p>
        Debounced or throttled logic is built on <code>ever</code> and a{" "}
        <code>Timer</code> (see <a href="/docs/workers">Workers</a>). Waiting
        on a real clock makes tests slow and flaky. Use{" "}
        <code>fakeAsync</code> and step time forward:
      </p>
      <CodeBlock>{`import 'package:fake_async/fake_async.dart';

test('autosave is debounced', () {
  fakeAsync((async) {
    final repo = FakeCounterRepository();
    final c = Get.put(CounterController(repo));

    c.increment();
    c.increment();
    c.increment();
    async.elapse(const Duration(milliseconds: 499));
    expect(repo.saved, isEmpty);

    async.elapse(const Duration(milliseconds: 1));
    expect(repo.saved, [3]);                   // only the last value

    c.increment();
    Get.delete<CounterController>();           // onClose cancels the pending timer
    async.elapse(const Duration(seconds: 1));
    expect(repo.saved, [3]);                   // nothing fired after close
  });
});`}</CodeBlock>
      <p>
        Inside <code>testWidgets</code> the clock is already fake: use{" "}
        <code>await tester.pump(const Duration(milliseconds: 500))</code>.
      </p>

      <h2>Widget tests</h2>

      <h3>Obx</h3>
      <CodeBlock>{`testWidgets('Obx rebuilds when the count changes', (tester) async {
  final c = Get.put(CounterController(FakeCounterRepository()));

  await tester.pumpWidget(MaterialApp(
    home: Obx(() => Text('count: \${c.state.count}')),
  ));
  expect(find.text('count: 0'), findsOneWidget);

  c.increment();
  await tester.pump();                         // the rebuild is scheduled, then pumped

  expect(find.text('count: 1'), findsOneWidget);

  Get.delete<CounterController>();             // cancels the autosave timer — see below
});`}</CodeBlock>

      <Callout variant="danger" title="Pending timers fail widget tests — tearDown is too late">
        <p>
          <code>increment()</code> starts the 500&nbsp;ms autosave timer.{" "}
          <code>testWidgets</code> checks for pending timers when the test body
          returns, <em>before</em> <code>tearDown</code> runs, so a timer that
          teardown would cancel still fails the test with &ldquo;A Timer is
          still pending&rdquo;. Delete the controller (its{" "}
          <code>onClose()</code> cancels the timer) or unmount its scope inside
          the test, or pump past the delay.
        </p>
      </Callout>

      <Callout variant="warning" title="Always pump after a change">
        <p>
          A write marks <code>Obx</code> and <code>GetBuilder</code> dirty
          immediately, like <code>setState</code>. The new frame is only built
          when the test pumps, so asserting straight after a write sees the old
          one. One <code>await tester.pump()</code> is enough, including when
          the rebuild removes a subtree such as a <code>GetInWidget</code>.
        </p>
      </Callout>

      <h3>GetBuilder and update()</h3>
      <CodeBlock>{`testWidgets('GetBuilder rebuilds on update()', (tester) async {
  Get.put(CounterController(FakeCounterRepository()));

  await tester.pumpWidget(MaterialApp(
    home: GetBuilder<CounterController>(
      builder: (c) => Text(c.state.editing ? 'editing' : 'viewing'),
    ),
  ));
  expect(find.text('viewing'), findsOneWidget);

  Get.find<CounterController>().toggleEditing();
  await tester.pump();

  expect(find.text('editing'), findsOneWidget);
});`}</CodeBlock>

      <h3>GetInWidget scope and disposal</h3>
      <p>
        The scope test is the one that catches leaks: mount, use, unmount,
        and check that the controller was both removed and closed.
      </p>
      <CodeBlock>{`testWidgets('GetInWidget owns the controller lifetime', (tester) async {
  Get.put<CounterRepository>(FakeCounterRepository(initial: 5));
  late CounterController c;

  await tester.pumpWidget(MaterialApp(
    home: GetInWidget(
      dependencies: [
        GetIn<CounterController>(
          () => CounterController(Get.find<CounterRepository>()),
        ),
      ],
      child: Builder(builder: (_) {
        c = Get.find<CounterController>();
        return Obx(() => Text('\${c.state.count}'));
      }),
    ),
  ));

  expect(Get.isRegistered<CounterController>(), isTrue);

  await tester.pumpWidget(const SizedBox());   // unmount the scope

  expect(Get.isRegistered<CounterController>(), isFalse);
  expect(c.isClosed, isTrue);
});`}</CodeBlock>

      <Callout variant="note" title="Scopes share, and never delete a Get.put">
        <p>
          If a test pre-registers <code>CounterController</code> with{" "}
          <code>Get.put</code>, the scope uses that instance and leaves it
          registered on unmount, by design. Two scopes for the same type share
          one instance, so a widget test that mounts both must unmount both
          before asserting the controller is gone.
        </p>
      </Callout>

      <h3>onReady in a widget test</h3>
      <CodeBlock>{`testWidgets('onReady loads after the first frame', (tester) async {
  // …a controller whose onReady() calls load()
  await tester.pumpWidget(app);   // first frame -> onReady -> load()
  await tester.pump();            // let the async load complete and rebuild
  expect(find.text('42'), findsOneWidget);
});`}</CodeBlock>

      <h3>Obl effects</h3>
      <CodeBlock>{`testWidgets('Obl shows a snackbar when an error appears', (tester) async {
  final c = Get.put(CounterController(FakeCounterRepository(fail: true)));

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(builder: (context) => Obl(
        () {
          final error = c.state.error;
          if (error != null) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(error)));
          }
        },
        child: const SizedBox(),
      )),
    ),
  ));

  await c.load();
  await tester.pump();                          // the effect runs on the next pump
  await tester.pump(const Duration(milliseconds: 750)); // snackbar animation

  expect(find.textContaining('offline'), findsOneWidget);
});`}</CodeBlock>

      <h3>Hooks</h3>
      <CodeBlock>{`testWidgets('useGetIn registers and disposes', (tester) async {
  await tester.pumpWidget(HookBuilder(builder: (context) {
    useGetIn(GetIn<CounterController>(
      () => CounterController(FakeCounterRepository()),
      lazy: false,
    ));
    return const SizedBox();
  }));
  expect(Get.isRegistered<CounterController>(), isTrue);

  await tester.pumpWidget(const SizedBox());
  expect(Get.isRegistered<CounterController>(), isFalse);
});`}</CodeBlock>

      <h2>Generated state</h2>
      <p>
        A state produced by <code>rxget_generator</code> is tested exactly like
        a hand-written one — through the controller. Run{" "}
        <code>dart run build_runner build -d</code> before{" "}
        <code>flutter test</code> (or commit the <code>.g.dart</code> files) so
        CI compiles. To check that <code>onClose</code> closes everything, delete
        the controller and assert <code>isClosed</code>.
      </p>

      <h2>Test isolation</h2>
      <p>
        The container is global. Anything registered in one test is visible in
        the next unless you clear it.
      </p>
      <ul>
        <li>
          Clear in <code>tearDown</code>, not <code>setUp</code> — a failing
          test should not leak into the next one&apos;s assertions.
        </li>
        <li>
          Register fakes in <code>setUp</code>, before any code calls{" "}
          <code>Get.find</code>.
        </li>
        <li>
          <code>Get.put</code> does not overwrite an existing registration of
          the same type and tag — the old instance wins. Clear first, or use{" "}
          <code>Get.replace</code>.
        </li>
        <li>
          Tests in one file share the container, so run them sequentially (the
          default). Separate files run in separate isolates and do not share
          it.
        </li>
        <li>
          Reset static flags such as <code>Get.smartManagement</code> if a test
          changes them.
        </li>
      </ul>

      <h2>Common failures</h2>
      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Symptom</th>
              <th className="py-2 pr-4 font-semibold">Cause</th>
              <th className="py-2 font-semibold">Fix</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <Row
              a={'"X" not found. Register it first with "Get.put<X>(...)", …'}
              b="The fake or controller was never registered, or was registered under a concrete type."
              c="Get.put<AbstractType>(Fake()) in setUp."
            />
            <Row
              a="Old text still on screen"
              b="Asserted before the scheduled rebuild."
              c="await tester.pump()."
            />
            <Row
              a="Worker callback never ran"
              b="Asserted before delivery (workers run in a microtask after the write), or the worker was disposed, its condition was false, or the value was equal."
              c="await Future<void>.delayed(Duration.zero) first; check the condition; use trigger() for equal values."
            />
            <Row
              a="onReady never called"
              b="No frame in a plain test()."
              c="Call the method onReady delegates to, or use testWidgets."
            />
            <Row
              a="State from a previous test"
              b="Global container not cleared, or put() kept the old instance."
              c="tearDown(Get.reset), and Get.replace to swap a registered fake."
            />
            <Row
              a="ObxError"
              b="An Obx whose builder read no reactive value."
              c="Read a state getter inside the builder, not outside it."
            />
            <Row
              a="Assertion: state class must be private"
              b="The test file declared a public GetxState."
              c="Name test state classes with a leading underscore."
            />
            <Row
              a="A pending timer was still active"
              b="A Timer your code started (e.g. a debounce) was still running. tearDown runs after this check."
              c="Get.delete the controller (onClose cancels it) inside the test, or pump past the delay."
            />
          </tbody>
        </table>
      </div>

      <h2>Checklist</h2>
      <ul>
        <li>Every public controller method has a unit test.</li>
        <li>Async methods have a success and a failure test, including the loading flag.</li>
        <li>Every worker has a test that it fires, and that it stops after dispose.</li>
        <li>
          Each screen has one widget test that mounts its{" "}
          <code>GetInWidget</code>, interacts, unmounts, and asserts{" "}
          <code>isClosed</code>.
        </li>
        <li>Fakes are registered by abstract type; nothing hits the network.</li>
        <li>
          <code>tearDown(Get.reset)</code> is in every test file that touches
          the container.
        </li>
        <li>
          Controllers cancel their own timers in <code>onClose()</code>, and
          widget tests delete or unmount them before the test body ends.
        </li>
      </ul>

      <PageNav
        prev={{ title: "Hooks", href: "/docs/hooks" }}
        next={{ title: "The Reactivity Engine", href: "/docs/internals/reactivity" }}
      />
    </>
  );
}
