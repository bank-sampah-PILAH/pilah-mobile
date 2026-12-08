import 'dart:convert';

import 'package:pilah_mobile/core/client/app_environment.dart';
import 'package:pilah_mobile/core/client/pengurus_dikeluarkan.dart';
import 'package:pilah_mobile/core/client/request_id_interceptor.dart';
import 'package:pilah_mobile/core/client/retry_interceptor.dart';
import 'package:pilah_mobile/core/client/server_error_interceptor.dart';
import 'package:pilah_mobile/core/errors/error_reporter.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:logger/logger.dart';

import 'network_utils.dart';

const _deviceTokenPath = '/device-tokens/';
const _redactedLogValue = '[REDACTED]';

@LazySingleton()
class NetworkService {
  static const _jsonContentType = 'application/json';
  final AppEnvironment environment;
  final NetworkUtils networkUtils;
  final ErrorReporter errorReporter;

  NetworkService({
    required this.environment,
    required this.networkUtils,
    required this.errorReporter,
  }) {
    dio.interceptors.add(InterceptorsWrapper(onResponse: (response, handler) {
      final bearer = response.requestOptions.headers['Authorization'];
      if (bearer != null && bearer != headersRequest()['Authorization']) {
        handler.reject(DioException(
          requestOptions: response.requestOptions,
          type: DioExceptionType.cancel,
          message: 'Session changed while the request was pending',
        ));
        return;
      }
      handler.next(response);
    }, onError: (error, handler) {
      final bearer = error.requestOptions.headers['Authorization'];
      if (bearer != null && bearer != headersRequest()['Authorization']) {
        handler.next(DioException(
          requestOptions: error.requestOptions,
          type: DioExceptionType.cancel,
          message: 'Session changed while the request was pending',
        ));
        return;
      }
      handler.next(error);
    }));
    // First, so the id is already on the request when the logger prints it.
    dio.interceptors.add(RequestIdInterceptor());
    dio.interceptors.add(interceptors);
    // Added after the logger so a dropped GET is still logged, then quietly
    // retried once before the failure reaches state handling.
    dio.interceptors.add(RetryInterceptor(dio));
    // Sees every refusal, so a removed pengurus is noticed on whatever screen
    // they are on.
    dio.interceptors.add(PengurusDikeluarkanInterceptor());
    // Last, so it sees only the failures nobody retried away. A server failure
    // is reported here because most screens catch it and show "Coba Lagi".
    dio.interceptors.add(ServerErrorInterceptor(errorReporter));
  }

  Map<String, String> headersRequest() {
    final userToken = networkUtils.accessToken;
    return {
      'Content-Type': _jsonContentType,
      if (userToken.isNotEmpty) 'Authorization': 'Bearer $userToken',
      'Accept': _jsonContentType
    };
  }

