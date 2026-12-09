@TestOn('browser')
library;

import 'package:pilah_mobile/core/router/invite_storage_web.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

void main() {
  test('invite consent uses tab storage and can be removed', () async {
    const key = 'pilah.accepted_invite';
    addTearDown(() => web.window.sessionStorage.removeItem(key));

    await writeInvite(key, 'demo consent');
    expect(await readInvite(key), 'demo consent');
    expect(web.window.sessionStorage.getItem(key), 'demo consent');
    expect(web.window.localStorage.getItem(key), isNull);

    await writeInvite(key, null);
    expect(await readInvite(key), isNull);
  });
}
