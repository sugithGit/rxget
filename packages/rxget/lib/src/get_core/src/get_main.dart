import 'get_interface.dart';

/// The concrete type behind [Get].
class _GetImpl extends GetInterface {}

/// The global entry point for dependency injection and configuration:
/// `Get.put`, `Get.lazyPut`, `Get.find`, `Get.delete`, `Get.isLogEnable`...
///
/// The members come from extensions on [GetInterface] (see `Inst`).
// ignore: non_constant_identifier_names
final Get = _GetImpl();
