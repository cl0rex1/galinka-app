import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' show Chacha20, Ed25519, SecretBox, SecretKey, Signature, SimplePublicKey, KeyPairType;
import 'package:openmls/openmls.dart';

import 'api.dart';
import 'keys.dart';
import 'store.dart';

typedef SecureAsk = Future<dynamic> Function(String method, String path, {Map<String, String>? query, Object? body});

/// Зашифрованные чаты (MLS). Вся работа с openmls — только здесь, чтобы библиотеку можно было заменить.
///
/// Чат — группа MLS, её участники — устройства. Сервер выстраивает всё, что в группе происходит, в один ряд ([sync]
/// проходит его по порядку) и на каждую версию принимает одно изменение состава.
/// Кому верить, сервер не решает: имя устройства в группе несёт подпись главного ключа его хозяина, а главный ключ
/// собеседника запоминается при первой встрече. Перед каждой отправкой состав сверяется: чужое устройство исключается.
///
/// Расшифровать сообщение можно один раз, поэтому содержание сразу ложится в [Store], а его копия, закрытая ключом
/// архива, — на сервер: её прочитает следующее устройство этого же человека.
class Secure {
  Secure._(this._me, this._keys, this._store, this._ask, this._engine);

  final String _me;
  final DeviceKeys _keys;
  final Store _store;
  final SecureAsk _ask;
  final MlsEngine _engine;

  static const _suite = MlsCiphersuite.mls128DhkemX25519Chacha20Poly1305Sha256Ed25519;
  static const _config = MlsGroupConfig(
    ciphersuite: _suite,
    wireFormatPolicy: MlsWireFormatPolicy.ciphertext,
    useRatchetTreeExtension: true,
    maxPastEpochs: 3,
    paddingSize: 256,
    senderRatchetMaxOutOfOrder: 32,
    senderRatchetMaxForwardDistance: 1000,
    numberOfResumptionPsks: 0,
  );

  /// Явно: иначе библиотека объявляет и экспериментальные наборы.
  static final _caps = MlsCapabilities(
    versions: Uint16List.fromList([1]),
    ciphersuites: Uint16List.fromList([3]),
    extensions: Uint16List(0),
    proposals: Uint16List(0),
    credentials: Uint16List.fromList([1]),
  );

  static Future<void>? _library;

  static Future<Secure> open({required String me, required DeviceKeys keys, required Store store, required SecureAsk ask}) async {
    await (_library ??= Openmls.init());
    final engine = await MlsEngine.create(dbPath: store.groups, encryptionKey: keys.groups);
    final s = Secure._(me, keys, store, ask, engine);
    try {
      await s._packages();
      return s;
    } catch (_) {
      await engine.close();
      rethrow;
    }
  }

  bool _closed = false;

  /// Дождаться начатого и отпустить базу групп.
  Future<void> close() async {
    _closed = true;
    await Future.wait(_lanes.values.toList()).catchError((_) => const <void>[]);
    await _engine.close();
  }

  late final _signer = serializeSigner(ciphersuite: _suite, privateKey: _keys.seed, publicKey: _keys.public);
  late final _name = utf8.encode([_me, _keys.id, base64Encode(_keys.signature)].join('\n'));

  static List<int> _group(String chat) => utf8.encode(chat);

  // ——— Пакеты ключей: ими устройство добавляют в чат, пока оно не в сети ———

  static const _stock = 50;

  Future<void> _packages() async {
    Future<String> make({bool last = false}) async => base64Encode((await _engine.createKeyPackageWithOptions(
          ciphersuite: _suite,
          signerBytes: _signer,
          credentialIdentity: _name,
          signerPublicKey: _keys.public,
          options: KeyPackageOptions(lastResort: last, capabilities: _caps),
        ))
            .keyPackageBytes);
    final devices = (await _ask('GET', '/me/keys') as Json)['devices'] as List;
    final mine = devices.cast<Json>().where((d) => d['id'] == _keys.id).firstOrNull;
    // Пакет годен около трёх месяцев, меняем раз в месяц. Отметка лежит рядом с базой групп и пропадает вместе с ней:
    // пакеты, к которым потеряны закрытые ключи, тоже заменятся.
    final made = DateTime.tryParse(_store.note('packages') ?? ''), old = made == null || DateTime.now().difference(made).inDays >= 30;
    final fresh = old || mine?['ready'] != true, left = fresh ? 0 : mine!['packages'] as int;
    if (!fresh && left > _stock ~/ 2) return;
    await _ask('POST', '/me/packages', body: {
      'packages': [for (var i = left; i < _stock; i++) await make()],
      if (fresh) 'lastResort': await make(last: true),
    });
    if (fresh) _store.setNote('packages', DateTime.now().toUtc().toIso8601String());
  }

