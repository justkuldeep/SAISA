import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import '../../services/event_service.dart';
import '../../models/event_model.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';
import 'package:intl/intl.dart';

class FacultyDashboardScreen extends StatefulWidget {
  const FacultyDashboardScreen({super.key});

  @override
  State<FacultyDashboardScreen> createState() => _FacultyDashboardScreenState();
}

class _FacultyDashboardScreenState extends State<FacultyDashboardScreen> {
  final _eventService = EventService();
  List<EventModel> _myEvents = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationProvider>().fetchNotifications();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final events = await _eventService.getMyEvents();
      setState(() {
        _myEvents = events;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'Faculty Dashboard'),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppTheme.primary,
        backgroundColor: AppTheme.cardDark,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Greeting banner
              _FacultyBanner(name: user?.name ?? 'Faculty'),
              const SizedBox(height: 24),

              // Stats row
              if (!_loading && _error == null) _StatsRow(events: _myEvents),
              const SizedBox(height: 24),

              // My events
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'My Events',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go('/faculty/events/create'),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Create'),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (_loading)
                const LoadingShimmer(itemCount: 3, itemHeight: 100)
              else if (_error != null)
                Center(
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline,
                          color: AppTheme.error, size: 48),
                      const SizedBox(height: 12),
                      Text(_error!,
                          style:
                              const TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 16),
                      OutlinedButton(
                          onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              else if (_myEvents.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: AppTheme.cardDark,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderDark),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.event_note_rounded,
                          color: AppTheme.textMuted, size: 48),
                      const SizedBox(height: 12),
                      const Text('No events created yet',
                          style: TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () => context.go('/faculty/events/create'),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Create Event'),
                      ),
                    ],
                  ),
                )
              else
                ..._myEvents.take(5).map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _FacultyEventCard(
                        event: e,
                        onTap: () => context.go('/faculty/events/${e.id}'),
                      ),
                    )),

              if (_myEvents.length > 5)
                Center(
                  child: TextButton(
                    onPressed: () => context.go('/faculty/events'),
                    child: Text('View all ${_myEvents.length} events'),
                  ),
                ),

              const SizedBox(height: 24),

              // Quick actions
              const Text(
                'Quick Actions',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionButton(
                      label: 'Take Attendance',
                      icon: Icons.edit_note_rounded,
                      color: AppTheme.primary,
                      onTap: () => context.go('/faculty/lecture'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickActionButton(
                      label: 'Verify Requests',
                      icon: Icons.verified_user_rounded,
                      color: AppTheme.secondary,
                      onTap: () => context.go('/faculty/verification'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionButton(
                      label: 'Issue Chats',
                      icon: Icons.chat_bubble_outline_rounded,
                      color: AppTheme.accent,
                      onTap: () => context.push('/activity-log'),
                    ),
                  ),
                ],
              ),

              // ── Coordinator panel (eventfaculty also acts as coordinator) ──
              if (user?.isFaculty == true) ...[
                const SizedBox(height: 28),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: AppTheme.accent.withValues(alpha: 0.3)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.admin_panel_settings_rounded,
                              color: AppTheme.accent, size: 14),
                          SizedBox(width: 5),
                          Text('Coordinator Panel',
                              style: TextStyle(
                                  color: AppTheme.accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionButton(
                        label: 'My Students',
                        icon: Icons.people_rounded,
                        color: AppTheme.secondary,
                        onTap: () => context.push('/shared/students'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickActionButton(
                        label: 'Risk Report',
                        icon: Icons.trending_down_rounded,
                        color: AppTheme.error,
                        onTap: () => context.push('/shared/risk'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionButton(
                        label: 'Correction Inbox',
                        icon: Icons.inbox_rounded,
                        color: AppTheme.primary,
                        onTap: () => context.push('/corrections/inbox'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _QuickActionButton(
                        label: 'CSV Report',
                        icon: Icons.download_rounded,
                        color: AppTheme.warning,
                        onTap: () => context.push('/coordinator/reports'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionButton(
                        label: 'Issue Chats (Coordinator)',
                        icon: Icons.chat_bubble_outline_rounded,
                        color: AppTheme.info,
                        onTap: () => context.push('/activity-log'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FacultyBanner extends StatelessWidget {
  final String name;
  const _FacultyBanner({required this.name});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A1A4E), AppTheme.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Welcome back,',
                    style: TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 4),
                Text(name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                const Text('Event Faculty',
                    style: TextStyle(color: Colors.white60, fontSize: 13)),
              ],
            ),
          ),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(14),
            ),
            child:
                const Icon(Icons.badge_rounded, color: Colors.white, size: 28),
          ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final List<EventModel> events;
  const _StatsRow({required this.events});

  @override
  Widget build(BuildContext context) {
    final upcoming = events.where((e) => e.isUpcoming).length;
    final ongoing = events.where((e) => e.isOngoing).length;
    final completed = events.where((e) => e.isCompleted).length;

    return Row(
      children: [
        Expanded(
            child: _StatPill(
                label: 'Upcoming', value: '$upcoming', color: AppTheme.info)),
        const SizedBox(width: 10),
        Expanded(
            child: _StatPill(
                label: 'Ongoing',
                value: '$ongoing',
                color: AppTheme.secondary)),
        const SizedBox(width: 10),
        Expanded(
            child: _StatPill(
                label: 'Done', value: '$completed', color: AppTheme.success)),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatPill(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _QuickActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FacultyEventCard extends StatelessWidget {
  final EventModel event;
  final VoidCallback onTap;
  const _FacultyEventCard({required this.event, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd MMM yyyy').format(event.date);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.borderDark),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.event_rounded,
                  color: AppTheme.primary, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.title,
                      style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 12, color: AppTheme.textMuted),
                      const SizedBox(width: 4),
                      Text(dateStr,
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 12)),
                      const SizedBox(width: 12),
                      const Icon(Icons.people_outline,
                          size: 12, color: AppTheme.textMuted),
                      const SizedBox(width: 4),
                      Text('${event.participantIds.length}',
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            StatusChip(status: event.status),
          ],
        ),
      ),
    );
  }
}
