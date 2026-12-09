import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";
import { MetricsVs } from "@/components/docs/Metrics";

export const metadata = {
  title: "rxget vs MobX — rxget",
  description:
    "Comparing rxget and MobX: two transparent-reactivity libraries with different ideas about ownership, actions, computed values and dependency injection, with measured performance.",
};

export default function CompareMobxPage() {
  return (
    <>
      <h1>rxget vs MobX</h1>
      <p className="lead">
        MobX and rxget are the closest relatives on this list. Both track
        which observables a widget reads and rebuild exactly that widget.
        Where they differ is ownership: MobX organises state into stores with
        actions and computed values, while rxget puts it in a private state
        class that only its controller can write.
      </p>

      <h2>The same feature, both ways</h2>
      <h3>MobX</h3>
      <CodeBlock title="counter_store.dart">{`import 'package:mobx/mobx.dart';

part 'counter_store.g.dart';        // mobx_codegen + build_runner

class CounterStore = _CounterStore with _$CounterStore;

abstract class _CounterStore with Store {
  @observable
  int count = 0;

  @computed
  bool get isEven => count.isEven;   // memoised until count changes

  @action
  void increment() => count++;
}`}</CodeBlock>
      <CodeBlock title="view">{`// MobX has no container: provide the store with package:provider or a field
Provider<CounterStore>(
  create: (_) => CounterStore(),
  child: Builder(builder: (context) {
    final store = context.read<CounterStore>();
    return Observer(builder: (_) => Text('\${store.count}'));
  }),
)`}</CodeBlock>

      <h3>rxget</h3>
      <CodeBlock title="counter_controller.dart">{`import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'counter_controller.g.dart';   // rxget_generator + build_runner

@getxState
class CounterState {
  CounterState({this.count = 0});
  int count;
}

extension CounterDerived on _CounterState {
  bool get isEven => count.isEven;  // recomputed on read
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state.count++;
}`}</CodeBlock>
      <CodeBlock title="view">{`GetInWidget(
  dependencies: [GetIn<CounterController>(() => CounterController())],
  child: Obx(() => Text('\${Get.find<CounterController>().state.count}')),
)`}</CodeBlock>

      <h2>Side by side</h2>
      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Concern</th>
              <th className="py-2 pr-4 font-semibold">MobX</th>
              <th className="py-2 font-semibold">rxget</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            {[
              ["Reactivity model", "Transparent: observables, reactions, Observer", "Transparent: Rx, workers, Obx"],
              ["Who may write", "Anyone holding the store; actions recommended, enforceable by config", "The controller: the state class and its Rx fields are private; generated setters are public, so writes stay in controller methods by convention"],
              ["Derived values", "@computed, memoised and itself observable", "Plain getters, recomputed on each read"],
              ["Batching", "An action batches its writes into one reaction pass", "Each write notifies; Obx coalesces into one rebuild per frame"],
              ["Disposal", "You dispose reactions; stores have no lifecycle", "onClose() is structural; GetInWidget scopes lifetime"],
              ["Dependency injection", "None built in (usually provider)", "Built in, context-free, scoped"],
              ["Code generation", "Expected (mobx_codegen) for stores", "Expected (rxget_generator) for state"],
              ["Lifecycle hooks", "None", "onInit, onReady, onClose"],
              ["Ecosystem", "Mature, with a JavaScript sibling", "Small, Flutter-only"],
            ].map(([c, a, b]) => (
              <tr key={c} className="border-b border-border/50 align-top">
                <td className="py-2 pr-4 text-foreground">{c}</td>
                <td className="py-2 pr-4">{a}</td>
                <td className="py-2">{b}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <h2>Measured</h2>
      <p>
        Same release-mode app, same scenarios (see{" "}
        <a href="/docs/benchmarks">Benchmarks</a>):
      </p>
      <MetricsVs other="MobX" />
      <ul>
        <li>
          <strong>Notifications are about 49× faster</strong> in rxget (12 vs
          573&nbsp;ns per write). Each MobX write runs as an action, then
          schedules and runs its reactions: correct and powerful, but heavy
          per write. rxget queues the value from a plain listener and delivers
          a turn&apos;s writes in one microtask.
        </li>
        <li>
          <strong>Creating state is 7× faster</strong>, and rxget uses 4.4×
          less memory per state object (258 vs 1,138 bytes).
        </li>
        <li>
          <strong>MobX disposes faster</strong>: a reaction disposer is cheaper
          than closing an <code>Rx</code> and its worker (6 vs 11&nbsp;ms per
          100k).
        </li>
        <li>
          Frame build times are within noise of each other. Both rebuild only
          the widgets that read what changed, and both drop dependencies a
          widget stops reading.
        </li>
      </ul>

      <h2>Where MobX is genuinely better</h2>
      <ul>
        <li>
          <strong>Computed values.</strong> <code>@computed</code> is
          memoised, observable, and only recalculates when its inputs change.
          rxget&apos;s getters recompute on every read, so an expensive
          derivation needs its own <code>Rx</code> and a worker.
        </li>
        <li>
          <strong>Batching by design.</strong> An action groups many writes
          into one consistent notification, so reactions never see a
          half-updated store.
        </li>
        <li>
          <strong>Maturity and tooling.</strong> MobX has years of production
          use, and a JavaScript sibling with the same mental model, so
          knowledge and patterns carry over.
        </li>
        <li>
          <strong>Richer reactions.</strong> <code>reaction</code>,{" "}
          <code>when</code> and <code>autorun</code> with fine control over
          scheduling go beyond rxget&apos;s <code>ever</code>/<code>once</code>.
        </li>
      </ul>

      <h2>Where rxget is genuinely better</h2>
      <ul>
        <li>
          <strong>Ownership is structural.</strong> A MobX store can be
          mutated by anyone holding it unless you configure strict actions. In
          rxget the state class and its <code>Rx</code> fields are private to
          the controller&apos;s library, so a widget cannot reach the reactive
          variables. (Generated states do expose public setters; keeping
          writes in controller methods is then a convention.)
        </li>
        <li>
          <strong>Lifetime is solved.</strong> <code>GetInWidget</code> creates
          and disposes controllers with the subtree, and <code>onClose()</code>{" "}
          closes the state. MobX leaves store lifetime and reaction disposal to
          you and to <code>provider</code>.
        </li>
        <li>
          <strong>DI is included.</strong> Context-free <code>Get.find</code>{" "}
          costs 20&nbsp;ns; MobX needs a second package for this.
        </li>
        <li>
          <strong>Raw speed and size.</strong> 49× faster notifications, 7×
          faster creation and 4.4× less memory per object.
        </li>
        <li>
          <strong>Lifecycle hooks</strong> (<code>onInit</code>,{" "}
          <code>onReady</code>, <code>onClose</code>) give one obvious place for
          loading and cleanup.
        </li>
      </ul>

      <h2>Choosing</h2>
      <div className="not-prose my-6 grid gap-3 sm:grid-cols-2">
        <div className="rounded-lg border border-border p-4">
          <p className="m-0 text-sm font-semibold text-foreground">Choose MobX if</p>
          <ul className="mt-2 space-y-1 pl-4 text-sm text-muted-foreground">
            <li>You lean on derived, memoised state</li>
            <li>Your team already knows MobX from JavaScript</li>
            <li>You want action-level batching guarantees</li>
            <li>You&apos;re happy pairing it with provider for DI and lifetime</li>
          </ul>
        </div>
        <div className="rounded-lg border border-border p-4">
          <p className="m-0 text-sm font-semibold text-foreground">Choose rxget if</p>
          <ul className="mt-2 space-y-1 pl-4 text-sm text-muted-foreground">
            <li>You want writes restricted to one owner, enforced</li>
            <li>You want DI, scoping and lifecycle in the same library</li>
            <li>You have many observables or frequent writes</li>
            <li>You are migrating off GetX</li>
          </ul>
        </div>
      </div>

      <Callout variant="note" title="Both are transparent reactivity">
        <p>
          Moving between them is mostly a change of ownership model, not of
          mental model. <code>Observer</code> becomes <code>Obx</code>, a store
          becomes a controller with a private state, and <code>@computed</code>{" "}
          becomes a getter.
        </p>
      </Callout>

      <PageNav
        prev={{ title: "vs Riverpod", href: "/docs/compare/riverpod" }}
        next={{ title: "Migrating from GetX", href: "/docs/migration" }}
      />
    </>
  );
}
