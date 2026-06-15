import 'dart:io';
import 'dart:isolate';
import 'participant.dart';
import 'marathon_service.dart';
import 'logger_service.dart';
import 'repository.dart';
import 'binary_storage.dart';

// Функция изолята для генерации отчёта — запускается в отдельном потоке
void _reportIsolate(List<dynamic> args) {
  final SendPort replyPort = args[0] as SendPort;
  final List<Map<String, dynamic>> maps = (args[1] as List).cast();

  final participants = maps.map((m) => Participant.fromMap(m)).toList();

  final buf = StringBuffer();
  buf.writeln('╔══════════════════════════════════════════╗');
  buf.writeln('║          ОТЧЁТ ПО МАРАФОНУ              ║');
  buf.writeln('╚══════════════════════════════════════════╝');
  buf.writeln('Всего участников: ${participants.length}');
  buf.writeln('Активных:         ${participants.where((p) => p.isActive).length}');
  buf.writeln();

  buf.writeln('── По категориям ──');
  for (final cat in Category.values) {
    final cnt = participants.where((p) => p.category == cat).length;
    buf.writeln('  ${cat.label.padRight(22)}: $cnt чел.');
  }
  buf.writeln();

  buf.writeln('── По статусу оплаты ──');
  for (final ps in PaymentStatus.values) {
    final cnt = participants.where((p) => p.paymentStatus == ps).length;
    buf.writeln('  ${ps.label.padRight(22)}: $cnt чел.');
  }
  buf.writeln();

  final finished = participants
      .where((p) => p.finishTimeSeconds != null)
      .toList()
    ..sort((a, b) => a.finishTimeSeconds!.compareTo(b.finishTimeSeconds!));

  buf.writeln('── Топ финишёров (${finished.length} чел.) ──');
  if (finished.isEmpty) {
    buf.writeln('  Нет данных');
  } else {
    for (int i = 0; i < finished.length && i < 10; i++) {
      final p = finished[i];
      buf.writeln('  ${(i + 1).toString().padLeft(2)}. ${p.name.padRight(20)} ${p.formatFinishTime()}');
    }
    final times = finished.map((p) => p.finishTimeSeconds!).toList();
    buf.writeln();
    buf.writeln('  Лучшее время:  ${finished.first.formatFinishTime()}');
    buf.writeln('  Среднее время: ${_fmt(times.reduce((a, b) => a + b) ~/ times.length)}');
  }

  buf.writeln();
  buf.writeln('── По возрастным группам ──');
  final groups = {'16–29': 0, '30–39': 0, '40–49': 0, '50+': 0};
  for (final p in participants) {
    if (p.age < 30) groups['16–29'] = groups['16–29']! + 1;
    else if (p.age < 40) groups['30–39'] = groups['30–39']! + 1;
    else if (p.age < 50) groups['40–49'] = groups['40–49']! + 1;
    else groups['50+'] = groups['50+']! + 1;
  }
  for (final e in groups.entries) {
    buf.writeln('  ${e.key}: ${e.value} чел.');
  }

  replyPort.send(buf.toString());
}

