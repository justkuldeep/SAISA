import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/event_service.dart';
import '../../models/event_model.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';
import 'package:intl/intl.dart';

class StudentEventsScreen extends StatefulWidget {
  const StudentEventsScreen({super.key});

  @override
  State<StudentEventsScreen> createState() => _StudentEventsScreenState();
}

class _StudentEventsScreenState extends State<StudentEventsScreen> {
  final _service = EventService();
  List<EventModel> _events = [];
  bool _loading = true;
  String? _error;
  String? _statusFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result =
          await _service.getAllEvents(status: _statusFilter, limit: 50);
      setState(() {
        _events = result['events'];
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
    final userId = context.watch<AuthProvider>().user?.id ?? '';

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'Events'),
      body: Column(
        children: [
          _FilterBar(
            selected: _statusFilter,
            onChanged: (s) {
              setState(() => _statusFilter = s);
              _load();
            },
          ),
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: LoadingShimmer(itemCount: 5, itemHeight: 120),
                  )
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.error_outline,
                                color: AppTheme.error, size: 48),
                            const SizedBox(height: 12),
                            Text(_error!,
                                style: const TextStyle(
                                    color: AppTheme.textSecondary)),
                            const SizedBox(height: 16),
                            OutlinedButton(
                                onPressed: _load, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : _events.isEmpty
                        ? const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.event_busy_rounded,
                                    color: AppTheme.textMuted, size: 64),
                                SizedBox(height: 16),
                                Text('No events found',
                                    style: TextStyle(
                                        color: AppTheme.textSecondary)),
                              ],
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppTheme.primary,
                            backgroundColor: AppTheme.cardDark,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: _events.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (_, i) => _EventCard(
                                event: _events[i],
                                userId: userId,
                                onTap: () => context
                                    .go('/student/events/${_events[i].id}'),
                                onRegistered: _load,
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onChanged;
  const _FilterBar({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final filters = [
      (null, 'All'),
      ('upcoming', 'Upcoming'),
      ('ongoing', 'Ongoing'),
      ('completed', 'Completed'),
    ];

    return Container(
      height: 48,
      color: AppTheme.surfaceDark,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: filters.map((f) {
          final isSelected = selected == f.$1;
          return GestureDetector(
            onTap: () => onChanged(f.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: isSelected ? AppTheme.primary : AppTheme.cardDark,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? AppTheme.primary : AppTheme.borderDark,
                ),
              ),
              child: Center(
                child: Text(
                  f.$2,
                  style: TextStyle(
                    color: isSelected ? Colors.white : AppTheme.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _EventCard extends StatefulWidget {
  final EventModel event;
  final String userId;
  final VoidCallback onTap;
  final VoidCallback onRegistered;
  const _EventCard({
    required this.event,
    required this.userId,
    required this.onTap,
    required this.onRegistered,
  });

  @override
  State<_EventCard> createState() => _EventCardState();
}

class _EventCardState extends State<_EventCard> {
  final _service = EventService();
  bool _registering = false;

  bool get _isRegistered =>
      widget.userId.isNotEmpty &&
      widget.event.participantIds.contains(widget.userId);

  Future<void> _register() async {
    setState(() => _registering = true);
    try {
      await _service.registerForEvent(widget.event.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Registered successfully'),
            backgroundColor: AppTheme.success,
          ),
        );
        widget.onRegistered();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(e.toString()), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) setState(() => _registering = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd MMM yyyy').format(widget.event.date);
    final canRegister =
        widget.event.canRegister && !_isRegistered && widget.userId.isNotEmpty;
    final isFull = widget.event.maxParticipants != null &&
        widget.event.participantIds.length >= widget.event.maxParticipants!;

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _isRegistered
                ? AppTheme.success.withValues(alpha: 0.4)
                : AppTheme.borderDark,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.event.title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_isRegistered)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.success.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: AppTheme.success.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded,
                            color: AppTheme.success, size: 12),
                        SizedBox(width: 4),
                        Text('Enrolled',
                            style: TextStyle(
                                color: AppTheme.success,
                                fontSize: 11,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                StatusChip(status: widget.event.status),
              ],
            ),
            if (widget.event.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                widget.event.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.calendar_today_outlined,
                    size: 14, color: AppTheme.textMuted),
                const SizedBox(width: 6),
                Text(dateStr,
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12)),
                const SizedBox(width: 14),
                const Icon(Icons.location_on_outlined,
                    size: 14, color: AppTheme.textMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    widget.event.venue,
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.people_outline,
                    size: 14, color: AppTheme.textMuted),
                const SizedBox(width: 4),
                Text(
                  widget.event.maxParticipants != null
                      ? '${widget.event.participantIds.length}/${widget.event.maxParticipants}'
                      : '${widget.event.participantIds.length}',
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
              ],
            ),
            // Register button — shown only when canRegister
            if (canRegister || isFull) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: isFull
                    ? Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.textMuted.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: AppTheme.textMuted.withValues(alpha: 0.2)),
                        ),
                        child: const Center(
                          child: Text('Event Full',
                              style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                        ),
                      )
                    : ElevatedButton.icon(
                        onPressed: _registering ? null : _register,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: _registering
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.how_to_reg_rounded, size: 16),
                        label: Text(_registering ? 'Registering…' : 'Register'),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
