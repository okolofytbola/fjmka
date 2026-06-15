import 'participant.dart';

class NotFoundException implements Exception {
  final String message;

  NotFoundException(this.message);

  @override
  String toString() {
    return message;
  }
}

class Repository<T extends Identifiable> {
  final Map<int, T> _store = {};
  int _nextId = 1;

  int get nextId {
    return _nextId;
  }

  void add(T item) {
    _store[item.getId()] = item;
    if (item.getId() >= _nextId) {
      _nextId = item.getId() + 1;
    }
  }

  void remove(int id) {
    if (!_store.containsKey(id)) {
      throw NotFoundException('Участник с ID=$id не найден');
    }
    _store.remove(id);
  }

  void update(T item) {
    if (!_store.containsKey(item.getId())) {
      throw NotFoundException('Участник с ID=${item.getId()} не найден');
    }
    _store[item.getId()] = item;
  }

  T getById(int id) {
    final item = _store[id];
    if (item == null) {
      throw NotFoundException('Участник с ID=$id не найден');
    }
    return item;
  }

  List<T> getAll() {
    return List.unmodifiable(_store.values.toList());
  }

  int get count {
    return _store.length;
  }

  int get lastId {
    if (_store.isEmpty) {
      return 0;
    }
    int max = 0;
    for (final key in _store.keys) {
      if (key > max) {
        max = key;
      }
    }
    return max;
  }

  void loadAll(List<T> items) {
    _store.clear();
    for (final item in items) {
      _store[item.getId()] = item;
      if (item.getId() >= _nextId) {
        _nextId = item.getId() + 1;
      }
    }
  }

  int generateId() {
    final id = _nextId;
    _nextId++;
    return id;
  }
}
