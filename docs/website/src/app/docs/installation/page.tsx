import { CodeBlock } from "@/components/docs/CodeBlock";
import { Callout } from "@/components/docs/Callout";
import { PageNav } from "@/components/docs/PageNav";

export const metadata = {
  title: "Installation — rxget",
  description:
    "Installing rxget with its recommended code generator and lint plugin, plus the optional hooks bridge.",
};

export default function InstallationPage() {
  return (
    <>
      <h1>Installation</h1>

      <p className="lead">
        Install rxget together with its code generator and lint plugin. The
        library on its own lets you repeat GetX&apos;s memory leaks; the
        tooling is what prevents them.
      </p>

      <h2>Packages</h2>

      <CodeBlock language="yaml" title="pubspec.yaml">{`dependencies:
  rxget: ^2.0.0
  rxget_annotation: ^0.0.2

dev_dependencies:
  build_runner: ^2.17.1
  rxget_generator: ^1.0.3`}</CodeBlock>

      <CodeBlock language="yaml" title="analysis_options.yaml">{`plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint  # not on pub.dev yet`}</CodeBlock>

      <CodeBlock language="bash">{`dart run build_runner build --delete-conflicting-outputs`}</CodeBlock>

      <Callout variant="warning" title="Why the generator and lints are not optional">
        <p>
          rxget avoids GetX&apos;s leaks by giving every <code>Rx</code> an
          owner — a private <code>GetxState</code> — and closing it when the
          controller closes. That only works if every <code>Rx</code> is
          declared in a state <em>and</em> closed in its{" "}
          <code>onClose()</code>. The compiler checks that{" "}
          <code>onClose()</code> exists, not what it closes, and no lint rule
          checks its body. A hand-written state that misses one field leaks it
          exactly as GetX would.
        </p>
        <ul>
          <li>
            <strong>The generator</strong> builds <code>onClose()</code> from
            the field list, so it cannot miss one. Generate every state; never
            hand-write a <code>GetxState</code> or edit <code>*.g.dart</code>.
          </li>
          <li>
            <strong>The lint plugin</strong> flags <code>Rx</code> fields
            declared outside a <code>GetxState</code> (owned by nobody, never
            closed), public <code>Rx</code> fields and public state classes.
          </li>
        </ul>
      </Callout>

      <h2>Import</h2>

      <CodeBlock>{`import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart'; // in files with a @getxState schema`}</CodeBlock>

      <p>
        One import covers everything — reactive types, widgets, dependency
        injection, workers and the lifecycle.
      </p>

      <Callout variant="warning" title="Not package:get">
        <p>
          rxget is a fork, so older GetX tutorials import{" "}
          <code>package:get/get.dart</code>. The rxget import is{" "}
          <code>package:rxget/rxget.dart</code>. The two cannot be imported into
          the same file — both export <code>Get</code>, <code>Obx</code> and{" "}
          <code>GetxController</code>.
        </p>
      </Callout>

      <h2>Requirements</h2>

      <div className="not-prose my-6 overflow-x-auto">
        <table className="w-full border-collapse text-sm">
          <tbody className="text-muted-foreground">
            <tr className="border-b border-border/50">
              <td className="py-2 pr-4 font-mono text-xs text-foreground">
                Dart SDK
              </td>
              <td className="py-2 font-mono text-xs">&gt;=3.9.0 &lt;4.0.0</td>
            </tr>
            <tr>
              <td className="py-2 pr-4 font-mono text-xs text-foreground">
                Flutter
              </td>
              <td className="py-2 font-mono text-xs">&gt;=3.22.0</td>
            </tr>
          </tbody>
        </table>
      </div>

      <h2>Companion packages</h2>

      <h3>Code generation (recommended)</h3>
      <p>
        Writes the private state class, its getters and <code>onClose()</code>{" "}
        from a schema. See <a href="/docs/codegen">Code Generation</a>.
      </p>

      <CodeBlock language="yaml" title="pubspec.yaml">{`dependencies:
  rxget_annotation: ^0.0.2

dev_dependencies:
  build_runner: ^2.17.1
  rxget_generator: ^1.0.3`}</CodeBlock>

      <CodeBlock language="bash">{`dart run build_runner build --delete-conflicting-outputs`}</CodeBlock>

      <h3>Lint rules (recommended)</h3>
      <p>
        Enforces the architecture rules in the editor and in{" "}
        <code>flutter analyze</code>. It needs Dart 3.10+ and is not on pub.dev
        yet: clone the repository and enable it by path. It goes in{" "}
        <code>analysis_options.yaml</code> only, not <code>pubspec.yaml</code>.
        See <a href="/docs/lint">Lint Rules</a>.
      </p>

      <CodeBlock language="yaml" title="analysis_options.yaml">{`plugins:
  rxget_lint:
    path: /absolute/path/to/rxget/packages/rxget_lint`}</CodeBlock>

      <p>
        Restart the analysis server afterwards — in VS Code,{" "}
        <em>Dart: Restart Analysis Server</em>.
      </p>

      <h3>Hooks (optional)</h3>
      <p>
        For codebases already using <code>flutter_hooks</code>. See{" "}
        <a href="/docs/hooks">Hooks</a>.
      </p>

      <CodeBlock language="yaml" title="pubspec.yaml">{`dependencies:
  flutter_hooks: ^0.21.3+1
  hooks_rxget: ^0.0.3`}</CodeBlock>

      <h2>Verifying it works</h2>

      <CodeBlock title="lib/main.dart">{`import 'package:flutter/material.dart';
import 'package:rxget/rxget.dart';
import 'package:rxget_annotation/rxget_annotation.dart';

part 'main.g.dart'; // dart run build_runner build -d

@getxState
class CounterState {
  CounterState({this.count = 0});
  int count;
}

class CounterController extends GetxController<_CounterState> {
  @override
  final state = _CounterState();

  void increment() => state._count.value++;
}

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: GetInWidget(
        dependencies: [GetIn<CounterController>(() => CounterController())],
        child: const CounterPage(),
      ),
    );
  }
}

class CounterPage extends StatelessWidget {
  const CounterPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<CounterController>();
    return Scaffold(
      body: Center(
        child: Obx(() => Text('\${c.state.count}')),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: c.increment,
        child: const Icon(Icons.add),
      ),
    );
  }
}`}</CodeBlock>

      <p>
        Run it. Tapping the button should increment the number — and only the{" "}
        <code>Text</code> rebuilds.
      </p>

      <PageNav
        prev={{ title: "Introduction", href: "/docs" }}
        next={{ title: "Counter App", href: "/docs/counter-app" }}
      />
    </>
  );
}
