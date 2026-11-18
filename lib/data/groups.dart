/// Chat groups (Batch 4, video: "groups wala option rakho").
///
/// Groups are created on this device and stored locally until the
/// backend owns them. Members are usernames typed in by the user;
/// messages are the user's own until the backend delivers other
/// members' messages. Nothing here pretends to be server state.
class GroupMessage {
  final String id;
  final String sender;
  final String text;
  final int createdAtMs;

  const GroupMessage({required this.id, required this.sender, required this.text, required this.createdAtMs});

  Map<String, dynamic> toJson() => {'id': id, 'sender': sender, 'text': text, 'createdAtMs': createdAtMs};

  static GroupMessage? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}';
    final text = '${j['text'] ?? ''}';
    if (id.isEmpty || text.isEmpty) return null;
    return GroupMessage(
      id: id,
      sender: '${j['sender'] ?? ''}',
      text: text,
      createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class GroupChat {
  final String id;
  final String name;
  final List<String> members;
  final int createdAtMs;

  /// Messages are mutable on purpose — AppState appends to the
  /// list in place, then persists the whole group.
  final List<GroupMessage> messages;

  GroupChat({required this.id, required this.name, required this.members, required this.createdAtMs, required this.messages});

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'members': members,
        'createdAtMs': createdAtMs,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  static GroupChat? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}';
    final name = '${j['name'] ?? ''}';
    if (id.isEmpty || name.isEmpty) return null;
    final members = (j['members'] as List?)?.map((e) => '$e').where((e) => e.isNotEmpty).toList() ?? const <String>[];
    final messages = (j['messages'] as List?)?.whereType<Map>().map((m) => GroupMessage.fromJson(m.cast<String, dynamic>())).whereType<GroupMessage>().toList() ?? <GroupMessage>[];
    return GroupChat(
      id: id,
      name: name,
      members: members,
      createdAtMs: (j['createdAtMs'] as num?)?.toInt() ?? 0,
      messages: messages,
    );
  }
}
