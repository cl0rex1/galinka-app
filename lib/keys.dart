import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api.dart';

enum KeyState {
  /// Сервер ещё не ответил или о ключах не знает.
  unknown,

  /// Ключи аккаунта создали на другом устройстве: нужен код восстановления.
  locked,

  /// Ключи на месте, устройство подписано.
  ready,
}

/// Всё, что нужно шифрованию чатов от ключей: устройство с подписью главного ключа, открытый главный ключ,
/// ключ архива и ключ базы групп.
typedef DeviceKeys = ({String id, List<int> seed, List<int> public, List<int> signature, List<int> master, List<int> archive, List<int> groups});

typedef Ask = Future<dynamic> Function(String method, String path, {Object? body});

/// Ключи сквозного шифрования этого устройства.
/// Главный ключ аккаунта создаёт первое устройство, и им подписаны все остальные: сервер не подсунет своё незаметно.
/// Копия главного ключа и ключа архива лежит на сервере запечатанной; открывает её только [code].
class Keys extends ChangeNotifier {
  Keys(this._user, this._ask);

  final String _user;
  final Ask _ask;

  static const _name = 'keys', _secure = FlutterSecureStorage();
  static final _sign = Ed25519(), _seal = Chacha20.poly1305Aead();

  KeyState state = KeyState.unknown;

  Json? _mine;

  /// Код восстановления. Хранится на устройстве рядом с ключами, которые он открывает, поэтому показать его можно всегда.
  String? get code => state == KeyState.ready ? _mine!['code'] as String : null;

  /// Человек сказал, что записал код.
  bool get saved => _mine?['saved'] == true;

  Future<void> markSaved() async {
    await _keep(_mine!..['saved'] = true);
    _tell();
  }

  static Future<void> forget() => _secure.delete(key: _name);

  bool _gone = false;

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  void _tell() {
    if (!_gone) notifyListeners();
  }

  void _become(KeyState to) {
    state = to;
    _tell();
  }

  Future<void>? _busy;

  /// Сверить ключи с сервером: создать, если их нет ни у кого, и подписать это устройство. Повторять можно сколько угодно.
  Future<void> sync() => _busy ??= _sync().whenComplete(() => _busy = null);

  Future<void> _sync() async {
    final there = await _ask('GET', '/me/keys');
    if (there is! Json || !there.containsKey('master')) return;
    if (_mine == null) {
      final kept = await _secure.read(key: _name);
      // Остаток прежнего аккаунта не подходит.
      if (kept != null) {
        final data = jsonDecode(kept) as Json;
        if (data['user'] == _user) _mine = data;
      }
    }
    if (_gone) return;
    final master = there['master'] as String?;
    if (master == null) return _create();
    if (_mine == null || await _public(_mine!['master']) != master) return _become(KeyState.locked);
    final device = _mine!['device'] as String;
    if (!(there['devices'] as List).any((d) => d['id'] == device && d['current'] == true)) {
      await _ask('POST', '/me/devices', body: await _device());
    }
    _become(KeyState.ready);
  }

  Future<void> _create() async {
    // Сначала на диск: если ответ сервера потеряется, следующая сверка узнает свои ключи.
    final mine = _mine ??= {
      'user': _user,
      'master': _random(32),
      'archive': _random(32),
      'code': RecoveryCode.make(),
      ..._newDevice(),
    };
    await _keep(mine);
    if (_gone) return;
    final box = await _seal.encrypt(
      utf8.encode(jsonEncode({'master': mine['master'], 'archive': mine['archive']})),
      secretKey: await _codeKey(mine['code'] as String),
      aad: utf8.encode(_user),
    );
    try {
      await _ask('POST', '/me/keys', body: {
        'master': await _public(mine['master']),
        'backup': base64Encode(box.concatenation()),
        'device': await _device(),
      });
    } on ApiError catch (e) {
      if (e.status != 409) rethrow;
      // Другое устройство успело раньше: наши ключи никто не видел.
      _mine = null;
      await forget();
      return _become(KeyState.locked);
    }
    _become(KeyState.ready);
  }

  /// Открыть копию ключей кодом с другого устройства. false — код не подошёл.
  Future<bool> unlock(String typed) async {
    final code = RecoveryCode.read(typed);
    if (code == null) return false;
    final there = await _ask('GET', '/me/keys') as Json;
    final Json open;
    try {
      final box = SecretBox.fromConcatenation(base64Decode(there['backup'] as String), nonceLength: 12, macLength: 16);
      open = jsonDecode(utf8.decode(await _seal.decrypt(box, secretKey: await _codeKey(code), aad: utf8.encode(_user)))) as Json;
    } on SecretBoxAuthenticationError {
      return false;
    }
    // Копию и открытый ключ прислал сервер: они должны быть от одного и того же.
    if (await _public(open['master']) != there['master']) return false;
    final mine = {'user': _user, 'master': open['master'], 'archive': open['archive'], 'code': code, 'saved': true, ..._newDevice()}; // ввёл — значит, где-то записан
    await _keep(mine);
    if (_gone) return true;
    _mine = mine;
    await sync();
    return true;
  }

