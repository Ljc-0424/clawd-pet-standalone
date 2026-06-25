import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/state_event.dart';

/// WebSocket 服务
class WebSocketService {
  WebSocketChannel? _channel;
  final StreamController<StateEvent> _eventController =
      StreamController<StateEvent>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  String _serverHost = 'localhost';
  int _serverPort = 8001;
  bool _isConnected = false;
  bool _isConnecting = false;
  bool _manualDisconnect = false;  // 手动断开标志
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  StreamSubscription? _streamSub;

  Stream<StateEvent> get eventStream => _eventController.stream;
  Stream<bool> get connectionStream => _connectionController.stream;
  bool get isConnected => _isConnected;

  void setServer(String host, int port) {
    _serverHost = host;
    _serverPort = port;
  }

  void _setConnected(bool value) {
    if (_isConnected != value) {
      _isConnected = value;
      _connectionController.add(value);
    }
  }

  /// 彻底清理旧连接
  void _cleanup() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _streamSub?.cancel();
    _streamSub = null;
    _channel?.sink.close();
    _channel = null;
  }

  Future<void> connect() async {
    if (_isConnecting) return;
    _isConnecting = true;
    _manualDisconnect = false;

    try {
      _cleanup();
      _setConnected(false);

      final url = 'ws://$_serverHost:$_serverPort/ws';
      print('>>> 连接 WebSocket: $url');

      final channel = WebSocketChannel.connect(Uri.parse(url));

      // 等待连接建立（5秒超时）
      try {
        await channel.ready.timeout(const Duration(seconds: 5));
      } catch (e) {
        print('>>> 连接超时: $e');
        channel.sink.close();
        _isConnecting = false;
        _scheduleReconnect();
        return;
      }

      // 连接成功
      _cleanup();  // 清理旧的（包括可能的旧定时器）
      _channel = channel;
      _setConnected(true);
      _isConnecting = false;
      print('>>> WebSocket 已连接');

      // 监听消息
      _streamSub = _channel!.stream.listen(
        (message) {
          try {
            final data = jsonDecode(message as String);
            final event = StateEvent.fromJson(data);
            if (event.event == 'pong') return;
            print('>>> WS 收到: event=${event.event}');
            _eventController.add(event);
          } catch (e) {
            print('>>> WS 解析失败: $e');
          }
        },
        onError: (error) {
          if (_manualDisconnect) return;
          print('>>> WebSocket 错误: $error');
          _setConnected(false);
          _scheduleReconnect();
        },
        onDone: () {
          if (_manualDisconnect) return;
          print('>>> WebSocket 断开');
          _setConnected(false);
          _scheduleReconnect();
        },
      );

      // 启动心跳
      _startPing();
    } catch (e) {
      print('>>> 连接失败: $e');
      _isConnecting = false;
      _setConnected(false);
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      print('>>> 尝试重连...');
      connect();
    });
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      sendMessage({'event': 'ping'});
    });
  }

  void sendMessage(Map<String, dynamic> message) {
    _channel?.sink.add(jsonEncode(message));
  }

  void sendUserMessage(String content) {
    sendMessage({
      'event': 'user_message',
      'data': {'content': content}
    });
  }

  void disconnect() {
    _manualDisconnect = true;
    _cleanup();
    _setConnected(false);
  }

  /// 手动断开：不触发自动重连
  void stopReconnect() {
    _manualDisconnect = true;
    _cleanup();
    _setConnected(false);
  }

  void dispose() {
    _cleanup();
    _eventController.close();
    _connectionController.close();
  }
}