  // ——— Кто есть кто ———

  final _known = <String, ({String user, String device})?>{};

  /// Чьё это устройство; null — подпись главного ключа не сошлась, верить ему нельзя.
  Future<({String user, String device})?> _who(List<int> credential, List<int> key) async {
    final id = '${base64Encode(credential)}/${base64Encode(key)}';
    if (_known[id] case final known?) return known;
    final List<String> parts;
    try {
      parts = utf8.decode(MlsCredential.deserialize(bytes: credential).identity()).split('\n');
      if (parts.length != 3) return null;
      final [user, device, signature] = parts;
      final master = user == _me ? base64Encode(_keys.master) : _store.note('master:$user');
      if (master == null) return null;
      final ok = await Ed25519().verify(
        utf8.encode(['galinka-device-v1', user, device, base64Encode(key)].join('\n')),
        signature: Signature(base64Decode(signature), publicKey: SimplePublicKey(base64Decode(master), type: KeyPairType.ed25519)),
      );
      return ok ? _known[id] = (user: user, device: device) : null;
    } catch (_) {
      return null; // что угодно вместо имени устройства
    }
  }

  // ——— Очередь чата ———

  final _lanes = <String, Future<void>>{};

  /// Действия с одной группой — строго по одному.
  Future<T> _alone<T>(String chat, Future<T> Function() f) {
    final before = _lanes[chat] ?? Future<void>.value();
    final out = before.then((_) async {
      if (_closed) throw const ApiError(0, 'Вы вышли из аккаунта.');
      try {
        return await f();
      } on ApiError {
        rethrow;
      } catch (_) {
        _settled.remove(chat);
        throw const ApiError(500, 'Не получилось зашифровать. Попробуйте ещё раз.');
      }
    });
    _lanes[chat] = out.then<void>((_) {}, onError: (_) {});
    return out;
  }

  Future<bool> _has(String chat) async {
    try {
      if (await _engine.groupIsActive(groupIdBytes: _group(chat))) return true;
      await _engine.deleteGroup(groupIdBytes: _group(chat)); // нас исключили
    } catch (_) {}
    return false;
  }

  Future<int> _epoch(String chat) async => (await _engine.groupEpoch(groupIdBytes: _group(chat))).toInt();

  // ——— Приём ———

  /// Прочитать всё новое в чате. Ошибка сети — исключением; сообщение, которое не открылось, пропускается.
  Future<void> sync(String chat) async {
    await _alone(chat, () => _sync(chat));
    unawaited(_archive().catchError((_) {})); // не ушло — уйдёт в следующий раз
  }

  /// Чаты, где с запуска приложения уже разобрались, приняли ли наше прошлое изменение состава.
  final _settled = <String>{};

  /// Вернёт ответ сервера о нынешнем составе.
  Future<Json> _sync(String chat) async {
    final g = _group(chat);
    while (true) {
      final after = _store.cursor(chat);
      final r = await _ask('GET', '/chats/$chat/secure', query: {'after': '$after'}) as Json;
      if (r['encrypted'] != true) return r;
      _store.setCursor(chat, after);
      for (final MapEntry(key: user, value: master) in (r['masters'] as Json).entries) {
        // Запоминаем при первой встрече. Другой ключ того же человека не принимаем: сменить его пока нельзя, значит, это подмена.
        if (user != _me && _store.note('master:$user') == null) _store.setNote('master:$user', master as String);
      }
      var inside = await _has(chat);
      if (r['welcome'] case final Json w when !inside) {
        try {
          await _engine.joinGroupFromWelcomeWithOptions(
              config: _config, welcomeBytes: base64Decode(w['data'] as String), signerBytes: _signer, skipLifetimeValidation: true);
          _store.setCursor(chat, w['n'] as int);
          continue;
        } catch (_) {
          // Ключа к приглашению уже нет: вернёмся в группу сами.
        }
      }
      var again = r['more'] == true, broken = false;
      for (final e in (r['entries'] as List).cast<Json>()) {
        if (inside && !broken) {
          try {
            await _take(chat, g, e);
          } on _Broken {
            broken = true;
          }
        }
        _absorb(chat, e['message'] as String?, e['sealed'] as Json?, await _unseal(e['message'] as String?, e['sealed'] as Json?));
        _store.setCursor(chat, e['n'] as int);
        if (inside && !await _has(chat)) {
          inside = false;
          again = true; // нас исключили; может быть, дальше ждёт новое приглашение
          break;
        }
      }
      if (again) continue;
      if (inside && (broken || await _epoch(chat) != r['epoch'])) inside = false;
      // Сервер считает нас участником, а группы у нас нет: потеряна или отстала.
      if (!inside && r['inside'] == true) {
        await _rejoin(chat);
        continue;
      }
      if (inside && _settled.add(chat)) await _engine.clearPendingCommit(groupIdBytes: g);
      return r;
    }
  }

