import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;
import 'package:intl/intl.dart';
import '../../providers/auth_provider.dart';
import '../../services/issue_chat_service.dart';
import '../../services/auth_service.dart';
import '../../models/issue_chat_model.dart';
import '../../core/theme/app_theme.dart';
import '../../core/constants/app_constants.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';

class IssueChatScreen extends StatefulWidget {
  final String requestId;
  const IssueChatScreen({super.key, required this.requestId});

  @override
  State<IssueChatScreen> createState() => _IssueChatScreenState();
}

class _IssueChatScreenState extends State<IssueChatScreen> {
  final _service = IssueChatService();
  final _authService = AuthService();
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  IssueChat? _chat;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String? _chatId;
  sio.Socket? _socket;

  @override
  void initState() {
    super.initState();
    _loadChat();
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    _socket?.disconnect();
    _socket?.dispose();
    super.dispose();
  }

  // ── Load chat + join socket room ──────────────────────────────────────────
  Future<void> _loadChat() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final chat = await _service.getOrCreateChat(widget.requestId);
      if (!mounted) return;
      setState(() {
        _chat = chat;
        _chatId = chat.id;
        _loading = false;
      });
      _scrollToBottom();
      await _connectSocket(chat.id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ── Socket.IO real-time connection ────────────────────────────────────────
  Future<void> _connectSocket(String chatId) async {
    final token = await _authService.getToken();
    if (token == null) return;

    _socket = sio.io(
      AppConstants.socketUrl,
      sio.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': token})
          .build(),
    );

    _socket!.connect();

    _socket!.onConnect((_) {
      // Join the private chat room
      _socket!.emit('issue_chat:join', {'chatId': chatId});
    });

    // New message from server
    _socket!.on('issue_chat:message', (data) {
      if (!mounted) return;
      try {
        final msg =
            ChatMessage.fromJson(Map<String, dynamic>.from(data['message']));
        setState(() => _chat = IssueChat(
              id: _chat!.id,
              verificationRequestId: _chat!.verificationRequestId,
              event: _chat!.event,
              day: _chat!.day,
              student: _chat!.student,
              resolved: _chat!.resolved,
              messages: [..._chat!.messages, msg],
            ));
        _scrollToBottom();
      } catch (_) {}
    });

    // Chat resolved
    _socket!.on('issue_chat:resolved', (_) {
      if (!mounted) return;
      setState(() => _chat = IssueChat(
            id: _chat!.id,
            verificationRequestId: _chat!.verificationRequestId,
            event: _chat!.event,
            day: _chat!.day,
            student: _chat!.student,
            resolved: true,
            messages: _chat!.messages,
          ));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This issue has been marked as resolved.'),
          backgroundColor: AppTheme.success,
        ),
      );
    });

    _socket!.onDisconnect((_) {
      debugPrint('Issue chat socket disconnected');
    });
  }

  void _scrollToBottom() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ── Send message ──────────────────────────────────────────────────────────
  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sending || (_chat?.resolved ?? false)) return;

    setState(() => _sending = true);
    _msgCtrl.clear();

    try {
      await _service.sendMessage(widget.requestId, text);
      // Socket will deliver the message back via 'issue_chat:message'
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.error),
      );
      _msgCtrl.text = text; // restore on failure
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ── Resolve chat (faculty / coordinator) ──────────────────────────────────
  Future<void> _resolve() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Resolve Issue',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: const Text(
          'Mark this attendance issue as resolved? The chat will be closed.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Resolve')),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.resolveChat(widget.requestId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString()), backgroundColor: AppTheme.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final myId = user?.id ?? '';
    final canResolve = !(_chat?.resolved ?? false) &&
        (user?.isFaculty == true || user?.isCoordinator == true);

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(
        title: _chat == null
            ? const Text('Issue Chat')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_chat!.eventTitle,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  Text('Day ${_chat!.day} · ${_chat!.studentName}',
                      style: const TextStyle(
                          fontSize: 12, color: AppTheme.textMuted)),
                ],
              ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => context.pop(),
        ),
        actions: [
          if (_chat != null) ...[
            if (_chat!.resolved)
              Container(
                margin: const EdgeInsets.only(right: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.success.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('Resolved',
                    style: TextStyle(
                        color: AppTheme.success,
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              )
            else if (canResolve)
              TextButton(
                onPressed: _resolve,
                child: const Text('Resolve',
                    style: TextStyle(color: AppTheme.success)),
              ),
          ],
        ],
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: LoadingShimmer(itemCount: 5, itemHeight: 60))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline,
                          color: AppTheme.error, size: 48),
                      const SizedBox(height: 12),
                      Text(_error!,
                          style: const TextStyle(color: AppTheme.textSecondary),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      OutlinedButton(
                          onPressed: _loadChat, child: const Text('Retry')),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // ── Issue info banner ──────────────────────────────────
                    _IssueBanner(chat: _chat!),

                    // ── Messages ───────────────────────────────────────────
                    Expanded(
                      child: _chat!.messages.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.chat_bubble_outline_rounded,
                                      color: AppTheme.textMuted, size: 52),
                                  SizedBox(height: 12),
                                  Text(
                                      'No messages yet.\nStart the conversation.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                          color: AppTheme.textSecondary)),
                                ],
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              itemCount: _chat!.messages.length,
                              itemBuilder: (_, i) {
                                final msg = _chat!.messages[i];
                                final isMe = msg.isMe(myId);
                                final showDate = i == 0 ||
                                    !_sameDay(_chat!.messages[i - 1].createdAt,
                                        msg.createdAt);
                                return Column(
                                  children: [
                                    if (showDate) _DateDivider(msg.createdAt),
                                    _MessageBubble(message: msg, isMe: isMe),
                                  ],
                                );
                              },
                            ),
                    ),

                    // ── Input bar ──────────────────────────────────────────
                    _InputBar(
                      controller: _msgCtrl,
                      sending: _sending,
                      resolved: _chat!.resolved,
                      onSend: _send,
                    ),
                  ],
                ),
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