  /// Ключи этого устройства; null, пока оно не готово.
  Future<DeviceKeys?> get device async {
    final mine = _mine;
    if (state != KeyState.ready || mine == null) return null;
    if (mine['groups'] == null) await _keep(mine..['groups'] = _random(32)); // ключи созданы до зашифрованных чатов
    final d = await _device();
    return (
      id: d['id'] as String,
      seed: base64Decode(mine['device_key'] as String),
      public: base64Decode(d['key'] as String),
      signature: base64Decode(d['signature'] as String),
      master: base64Decode(await _public(mine['master'])),
      archive: base64Decode(mine['archive'] as String),
      groups: base64Decode(mine['groups'] as String),
    );
  }

  static Future<void> _keep(Json mine) => _secure.write(key: _name, value: jsonEncode(mine));

  static String _random(int n) => base64Encode(SecretKeyData.random(length: n).bytes);

  static Json _newDevice() {
    final b = SecretKeyData.random(length: 16).bytes.toList();
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return {
      'device': '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}',
      'device_key': _random(32),
      'groups': _random(32),
    };
  }

  static Future<SimpleKeyPair> _pair(Object? seed) => _sign.newKeyPairFromSeed(base64Decode(seed! as String));

  static Future<String> _public(Object? seed) async => base64Encode((await (await _pair(seed)).extractPublicKey()).bytes);

  Future<Json> _device() async {
    final id = _mine!['device'] as String, key = await _public(_mine!['device_key']);
    final signature = await _sign.sign(utf8.encode(['galinka-device-v1', _user, id, key].join('\n')), keyPair: await _pair(_mine!['master']));
    return {'id': id, 'key': key, 'signature': base64Encode(signature.bytes)};
  }

  // В коде 128 случайных бит: перебрать его нельзя, поэтому медленная функция, как для паролей, не нужна.
  Future<SecretKey> _codeKey(String code) => Hkdf(hmac: Hmac.sha256(), outputLength: 32)
      .deriveKey(secretKey: SecretKey(utf8.encode(code)), nonce: utf8.encode(_user), info: utf8.encode('galinka-backup-v1'));
}

/// Код восстановления: 28 знаков без похожих друг на друга букв. 128 случайных бит и 12 проверочных:
/// опечатка видна сразу, до обращения к серверу.
abstract final class RecoveryCode {
  static const _abc = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  static String make() => _write(SecretKeyData.random(length: 16).bytes);

  static String _write(List<int> secret) {
    final sum = Sha256().toSync().hashSync(secret).bytes;
    var n = BigInt.zero;
    for (final b in secret) {
      n = n << 8 | BigInt.from(b);
    }
    n = n << 12 | BigInt.from(sum[0] << 4 | sum[1] >> 4);
    return [for (var i = 27; i >= 0; i--) _abc[(n >> i * 5 & BigInt.from(31)).toInt()]].join();
  }

  /// Набранное человеком: пробелы, регистр и русские буквы вместо таких же латинских не мешают. null — опечатка.
  static String? read(String typed) {
    const same = {'O': '0', 'I': '1', 'L': '1', 'А': 'A', 'В': 'B', 'С': 'C', 'Е': 'E', 'Н': 'H', 'К': 'K', 'М': 'M', 'О': '0', 'Р': 'P', 'Т': 'T', 'Х': 'X', 'У': 'Y'};
    final text = typed.toUpperCase().replaceAll(RegExp(r'[\s\-–—]'), '').split('').map((c) => same[c] ?? c).join();
    if (text.length != 28) return null;
    var n = BigInt.zero;
    for (final c in text.split('')) {
      final v = _abc.indexOf(c);
      if (v < 0) return null;
      n = n << 5 | BigInt.from(v);
    }
    n >>= 12;
    final secret = [for (var i = 15; i >= 0; i--) (n >> i * 8 & BigInt.from(255)).toInt()];
    return _write(secret) == text ? text : null;
  }

  /// Семь групп по четыре знака.
  static List<String> groups(String code) => [for (var i = 0; i < code.length; i += 4) code.substring(i, i + 4)];
}
