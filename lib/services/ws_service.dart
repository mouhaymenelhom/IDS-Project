import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// WebSocket client with automatic reconnect. Emits decoded JSON events from /ws/alerts.
class WsService {
  WsService(this.baseUrl);

  final String baseUrl;
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _retry;
  Future<String?> Function()? _tokenProvider;
  bool _closed = true;

  void Function(Map<String, dynamic> event)? onEvent;
  void Function(bool connected)? onConnection;

  /// [tokenProvider] is called on every (re)connect so an expired Firebase ID token is never reused.
  void connect(Future<String?> Function() tokenProvider) {
    _tokenProvider = tokenProvider;
    _closed = false;
    _open();
  }

  Future<void> _open() async {
    if (_closed || _tokenProvider == null) return;
    final String? token;
    try {
      token = await _tokenProvider!();
    } catch (_) {
      _scheduleRetry();
      return;
    }
    if (_closed) return;
    if (token == null) {
      _scheduleRetry();
      return;
    }
    final wsBase = baseUrl.replaceFirst(RegExp(r'^http'), 'ws');
    final uri = Uri.parse('$wsBase/api/v1/ws/alerts?token=${Uri.encodeQueryComponent(token)}');
    try {
      _channel = WebSocketChannel.connect(uri);
      _sub = _channel!.stream.listen(
        (data) {
          onConnection?.call(true);
          try {
            final decoded = jsonDecode(data as String);
            if (decoded is Map<String, dynamic>) onEvent?.call(decoded);
          } catch (_) {}
        },
        onError: (_) => _scheduleRetry(),
        onDone: _scheduleRetry,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    onConnection?.call(false);
    _sub?.cancel();
    _retry?.cancel();
    if (!_closed) _retry = Timer(const Duration(seconds: 3), _open);
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    onConnection?.call(false);
  }
}
