import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import 'invite_storage_native.dart'
    if (dart.library.js_interop) 'invite_storage_web.dart' as storage;

/// Holds explicit invite consent in this tab or briefly in the native keystore.
///
/// It is a [ChangeNotifier] because a link can arrive while the screen that
/// cares about it is already on top. The router cannot help there: a redirect
/// that resolves back to the location already showing produces an equal
/// `RouteMatchList`, and `GoRouterDelegate.setNewRoutePath` returns early
/// without notifying — no rebuild, no re-run of the route builder. Screens whose
/// UI depends on invite mode listen here instead.
@lazySingleton
class InviteTokenStore extends ChangeNotifier {
  static const _key = 'pilah.accepted_invite';
  static const _ttl = Duration(minutes: 15);

  String? _token;
  String? _bankName;
  String? _accountId;
  int? _expires;
  int _revision = 0;
  bool _mayBeStored = true;
  Future<void>? _storageQueue;

  String? get token => _token;
  String? get bankName => _bankName;

  bool get hasToken => _token?.isNotEmpty ?? false;

  Future<bool> accept(String token, String bankName,
      {String? accountId}) async {
    final revision = ++_revision;
    final expires = clock.now().add(_ttl).millisecondsSinceEpoch;
    _mayBeStored = true;
    final stored = await _write(_encode(token, bankName, accountId, expires));
    if (revision != _revision) return false;
    if (!stored) {
      clear();
      return false;
    }
    _accountId = accountId;
    _expires = expires;
    save(token, bankName: bankName);
    return true;
  }

  Future<void> restore() async {
    final revision = _revision;
    await _storageQueue;
    try {
      final raw = await storage.readInvite(_key);
      if (revision != _revision || raw == null) return;
      if (jsonDecode(raw)
          case {
            'token': final String token,
            'bank': final String bank,
            'account': final String? accountId,
            'expires': final int expires,
          }
          when token.trim().isNotEmpty &&
              bank.trim().isNotEmpty &&
              expires > clock.now().millisecondsSinceEpoch) {
        _expires = expires;
        _accountId = accountId;
        save(token, bankName: bank);
        return;
      }
    } catch (_) {
      // Neither the raw record nor keystore errors belong in telemetry.
    }
    if (revision == _revision) {
      clear();
      await _storageQueue;
    }
  }

  bool belongsTo(String? accountId, {bool restoring = false}) =>
      _expires == null ||
      (_accountId == null && !restoring) ||
      (_accountId != null && _accountId == accountId);

  bool get isBoundToAccount => _accountId != null;

  void bindAccount(String? accountId) {
    final expires = _expires;
    if (expires == null || _accountId != null || accountId == null) return;
    _accountId = accountId;
    final revision = _revision;
    unawaited(
        _write(_encode(_token, _bankName, accountId, expires)).then((saved) {
      // Never leave an unbound copy for another account after a failed rebind.
      if (!saved && revision == _revision) unawaited(_write(null));
    }));
  }

  String _encode(String? token, String? bank, String? account, int expires) =>
      jsonEncode({
        'token': token,
        'bank': bank,
        'account': account,
        'expires': expires
      });

  Future<bool> _write(String? value) {
    final previous = _storageQueue;
    Future<bool> run() async {
      await previous;
      try {
        await storage.writeInvite(_key, value);
        return true;
      } catch (_) {
        return false;
      }
    }

    final operation = run();
    _storageQueue = operation.then((_) {});
    return operation;
  }

  /// Sets the live invitation. Only [accept] writes explicit consent to storage.
  void save(String token, {String? bankName}) {
    final value = token.trim();
    if (value.isEmpty) return;
    if (value == _token && bankName == _bankName) return;
    _token = value;
    _bankName = bankName;
    notifyListeners();
  }

  void clear() {
    ++_revision;
    if (_mayBeStored) {
      _mayBeStored = false;
      unawaited(_write(null).then((removed) {
        if (!removed) _mayBeStored = true;
      }));
    }
    if (_token == null) return;
    _token = null;
    _bankName = null;
    _expires = null;
    _accountId = null;
    notifyListeners();
  }
}
