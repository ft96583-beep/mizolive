/// Message requests (Batch 5 — Boss: a stranger's first message
/// arrives as a REQUEST; the recipient accepts or rejects it; until
/// accepted, the sender can send only ONE message).
///
/// Requests are device-local until the backend owns them (see
/// BACKEND-HANDOVER.md, POST /chats/requests). An accepted request
/// makes the peer a friend: normal chat opens. A rejected request
/// closes the conversation — the sender cannot message again until
/// the recipient accepts a new request.
enum ChatRequestStatus { pending, accepted, rejected }

class ChatRequest {
  final String id;
  final String peerId;
  final String peerName;
  final String peerUsername;
  final String message;
  final bool outgoing; // true = I sent it, false = they sent it
  final ChatRequestStatus status;
  final int createdAtMs;
  final bool isDemo; // seeded demo request (labelled in the UI)

  const ChatRequest({
    required this.id,
    required this.peerId,
    required this.peerName,
    required this.peerUsername,
    required this.message,
    required this.outgoing,
    required this.status,
    required this.createdAtMs,
    this.isDemo = false,
  });

  ChatRequest withStatus(ChatRequestStatus s) => ChatRequest(
        id: id,
        peerId: peerId,
        peerName: peerName,
        peerUsername: peerUsername,
        message: message,
        outgoing: outgoing,
        status: s,
        createdAtMs: createdAtMs,
        isDemo: isDemo,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'peer_id': peerId,
        'peer_name': peerName,
        'peer_username': peerUsername,
        'message': message,
        'outgoing': outgoing,
        'status': status.name,
        'created_at_ms': createdAtMs,
        'is_demo': isDemo,
      };

  static ChatRequest? fromJson(Map<String, dynamic> j) {
    final id = '${j['id'] ?? ''}';
    final peerId = '${j['peer_id'] ?? ''}';
    final peerName = '${j['peer_name'] ?? ''}';
    if (id.isEmpty || peerId.isEmpty || peerName.isEmpty) return null;
    final statusRaw = '${j['status'] ?? 'pending'}';
    final status = ChatRequestStatus.values.firstWhere(
      (e) => e.name == statusRaw,
      orElse: () => ChatRequestStatus.pending,
    );
    return ChatRequest(
      id: id,
      peerId: peerId,
      peerName: peerName,
      peerUsername: '${j['peer_username'] ?? ''}',
      message: '${j['message'] ?? ''}',
      outgoing: j['outgoing'] == true,
      status: status,
      createdAtMs: (j['created_at_ms'] as num?)?.toInt() ?? 0,
      isDemo: j['is_demo'] == true,
    );
  }
}

/// One message of a device-local chat (Batch 5). Messaging is not
/// connected yet, so messages in an accepted conversation are
/// stored on this device (same rule as groups) until the backend
/// delivers them — the chat screen says so, nothing is faked.
class LocalChatMessage {
  final String text;
  final bool mine;
  final int createdAtMs;

  /// Voice message (Batch 7 — Hamza video): the recorded file's
  /// device path + length in seconds. `text` is '' for a voice
  /// message; the JSON keeps the old shape for text messages.
  final bool isVoice;
  final String? voicePath;
  final int voiceDurationSec;
  const LocalChatMessage({required this.text, required this.mine, required this.createdAtMs, this.isVoice = false, this.voicePath, this.voiceDurationSec = 0});

  Map<String, dynamic> toJson() => {'text': text, 'mine': mine, 'created_at_ms': createdAtMs, 'is_voice': isVoice, 'voice_path': voicePath, 'voice_duration_sec': voiceDurationSec};

  static LocalChatMessage? fromJson(Map<String, dynamic> j) {
    final isVoice = j['is_voice'] == true;
    final text = '${j['text'] ?? ''}';
    if (text.isEmpty && !isVoice) return null;
    return LocalChatMessage(
      text: text,
      mine: j['mine'] == true,
      createdAtMs: (j['created_at_ms'] as num?)?.toInt() ?? 0,
      isVoice: isVoice,
      voicePath: (j['voice_path'] as String?)?.isNotEmpty == true ? j['voice_path'] as String : null,
      voiceDurationSec: (j['voice_duration_sec'] as num?)?.toInt() ?? 0,
    );
  }
}
