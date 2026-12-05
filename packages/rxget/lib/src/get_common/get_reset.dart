import '../../rxget.dart';

extension GetResetExt on GetInterface {
  /// Closes and removes every registered instance. See
  /// [ResetInstance.resetInstance].
  void reset({
    @Deprecated('Has no effect: rxget has no route bindings.')
    bool clearRouteBindings = true,
  }) {
    Get.resetInstance();
  }
}