  /// Одна запись из ряда: изменение состава или сообщение.
  Future<void> _take(String chat, List<int> g, Json e) async {
    final own = e['device'] == _keys.id, message = e['message'] as String?, data = base64Decode(e['data'] as String);
    if (message == null) {
      if (await _epoch(chat) > (e['epoch'] as int)) return; // уже применено: остановились перед самой отметкой
      try {
        own ? await _engine.mergePendingCommit(groupIdBytes: g) : await _engine.processMessage(groupIdBytes: g, messageBytes: data);
      } catch (_) {
        throw _Broken();
      }
      return;
    }
    if (own) return; // своё не расшифровать, его копия — в архиве
    try {
      // Сначала посмотреть и сохранить: после processMessage ключа больше нет.
      final m = await _engine.inspectMessage(groupIdBytes: g, messageBytes: data);
      final body = m.applicationMessage, credential = m.senderCredential;
      if (body == null || credential == null) return;
      final leaf = (await _engine.groupMembers(groupIdBytes: g)).where((x) => x.index == m.senderIndex).firstOrNull;
      final from = leaf == null ? null : await _who(credential, leaf.signatureKey);
      if (from != null) await _apply(chat, message, e['n'] as int, from.user, jsonDecode(utf8.decode(body)) as Json, e['sealed'] as Json?);
      await _engine.processMessage(groupIdBytes: g, messageBytes: data);
    } on ApiError {
      rethrow;
    } catch (_) {
      // Испорчено, повторено или прочитано перед прошлой остановкой. Остальные сообщения это не держит.
    }
  }

  /// Содержание сообщения [id], которое прислал [from]: новое, правка или реакция.
  Future<void> _apply(String chat, String id, int n, String from, Json p, Json? sealed) async {
    // Номер сообщения — внутри зашифрованного: сервер не выдаст одно за другое.
    if (p['id'] == id) {
      if (_store.secret(id) != null) return;
      final reply = p['reply'] as Json?;
      return _store.keep(id, chat, n, {
        'from': from,
        'body': p['body'] as String,
        if (p['file'] case final Json f) 'file': cleanFile(f),
        if (reply != null) 'reply': {for (final k in ['id', 'from', 'name', 'text']) k: reply[k] as String},
        if (p['fwd'] case final String fwd) 'fwd': fwd,
      });
    }
    if (p['on'] != id) return;
    _absorb(chat, id, sealed, await _unseal(id, sealed));
    final was = _store.secret(id);
    final now = _changed(was?.data, from, p);
    if (now != null) _store.keep(id, chat, was == null || n > was.n ? n : was.n, now);
  }

  /// Описание вложения прислал собеседник, а не сервер Galinka, поэтому оставляем только известное и проверенное.
  static Json cleanFile(Json f) {
    final id = f['id'] as String, key = f['key'] as String, name = f['name'] as String, size = f['size'] as int;
    if (!RegExp(r'^[0-9a-f-]{36}$').hasMatch(id) || base64Decode(key).length != 32 || size < 0) throw const FormatException();
    final plain = name.replaceAll(RegExp(r'[\x00-\x1f\x7f/\\]'), '_');
    final thumb = f['thumb'], wave = f['waveform'], seconds = f['seconds'];
    var small = thumb is String && thumb.length <= 4000 && thumb.startsWith('data:image/');
    if (small) {
      try {
        base64Decode(thumb.substring(thumb.indexOf(',') + 1));
      } on FormatException {
        small = false;
      }
    }
    return {
      'id': id,
      'key': key,
      'size': size,
      'name': plain.isEmpty ? 'Файл' : plain.substring(0, math.min(180, plain.length)),
      'mime': '${f['mime'] ?? ''}',
      'as_file': f['as_file'] == true,
      for (final k in ['width', 'height'])
        if (f[k] case final int v when v > 0) k: v,
      if (small) 'thumb': thumb,
      if (wave is List && wave.length <= 200) 'waveform': [for (final v in wave) v is num ? v.round().clamp(0, 31) : 0],
      if (seconds is int && seconds > 0) 'seconds': seconds,
    };
  }

