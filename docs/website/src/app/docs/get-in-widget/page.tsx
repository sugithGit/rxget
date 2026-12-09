import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "GetIn Widget — rxget",
  description:
    "Scoped dependency injection: GetIn, GetInBase and GetInWidget, and how scopes share one instance and delete it when the last one unmounts.",
};

export default function GetInWidgetPage() {
  return (
    <>
      <h1>GetIn Widget</h1>
      <p className="lead">
        <code>GetInWidget</code> ties a dependency&apos;s lifetime to a subtree.
        Dependencies are registered when the widget mounts and deleted when it
        unmounts — but only the ones this scope actually registered.
      </p>

      <Callout variant="note" title="New in rxget">
        <p>
          GetX scopes dependencies to <em>routes</em>, through{" "}
          <code>Bindings</code> and <code>GetPage</code>. rxget has no router,
          so it scopes to the widget tree instead — which works with any
          navigation library, or none.
        </p>
      </Callout>

      <h2>Basic use</h2>

      <CodeBlock>{`GetInWidget(
  dependencies: [
    GetIn<ProfileController>(() => ProfileController()),
  ],
  child: const ProfileView(),
)`}</CodeBlock>

      <p>
        Anything inside <code>child</code> can now{" "}
        <code>Get.find&lt;ProfileController&gt;()</code>. When{" "}
        <code>GetInWidget</code> leaves the tree the controller is deleted, its{" "}
        <code>onClose()</code> runs, and its state disposes.
      </p>

      <h2>GetInWidget</h2>

      <CodeBlock>{`const GetInWidget({
  required List<GetInBase> dependencies,
  required Widget child,
  Key? key,
})`}</CodeBlock>

      <p>
        It registers every entry of <code>dependencies</code> in{" "}
        <code>initState</code>, builds <code>child</code> unchanged, and
        disposes the entries in reverse order when it unmounts.
      </p>

      <h2>GetIn</h2>

      <CodeBlock>{`GetIn<T>(
  T Function() builder, {
  bool lazy = true,
  String? tag,
})`}</CodeBlock>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Parameter</th>
              <th className="py-2 font-semibold">Meaning</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono text-xs text-foreground">
                builder
              </td>
              <td className="py-2">
                Factory for the instance. Must be a function, not a value.
              </td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono text-xs text-foreground">
                lazy
              </td>
              <td className="py-2">
                Default <code>true</code> — built on first{" "}
                <code>Get.find</code>. <code>false</code> builds it at mount.
              </td>
            </tr>
            <tr>
              <td className="py-2 pr-4 font-mono text-xs text-foreground">
                tag
              </td>
              <td className="py-2">
                Distinguishes several instances of one type.
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <CodeBlock>{`GetIn<AuthController>(() => AuthController()),                 // lazy
GetIn<Database>(() => Database(), lazy: false),                // eager
GetIn<ListController>(() => ListController(), tag: 'inbox'),   // tagged`}</CodeBlock>

      <Callout variant="danger" title="Always pass a factory">
        <p>
          <code>GetIn(MyController())</code> does not compile —{" "}
          <code>GetIn</code> takes <code>T Function()</code>. The function is
          what allows the instance to be built lazily and rebuilt after a
          scope is torn down.
        </p>
      </Callout>

      <h2>Several dependencies</h2>
      <p>
        Registration is in list order, and because registration is lazy by
        default, a later entry can resolve an earlier one.
      </p>

      <CodeBlock>{`GetInWidget(
  dependencies: [
    GetIn<ApiService>(() => ApiService()),
    GetIn<AuthRepository>(
      () => AuthRepository(Get.find<ApiService>()),
    ),
    GetIn<ProfileController>(
      () => ProfileController(Get.find<AuthRepository>()),
    ),
  ],
  child: const ProfileView(),
)`}</CodeBlock>

      <Callout variant="warning" title="Typing the list">
        <p>
          Write <code>List&lt;GetInBase&gt;</code> if you annotate the list
          explicitly. Writing <code>List&lt;GetIn&gt;</code> infers{" "}
          <code>GetIn&lt;dynamic&gt;</code>, which <code>GetIn</code> asserts
          against with a message telling you exactly this.
        </p>
      </Callout>

      <h2>Shared ownership</h2>
      <p>
        This is the part of <code>GetIn</code> that does not exist in GetX, and
        the reason it was written. Several scopes can ask for the same type
        (and tag) at once. Push a page that is already on the stack, or nest
        two features that both scope <code>CartController</code>. They all get{" "}
        <strong>one shared instance</strong>, and it is deleted when the{" "}
        <strong>last</strong> of them unmounts, whichever order they leave in.
      </p>

      <CodeBlock language="text">{`Page 1 mounts         → registers CartController       (1 holder)
Page 1 pushed again   → joins the same instance         (2 holders)
first Page 1 removed  → still registered                (1 holder)
second Page 1 popped  → deleted, onClose() runs         (0 holders)`}</CodeBlock>

      <p>
        Internally each registration made by a scope carries a reference
        count, a <em>lease</em>. <code>GetIn.register()</code> either creates
        the registration and its lease or joins the existing one.{" "}
        <code>GetIn.dispose()</code> gives its share back. Only the last
        release deletes.
      </p>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">When the scope mounts, T is…</th>
              <th className="py-2 font-semibold">What happens</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <tr className="border-b border-border/50 align-top">
              <td className="py-2 pr-4 text-foreground">Not registered</td>
              <td className="py-2">
                The scope registers it (<code>lazyPut</code>, or{" "}
                <code>put</code> with <code>lazy: false</code>) and holds the
                first share.
              </td>
            </tr>
            <tr className="border-b border-border/50 align-top">
              <td className="py-2 pr-4 text-foreground">Registered by another scope</td>
              <td className="py-2">
                The scope joins it. The builder is not called, so it reuses the
                existing instance.
              </td>
            </tr>
            <tr className="align-top">
              <td className="py-2 pr-4 text-foreground">
                Registered by <code>Get.put</code>, <code>Get.lazyPut</code> or a{" "}
                <code>GetBuilder</code>&apos;s <code>init</code>
              </td>
              <td className="py-2">
                The scope uses it and <strong>never</strong> deletes it.
                Whoever registered it is responsible for it.
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <ul>
        <li>
          A share left over after <code>Get.reset()</code>,{" "}
          <code>Get.delete</code> or <code>Get.replace</code> is ignored, so a
          scope can never delete an instance registered after it.
        </li>
        <li>
          Need two <em>different</em> instances of one type at the same time?
          Give each scope its own <code>tag</code>.
        </li>
        <li>
          One <code>GetIn</code> object may be registered more than once. Each{" "}
          <code>register()</code> pairs with one <code>dispose()</code>.
        </li>
      </ul>

      <h2>Where to put it</h2>

      <h3>Per screen — the common case</h3>

      <CodeBlock>{`class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetInWidget(
      dependencies: [GetIn<ProfileController>(() => ProfileController())],
      child: const ProfileView(),
    );
  }
}`}</CodeBlock>

      <h3>Per feature — shared by several screens</h3>

      <CodeBlock>{`GetInWidget(
  dependencies: [
    GetIn<CheckoutController>(() => CheckoutController()),
    GetIn<PaymentController>(() => PaymentController()),
  ],
  child: const CheckoutFlow(),   // several routes live inside
)`}</CodeBlock>

      <h3>App-wide services</h3>
      <p>
        A service that lives as long as the app does not need a scope: register
        it in <code>main()</code> with <code>permanent: true</code>.
      </p>

      <CodeBlock>{`void main() {
  Get.put(ApiService(), permanent: true);
  Get.lazyPut(() => AuthService(), permanent: true);
  runApp(const MyApp());
}`}</CodeBlock>

      <h2>Reading the dependency</h2>
      <p>
        <code>Get.find</code> needs no <code>BuildContext</code>, so there is
        nothing to wrap. Call it wherever you need the controller — including
        straight inside an <code>Obx</code>.
      </p>

      <CodeBlock>{`GetInWidget(
  dependencies: [GetIn<CounterController>(() => CounterController())],
  child: Obx(() => Text('\${Get.find<CounterController>().state.count}')),
)`}</CodeBlock>

      <p>
        For anything longer than one line, resolve once at the top of the
        builder:
      </p>

      <CodeBlock>{`child: Obx(() {
  final c = Get.find<CounterController>();
  return Text('\${c.state.count} of \${c.state.total}');
}),`}</CodeBlock>

      <p>
        For a whole screen, resolve once at the top of <code>build</code>:
      </p>

      <CodeBlock>{`GetInWidget(
  dependencies: [GetIn<CounterController>(() => CounterController())],
  child: const CounterView(),
)

class CounterView extends StatelessWidget {
  const CounterView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<CounterController>();
    return Column(children: [
      Obx(() => Text('\${c.state.count}')),
      ElevatedButton(onPressed: c.increment, child: const Text('+')),
    ]);
  }
}`}</CodeBlock>

      <Callout variant="note" title="Resolving on every rebuild is fine">
        <p>
          <code>Get.find</code> inside a builder runs on each rebuild, but it is
          a hash lookup in a map — not a construction. The instance is created
          once, on the first resolution.
        </p>
      </Callout>

      <h2>Using GetIn without the widget</h2>
      <p>
        <code>GetIn</code> implements <code>GetInBase</code>, which is just{" "}
        <code>register()</code> and <code>dispose()</code>. Anything that has a
        lifecycle can drive it.
      </p>

      <CodeBlock>{`class _MyPageState extends State<MyPage> {
  final _dep = GetIn<MyPageController>(() => MyPageController());

  @override
  void initState() {
    super.initState();
    _dep.register();
  }

  @override
  void dispose() {
    _dep.dispose();
    super.dispose();
  }
}`}</CodeBlock>

      <p>
        This is exactly what{" "}
        <a href="/docs/hooks">
          <code>useGetIn</code>
        </a>{" "}
        does for <code>flutter_hooks</code>.
      </p>

      <h2>Dependencies are fixed at mount</h2>
      <p>
        <code>GetInWidget</code> registers its list once, in{" "}
        <code>initState</code>, and keeps that exact list. When it unmounts, it
        disposes those same objects in <strong>reverse</strong> order, so a
        dependency is closed before the ones it was built from. Rebuilding the
        parent cannot leak or orphan a registration, even when every rebuild
        creates new <code>GetIn</code> objects.
      </p>
      <p>
        Changing <em>what</em> is in the list after mount (a different type,
        tag or <code>lazy</code> flag) triggers a debug assertion, because
        nothing would register the new entries. Changing only the{" "}
        <em>arguments</em> a builder closes over is not detected at all: the
        first instance simply stays. In both cases, give the widget a new{" "}
        <code>Key</code> so it is recreated:
      </p>
      <CodeBlock>{`GetInWidget(
  key: ValueKey(userId),   // new user -> new scope -> new controller
  dependencies: [
    GetIn<ProfileController>(() => ProfileController(userId)),
  ],
  child: const ProfileView(),
)`}</CodeBlock>

      <Callout variant="warning" title="GetBuilder inside a lazy scope">
        <p>
          If a <code>GetBuilder&lt;T&gt;</code> is the <em>first</em> thing to
          resolve a lazily registered <code>GetIn&lt;T&gt;</code>, it treats
          itself as the creator, and with the default{" "}
          <code>autoRemove: true</code> it deletes the controller when the{" "}
          <code>GetBuilder</code> unmounts, even though the{" "}
          <code>GetInWidget</code> is still alive. Use{" "}
          <code>GetIn&lt;T&gt;(…, lazy: false)</code>, pass{" "}
          <code>autoRemove: false</code> to the <code>GetBuilder</code>, or
          resolve the controller with <code>Get.find</code> before the{" "}
          <code>GetBuilder</code> builds.
        </p>
      </Callout>

      <h2>GetInWidget or Get.put?</h2>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold" />
              <th className="py-2 pr-4 font-semibold">GetInWidget</th>
              <th className="py-2 font-semibold">Get.put</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 text-foreground">Lifetime</td>
              <td className="py-2 pr-4">The subtree</td>
              <td className="py-2">Until deleted by hand</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 text-foreground">Cleanup</td>
              <td className="py-2 pr-4">Automatic</td>
              <td className="py-2">Yours to remember</td>
            </tr>
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 text-foreground">Nested scopes</td>
              <td className="py-2 pr-4">Shared; deleted when the last one leaves</td>
              <td className="py-2">One registration; the first delete wins</td>
            </tr>
            <tr>
              <td className="py-2 pr-4 text-foreground">Best for</td>
              <td className="py-2 pr-4">Screens and features</td>
              <td className="py-2">App-lifetime services</td>
            </tr>
          </tbody>
        </table>
      </div>

      <PageNav
        prev={{ title: "GetBuilder", href: "/docs/widgets/get-builder" }}
        next={{ title: "Code Generation", href: "/docs/codegen" }}
      />
    </>
  );
}
