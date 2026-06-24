import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/event_service.dart';
import '../../models/event_model.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';
import 'package:intl/intl.dart';

class CoordinatorEventsScreen extends StatefulWidget {
  const CoordinatorEventsScreen({super.key});

  @override
  State<CoordinatorEventsScreen> createState() =>
      _CoordinatorEventsScreenState();
}

class _CoordinatorEventsScreenState extends State<CoordinatorEventsScreen> {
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
          await _service.getAllEvents(status: _statusFilter, limit: 100);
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
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'All Events'),
      body: Column(
        children: [
          // Filter bar
          Container(
            height: 48,
            color: AppTheme.surfaceDark,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                (null, 'All'),
                ('upcoming', 'Upcoming'),
                ('ongoing', 'Ongoing'),
                ('completed', 'Completed'),
                ('cancelled', 'Cancelled'),
              ].map((f) {
                final isSelected = _statusFilter == f.$1;
                return GestureDetector(
                  onTap: () {
                    setState(() => _statusFilter = f.$1);
                    _load();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primary : AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color:
                            isSelected ? AppTheme.primary : AppTheme.borderDark,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        f.$2,
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : AppTheme.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: LoadingShimmer(itemCount: 6, itemHeight: 110),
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
                                  const SizedBox(height: 10),
                              itemBuilder: (_, i) => _CoordEventCard(
                                event: _events[i],
                                onTap: () => context
                                    .go('/coordinator/events/${_events[i].id}'),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _CoordEventCard extends StatelessWidget {
  final EventModel event;
  final VoidCallback onTap;
  const _CoordEventCard({required this.event, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd MMM yyyy').format(event.date);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.borderDark),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(event.title,
                      style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600)),
                ),
                StatusChip(status: event.status),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.calendar_today_outlined,
                    size: 13, color: AppTheme.textMuted),
                const SizedBox(width: 5),
                Text(dateStr,
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12)),
                const SizedBox(width: 14),
                const Icon(Icons.location_on_outlined,
                    size: 13, color: AppTheme.textMuted),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(event.venue,
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 12),
                      overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.people_outline,
                    size: 13, color: AppTheme.textMuted),
                const SizedBox(width: 5),
                Text('${event.participantIds.length} participants',
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12)),
                if (event.durationDays > 1) ...[
                  const SizedBox(width: 14),
                  const Icon(Icons.schedule_outlined,
                      size: 13, color: AppTheme.textMuted),
                  const SizedBox(width: 5),
                  Text('${event.durationDays} days',
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 12)),
                ],
                if (event.createdByName != null) ...[
                  const Spacer(),
                  Text('by ${event.createdByName}',
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 11)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
