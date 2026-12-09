import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Migrating from GetX — rxget",
  description:
    "Why and how to move a GetX app to rxget: the advantages, an inventory, the step-by-step port of routing, UI helpers, controllers, views, DI and tests, the full API mapping, and an incremental plan.",
};

function MappingTable({ rows }: { rows: [string, string][] }) {
  return (
    <div className="not-prose my-6 overflow-x-auto">
      <table className="w-full border-collapse text-sm">
        <thead>
          <tr className="border-b border-border text-left">
            <th className="py-2 pr-4 font-semibold">GetX</th>
            <th className="py-2 font-semibold">rxget</th>
          </tr>
        </thead>
        <tbody className="text-muted-foreground">
          {rows.map(([a, b]) => (
            <tr key={a} className="border-b border-border/50 align-top">
              <td className="py-2 pr-4 font-mono text-xs text-foreground">{a}</td>
              <td className="py-2">{b}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export default function MigrationPage() {
  return (
    <>
      <h1>Migrating from GetX</h1>
      <p className="lead">
        The state and DI parts port almost mechanically. Routing, dialogs,{" "}
        <code>GetConnect</code> and translations have no equivalent and must be
        replaced first. This page covers why you might migrate, how to do it in
        order, and how to check each step.
      </p>

      <h2>Why migrate</h2>
      <p>
        GetX is quick to start with. The cost shows up later, in a large app,
        as bugs that never appear as errors. rxget keeps the parts of GetX that
        make you productive and removes the freedoms that cause those bugs.
      </p>
      <div className="not-prose my-6 grid gap-3 sm:grid-cols-2">
        {[
          [
            "Leaks become structural, not accidental",
            "Every Rx lives in a GetxState whose onClose() is abstract, and the controller closes the state for you. A forgotten close is a missing line in one obvious place, and the lint rules flag Rx declared anywhere else.",
          ],
          [
            "One writer per piece of state",
            "The state class is private to the controller's library and exposes plain getters. A widget cannot write to state, so every change goes through a controller method you can find, log and test.",
          ],
          [
            "Lifetimes follow the widget tree",
            "GetInWidget registers a screen's controllers when it mounts and deletes exactly those when it unmounts. That replaces route-based SmartManagement, which only worked with GetX navigation.",
          ],
          [
            "A library, not a framework",
            "No routing, dialogs, HTTP, i18n or utils. You use the standard Flutter and Dart tools for those, so the rest of your stack is not tied to one package's release cycle.",
          ],
          [
            "Zero third-party dependencies",
            "rxget depends only on the Flutter SDK. Less to audit, fewer version conflicts.",
          ],
          [
            "Better failures",
            "Using a closed variable reports the line it was declared on and the line that closed it. Obx subscriptions are diffed every build, so a widget stops holding on to variables it no longer reads.",
          ],
          [
            "Tooling enforces the rules",
            "A runtime assertion, three lint rules (two with quick fixes), and a code generator that writes the state class and its onClose() for you.",
          ],
          [
            "Easier tests",
            "Logic is in controllers, state is read through getters, dependencies come from a container you fill with fakes, and Get.reset() closes everything between tests.",
          ],
        ].map(([t, d]) => (
          <div key={t} className="rounded-lg border border-border p-4">
            <p className="m-0 text-sm font-semibold text-foreground">{t}</p>
            <p className="m-0 mt-1 text-sm text-muted-foreground">{d}</p>
          </div>
        ))}
      </div>

      <h3>What stays the same</h3>
      <p>
        <code>.obs</code>, the <code>Rx</code> types, <code>Obx</code>,{" "}
        <code>GetBuilder</code> with <code>update([ids])</code>, the workers,{" "}
        <code>Get.put</code>/<code>find</code>/<code>lazyPut</code>/
        <code>delete</code>, tags, <code>permanent</code>, <code>fenix</code>,
        and <code>onInit</code>/<code>onReady</code>/<code>onClose</code>. Your
        team&apos;s GetX habits mostly carry over.
      </p>

      <h3>When not to migrate</h3>
      <Callout variant="note" title="Budget honestly">
        <p>
          If the app leans heavily on GetX routing, <code>Get.snackbar</code>{" "}
          from controllers, <code>GetConnect</code> and <code>.tr</code>, most
          of the work is replacing those, not adopting rxget. That work is worth
          doing on its own merits, but weigh it before you start. A small app
          that is not growing may not repay the effort.
        </p>
      </Callout>

      <Callout variant="warning" title="The two packages cannot share a file">
        <p>
          Both export <code>Get</code>, <code>Obx</code> and{" "}
          <code>GetxController</code>, so the imports collide. Remove
          GetX&apos;s non-state features <em>while still on GetX</em>, then
          switch the dependency.
        </p>
      </Callout>

      <h2>Step 1 — inventory</h2>
      <CodeBlock language="bash">{`# Framework features — must be replaced before switching (steps 2–4)
grep -rnE "Get\\.(to|off|offAll|back|toNamed|offNamed)|GetMaterialApp|GetPage|Get\\.arguments|Get\\.parameters" lib/
grep -rnE "Get\\.(snackbar|dialog|bottomSheet|defaultDialog)|Get\\.(context|overlayContext)" lib/
grep -rnE "GetConnect|GetSocket|Translations|\\.tr\\b|\\.trParams|Get\\.(locale|changeTheme|changeLocale|isDarkMode)" lib/
grep -rnE "Get\\.(width|height)|context\\.(width|height|isPhone|isTablet)|GetUtils|GetStorage" lib/

# Removed state APIs — rewritten during the port (steps 6–8)
grep -rnE "GetView|GetWidget|GetX<|ObxValue|Observer\\(|ValueBuilder|MixinBuilder" lib/
grep -rnE "StateMixin|\\.obx\\(|change\\(|GetStatus|RxStatus|SuperController|FullLifeCycle" lib/
grep -rnE "Get\\.putAsync|Get\\.create|Bindings|BindingsBuilder|Get\\.smartManagement" lib/
grep -rnE "\\bdebounce\\(|\\binterval\\(" lib/      # removed workers

# Ports directly
grep -rnE "Get\\.(put|find|lazyPut|delete)|\\.obs\\b|Obx\\(|GetBuilder" lib/ | wc -l`}</CodeBlock>
      <p>
        The first block is the expensive part. The second block is
        mechanical. The last count tells you how much will port unchanged.
      </p>

      <h2>Step 2 — replace routing (still on GetX)</h2>
      <CodeBlock>{`// Before
GetMaterialApp(
  getPages: [
    GetPage(name: '/profile', page: () => ProfileView(),
            binding: ProfileBinding()),
  ],
)
Get.toNamed('/profile', arguments: userId);
Get.back();

// After — go_router (or plain Navigator)
MaterialApp.router(routerConfig: router);
context.push('/profile/$userId');
context.pop();`}</CodeBlock>
      <p>
        Pass arguments through the route or the page constructor, not{" "}
        <code>Get.arguments</code>. Bindings become a{" "}
        <code>GetInWidget</code> around the page:
      </p>
      <CodeBlock>{`// Before
class ProfileBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut(() => ProfileController());
  }
}

// After
GoRoute(
  path: '/profile/:id',
  builder: (_, state) => GetInWidget(
    dependencies: [
      GetIn<ProfileController>(
        () => ProfileController(state.pathParameters['id']!),
      ),
    ],
    child: const ProfileView(),
  ),
)`}</CodeBlock>

      <h2>Step 3 — replace context-free UI (still on GetX)</h2>
      <p>
        A controller should not show UI. It exposes state, and the tree reacts
        to it with <a href="/docs/widgets/obl">Obl</a>:
      </p>
      <CodeBlock>{`// Before — from a controller
Get.snackbar('Error', message);

// After — the controller sets state…
class _CheckoutState extends GetxState {
  final _error = Rxn<String>();
  String? get error => _error.value;

  @override
  void onClose() => _error.close();
}

// …and the view acts on it, where a context exists
Obl(
  () {
    final error = controller.state.error;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  },
  child: const CheckoutForm(),
)`}</CodeBlock>
      <p>
        Dialogs that return a value, such as a confirmation, belong in the
        view: <code>await showDialog(...)</code>, then call the controller with
        the answer.
      </p>

      <h2>Step 4 — replace GetConnect, translations and utils (still on GetX)</h2>
      <CodeBlock>{`// Before
class Api extends GetConnect {
  Future<Response> user() => get('/user');
}
Text('hello'.tr);
Get.changeTheme(ThemeData.dark());

// After
final dio = Dio();                               // or package:http
final response = await dio.get('/user');
Text(AppLocalizations.of(context)!.hello);       // flutter_localizations, intl, slang
// theme: a ThemeController whose state holds ThemeMode, read by Obx around MaterialApp`}</CodeBlock>

      <h2>Step 5 — switch the dependency</h2>
      <CodeBlock language="diff" title="pubspec.yaml">{`dependencies:
-  get: ^4.6.6
+  rxget: ^2.0.0`}</CodeBlock>
      <CodeBlock language="bash">{`# macOS (BSD sed). On Linux drop the '' after -i.
grep -rl "package:get/get.dart" lib/ test/ \\
  | xargs sed -i '' "s|package:get/get.dart|package:rxget/rxget.dart|g"`}</CodeBlock>
      <p>
        The app will not compile yet. Every controller now needs a typed
        state, and the removed APIs from the inventory need rewriting. Steps 6
        to 8 fix that.
      </p>

      <h2>Step 6 — port the controllers</h2>
      <p>
        This is the only non-mechanical part. <code>GetxController</code> is
        now generic over a private <code>GetxState</code>.
      </p>
      <CodeBlock title="before (GetX)">{`class CounterController extends GetxController {
  var count = 0.obs;
  var name = ''.obs;
  bool isEditing = false;

  void increment() => count++;
  void setName(String v) => name.value = v;
  void toggleEditing() {
    isEditing = !isEditing;
    update();
  }
}`}</CodeBlock>
      <CodeBlock title="after (rxget)">{`class _CounterState extends GetxState {
  final _count = 0.obs;
  final _name = ''.obs;
  bool isEditing = false;            // plain field, rebuilt by update()

  int get count => _count.value;
  String get name => _name.value;

  @override
  void onClose() {
    _count.close();
    _name.close();
  }
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();     // a field — never a getter that builds a new one

  void increment() => state._count.value++;
  void setName(String v) => state._name.value = v;
  void toggleEditing() {
    state.isEditing = !state.isEditing;
    update();
  }
}`}</CodeBlock>
      <p>Per controller:</p>
      <ol>
        <li>
          Create <code>_XState extends GetxState</code> in the same file (or a{" "}
          <code>part</code> file) and move every field into it.
        </li>
        <li>
          Make each <code>Rx</code> <code>final</code> and private, and add a
          public getter that returns <code>.value</code>.
        </li>
        <li>
          Write <code>onClose()</code> closing every <code>Rx</code>, or let
          the <a href="/docs/codegen">generator</a> write the whole class.
        </li>
        <li>
          Change the controller to{" "}
          <code>GetxController&lt;_XState&gt;</code> and add{" "}
          <code>@override final state = _XState();</code>.
        </li>
        <li>
          Rewrite writes as <code>state._x.value = …</code>.{" "}
          <code>count++</code> on a <code>var</code> no longer applies, because
          the field is <code>final</code>.
        </li>
        <li>
          A service with no UI state that still needs{" "}
          <code>onInit</code>/<code>onClose</code> is also a{" "}
          <code>GetxController&lt;_State&gt;</code>; its state holds whatever
          status it exposes (for example, whether a socket is connected). A
          service with no lifecycle is a plain Dart class.
        </li>
      </ol>

      <Callout variant="tip" title="Let the generator do step 6">
        <p>
          For a controller with many fields, write the schema class with{" "}
          <code>@getxState</code> and let <code>rxget_generator</code> produce
          the private state, the getters and <code>onClose()</code>. Mark
          fields that GetX drove with <code>update()</code> as{" "}
          <code>@update</code>. On a large migration this is the difference
          between an afternoon and a week.
        </p>
      </Callout>

      <h3>StateMixin</h3>
      <CodeBlock>{`// Before
class UserController extends GetxController with StateMixin<User> {
  Future<void> load() async {
    change(null, status: RxStatus.loading());
    try {
      change(await repo.me(), status: RxStatus.success());
    } catch (e) {
      change(null, status: RxStatus.error('$e'));
    }
  }
}
controller.obx((user) => Text(user!.name), onLoading: const Spinner());

// After — three ordinary fields
class _UserState extends GetxState {
  final _user = Rxn<User>();
  final _loading = false.obs;
  final _error = Rxn<String>();
  User? get user => _user.value;
  bool get loading => _loading.value;
  String? get error => _error.value;
  @override
  void onClose() { _user.close(); _loading.close(); _error.close(); }
}

Obx(() {
  final s = controller.state;
  if (s.loading) return const Spinner();
  if (s.error != null) return Text(s.error!);
  return Text(s.user!.name);
})`}</CodeBlock>

      <h3>App-lifecycle controllers</h3>
      <CodeBlock>{`// Before: class AppController extends SuperController<void> { … onPaused() … }

// After
class AppController extends GetxController<_AppState> with WidgetsBindingObserver {
  @override
  final state = _AppState();

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) { /* … */ }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }
}`}</CodeBlock>

      <h3>Workers</h3>
      <p>
        <code>ever</code>, <code>everAll</code> and <code>once</code> port
        unchanged, including their timing (a microtask after the write). Keep the <code>Worker</code> handle and dispose it in{" "}
        <code>onClose()</code>. The variable now lives on the state:{" "}
        <code>ever(state._query, …)</code>.
      </p>
      <p>
        <code>debounce</code> and <code>interval</code> do not exist. Rebuild
        them on <code>ever</code> with a <code>Timer</code> the controller
        cancels in <code>onClose()</code>:
      </p>
      <CodeBlock>{`// Before (GetX)
debounce(query, _search, time: const Duration(milliseconds: 400));

// After
Timer? _debounce;
_worker = ever<String>(state._query, (q) {
  _debounce?.cancel();
  _debounce = Timer(const Duration(milliseconds: 400), () => _search(q));
});
// onClose(): _worker.dispose(); _debounce?.cancel();`}</CodeBlock>

      <h2>Step 7 — port the views</h2>
      <CodeBlock>{`// Reads: drop .value, go through state
Obx(() => Text('\${controller.count.value}'));   // before
Obx(() => Text('\${controller.state.count}'));   // after

// GetView -> StatelessWidget + Get.find (no BuildContext needed)
class ProfileView extends GetView<ProfileController> { … controller … }      // before
class ProfileView extends StatelessWidget {                                  // after
  const ProfileView({super.key});
  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ProfileController>();
    …
  }
}

// GetX<T> widget -> GetInWidget for the lifetime, Obx for the rebuild
GetX<CartController>(init: CartController(), builder: (c) => Text('\${c.total}'));  // before
GetInWidget(                                                                      // after
  dependencies: [GetIn<CartController>(() => CartController())],
  child: Obx(() => Text('\${Get.find<CartController>().state.total}')),
)

// ObxValue -> Obx over state, or a StatefulWidget for purely local UI state
ObxValue((v) => Switch(value: v.value, onChanged: v), false.obs);              // before
Obx(() => Switch(value: c.state.enabled, onChanged: c.setEnabled));          // after`}</CodeBlock>

      <h2>Step 8 — scope the dependencies</h2>
      <CodeBlock>{`// Before — registered somewhere, deleted (maybe) by route SmartManagement
Get.put(ProfileController());

// After — the lifetime is the subtree
GetInWidget(
  dependencies: [GetIn<ProfileController>(() => ProfileController())],
  child: const ProfileView(),
)

// App-lifetime services: once, in main()
void main() {
  Get.put<ApiClient>(ApiClient(), permanent: true);
  Get.lazyPut<AuthRepository>(() => AuthRepository(Get.find()), fenix: true);
  runApp(const App());
}

// Get.putAsync -> await first, then put
final prefs = await SharedPreferences.getInstance();
Get.put<SharedPreferences>(prefs, permanent: true);

// Get.create -> Get.spawn (a new instance on every find)
Get.spawn<RowController>(() => RowController());`}</CodeBlock>
      <Callout variant="warning" title="SmartManagement no longer disposes by route">
        <p>
          rxget has no routes, so nothing deletes a controller because a page
          was popped. A controller registered with a bare{" "}
          <code>Get.put</code> lives until you delete it. Put screen
          controllers in a <code>GetInWidget</code>.{" "}
          <code>Get.smartManagement</code> only remains to choose the default{" "}
          <code>fenix</code> for <code>lazyPut</code> (
          <code>keepFactory</code> means <code>fenix: true</code>).
        </p>
      </Callout>

      <h2>Step 9 — port the tests</h2>
      <ul>
        <li>
          Replace the import. Tests that reached into{" "}
          <code>controller.count.value</code> now read{" "}
          <code>controller.state.count</code>, and drive changes through
          controller methods, since state cannot be written from a test.
        </li>
        <li>
          <code>tearDown(Get.reset)</code> now closes every controller as well
          as clearing the container.
        </li>
        <li>
          Register fakes by abstract type in <code>setUp</code>, and use{" "}
          <code>Get.replace</code> to swap one that is already registered (
          <code>Get.put</code> keeps the existing instance).
        </li>
        <li>
          Navigation and snackbar tests now find real widgets in the tree,
          which is easier than mocking <code>Get</code>.
        </li>
      </ul>
      <p>
        Full patterns are in <a href="/docs/testing">Testing</a>.
      </p>

      <h2>Step 10 — turn on the lints</h2>
      <CodeBlock language="yaml" title="analysis_options.yaml">{`plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint
    diagnostics:
      avoid_rx_outside_getx_state: false   # remove once every Rx lives in a state`}</CodeBlock>
      <p>
        Needs Dart 3.10+. See <a href="/docs/lint">Lint Rules</a>.
      </p>

      <h2>API mapping</h2>
      <h3>Ports unchanged</h3>
      <MappingTable
        rows={[
          [".obs, Rx<T>, Rxn<T>, RxInt, RxList, RxMap, RxSet…", "Identical. Declare them in a private GetxState."],
          ["Obx", "Identical."],
          ["GetBuilder, update([ids])", "Identical."],
          ["ever, everAll, once", "Identical (same API, same microtask timing)."],
          ["Get.put / find / lazyPut / delete / deleteAll", "Identical. Get.reset() also closes controllers."],
          ["Get.replace / lazyReplace / isRegistered / putOrFind / findOrNull", "Identical."],
          ["tag, permanent, fenix", "Identical."],
          ["onInit / onReady / onClose", "Identical. onReady is skipped if closed before the first frame."],
        ]}
      />
      <h3>Changed or removed</h3>
      <MappingTable
        rows={[
          ["class C extends GetxController", "GetxController<_State> with a private GetxState"],
          ["Bindings, BindingsBuilder, GetPage(binding:)", "GetInWidget + GetIn<T>"],
          ["Get.putAsync", "await the value, then Get.put"],
          ["Get.create", "Get.spawn"],
          ["RxController", "GetxController<_State> (services included)"],
          ["SmartManagement route disposal", "GetInWidget scope (no route awareness)"],
          ["GetView<T>, GetWidget<T>", "StatelessWidget + Get.find<T>()"],
          ["GetX<T> widget", "GetInWidget + Obx"],
          ["ObxValue, Observer", "Obx"],
          ["MixinBuilder", "GetBuilder wrapping an Obx"],
          ["ValueBuilder", "StatefulWidget + setState"],
          ["StateMixin, RxStatus, GetStatus, .obx()", "loading / error / data fields + Obx"],
          ["debounce, interval", "ever + a Timer cancelled in onClose() (see Workers)"],
          ["SuperController, FullLifeCycleController", "GetxController<_S> with WidgetsBindingObserver"],
          ["GetTickerProviderStateMixin", "Flutter's TickerProviderStateMixin on a State"],
          ["GetMaterialApp, Get.to, Get.back, Get.arguments", "MaterialApp + Navigator or go_router"],
          ["Get.snackbar, Get.dialog, Get.bottomSheet", "Obl + ScaffoldMessenger / showDialog / showModalBottomSheet"],
          ["GetConnect, GetSocket", "dio, http, web_socket_channel"],
          ["Translations, .tr, Get.locale", "flutter_localizations, intl, slang"],
          ["Get.changeTheme, Get.isDarkMode", "a ThemeController + Obx around MaterialApp"],
          ["context.width, GetUtils, GetStorage", "MediaQuery, your own helpers, shared_preferences"],
        ]}
      />

      <h2>Errors you will see while porting</h2>
      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <thead>
            <tr className="border-b border-border text-left">
              <th className="py-2 pr-4 font-semibold">Error</th>
              <th className="py-2 font-semibold">Fix</th>
            </tr>
          </thead>
          <tbody className="text-muted-foreground">
            {[
              ["Assertion: State class for X must be private (start with \"_\")", "A bare 'extends GetxController' compiles but fails at runtime. Add a private _XState and extend GetxController<_XState>."],
              ["Undefined name 'GetView' / 'GetMaterialApp' / 'Bindings'", "A removed API. See the mapping table above."],
              ["The getter 'value' isn't defined for 'int'", "The view reads state.count (an int), not .value."],
              ["Can't assign to the final variable '_count'", "Write state._count.value = …, not _count = …."],
              ["ObxError", "The Obx builder reads no reactive value. Move the read inside the closure."],
              ['"X" not found. Register it first with "Get.put<X>(...)", …', "The controller lost its Binding. Wrap the page in a GetInWidget."],
              ["Ambiguous import: 'Get' / 'Obx'", "A file still imports package:get. Remove it."],
            ].map(([a, b]) => (
              <tr key={a} className="border-b border-border/50 align-top">
                <td className="py-2 pr-4 font-mono text-xs text-foreground">{a}</td>
                <td className="py-2">{b}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <h2>Migrating incrementally</h2>
      <p>
        Because the packages collide on names, migrate in stages with a hard
        boundary, not file by file:
      </p>
      <ol>
        <li>On GetX: replace routing across the whole app in one change.</li>
        <li>On GetX: replace context-free UI, GetConnect, translations and utils.</li>
        <li>Switch the dependency and imports; fix compile errors feature by feature.</li>
        <li>Move screen controllers into <code>GetInWidget</code> scopes.</li>
        <li>Port the tests, then enable the lints and remove the overrides.</li>
      </ol>

      <h2>Checklist</h2>
      <ul>
        <li>
          <code>grep -rn &quot;package:get/&quot; lib test</code> returns
          nothing.
        </li>
        <li>No GetX routing, snackbar, GetConnect or <code>.tr</code> calls remain.</li>
        <li>
          Every controller extends <code>GetxController&lt;_State&gt;</code>.
        </li>
        <li>Every Rx is private, in a GetxState, and closed in its onClose().</li>
        <li>Every screen controller is scoped by a GetInWidget.</li>
        <li>App-lifetime services are registered once in main().</li>
        <li><code>flutter analyze</code> is clean with rxget_lint enabled.</li>
        <li><code>flutter test</code> passes, with <code>tearDown(Get.reset)</code>.</li>
      </ul>

      <PageNav
        prev={{ title: "vs MobX", href: "/docs/compare/mobx" }}
        next={{ title: "Breaking Changes", href: "/docs/breaking-changes" }}
      />
    </>
  );
}
