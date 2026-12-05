import 'package:rxget/rxget.dart';

abstract interface class CounterRepository {
  Future<int> load();
  Future<void> save(int value);
}

class _CounterState extends GetxState {
  final _count = 0.obs;
  final _loading = false.obs;
  final _error = Rxn<String>();
  bool editing = false;
  int get count => _count.value;
  bool get loading => _loading.value;
  String? get error => _error.value;
  @override
  void onClose() {
    _count.close();
    _loading.close();
    _error.close();
  }
}

class CounterController extends GetxController<_CounterState> {
  CounterController(this._repo);
  final CounterRepository _repo;
  late final Worker _autosave;
  @override
  final state = _CounterState();
  @override
  void onInit() {
    super.onInit();
    _autosave = debounce<int>(
      state._count,
      _repo.save,
      time: const Duration(milliseconds: 500),
    );
  }

  @override
  void onClose() {
    _autosave.dispose();
    super.onClose();
  }

  void increment() => state._count.value++;
  Future<void> load() async {
    state._loading.value = true;
    state._error.value = null;
    try {
      state._count.value = await _repo.load();
    } catch (e) {
      state._error.value = '$e';
    } finally {
      state._loading.value = false;
    }
  }

  void toggleEditing() {
    state.editing = !state.editing;
    update();
  }
}
