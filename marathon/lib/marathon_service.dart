import 'participant.dart';
import 'repository.dart';
import 'binary_storage.dart';
import 'logger_service.dart';

class ValidationException implements Exception {
  final String message;

  ValidationException(this.message);

  @override
  String toString() {
    return message;
  }
}

class MarathonService {
  final Repository<Participant> _repo;
  final BinaryStorage _storage;
  final LoggerService _logger;

  MarathonService(this._repo, this._storage, this._logger);

  Future<void> load() async {
    try {
      final items = await _storage.load();
      _repo.loadAll(items);
    } on StorageException {
      rethrow;
    }
  }

  Future<void> save() async {
    await _storage.save(_repo.getAll().toList());
  }

  Future<Participant> add({
    required String name,
    required int age,
    required String phone,
    required Category category,
    required PaymentStatus paymentStatus,
    required double registrationFee,
    int? finishTimeSeconds,
    required bool isActive,
  }) async {
    if (name.trim().isEmpty) {
      throw ValidationException('Имя не может быть пустым');
    }
    if (age < 16 || age > 90) {
      throw ValidationException('Возраст должен быть от 16 до 90 лет');
    }
    if (phone.trim().isEmpty) {
      throw ValidationException('Телефон не может быть пустым');
    }
    if (registrationFee < 0) {
      throw ValidationException('Взнос не может быть отрицательным');
    }

    final id = _repo.generateId();
    final participant = Participant(
      id: id,
      name: name.trim(),
      age: age,
      phone: phone.trim(),
      category: category,
      paymentStatus: paymentStatus,
      registrationFee: registrationFee,
      finishTimeSeconds: finishTimeSeconds,
      isActive: isActive,
    );

    _repo.add(participant);
    await save();
    _logger.log(ActionType.add, 'Добавлен участник ID=$id, имя=$name');
    return participant;
  }

  Future<void> remove(int id) async {
    _repo.remove(id);
    await save();
    _logger.log(ActionType.delete, 'Удалён участник ID=$id');
  }

  Future<void> update(Participant participant) async {
    _repo.update(participant);
    await save();
    _logger.log(ActionType.edit, 'Изменён участник ID=${participant.id}');
  }

  Participant getById(int id) {
    return _repo.getById(id);
  }

  List<Participant> getAll({String sortBy = 'id'}) {
    final list = _repo.getAll().toList();

    if (sortBy == 'name') {
      list.sort((a, b) {
        return a.name.compareTo(b.name);
      });
    } else if (sortBy == 'age') {
      list.sort((a, b) {
        return a.age.compareTo(b.age);
      });
    } else if (sortBy == 'finish') {
      list.sort((a, b) {
        if (a.finishTimeSeconds == null && b.finishTimeSeconds == null) {
          return 0;
        }
        if (a.finishTimeSeconds == null) {
          return 1;
        }
        if (b.finishTimeSeconds == null) {
          return -1;
        }
        return a.finishTimeSeconds!.compareTo(b.finishTimeSeconds!);
      });
    } else {
      list.sort((a, b) {
        return a.id.compareTo(b.id);
      });
    }

    _logger.log(ActionType.list, 'Вывод всех участников (сортировка: $sortBy)');
    return list;
  }

  List<Participant> search(String query) {
    final q = query.toLowerCase();
    final result = <Participant>[];

    for (final p in _repo.getAll()) {
      if (p.name.toLowerCase().contains(q) ||
          p.phone.contains(q) ||
          p.category.label.toLowerCase().contains(q)) {
        result.add(p);
      }
    }

    _logger.log(ActionType.search, 'Поиск: "$query", найдено: ${result.length}');
    return result;
  }

  int get count {
    return _repo.count;
  }

  int get lastId {
    return _repo.lastId;
  }
}