  /// Правка и реакция затрагивают разное, поэтому их порядок не важен. null — менять нельзя или нечего.
  static Json? _changed(Json? was, String from, Json p) {
    if (p['body'] case final String body) {
      if (was == null) return {'from': from, 'body': body, 'edited': true};
      return was['from'] == from ? {...was, 'body': body, 'edited': true} : null;
    }
    final emoji = p['react'] as String;
    if (was == null || emoji.length > 16) return null;
    return {
      ...was,
      'reactions': {...?was['reactions'] as Json?, from: emoji}..removeWhere((_, e) => e == ''),
    };
  }

  // ——— Архив ———

  static final _box = Chacha20.poly1305Aead();

  List<int> _aad(String id) => utf8.encode('galinka-archive-v1\n$_me\n$id');

  Future<String> _seal(String id, Json data) async =>
      base64Encode((await _box.encrypt(utf8.encode(jsonEncode(data)), secretKey: SecretKey(_keys.archive), aad: _aad(id))).concatenation());

  Future<Json?> _unseal(String? id, Json? sealed) async {
    if (id == null || sealed == null) return null;
    if (_store.secret(id) case final known? when known.n >= (sealed['n'] as int)) return null;
    try {
      final box = SecretBox.fromConcatenation(base64Decode(sealed['data'] as String), nonceLength: 12, macLength: 16);
      return jsonDecode(utf8.decode(await _box.decrypt(box, secretKey: SecretKey(_keys.archive), aad: _aad(id)))) as Json;
    } catch (_) {
      return null; // подделка или порча
    }
  }

  void _absorb(String chat, String? id, Json? sealed, Json? data) {
    if (data != null) _store.keep(id!, chat, sealed!['n'] as int, data, kept: true);
  }

  bool _archiving = false;

  Future<void> _archive() async {
    if (_archiving) return;
    _archiving = true;
    try {
      while (!_closed) {
        final rows = _store.unkept;
        if (rows.isEmpty) return;
        await _ask('POST', '/me/archive', body: {
          'items': [for (final r in rows) {'id': r.id, 'n': r.n, 'data': await _seal(r.id, r.data)}],
        });
        for (final r in rows) {
          _store.setKept(r.id, r.n);
        }
      }
    } finally {
      _archiving = false;
    }
  }

  /// Строка сообщения с сервера — с расшифрованным содержанием. [locked] в ответе — открыть не удалось.
  Future<Json> read(Json m, {String? chat}) async {
    if (m['secure'] != true) return m;
    final id = m['id'] as String, sealed = m['sealed'] as Json?;
    _absorb(chat ?? m['chat_id'] as String, id, sealed, await _unseal(id, sealed));
    final c = _store.secret(id)?.data, sender = m['sender_id'];
    // Автора называет шифр. Сервер приписал сообщение другому — не показываем.
    if (c == null || sender != null && sender != c['from']) return {...m, 'locked': true, 'file': null}..remove('sealed');
    final reply = c['reply'] as Json?, reactions = c['reactions'] as Json? ?? const {};
    return {
      ...m,
      'body': c['body'],
      'file': c['file'],
      if (c['edited'] == true) 'edited_at': m['edited_at'] ?? m['created_at'],
      'forwarded_from': c['fwd'],
      'reply': reply == null
          ? null
          : {
              'id': reply['id'],
              'body': switch (_store.secret(reply['id'] as String)?.data['body']) { final String now when now != '' => now, _ => reply['text'] },
              'sender': {'id': reply['from'], 'name': reply['name']},
            },
      'reactions': [
        for (final e in {...reactions.values}) {'emoji': e, 'count': reactions.values.where((x) => x == e).length, 'mine': reactions[_me] == e},
      ],
    }..remove('sealed');
  }

