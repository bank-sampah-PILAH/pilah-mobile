/// The name a failed call to the server is filed under, so the title of the
/// issue says what happened instead of `DioException`, which Dio gives to every
/// failed call alike.
///
/// Only the status the server answered with goes into the name. It is a number
/// the app reads itself, never text from the error, so nothing a pengurus
/// typed can reach it. A status that is not an answer of the server (anything
/// outside 500 to 599, or not a number at all) gives no name and the error
/// stays under its own type.
({String type, String value})? serverErrorNaming(Object? httpStatus) {
  // The browser hands a number over as a double, so 500.0 is the same status.
  // `toInt()` throws on NaN and infinity, and a before_send hook must not throw.
  if (httpStatus is! num ||
      !httpStatus.isFinite ||
      httpStatus != httpStatus.toInt()) {
    return null;
  }
  final status = httpStatus.toInt();
  if (status < 500 || status > 599) return null;
  return (type: 'ServerError $status', value: 'HTTP $status');
}
