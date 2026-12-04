import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../call_controller.dart';
import '../models.dart';
import '../signaling.dart';
import 'call_screen.dart';

class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.serverUrl, required this.room, required this.name});

  final String serverUrl;
  final String room;
  final String name;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late final Signaling _signaling;
  late final CallController _call;
  StreamSubscription<Map<String, dynamic>>? _sub;
  final List<Peer> _peers = [];
  final List<ChatMessage> _messages = [];
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  String _connection = 'جارٍ الاتصال…';
  String? _myId;
  bool _incomingOpen = false;
  bool _callOpen = false;

  @override
  void initState() {
    super.initState();
    _call = CallController((to, data) => _signaling.send({'type': 'signal', 'to': to, 'data': data}));
    _call.addListener(_onCallChanged);
    _signaling = Signaling(widget.serverUrl);
    _sub = _signaling.events.listen(_onEvent);
    _signaling.connect();
    _signaling.send({'type': 'join', 'room': widget.room, 'name': widget.name});
  }

  @override
  void dispose() {
    _call.hangup();
    _call.removeListener(_onCallChanged);
    _sub?.cancel();
    _signaling.dispose();
    _call.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onEvent(Map<String, dynamic> e) {
    if (!mounted) return;
    switch (e['type']) {
      case 'joined':
        setState(() {
          _myId = e['id'] as String;
          _connection = 'متصل';
          _peers
            ..clear()
            ..addAll((e['peers'] as List).map((p) => Peer(
                  id: p['id'] as String,
                  name: p['name'] as String,
                )));
          _messages
            ..clear()
            ..addAll((e['history'] as List).map((m) => ChatMessage.fromJson(m as Map<String, dynamic>)));
        });
        _scrollToEnd();
        break;
      case 'peer-joined':
        final p = e['peer'] as Map<String, dynamic>;
        setState(() => _peers.add(Peer(id: p['id'] as String, name: p['name'] as String)));
        break;
      case 'peer-left':
        final id = e['id'] as String;
        setState(() => _peers.removeWhere((p) => p.id == id));
        _call.peerLeft(id);
        break;
      case 'chat':
        setState(() => _messages.add(ChatMessage.fromJson(e)));
        _scrollToEnd();
        break;
      case 'signal':
        _call.handleSignal(e['from'] as String, e['data'] as Map<String, dynamic>);
        break;
      case 'error':
        _snack(e['message'] as String? ?? 'حدث خطأ.');
        break;
      case 'disconnected':
        setState(() => _connection = 'انقطع الاتصال بالخادم');
        break;
    }
  }

  void _onCallChanged() {
    if (!mounted) return;
    final incoming = _call.incoming;
    if (incoming != null && !_incomingOpen) {
      _incomingOpen = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('مكالمة واردة'),
          content: Text('${_nameOf(incoming.from)} يتصل بك ${incoming.video ? 'بالفيديو' : 'بالصوت'}.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _call.rejectCall();
              },
              child: const Text('رفض'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _call.acceptCall();
              },
              child: const Text('قبول'),
            ),
          ],
        ),
      ).then((_) => _incomingOpen = false);
    }
    if (_call.inCall && !_callOpen) {
      _callOpen = true;
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => CallScreen(call: _call)))
          .then((_) => _callOpen = false);
    }
  }

  String _nameOf(String id) {
    for (final p in _peers) {
      if (p.id == id) return p.name;
    }
    return 'أحد أفراد العائلة';
  }

  void _sendChat() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _signaling.send({'type': 'chat', 'text': text});
    _input.clear();
  }

  void _scrollToEnd() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _call.inCall || _call.incoming != null;
    return Scaffold(
      appBar: AppBar(
        title: Text('الغرفة ${widget.room}'),
        actions: [
          IconButton(
            tooltip: 'مغادرة',
            icon: const Icon(Icons.logout),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(_connection, style: theme.textTheme.bodySmall),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 180),
            child: _peers.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('لا يوجد أفراد آخرون في الغرفة بعد. شارك رمز الغرفة معهم.'),
                  )
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in _peers)
                        ListTile(
                          dense: true,
                          leading: CircleAvatar(child: Text(p.name.characters.first)),
                          title: Text(p.name),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'مكالمة صوتية',
                                icon: const Icon(Icons.call),
                                onPressed: busy ? null : () => _call.startCall(p.id, false),
                              ),
                              IconButton(
                                tooltip: 'مكالمة فيديو',
                                icon: const Icon(Icons.videocam),
                                onPressed: busy ? null : () => _call.startCall(p.id, true),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _messages.isEmpty
                ? const Center(child: Text('ابدأ المحادثة مع العائلة.'))
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, i) {
                      final m = _messages[i];
                      final mine = m.fromId == _myId;
                      return Align(
                        alignment: mine
                            ? AlignmentDirectional.centerStart
                            : AlignmentDirectional.centerEnd,
                        child: Card(
                          color: mine ? theme.colorScheme.primaryContainer : null,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m.fromName, style: theme.textTheme.labelSmall),
                                Text(m.text),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        hintText: 'اكتب رسالة',
                        border: OutlineInputBorder(),
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'إرسال',
                    icon: const Icon(Icons.send),
                    onPressed: _sendChat,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
