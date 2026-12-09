import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Lint Rules — rxget",
  description:
    "rxget_lint: getx_state_must_be_private, avoid_public_rx_declaration and avoid_rx_outside_getx_state — what each catches and how to configure them.",
};

export default function LintPage() {
  return (
    <>
      <h1>Lint Rules</h1>
      <p className="lead">
        <code>rxget_lint</code> is an analyzer plugin that enforces rxget&apos;s
        architecture rules in the editor. Three rules, two with quick fixes.
      </p>

      <h2>Setup</h2>
      <p>
        <code>rxget_lint</code> is an analyzer plugin of the kind introduced in{" "}
        <strong>Dart 3.10</strong>. It is not published on pub.dev yet, so
        clone the rxget repository and point <code>analysis_options.yaml</code>{" "}
        at the package folder. Plugins are configured only there; do not add{" "}
        <code>rxget_lint</code> to <code>pubspec.yaml</code>.
      </p>

      <CodeBlock language="yaml" title="analysis_options.yaml">{`plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint`}</CodeBlock>

      <p>
        Restart the analysis server after adding the plugin, or after any
        change to the <code>plugins</code> section. In VS Code:{" "}
        <em>Dart: Restart Analysis Server</em>. The rules also run in{" "}
        <code>dart analyze</code> and <code>flutter analyze</code>, so CI
        enforces them too.
      </p>

      <h2>getx_state_must_be_private</h2>
      <p>
        A class extending <code>GetxState</code> must be private. This mirrors
        the runtime assertion in <code>GetxController</code>, but reports at
        analysis time instead of on first run.
      </p>

      <CodeBlock>{`// LINT: Classes extending GetxState must be private (prefixed with "_").
class CounterState extends GetxState {
  final _count = 0.obs;

  @override
  void onClose() => _count.close();
}

// OK
class _CounterState extends GetxState {
  final _count = 0.obs;

  @override
  void onClose() => _count.close();
}`}</CodeBlock>

      <Callout variant="tip" title="Quick fix">
        <p>
          The rule registers <code>MakeGetxStatePrivate</code>, so the editor
          offers to add the leading underscore to the class name. The fix
          renames the class and every reference to it in the same library,
          part files included (such as the controller&rsquo;s{" "}
          <code>GetxController&lt;…&gt;</code> type argument).
        </p>
      </Callout>

      <p>
        <strong>Why:</strong> a public state class can be imported by a view,
        which can then construct or mutate state without going through the
        controller.
      </p>

      <h2>avoid_public_rx_declaration</h2>
      <p>
        Inside a <code>GetxState</code>, every <code>Rx</code> field must be
        private. This rule ships a quick fix that renames the field.
      </p>

      <CodeBlock>{`class _CounterState extends GetxState {
  // LINT: Rx variables must be declared as private inside GetxState.
  final count = 0.obs;
  final name = Rx<String>('');

  @override
  void onClose() {
    count.close();
    name.close();
  }
}

// OK — private field, public getter
class _CounterState extends GetxState {
  final _count = 0.obs;
  final _name = Rx<String>('');

  int get count => _count.value;
  String get name => _name.value;

  @override
  void onClose() {
    _count.close();
    _name.close();
  }
}`}</CodeBlock>

      <p>
        <strong>Why:</strong> a public <code>Rx</code> lets a widget write to
        state the controller is supposed to own, and couples the widget to the
        reactive type. With a getter, swapping <code>_count</code> for a
        computed value touches no widget.
      </p>

      <Callout variant="tip" title="Quick fix">
        <p>
          The rule registers <code>MakeRxVariablePrivate</code>, so the editor
          offers &ldquo;Make Rx variable private&rdquo; on the diagnostic. It
          renames the field and its uses in the same library; code in other
          libraries needs the public getter you add next.
        </p>
      </Callout>

      <h2>avoid_rx_outside_getx_state</h2>
      <p>
        Reactive variables should be declared inside a <code>GetxState</code>{" "}
        subclass, where <code>onClose()</code> gives them a disposal path. This
        rule reports as a warning by default.
      </p>

      <CodeBlock>{`// LINT: Rx variables should only be declared inside a GetxState subclass.
class ProfileController extends GetxController<_ProfileState> {
  final scrollOffset = 0.0.obs;    // nothing closes this
}

class SomeService {
  final cache = <String, User>{}.obs;   // nor this
}

// OK
class _ProfileState extends GetxState {
  final _scrollOffset = 0.0.obs;

  double get scrollOffset => _scrollOffset.value;

  @override
  void onClose() => _scrollOffset.close();
}`}</CodeBlock>

      <p>
        <strong>Why:</strong> this is the most common leak in GetX code — a
        reactive variable whose disposal nobody owns. It survives its screen,
        keeps its listeners alive, and never shows up as an error.
      </p>

      <p>
        Static fields are skipped, and fields already inside a{" "}
        <code>GetxState</code> are left to{" "}
        <code>avoid_public_rx_declaration</code>.
      </p>

      <h3>How a variable is recognised as reactive</h3>
      <p>
        Resolved types decide: a field is reactive when its declared (or
        inferred) type, or its initializer&rsquo;s static type, is one of
        rxget&rsquo;s <code>Rx</code> classes or a subclass of one. Only
        classes declared in <code>package:rxget</code> count, so a class of
        your own that happens to be called <code>RxInt</code> is not flagged.
        This catches <code>final x = 0.obs;</code>,{" "}
        <code>final RxInt x = someFactory();</code> and{" "}
        <code>final Object x = 0.obs;</code>.
      </p>
      <p>
        When nothing resolves (usually because <code>package:rxget</code> is
        not imported yet), the checker falls back to the source text: a{" "}
        <code>.obs</code> initializer, an <code>Rx…(…)</code> call or an{" "}
        <code>Rx…</code> type annotation.
      </p>

      <h2>Turning rules on and off</h2>
      <p>
        All three rules are <em>warnings</em>, and plugin warnings are
        enabled by default. Turn one off under the plugin&apos;s{" "}
        <code>diagnostics</code> key:
      </p>
      <CodeBlock language="yaml" title="analysis_options.yaml">{`plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint
    diagnostics:
      avoid_rx_outside_getx_state: false   # e.g. while a migration is in progress`}</CodeBlock>

      <h3>Suppressing one occurrence</h3>
      <p>Plugin diagnostics are suppressed with the plugin name as a prefix:</p>
      <CodeBlock>{`// ignore: rxget_lint/avoid_rx_outside_getx_state
final _legacyFlag = false.obs;

// ignore_for_file: rxget_lint/avoid_public_rx_declaration`}</CodeBlock>

      <Callout variant="warning" title="Suppression is a note to yourself">
        <p>
          Each ignore is a place the ownership rules do not hold. That is
          sometimes the right call during a migration — but an ignore on{" "}
          <code>avoid_rx_outside_getx_state</code> is, specifically, a variable
          nothing will close.
        </p>
      </Callout>

      <h2>Adopting on an existing codebase</h2>
      <ol>
        <li>
          Add the plugin with <code>avoid_rx_outside_getx_state: false</code>.
        </li>
        <li>
          Run <code>dart analyze</code> to see the size of the problem.
        </li>
        <li>
          Convert controllers to the typed state shape —{" "}
          <code>GetxController&lt;_State&gt;</code> — one feature at a time.
          This is forced anyway by the runtime assertion.
        </li>
        <li>
          Apply the quick fixes for <code>getx_state_must_be_private</code>{" "}
          and <code>avoid_public_rx_declaration</code>, then add the public
          getters. The fixes rename uses in the same library; other libraries
          must switch to the getters.
        </li>
        <li>
          Move stray <code>.obs</code> fields into their state classes, then
          remove the <code>false</code> override.
        </li>
      </ol>

      <h2>Limits</h2>
      <ul>
        <li>
          <code>avoid_rx_outside_getx_state</code> checks fields declared in
          classes. Top-level and local reactive variables are not reported, so
          review those by hand.
        </li>
        <li>
          Severity cannot be raised to <code>error</code>. The analyzer plugin
          system only lets you turn a rule on or off, so fail CI on warnings
          (<code>flutter analyze</code> exits non-zero on warnings by default).
        </li>
      </ul>

      <PageNav
        prev={{ title: "Code Generation", href: "/docs/codegen" }}
        next={{ title: "Hooks", href: "/docs/hooks" }}
      />
    </>
  );
}
