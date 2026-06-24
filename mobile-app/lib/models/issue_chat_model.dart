class ChatMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String text;
  final List<String> readBy;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.text,
    required this.readBy,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final sender = json['sender'];
    String senderId = '';
    if (sender is Map) {
      senderId = sender['_id']?.toString() ?? '';
    } else if (sender != null) {
      senderId = sender.toString();
    }

    final rawReadBy = json['readBy'] as List? ?? [];

    return ChatMessage(
      id: json['_id']?.toString() ?? '',
      senderId: senderId,
      senderName: json['senderName']?.toString() ?? '',
      senderRole: json['senderRole']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      readBy: rawReadBy.map((e) => e.toString()).toList(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  bool isMe(String myId) => senderId == myId;
}

class IssueChat {
  final String id;
  final String verificationRequestId;
  final Map<String, dynamic> event;
  final int day;
  final Map<String, dynamic> student;
  final bool resolved;
  final List<ChatMessage> messages;

  const IssueChat({
    required this.id,
    required this.verificationRequestId,
    required this.event,
    required this.day,
    required this.student,
    required this.resolved,
    required this.messages,
  });

  factory IssueChat.fromJson(Map<String, dynamic> json) {
    final rawMsgs = json['messages'] as List? ?? [];
    return IssueChat(
      id: json['_id']?.toString() ?? '',
      verificationRequestId: json['verificationRequest']?.toString() ?? '',
      event: Map<String, dynamic>.from(json['event'] ?? {}),
      day: (json['day'] as num?)?.toInt() ?? 1,
      student: Map<String, dynamic>.from(json['student'] ?? {}),
      resolved: json['resolved'] == true,
      messages: rawMsgs
          .map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }

  String get eventTitle => event['title']?.toString() ?? 'Event';
  String get studentName => student['name']?.toString() ?? 'Student';
}

class IssueChatListItem {
  final String id;
  final String verificationRequestId;
  final String vrStatus;
  final String vrReason;
  final int day;
  final Map<String, dynamic>? event;
  final Map<String, dynamic>? student;
  final Map<String, dynamic>? faculty;
  final bool resolved;
  final ChatMessage? lastMessage;
  final int messageCount;
  final int unreadCount;
  final DateTime updatedAt;

  const IssueChatListItem({
    required this.id,
    required this.verificationRequestId,
    required this.vrStatus,
    required this.vrReason,
    required this.day,
    this.event,
    this.student,
    this.faculty,
    required this.resolved,
    this.lastMessage,
    required this.messageCount,
    required this.unreadCount,
    required this.updatedAt,
  });

  factory IssueChatListItem.fromJson(Map<String, dynamic> json) {
    final vr = json['verificationRequest'];
    String vrId = '', vrStatus = 'pending', vrReason = '';
    if (vr is Map) {
      vrId = vr['_id']?.toString() ?? '';
      vrStatus = vr['status']?.toString() ?? 'pending';
      vrReason = vr['reason']?.toString() ?? '';
    } else if (vr != null) {
      vrId = vr.toString();
    }

    final rawLast = json['lastMessage'];
    ChatMessage? lastMsg;
    if (rawLast is Map) {
      try {
        lastMsg = ChatMessage.fromJson(Map<String, dynamic>.from(rawLast));
      } catch (_) {}
    }

    return IssueChatListItem(
      id: json['_id']?.toString() ?? '',
      verificationRequestId: vrId,
      vrStatus: vrStatus,
      vrReason: vrReason,
      day: (json['day'] as num?)?.toInt() ?? 1,
      event: json['event'] is Map
          ? Map<String, dynamic>.from(json['event'])
          : null,
      student: json['student'] is Map
          ? Map<String, dynamic>.from(json['student'])
          : null,
      faculty: json['faculty'] is Map
          ? Map<String, dynamic>.from(json['faculty'])
          : null,
      resolved: json['resolved'] == true,
      lastMessage: lastMsg,
      messageCount: (json['messageCount'] as num?)?.toInt() ?? 0,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  String get eventTitle => event?['title']?.toString() ?? 'Event';
  String get studentName => student?['name']?.toString() ?? 'Student';
  String get facultyName => faculty?['name']?.toString() ?? 'Faculty';
}
