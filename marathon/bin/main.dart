import 'dart:io';
import '../lib/participant.dart';
import '../lib/repository.dart';
import '../lib/binary_storage.dart';
import '../lib/logger_service.dart';
import '../lib/marathon_service.dart';
import '../lib/menu.dart';

Future<void> main() async {
  const dataPath = 'data.bin';
  const logPath = 'logs.txt';

  final logger = LoggerService(logPath);
  await logger.init();

  final storage = BinaryStorage(dataPath);
  final repo = Repository<Participant>();
  final service = MarathonService(repo, storage, logger);

  try {
    await service.load();
    logger.log(ActionType.start, 'Приложение запущено, загружено ${repo.count} участников');
  } on StorageException {
    try {
      await File(dataPath).writeAsBytes([]);
      logger.log(ActionType.start, 'Файл data.bin не найден, создан новый');
    } catch (e) {
      print('[WARN] Не удалось создать файл данных: $e');
    }
  }

  if (repo.count == 0) {
    await _seedData(service);
  }

  final menu = Menu(service, logger);
  await menu.run();

  logger.dispose();
}

Future<void> _seedData(MarathonService service) async {
  await service.add(
    name: 'Алексей Иванов',
    age: 28,
    phone: '+7-900-111-22-33',
    category: Category.fullMarathon,
    paymentStatus: PaymentStatus.paid,
    registrationFee: 3500.0,
    finishTimeSeconds: 13500,
    isActive: true,
  );
  await service.add(
    name: 'Мария Петрова',
    age: 34,
    phone: '+7-900-222-33-44',
    category: Category.halfMarathon,
    paymentStatus: PaymentStatus.paid,
    registrationFee: 2000.0,
    finishTimeSeconds: 7200,
    isActive: true,
  );
  await service.add(
    name: 'Дмитрий Сидоров',
    age: 42,
    phone: '+7-900-333-44-55',
    category: Category.standard,
    paymentStatus: PaymentStatus.pending,
    registrationFee: 1200.0,
    finishTimeSeconds: null,
    isActive: true,
  );
  await service.add(
    name: 'Ольга Козлова',
    age: 25,
    phone: '+7-900-444-55-66',
    category: Category.sprint,
    paymentStatus: PaymentStatus.paid,
    registrationFee: 800.0,
    finishTimeSeconds: 1980,
    isActive: true,
  );
  await service.add(
    name: 'Сергей Новиков',
    age: 51,
    phone: '+7-900-555-66-77',
    category: Category.fullMarathon,
    paymentStatus: PaymentStatus.refunded,
    registrationFee: 3500.0,
    finishTimeSeconds: null,
    isActive: false,
  );
}
