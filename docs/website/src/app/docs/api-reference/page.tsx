import { PageNav } from "@/components/docs/PageNav";
import Link from "next/link";

export const metadata = {
  title: "API Reference — rxget",
  description:
    "Index of every public type exported by rxget, rxget_annotation, rxget_generator, rxget_lint and hooks_rxget.",
};

function Group({
  title,
  href,
  rows,
}: {
  title: string;
  href: string;
  rows: [string, string][];
}) {
  return (
    <section className="not-prose my-8">
      <div className="mb-2 flex items-baseline justify-between gap-4">
        <h3 className="m-0 text-base font-semibold text-foreground">{title}</h3>
        <Link href={href} className="text-xs text-primary hover:underline">
          Guide →
        </Link>
      </div>
      <div className="overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <tbody>
            {rows.map(([name, desc]) => (
              <tr key={name} className="border-b border-border/50 align-top">
                <td className="w-1/3 py-1.5 pr-4 font-mono text-xs text-foreground">
                  {name}
                </td>
                <td className="py-1.5 text-xs text-muted-foreground">{desc}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  );
}

export default function ApiReferencePage() {
  return (
    <>
      <h1>API Reference</h1>
      <p className="lead">
        Every public type in the rxget packages, grouped by area. Each group
        links to the guide that covers it. Everything in the first groups is
        exported by <code>package:rxget/rxget.dart</code>; the notifier
        internals near the end are not importable by name, but their members
        are reachable through controllers and Rx variables.
      </p>

      <Group
        title="Controllers and state"
        href="/docs/controllers"
        rows={[
          ["GetxState", "Abstract base for state objects. Declares onClose()."],
          [
            "GetxController<T>",
            "The only controller base class. Generic over a private GetxState; onClose() closes state. update([ids], condition) rebuilds GetBuilders.",
          ],
          [
            "GetLifeCycleMixin",
            "onInit, onReady, onClose hooks; onStart / onDelete (called by the container); initialized and isClosed flags.",
          ],
        ]}
      />

      <Group
        title="Reactive types"
        href="/docs/reactive-types"
        rows={[
          ["Rx<T> / Rxn<T>", "Generic reactive wrapper, nullable variant."],
          ["RxInt / RxnInt", "Reactive int."],
          ["RxDouble / RxnDouble", "Reactive double."],
          ["RxNum / RxnNum", "Reactive num."],
          ["RxString / RxnString", "Reactive String, implements Pattern."],
          ["RxBool / RxnBool", "Reactive bool, with toggle()."],
          ["RxList<E>", "Reactive List."],
          ["RxMap<K,V>", "Reactive Map."],
          ["RxSet<E>", "Reactive Set."],
          ["RxInterface<T>", "Contract implemented by every Rx: value, listen(), close()."],
          ["GetListenable<T>", "Notifier holding a value and a lazy stream (value, untrackedValue, stream, refresh, close)."],
          ["RxObjectMixin<T>", "call(), string, toJson(), ==, listenAndPump(), bindStream()."],
          [
            "RxBoolExt / RxnBoolExt",
            "isTrue, isFalse, toggle(), &, |, ^ on Rx<bool> / Rx<bool?>.",
          ],
          [
            "RxNumExt / RxnNumExt, RxIntExt / RxnIntExt, RxDoubleExt / RxnDoubleExt",
            "Arithmetic, comparison and num methods forwarded to the value.",
          ],
          ["RxStringExt / RxnStringExt", "String methods forwarded to the value."],
          [
            "ListExtension / MapExtension / SetExtension",
            ".obs, addIf, addAllIf, assign, assignAll (List also addNonNull).",
          ],
          [
            ".obs",
            "IntExtension, DoubleExtension, BoolExtension, StringExtension, RxT (any non-null object → Rx<T>), RxTnew (obs<T>()), plus List/Map/Set.",
          ],
        ]}
      />

      <Group
        title="Widgets"
        href="/docs/widgets"
        rows={[
          ["Obx", "Rebuilds when any Rx read inside changes."],
          ["Obl", "Runs a side effect on change without rebuilding."],
          ["GetBuilder<T>", "Rebuilds on update()."],
          ["GetInWidget", "Registers dependencies for a subtree."],
          [
            "ObxStatelessWidget / OblStatelessWidget",
            "Base classes for the two reactive widgets.",
          ],
          [
            "ObxElement / OblElement, StatelessObserverComponent / StatelessOblObserverComponent",
            "The elements and element mixins behind Obx and Obl.",
          ],
          ["ReactiveRebuildScheduler", "Element mixin that defers a rebuild requested during a build."],
          ["Binder<T> / BindElement<T>", "The inherited widget and element GetBuilder is built on."],
          ["BindError<T>", "Thrown when a Binder cannot produce its controller."],
          ["ObxError", "Thrown when an Obx observes no reactive value."],
          [
            "WidgetCallback / EffectCallback / GetControllerBuilder<T> / InitBuilder<T>",
            "Callback typedefs for Obx, Obl, GetBuilder.builder and Binder.init.",
          ],
        ]}
      />

      <Group
        title="Dependency injection"
        href="/docs/dependency-injection"
        rows={[
          ["Get", "The global container instance (a GetInterface)."],
          [
            "GetInterface",
            "Type of Get: smartManagement, isLogEnable, log. Container methods are extensions on it (Inst, ResetInstance, GetResetExt, LoopEventsExt).",
          ],
          ["Get.put", "Register eagerly."],
          ["Get.lazyPut", "Register a factory, built on first find."],
          ["Get.putOrFind", "Register only if nothing is registered yet."],
          ["Get.spawn", "Register a factory: every find builds a new instance (permanent: true by default)."],
          ["Get.find / Get<T>()", "Resolve by type and optional tag."],
          ["Get.findOrNull", "Resolve, or null when not registered."],
          ["Get.delete / deleteAll", "Remove registrations; force: true also removes permanent ones."],
          ["Get.reset / Get.resetInstance", "Close every instance (permanent included) and clear the container."],
          ["Get.replace / lazyReplace", "Swap an implementation."],
          ["Get.reload / reloadAll", "Dispose and rebuild."],
          ["Get.isRegistered / isPrepared", "Query the container."],
          ["Get.markAsDirty", "Lets the next put/lazyPut of the same type and tag replace a non-permanent registration."],
          ["Get.getInstanceInfo / InstanceInfo", "isPermanent, isSingleton, isRegistered, isPrepared, isInit for a registration."],
          ["InstanceBuilderCallback<S> / InstanceCreateBuilderCallback<S>", "Builder typedefs: S Function() and S Function(BuildContext)."],
          ["SmartManagement", "keepFactory makes lazyPut default to fenix: true. No route-based disposal."],
          ["Get.asap / Get.toEnd", "Defer work past the current turn."],
          ["Engine", "Engine.instance: the ensured WidgetsBinding."],
        ]}
      />

      <Group
        title="Scoped injection"
        href="/docs/get-in-widget"
        rows={[
          ["GetIn<T>", "A scoped dependency: builder, lazy, tag."],
          ["GetInBase", "register() / dispose() contract."],
          ["GetInWidget", "Registers dependencies for a subtree."],
          ["useGetIn", "The flutter_hooks equivalent (hooks_rxget)."],
        ]}
      />

      <Group
        title="Workers"
        href="/docs/workers"
        rows={[
          ["ever", "Fires on every change."],
          ["everAll", "Fires when any of several change."],
          ["once", "Fires on the first change only."],
          ["WorkerCallback<T>", "Callback typedef: Function(T value)."],
          ["Worker", "Handle with dispose(), disposed and type; also callable."],
          ["Workers", "Disposes a group of workers."],
        ]}
      />

      <Group
        title="Notifier internals (not exported by name)"
        href="/docs/internals/list-notifier"
        rows={[
          ["ListNotifier", "Superclass of GetxController: single listeners plus id groups."],
          ["ListNotifierSingle", "Single listeners only — the base of every Rx."],
          [
            "ListNotifierSingleMixin",
            "addListener returning a Disposer, refresh, dispose.",
          ],
          ["ListNotifierGroupMixin", "addListenerId, refreshGroup, disposeId."],
          ["Notifier", "Singleton holding the current reactive scope."],
          ["NotifyData", "One reactive pass: updater, disposers, observed."],
          ["RxObserverScope", "Per-widget dependency tracking and diff."],
          ["Disposer / GetStateUpdate", "Callback typedefs."],
        ]}
      />

      <Group
        title="Debugging"
        href="/docs/internals/list-notifier"
        rows={[
          ["RxLifecycleDebug", "captureStackTraces, stackFrameCount."],
          ["debugLabel", "Names a variable in lifecycle errors."],
          ["listenersLength / isDisposed", "Inspect a reactive object."],
          ["Get.isLogEnable / Get.log", "Container logging."],
          ["LogWriterCallback / defaultLogWriterCallback", "Custom log sink and the default one."],
        ]}
      />

      <Group
        title="Code generation"
        href="/docs/codegen"
        rows={[
          ["@getxState", "Marks a schema class for generation."],
          ["@update", "Excludes a field from reactive wrapping."],
          ["GetxStateAnnotation / UpdateAnnotation", "The annotation classes."],
          ["rxgetStateBuilder / GetxStateGenerator", "The build_runner builder factory and generator (rxget_generator)."],
        ]}
      />

      <Group
        title="Lint rules"
        href="/docs/lint"
        rows={[
          ["getx_state_must_be_private", "State classes must start with _."],
          ["avoid_public_rx_declaration", "Rx fields must be private."],
          ["avoid_rx_outside_getx_state", "Rx belongs inside a GetxState."],
        ]}
      />

      <PageNav
        prev={{ title: "Guide for AI Agents", href: "/docs/agents" }}
        next={{ title: "FAQ", href: "/docs/faq" }}
      />
    </>
  );
}