  // ——— Состав ———

  List<String> _ids(Iterable<({String user, String device})?> all) => {for (final w in all) ?w?.device}.toList();

  /// Вернуться в группу самим, по её открытому состоянию. Так же входит устройство, которое ещё никто не добавил.
  Future<void> _rejoin(String chat) async {
    final g = _group(chat);
    for (var n = 0; n < 5; n++) {
      final at = await _ask('GET', '/chats/$chat/secure/info') as Json;
      final joined = await _engine.joinGroupExternalCommitV2(
        config: _config,
        groupInfoBytes: base64Decode(at['info'] as String),
        signerBytes: _signer,
        credentialIdentity: _name,
        signerPublicKey: _keys.public,
        skipLifetimeValidation: true,
        replaceStoredGroup: true,
      );
      final devices = _ids([for (final m in await _engine.groupMembers(groupIdBytes: g)) await _who(m.credential, m.signatureKey)]);
      try {
        final r = await _ask('POST', '/chats/$chat/secure/commits', body: {
          'epoch': at['epoch'],
          'data': base64Encode(joined.commit),
          'info': base64Encode(await _engine.exportGroupInfo(groupIdBytes: g, signerBytes: _signer)),
          'devices': devices,
        }) as Json;
        return _store.setCursor(chat, r['n'] as int);
      } on ApiError catch (e) {
        await _engine.deleteGroup(groupIdBytes: g); // сервер эту версию не принял или не ответил
        if (e.status != 409) rethrow;
      }
    }
    throw _busy;
  }

  static const _busy = ApiError(409, 'Состав чата сейчас меняется. Попробуйте ещё раз.');

  /// Привести состав группы к тому, каким он должен быть: добавить недостающие устройства, исключить лишние и неподписанные.
  /// true — что-то изменилось, нужно сверить ещё раз.
  Future<bool> _tidy(String chat, Json at) async {
    final g = _group(chat), me = await _engine.groupOwnIndex(groupIdBytes: g);
    final wanted = {for (final d in (at['devices'] as List).cast<Json>()) d['id'] as String: d['user'] as String};
    final stay = <String>{}, out = <int>[];
    for (final m in await _engine.groupMembers(groupIdBytes: g)) {
      final who = await _who(m.credential, m.signatureKey);
      final fits = who != null && wanted[who.device] == who.user && stay.add(who.device);
      if (!fits && m.index != me) out.add(m.index);
    }
    final add = [for (final id in wanted.keys) if (!stay.contains(id) && id != _keys.id) id];
    if (add.isEmpty && out.isEmpty) return false;
    final packages = add.isEmpty
        ? const <Json>[]
        : ((await _ask('POST', '/chats/$chat/secure/packages', body: {'devices': add}) as Json)['packages'] as List).cast<Json>();
    if (packages.isEmpty && out.isEmpty) throw _busy;
    final c = await _engine.flexibleCommit(
      groupIdBytes: g,
      signerBytes: _signer,
      options: FlexibleCommitOptions(
        addKeyPackages: [for (final p in packages) base64Decode(p['data'] as String)],
        removeIndices: Uint32List.fromList(out),
        forceSelfUpdate: false,
        consumePendingProposals: false,
        createGroupInfo: true,
        useRatchetTreeExtension: true,
        // Иначе изменение применится сразу, не дожидаясь, примет ли его сервер.
        keepPending: true,
      ),
    );
    final added = [for (final p in packages) p['device'] as String];
    try {
      await _ask('POST', '/chats/$chat/secure/commits', body: {
        'epoch': await _epoch(chat),
        'data': base64Encode(c.commit),
        'info': base64Encode(c.groupInfo!),
        'devices': [...stay, if (!stay.contains(_keys.id)) _keys.id, ...added],
        'added': added,
        if (c.welcome case final w?) 'welcome': base64Encode(w),
      });
      // Своё изменение применит следующий sync — на его месте в ряду.
    } on ApiError catch (e) {
      if (e.status == 409) {
        await _engine.clearPendingCommit(groupIdBytes: g); // кто-то успел раньше
      } else {
        _settled.remove(chat); // неизвестно, дошло ли: узнаем из ряда
        rethrow;
      }
    }
    return true;
  }

  // ——— Отправка ———

