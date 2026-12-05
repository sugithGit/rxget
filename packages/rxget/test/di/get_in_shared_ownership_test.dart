import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rxget/rxget.dart';

class PageCtrl with GetLifeCycleMixin {
  PageCtrl() {
    created++;
  }
  static int created = 0;
  int closes = 0;
  @override
  void onClose() => closes++;
}

/// One binding object reused by every copy of the page.
final sharedBinding = GetIn<PageCtrl>(PageCtrl.new);

class ReusedPage extends StatelessWidget {
  const ReusedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return GetInWidget(
      dependencies: [sharedBinding],
      child: Builder(
        builder: (context) {
          Get.find<PageCtrl>();
          return Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ReusedPage()),
              ),
              child: const Text('open again'),
            ),
          );
        },
      ),
    );
  }
}

class Page1 extends StatelessWidget {
  const Page1({super.key});

  @override
  Widget build(BuildContext context) {
    return GetInWidget(
      dependencies: [GetIn<PageCtrl>(PageCtrl.new)],
      child: Builder(
        builder: (context) {
          Get.find<PageCtrl>();
          return Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(
                context,
              ).push(MaterialPageRoute<void>(builder: (_) => const Page1())),
              child: const Text('open again'),
            ),
          );
        },
      ),
    );
  }
}

void main() {
  setUp(() => PageCtrl.created = 0);
  tearDown(Get.resetInstance);

  group('unit', () {
    test("second scope shares the first scope's instance", () {
      final first = GetIn<PageCtrl>(PageCtrl.new, lazy: false)..register();
      final c = Get.find<PageCtrl>();
      final second = GetIn<PageCtrl>(PageCtrl.new, lazy: false)..register();
      expect(Get.find<PageCtrl>(), same(c));
      expect(PageCtrl.created, 1);

      second.dispose();
      expect(Get.find<PageCtrl>(), same(c));
      expect(c.closes, 0);

      first.dispose();
      expect(Get.isRegistered<PageCtrl>(), isFalse);
      expect(c.closes, 1);
    });

    test('first scope disposed while the second is alive keeps it', () {
      final first = GetIn<PageCtrl>(PageCtrl.new)..register();
      final second = GetIn<PageCtrl>(PageCtrl.new)..register();
      final c = Get.find<PageCtrl>();

      first.dispose();
      expect(Get.find<PageCtrl>(), same(c));
      expect(c.isClosed, isFalse);

      second.dispose();
      expect(Get.isRegistered<PageCtrl>(), isFalse);
      expect(c.closes, 1);
    });

    test('a Get.put registration is never deleted by a scope', () {
      final global = Get.put(PageCtrl());
      final scope = GetIn<PageCtrl>(PageCtrl.new)..register();
      expect(Get.find<PageCtrl>(), same(global));
      scope.dispose();
      expect(Get.find<PageCtrl>(), same(global));
      expect(global.closes, 0);
    });

    test('disposing twice releases only once', () {
      final first = GetIn<PageCtrl>(PageCtrl.new)..register();
      GetIn<PageCtrl>(PageCtrl.new)
        ..register()
        ..dispose()
        ..dispose();
      expect(Get.isRegistered<PageCtrl>(), isTrue);
      first.dispose();
      expect(Get.isRegistered<PageCtrl>(), isFalse);
    });

    test('a stale lease cannot delete a newer registration', () {
      final scope = GetIn<PageCtrl>(PageCtrl.new)..register();
      Get.resetInstance();
      final global = Get.put(PageCtrl());
      scope.dispose();
      expect(Get.find<PageCtrl>(), same(global));
      expect(global.closes, 0);
    });

    test('tags are separate scopes', () {
      final a = GetIn<PageCtrl>(PageCtrl.new, tag: 'a')..register();
      final b = GetIn<PageCtrl>(PageCtrl.new, tag: 'b')..register();
      expect(
        Get.find<PageCtrl>(tag: 'a'),
        isNot(same(Get.find<PageCtrl>(tag: 'b'))),
      );
      a.dispose();
      expect(Get.isRegistered<PageCtrl>(tag: 'a'), isFalse);
      expect(Get.isRegistered<PageCtrl>(tag: 'b'), isTrue);
      b.dispose();
    });
  });

  testWidgets('Page 1 → Page 1 again → pop keeps the original controller', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Page1()));
    final original = Get.find<PageCtrl>();

    await tester.tap(find.text('open again'));
    await tester.pumpAndSettle();
    expect(Get.find<PageCtrl>(), same(original));
    expect(PageCtrl.created, 1);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(Get.find<PageCtrl>(), same(original));
    expect(original.closes, 0);

    await tester.pumpWidget(const SizedBox());
    expect(Get.isRegistered<PageCtrl>(), isFalse);
    expect(original.closes, 1);
  });

  testWidgets('removing the first Page 1 keeps the controller for the second', (
    tester,
  ) async {
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navKey, home: const Page1()),
    );
    final original = Get.find<PageCtrl>();

    await tester.tap(find.text('open again'));
    await tester.pumpAndSettle();

    // Drop the first Page 1 from under the second one.
    final first = ModalRoute.of(
      tester.element(find.byType(Page1, skipOffstage: false).first),
    )!;
    navKey.currentState!.removeRoute(first);
    await tester.pumpAndSettle();
    expect(Get.find<PageCtrl>(), same(original));
    expect(original.isClosed, isFalse);

    await tester.pumpWidget(const SizedBox());
    expect(original.closes, 1);
  });

  group('same GetIn object reused', () {
    test('second register creates nothing; second dispose deletes nothing', () {
      final binding = GetIn<PageCtrl>(PageCtrl.new, lazy: false)..register();
      final c = Get.find<PageCtrl>();
      binding
        ..register() // reused by a second scope
        ..dispose(); // second scope closes
      expect(PageCtrl.created, 1);
      expect(Get.find<PageCtrl>(), same(c));
      expect(c.closes, 0);

      binding.dispose(); // original scope closes
      expect(Get.isRegistered<PageCtrl>(), isFalse);
      expect(c.closes, 1);

      binding.dispose(); // extra dispose is a no-op
    });

    testWidgets('reused binding: Page → same Page → pop keeps controller', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: ReusedPage()));
      final original = Get.find<PageCtrl>();

      await tester.tap(find.text('open again'));
      await tester.pumpAndSettle();
      expect(PageCtrl.created, 1);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(Get.find<PageCtrl>(), same(original));
      expect(original.closes, 0);

      await tester.pumpWidget(const SizedBox());
      expect(Get.isRegistered<PageCtrl>(), isFalse);
      expect(original.closes, 1);
    });

    testWidgets('reused binding: re-registering after full close recreates', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: ReusedPage()));
      final first = Get.find<PageCtrl>();
      await tester.pumpWidget(const SizedBox());
      expect(first.closes, 1);

      await tester.pumpWidget(const MaterialApp(home: ReusedPage()));
      expect(Get.find<PageCtrl>(), isNot(same(first)));
    });
  });
}
