class Peer {
  const Peer({required this.id, required this.name});

  final String id;
  final String name;
}

class ChatMessage {
  const ChatMessage({
    required this.fromId,
    required this.fromName,
    required this.text,
    required this.at,
  });

  final String fromId;
  final String fromName;
  final String text;
  final DateTime at;

  // يقرأ الرسالة سواء وصلت مباشرة أو من سجل الغرفة
  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final from = json['from'] as Map<String, dynamic>;
    return ChatMessage(
      fromId: from['id'] as String,
      fromName: from['name'] as String,
      text: json['text'] as String,
      at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
    );
  }
}
