import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/event_service.dart';
import '../../models/event_model.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';
import 'package:intl/intl.dart';

class FacultyEventsScreen extends StatefulWidget {
  const FacultyEventsScreen({super.key});

  @override
  State<FacultyEventsScreen> createState() => _FacultyEventsScreenState();
}

class _FacultyEventsScreenState extends State<FacultyEventsScreen>
    with SingleTickerProviderStateMixin {
  final _service = EventService();
  late TabController _tabCtrl;
  List<EventModel> _myEvents = [];
  List<EventModel> _allEvents = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getMyEvents(),
        _service.getAllEvents(limit: 50),
      ]);
      setState(() {
        _myEvents = results[0] as List<EventModel>;
        _allEvents =
            (results[1] as Map<String, dynamic>)['events'] as List<EventModel>;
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
      appBar: AppBarWithNotifications(title: 'Events'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/faculty/events/create'),
        backgroundColor: AppTheme.primary,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('Create Event',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: Column(
        children: [
          Container(
            color: AppTheme.surfaceDark,
            child: TabBar(
              controller: _tabCtrl,
              indicatorColor: AppTheme.primary,
              labelColor: AppTheme.primary,
              unselectedLabelColor: AppTheme.textMuted,
              tabs: [
                Tab(text: 'My Events (${_myEvents.length})'),
                Tab(text: 'All Events'),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: LoadingShimmer(itemCount: 5, itemHeight: 100),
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
                    : TabBarView(
                        controller: _tabCtrl,
                        children: [
                          _EventList(
                            events: _myEvents,
                            onTap: (e) => context.go('/faculty/events/${e.id}'),
                            emptyMessage: 'No events created yet',
                          ),
                          _EventList(
                            events: _allEvents,
                            onTap: (e) => context.go('/faculty/events/${e.id}'),
                            emptyMessage: 'No events found',
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

class _EventList extends StatelessWidget {
  final List<EventModel> events;
  final ValueChanged<EventModel> onTap;
  final String emptyMessage;
  const _EventList(
      {required this.events, required this.onTap, required this.emptyMessage});

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.event_busy_rounded,
                color: AppTheme.textMuted, size: 64),
            const SizedBox(height: 16),
            Text(emptyMessage,
                style: const TextStyle(color: AppTheme.textSecondary)),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: events.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _EventTile(
        event: events[i],
        onTap: () => onTap(events[i]),
      ),
    );
  }
}

class _EventTile extends StatelessWidget {
  final EventModel event;
  final VoidCallback onTap;
  const _EventTile({required this.event, required this.onTap});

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
                const Icon(Icons.people_outline,
                    size: 13, color: AppTheme.textMuted),
                const SizedBox(width: 5),
                Text('${event.participantIds.length}',
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
