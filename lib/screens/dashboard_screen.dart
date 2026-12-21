import 'dart:async';

import 'package:flutter/material.dart';

import '../data/app_session.dart';
import '../data/hris_api.dart';
import '../data/inbox_badges.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/async_view.dart';
import '../widgets/ui.dart';
import 'directory_screen.dart';
import 'notifications_screen.dart';
import 'leave_hours_screen.dart';
import 'whos_out_screen.dart';
import 'leave_of_absence_screen.dart';
import 'approval_list_screen.dart';
import 'approvals_center_screen.dart';
import 'other_requests_screen.dart';
import 'timesheet_screen.dart';
import 'payslip_screen.dart';
import 'home_shell.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          _TopBar(),
          const SizedBox(height: 16),
          _TodayCard(),
          const SizedBox(height: 20),
          SectionHeader(
            title: 'Leave credits',
            actionLabel: 'View details',
            onAction: () => _go(context, const LeaveHoursScreen()),
          ),
          const SizedBox(height: 12),
          _LeaveBalance(),
          const SizedBox(height: 20),
          const SectionHeader(title: 'Quick actions'),
          const SizedBox(height: 12),
          _QuickActions(),
          const SizedBox(height: 20),
          SectionHeader(
            title: "Who's out today",
            actionLabel: 'Calendar',
            // Switch to the Who's Out tab (keeps the bottom nav, no back button).
            onAction: () => HomeShellScope.of(context)?.selectTab(2),
          ),
          const SizedBox(height: 12),
          _WhosOutToday(),
          _ApproverPendingSection(),
          const SizedBox(height: 20),
          SectionHeader(
            title: 'Recent activity',
            actionLabel: 'View all',
            onAction: () => HomeShellScope.of(context)?.selectTab(1),
          ),
          const SizedBox(height: 12),
          _RecentActivity(),
        ],
      ),
    );
  }

  void _go(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}

class _TopBar extends StatelessWidget {
  /// First name, capitalized (e.g. "RAMON ARGONZA NAPA" -> "Ramon").
  String _firstName(String? full) {
    final name = (full ?? 'there').trim();
    if (name.isEmpty) return 'there';
    final first = name.split(' ').first;
    return first[0].toUpperCase() + first.substring(1).toLowerCase();
  }

  /// The employee's company (full name) under the greeting. The position
  /// lives on the Profile screen, so it isn't repeated here.
  String _companyLine() {
    final s = AppSession.instance;
    final name = (s.company?.isNotEmpty ?? false) ? s.company! : s.tenant?.name;
    return (name ?? '').trim();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          // Switch to the Profile tab so the bottom nav stays visible, instead
          // of pushing a full-screen route over the shell.
          onTap: () => HomeShellScope.of(context)?.selectTab(3),
          child: UserAvatar(name: AppSession.instance.userName ?? '', size: 44),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hello, ${_firstName(AppSession.instance.userName)} 👋',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              if (_companyLine().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  _companyLine(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.inkSoft,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        _circleIcon(
          context,
          icon: Icons.groups_outlined,
          tooltip: 'My Community',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const DirectoryScreen()),
          ),
        ),
        const SizedBox(width: 8),
        ListenableBuilder(
          listenable: InboxBadges.instance,
          builder: (context, _) => _circleIcon(
            context,
            icon: Icons.notifications_none_rounded,
            tooltip: 'Notifications',
            badge: InboxBadges.instance.hasUnread,
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              );
              InboxBadges.instance.refresh();
            },
          ),
        ),
      ],
    );
  }

  Widget _circleIcon(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    bool badge = false,
    VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.line, width: 1),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, color: AppColors.ink, size: 21),
              if (badge)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.brandRed,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.card, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final actions = [
      _QA(
        Icons.event_busy_outlined,
        'Leave',
        () => _go(context, const LeaveOfAbsenceScreen()),
      ),
      _QA(
        Icons.fact_check_outlined,
        'Call Approval',
        () => _go(
          context,
          ApprovalListScreen(
            title: 'Call Approval',
            subtitle: 'File and track call approval requests.',
            icon: Icons.fact_check_rounded,
            txnDateLabel: 'CA date',
            type: 'call-approval',
          ),
        ),
      ),
      _QA(
        Icons.calendar_month_outlined,
        'Timesheet',
        () => _go(context, const TimesheetScreen()),
      ),
      _QA(
        Icons.receipt_long_outlined,
        'Payslip',
        () => _go(context, const PayslipScreen()),
      ),
    ];
    // Equal-height tiles even when a label (e.g. "Call Approval") wraps.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < actions.length; i++) ...[
            Expanded(child: actions[i]),
            if (i != actions.length - 1) const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }

  void _go(BuildContext context, Widget s) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => s));
}

