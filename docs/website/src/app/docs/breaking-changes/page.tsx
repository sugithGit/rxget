import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Breaking Changes — rxget",
  description:
    "Changes between rxget versions, and the API differences from GetX that will break a direct port.",
};

export default function BreakingChangesPage() {
  return (
    <>
      <h1>Breaking Changes</h1>
      <p className="lead">
        What changed between rxget versions, and what breaks when porting from
        GetX. The authoritative list is the package&apos;s{" "}
        <code>CHANGELOG.md</code>.
      </p>

      <h2>Coming from GetX</h2>
      <p>
        These are the differences that stop a direct port. The full migration
        sequence is in{" "}
        <a href="/docs/migration">Migrating from GetX</a>.
      </p>

      <h3>GetxController is generic over its state</h3>

      <CodeBlock>{`// GetX
class CounterController extends GetxController {
  var count = 0.obs;
}

// rxget
class _CounterState extends GetxState {
  final _count = 0.obs;
  int get count => _count.value;

  @override
  void onClose() => _count.close();
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();
}`}</CodeBlock>

      <p>
        The state class must be private — asserted at construction, so it fails
        on the first run rather than silently.
      </p>

      <h3>Views read values, not .value</h3>

      <CodeBlock>{`// GetX
Obx(() => Text('\${controller.count.value}'));

// rxget
Obx(() => Text('\${controller.state.count}'));`}</CodeBlock>

      <h3>Removed entirely</h3>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Removed</th>
              <th className="py-2 font-semibold">Replace with</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground text-xs">
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">
                GetMaterialApp, Get.to, Get.off, Get.back
              </td>
              <td className="py-2">go_router or Navigator</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">Bindings, GetPage, middleware</td>
              <td className="py-2">GetInWidget</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">
                Get.snackbar, Get.dialog, Get.bottomSheet
              </td>
              <td className="py-2">ScaffoldMessenger / showDialog, via Obl</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">GetConnect</td>
              <td className="py-2">dio or http</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">Translations, .tr</td>
              <td className="py-2">intl or slang</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">Get.changeTheme</td>
              <td className="py-2">A ThemeController plus Obx</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">RxController, GetxService</td>
              <td className="py-2">
                GetxController&lt;_State&gt;, or a plain class if it has no
                lifecycle
              </td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono">Get.putAsync, Get.create</td>
              <td className="py-2">await, then Get.put; Get.spawn</td>
            </tr>
            <tr>
              <td className="py-2 pr-4 font-mono">GetUtils, context extensions</td>
              <td className="py-2">MediaQuery and your own helpers</td>
            </tr>
          </tbody>
        </table>
      </div>

      <h2>2.0.0 (unreleased)</h2>
      <p>
        A correctness and performance release. Code written for 1.0.0 keeps
        working unchanged except for the four breaking changes below; a
        backward-compatibility test suite runs the 1.0.0 API against 2.0.0.
      </p>

      <h3>Breaking: RxController removed</h3>
      <p>
        <code>GetxController&lt;_State&gt;</code> is the only controller base
        class. Move the controller&apos;s <code>Rx</code> fields into a private{" "}
        <code>GetxState</code>; the controller&apos;s <code>onClose()</code>{" "}
        closes them for you. A service that only needs{" "}
        <code>onInit</code>/<code>onClose</code> is a{" "}
        <code>GetxController&lt;_State&gt;</code> whose state holds the status
        it exposes. A service with no lifecycle is a plain class.
      </p>

      <CodeBlock>{`// 1.0.0
class SocketService extends RxController {
  final connected = false.obs;

  @override
  void onClose() {
    connected.close();
    super.onClose();
  }
}

// 2.0.0
class _SocketState extends GetxState {
  final _connected = false.obs;
  bool get connected => _connected.value;

  @override
  void onClose() => _connected.close();
}

class SocketService extends GetxController<_SocketState> {
  @override
  final state = _SocketState();
}`}</CodeBlock>

      <h3>Breaking: debounce, interval and Debouncer removed</h3>
      <p>
        Build the behaviour on <code>ever</code> with a <code>Timer</code>, and
        cancel the timer where you dispose the worker. See{" "}
        <a href="/docs/workers">Workers</a>.
      </p>

      <CodeBlock>{`Timer? _debounce;
_worker = ever<String>(state._query, (q) {
  _debounce?.cancel();
  _debounce = Timer(const Duration(milliseconds: 400), () => _search(q));
});
// onClose(): _worker.dispose(); _debounce?.cancel();`}</CodeBlock>

      <h3>Breaking: a closed controller drops its listeners</h3>
      <p>
        <code>GetxController.onClose()</code> now disposes the
        controller&apos;s listeners, and <code>update()</code> after close is
        a no-op. Code that called <code>update()</code> on a closed controller
        and expected widgets to rebuild was relying on a leak.
      </p>

      <h3>Breaking: scoped controllers are reference-counted</h3>
      <p>
        A controller registered by a <code>GetInWidget</code> (or{" "}
        <code>useGetIn</code>) is deleted when the <em>last</em> widget using
        it unmounts, not when the first one that registered it does.
      </p>

      <h3>Other behaviour changes</h3>
      <ul>
        <li>
          <strong>Scopes share ownership.</strong> <code>GetInWidget</code> and{" "}
          <code>useGetIn</code> scopes that ask for the same type and tag share
          one instance, which is deleted when the <em>last</em> of them
          unmounts. Previously the first scope owned it, so removing that scope
          deleted the instance while a later scope still used it. A{" "}
          <code>Get.put</code> registration is still never deleted by a scope.
        </li>
        <li>
          <code>GetInWidget</code> disposes exactly the dependencies it
          registered at mount, in reverse order. It no longer leaks when its
          parent rebuilds. Changing the list after mount asserts in debug; use a
          new <code>Key</code>.
        </li>
        <li>
          <code>Get.reset()</code> now calls <code>onClose()</code> on every
          created instance, permanent ones included, before clearing.
        </li>
        <li>
          <code>onReady()</code> is skipped when the controller is closed
          before its first frame.
        </li>
        <li>
          <code>rx.trigger(v)</code> and <code>rx.update(fn)</code> always
          notify, including <code>Obx</code>.
        </li>
        <li>
          Workers (<code>ever</code>, <code>everAll</code>, <code>once</code>)
          subscribe to the variable directly; delivery timing is unchanged (a
          microtask after the write, in the worker&apos;s zone).
        </li>
        <li>
          <code>Obx</code> and <code>GetBuilder</code> share one rebuild rule:
          outside a frame they mark themselves dirty immediately; during a
          build the rebuild is deferred to the end of the frame, so{" "}
          <code>update()</code> while another widget builds no longer throws.
        </li>
        <li>
          A lazy global <code>Binder</code> now resolves the registered
          instance instead of building a second one.
        </li>
        <li>
          <code>Service? s = Get.find();</code> (a nullable type argument)
          resolves the non-nullable registration instead of throwing.
        </li>
        <li>
          <code>rx.refresh()</code> is public, and{" "}
          <code>rx.untrackedValue</code> reads without subscribing.
        </li>
        <li>
          A second <code>close()</code> on an <code>Rx</code> reports
          &ldquo;was closed twice&rdquo;.
        </li>
        <li>
          Registry keys are <code>(Type, tag)</code> records, so a tag can no
          longer collide with another type&apos;s name.
        </li>
        <li>
          Deprecated: <code>clearRouteBindings</code> on{" "}
          <code>reset</code>/<code>resetInstance</code>, and the{" "}
          <code>key:</code> parameter of <code>delete</code>/
          <code>reload</code>.
        </li>
      </ul>

      <h2>1.0.0</h2>

      <h3>The widget surface is now four widgets</h3>
      <p>
        rxget ships <code>Obx</code>, <code>Obl</code>,{" "}
        <code>GetBuilder</code> and <code>GetInWidget</code>. Everything else
        was removed — each was a thin wrapper over one of those four, and
        several were unusable.
      </p>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Removed</th>
              <th className="py-2 font-semibold">Replace with</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground text-xs">
            {[
              ["GetView<T>", "StatelessWidget + Get.find<T>() — it needs no context"],
              ["GetWidget<S>", "a StatelessWidget that resolves its own controller"],
              ["GetX<T>", "GetInWidget for the lifetime, Obx for the rebuild"],
              ["ObxValue<T>", "Obx reading an Rx you hold in a State"],
              ["Observer", "Obx — the enclosing build already has the context"],
              ["ValueBuilder<T>", "StatefulWidget + setState"],
              ["MixinBuilder<T>", "GetBuilder wrapping an Obx"],
              ["Bind, Binds, Bind.of", "GetInWidget"],
              ["GetWidgetCache, WidgetCache", "no replacement — internal to GetWidget"],
              ["StateController<T>", "reactive fields on your own state class"],
              ["SuperController<T>", "GetxController<_S> with WidgetsBindingObserver"],
              ["FullLifeCycleController, FullLifeCycleMixin", "GetxController<_S> with WidgetsBindingObserver"],
              ["ScrollMixin", "a ScrollController you own"],
              ["GetSingleTickerProviderStateMixin, GetTickerProviderStateMixin", "Flutter's own ticker mixins on a State"],
              ["StateMixin<T>, StateMixin.obx()", "a bool and a nullable String on your state"],
              ["GetStatus and Loading/Success/Error/Empty/CustomStatus", "same — plain reactive fields"],
              ["futurize()", "an async method that sets those fields"],
              ["Value<T>, GetNotifier<T>", "GetxController"],
              ["MiniStream, FastList", "no replacement — unused GetX carry-over"],
            ].map(([a, b]) => (
              <tr key={a} className="border-b border-border/50 align-top">
                <td className="py-2 pr-4 font-mono text-foreground">{a}</td>
                <td className="py-2">{b}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <Callout variant="warning" title="Four of these never worked">
        <p>
          <code>StateController</code>, <code>SuperController</code>,{" "}
          <code>FullLifeCycleController</code> and{" "}
          <code>FullLifeCycleMixin</code> all extended the bare{" "}
          <code>GetxController</code>, which resolves to{" "}
          <code>GetxController&lt;GetxState&gt;</code>. The private-state
          assertion then rejected them, so constructing any of them threw in
          every debug build.
        </p>
      </Callout>

      <h3>Reactive widgets release dependencies they stop reading</h3>
      <p>
        An <code>Obx</code> or <code>Obl</code> now
        unsubscribes from reactive variables its most recent build did not read.
        Previously — and still, in GetX — a reactive widget kept every
        subscription it had ever made.
      </p>

      <Callout variant="note" title="Behavioural, not API">
        <p>
          Nothing needs to change to benefit. A widget whose reads are constant
          behaves identically. A widget whose reads vary now releases what it
          stopped reading, and stops rebuilding on it.
        </p>
      </Callout>

      <p>
        One case does change observably: a widget that relied on being rebuilt
        by a variable it no longer reads will no longer be rebuilt. That was
        always accidental.
      </p>

      <h3>Unmounting after a variable was closed no longer throws</h3>
      <p>
        Disposing a controller before the widget observing it leaves the tree
        used to throw <code>A RxInt was used after being closed</code>. That
        ordering is normal, and is now handled.
      </p>

      <h3>Better lifecycle errors</h3>
      <p>
        The &ldquo;used after close&rdquo; error now names the variable, the
        line it was declared on, and the line that closed it.
      </p>

      <CodeBlock>{`// opt out when benchmarking in debug mode
RxLifecycleDebug.captureStackTraces = false;
RxLifecycleDebug.stackFrameCount = 16;

// name a variable explicitly
final _a = 8.obs..debugLabel = 'CounterState.a';`}</CodeBlock>

      <h2>0.1.3</h2>
      <ul>
        <li>
          <code>GetIn</code> gained the registration guard, so a nested scope no
          longer deletes a dependency a parent scope owns.
        </li>
      </ul>

      <h2>0.1.2</h2>
      <ul>
        <li>
          Introduced <code>GetxState</code> and{" "}
          <code>GetxController&lt;T&gt;</code>. This is the change that makes
          rxget structurally different from GetX.
        </li>
      </ul>

      <Callout variant="note" title="Versioning">
        <p>
          Breaking changes come with a new major version and are listed first
          in that version&apos;s <code>CHANGELOG.md</code> entry.
        </p>
      </Callout>

      <PageNav
        prev={{ title: "Migrating from GetX", href: "/docs/migration" }}
        next={{ title: "Guide for AI Agents", href: "/docs/agents" }}
      />
    </>
  );
}