  final Dio dio = Dio();

  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
  }) async {
    /// If a key of [other] is already in this map, its value is overwritten.
    headers?.addAll(headersRequest());

    Response response = await dio
        .get(environment.baseUrl + path,
            queryParameters: queryParams,
            options: options.copyWith(
              headers: headers ?? headersRequest(),
            ))
        .timeout(globalTimeout);
    return response;
  }

  Future<Response> post(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
    Map<String, dynamic>? data,
    FormData? formData,
    bool authenticated = true,
  }) async {
    final requestHeaders = (headers ?? <String, String>{})
      ..addAll(headersRequest());
    if (!authenticated) requestHeaders.remove('Authorization');

    Response response = await dio
        .post(environment.baseUrl + path,
            queryParameters: queryParams,
            data: formData ?? json.encode(data),
            options: options.copyWith(headers: requestHeaders))
        .timeout(globalTimeout);
    return response;
  }

  /// GETs a binary payload (e.g. an XLSX export). Returns the raw [Response] so
  /// the caller can read both `response.data` (bytes) and headers such as
  /// `content-disposition`.
  Future<Response> getBytes(
    String path, {
    Map<String, dynamic>? queryParams,
  }) async {
    final userToken = networkUtils.accessToken;
    final headers = <String, String>{
      'Accept': '*/*',
      if (userToken.isNotEmpty) 'Authorization': 'Bearer $userToken',
    };

    Response response = await dio
        .get(environment.baseUrl + path,
            queryParameters: queryParams,
            options: options.copyWith(
              headers: headers,
              responseType: ResponseType.bytes,
            ))
        .timeout(globalTimeout);
    return response;
  }

  /// POSTs JSON and gets a binary payload back (e.g. an export of what is on
  /// screen). Like [getBytes], it returns the raw [Response] for its headers.
  Future<Response> postBytes(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, dynamic>? data,
  }) async {
    final headers = headersRequest()..['Accept'] = '*/*';
    Response response = await dio
        .post(environment.baseUrl + path,
            queryParameters: queryParams,
            data: json.encode(data),
            options: options.copyWith(
              headers: headers,
              responseType: ResponseType.bytes,
            ))
        .timeout(globalTimeout);
    return response;
  }

  /// POSTs multipart form data (e.g. file uploads). Unlike [post], this does
  /// NOT force `Content-Type: application/json` — Dio sets
  /// `multipart/form-data` with the correct boundary from [formData].
  Future<Response> postMultipart(
    String path, {
    required FormData formData,
  }) async {
    final userToken = networkUtils.accessToken;
    final headers = <String, String>{
      'Accept': _jsonContentType,
      if (userToken.isNotEmpty) 'Authorization': 'Bearer $userToken',
    };

    Response response = await dio
        .post(environment.baseUrl + path,
            data: formData, options: options.copyWith(headers: headers))
        .timeout(globalTimeout);
    return response;
  }

  /// PUTs multipart form data (e.g. a profile edit carrying a logo). The
  /// multipart counterpart to [put] for the same reason [postMultipart] is one
  /// to [post]: [headersRequest] pins `Content-Type: application/json`, which
  /// overrides the `multipart/form-data` Dio derives from [formData] and takes
  /// the boundary with it, leaving the server a body it cannot parse.
  Future<Response> putMultipart(
    String path, {
    required FormData formData,
  }) async {
    final userToken = networkUtils.accessToken;
    final headers = <String, String>{
      'Accept': _jsonContentType,
      if (userToken.isNotEmpty) 'Authorization': 'Bearer $userToken',
    };

    Response response = await dio
        .put(environment.baseUrl + path,
            data: formData, options: options.copyWith(headers: headers))
        .timeout(globalTimeout);
    return response;
  }

  Future<Response> put(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
    Map<String, dynamic>? data,
    FormData? formData,
  }) async {
    final Map<String, String> defaultHeaders = headersRequest();

    /// If a key of [other] is already in this map, its value is overwritten.
    if (headers != null) {
      defaultHeaders.addAll(headers);
    }

    Response response = await dio
        .put(environment.baseUrl + path,
            queryParameters: queryParams,
            data: formData ?? json.encode(data),
            options: options.copyWith(
              headers: defaultHeaders,
            ))
        .timeout(globalTimeout);
    return response;
  }

  Future<Response> delete(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
    Map<String, dynamic>? data,
  }) async {
    /// If a key of [other] is already in this map, its value is overwritten.
    headers?.addAll(headersRequest());

    Response response = await dio
        .delete(environment.baseUrl + path,
            queryParameters: queryParams,
            data: json.encode(data),
            options: options.copyWith(
              headers: headers ?? headersRequest(),
            ))
        .timeout(globalTimeout);
    return response;
  }

  Future<Response> patch(
    String path, {
    Map<String, dynamic>? queryParams,
    Map<String, String>? headers,
    Map<String, dynamic>? data,
  }) async {
    /// If a key of [other] is already in this map, its value is overwritten.
    headers?.addAll(headersRequest());

    Response response = await dio
        .patch(environment.baseUrl + path,
            queryParameters: queryParams,
            data: json.encode(data),
            options: options.copyWith(
              headers: headers ?? headersRequest(),
            ))
        .timeout(globalTimeout);
    return response;
  }
}

