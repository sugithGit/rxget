import { CodeBlock } from "@/components/docs/CodeBlock";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Cheat Sheet — rxget",
  description: "Every rxget API on one page, grouped by task.",
};

export default function CheatSheetPage() {
  return (
    <>
      <h1>Cheat Sheet</h1>
      <p className="lead">Everything on one page, grouped by what you are doing.</p>

      <h2>A controller</h2>

      <CodeBlock>{`part 'counter_controller.g.dart';   // dart run build_runner build -d

@getxState                          // generates _CounterState + its onClose()
class CounterState {
  CounterState({this.count = 0, this.isEditing = false});
  int count;                        // → private Rx<int>, closed for you
  @update
  bool isEditing;                   // plain field, use update()
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++;
  void toggle() { state.isEditing = !state.isEditing; update(); }
}`}</CodeBlock>

      <h2>Reactive values</h2>

      <CodeBlock>{`final _i = 0.obs;            // RxInt          final _n = RxnInt();
final _d = 0.0.obs;          // RxDouble       final _nd = RxnDouble();
final _s = ''.obs;           // RxString       final _ns = RxnString();
final _b = false.obs;        // RxBool         final _nb = RxnBool();
final _l = <int>[].obs;      // RxList<int>
final _m = <String, int>{}.obs;  // RxMap
final _e = <int>{}.obs;      // RxSet
final _o = Rx<User>(user);   // Rx<User>       final _no = Rxn<User>();

_i.value;  _i.value = 5;  _i.value++;
_i(7);     _i();          _i.string
_i.refresh();             _i.trigger(7);
_i.close();               _i.isDisposed
_i.listenersLength        _i.debugLabel = 'name';`}</CodeBlock>

      <h2>Collections</h2>

      <CodeBlock>{`_l.add(x);        _l.addAll(xs);      _l.remove(x);
_l.removeWhere(f); _l.insert(0, x);   _l.clear();   _l.sort();
_l.addIf(cond, x); _l.addAllIf(cond, xs);  _l.addNonNull(x);
_l.assign(x);      _l.assignAll(xs);`}</CodeBlock>

      <h2>Widgets — all four of them</h2>

      <CodeBlock>{`Obx(() => Text('\${c.state.count}'));            // reactive rebuild

Obl(() { if (c.state.done) go(); },            // side effect, no rebuild
    child: const Form());

GetBuilder<C>(builder: (c) => Text('\${c.state.count}'));
GetBuilder<C>(id: 'header', builder: (c) => Text(c.state.title));
GetBuilder<C>(init: C(), filter: (c) => c.state.count, builder: ...);

GetInWidget(                                   // scoped injection
  dependencies: [GetIn<C>(() => C())],
  child: const View(),
);

// The controller: Get.find needs no BuildContext
Obx(() => Text('\${Get.find<C>().state.count}'));`}</CodeBlock>

      <h2>Dependency injection</h2>

      <CodeBlock>{`Get.put(C());                         Get.put(C(), permanent: true);
Get.lazyPut(() => C());               Get.lazyPut(() => C(), fenix: true);
Get.spawn(() => C());                 Get.putOrFind(() => C());

Get.find<C>();                        Get.find<C>(tag: 't');
Get<C>();                             Get.findOrNull<C>();
Get.isRegistered<C>();                Get.isPrepared<C>();
Get.getInstanceInfo<C>();             Get.markAsDirty<C>();

Get.delete<C>();                      Get.delete<C>(force: true);
Get.deleteAll();                      Get.reset();   // closes all, clears
Get.reload<C>();                      Get.reloadAll();
Get.replace<C>(MockC());              Get.lazyReplace<C>(() => MockC());

Get.smartManagement = SmartManagement.keepFactory;
Get.isLogEnable = false;`}</CodeBlock>

      <h2>Scoped injection</h2>

      <CodeBlock>{`GetInWidget(
  dependencies: [
    GetIn<Api>(() => Api(), lazy: false),
    GetIn<C>(() => C(Get.find<Api>())),
    GetIn<L>(() => L(), tag: 'inbox'),
  ],
  child: const View(),
)

// hooks
final c = useGetIn(GetIn<C>(() => C()));`}</CodeBlock>

      <h2>Workers</h2>

      <CodeBlock>{`final w1 = ever(_rx, (v) => ...);
final w2 = everAll([_a, _b], (v) => ...);
final w3 = once(_rx, (v) => ...);
// debounce / throttle: ever + a Timer you cancel in onClose (see Workers)

w1.dispose();                      // or w1()
Workers([w1, w2, w3]).dispose();

// shared options
ever(_rx, cb, condition: () => enabled, onError: ..., onDone: ...);`}</CodeBlock>

      <h2>Lifecycle</h2>

      <CodeBlock>{`@override void onInit()  { super.onInit();  /* wire up */ }
@override void onReady() { super.onReady(); /* needs a built tree */ }
@override void onClose() { /* cancel */ super.onClose(); }

controller.initialized;   controller.isClosed;`}</CodeBlock>

      <h2>Loading and errors</h2>

      <CodeBlock>{`// No status union — plain reactive fields
class _UserState extends GetxState {
  final _user = Rxn<User>();
  final _isLoading = false.obs;
  final _error = Rxn<String>();

  User? get user => _user.value;
  bool get isLoading => _isLoading.value;
  String? get error => _error.value;

  @override
  void onClose() {
    _user.close();
    _isLoading.close();
    _error.close();
  }
}

Future<void> load() async {
  state._isLoading.value = true;
  state._error.value = null;
  try {
    state._user.value = await api.user();
  } catch (e) {
    state._error.value = '$e';
  } finally {
    state._isLoading.value = false;
  }
}

// in the view
Obx(() {
  if (c.state.isLoading) return const Spinner();
  if (c.state.error != null) return Text(c.state.error!);
  return Profile(user: c.state.user!);
});`}</CodeBlock>

      <h2>Controller base class</h2>

      <CodeBlock>{`GetxController<_State>       // the only controller: state + update() + lifecycle

with WidgetsBindingObserver    // app foreground / background`}</CodeBlock>

      <h2>Code generation</h2>

      <CodeBlock>{`part 'x.g.dart';

@getxState
class CounterState {
  CounterState({this.count = 0, this.subtitle, this.isDirty = false});
  int count;              // → Rx<int>
  String? subtitle;       // → Rxn<String>
  @update bool isDirty;   // → plain field (defaults come from the constructor)
}`}</CodeBlock>

      <CodeBlock language="bash">{`dart run build_runner build --delete-conflicting-outputs
dart run build_runner watch --delete-conflicting-outputs`}</CodeBlock>

      <h2>Testing</h2>

      <CodeBlock>{`setUp(() => Get.put<Api>(FakeApi()));        // fakes by abstract type
tearDown(Get.reset);                          // closes every controller, clears

final c = Get.put(CounterController());       // onInit runs now; onReady needs a frame
c.increment();
expect(c.state.count, 1);                     // read state; write via methods

await Future<void>.delayed(Duration.zero);    // let ever / once deliver
await tester.pump();                          // let Obx / GetBuilder rebuild
Get.delete<C>();                              // cancel the controller's timers in-test
await tester.pumpWidget(const SizedBox());    // unmount a GetInWidget scope`}</CodeBlock>

      <p>
        More in <a href="/docs/testing">Testing</a>. Agents: see the{" "}
        <a href="/docs/agents">Guide for AI Agents</a>.
      </p>

      <h2>Debugging</h2>

      <CodeBlock>{`RxLifecycleDebug.captureStackTraces = false;   // off for benchmarks
RxLifecycleDebug.stackFrameCount = 16;

final _a = 8.obs..debugLabel = 'CounterState.a';

_rx.listenersLength;   _rx.isDisposed;
Get.getInstanceInfo<C>();`}</CodeBlock>

      <PageNav
        prev={{ title: "Counter App", href: "/docs/counter-app" }}
        next={{ title: "Design Principles", href: "/docs/philosophy" }}
      />
    </>
  );
}
