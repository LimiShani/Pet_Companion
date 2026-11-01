import 'dart:async';

import 'package:http/http.dart' as http;

/// Gives every request to the backend a deadline, so a stalled connection
/// ends in the screen's error state (with its Try again) instead of a
/// loader that spins forever. `main.dart` hands it to `Supabase.initialize`,
/// which covers the database, auth, storage and the Edge Functions.
///
/// The deadline is for the answer to start: an upload's body is sent before
/// that, so file uploads get [uploadTimeout].
class TimeoutClient extends http.BaseClient {
  TimeoutClient({
    http.Client? inner,
    this.timeout = const Duration(seconds: 20),
    this.uploadTimeout = const Duration(seconds: 120),
  }) : _inner = inner ?? http.Client();

  final http.Client _inner;
  final Duration timeout;
  final Duration uploadTimeout;

  bool _isUpload(http.BaseRequest request) =>
      request.method != 'GET' &&
      request.method != 'HEAD' &&
      request.url.path.contains('/storage/v1/object');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _inner
      .send(request)
      .timeout(_isUpload(request) ? uploadTimeout : timeout);

  @override
  void close() => _inner.close();
}
