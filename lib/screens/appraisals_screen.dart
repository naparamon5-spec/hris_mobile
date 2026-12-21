import 'package:flutter/material.dart';

import '../data/appraisals.dart';
import '../theme/app_colors.dart';
import '../widgets/async_view.dart';
import '../widgets/module_ui.dart';
import '../widgets/ui.dart';
import 'appraisal_screen.dart';

/// My performance reviews, and the people I rate.
class AppraisalsScreen extends StatefulWidget {
  const AppraisalsScreen({super.key, this.api});
  final AppraisalApi? api;

  @override
  State<AppraisalsScreen> createState() => _AppraisalsScreenState();
}

class _AppraisalsScreenState extends State<AppraisalsScreen> {
  late final _api = widget.api ?? AppraisalApi();
  final _reload = AsyncViewController();

  @override
  void dispose() {
    _reload.dispose();
    super.dispose();
  }

  Future<void> _open(AppraisalCard a) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AppraisalScreen(id: a.id, api: widget.api)));
    if (mounted) _reload.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Appraisals')),
      body: SafeArea(
        top: false,
        child: AsyncView(
          controller: _reload,
          load: _api.mine,
          builder: (context, data) {
            final groups = [
              ('People to rate', data.toRate.where((a) => a.isOpen).toList()),
              ('My appraisals', data.mine),
              (
                'People you have rated',
                data.toRate.where((a) => !a.isOpen).toList()
              ),
            ].where((g) => g.$2.isNotEmpty).toList();
            return RefreshIndicator(
              color: AppColors.brandRed,
              onRefresh: () async => _reload.reload(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  if (groups.isEmpty)
                    const EmptyNote(
                        'No appraisals yet. You will see yours here when HR '
                        'opens a cycle.'),
                  for (final (title, cards) in groups) ...[
                    SmallCapsHeader(title),
                    for (final a in cards) ...[
                      _Card(a, () => _open(a)),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 14),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.a, this.onTap);
  final AppraisalCard a;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final due = a.due();
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(
              icon: a.isMine
                  ? Icons.workspace_premium_rounded
                  : Icons.person_rounded,
              color: AppColors.inkSoft),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.isMine ? a.cycle.name : a.employee.name,
                    style: cardTitle),
                const SizedBox(height: 2),
                Text(
                    a.isMine
                        ? a.cycle.period
                        : [
                            a.employee.position,
                            a.cycle.name,
                            if (a.myRole == 'hr') 'HR rating',
                          ].where((s) => s.isNotEmpty).join(' · '),
                    style: mutedText),
                if (due.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(due,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: a.isOpen && a.isLate()
                              ? AppColors.defaultBrand
                              : const Color(0xFFA35A0B))),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    LookPill(a.look),
                    if (a.displayScore != null)
                      Text(
                          [scoreText(a.displayScore), a.grade]
                              .where((s) => s.isNotEmpty)
                              .join(' · '),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: AppColors.ink)),
                  ],
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.inkFaint),
        ],
      ),
    );
  }
}
