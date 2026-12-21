import 'package:flutter/material.dart';

import '../data/appraisals.dart';
import '../theme/app_colors.dart';
import '../widgets/async_view.dart';
import '../widgets/module_ui.dart';
import '../widgets/ui.dart';
import 'appraisal_cycle_screen.dart';

/// HR: every appraisal cycle. Creating cycles and forms is on the website.
class AppraisalCyclesScreen extends StatefulWidget {
  const AppraisalCyclesScreen({super.key, this.api});
  final AppraisalApi? api;

  @override
  State<AppraisalCyclesScreen> createState() => _AppraisalCyclesScreenState();
}

class _AppraisalCyclesScreenState extends State<AppraisalCyclesScreen> {
  late final _api = widget.api ?? AppraisalApi();
  final _reload = AsyncViewController();

  @override
  void dispose() {
    _reload.dispose();
    super.dispose();
  }

  Future<void> _open(AppraisalCycle c) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AppraisalCycleScreen(id: c.id, api: widget.api)));
    if (mounted) _reload.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Manage appraisals')),
        body: SafeArea(
          top: false,
          child: AsyncView(
            controller: _reload,
            load: _api.cycles,
            builder: (context, cycles) => RefreshIndicator(
              color: AppColors.brandRed,
              onRefresh: () async => _reload.reload(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  if (cycles.isEmpty)
                    const EmptyNote('No cycles yet. Create one on the website.')
                  else
                    const Padding(
                      padding: EdgeInsets.only(bottom: 14),
                      child: Text(
                          'To create cycles, edit forms or add people, use the '
                          'website.',
                          style: mutedText),
                    ),
                  for (final c in cycles) ...[
                    SoftCard(
                      onTap: () => _open(c),
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.name, style: cardTitle),
                              const SizedBox(height: 2),
                              Text(c.period, style: mutedText),
                              const SizedBox(height: 8),
                              LookPill(cycleStatus(c.status)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded,
                            color: AppColors.inkFaint),
                      ]),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}
