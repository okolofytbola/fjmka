import 'dart:io';
import 'dart:typed_data';
import 'participant.dart';

class StorageException implements Exception {
  final String message;
  StorageException(this.message);
  @override
  String toString() => message;
}

class BinaryStorage {
  final String path;

  BinaryStorage(this.path);

  Future<void> save(List<Participant> items) async {
    try {
      final file = File(path);
      final sink = file.openWrite();

      final countBytes = ByteData(4);
      countBytes.setInt32(0, items.length, Endian.big);
      sink.add(countBytes.buffer.asUint8List());

      for (final item in items) {
        final bytes = item.toBytes();
        final lenBytes = ByteData(4);
        lenBytes.setInt32(0, bytes.length, Endian.big);
        sink.add(lenBytes.buffer.asUint8List());
        sink.add(bytes);
      }

      await sink.flush();
      await sink.close();
    } catch (e) {
      throw StorageException('Ошибка сохранения файла: $e');
    }
  }

  Future<List<Participant>> load() async {
    final file = File(path);

    if (!await file.exists()) {
      throw StorageException('Файл $path не найден');
    }

    try {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return [];

      final buffer = ByteData.sublistView(Uint8List.fromList(bytes));
      int offset = 0;

      final count = buffer.getInt32(offset, Endian.big);
      offset += 4;

      final result = <Participant>[];

      for (int i = 0; i < count; i++) {
        final len = buffer.getInt32(offset, Endian.big);
        offset += 4;
        final recordBytes = Uint8List.fromList(bytes.sublist(offset, offset + len));
        offset += len;
        result.add(Participant.fromBytes(recordBytes));
      }

      return result;
    } catch (e) {
      throw StorageException('Ошибка чтения файла: $e');
    }
  }

  Future<void> copyTo(String destPath) async {
    final src = File(path);
    if (!await src.exists()) {
      throw StorageException('Исходный файл не найден');
    }

    final dest = File(destPath);
    final input = src.openRead();
    final output = dest.openWrite();

    await for (final chunk in input) {
      output.add(chunk);
    }

    await output.flush();
    await output.close();
  }
}