  /// Включить шифрование чата, навсегда. Если собеседник успел раньше — тоже хорошо.
  Future<void> enable(String chat) => _alone(chat, () async {
        final g = _group(chat);
        if (await _has(chat)) await _engine.deleteGroup(groupIdBytes: g); // от прошлой попытки без ответа
        await _engine.createGroupWithBuilder(
            config: _config, signerBytes: _signer, credentialIdentity: _name, signerPublicKey: _keys.public, groupId: Uint8List.fromList(g), capabilities: _caps);
        try {
          await _ask('POST', '/chats/$chat/secure',
              body: {'info': base64Encode(await _engine.exportGroupInfo(groupIdBytes: g, signerBytes: _signer))});
        } on ApiError catch (e) {
          if (e.status != 0) await _engine.deleteGroup(groupIdBytes: g);
          if (e.status != 409) rethrow;
        }
      });

  /// Собрать запрос [post], зашифровав его части для нынешнего состава. Сервер принимает только то, что прочитают все устройства чата и никто сверх того:
  /// на отказ догоняем ряд, поправляем состав и повторяем.
  Future<dynamic> _deliver(String chat, Future<dynamic> Function(Future<Json> Function(String id, Json p, Json archive) lock) post) async {
    for (var n = 0; n < 6; n++) {
      if (n > 0 || !_settled.contains(chat) || !await _has(chat)) {
        for (var k = 0;; k++) {
          if (k == 6) throw _busy;
          final at = await _sync(chat);
          if (at['encrypted'] != true) throw const ApiError(409, 'Сервер не знает, что этот чат зашифрован. Сообщение не отправлено.');
          if (!await _has(chat)) {
            await _rejoin(chat);
          } else if (!await _tidy(chat, at)) {
            break;
          }
        }
      }
      try {
        return await post((id, p, archive) async => {
              'epoch': await _epoch(chat),
              'data': base64Encode((await _engine.createMessage(groupIdBytes: _group(chat), signerBytes: _signer, message: utf8.encode(jsonEncode(p)))).ciphertext),
              'archive': await _seal(id, archive),
            });
      } on ApiError catch (e) {
        if (e.status != 409) rethrow;
      }
    }
    throw _busy;
  }

  /// Отправить сообщение. [id] придумывает отправитель: он же — номер сообщения на сервере.
  /// [files] — вложения: каждое едет своим сообщением, уходят все вместе. Ответ — в первом, текст — в последнем, с номером [id].
  Future<Json> send(String chat, String id, {required String body, Json? reply, String? fwd, List<({String id, Json file})> files = const []}) => _alone(chat, () async {
        final parts = <(String, Json)>[
          for (final (i, f) in files.indexed)
            if (i < files.length - 1) (f.id, {'body': '', 'file': f.file, if (i == 0) 'reply': ?reply, 'fwd': ?fwd}),
          (id, {'body': body, if (files.isNotEmpty) 'file': files.last.file, if (files.length < 2) 'reply': ?reply, 'fwd': ?fwd}),
        ];
        final r = await _deliver(chat, (lock) async {
          final all = [
            for (final (id, c) in parts)
              {'nonce': id, 'fileId': ?(c['file'] as Json?)?['id'], 'secure': await lock(id, {'id': id, ...c}, {'from': _me, ...c})},
          ];
          return _ask('POST', '/chats/$chat/messages', body: {...all.last, if (all.length > 1) 'before': all.sublist(0, all.length - 1)});
        });
        for (final (id, c) in parts) {
          if (_store.secret(id) == null) _store.keep(id, chat, 0, {'from': _me, ...c}, kept: true);
        }
        return r as Json;
      });

  Future<void> _change(String chat, String id, Json p) => _alone(chat, () async {
        Json next() => _changed(_store.secret(id)?.data, _me, p) ?? (throw const ApiError(400, 'Это сообщение не изменить: оно не расшифровано.'));
        next();
        final r = await _deliver(
            chat, (lock) async => _ask('POST', '/chats/$chat/secure/events', body: {'on': id, ...await lock(id, {'on': id, ...p}, next())})) as Json;
        _store.keep(id, chat, r['n'] as int, next(), kept: true);
      });

  Future<void> edit(String chat, String id, String body) => _change(chat, id, {'body': body});

  /// Пустая строка снимает реакцию: у человека она одна.
  Future<void> react(String chat, String id, String emoji) => _change(chat, id, {'react': emoji});
}

/// Наша копия группы разошлась с остальными.
class _Broken implements Exception {}
