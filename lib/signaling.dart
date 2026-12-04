import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

// اتصال WebSocket بخادم الغرفة، يرسل ويستقبل رسائل JSON
class Signaling {
  Signaling(this.url);

  final String url;
  WebSocketChannel? _channel;
  final StreamController<Map<String, dynamic>> _controller =
      StreamController<Map<String, dynamic>>.broadcast();
  bool _closed = false;

  Stream<Map<String, dynamic>> get events => _controller.stream;

  void connect() {
    _channel = WebSocketChannel.connect(Uri.parse(url));
    _channel!.stream.listen(
      (raw) {
        try {
          final decoded = jsonDecode(raw as String);
          if (decoded is Map<String, dynamic>) _emit(decoded);
        } catch (_) {
          // رسالة غير صالحة تُتجاهل
        }
      },
      onError: (_) => _emit({'type': 'disconnected'}),
      onDone: () => _emit({'type': 'disconnected'}),
    );
  }

  void send(Map<String, dynamic> message) {
    if (_closed) return;
    _channel?.sink.add(jsonEncode(message));
  }

  void _emit(Map<String, dynamic> event) {
    if (!_closed && !_controller.isClosed) _controller.add(event);
  }

  void dispose() {
    _closed = true;
    _channel?.sink.close();
    _controller.close();
  }
}
