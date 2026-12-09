import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Workers — rxget",
  description:
    "ever, everAll and once: reacting to a reactive variable with logic instead of a rebuild. Delivery timing, disposal, and debounce/throttle recipes built on ever and a Timer.",
};

export default function WorkersPage() {
  return (
    <>
      <h1>Workers</h1>
      <p className="lead">
        A worker runs a callback when a reactive variable changes. Where{" "}
        <code>Obx</code> rebuilds a widget, a worker runs logic: a network
        call, a log line, a write to disk.
      </p>

      <h2>The three workers</h2>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Worker</th>
              <th className="py-2 pr-4 font-semibold">Fires</th>
              <th className="py-2 font-semibold">Typical use</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono text-xs text-foreground">ever</td>
              <td className="py-2 pr-4">Every change</td>
              <td className="py-2">Persist a setting, log a transition</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono text-xs text-foreground">everAll</td>
              <td className="py-2 pr-4">Any of several change</td>
              <td className="py-2">Revalidate a form</td>
            </tr>
            <tr>
              <td className="py-2 pr-4 font-mono text-xs text-foreground">once</td>
              <td className="py-2 pr-4">
                The first change (that passes <code>condition</code>) only
              </td>
              <td className="py-2">One-time setup after first load</td>
            </tr>
          </tbody>
        </table>
      </div>

      <Callout variant="note" title="debounce and interval were removed">
        <p>
          Time-based behaviour is built from <code>ever</code> and a{" "}
          <code>Timer</code> the controller owns. See{" "}
          <a href="#debounce">the recipes below</a>. They are a few lines, and
          the timer is cancelled in the same <code>onClose()</code> as the
          worker, so nothing can fire after the controller is gone.
        </p>
      </Callout>

      <h2>When a worker runs</h2>
      <p>
        A worker listens to the variable directly, without a stream. It
        captures each value at the write and delivers it in a microtask{" "}
        <em>after</em> the write, the same timing as rxget 1.0.0:
      </p>
      <CodeBlock>{`ever<int>(state._count, (c) => print('worker: $c'));

state._count.value = 1;
state._count.value = 2;
print('after writes');    // prints first
// then, in one microtask: "worker: 1", "worker: 2"`}</CodeBlock>
      <ul>
        <li>
          Every write is delivered, in order, with the value it wrote. Several
          writes in one turn share one microtask.
        </li>
        <li>
          The <code>condition</code> is checked at delivery. Values still
          queued when the worker is disposed are dropped.
        </li>
        <li>
          The callback runs in the zone the worker was created in. An error it
          throws goes to that zone and doesn&apos;t stop later deliveries.
        </li>
        <li>
          In tests, yield before asserting:{" "}
          <code>await Future&lt;void&gt;.delayed(Duration.zero)</code>, or{" "}
          <code>tester.pump()</code> / <code>async.elapse(…)</code>, both of
          which flush microtasks.
        </li>
        <li>
          Passing <code>onError</code> or <code>onDone</code> makes the worker
          subscribe to the variable&apos;s stream instead. Delivery is
          asynchronous either way.
        </li>
      </ul>

      <h2>ever</h2>
      <CodeBlock>{`@override
void onInit() {
  super.onInit();

  ever(state._isDarkMode, (bool value) {
    preferences.setBool('dark_mode', value);
  });
}`}</CodeBlock>

      <p>The callback can be skipped with a condition:</p>
      <CodeBlock>{`ever(
  state._count,
  (int v) => analytics.log('count_milestone', v),
  condition: () => state.count % 10 == 0,
);`}</CodeBlock>

      <h2>everAll</h2>
      <p>
        Watches a list of reactive variables and fires when any of them
        changes. The callback receives the value that changed.
      </p>
      <CodeBlock>{`everAll([state._email, state._password, state._name], (_) {
  state._isValid.value = _validateForm();
});`}</CodeBlock>

      <h2>once</h2>
      <CodeBlock>{`once(state._user, (User? u) {
  analytics.identify(u!.id);     // runs on the first change, never again
});`}</CodeBlock>

      <h2 id="debounce">Recipe: debounce</h2>
      <p>
        Run once, a fixed time after changes <em>stop</em>, with the last
        value. Search-as-you-type is the classic case.
      </p>
      <CodeBlock title="search_controller.dart">{`class SearchController extends GetxController<_SearchState> {
  @override
  final state = _SearchState();

  late final Worker _queryWorker;
  Timer? _debounce;

  @override
  void onInit() {
    super.onInit();
    _queryWorker = ever<String>(state._query, (q) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () => _search(q));
    });
  }

  @override
  void onClose() {
    _queryWorker.dispose();
    _debounce?.cancel();          // nothing fires after close
    super.onClose();
  }

  void setQuery(String q) => state._query.value = q;
  Future<void> _search(String q) async { /* … */ }
}`}</CodeBlock>
      <p>
        Typing <code>&quot;flutter&quot;</code> writes seven times. The search
        runs once, 300&nbsp;ms after the last keystroke.
      </p>

      <h2>Recipe: throttle</h2>
      <p>
        Run immediately, then ignore changes for a window. Useful for
        rate-limiting scroll or resize analytics.
      </p>
      <CodeBlock>{`late final Worker _scrollWorker;
Timer? _throttle;

@override
void onInit() {
  super.onInit();
  _scrollWorker = ever<double>(state._scrollOffset, (offset) {
    if (_throttle?.isActive ?? false) return;          // inside the window
    analytics.log('scroll', offset);
    _throttle = Timer(const Duration(seconds: 2), () {});
  });
}

@override
void onClose() {
  _scrollWorker.dispose();
  _throttle?.cancel();
  super.onClose();
}`}</CodeBlock>

      <Callout variant="warning" title="Cancel your timers in onClose()">
        <p>
          A <code>Timer</code> outlives the controller unless you cancel it.
          In a widget test, one still pending when the test body ends fails
          with &ldquo;A Timer is still pending&rdquo;, and{" "}
          <code>tearDown</code> runs too late to help. Delete the controller
          (or unmount its scope) inside the test, or pump past the delay. See{" "}
          <a href="/docs/testing">Testing</a>.
        </p>
      </Callout>

      <h2>Disposing workers</h2>
      <p>
        Every worker returns a <code>Worker</code> handle that holds a listener
        on the variable. Dispose it in <code>onClose()</code>.
      </p>
      <CodeBlock>{`late final Worker _themeWorker;

@override
void onInit() {
  super.onInit();
  _themeWorker = ever(state._isDarkMode, _persistTheme);
}

@override
void onClose() {
  _themeWorker.dispose();
  super.onClose();
}`}</CodeBlock>
      <p>
        <code>Worker</code> is also callable, so <code>_themeWorker()</code>{" "}
        is shorthand for <code>dispose()</code>.
      </p>

      <h3>Disposing several at once</h3>
      <CodeBlock>{`late final Workers _workers;

@override
void onInit() {
  super.onInit();
  _workers = Workers([
    ever(state._a, _onA),
    ever(state._b, _onB),
    once(state._c, _onC),
  ]);
}

@override
void onClose() {
  _workers.dispose();     // disposes all three
  super.onClose();
}`}</CodeBlock>

      <h2>Shared options</h2>
      <p>All three accept the same parameters:</p>
      <CodeBlock>{`ever(
  state._value,
  _onChange,
  condition: () => state.isEnabled,   // a bool or bool Function(); default true
  // Either of these makes the worker use the variable's stream:
  onError: (Object e) => log(e),
  onDone: () => log('stream closed'),
  cancelOnError: false,
);`}</CodeBlock>

      <h2>Workers and equal values</h2>
      <p>
        Writing a value equal to the current one does not notify, so no worker
        fires. Use <code>trigger(v)</code> to set and notify anyway, or{" "}
        <code>refresh()</code> to re-announce the current value, for example
        after mutating an object in place.
      </p>
      <CodeBlock>{`final _retry = 0.obs;
ever(_retry, (_) => _attemptConnection());

_retry.value = 0;    // nothing happens — same value
_retry.trigger(0);   // fires the worker
_retry.refresh();    // fires it again with the current value`}</CodeBlock>

      <h2>Worker or Obx?</h2>
      <CodeBlock>{`// Rebuild a widget → Obx
Obx(() => Text('\${controller.state.count}'))

// Run logic → worker
ever(state._count, (int c) => analytics.log('count', c));

// Both, on the same variable — this is fine`}</CodeBlock>

      <PageNav
        prev={{ title: "Dependency Injection", href: "/docs/dependency-injection" }}
        next={{ title: "The Four Widgets", href: "/docs/widgets" }}
      />
    </>
  );
}
