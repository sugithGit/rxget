import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Dependency Injection — rxget",
  description:
    "The complete Get container API: put, lazyPut, spawn, find, findOrNull, putOrFind, delete, replace, reload, tags, permanence and SmartManagement.",
};

export default function DependencyInjectionPage() {
  return (
    <>
      <h1>Dependency Injection</h1>
      <p className="lead">
        rxget has a global service locator reached through <code>Get</code>. It
        needs no <code>BuildContext</code>, resolves by type, and disposes what
        it created.
      </p>

      <Callout variant="tip" title="Prefer scoped registration">
        <p>
          Everything on this page is the low-level container. For screen-scoped
          dependencies — which is most of them — use{" "}
          <a href="/docs/get-in-widget">GetInWidget</a>, which wraps this API
          and ties lifetime to the widget tree.
        </p>
      </Callout>

      <h2>Registering</h2>

      <h3>Get.put — eager</h3>
      <p>
        Registers the instance you pass, starts its lifecycle (
        <code>onInit</code> runs now), and returns it. If the type and tag are
        already registered, the new instance is ignored and the existing one is
        returned (a debug log says so) — use <code>Get.replace</code> to swap.
      </p>

      <CodeBlock>{`final controller = Get.put(CounterController());

Get.put(ApiService(), permanent: true);        // Get.delete refuses unless force: true
Get.put(CartController(), tag: 'wishlist');    // a second instance of one type`}</CodeBlock>

      <h3>Get.lazyPut — on first use</h3>
      <p>
        Registers a factory. Nothing is constructed until the first{" "}
        <code>Get.find</code>.
      </p>

      <CodeBlock>{`Get.lazyPut<AuthController>(() => AuthController());

// fenix: rebuild the instance if it was disposed and is needed again
Get.lazyPut<CartController>(() => CartController(), fenix: true);`}</CodeBlock>

      <Callout variant="note" title="fenix">
        <p>
          Without <code>fenix</code>, a disposed lazy dependency is gone and a
          later <code>Get.find</code> throws. With{" "}
          <code>fenix: true</code> the factory is kept, so the instance is
          rebuilt on demand. It is the per-dependency version of{" "}
          <code>SmartManagement.keepFactory</code>.
        </p>
      </Callout>

      <h3>Get.putOrFind — register only if absent</h3>

      <CodeBlock>{`final controller = Get.putOrFind<CartController>(() => CartController());`}</CodeBlock>

      <p>
        Returns the existing instance when one is registered, and registers the
        builder&apos;s result otherwise.
      </p>

      <h3>Get.spawn — a new instance per find</h3>

      <CodeBlock>{`Get.spawn<CartController>(() => CartController(), permanent: false);`}</CodeBlock>

      <p>
        Registers a factory that is not a singleton: every{" "}
        <code>Get.find</code> builds and starts a new instance. The container
        does not keep those instances, so closing them is up to you.{" "}
        <code>permanent</code> defaults to <code>true</code> for{" "}
        <code>spawn</code>.
      </p>

      <h2>Resolving</h2>

      <CodeBlock>{`final controller = Get.find<CounterController>();
final wishlist  = Get.find<CartController>(tag: 'wishlist');

// Get is callable — Get<T>() is shorthand for Get.find<T>()
final same = Get<CounterController>();

// Null instead of a throw when nothing is registered
final maybe = Get.findOrNull<CounterController>();

// Check before resolving
if (Get.isRegistered<AuthController>()) { ... }

// Registered as a lazy factory but not yet constructed?
if (Get.isPrepared<AuthController>()) { ... }

// Full detail
final info = Get.getInstanceInfo<AuthController>();
info.isRegistered;
info.isPermanent;
info.isSingleton;
info.isInit;`}</CodeBlock>

      <p>
        <code>Get.find</code> throws if the type is not registered. It also
        starts the lifecycle on first resolution, so <code>onInit</code> runs
        the first time anything asks for the instance.
      </p>

      <h2>Removing</h2>

      <CodeBlock>{`Get.delete<CounterController>();
Get.delete<CartController>(tag: 'wishlist');
Get.delete<ApiService>(force: true);   // delete even if permanent

Get.deleteAll();                       // everything non-permanent
Get.deleteAll(force: true);            // everything

Get.reload<AuthController>();          // dispose and rebuild from the factory
Get.reloadAll();
Get.markAsDirty<AuthController>();     // let the next put/lazyPut replace it (non-permanent only)

Get.reset();                           // close every instance and clear the container`}</CodeBlock>

      <h2>Replacing</h2>
      <p>
        Swap an implementation, closing the old instance.{" "}
        <code>replace</code> keeps the registration&apos;s tag and
        permanence; <code>lazyReplace</code> keeps the tag, and a permanent
        registration becomes <code>fenix: true</code> instead. This is the
        hook for tests and for feature flags.
      </p>

      <CodeBlock>{`// Eager swap
Get.replace<ApiService>(MockApiService());

// Lazy swap
Get.lazyReplace<ApiService>(() => MockApiService());`}</CodeBlock>

      <CodeBlock title="in a test">{`setUp(() {
  Get.put<ApiService>(FakeApi());
});

tearDown(() {
  Get.reset();     // no state leaks between tests
});`}</CodeBlock>

      <h2>Tags</h2>
      <p>
        A tag distinguishes several instances of one type. Every API that
        registers or resolves takes one.
      </p>

      <CodeBlock>{`Get.put(ListController(), tag: 'inbox');
Get.put(ListController(), tag: 'archive');

Get.find<ListController>(tag: 'inbox');
Get.delete<ListController>(tag: 'archive');`}</CodeBlock>

      <h2>Permanence and SmartManagement</h2>
      <p>
        In GetX, <code>Get.smartManagement</code> decided which controllers
        were deleted when a route was popped. rxget has no routes, so it
        deletes nothing on its own: an instance lives until a{" "}
        <code>GetInWidget</code> unmounts, a <code>GetBuilder</code> that
        created it unmounts, or you call <code>Get.delete</code>.
      </p>
      <p>
        The setting has one effect left: it picks the default{" "}
        <code>fenix</code> for <code>Get.lazyPut</code> when you do not pass
        one.
      </p>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Mode</th>
              <th className="py-2 font-semibold">Effect in rxget</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono text-xs text-foreground">
                full (default), onlyBuilder
              </td>
              <td className="py-2">
                <code>lazyPut</code> defaults to <code>fenix: false</code>: a
                deleted lazy instance is gone, and so is its factory.
              </td>
            </tr>
            <tr>
              <td className="py-2 pr-4 font-mono text-xs text-foreground">
                keepFactory
              </td>
              <td className="py-2">
                <code>lazyPut</code> defaults to <code>fenix: true</code>: the
                factory survives <code>Get.delete</code>, and the next{" "}
                <code>find</code> builds a fresh instance.
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <p>
        <code>permanent: true</code> is separate: it makes{" "}
        <code>Get.delete</code> and <code>Get.deleteAll</code> refuse to
        remove the instance unless you pass <code>force: true</code>.{" "}
        <code>Get.reset()</code> removes and closes it regardless.
      </p>

      <CodeBlock>{`void main() {
  Get.smartManagement = SmartManagement.keepFactory;
  runApp(const MyApp());
}`}</CodeBlock>

      <p>
        <code>permanent: true</code> opts a single dependency out of automatic
        disposal regardless of the mode — the right setting for an app-lifetime
        service.
      </p>

      <h2>Dependencies that need other dependencies</h2>
      <p>
        Resolution order is registration order, so a factory can{" "}
        <code>Get.find</code> anything registered before it.
      </p>

      <CodeBlock>{`Get.put(ApiService());
Get.put(AuthRepository(Get.find<ApiService>()));
Get.lazyPut(() => ProfileController(Get.find<AuthRepository>()));`}</CodeBlock>

      <p>With scoped registration the same ordering applies:</p>

      <CodeBlock>{`GetInWidget(
  dependencies: [
    GetIn<ApiService>(() => ApiService()),
    GetIn<ProfileController>(
      () => ProfileController(Get.find<ApiService>()),
    ),
  ],
  child: const ProfileView(),
)`}</CodeBlock>

      <Callout variant="warning" title="Lazy registration defers the lookup">
        <p>
          With <code>lazy: true</code> — the default for <code>GetIn</code> —
          the builder runs on first <code>Get.find</code>, not at registration.
          That makes the ordering above safe even when the dependency it needs
          is registered later in the same list.
        </p>
      </Callout>

      <h2>Logging</h2>

      <CodeBlock>{`Get.isLogEnable = false;                    // silence the container

Get.log = (String text, {bool isError = false}) {
  myLogger.log(text, error: isError);       // route it somewhere else
};`}</CodeBlock>

      <h2>Scheduling helpers</h2>
      <p>
        Two small utilities for deferring work to a later event-loop turn
        (a zero-duration <code>Future.delayed</code>).
      </p>

      <CodeBlock>{`await Get.toEnd(() => doSomething());          // run after the current event loop turn
await Get.asap(() => doSomething());           // no condition: deferred, like toEnd
await Get.asap(() => cleanUp(), condition: () => isSafe);  // now if isSafe, else deferred`}</CodeBlock>

      <PageNav
        prev={{ title: "Lifecycle", href: "/docs/lifecycle" }}
        next={{ title: "Workers", href: "/docs/workers" }}
      />
    </>
  );
}
