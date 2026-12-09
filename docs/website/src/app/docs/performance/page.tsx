import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Performance Metrics — rxget",
  description:
    "Measured benchmarks for rxget's reactive paths, an honest account of what the recent optimisations did and did not change, and the levers that actually matter in an app.",
};

function Bench({
  label,
  old: oldV,
  now,
  unit = "ms",
  verdict,
}: {
  label: string;
  old: string;
  now: string;
  unit?: string;
  verdict: string;
}) {
  return (
    <tr className="border-b border-border/50">
      <td className="py-2 pr-4 text-xs text-foreground">{label}</td>
      <td className="py-2 pr-4 font-mono text-xs">
        {oldV} {unit}
      </td>
      <td className="py-2 pr-4 font-mono text-xs">
        {now} {unit}
      </td>
      <td className="py-2 text-xs text-muted-foreground">{verdict}</td>
    </tr>
  );
}

export default function PerformancePage() {
  return (
    <>
      <h1>Performance Metrics</h1>
      <p className="lead">
        What the 2.0.0 work changed in rxget&apos;s own hot paths — writes,
        state creation and disposal, memory per object — measured before and
        after, plus the levers that actually matter in an app.
      </p>

      <Callout variant="warning" title="How to read benchmarks, including these">
        <p>
          These are microbenchmarks on one machine. A notify loop is not a
          frame budget. Use them to understand relative costs, not to predict
          your app.
        </p>
      </Callout>

      <Callout variant="tip" title="Looking for rxget vs GetX, Bloc, Riverpod and MobX?">
        <p>
          This page is about rxget&apos;s own internals. The
          library-against-library numbers are on{" "}
          <a href="/docs/benchmarks">Benchmarks</a>.
        </p>
      </Callout>

      <h2>Methodology</h2>
      <ul>
        <li>
          <code>benchmarks/state_management_comparison</code>: Apple M4,
          release mode for timings, profile mode with a forced GC for heap.
        </li>
        <li>
          Each value is the median of 3 process runs; each run reports the
          median of 7 interleaved rounds.
        </li>
        <li>
          &ldquo;Before&rdquo; is rxget 1.0.0 (
          <code>results/2026-12-05-macos-m4.json</code>), &ldquo;after&rdquo;
          is the 2.0.0 code (<code>results/2026-12-06-macos-m4.json</code>).
        </li>
      </ul>

      <h2>Writes, creation, disposal and memory</h2>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Benchmark (median)</th>
              <th className="py-2 pr-4 font-semibold">1.0.0</th>
              <th className="py-2 pr-4 font-semibold">2.0.0</th>
              <th className="py-2 font-semibold">Change</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <Bench label="1M writes, one ever listener" old="18.34" now="11.66" verdict="1.6× faster" />
            <Bench label="Create 100k states + listeners" old="37.76" now="16.03" verdict="2.4× faster" />
            <Bench label="Dispose 100k states" old="15.24" now="11.00" verdict="1.4× faster" />
            <Bench label="Heap per state with a listener" old="818" now="258" unit="B" verdict="3.2× smaller" />
            <Bench label="1M Get.find lookups" old="20.15" now="20.36" verdict="within noise" />
          </tbody>
        </table>
      </div>

      <p>Where the gains come from:</p>
      <ul>
        <li>
          The first listener is stored inline; a list exists only once there
          are two. A write with zero or one listener is one disposal check,
          one comparison and one direct call — no copy, no list.
        </li>
        <li>
          Debug-only and stream-only fields moved into objects allocated on
          first use, so a plain <code>Rx</code> carries neither.
        </li>
        <li>
          An <code>ever</code> worker is a single object that listens to the
          variable directly, instead of a chain of closures over a stream.
        </li>
        <li>
          Reactive variables no longer carry the grouped-listener fields that
          only <code>GetxController.update([ids])</code> uses.
        </li>
      </ul>

      <p>
        The remaining gap to GetX on raw writes (11.7 vs 10.4&nbsp;ms per
        million) is the microtask delivery that workers keep for 1.0.0
        compatibility. See <a href="/docs/benchmarks">Benchmarks</a>.
      </p>

      <h2>Reactive value vs ValueNotifier</h2>
      <p>
        From <code>test/benchmarks/benckmark_test.dart</code>: 30,000 writes to
        one value with one listener, in a debug-mode <code>flutter test</code>{" "}
        (three runs on an Apple M4):
      </p>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Implementation</th>
              <th className="py-2 font-semibold">Time</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground font-mono text-xs">
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 text-foreground">rxget Rx&lt;int&gt;</td>
              <td className="py-2">~2.0 ms</td>
            </tr>
            <tr>
              <td className="py-2 pr-4 text-foreground">
                Flutter ValueNotifier
              </td>
              <td className="py-2">~2.3–2.7 ms</td>
            </tr>
          </tbody>
        </table>
      </div>

      <p>
        Close enough that it should not drive a decision. (The test prints
        microseconds with an &ldquo;ms&rdquo; label.)
      </p>

      <h2>Reactive values vs Streams</h2>
      <p>
        The library used to ship <code>MiniStream</code>, a hand-rolled
        synchronous stream, and benchmarked it against{" "}
        <code>dart:async</code>. It was removed along with the other unused
        GetX carry-overs, so that comparison is gone — but the reason it was
        lopsided still matters.
      </p>
      <p>
        A <code>Stream</code> delivers asynchronously: every event is a
        microtask, with the zone machinery that implies. A reactive
        notification is a direct synchronous call through a listener list. That
        is why <code>Obx</code> beats <code>StreamBuilder</code> for UI state,
        and it is why an <code>Rx</code> only allocates a{" "}
        <code>StreamController</code> if something actually asks for{" "}
        <code>.stream</code> or <code>listen</code>. Workers (
        <code>ever</code>, <code>everAll</code>, <code>once</code>) attach a
        plain listener too, unless given <code>onError</code>/
        <code>onDone</code>. Observed only by <code>Obx</code> and workers, no
        stream exists at all.
      </p>

      <h2>What actually costs you frames</h2>
      <p>
        In a real app, none of the above is the bottleneck. These are, in
        rough order of impact:
      </p>

      <h3>1. Rebuild scope</h3>

      <CodeBlock>{`// BAD — one counter tick rebuilds the entire screen
Obx(() => Scaffold(
  appBar: AppBar(title: Text(c.state.title)),
  body: ExpensiveList(items: c.state.items),
))

// GOOD — the tick rebuilds a Text
Scaffold(
  appBar: AppBar(title: Obx(() => Text(c.state.title))),
  body: Obx(() => ExpensiveList(items: c.state.items)),
)`}</CodeBlock>

      <p>
        This is worth more than every micro-optimisation on this page combined.
      </p>

      <h3>2. const subtrees</h3>

      <CodeBlock>{`Obx(() => Column(children: [
  Text('\${c.state.count}'),
  const ExpensiveStaticFooter(),   // const → not rebuilt
]))`}</CodeBlock>

      <h3>3. Batch writes</h3>

      <CodeBlock>{`// Three writes, one rebuild — the Obx is marked dirty once, built once next frame
c.state.._a.value = 1
       .._b.value = 2
       .._c.value = 3;`}</CodeBlock>

      <h3>4. GetBuilder for grouped changes</h3>
      <p>
        When ten fields change together, one <code>update()</code> and one{" "}
        <code>GetBuilder</code> costs less than ten tracked variables and ten
        subscriptions.
      </p>

      <h3>5. Derive in the state, not the builder</h3>

      <CodeBlock>{`// BAD — the fold runs on every rebuild of this Obx
Obx(() => Text('\${c.state.items.fold(0, (s, i) => s + i.price)}'))

// GOOD — a getter on the state (an extension on a generated state), reused and testable
extension CartDerived on _CartState {
  double get total => items.fold(0, (s, i) => s + i.price);
}
Obx(() => Text('\${c.state.total}'))`}</CodeBlock>

      <h2>Debug-mode overhead</h2>
      <p>
        Every reactive object captures a creation stack trace in debug builds,
        so its &ldquo;used after close&rdquo; error can name where it was
        declared. That costs time and memory, and it is why you should never
        benchmark rxget in debug mode without turning it off:
      </p>

      <CodeBlock>{`void main() {
  RxLifecycleDebug.captureStackTraces = false;
  runApp(const MyApp());
}`}</CodeBlock>

      <p>
        Profile and release builds never capture these traces — the whole
        mechanism is behind an <code>assert</code>.
      </p>

      <h2>Running the benchmarks yourself</h2>

      <CodeBlock language="bash">{`cd packages/rxget
flutter test test/benchmarks/benckmark_test.dart`}</CodeBlock>

      <p>
        For anything you intend to act on, measure in profile mode on a real
        device with Flutter DevTools, not in a unit test.
      </p>

      <PageNav
        prev={{ title: "Memory Management", href: "/docs/internals/memory" }}
        next={{ title: "Benchmarks", href: "/docs/benchmarks" }}
      />
    </>
  );
}
