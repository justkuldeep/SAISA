import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../../providers/auth_provider.dart';
import '../../services/issue_chat_service.dart';
import '../../models/issue_chat_model.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';

class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  final _service = IssueChatService();
  List<IssueChatListItem> _chats = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final chats = await _service.getMyChatList();
      if (!mounted) return;
      setState(() {
        _chats = chats;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final isStudent = user?.isStudent ?? true;

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(
        title: const Text('Activity Log'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: LoadingShimmer(itemCount: 5, itemHeight: 90))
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
                          onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              : _chats.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.chat_bubble_outline_rounded,
                              color: AppTheme.textMuted, size: 64),
                          const SizedBox(height: 16),
                          Text(
                            isStudent
                                ? 'No attendance issues raised yet.\nSubmit a verification request to start a chat.'
                                : 'No issue chats yet.',
                            style:
                                const TextStyle(color: AppTheme.textSecondary),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: AppTheme.primary,
                      backgroundColor: AppTheme.cardDark,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _chats.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _ChatListTile(
                          item: _chats[i],
                          isStudent: isStudent,
                          onTap: () => context.push(
                            '/issue-chat/${_chats[i].verificationRequestId}',
                            extra: _chats[i],
                          ),
                        ),
                      ),
                    ),
    );
  }
}

class _ChatListTile extends StatelessWidget {
  final IssueChatListItem item;
  final bool isStudent;
  final VoidCallback onTap;
  const _ChatListTile(
      {required this.item, required this.isStudent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasUnread = item.unreadCount > 0;
    final timeStr = timeago.format(item.updatedAt);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: hasUnread
              ? AppTheme.primary.withValues(alpha: 0.06)
              : AppTheme.cardDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: hasUnread
                ? AppTheme.primary.withValues(alpha: 0.3)
                : AppTheme.borderDark,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: item.resolved
                    ? AppTheme.success.withValues(alpha: 0.12)
                    : AppTheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                item.resolved
                    ? Icons.check_circle_outline_rounded
                    : Icons.chat_bubble_outline_rounded,
                color: item.resolved ? AppTheme.success : AppTheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title row
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.eventTitle,
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 14,
                            fontWeight:
                                hasUnread ? FontWeight.w700 : FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(timeStr,
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 11)),
                    ],
                  ),
                  const SizedBox(height: 3),

                  // Subtitle
                  Row(
                    children: [
                      Text(
                        'Day ${item.day}',
                        style: const TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 8),
                      StatusChip(status: item.vrStatus, fontSize: 11),
                      if (item.resolved) ...[
                        const SizedBox(width: 6),
                        const _ResolvedBadge(),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),

                  // Last message preview
                  if (item.lastMessage != null)
                    Text(
                      '${item.lastMessage!.senderName}: ${item.lastMessage!.text}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasUnread
                            ? AppTheme.textSecondary
                            : AppTheme.textMuted,
                        fontSize: 12,
                        fontWeight:
                            hasUnread ? FontWeight.w500 : FontWeight.w400,
                      ),
                    )
                  else
                    Text(
                      item.vrReason.isNotEmpty
                          ? item.vrReason
                          : 'No messages yet — tap to start',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                          fontStyle: FontStyle.italic),
                    ),
                ],
              ),
            ),

            // Unread badge
            if (hasUnread) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${item.unreadCount}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResolvedBadge extends StatelessWidget {
  const _ResolvedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.success.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text('Resolved',
          style: TextStyle(
              color: AppTheme.success,
              fontSize: 10,
              fontWeight: FontWeight.w600)),
    );
  }
}
