/// The app's HTTP client, with timeouts, and the size limits of a body.
/// See spec/security-audit.md (part 2, findings 1 and 2).
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// The longest wait for a server: to connect, to answer, and for the next
/// data of a body.
const httpTimeout = Duration(seconds: 30);

/// The largest audio file.
const maxAudioBytes = 2 * 1024 * 1024 * 1024;

/// The largest feed: the longest feeds are about 20 MB.
const maxFeedBytes = 50 * 1024 * 1024;

/// A new HTTP client for the app: a server that sends nothing for
/// [httpTimeout] stops the request with a [TimeoutException].
http.Client newHttpClient() =>
    TimeoutClient(IOClient(HttpClient()..connectionTimeout = httpTimeout));

/// A body larger than its limit: see [LimitedBody].
class BodyTooLarge implements Exception {
  const BodyTooLarge(this.maxBytes, this.url);

  final int maxBytes;
  final Uri? url;

  @override
  String toString() => 'BodyTooLarge: more than $maxBytes bytes from $url';
}

/// Stops a request when the server is silent for [timeout]: no answer, or
/// no data in the body. Without it, a server that accepts the connection
/// and sends nothing blocks a refresh or a download for ever.
class TimeoutClient extends http.BaseClient {
  TimeoutClient(this._inner, {this.timeout = httpTimeout});

  final http.Client _inner;
  final Duration timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request).timeout(timeout);
    final body = response.stream.timeout(
      timeout,
      onTimeout: (sink) {
        sink.addError(TimeoutException('No data for $timeout', timeout));
        sink.close();
      },
    );
    return http.StreamedResponse(
      body,
      response.statusCode,
      contentLength: response.contentLength,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
      request: response.request,
    );
  }

  @override
  void close() => _inner.close();
}

/// The body of a response, with a size limit.
extension LimitedBody on http.StreamedResponse {
  /// The body, stopped with [BodyTooLarge] past [maxBytes], or past its
  /// `Content-Length` (a server that sends more than it said). Leaving the
  /// stream closes the connection.
  ///
  /// A compressed body (`Content-Encoding: gzip`) comes uncompressed: its
  /// `Content-Length` is the compressed size, so only [maxBytes] counts.
  Stream<List<int>> limitedTo(int maxBytes) {
    final encoding = headers['content-encoding'] ?? 'identity';
    final length = encoding == 'identity' ? contentLength : null;
    final limit = length != null && length < maxBytes ? length : maxBytes;
    var received = 0;
    return stream.transform(
      StreamTransformer.fromHandlers(
        handleData: (chunk, sink) {
          // Stopped: the data that comes before the end is dropped.
          if (received > limit) return;
          received += chunk.length;
          if (received <= limit) return sink.add(chunk);
          sink.addError(BodyTooLarge(limit, request?.url));
          sink.close();
        },
      ),
    );
  }

  /// The whole body, at most [maxBytes] (see [limitedTo]).
  Future<Uint8List> bytesUpTo(int maxBytes) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in limitedTo(maxBytes)) {
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }
}
