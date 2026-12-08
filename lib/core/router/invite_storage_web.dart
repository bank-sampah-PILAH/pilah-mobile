import 'package:web/web.dart' as web;

Future<String?> readInvite(String key) async =>
    web.window.sessionStorage.getItem(key);

Future<void> writeInvite(String key, String? value) async {
  if (value == null) {
    web.window.sessionStorage.removeItem(key);
  } else {
    web.window.sessionStorage.setItem(key, value);
  }
}