final interceptors = QueuedInterceptorsWrapper(onRequest: (options, handler) {
  if (kDebugMode) {
    Logger().i({
      'api': options.path,
      'headers': _headersForLog(options.headers),
      'queryParams': options.queryParameters,
    });
  }
  return handler.next(options);
}, onResponse: (resp, handler) {
  if (kDebugMode) {
    Logger().i({
      'api': '''
${resp.statusCode}: ${resp.requestOptions.baseUrl}${resp.requestOptions.path}''',
      'headers': _headersForLog(resp.requestOptions.headers),
      'queryParams': resp.requestOptions.queryParameters,
      'body': _requestBodyForLog(resp.requestOptions),
      'response': _responseBodyForLog(resp.requestOptions, resp.data),
    });
  }
  return handler.next(resp);
}, onError: (err, handler) {
  if (kDebugMode) {
    final privateInvite = _isInviteRequest(err.requestOptions);
    Logger().e({
      'api': '''
${err.response?.statusCode ?? 0}: ${err.requestOptions.baseUrl}${err.requestOptions.path}''',
      'headers': _headersForLog(err.requestOptions.headers),
      'queryParams': err.requestOptions.queryParameters,
      'body': _requestBodyForLog(err.requestOptions),
      'response': _responseBodyForLog(err.requestOptions, err.response?.data),
      'type': err.type,
      // `type` alone can't tell a dropped connection from a parse failure —
      // both arrive as DioExceptionType.unknown. The wrapped error is the only
      // thing that names the actual cause (e.g. HttpException: Connection
      // closed before full header was received), so it must be logged.
      //
      // Stringified rather than passed raw: this map is JSON-encoded by the
      // logger, and handing it an arbitrary non-encodable object risks throwing
      // *inside* the error interceptor — which Dio would then re-wrap as
      // another opaque `unknown`, hiding the very cause we're trying to see.
      'error': privateInvite ? _redactedLogValue : err.error?.toString(),
      'errorType': err.error?.runtimeType.toString(),
      'message': privateInvite ? _redactedLogValue : err.message,
    });
  }
  return handler.next(err);
});

Map<String, dynamic> _headersForLog(Map<String, dynamic> headers) => {
      for (final entry in headers.entries)
        entry.key: const ['authorization', 'cookie', 'set-cookie']
                .contains(entry.key.toLowerCase())
            ? _redactedLogValue
            : entry.value,
    };

bool _isInviteRequest(RequestOptions options) =>
    options.path.contains('/invites/');

Object? _responseBodyForLog(RequestOptions options, Object? data) {
  if (options.path.contains(_deviceTokenPath) ||
      options.path.contains('/auth/') ||
      _isInviteRequest(options)) {
    return _redactedLogValue;
  }
  if (options.responseType == ResponseType.bytes) return 'bytes';
  return data;
}

Object? _requestBodyForLog(RequestOptions options) {
  if (options.path.contains('/auth/') || _isInviteRequest(options)) {
    return _redactedLogValue;
  }
  final data = options.data;
  try {
    final body = data is String ? jsonDecode(data) : data;
    if (body is Map && options.path.contains(_deviceTokenPath)) {
      return {...body, 'token': _redactedLogValue};
    }
    if (body is Map && body.containsKey('password')) {
      return {...body, 'password': _redactedLogValue};
    }
  } on FormatException {
    if (data is String && data.contains('password')) return '[REDACTED]';
  }
  return data;
}

final options = Options(
  receiveTimeout: const Duration(milliseconds: 120000),
  sendTimeout: const Duration(milliseconds: 120000),
);

const Duration globalTimeout = Duration(seconds: 15);
