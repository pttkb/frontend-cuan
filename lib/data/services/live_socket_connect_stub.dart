import 'package:web_socket_channel/web_socket_channel.dart';

/// Web: browser mengurus ping sendiri.
WebSocketChannel connectWebSocket(Uri uri) => WebSocketChannel.connect(uri);
