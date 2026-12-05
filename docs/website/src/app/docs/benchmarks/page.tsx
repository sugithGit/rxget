import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Benchmarks: rxget vs GetX, Bloc, Riverpod, MobX — rxget",
  description:
    "Release-mode measurements of rxget against GetX, Bloc, Riverpod and MobX: notification throughput, create/dispose, memory, dependency lookup, frame build time, stale subscriptions and dependency count.",
};

type Row = { lib: string; v: number | null; note?: string };

/** Horizontal bars, scaled to the largest value. Lower is better unless
 *  [higherIsBetter]. rxget is highlighted. */
function Bars({
  rows,
  unit,
  digits = 1,
}: {
  rows: Row[];
  unit: string;
  digits?: number;
}) {
  const max = Math.max(...rows.map((r) => r.v ?? 0));
  return (
    <div className="not-prose my-6 space-y-2">
      {rows.map((r) => (
        <div key={r.lib} className="grid grid-cols-[5.5rem_1fr_6.5rem] items-center gap-3 text-sm">
          <span className={r.lib === "rxget" ? "font-semibold text-primary" : "text-muted-foreground"}>
            {r.lib}
          </span>
          <div className="h-3 rounded bg-muted/50">
            {r.v !== null && (
              <div
                className={r.lib === "rxget" ? "h-3 rounded bg-primary" : "h-3 rounded bg-foreground/30"}
                style={{ width: `${Math.max(1, (r.v / max) * 100)}%` }}
              />
            )}
          </div>
          <span className="text-right font-mono text-xs text-foreground">
            {r.v === null ? r.note ?? "n/a" : `${r.v.toFixed(digits)} ${unit}`}
          </span>
        </div>
      ))}
    </div>
  );
}

function Verdict({ children }: { children: React.ReactNode }) {
  return <p className="text-sm text-muted-foreground">{children}</p>;
}