class _QA extends StatelessWidget {
  const _QA(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line, width: 1),
          boxShadow: kSoftShadow,
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.inkSoft.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.inkSoft, size: 20),
            ),
            const SizedBox(height: 8),
            // One line; long labels ("Call Approval") shrink to fit the tile.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Slim "today" banner: date, shift window and an attendance status pill.
/// Informational only — no clock in/out controls.
/// Header card that shows today's date and the tenant's *real* next payday —
/// sourced from fm_pay_calendar via /auth/pay-calendar/next, so semi-monthly
/// (Ardent), monthly, weekly, weekend-shifted, or holiday-shifted paydays all
/// display accurately with no hardcoded 15th/30th assumption.
///
/// Re-checks the payday when the date changes — at midnight while the app is
/// open, or on resume from the background — so the day after payday it moves
/// on to the next payday without needing a restart.
class _TodayCard extends StatefulWidget {
  @override
  State<_TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<_TodayCard> with WidgetsBindingObserver {
  late Future<PayCalendarNext?> _future;
  late DateTime _day;
  Timer? _midnight;
  PayCalendarNext? _last; // shown while a day-change reload is in flight

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _today() != _day) {
      setState(_load);
    }
  }

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  void _load() {
    _day = _today();
    _future = HrisApi.instance.nextPayCalendar();
    _midnight?.cancel();
    final next = DateTime(_day.year, _day.month, _day.day + 1);
    _midnight = Timer(
      next.difference(DateTime.now()) + const Duration(seconds: 1),
      () {
        if (mounted) setState(_load);
      },
    );
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const _wd = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PayCalendarNext?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.done) _last = snap.data;
        return _build(snap.data ?? _last);
      },
    );
  }

  Widget _build(PayCalendarNext? cal) {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final wd = _wd[today.weekday - 1];
    final todayLabel = '$wd, ${_months[today.month - 1]} ${today.day}';

    final next = cal?.next;
    final payLabel = next == null
        ? 'Pay calendar not configured'
        : (next.daysToPayday == 0
              ? 'Payday • ${_months[next.payDate.month - 1]} ${next.payDate.day}'
              : 'Next payday • ${_months[next.payDate.month - 1]} ${next.payDate.day}');
    final days = next?.daysToPayday ?? -1;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: kSoftShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.today_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  todayLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  payLabel,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (next != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: days == 0
                    ? [
                        Text(
                          'Payday',
                          style: TextStyle(
                            color: AppColors.brandRed,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            height: 1,
                          ),
                        ),
                      ]
                    : [
                        Text(
                          '$days',
                          style: TextStyle(
                            color: AppColors.brandRed,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            height: 1,
                          ),
                        ),
                        Text(
                          days == 1 ? 'day' : 'days',
                          style: const TextStyle(
                            color: AppColors.inkSoft,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                          ),
                        ),
                      ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Preview of who is on leave today, with overlapping avatars. Tapping opens
/// the full Who's Out calendar.
class _WhosOutToday extends StatelessWidget {
  /// Fetches this month from the backend (same source as the calendar) and
  /// keeps only those whose leave/CA range covers today.
  Future<List<OutEntry>> _loadToday() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final records = await HrisApi.instance.whosOutMonth(now.month, now.year);
    return records
        .map(OutEntry.fromRecord)
        .where((e) => e.covers(today))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<OutEntry>>(
      load: _loadToday,
      useGlobalLoader: true,
      builder: (context, out) {
        if (out.isEmpty) {
          return SoftCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconBadge(
                  icon: Icons.emoji_people_rounded,
                  color: AppColors.success,
                  size: 44,
                  iconSize: 22,
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Text(
                    "Everyone's in today 🎉",
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        const maxAvatars = 4;
        final shown = out.take(maxAvatars).toList();
        final extra = out.length - shown.length;

        return SoftCard(
          onTap: () => HomeShellScope.of(context)?.selectTab(2),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              SizedBox(
                width: 30.0 + (shown.length - 1) * 20 + (extra > 0 ? 20 : 0),
                height: 36,
                child: Stack(
                  children: [
                    for (int i = 0; i < shown.length; i++)
                      Positioned(
                        left: i * 20.0,
                        child: _ring(
                          child: InitialsAvatar(
                            name: shown[i].name,
                            size: 32,
                            color: shown[i].color,
                          ),
                        ),
                      ),
                    if (extra > 0)
                      Positioned(
                        left: shown.length * 20.0,
                        child: _ring(
                          child: Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: AppColors.fieldFill,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '+$extra',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.inkSoft,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${out.length} ${out.length == 1 ? "person" : "people"} out today',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      shown.map((e) => e.name.split(' ').first).join(', ') +
                          (extra > 0 ? ' & $extra more' : ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.inkSoft,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.inkFaint,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _ring({required Widget child}) => Container(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: AppColors.card,
    ),
    padding: const EdgeInsets.all(2),
    child: child,
  );
}

class _ApproverPendingSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ApprovalAccess>(
      future: HrisApi.instance.approvalAccess(),
      builder: (context, snap) {
        final acc = snap.data;
        if (acc == null ||
            (acc.pending == 0 &&
                acc.pendingRequests == 0 &&
                acc.pendingWitness == 0)) {
          return const SizedBox.shrink();
        }
        final total = acc.pending + acc.pendingRequests + acc.pendingWitness;
        // Only witness work waiting -> open the witness list directly.
        final witnessOnly =
            acc.pending == 0 &&
            acc.pendingRequests == 0 &&
            acc.pendingWitness > 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            const SectionHeader(title: 'Approvals required'),
            const SizedBox(height: 12),
            SoftCard(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ApprovalsCenterScreen(
                      module: witnessOnly ? 'witness' : 'records',
                      scope: witnessOnly ? 'pending' : 'all',
                    ),
                  ),
                );
              },
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  IconBadge(
                    icon: Icons.verified_user_rounded,
                    color: AppColors.brandRed,
                    size: 46,
                    iconSize: 24,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$total filing${total == 1 ? '' : 's'} waiting for approval',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (acc.pending > 0) '${acc.pending} records',
                            if (acc.pendingRequests > 0)
                              '${acc.pendingRequests} requests',
                            if (acc.pendingWitness > 0)
                              '${acc.pendingWitness} witness',
                          ].join(', '),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.inkFaint,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RecentItem {
  _RecentItem({
    required this.type,
    required this.app,
    required this.no,
    required this.date,
    required this.detail,
    required this.status,
    required this.sortDate,
    required this.targetScreen,
  });

  final String type;
  final String app;
  final String no;
  final String date;
  final String detail;
  final String status;
  final DateTime sortDate;
  final Widget targetScreen;
}

Future<List<_RecentItem>> _loadRecent() async {
  final items = <_RecentItem>[];

  final futures = <Future>[
    HrisApi.instance
        .requestRecords('loa')
        .then((rows) {
          for (final r in rows) {
            final d =
                r.appliedDate ?? parseAppDateTime(r.dateFrom) ?? DateTime(2000);
            items.add(
              _RecentItem(
                type: 'loa',
                app: 'LOA',
                no: r.no,
                date: r.txnDate.isNotEmpty ? r.txnDate : r.dateApplied,
                detail: r.leaveType ?? 'Leave of Absence',
                status: r.status,
                sortDate: d,
                targetScreen: LeaveOfAbsenceScreen(
                  initialRecordId: r.id.toString(),
                  initialRecordNo: r.no,
                ),
              ),
            );
          }
        })
        .catchError((_) {}),
    HrisApi.instance
        .requestRecords('call-approval')
        .then((rows) {
          for (final r in rows) {
            final d =
                parseAppDateTime(r.txnDate) ?? r.appliedDate ?? DateTime(2000);
            items.add(
              _RecentItem(
                type: 'call-approval',
                app: 'CA',
                no: r.no,
                date: r.txnDate.isNotEmpty ? r.txnDate : r.dateApplied,
                detail: 'Call Approval',
                status: r.status,
                sortDate: d,
                targetScreen: ApprovalListScreen(
                  title: 'Call Approval',
                  subtitle: 'File and track call approval requests.',
                  icon: Icons.fact_check_rounded,
                  txnDateLabel: 'CA date',
                  type: 'call-approval',
                  initialRecordId: r.id.toString(),
                  initialRecordNo: r.no,
                ),
              ),
            );
          }
        })
        .catchError((_) {}),
    HrisApi.instance
        .requestRecords('manual-ad')
        .then((rows) {
          for (final r in rows) {
            final d =
                parseAppDateTime(r.txnDate) ?? r.appliedDate ?? DateTime(2000);
            items.add(
              _RecentItem(
                type: 'manual-ad',
                app: 'MAD',
                no: r.no,
                date: r.txnDate.isNotEmpty ? r.txnDate : r.dateApplied,
                detail: 'Manual Arrival/Departure',
                status: r.status,
                sortDate: d,
                targetScreen: ApprovalListScreen(
                  title: 'Manual Arrival/Departure',
                  subtitle: 'File and track manual time in/out requests.',
                  icon: Icons.punch_clock_rounded,
                  txnDateLabel: 'MAD date',
                  showWitnessedBy: true,
                  type: 'manual-ad',
                  initialRecordId: r.id.toString(),
                  initialRecordNo: r.no,
                ),
              ),
            );
          }
        })
        .catchError((_) {}),
    HrisApi.instance
        .requestRecords('overtime')
        .then((rows) {
          for (final r in rows) {
            final d =
                parseAppDateTime(r.txnDate) ?? r.appliedDate ?? DateTime(2000);
            final hrs = r.appliedHours?.isNotEmpty == true
                ? '${r.appliedHours} hrs'
                : 'Overtime';
            items.add(
              _RecentItem(
                type: 'overtime',
                app: 'OT',
                no: r.no,
                date: r.txnDate.isNotEmpty ? r.txnDate : r.dateApplied,
                detail: hrs,
                status: r.status,
                sortDate: d,
                targetScreen: ApprovalListScreen(
                  title: 'Overtime',
                  subtitle: 'File and track overtime requests.',
                  icon: Icons.access_time_filled_rounded,
                  txnDateLabel: 'Overtime date',
                  showHours: true,
                  type: 'overtime',
                  initialRecordId: r.id.toString(),
                  initialRecordNo: r.no,
                ),
              ),
            );
          }
        })
        .catchError((_) {}),
    HrisApi.instance
        .requestRecords('other')
        .then((rows) {
          for (final r in rows) {
            final d = r.appliedDate ?? DateTime(2000);
            items.add(
              _RecentItem(
                type: 'other',
                app: r.requestType ?? 'REQ',
                no: r.no,
                date: r.dateApplied,
                detail: r.reason ?? 'Other Request',
                status: r.status,
                sortDate: d,
                targetScreen: OtherRequestsScreen(
                  initialRecordId: r.id.toString(),
                  initialRecordNo: r.no,
                ),
              ),
            );
          }
        })
        .catchError((_) {}),
  ];

  await Future.wait(futures);
  items.sort((a, b) => b.sortDate.compareTo(a.sortDate));
  return items.take(3).toList();
}

Color _recentStatusColor(String status) {
  switch (status) {
    case 'For Approval':
    case 'For Witness Approval':
    case 'Pending':
      return AppColors.warning;
    case 'Approved':
      return AppColors.success;
    case 'Posted':
      return AppColors.info;
    case 'Active':
    case 'Saved':
      return AppColors.inkSoft;
    case 'Cancelled':
    case 'Void':
      return AppColors.brandRed; // Red — cancelled/voided
    case 'Rejected':
    case 'Disapproved':
    default:
      return AppColors.brandRed;
  }
}

class _RecentActivity extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return AsyncView<List<_RecentItem>>(
      load: _loadRecent,
      useGlobalLoader: false,
      builder: (context, items) {
        if (items.isEmpty) {
          return SoftCard(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                IconBadge(
                  icon: Icons.assignment_outlined,
                  color: AppColors.inkSoft,
                  size: 44,
                  iconSize: 22,
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Text(
                    'No recent filings yet',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        return Column(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              _RecentCard(item: items[i]),
              if (i != items.length - 1) const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.item});
  final _RecentItem item;

  // Left badge stays on the brand red for every application type so the recent
  // activity list reads as one system (previously mixed red/green/yellow/blue).
  Color get _badgeColor => AppColors.brandRed;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => item.targetScreen)),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              item.app,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w900,
                color: _badgeColor,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      item.no,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: AppColors.ink,
                      ),
                    ),
                    const Spacer(),
                    StatusPill(
                      label: item.status,
                      color: _recentStatusColor(item.status),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.detail,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.inkSoft,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (item.date.isNotEmpty) ...[
                      const Text(
                        ' • ',
                        style: TextStyle(
                          color: AppColors.inkFaint,
                          fontSize: 12,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          item.date,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.inkFaint,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Leave balance hero tiles: VL / SL once the employee has those credits,
/// else Approved Leave and Approved UT (AM/PM), loaded from the API.
class _LeaveBalance extends StatelessWidget {
  // Remaining paid leave as HH:MM (matches the web / Leave Hours screen).
  String _hhmm(String? v) => (v == null || v.isEmpty) ? '— —' : v;

  @override
  Widget build(BuildContext context) {
    return AsyncView<LeaveBalance>(
      load: () => HrisApi.instance.leaveHours(),
      useGlobalLoader: true,
      builder: (context, b) {
        // New employees with no VL / SL credits yet see Approved Leave and
        // Approved UT (AM/PM); once VL or SL is assigned, always VL and SL
        // (even when used up, 00:00).
        final hasCredits = _has(b.vlPaid) || _has(b.slPaid);
        final tiles = hasCredits
            ? [
                _bigCredit(
                  context,
                  label: 'Vacation Leave',
                  short: 'VL',
                  val: _hhmm(b.vlPaid),
                  unit: '',
                  icon: Icons.beach_access_outlined,
                ),
                _bigCredit(
                  context,
                  label: 'Sick Leave',
                  short: 'SL',
                  val: _hhmm(b.slPaid),
                  unit: '',
                  icon: Icons.healing_outlined,
                ),
              ]
            : [
                _bigCredit(
                  context,
                  label: 'Approved Leave',
                  short: 'AL',
                  val: _hhmm(b.approvedLeave),
                  unit: '',
                  icon: Icons.event_note_outlined,
                ),
                _bigCredit(
                  context,
                  label: 'Approved UT (AM/PM)',
                  short: 'UT',
                  val: _hhmm(b.approvedUt),
                  unit: '',
                  icon: Icons.timelapse_outlined,
                ),
              ];
        return Row(
          children: [
            Expanded(child: tiles[0]),
            const SizedBox(width: 12),
            Expanded(child: tiles[1]),
          ],
        );
      },
    );
  }

  /// The leave type is assigned to the employee (the server sends null when
  /// it isn't; "00:00" means assigned but used up).
  static bool _has(String? v) => v != null && v.isNotEmpty;

  Widget _bigCredit(
    BuildContext context, {
    required String label,
    required String short,
    required String val,
    required IconData icon,
    String unit = 'days',
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line, width: 1),
        boxShadow: kSoftShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.brandRed.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: AppColors.brandRed, size: 18),
              ),
              const Spacer(),
              Text(
                short,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.inkFaint,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                val,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: AppColors.brandRed,
                  height: 1,
                  letterSpacing: -0.5,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkFaint,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
