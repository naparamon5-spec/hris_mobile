import 'package:flutter/material.dart';

import '../data/hris_api.dart';
import '../data/inbox_badges.dart';
import '../data/modules.dart';
import '../theme/app_colors.dart';
import '../widgets/ui.dart';
import 'approval_list_screen.dart';
import 'appraisal_cycles_screen.dart';
import 'appraisals_screen.dart';
import 'approvals_center_screen.dart';
import 'leave_hours_screen.dart';
import 'leave_of_absence_screen.dart';
import 'memos_screen.dart';
import 'other_requests_screen.dart';
import 'payslip_screen.dart';
import 'timesheet_screen.dart';

/// RECORD / REQUEST hub — mirrors the same-named group in the HRIS web sidebar.
class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  // A key that changes each time we return from an approvals screen forces the
  // FutureBuilder to re-fetch the pending counts (real-time counter).
  Key _accessKey = UniqueKey();
  void _refreshAccess() => setState(() => _accessKey = UniqueKey());

  // Appraisals and memos are switched on per company by the server.
  Future<ModuleAccess> _modules = ModuleAccess.load();

  Future<void> _handleRefresh() async {
    setState(() => _modules = ModuleAccess.load());
    await InboxBadges.instance.refresh();
    if (mounted) _refreshAccess();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: InboxBadges.instance,
        builder: (context, _) => RefreshIndicator(
          color: AppColors.brandRed,
          onRefresh: _handleRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              const Text(
                'File Request',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Log time and file requests for approval.',
                style: TextStyle(color: AppColors.inkSoft, fontSize: 14),
              ),
              const SizedBox(height: 22),
              const SmallCapsHeader('Record / Request'),
              NavListTile(
                icon: Icons.more_time_rounded,
                label: 'Leave Hours',
                color: AppColors.inkSoft,
                onTap: () => _go(context, const LeaveHoursScreen()),
              ),
              const SizedBox(height: 10),
              NavListTile(
                icon: Icons.event_busy_rounded,
                label: 'Leave of Absence',
                color: AppColors.inkSoft,
                badge: InboxBadges.instance.decisionNew('loa'),
                onTap: () =>
                    _goConsuming('loa', context, const LeaveOfAbsenceScreen()),
              ),
              const SizedBox(height: 10),
              NavListTile(
                icon: Icons.fact_check_rounded,
                label: 'Call Approval',
                color: AppColors.inkSoft,
                badge: InboxBadges.instance.decisionNew('call-approval'),
                onTap: () => _goConsuming(
                  'call-approval',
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
              const SizedBox(height: 10),
              NavListTile(
                icon: Icons.punch_clock_rounded,
                label: 'Manual Arrival/Departure',
                color: AppColors.inkSoft,
                badge: InboxBadges.instance.decisionNew('manual-ad'),
                onTap: () => _goConsuming(
                  'manual-ad',
                  context,
                  ApprovalListScreen(
                    title: 'Manual Arrival/Departure',
                    subtitle: 'File and track manual time in/out requests.',
                    icon: Icons.punch_clock_rounded,
                    txnDateLabel: 'MAD date',
                    showWitnessedBy: true,
                    type: 'manual-ad',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              NavListTile(
                icon: Icons.access_time_filled_rounded,
                label: 'Overtime',
                color: AppColors.inkSoft,
                badge: InboxBadges.instance.decisionNew('overtime'),
                onTap: () => _goConsuming(
                  'overtime',
                  context,
                  ApprovalListScreen(
                    title: 'Overtime',
                    subtitle: 'File and track overtime requests.',
                    icon: Icons.access_time_filled_rounded,
                    txnDateLabel: 'Overtime date',
                    showHours: true,
                    type: 'overtime',
                  ),
                ),
              ),
              const SizedBox(height: 10),
              NavListTile(
                icon: Icons.view_week_rounded,
                label: 'Timesheet',
                color: AppColors.inkSoft,
                badge: InboxBadges.instance.timesheetNew,
                onTap: () {
                  InboxBadges.instance.consumeKinds(InboxBadges.timesheetKinds);
                  _go(context, const TimesheetScreen());
                },
              ),
              const SizedBox(height: 10),
              NavListTile(
                icon: Icons.receipt_long_rounded,
                label: 'Payslip',
                color: AppColors.inkSoft,
                badge: InboxBadges.instance.payslipNew,
                onTap: () {
                  InboxBadges.instance.consumeKinds(InboxBadges.payslipKinds);
                  _go(context, const PayslipScreen());
                },
              ),
              // ---- Other Requests (COE/EPP/ID/...) — every company ----
              const SizedBox(height: 10),
              NavListTile(
                icon: Icons.post_add_rounded,
                label: 'Other Requests',
                color: AppColors.inkSoft,
                onTap: () => _go(context, const OtherRequestsScreen()),
              ),
              // ---- Appraisals — only companies that have them switched on ----
              FutureBuilder<ModuleAccess>(
                future: _modules,
                builder: (context, snap) => !(snap.data?.appraisals ?? false)
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: NavListTile(
                          icon: Icons.workspace_premium_rounded,
                          label: 'Appraisals',
                          color: AppColors.inkSoft,
                          badge: InboxBadges.instance.appraisalNew,
                          onTap: () {
                            InboxBadges.instance.consumeKinds(
                              InboxBadges.appraisalKinds,
                            );
                            _go(context, const AppraisalsScreen());
                          },
                        ),
                      ),
              ),
              // ---- Approvers only — shown when the signed-in user is a department
              // approver in vw_emp_list_with_approver (real data, not just role). ----
              FutureBuilder<ApprovalAccess>(
                key: _accessKey,
                future: HrisApi.instance.approvalAccess(),
                builder: (context, snap) {
                  final acc = snap.data;
                  if (acc == null || (!acc.isApprover && !acc.isWitness)) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 22),
                      const SmallCapsHeader('Approvals'),
                      // MAD witnesses (fm_mad_approver) decide MADs first (FWA)
                      // before the department approver.
                      if (acc.isWitness) ...[
                        NavListTile(
                          icon: Icons.visibility_rounded,
                          label: acc.pendingWitness > 0
                              ? 'Witness Approval (${acc.pendingWitness})'
                              : 'Witness Approval',
                          color: AppColors.inkSoft,
                          badge: acc.pendingWitness > 0,
                          onTap: () async {
                            await _go(
                              context,
                              const ApprovalsCenterScreen(
                                module: 'witness',
                                scope: 'pending',
                              ),
                            );
                            _refreshAccess();
                          },
                        ),
                        if (acc.isApprover) const SizedBox(height: 10),
                      ],
                      if (acc.isApprover) ...[
                        NavListTile(
                          icon: Icons.verified_user_rounded,
                          label: acc.pending > 0
                              ? 'Records Approval (${acc.pending})'
                              : 'Records Approval',
                          color: AppColors.inkSoft,
                          badge: acc.pending > 0,
                          onTap: () async {
                            await _go(
                              context,
                              const ApprovalsCenterScreen(
                                module: 'records',
                                scope: 'all',
                              ),
                            );
                            _refreshAccess();
                          },
                        ),
                        // Request Approval covers the Other Requests (COE/EPP/ITR/
                        // COL/BUP/ID from th_request_head). Shown to every approver;
                        // if the tenant has no such requests, the list is simply
                        // empty and the badge stays clear.
                        const SizedBox(height: 10),
                        NavListTile(
                          icon: Icons.assignment_turned_in_rounded,
                          label: acc.pendingRequests > 0
                              ? 'Request Approval (${acc.pendingRequests})'
                              : 'Request Approval',
                          color: AppColors.inkSoft,
                          badge: acc.pendingRequests > 0,
                          onTap: () async {
                            await _go(
                              context,
                              const ApprovalsCenterScreen(
                                module: 'requests',
                                scope: 'all',
                              ),
                            );
                            _refreshAccess();
                          },
                        ),
                      ],
                    ],
                  );
                },
              ),
              FutureBuilder<ModuleAccess>(
                future: _modules,
                builder: (context, snap) =>
                    _hrTiles(context, snap.data ?? const ModuleAccess()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hrTiles(BuildContext context, ModuleAccess access) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (access.managesAppraisals || access.managesMemos) ...[
        const SizedBox(height: 22),
        const SmallCapsHeader('Human Resources'),
        if (access.managesAppraisals)
          NavListTile(
            icon: Icons.fact_check_outlined,
            label: 'Manage appraisals',
            color: AppColors.inkSoft,
            onTap: () => _go(context, const AppraisalCyclesScreen()),
          ),
        if (access.managesAppraisals && access.managesMemos)
          const SizedBox(height: 10),
        if (access.managesMemos)
          NavListTile(
            icon: Icons.description_rounded,
            label: 'Memos',
            color: AppColors.inkSoft,
            onTap: () =>
                _go(context, MemosScreen(minReplyDays: access.minReplyDays)),
          ),
      ],
    ],
  );

  Future<void> _go(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  /// Opens a request list and clears its status-change dot.
  Future<void> _goConsuming(
    String requestType,
    BuildContext context,
    Widget screen,
  ) {
    InboxBadges.instance.consumeDecisions(requestType);
    return _go(context, screen);
  }
}
