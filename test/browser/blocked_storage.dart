import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:test/test.dart';

/// Makes `window.localStorage` throw, as it does where a browser blocks site
/// data, until the test is over.
void blockStorage() {
  final object = globalContext.getProperty<JSObject>('Object'.toJS);
  final original = object.callMethod<JSObject?>(
    'getOwnPropertyDescriptor'.toJS,
    globalContext,
    'localStorage'.toJS,
  );
  void refuse() => throw StateError('storage is blocked');
  final blocked = {'configurable': true}.jsify()! as JSObject
    ..setProperty('get'.toJS, refuse.toJS);
  object.callMethod<JSAny?>(
    'defineProperty'.toJS,
    globalContext,
    'localStorage'.toJS,
    blocked,
  );
  addTearDown(() {
    if (original == null) {
      globalContext.delete('localStorage'.toJS);
    } else {
      object.callMethod<JSAny?>(
        'defineProperty'.toJS,
        globalContext,
        'localStorage'.toJS,
        original,
      );
    }
  });
}