export default function BenchmarksPage() {
  return (
    <>
      <h1>Benchmarks</h1>
      <p className="lead">
        rxget measured against GetX, Bloc, Riverpod and MobX: the same
        scenarios, release builds, one app. Shorter bars are better everywhere
        on this page. The numbers are below, including the ones where rxget
        doesn&apos;t win.
      </p>

      <Callout variant="note" title="Setup">
        <p>
          Apple M4, macOS 27, Flutter 3.47.5, release mode (heap: profile mode
          with forced GC). rxget 1.0.0 (current master), get 4.7.3, flutter_bloc
          9.1.2, flutter_riverpod 3.5.0, mobx 2.7.0 + flutter_mobx 2.4.0. Each
          figure is the median of 3 runs of 7 interleaved rounds. Source and raw
          JSON: <code>benchmarks/state_management_comparison/</code>.
        </p>
      </Callout>

      <h2>At a glance</h2>
      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Metric</th>
              <th className="py-2 pr-4 font-semibold">rxget vs GetX</th>
              <th className="py-2 pr-4 font-semibold">vs Bloc</th>
              <th className="py-2 pr-4 font-semibold">vs Riverpod</th>
              <th className="py-2 font-semibold">vs MobX</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            {[
              ["Dependency lookup", "30.9× faster", "n/a", "5.7× faster", "n/a"],
              ["Dispose 100k states", "3.0× faster", "6.1× faster", "6.4× faster", "2.5× slower"],
              ["Notify 1M writes", "1.8× slower", "3.0× faster", "13.6× faster", "31.6× faster"],
              ["Create 100k states", "1.06× faster (tie)", "1.6× slower", "4.3× faster", "3.1× faster"],
              ["Heap per state", "1.3× more", "2.7× more", "1.8× less", "1.4× less"],
              ["Stale rebuilds (of 99)", "0 vs 99", "0 vs 0", "0 vs 0", "0 vs 0"],
              ["Frame build, 1000 widgets", "tie", "tie", "tie", "tie"],
              ["Packages beyond Flutter SDK", "0 vs 1", "0 vs 3", "0 vs 25", "0 vs 2"],
            ].map((r) => (
              <tr key={r[0]} className="border-b border-border/50">
                <td className="py-2 pr-4 text-foreground">{r[0]}</td>
                {r.slice(1).map((c, i) => (
                  <td
                    key={i}
                    className={
                      "py-2 pr-4 " +
                      (/faster|less|^0 vs [1-9]/.test(c)
                        ? "text-primary"
                        : /slower|more/.test(c)
                          ? "text-amber-600 dark:text-amber-400"
                          : "")
                    }
                  >
                    {c}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <h3>The short version</h3>
      <ul>
        <li>
          <strong>Against GetX</strong>, the library it forked from, rxget is
          about 31× faster at <code>Get.find</code> and 3× faster at
          disposing state. It also doesn&apos;t rebuild widgets for values they
          stopped reading, which GetX does every time. GetX still delivers a
          bare notification faster: about 10&nbsp;ns per write against
          18&nbsp;ns. Its heap cost per variable is also lower.
        </li>
        <li>
          <strong>Against Riverpod and MobX</strong>, rxget is faster in every
          timing except MobX&apos;s dispose: 13–32× on notifications, 3–4× on
          creation. It also uses 28–43% less memory per state object.
        </li>
        <li>
          <strong>Against Bloc</strong>, rxget notifies 3× faster and disposes
          6× faster. Bloc is the leanest per state (306&nbsp;bytes) and the
          fastest to create, because a Cubit with a listener is a very small
          object.
        </li>
        <li>
          <strong>In frames</strong>, all five are the same. Building 1,000
          widgets costs about 8.5&nbsp;ms whichever library triggers it,
          because Flutter&apos;s own build work is most of the frame.
        </li>
      </ul>

      <h2>Notification throughput</h2>
      <p>
        1,000,000 writes of distinct values to one state object with one
        listener, until the listener has seen all of them.
      </p>
      <Bars
        unit="ms"
        rows={[
          { lib: "rxget", v: 18.34 },
          { lib: "GetX", v: 9.98 },
          { lib: "Bloc", v: 54.58 },
          { lib: "Riverpod", v: 248.99 },
          { lib: "MobX", v: 579.25 },
        ]}
      />
      <Verdict>
        Per write: rxget 18&nbsp;ns, GetX 10&nbsp;ns, Bloc 55&nbsp;ns, Riverpod
        249&nbsp;ns, MobX 579&nbsp;ns. rxget&apos;s workers call the listener
        directly. Bloc goes through a broadcast stream (one microtask per
        event), Riverpod through its provider graph, and MobX through an action
        and reaction for each write. GetX is still ahead here: rxget does a
        little more per write, checking for disposal and avoiding accidental
        subscriptions. That&apos;s 8&nbsp;ns, invisible next to a 16&nbsp;ms
        frame, but it&apos;s a real difference.
      </Verdict>

      <h2>Create and dispose</h2>
      <p>100,000 state objects, each with one listener: create them, then tear them down.</p>
      <h3>Create</h3>
      <Bars
        unit="ms"
        rows={[
          { lib: "rxget", v: 37.76 },
          { lib: "GetX", v: 39.91 },
          { lib: "Bloc", v: 23.04 },
          { lib: "Riverpod", v: 163.83 },
          { lib: "MobX", v: 115.9 },
        ]}
      />
      <h3>Dispose</h3>
      <Bars
        unit="ms"
        rows={[
          { lib: "rxget", v: 15.24 },
          { lib: "GetX", v: 46.41 },
          { lib: "Bloc", v: 92.33 },
          { lib: "Riverpod", v: 96.97 },
          { lib: "MobX", v: 6.09 },
        ]}
      />
      <Verdict>
        Disposal is where rxget&apos;s design pays off: closing a variable
        removes listeners without stream machinery, so it is 3× faster than
        GetX and 6× faster than Bloc and Riverpod. Bloc and Riverpod both
        close asynchronous streams or provider elements. MobX&apos;s reaction
        disposers are cheaper still.
      </Verdict>

      <h2>Memory per state object</h2>
      <p>Heap growth per state object with one listener, after a forced garbage collection.</p>
      <Bars
        unit="B"
        digits={0}
        rows={[
          { lib: "rxget", v: 818 },
          { lib: "GetX", v: 626 },
          { lib: "Bloc", v: 306 },
          { lib: "Riverpod", v: 1439 },
          { lib: "MobX", v: 1138 },
        ]}
      />
      <Verdict>
        rxget sits in the middle. It uses less than Riverpod (1.8×) and MobX
        (1.4×), and more than GetX and Bloc. A thousand reactive variables cost
        rxget about 0.8&nbsp;MB.
      </Verdict>

      <h2>Dependency lookup</h2>
      <p>1,000,000 lookups of a registered singleton.</p>
      <Bars
        unit="ms"
        rows={[
          { lib: "rxget", v: 20.15 },
          { lib: "GetX", v: 621.75 },
          { lib: "Riverpod", v: 115.0 },
          { lib: "Bloc", v: null, note: "via context" },
          { lib: "MobX", v: null, note: "no DI" },
        ]}
      />
      <Verdict>
        <code>Get.find</code> costs 20&nbsp;ns in rxget and 622&nbsp;ns in
        GetX, about 31× less. GetX builds a string key from the type name on
        every lookup. rxget uses a <code>(Type, tag)</code> record and a single
        hash lookup. Riverpod&apos;s <code>container.read</code> takes
        115&nbsp;ns. Bloc resolves through <code>BuildContext</code>, and MobX
        has no container, so neither has a comparable number.
      </Verdict>

      <h2>Frame build time</h2>
      <p>
        Real <code>FrameTiming.buildDuration</code> over 60 updates, 1,000
        widgets on screen. Median, with p90 in brackets.
      </p>
      <h3>1,000 widgets observing one value</h3>
      <Bars
        unit="ms"
        digits={2}
        rows={[
          { lib: "rxget", v: 8.68 },
          { lib: "GetX", v: 8.45 },
          { lib: "Bloc", v: 8.38 },
          { lib: "Riverpod", v: 8.35 },
          { lib: "MobX", v: 8.27 },
        ]}
      />
      <h3>1,000 widgets, one of them updated</h3>
      <Bars
        unit="ms"
        digits={2}
        rows={[
          { lib: "rxget", v: 1.47 },
          { lib: "GetX", v: 1.35 },
          { lib: "Bloc", v: 1.95 },
          { lib: "Riverpod", v: 2.52 },
          { lib: "MobX", v: 2.48 },
        ]}
      />
      <Verdict>
        All five rebuild exactly the widgets that depend on the change: 1,000
        in the first case, 1 in the second. Frame cost is then mostly
        Flutter&apos;s own work, so the libraries end up within about a
        millisecond of each other. In the single-update case, rxget and GetX
        have the lowest medians (1.4–1.5&nbsp;ms against 2.0–2.5&nbsp;ms), but
        the p90s overlap (3.0–4.0&nbsp;ms for all five). Don&apos;t pick a
        library on frame time.
      </Verdict>

      <h2>Stale subscriptions</h2>
      <p>
        One widget shows <code>sources[selector]</code>. It is pointed at each
        of 100 sources in turn, then each of the 99 sources it no longer reads
        is written once. Every rebuild those writes cause is wasted work.
      </p>
      <Bars
        unit="rebuilds"
        digits={0}
        rows={[
          { lib: "rxget", v: 0 },
          { lib: "GetX", v: 99 },
          { lib: "Bloc", v: 0 },
          { lib: "Riverpod", v: 0 },
          { lib: "MobX", v: 0 },
        ]}
      />
      <Verdict>
        GetX&apos;s <code>Obx</code> never unsubscribes from a variable it read
        once. Every source the widget ever showed keeps it alive and rebuilds
        it. rxget diffs each build&apos;s reads against the previous build and
        drops the rest (see{" "}
        <a href="/docs/internals/memory">Memory Management</a>), as Bloc,
        Riverpod and MobX already did. In a list whose rows are rebound to
        different models, this is the difference between constant and
        ever-growing rebuild work.
      </Verdict>

      <h2>Dependencies</h2>
      <p>Packages an app gains by adding each library, beyond the Flutter SDK itself.</p>
      <Bars
        unit="packages"
        digits={0}
        rows={[
          { lib: "rxget", v: 0 },
          { lib: "GetX", v: 1 },
          { lib: "Bloc", v: 3 },
          { lib: "Riverpod", v: 25 },
          { lib: "MobX", v: 2 },
        ]}
      />
      <Verdict>
        rxget depends on nothing but Flutter. Riverpod&apos;s 25 are mostly
        pulled in because <code>flutter_riverpod</code> depends on{" "}
        <code>flutter_test</code> and <code>riverpod</code> on{" "}
        <code>test_api</code>. MobX stores written with <code>@observable</code>{" "}
        annotations also need <code>mobx_codegen</code> and{" "}
        <code>build_runner</code> as dev dependencies; these aren&apos;t
        counted here, and the benchmark doesn&apos;t use them.
      </Verdict>

      <h2>What this means for an app</h2>
      <ul>
        <li>
          <strong>No library here is slow enough to drop frames on its
          own.</strong> Even MobX&apos;s 579&nbsp;ns per notification is 0.004%
          of a 16&nbsp;ms frame. The differences matter at scale: thousands of
          writes per frame, large lists, frequent screen churn.
        </li>
        <li>
          <strong>Where rxget&apos;s numbers do matter:</strong> lookups in
          hot paths (<code>Get.find</code> inside builders and list items),
          screens that open and close often (dispose cost), and long lists
          whose rows switch models (stale subscriptions).
        </li>
        <li>
          <strong>Choose on philosophy first.</strong> The{" "}
          <a href="/docs/compare/getx">GetX</a>,{" "}
          <a href="/docs/compare/bloc">Bloc</a>,{" "}
          <a href="/docs/compare/riverpod">Riverpod</a> and{" "}
          <a href="/docs/compare/mobx">MobX</a> comparisons cover ownership,
          testing and boilerplate, which decide more about an app than
          nanoseconds do.
        </li>
      </ul>

      <h2>Method</h2>
      <ul>
        <li>
          Each library is used through its public API, as its documentation
          recommends, in a separate file. GetX and rxget never share an import.
        </li>
        <li>
          Timings use 7 rounds per process, with libraries visited in a rotated
          order so none is always cold. Each figure is the median of 3 process
          runs, which agreed within a few percent.
        </li>
        <li>
          Frame times come from the engine (<code>FrameTiming</code>), not wall
          clocks. A run with any frame that failed to render is discarded.
        </li>
        <li>
          This is one machine. Absolute numbers will differ on phones, and
          ratios usually hold but aren&apos;t guaranteed. Run it on your
          hardware:
        </li>
      </ul>
      <CodeBlock language="bash">{`cd benchmarks/state_management_comparison
flutter build macos --release
build/macos/Build/Products/Release/state_management_comparison.app/Contents/MacOS/state_management_comparison

# heap per state (profile build)
flutter build macos --profile --dart-define=MODE=memory
build/macos/Build/Products/Profile/state_management_comparison.app/Contents/MacOS/state_management_comparison`}</CodeBlock>

      <PageNav
        prev={{ title: "Performance Metrics", href: "/docs/performance" }}
        next={{ title: "vs GetX", href: "/docs/compare/getx" }}
      />
    </>
  );
}
