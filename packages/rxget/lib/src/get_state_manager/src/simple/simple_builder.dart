import 'package:flutter/widgets.dart';

import 'list_notifier.dart';
import 'rebuild_scheduler.dart';

/// Element that tracks reactive disposers
class ObxElement = StatelessElement
    with ReactiveRebuildScheduler, StatelessObserverComponent;

/// A StatelessWidget than can listen reactive changes.
abstract class ObxStatelessWidget extends StatelessWidget {
  /// Initializes [key] for subclasses.
  const ObxStatelessWidget({super.key});
  @override
  StatelessElement createElement() => ObxElement(this);
}

/// a Component that can track changes in a reactive variable
mixin StatelessObserverComponent
    on StatelessElement, ReactiveRebuildScheduler {
  RxObserverScope? _scope;

  /// Cleanup callbacks collected by this element's reactive scope.
  List<Disposer>? get disposers => _scope?.disposers;

  /// Called when anything this widget read during its last build changes.
  void getUpdate() {
    final scope = _scope;
    if (scope == null || scope.isClosed) {
      return;
    }
    requestReactiveRebuild(() => !(_scope?.isClosed ?? true));
  }

  @override
  Widget build() {
    return (_scope ??= RxObserverScope(getUpdate)).run(super.build);
  }

  @override
  void unmount() {
    super.unmount();
    _scope?.close();
    _scope = null;
  }
}