// ── Issue info banner ─────────────────────────────────────────────────────────

class _IssueBanner extends StatelessWidget {
  final IssueChat chat;
  const _IssueBanner({required this.chat});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppTheme.surfaceDark,
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded,
              color: AppTheme.primary, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Attendance issue for ${chat.eventTitle} — Day ${chat.day}',
              style:
                  const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          ),
          if (chat.resolved)
            const Icon(Icons.lock_outline_rounded,
                color: AppTheme.textMuted, size: 16),
        ],
      ),
    );
  }
}

// ── Date divider ──────────────────────────────────────────────────────────────

class _DateDivider extends StatelessWidget {
  final DateTime date;
  const _DateDivider(this.date);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    String label;
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      label = 'Today';
    } else if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day - 1) {
      label = 'Yesterday';
    } else {
      label = DateFormat('dd MMM yyyy').format(date);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Expanded(child: Divider(color: AppTheme.borderDark)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(label,
                style:
                    const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          ),
          const Expanded(child: Divider(color: AppTheme.borderDark)),
        ],
      ),
    );
  }
}

// ── Message bubble ────────────────────────────────────────────────────────────

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isMe;
  const _MessageBubble({required this.message, required this.isMe});

  Color get _roleColor {
    switch (message.senderRole) {
      case 'eventfaculty':
        return AppTheme.secondary;
      case 'coordinator':
        return AppTheme.accent;
      default:
        return AppTheme.primary;
    }
  }

  String get _roleLabel {
    switch (message.senderRole) {
      case 'eventfaculty':
        return 'Faculty';
      case 'coordinator':
        return 'Coordinator';
      default:
        return 'Student';
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('hh:mm a').format(message.createdAt.toLocal());

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Avatar (other side only)
          if (!isMe) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: _roleColor.withValues(alpha: 0.2),
              child: Text(
                message.senderName.isNotEmpty
                    ? message.senderName[0].toUpperCase()
                    : '?',
                style: TextStyle(
                    color: _roleColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
          ],

          // Bubble
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.72,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isMe ? AppTheme.primary : AppTheme.cardDark,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isMe ? 16 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 16),
                ),
                border: isMe ? null : Border.all(color: AppTheme.borderDark),
              ),
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  // Sender name + role (not shown for own messages)
                  if (!isMe) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          message.senderName,
                          style: TextStyle(
                              color: _roleColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: _roleColor.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(_roleLabel,
                              style: TextStyle(color: _roleColor, fontSize: 9)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],

                  // Message text
                  Text(
                    message.text,
                    style: TextStyle(
                      color: isMe ? Colors.white : AppTheme.textPrimary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Time
                  Text(
                    timeStr,
                    style: TextStyle(
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.6)
                          : AppTheme.textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Avatar (my side)
          if (isMe) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: AppTheme.primary.withValues(alpha: 0.3),
              child: const Icon(Icons.person_rounded,
                  color: AppTheme.primary, size: 16),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Input bar ─────────────────────────────────────────────────────────────────

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final bool resolved;
  final VoidCallback onSend;

  const _InputBar({
    required this.controller,
    required this.sending,
    required this.resolved,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    if (resolved) {
      return Container(
        padding: const EdgeInsets.all(16),
        color: AppTheme.surfaceDark,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.lock_outline_rounded,
                color: AppTheme.textMuted, size: 16),
            SizedBox(width: 8),
            Text('This issue has been resolved. Chat is closed.',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceDark,
        border: Border(top: BorderSide(color: AppTheme.borderDark)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                maxLines: 4,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Type a message…',
                  hintStyle: const TextStyle(color: AppTheme.textMuted),
                  filled: true,
                  fillColor: AppTheme.cardDark,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: AppTheme.borderDark),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: AppTheme.borderDark),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide:
                        const BorderSide(color: AppTheme.primary, width: 1.5),
                  ),
                ),
                onSubmitted: (_) => onSend(),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: sending ? null : onSend,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: sending
                      ? AppTheme.primary.withValues(alpha: 0.5)
                      : AppTheme.primary,
                  shape: BoxShape.circle,
                ),
                child: sending
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded,
                        color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
