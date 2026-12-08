import 'package:clock/clock.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilah_mobile/core/router/invite_token_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  const key = 'pilah.accepted_invite';

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('only explicit consent goes into secure storage and expires', () async {
    final acceptedAt = DateTime.utc(2026, 12, 8);
    final original = InviteTokenStore()..save('draft-demo');
    expect(await storage.read(key: key), isNull);
    expect(
      await withClock(Clock.fixed(acceptedAt),
          () => original.accept('accepted-demo', 'Bank Demo')),
      isTrue,
    );

    final restored = InviteTokenStore();
    await withClock(Clock.fixed(acceptedAt), restored.restore);
    expect(restored.token, 'accepted-demo');
    expect(restored.bankName, 'Bank Demo');
    expect(restored.belongsTo('other-account', restoring: true), isFalse);

    final expired = InviteTokenStore();
    await withClock(Clock.fixed(acceptedAt.add(const Duration(minutes: 15))),
        expired.restore);
    expect(expired.hasToken, isFalse);
    expect(await storage.read(key: key), isNull);
  });

  test('binds an accepted invite to the account that signed in', () async {
    final original = InviteTokenStore();
    await original.accept('accepted-demo', 'Bank Demo');
    original.bindAccount('joined-account');
    expect(original.belongsTo('joined-account'), isTrue);
    expect(original.belongsTo('other-account'), isFalse);
    await original.restore(); // Wait for the queued keystore write.

    final restored = InviteTokenStore();
    await restored.restore();
    expect(restored.isBoundToAccount, isTrue);
    expect(restored.belongsTo('joined-account', restoring: true), isTrue);
    expect(restored.belongsTo('other-account', restoring: true), isFalse);
    restored.clear();
    await restored.restore();
    expect(restored.hasToken, isFalse);
    expect(await storage.read(key: key), isNull);
  });

  test('cancelling in-flight consent leaves no restorable invite', () async {
    final store = InviteTokenStore();
    final accepting = store.accept('accepted-demo', 'Bank Demo');
    store.clear();
    expect(await accepting, isFalse);
    await store.restore();
    expect(store.hasToken, isFalse);
    expect(await storage.read(key: key), isNull);
  });

  test('a failed account rebind removes the unbound durable copy', () async {
    final store = InviteTokenStore();
    await store.accept('accepted-demo', 'Bank Demo');
    void refuseWrite(String? value) {
      if (value != null) throw StateError('demo write failure');
    }

    storage.registerListener(key: key, listener: refuseWrite);
    addTearDown(
        () => storage.unregisterListener(key: key, listener: refuseWrite));
    store.bindAccount('joined-account');
    await Future<void>.delayed(Duration.zero);

    final recovered = InviteTokenStore();
    await recovered.restore();
    expect(recovered.hasToken, isFalse);
    expect(store.belongsTo('other-account'), isFalse);
    expect(store.hasToken, isTrue,
        reason: 'the same account can still redeem now');
  });

  test('a failed deletion is retried on subsequent cleanup', () async {
    final store = InviteTokenStore();
    await store.accept('accepted-demo', 'Bank Demo');
    var attempts = 0;
    void refuseFirstDeletion(String? value) {
      if (value == null && ++attempts == 1) {
        throw StateError('demo delete failure');
      }
    }

    storage.registerListener(key: key, listener: refuseFirstDeletion);
    addTearDown(() =>
        storage.unregisterListener(key: key, listener: refuseFirstDeletion));
    store.clear();
    await Future<void>.delayed(Duration.zero);
    expect(store.hasToken, isFalse);
    store.clear();
    await Future<void>.delayed(Duration.zero);
    expect(attempts, 2);
    expect(await storage.read(key: key), isNull);
  });

  test('drops corrupt storage without exposing it', () async {
    await storage.write(key: key, value: 'malformed');
    final store = InviteTokenStore();
    await store.restore();
    expect(store.hasToken, isFalse);
    expect(await storage.read(key: key), isNull);
  });
}
