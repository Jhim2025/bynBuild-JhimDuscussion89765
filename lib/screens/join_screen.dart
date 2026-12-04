import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'room_screen.dart';

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _room = TextEditingController();
  final TextEditingController _server = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _room.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _name.text = prefs.getString('display_name') ?? '';
      _server.text = prefs.getString('server_url') ?? '';
    });
  }

  String _newCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    return List.generate(6, (_) => chars[random.nextInt(chars.length)]).join();
  }

  // يقبل رابط https فقط، ويحوّله إلى wss لأن الاتصال مشفّر
  Uri? _parseServer(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme == 'https' || uri.scheme == 'wss') return uri.replace(scheme: 'wss');
    return null;
  }

  Future<void> _join() async {
    final name = _name.text.trim();
    final room = _room.text.trim().toUpperCase();
    final server = _parseServer(_server.text);

    if (name.isEmpty || name.length > 20) {
      setState(() => _error = 'اكتب اسمك من 1 إلى 20 حرفًا.');
      return;
    }
    if (!RegExp(r'^[A-Z0-9]{4,12}$').hasMatch(room)) {
      setState(() => _error = 'رمز الغرفة من 4 إلى 12 حرفًا أو رقمًا إنجليزيًا.');
      return;
    }
    if (server == null) {
      setState(() => _error = 'أدخل رابط الخادم الذي يبدأ بـ https://');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('display_name', name);
    await prefs.setString('server_url', _server.text.trim());
    if (!mounted) return;
    setState(() => _error = null);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RoomScreen(serverUrl: server.toString(), room: room, name: name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('JhimDuscussion')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'تواصل مع عائلتك بالرسائل والمكالمات الصوتية والمرئية. ادخل الغرفة برمزها، أو أنشئ رمزًا جديدًا وشاركه مع أفراد عائلتك.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            maxLength: 20,
            decoration: const InputDecoration(labelText: 'اسمك', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _room,
            textCapitalization: TextCapitalization.characters,
            textDirection: TextDirection.ltr,
            maxLength: 12,
            decoration: InputDecoration(
              labelText: 'رمز الغرفة',
              border: const OutlineInputBorder(),
              suffixIcon: TextButton(
                onPressed: () => setState(() => _room.text = _newCode()),
                child: const Text('رمز جديد'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _server,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'رابط الخادم',
              hintText: 'https://example.com',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _join,
            icon: const Icon(Icons.login),
            label: const Text('انضم إلى الغرفة'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
    );
  }
}
