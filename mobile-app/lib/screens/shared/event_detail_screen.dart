import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../providers/auth_provider.dart';
import '../../services/event_service.dart';
import '../../models/event_model.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';

class EventDetailScreen extends StatefulWidget {
  final String eventId;
  const EventDetailScreen({super.key, required this.eventId});

  @override
  State<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends State<EventDetailScreen> {
  final _service = EventService();
  EventModel? _event;
  bool _loading = true;
  String? _error;
  bool _registering = false;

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
      final event = await _service.getEventById(widget.eventId);
      setState(() {
        _event = event;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _register() async {
    setState(() => _registering = true);
    try {
      await _service.registerForEvent(widget.eventId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Registered successfully'),
              backgroundColor: AppTheme.success),
        );
        _load();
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
    final user = context.watch<AuthProvider>().user;

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(
        title: const Text('Event Details'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: LoadingShimmer(itemCount: 4, itemHeight: 100),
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
                          style:
                              const TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 16),
                      OutlinedButton(
                          onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              : _event == null
                  ? const SizedBox.shrink()
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header card
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  AppTheme.primary,
                                  AppTheme.primaryDark
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _event!.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    StatusChip(status: _event!.status),
                                  ],
                                ),
                                if (_event!.description.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    _event!.description,
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 14),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Details
                          _DetailCard(event: _event!),
                          const SizedBox(height: 20),

                          // Participants count
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.cardDark,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.borderDark),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.people_rounded,
                                    color: AppTheme.secondary, size: 22),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_event!.participantIds.length} Registered',
                                      style: const TextStyle(
                                          color: AppTheme.textPrimary,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600),
                                    ),
                                    if (_event!.maxParticipants != null)
                                      Text(
                                        'Max: ${_event!.maxParticipants}',
                                        style: const TextStyle(
                                            color: AppTheme.textMuted,
                                            fontSize: 12),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // Register button for students
                          if (user?.isStudent == true &&
                              _event!.canRegister) ...[
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: _registering ? null : _register,
                                icon: _registering
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white),
                                      )
                                    : const Icon(Icons.how_to_reg_rounded),
                                label: Text(_registering
                                    ? 'Registering…'
                                    : 'Register for Event'),
                              ),
                            ),
                          ],

                          // Manage button for faculty who created or are assigned
                          if (user?.isFaculty == true &&
                              (user!.id == _event!.createdById ||
                                  user.id == _event!.assignedFacultyId)) ...[
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => context.push(
                                    '/faculty/events/${widget.eventId}/manage'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.secondary,
                                  foregroundColor: Colors.white,
                                ),
                                icon: const Icon(Icons.manage_accounts_rounded),
                                label: const Text('Manage Event'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  final EventModel event;
  const _DetailCard({required this.event});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('EEEE, dd MMMM yyyy').format(event.date);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Column(
        children: [
          _Row(
              icon: Icons.calendar_today_outlined,
              label: 'Date',
              value: dateStr),
          const Divider(height: 1, color: AppTheme.borderDark),
          _Row(
              icon: Icons.location_on_outlined,
              label: 'Venue',
              value: event.venue),
          const Divider(height: 1, color: AppTheme.borderDark),
          _Row(
              icon: Icons.schedule_outlined,
              label: 'Duration',
              value:
                  '${event.durationDays} day${event.durationDays > 1 ? 's' : ''}'),
          if (event.createdByName != null) ...[
            const Divider(height: 1, color: AppTheme.borderDark),
            _Row(
                icon: Icons.person_outline,
                label: 'Organized by',
                value: event.createdByName!),
          ],
          if (event.assignedFacultyName != null) ...[
            const Divider(height: 1, color: AppTheme.borderDark),
            _Row(
                icon: Icons.badge_outlined,
                label: 'Faculty',
                value: event.assignedFacultyName!),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _Row({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primary, size: 18),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              const SizedBox(height: 2),
              Text(value,
                  style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ],
      ),
    );
  }
}
