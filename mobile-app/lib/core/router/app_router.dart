import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../providers/auth_provider.dart';
import '../../screens/auth/login_screen.dart';
import '../../screens/auth/register_screen.dart';
import '../../screens/student/student_shell.dart';
import '../../screens/student/student_dashboard_screen.dart';
import '../../screens/student/student_attendance_screen.dart';
import '../../screens/student/student_events_screen.dart';
import '../../screens/student/student_activity_screen.dart';
import '../../screens/student/student_profile_screen.dart';
import '../../screens/student/student_corrections_screen.dart';
import '../../screens/faculty/faculty_shell.dart';
import '../../screens/faculty/faculty_dashboard_screen.dart';
import '../../screens/faculty/faculty_events_screen.dart';
import '../../screens/faculty/faculty_create_event_screen.dart';
import '../../screens/faculty/faculty_verification_screen.dart';
import '../../screens/faculty/faculty_profile_screen.dart';
import '../../screens/faculty/faculty_event_manage_screen.dart';
import '../../screens/faculty/faculty_lecture_screen.dart';
import '../../screens/coordinator/coordinator_shell.dart';
import '../../screens/coordinator/coordinator_dashboard_screen.dart';
import '../../screens/coordinator/coordinator_students_screen.dart';
import '../../screens/coordinator/coordinator_events_screen.dart';
import '../../screens/coordinator/coordinator_profile_screen.dart';
import '../../screens/coordinator/coordinator_risk_screen.dart';
import '../../screens/coordinator/coordinator_reports_screen.dart';
import '../../screens/shared/notifications_screen.dart';
import '../../screens/shared/correction_inbox_screen.dart';
import '../../screens/shared/event_detail_screen.dart';
import '../../screens/shared/activity_log_screen.dart';
import '../../screens/shared/issue_chat_screen.dart';
import '../../screens/shared/student_report_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createRouter(AuthProvider authProvider) {
  // Determine the correct starting route based on already-resolved auth state.
  final String initialLocation = authProvider.isAuthenticated
      ? _homeForRole(authProvider.user?.role ?? 'student')
      : '/login';

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: initialLocation,
    refreshListenable: authProvider,
    redirect: (context, state) {
      final isAuth = authProvider.isAuthenticated;
      final loc = state.matchedLocation;
      final isOnAuth = loc.startsWith('/login') || loc.startsWith('/register');

      // Not logged in → send to login (unless already there)
      if (!isAuth && !isOnAuth) return '/login';

      // Logged in but on auth page → send to home
      if (isAuth && isOnAuth) {
        return _homeForRole(authProvider.user?.role ?? 'student');
      }

      // Logged in but on wrong role's home → redirect to correct home
      if (isAuth) {
        final role = authProvider.user?.role ?? 'student';
        final home = _homeForRole(role);
        // Only redirect if they're at the root of a different role's section
        if (role == 'student' &&
            (loc.startsWith('/faculty') || loc.startsWith('/coordinator'))) {
          return home;
        }
        // eventfaculty can access both /faculty AND /coordinator routes
        if (role == 'eventfaculty' && loc.startsWith('/student')) {
          return home;
        }
        if (role == 'coordinator' &&
            (loc.startsWith('/student') || loc.startsWith('/faculty'))) {
          return home;
        }
      }

      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),

      // ── Student shell ──────────────────────────────────────────────────────
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => StudentShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/student',
              builder: (_, __) => const StudentDashboardScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/student/attendance',
              builder: (_, state) {
                final tab = (state.extra as int?) ?? 0;
                return StudentAttendanceScreen(initialTab: tab);
              },
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/student/events',
              builder: (_, __) => const StudentEventsScreen(),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) =>
                      EventDetailScreen(eventId: state.pathParameters['id']!),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/student/activity',
              builder: (_, __) => const StudentActivityScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/student/profile',
              builder: (_, __) => const StudentProfileScreen(),
            ),
          ]),
        ],
      ),

      // ── Faculty shell ──────────────────────────────────────────────────────
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => FacultyShell(shell: shell),
        branches: [
          // index 0 — Home / Dashboard
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/faculty',
              builder: (_, __) => const FacultyDashboardScreen(),
            ),
          ]),
          // index 1 — Lecture Attendance
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/faculty/lecture',
              builder: (_, __) => const FacultyLectureScreen(),
            ),
          ]),
          // index 2 — Events
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/faculty/events',
              builder: (_, __) => const FacultyEventsScreen(),
              routes: [
                GoRoute(
                  path: 'create',
                  builder: (_, __) => const FacultyCreateEventScreen(),
                ),
                GoRoute(
                  path: ':id',
                  builder: (_, state) =>
                      EventDetailScreen(eventId: state.pathParameters['id']!),
                  routes: [
                    GoRoute(
                      path: 'manage',
                      builder: (_, state) => FacultyEventManageScreen(
                        eventId: state.pathParameters['id']!,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ]),
          // index 3 — Verification
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/faculty/verification',
              builder: (_, __) => const FacultyVerificationScreen(),
            ),
          ]),
          // index 4 — Profile
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/faculty/profile',
              builder: (_, __) => const FacultyProfileScreen(),
            ),
          ]),
        ],
      ),

      // ── Coordinator shell ──────────────────────────────────────────────────
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => CoordinatorShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/coordinator',
              builder: (_, __) => const CoordinatorDashboardScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/coordinator/students',
              builder: (_, __) => const CoordinatorStudentsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/coordinator/events',
              builder: (_, __) => const CoordinatorEventsScreen(),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) =>
                      EventDetailScreen(eventId: state.pathParameters['id']!),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/coordinator/issue-chats',
              builder: (_, __) => const ActivityLogScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/coordinator/risk',
              builder: (_, __) => const CoordinatorRiskScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/coordinator/profile',
              builder: (_, __) => const CoordinatorProfileScreen(),
            ),
          ]),
        ],
      ),

      // ── Shared ─────────────────────────────────────────────────────────────
      GoRoute(
        path: '/notifications',
        builder: (_, __) => const NotificationsScreen(),
      ),
      // Feature 1 — Attendance Issue Solver (CorrectionRequest flow)
      GoRoute(
        path: '/student/corrections',
        builder: (_, __) => const StudentCorrectionsScreen(),
      ),
      GoRoute(
        path: '/corrections/inbox',
        builder: (_, __) => const CorrectionInboxScreen(),
      ),
      // Feature 4 — async CSV report (coordinator)
      GoRoute(
        path: '/coordinator/reports',
        builder: (_, __) => const CoordinatorReportsScreen(),
      ),
      GoRoute(
        path: '/activity-log',
        builder: (_, __) => const ActivityLogScreen(),
      ),
      GoRoute(
        path: '/issue-chat/:id',
        builder: (_, state) => IssueChatScreen(
          requestId: state.pathParameters['id']!,
        ),
      ),
      // ── Student attendance report ──────────────────────────────────────────
      GoRoute(
        path: '/report',
        builder: (_, __) => const StudentReportScreen(),
      ),
      GoRoute(
        path: '/report/:studentId',
        builder: (_, state) => StudentReportScreen(
          studentId: state.pathParameters['studentId'],
        ),
      ),
      // ── Coordinator views accessible to eventfaculty via push ──────────────
      GoRoute(
        path: '/shared/students',
        builder: (_, __) => const CoordinatorStudentsScreen(),
      ),
      GoRoute(
        path: '/shared/risk',
        builder: (_, __) => const CoordinatorRiskScreen(),
      ),
    ],
  );
}

String _homeForRole(String role) {
  switch (role) {
    case 'eventfaculty':
      return '/faculty';
    case 'coordinator':
      return '/coordinator';
    default:
      return '/student';
  }
}
