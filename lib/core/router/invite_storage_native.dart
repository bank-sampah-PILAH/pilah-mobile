import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _storage = FlutterSecureStorage();

Future<String?> readInvite(String key) => _storage.read(key: key);

Future<void> writeInvite(String key, String? value) =>
    _storage.write(key: key, value: value);
