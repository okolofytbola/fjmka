import 'dart:typed_data';
import 'dart:convert';

enum Category { sprint, standard, halfMarathon, fullMarathon }

enum PaymentStatus { pending, paid, refunded }

extension CategoryLabel on Category {
  String get label {
    switch (this) {
      case Category.sprint:
        return 'Спринт (5 км)';
      case Category.standard:
        return 'Стандарт (10 км)';
      case Category.halfMarathon:
        return 'Полумарафон (21 км)';
      case Category.fullMarathon:
        return 'Марафон (42 км)';
    }
  }
}

extension PaymentStatusLabel on PaymentStatus {
  String get label {
    switch (this) {
      case PaymentStatus.pending:
        return 'Ожидает оплаты';
      case PaymentStatus.paid:
        return 'Оплачено';
      case PaymentStatus.refunded:
        return 'Возврат';
    }
  }
}

abstract class Identifiable {
  int getId();
}

class Participant implements Identifiable {
  int _id;
  String _name;
  int _age;
  String _phone;
  Category _category;
  PaymentStatus _paymentStatus;
  double _registrationFee;  // стоимость регистрации
  int? _finishTimeSeconds;  // nullable — если ещё не финишировал
  bool _isActive;

  Participant({
    required int id,
    required String name,
    required int age,
    required String phone,
    required Category category,
    required PaymentStatus paymentStatus,
    required double registrationFee,
    int? finishTimeSeconds,
    required bool isActive,
  })  : _id = id,
        _name = name,
        _age = age,
        _phone = phone,
        _category = category,
        _paymentStatus = paymentStatus,
        _registrationFee = registrationFee,
        _finishTimeSeconds = finishTimeSeconds,
        _isActive = isActive;

  @override
  int getId() {
    return _id;
  }

  int get id {
    return _id;
  }

  String get name {
    return _name;
  }

  int get age {
    return _age;
  }

  String get phone {
    return _phone;
  }

  Category get category {
    return _category;
  }

  PaymentStatus get paymentStatus {
    return _paymentStatus;
  }

  double get registrationFee {
    return _registrationFee;
  }

  int? get finishTimeSeconds {
    return _finishTimeSeconds;
  }

  bool get isActive {
    return _isActive;
  }

  set name(String v) {
    _name = v;
  }

  set age(int v) {
    _age = v;
  }

  set phone(String v) {
    _phone = v;
  }

  set category(Category v) {
    _category = v;
  }

  set paymentStatus(PaymentStatus v) {
    _paymentStatus = v;
  }

  set registrationFee(double v) {
    _registrationFee = v;
  }

  set finishTimeSeconds(int? v) {
    _finishTimeSeconds = v;
  }

  set isActive(bool v) {
    _isActive = v;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': _id,
      'name': _name,
      'age': _age,
      'phone': _phone,
      'category': _category.index,
      'paymentStatus': _paymentStatus.index,
      'registrationFee': _registrationFee,
      'finishTimeSeconds': _finishTimeSeconds,
      'isActive': _isActive,
    };
  }

  factory Participant.fromMap(Map<String, dynamic> map) {
    return Participant(
      id: map['id'] as int,
      name: map['name'] as String,
      age: map['age'] as int,
      phone: map['phone'] as String,
      category: Category.values[map['category'] as int],
      paymentStatus: PaymentStatus.values[map['paymentStatus'] as int],
      registrationFee: (map['registrationFee'] as num).toDouble(),
      finishTimeSeconds: map['finishTimeSeconds'] as int?,
      isActive: map['isActive'] as bool,
    );
  }

  
  Uint8List toBytes() {
    final nameBytes = utf8.encode(_name);
    final phoneBytes = utf8.encode(_phone);
    final hasFinish = _finishTimeSeconds != null ? 1 : 0;
    final finishSize = hasFinish == 1 ? 4 : 0;

    final totalSize = 4 +
        4 + nameBytes.length +
        4 +
        4 + phoneBytes.length +
        1 + 1 + 8 + 1 + 1 +
        finishSize;

    final buffer = ByteData(totalSize);
    int offset = 0;

    buffer.setInt32(offset, _id, Endian.big);
    offset += 4;

    buffer.setInt32(offset, nameBytes.length, Endian.big);
    offset += 4;
    for (final b in nameBytes) {
      buffer.setUint8(offset, b);
      offset++;
    }

    buffer.setInt32(offset, _age, Endian.big);
    offset += 4;

    buffer.setInt32(offset, phoneBytes.length, Endian.big);
    offset += 4;
    for (final b in phoneBytes) {
      buffer.setUint8(offset, b);
      offset++;
    }

    buffer.setUint8(offset, _category.index);
    offset++;

    buffer.setUint8(offset, _paymentStatus.index);
    offset++;

    buffer.setFloat64(offset, _registrationFee, Endian.big);
    offset += 8;

    buffer.setUint8(offset, _isActive ? 1 : 0);
    offset++;

    buffer.setUint8(offset, hasFinish);
    offset++;

    if (hasFinish == 1) {
      buffer.setInt32(offset, _finishTimeSeconds!, Endian.big);
    }

    return buffer.buffer.asUint8List();
  }

  factory Participant.fromBytes(Uint8List bytes) {
    final buffer = ByteData.sublistView(bytes);
    int offset = 0;

    final id = buffer.getInt32(offset, Endian.big);
    offset += 4;

    final nameLen = buffer.getInt32(offset, Endian.big);
    offset += 4;
    final name = utf8.decode(bytes.sublist(offset, offset + nameLen));
    offset += nameLen;

    final age = buffer.getInt32(offset, Endian.big);
    offset += 4;

    final phoneLen = buffer.getInt32(offset, Endian.big);
    offset += 4;
    final phone = utf8.decode(bytes.sublist(offset, offset + phoneLen));
    offset += phoneLen;

    final category = Category.values[buffer.getUint8(offset)];
    offset++;

    final paymentStatus = PaymentStatus.values[buffer.getUint8(offset)];
    offset++;

    final registrationFee = buffer.getFloat64(offset, Endian.big);
    offset += 8;

    final isActive = buffer.getUint8(offset) == 1;
    offset++;

    final hasFinish = buffer.getUint8(offset);
    offset++;

    int? finishTimeSeconds;
    if (hasFinish == 1) {
      finishTimeSeconds = buffer.getInt32(offset, Endian.big);
    }

    return Participant(
      id: id,
      name: name,
      age: age,
      phone: phone,
      category: category,
      paymentStatus: paymentStatus,
      registrationFee: registrationFee,
      finishTimeSeconds: finishTimeSeconds,
      isActive: isActive,
    );
  }

  String formatFinishTime() {
    if (_finishTimeSeconds == null) {
      return 'Не финишировал';
    }
    final h = _finishTimeSeconds! ~/ 3600;
    final m = (_finishTimeSeconds! % 3600) ~/ 60;
    final s = _finishTimeSeconds! % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  bool operator ==(Object other) {
    if (other is Participant) {
      return other._id == _id;
    }
    return false;
  }

  @override
  int get hashCode {
    return _id.hashCode;
  }

  @override
  String toString() {
    return 'Participant(id=$_id, name=$_name, age=$_age, phone=$_phone, '
        'category=${_category.label}, payment=${_paymentStatus.label}, '
        'fee=$_registrationFee, finish=${formatFinishTime()}, active=$_isActive)';
  }
}
