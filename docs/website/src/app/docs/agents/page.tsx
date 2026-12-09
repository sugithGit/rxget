import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Guide for AI Agents — rxget",
  description:
    "Rules, templates and verification steps for AI coding agents writing rxget code: file layout, the state/controller/view/test templates, decision tables, forbidden GetX APIs, and the mistakes agents most often make.",
};

function Rule({ n, title, children }: { n: number; title: string; children: React.ReactNode }) {
  return (
    <div className="not-prose my-3 rounded-lg border border-border p-4">
      <p className="m-0 text-sm font-semibold text-foreground">
        <span className="mr-2 font-mono text-primary">R{n}</span>
        {title}
      </p>
      <div className="mt-1 text-sm text-muted-foreground [&>p]:m-0">{children}</div>
    </div>
  );
}

function T({ rows, head }: { head: string[]; rows: string[][] }) {
  return (
    <div className="not-prose my-6 overflow-x-auto">
      <table className="w-full border-collapse text-sm">
        <thead>
          <tr className="border-b border-border text-left">
            {head.map((h) => (
              <th key={h} className="py-2 pr-4 font-semibold">
                {h}
              </th>
            ))}
          </tr>
        </thead>
        <tbody className="text-muted-foreground">
          {rows.map((r) => (
            <tr key={r[0]} className="border-b border-border/50 align-top">
              {r.map((c, i) => (
                <td
                  key={i}
                  className={i === 0 ? "py-2 pr-4 font-mono text-xs text-foreground" : "py-2 pr-4"}
                >
                  {c}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export default function AgentsPage() {
  return (
    <>
      <h1>Guide for AI Agents</h1>
      <p className="lead">
        This page is written for coding agents such as Claude Code, Cursor and
        Copilot, and for the people who configure them. It states the rules as
        rules, gives one template per file, and says how to check the result.
        If you are an agent working in an rxget codebase, follow this page over
        anything you remember about GetX.
      </p>

      <Callout variant="danger" title="rxget is not GetX">
        <p>
          Most training data about <code>Get.*</code> is GetX. rxget shares
          names with it but has a narrower API and stricter rules. Code that
          compiles under GetX often fails to compile here, or trips a runtime
          assertion. Never assume a GetX API exists. Check the{" "}
          <a href="/docs/api-reference">API reference</a> or the package source.
        </p>
      </Callout>

      <h2>Machine-readable entry points</h2>
      <ul>
        <li>
          <code>AGENTS.md</code> at the repository root: repo layout, commands
          and the rules below in short form.
        </li>
        <li>
          <code>packages/rxget/documentation/en_US/agents.md</code>: the full
          version of this page, shipped with the package.
        </li>
        <li>
          <a href="/llms.txt">
            <code>/llms.txt</code>
          </a>
          : an index of this site for LLM tools.
        </li>
      </ul>
      <p>
        To point your own agent at these rules, add one line to your
        project&apos;s <code>AGENTS.md</code> or <code>CLAUDE.md</code>:
      </p>
      <CodeBlock language="markdown" title="AGENTS.md (your app)">{`## State management
This app uses rxget (not GetX). Follow
https://github.com/sugithGit/rxget/blob/master/packages/rxget/documentation/en_US/agents.md
exactly: private GetxState per controller, Rx fields private, onClose closes every Rx,
GetInWidget for scoping, no GetX routing/snackbar/GetView APIs.`}</CodeBlock>

      <h2>The hard rules</h2>
      <p>
        Breaking any of these produces a compile error, a debug assertion, a
        lint warning or a memory leak.
      </p>

      <Rule n={0} title="Generate state; never write it by hand">
        <p>
          Write each state as a <code>@getxState</code> schema class and run{" "}
          <code>dart run build_runner build -d</code>. Do not hand-write a{" "}
          <code>GetxState</code>, its getters or its <code>onClose()</code>,
          and never edit <code>*.g.dart</code>. If the project lacks{" "}
          <code>rxget_annotation</code> and <code>rxget_generator</code>, add
          them (see <a href="/docs/codegen">Code Generation</a>) rather than
          writing boilerplate. Hand-write only what the generator cannot
          produce (a custom <code>Rx</code> subtype, a{" "}
          <code>debugLabel</code>) and add a comment saying why. Rules 1 to 3
          below describe what the generator guarantees, and still apply when
          you hand-write.
        </p>
        <p>
          <strong>Why it is rule 0:</strong> rxget prevents GetX&apos;s leaks
          only if every <code>Rx</code> is closed. The compiler checks that{" "}
          <code>onClose()</code> exists, not what it closes, and no lint rule
          checks its body — so a hand-written state that misses one field leaks
          it exactly as GetX would. A generated <code>onClose()</code> cannot
          miss one. Also check that <code>analysis_options.yaml</code> enables
          the <code>rxget_lint</code> plugin, which flags <code>Rx</code> fields
          outside a <code>GetxState</code>; if it does not, ask the user to add
          it (it needs a path to their rxget checkout).
        </p>
      </Rule>
      <Rule n={1} title="Every reactive variable lives in a private GetxState">
        <p>
          Declare <code>.obs</code> and <code>Rx*</code> only as fields of a
          class that extends <code>GetxState</code> and whose name starts with{" "}
          <code>_</code>. Do not declare them in controllers, services, widgets
          or at the top level.
        </p>
      </Rule>
      <Rule n={2} title="Rx fields are private; expose plain getters">
        <p>
          <code>final _count = 0.obs;</code> with{" "}
          <code>int get count =&gt; _count.value;</code>. Views read{" "}
          <code>state.count</code>, never <code>.value</code>.
        </p>
      </Rule>
      <Rule n={3} title="onClose() closes every Rx in the state">
        <p>
          <code>GetxState.onClose()</code> is abstract. Close each{" "}
          <code>Rx</code> exactly once. Do not close them anywhere else. The
          controller&apos;s <code>onClose()</code> calls{" "}
          <code>state.onClose()</code> automatically.
        </p>
      </Rule>
      <Rule n={4} title="The controller is GetxController<_State> and the only writer">
        <p>
          Override <code>state</code> with a <code>final</code> field, never a
          getter that builds a new state. Writes happen only inside controller
          methods, through the generated setter (<code>state.count++</code>) or
          the private field (<code>state._count.value++</code>). Views never
          assign. The state class and the controller
          must be in the same library, either the same file or joined with{" "}
          <code>part</code>.
        </p>
      </Rule>
      <Rule n={5} title="Scope with GetInWidget">
        <p>
          A screen&apos;s controller is registered by a{" "}
          <code>GetInWidget</code> around that screen, with{" "}
          <code>GetIn&lt;T&gt;(() =&gt; T())</code>. Always write the type
          argument. Use global <code>Get.put(..., permanent: true)</code> only
          for app-lifetime services.
        </p>
      </Rule>
      <Rule n={6} title="Every Obx reads a reactive value inside its builder">
        <p>
          Read the getter inside the closure. If you read it outside and pass
          the value in, nothing is tracked and <code>ObxError</code> is thrown.
        </p>
      </Rule>
      <Rule n={7} title="Use only APIs that exist in rxget">
        <p>See the forbidden list below.</p>
      </Rule>
      <Rule n={8} title="Every change ships with tests and passes analysis">
        <p>
          See <a href="#verify">Verify before you finish</a>.
        </p>
      </Rule>

      <h2>File layout</h2>
      <CodeBlock language="text">{`lib/features/profile/
  profile_controller.dart     # controller + (part) state
  profile_state.dart          # part of profile_controller.dart — the private _ProfileState
  profile_page.dart           # GetInWidget that scopes the controller
  profile_view.dart           # StatelessWidget: Get.find + Obx / GetBuilder
test/features/profile/
  profile_controller_test.dart
  profile_page_test.dart`}</CodeBlock>

      <h2>Templates</h2>

      <h3>State (generated — the default)</h3>
      <p>
        Always start here. The generator writes the private class, the{" "}
        <code>Rx</code> fields, getters, setters and <code>onClose()</code>,
        so nothing can be forgotten.
      </p>
      <CodeBlock title="profile_state.dart">{`part of 'profile_controller.dart';

@getxState
class ProfileState {
  ProfileState({this.user, this.loading = false, this.error, this.tags = const []});

  User? user;            // -> Rxn<User>
  bool loading;          // -> Rx<bool>
  String? error;         // -> Rxn<String>
  List<String> tags;     // -> RxList<String> (const default: replace, don't mutate)
}`}</CodeBlock>
      <CodeBlock language="bash">{`dart run build_runner build --delete-conflicting-outputs`}</CodeBlock>
      <p>
        The controller file then declares{" "}
        <code>part &apos;profile_controller.g.dart&apos;;</code> and{" "}
        <code>part &apos;profile_state.dart&apos;;</code>, and uses the
        generated <code>_ProfileState</code>. Never edit{" "}
        <code>*.g.dart</code> by hand. Getters in the schema are ignored, so
        put derived values in an extension on the generated class, in the
        controller library:
      </p>
      <CodeBlock>{`extension ProfileDerived on _ProfileState {
  bool get hasTags => tags.isNotEmpty;
}`}</CodeBlock>

      <h3>State (hand-written — only when generation cannot express it)</h3>
      <p>
        For reference, this is what the generator produces. Write it by hand
        only for the exceptions in rule 0.
      </p>
      <CodeBlock title="profile_state.dart">{`part of 'profile_controller.dart';

class _ProfileState extends GetxState {
  final _user = Rxn<User>();
  final _loading = false.obs;
  final _error = Rxn<String>();
  final _tags = <String>[].obs;     // growable — never RxList<String>() with no argument

  User? get user => _user.value;
  bool get loading => _loading.value;
  String? get error => _error.value;
  List<String> get tags => _tags;

  @override
  void onClose() {
    _user.close();
    _loading.close();
    _error.close();
    _tags.close();
  }
}`}</CodeBlock>

      <h3>Controller</h3>
      <CodeBlock title="profile_controller.dart">{`import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

import '../../data/user_repository.dart';

part 'profile_controller.g.dart';   // generated _ProfileState
part 'profile_state.dart';          // the @getxState schema

class ProfileController extends GetxController<_ProfileState> {
  ProfileController(this._repo);

  final UserRepository _repo;

  @override
  final state = _ProfileState();

  @override
  void onReady() {
    super.onReady();
    load();
  }

  Future<void> load() async {
    state.loading = true;              // generated setters; hand-written state: state._loading.value = true
    state.error = null;
    try {
      state.user = await _repo.fetchMe();
    } catch (e) {
      state.error = '$e';
    } finally {
      state.loading = false;
    }
  }
}`}</CodeBlock>

      <h3>Page (scope)</h3>
      <CodeBlock title="profile_page.dart">{`class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetInWidget(
      dependencies: [
        GetIn<ProfileController>(
          () => ProfileController(Get.find<UserRepository>()),
        ),
      ],
      child: const ProfileView(),
    );
  }
}`}</CodeBlock>

      <h3>View</h3>
      <CodeBlock title="profile_view.dart">{`class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<ProfileController>();
    return Scaffold(
      body: Obx(() {
        if (c.state.loading) return const Center(child: CircularProgressIndicator());
        if (c.state.error != null) return Center(child: Text(c.state.error!));
        return Text(c.state.user?.name ?? '');
      }),
      floatingActionButton: FloatingActionButton(
        onPressed: c.load,
        child: const Icon(Icons.refresh),
      ),
    );
  }
}`}</CodeBlock>

      <h3>Test</h3>
      <CodeBlock title="profile_controller_test.dart">{`void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  test('load sets the user', () async {
    final c = Get.put(ProfileController(FakeUserRepository(user: alice)));
    await c.load();
    expect(c.state.user, alice);
    expect(c.state.loading, isFalse);
  });

  testWidgets('page owns the controller lifetime', (tester) async {
    Get.put<UserRepository>(FakeUserRepository(user: alice));
    await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
    await tester.pump();                       // onReady -> load -> rebuild
    expect(find.text('Alice'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    expect(Get.isRegistered<ProfileController>(), isFalse);
  });
}`}</CodeBlock>
      <p>
        Full patterns are in <a href="/docs/testing">Testing</a>.
      </p>

      <h2>Decision tables</h2>
      <h3>Which widget</h3>
      <T
        head={["Need", "Use", "Not"]}
        rows={[
          ["Rebuild when a value changes", "Obx(() => …)", "StreamBuilder, setState"],
          ["Many plain fields change together", "plain field on state + update() + GetBuilder<C>", "an Rx for each field"],
          ["Rebuild one region of a GetBuilder screen", "update(['id']) + GetBuilder(id: 'id')", "splitting into controllers"],
          ["Side effect on change, needing context (snackbar, navigation)", "Obl(() { … }, child: …)", "Get.snackbar, effects inside Obx"],
          ["Side effect on change, no context (save, analytics)", "ever in onInit (+ a Timer for debounce), both disposed in onClose", "Obl"],
          ["Provide a controller to a screen", "GetInWidget + GetIn<T>", "Get.put in build()"],
          ["Provide a controller in a HookWidget", "useGetIn(GetIn<T>(…))", "Get.put in build()"],
        ]}
      />
      <h3>Which registration</h3>
      <T
        head={["Lifetime", "Use"]}
        rows={[
          ["One screen or subtree", "GetInWidget + GetIn<T>(() => T()) (lazy by default)"],
          ["Must exist before first frame of the subtree", "GetIn<T>(() => T(), lazy: false)"],
          ["Whole app (API client, auth, storage)", "Get.put<T>(T(), permanent: true) in main()"],
          ["Whole app, built on first use", "Get.lazyPut<T>(() => T(), fenix: true)"],
          ["Several instances of one type", "tag: 'id' on GetIn / put / find"],
          ["A new instance on every find", "Get.spawn<T>(() => T())"],
          ["Swap an implementation (tests)", "Get.replace<T>(fake)"],
        ]}
      />

      <h2>Forbidden APIs</h2>
      <p>
        These are GetX APIs. They do <strong>not</strong> exist in rxget. Do
        not generate them, and do not add <code>package:get</code> to make
        them compile.
      </p>
      <T
        head={["Do not write", "Write instead"]}
        rows={[
          ["GetMaterialApp, Get.to, Get.off, Get.back, GetPage", "MaterialApp + Navigator or go_router"],
          ["Bindings, BindingsBuilder", "GetInWidget"],
          ["Get.snackbar, Get.dialog, Get.bottomSheet", "Obl + ScaffoldMessenger / showDialog"],
          ["RxController", "GetxController<_State> (services included)"],
          ["GetView<T>, GetWidget<T>", "StatelessWidget + Get.find<T>()"],
          ["GetX<T>(builder: …)", "GetInWidget + Obx"],
          ["ObxValue, Observer, ValueBuilder, MixinBuilder", "Obx, or StatefulWidget for local UI state"],
          ["StateMixin, change(), .obx(), GetStatus", "loading / error / data fields on the state"],
          ["Get.putAsync", "await the value, then Get.put"],
          ["Get.create", "Get.spawn"],
          ["debounce(…), interval(…), Debouncer", "ever + a Timer the controller cancels in onClose()"],
          ["GetConnect, GetSocket", "http / dio"],
          ["'key'.tr, Translations, Get.locale", "flutter_localizations / intl"],
          ["Get.width, context.isPhone, GetUtils", "MediaQuery, your own helpers"],
          ["SuperController, FullLifeCycleController", "GetxController<_S> with WidgetsBindingObserver"],
          ["class C extends GetxController { var x = 0.obs; }", "the State + Controller templates above"],
        ]}
      />

      <h2>Mistakes agents make</h2>
      <T
        head={["Mistake", "Why it breaks", "Correct form"]}
        rows={[
          ["class CounterState extends GetxState", "Debug assertion: state class must be private; lint getx_state_must_be_private.", "class _CounterState extends GetxState"],
          ["final count = 0.obs; inside a state", "Lint avoid_public_rx_declaration; views couple to Rx and can write.", "final _count = 0.obs; int get count => _count.value;"],
          [".obs field on the controller", "Nothing closes it: leak. Lint avoid_rx_outside_getx_state.", "Move it into the state."],
          ["_State get state => _State();", "A brand-new state on every access: writes vanish, nothing rebuilds.", "@override final state = _State();"],
          ["extends GetxController (no type arg)", "Resolves to GetxController<GetxState>: the private-state assertion fails.", "extends GetxController<_State>"],
          ["Obx(() => widgetBuiltOutside)", "No reactive read inside the builder: ObxError.", "Read state getters inside the closure."],
          ["Get.put(Controller()) inside build()", "Runs on every rebuild; the instance is never scoped or disposed.", "GetInWidget around the screen."],
          ["GetIn(() => C()) in a List<GetIn>", "Infers GetIn<dynamic>: assertion.", "GetIn<C>(() => C()), list typed List<GetInBase>."],
          ["Changing GetInWidget.dependencies on rebuild", "Debug assertion: dependencies are registered once.", "Keep them stable; use a new Key to swap."],
          ["RxList<int>() then .add(1)", "Wraps a const empty list: add throws.", "<int>[].obs or RxList<int>([])"],
          ["Closing an Rx in a widget or the controller", "Double close, or use-after-close in an Obx.", "Close only in GetxState.onClose()."],
          ["Mutating a field of a model inside Rx<Model> silently", "Value is the same object: no notify.", "rx.update((m) => m!..field = x) or assign a new instance."],
          ["Hand-writing a GetxState with getters and onClose()", "Boilerplate is where a missed close or a public Rx slips in.", "A @getxState schema + build_runner."],
          ["Editing *.g.dart", "Overwritten on next build.", "Edit the schema class and re-run build_runner."],
          ["Getters written in the @getxState schema", "The generator ignores them; they never reach _State.", "extension XDerived on _XState { … } in the controller library."],
          ["state.count = 1 from a widget", "Generated setters are public, but views must only read.", "Call a controller method."],
          ["Asserting right after a write in a widget test", "Rebuild is scheduled, not immediate.", "await tester.pump() first."],
          ["Asserting an ever/once callback right after the write", "Workers deliver in a microtask after the write: the assertion runs first.", "await Future<void>.delayed(Duration.zero) (or pump / elapse) before asserting."],
        ]}
      />

      <h2 id="verify">Verify before you finish</h2>
      <p>
        Run these and fix everything they report before you call the task
        done:
      </p>
      <CodeBlock language="bash">{`dart run build_runner build --delete-conflicting-outputs   # if the project uses rxget_generator
dart format .
flutter analyze            # with rxget_lint enabled, rule violations show up here
flutter test`}</CodeBlock>
      <p>Then check the diff yourself:</p>
      <ul>
        <li>
          <code>grep -rn &quot;package:get/&quot; lib test</code> returns
          nothing.
        </li>
        <li>
          Every new state is a <code>@getxState</code> schema with its{" "}
          <code>.g.dart</code> regenerated. Any hand-written{" "}
          <code>GetxState</code> has a comment saying why, and closes every{" "}
          <code>Rx</code> in its <code>onClose()</code>.
        </li>
        <li>
          Every new controller is scoped by a <code>GetInWidget</code> or is a
          deliberate <code>permanent</code> app service.
        </li>
        <li>
          Every new controller method has a unit test, and every new screen has
          a widget test that unmounts it and asserts the controller is gone.
        </li>
        <li>
          Workers created in <code>onInit</code> are disposed in{" "}
          <code>onClose</code>.
        </li>
      </ul>

      <h2>When migrating GetX code</h2>
      <p>
        Follow <a href="/docs/migration">Migrating from GetX</a> in order.
        Never port controllers before routing and snackbars are gone, and never
        leave <code>package:get</code> and <code>package:rxget</code> imported
        in the same file. Port one feature per change, with its tests, and run
        the verification steps after each one.
      </p>

      <PageNav
        prev={{ title: "Breaking Changes", href: "/docs/breaking-changes" }}
        next={{ title: "API Reference", href: "/docs/api-reference" }}
      />
    </>
  );
}
