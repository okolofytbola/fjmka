import 'dart:io';
import 'dart:isolate';

enum ActionType {
  start,
  add,
  delete,
  edit,
  search,
  list,
  stats,
  viewLogs,
  report,
  exit,
  error,
}

extension ActionTypeLabel on ActionType {
  String get label {
    switch (this) {
      case ActionType.start:
        return 'START';
      case ActionType.add:
        return 'ADD';
      case ActionType.delete:
        return 'DELETE';
      case ActionType.edit:
        return 'EDIT';
      case ActionType.search:
        return 'SEARCH';
      case ActionType.list:
        return 'LIST';
      case ActionType.stats:
        return 'STATS';
      case ActionType.viewLogs:
        return 'VIEW_LOGS';
      case ActionType.report:
        return 'REPORT';
      case ActionType.exit:
        return 'EXIT';
      case ActionType.error:
        return 'ERROR';
    }
  }
}

// Эта функция запускается в отдельном изоляте и пишет строки в файл
void _logIsolateEntry(SendPort sendPort) {
  final receivePort = ReceivePort();
  sendPort.send(receivePort.sendPort);

  receivePort.listen((message) async {
    if (message is List && message.length == 2) {
      final filePath = message[0] as String;
      final line = message[1] as String;
      try {
        final file = File(filePath);
        await file.writeAsString('$line\n', mode: FileMode.append);
      } catch (e) {
        print('[WARN] Ошибка записи лога: $e');
      }
    } else if (message == 'stop') {
      receivePort.close();
    }
  });
}

class LoggerService {
  final String logPath;
  SendPort? _sendPort;
  Isolate? _isolate;

  LoggerService(this.logPath);

  Future<void> init() async {
    final receivePort = ReceivePort();
    _isolate = await Isolate.spawn(_logIsolateEntry, receivePort.sendPort);
    _sendPort = await receivePort.first as SendPort;
  }

  void log(ActionType action, String message) {
    final now = DateTime.now();
    final year = now.year.toString().padLeft(4, '0');
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    final hour = now.hour.toString().padLeft(2, '0');
    final minute = now.minute.toString().padLeft(2, '0');
    final second = now.second.toString().padLeft(2, '0');
    final ts = '$year-$month-$day $hour:$minute:$second';
    final line = '[$ts] [${action.label}] $message';
    try {
      _sendPort?.send([logPath, line]);
    } catch (e) {
      print('[WARN] Не удалось отправить лог: $e');
    }
  }

  Future<List<String>> getLastLines(int n) async {
    final file = File(logPath);
    if (!await file.exists()) {
      return [];
    }
    try {
      final lines = await file.readAsLines();
      if (lines.length <= n) {
        return lines;
      }
      return lines.sublist(lines.length - n);
    } catch (e) {
      return ['Ошибка чтения логов: $e'];
    }
  }

  void dispose() {
    _sendPort?.send('stop');
    _isolate?.kill(priority: Isolate.beforeNextEvent);
  }
}