String _fmt(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

class Menu {
  final MarathonService _service;
  final LoggerService _logger;

  Menu(this._service, this._logger);

  Future<void> run() async {
    while (true) {
      _printHeader();
      _printFooter();
      _printMenu();

      final input = stdin.readLineSync()?.trim() ?? '';
      switch (input) {
        case '1':
          await _addParticipant();
          break;
        case '2':
          await _deleteParticipant();
          break;
        case '3':
          await _editParticipant();
          break;
        case '4':
          _searchParticipants();
          break;
        case '5':
          await _listParticipants();
          break;
        case '6':
          _showStats();
          break;
        case '7':
          await _viewLogs();
          break;
        case '8':
          await _generateReport();
          break;
        case '9':
          await _backupData();
          break;
        case '0':
          _logger.log(ActionType.exit, 'Приложение завершено');
          await Future.delayed(const Duration(milliseconds: 200));
          print('\nДо свидания!');
          return;
        default:
          print('\nНеверный выбор. Попробуйте снова.');
          _pause();
      }
    }
  }

  void _printHeader() {
    print('\n╔══════════════════════════════════════════╗');
    print('║     УПРАВЛЕНИЕ УЧАСТНИКАМИ МАРАФОНА     ║');
    print('╚══════════════════════════════════════════╝');
  }

  void _printMenu() {
    print('  1. Добавить участника');
    print('  2. Удалить участника (по ID)');
    print('  3. Редактировать участника');
    print('  4. Поиск участников');
    print('  5. Показать всех (с сортировкой)');
    print('  6. Статистика');
    print('  7. Показать логи');
    print('  8. Асинхронный отчёт (изолят)');
    print('  9. Создать резервную копию данных');
    print('  0. Выход');
    stdout.write('\nВыберите действие: ');
  }

  void _printFooter() {
    print('  [Участников: ${_service.count} | Последний ID: ${_service.lastId}]');
  }

  Future<void> _addParticipant() async {
    print('\n── Добавление участника ──');

    final name = _readString('Имя: ');
    final age = _readInt('Возраст: ', min: 16, max: 90);
    final phone = _readString('Телефон: ');
    final category = _selectEnum('Категория', Category.values, (c) => c.label);
    final paymentStatus = _selectEnum('Статус оплаты', PaymentStatus.values, (p) => p.label);
    final registrationFee = _readDouble('Взнос за регистрацию (руб): ');

    stdout.write('Время финиша (сек, Enter — пропустить): ');
    final finishInput = stdin.readLineSync()?.trim() ?? '';
    int? finishTime;
    if (finishInput.isNotEmpty) {
      finishTime = int.tryParse(finishInput);
      if (finishTime == null || finishTime <= 0) {
        print('Некорректное время, поле будет пустым.');
        finishTime = null;
      }
    }

    stdout.write('Активен? (1=да, 0=нет) [1]: ');
    final activeInput = stdin.readLineSync()?.trim() ?? '1';
    final isActive = activeInput != '0';

    try {
      final p = await _service.add(
        name: name,
        age: age,
        phone: phone,
        category: category,
        paymentStatus: paymentStatus,
        registrationFee: registrationFee,
        finishTimeSeconds: finishTime,
        isActive: isActive,
      );
      print('\n✓ Участник добавлен: ID=${p.id}, ${p.name}');
    } on ValidationException catch (e) {
      _logger.log(ActionType.error, 'Ошибка валидации: $e');
      print('\n✗ Ошибка: $e');
    } catch (e) {
      _logger.log(ActionType.error, 'Ошибка добавления: $e');
      print('\n✗ Ошибка: $e');
    }
    _pause();
  }

  Future<void> _deleteParticipant() async {
    print('\n── Удаление участника ──');
    final id = _readInt('Введите ID: ', min: 1);

    try {
      final p = _service.getById(id);
      stdout.write('Удалить "${p.name}" (ID=$id)? (y/n): ');
      final confirm = stdin.readLineSync()?.trim().toLowerCase() ?? '';
      if (confirm != 'y' && confirm != 'д') {
        print('Отменено.');
        _pause();
        return;
      }
      await _service.remove(id);
      print('✓ Участник ID=$id удалён.');
    } on NotFoundException catch (e) {
      _logger.log(ActionType.error, 'Участник не найден: $e');
      print('✗ $e');
    } catch (e) {
      _logger.log(ActionType.error, 'Ошибка удаления: $e');
      print('✗ Ошибка: $e');
    }
    _pause();
  }

  Future<void> _editParticipant() async {
    print('\n── Редактирование участника ──');
    final id = _readInt('Введите ID: ', min: 1);

    try {
      final p = _service.getById(id);
      print('\nТекущие данные:');
      _printParticipant(p);

      print('\nОставьте поле пустым, чтобы не менять.');

      stdout.write('Имя [${p.name}]: ');
      final name = stdin.readLineSync()?.trim() ?? '';
      if (name.isNotEmpty) p.name = name;

      stdout.write('Возраст [${p.age}]: ');
      final ageStr = stdin.readLineSync()?.trim() ?? '';
      if (ageStr.isNotEmpty) {
        final age = int.tryParse(ageStr);
        if (age != null && age >= 16 && age <= 90) {
          p.age = age;
        } else {
          print('Некорректный возраст, поле не изменено.');
        }
      }

      stdout.write('Телефон [${p.phone}]: ');
      final phone = stdin.readLineSync()?.trim() ?? '';
      if (phone.isNotEmpty) p.phone = phone;

      stdout.write('Взнос [${p.registrationFee}]: ');
      final feeStr = stdin.readLineSync()?.trim() ?? '';
      if (feeStr.isNotEmpty) {
        final fee = double.tryParse(feeStr);
        if (fee != null && fee >= 0) {
          p.registrationFee = fee;
        } else {
          print('Некорректный взнос, поле не изменено.');
        }
      }

      stdout.write('Изменить категорию? (y/n): ');
      if ((stdin.readLineSync()?.trim().toLowerCase() ?? '') == 'y') {
        p.category = _selectEnum('Категория', Category.values, (c) => c.label);
      }

      stdout.write('Изменить статус оплаты? (y/n): ');
      if ((stdin.readLineSync()?.trim().toLowerCase() ?? '') == 'y') {
        p.paymentStatus = _selectEnum('Статус оплаты', PaymentStatus.values, (ps) => ps.label);
      }

      stdout.write('Время финиша (сек) [${p.finishTimeSeconds ?? "нет"}]: ');
      final finishStr = stdin.readLineSync()?.trim() ?? '';
      if (finishStr == '0') {
        p.finishTimeSeconds = null;
      } else if (finishStr.isNotEmpty) {
        final ft = int.tryParse(finishStr);
        if (ft != null && ft > 0) p.finishTimeSeconds = ft;
      }

      stdout.write('Активен (1=да, 0=нет) [${p.isActive ? 1 : 0}]: ');
      final activeStr = stdin.readLineSync()?.trim() ?? '';
      if (activeStr == '0') p.isActive = false;
      if (activeStr == '1') p.isActive = true;

      await _service.update(p);
      print('\n✓ Данные обновлены.');
    } on NotFoundException catch (e) {
      _logger.log(ActionType.error, 'Участник не найден: $e');
      print('✗ $e');
    } on ValidationException catch (e) {
      _logger.log(ActionType.error, 'Ошибка валидации: $e');
      print('✗ $e');
    } catch (e) {
      _logger.log(ActionType.error, 'Ошибка редактирования: $e');
      print('✗ Ошибка: $e');
    }
    _pause();
  }

  void _searchParticipants() {
    print('\n── Поиск участников ──');
    stdout.write('Поисковый запрос (имя, телефон, категория): ');
    final query = stdin.readLineSync()?.trim() ?? '';

    if (query.isEmpty) {
      print('Запрос пуст.');
      _pause();
      return;
    }

    final results = _service.search(query);
    print('\nНайдено: ${results.length}');
    if (results.isEmpty) {
      print('Ничего не найдено.');
    } else {
      _printTable(results);
    }
    _pause();
  }

  Future<void> _listParticipants() async {
    print('\n── Список участников ──');
    print('Сортировать по:');
    print('  1. ID');
    print('  2. Имени');
    print('  3. Возрасту');
    print('  4. Времени финиша');
    stdout.write('Выбор [1]: ');
    final sortInput = stdin.readLineSync()?.trim() ?? '1';

    final sortBy = switch (sortInput) {
      '2' => 'name',
      '3' => 'age',
      '4' => 'finish',
      _ => 'id',
    };

    final list = _service.getAll(sortBy: sortBy);
    if (list.isEmpty) {
      print('\nСписок пуст.');
    } else {
      _printTable(list);
    }
    _pause();
  }

  void _showStats() {
    print('\n── Статистика ──');
    final all = _service.getAll();

    final active = all.where((p) => p.isActive).length;
    final finished = all.where((p) => p.finishTimeSeconds != null).toList();

    print('Всего участников: ${all.length}');
    print('Активных:         $active');
    print('Финишировавших:   ${finished.length}');
    print('');

    print('По категориям:');
    for (final cat in Category.values) {
      final cnt = all.where((p) => p.category == cat).length;
      print('  ${cat.label.padRight(22)}: $cnt');
    }
    print('');

    print('По статусу оплаты:');
    for (final ps in PaymentStatus.values) {
      final cnt = all.where((p) => p.paymentStatus == ps).length;
      print('  ${ps.label.padRight(22)}: $cnt');
    }
    print('');

    if (finished.isNotEmpty) {
      final times = finished.map((p) => p.finishTimeSeconds!).toList();
      final best = times.reduce((a, b) => a < b ? a : b);
      final avg = times.reduce((a, b) => a + b) ~/ times.length;
      print('Лучшее время финиша:  ${_fmt(best)}');
      print('Среднее время финиша: ${_fmt(avg)}');
    } else {
      print('Нет данных о финише.');
    }

    _logger.log(ActionType.stats, 'Просмотр статистики');
    _pause();
  }

  Future<void> _viewLogs() async {
    _logger.log(ActionType.viewLogs, 'Просмотр логов');
    await Future.delayed(const Duration(milliseconds: 100));
    print('\n── Последние 20 строк лога ──');
    final lines = await _logger.getLastLines(20);
    if (lines.isEmpty) {
      print('Лог пуст.');
    } else {
      for (final line in lines) {
        print(line);
      }
    }
    _pause();
  }

  Future<void> _generateReport() async {
    _logger.log(ActionType.report, 'Запуск генерации отчёта в изоляте');
    print('\nОтчёт генерируется, подождите...');

    final maps = _service.getAll().map((p) => p.toMap()).toList();

    final receivePort = ReceivePort();
    await Isolate.spawn(_reportIsolate, [receivePort.sendPort, maps]);

    final result = await receivePort.first as String;
    print('\n$result');
    _pause();
  }

  Future<void> _backupData() async {
    final backupPath = 'data_backup_${DateTime.now().millisecondsSinceEpoch}.bin';
    try {
      final storage = BinaryStorage('data.bin');
      await storage.copyTo(backupPath);
      _logger.log(ActionType.list, 'Резервная копия создана: $backupPath');
      print('\n✓ Резервная копия создана: $backupPath');
    } catch (e) {
      _logger.log(ActionType.error, 'Ошибка создания резервной копии: $e');
      print('\n✗ Ошибка: $e');
    }
    _pause();
  }

  void _printTable(List<Participant> list) {
    print(
      '${'ID'.padLeft(4)} '
      '${'Имя'.padRight(20)} '
      '${'Возр'.padLeft(4)} '
      '${'Телефон'.padRight(14)} '
      '${'Категория'.padRight(22)} '
      '${'Оплата'.padRight(16)} '
      '${'Финиш'.padRight(10)} '
      'Акт.',
    );
    print('─' * 100);
    for (final p in list) {
      print(
        '${p.id.toString().padLeft(4)} '
        '${p.name.padRight(20)} '
        '${p.age.toString().padLeft(4)} '
        '${p.phone.padRight(14)} '
        '${p.category.label.padRight(22)} '
        '${p.paymentStatus.label.padRight(16)} '
        '${p.formatFinishTime().padRight(10)} '
        '${p.isActive ? 'да' : 'нет'}',
      );
    }
  }

  void _printParticipant(Participant p) {
    print('  ID:            ${p.id}');
    print('  Имя:           ${p.name}');
    print('  Возраст:       ${p.age}');
    print('  Телефон:       ${p.phone}');
    print('  Взнос:         ${p.registrationFee} руб.');
    print('  Категория:     ${p.category.label}');
    print('  Статус оплаты: ${p.paymentStatus.label}');
    print('  Финиш:         ${p.formatFinishTime()}');
    print('  Активен:       ${p.isActive ? 'да' : 'нет'}');
  }

  double _readDouble(String prompt) {
    while (true) {
      stdout.write(prompt);
      final input = stdin.readLineSync()?.trim() ?? '';
      final value = double.tryParse(input);
      if (value != null && value >= 0) {
        return value;
      }
      print('Введите корректное число (например: 1500.0).');
    }
  }

  String _readString(String prompt) {
    while (true) {
      stdout.write(prompt);
      final value = stdin.readLineSync()?.trim() ?? '';
      if (value.isNotEmpty) return value;
      print('Поле не может быть пустым.');
    }
  }

  int _readInt(String prompt, {int min = 0, int max = 999999}) {
    while (true) {
      stdout.write(prompt);
      final input = stdin.readLineSync()?.trim() ?? '';
      final value = int.tryParse(input);
      if (value != null && value >= min && value <= max) return value;
      print('Введите число от $min до $max.');
    }
  }

  T _selectEnum<T>(String label, List<T> values, String Function(T) getName) {
    print('$label:');
    for (int i = 0; i < values.length; i++) {
      print('  ${i + 1}. ${getName(values[i])}');
    }
    while (true) {
      stdout.write('Выбор (1-${values.length}): ');
      final input = stdin.readLineSync()?.trim() ?? '';
      final idx = (int.tryParse(input) ?? 0) - 1;
      if (idx >= 0 && idx < values.length) return values[idx];
      print('Неверный выбор.');
    }
  }

  void _pause() {
    stdout.write('\nНажмите Enter для продолжения...');
    stdin.readLineSync();
  }
}
