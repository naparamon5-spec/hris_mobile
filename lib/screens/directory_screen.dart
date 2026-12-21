import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/appraisals.dart' show StatusLook;
import '../data/hris_api.dart';
import '../data/mock_data.dart';
import '../theme/app_colors.dart';
import '../widgets/async_view.dart';
import '../widgets/module_ui.dart';
import '../widgets/ui.dart';

/// Opens the phone's dialer.
Future<void> _call(BuildContext context, String number) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri(
        scheme: 'tel', path: number.replaceAll(RegExp(r'[^0-9+]'), '')));
  } catch (_) {/* told below */}
  if (!ok && context.mounted) {
    await showToast(context, "This device can't call $number.",
        isSuccess: false);
  }
}

/// A photo from HRIS, or the initials when there is none.
class PersonPhoto extends StatelessWidget {
  const PersonPhoto(this.person, {super.key, this.size = 48});
  final Employee person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = InitialsAvatar(name: person.name, size: size);
    if (person.photo.isEmpty) return initials;
    return ClipOval(
      child: Image.network(
        person.photo,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        errorBuilder: (_, _, _) => initials,
        frameBuilder: (_, child, frame, sync) =>
            sync || frame != null ? child : initials,
      ),
    );
  }
}

/// My Community: everyone in the company, with their real contact details, and
/// the office phone directory when the server has one.
class DirectoryScreen extends StatefulWidget {
  const DirectoryScreen({super.key});

  @override
  State<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends State<DirectoryScreen> {
  final _reload = AsyncViewController();
  String _q = '';
  String _department = '';
  List<OfficePhone> _phones = const [];

  @override
  void initState() {
    super.initState();
    // Not every server is connected to the phone directory: stay quiet then.
    HrisApi.instance.officePhones().then((list) {
      if (mounted) setState(() => _phones = list);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _reload.dispose();
    super.dispose();
  }

  Future<void> _pickDepartment(List<Employee> all) async {
    final names = {for (final e in all) ...e.departments};
    final d = await pickOption<String>(context,
        title: 'Department',
        selected: _department,
        options: [
          const PickOption('', 'All departments'),
          for (final n in names.toList()..sort()) PickOption(n, n),
        ]);
    if (d != null && mounted) setState(() => _department = d.value);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('My Community'),
          actions: [
            if (_phones.isNotEmpty)
              IconButton(
                  tooltip: 'Phone directory',
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => PhoneDirectoryScreen(phones: _phones))),
                  icon: const Icon(Icons.dialpad_rounded)),
          ],
        ),
        body: SafeArea(
          top: false,
          child: AsyncView<List<Employee>>(
            controller: _reload,
            load: () => HrisApi.instance.directory(),
            builder: (context, all) {
              final q = _q.toLowerCase();
              final shown = all
                  .where((e) =>
                      (_department.isEmpty || e.departments.contains(_department)) &&
                      '${e.name} ${e.role} ${e.department}'
                          .toLowerCase()
                          .contains(q))
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                    child: TextField(
                      onChanged: (v) => setState(() => _q = v.trim()),
                      decoration: const InputDecoration(
                          hintText: 'Search name, position or department',
                          prefixIcon: Icon(Icons.search_rounded)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(children: [
                      Flexible(
                        child: ActionChip(
                          avatar: const Icon(Icons.apartment_rounded, size: 18),
                          label: Text(
                              _department.isEmpty
                                  ? 'All departments'
                                  : _department,
                              overflow: TextOverflow.ellipsis),
                          onPressed: () => _pickDepartment(all),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                          '${shown.length} ${shown.length == 1 ? 'person' : 'people'}',
                          style: mutedText),
                    ]),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.brandRed,
                      onRefresh: () async => _reload.reload(),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: shown.isEmpty ? 1 : shown.length,
                        itemBuilder: (_, i) => shown.isEmpty
                            ? const Center(child: EmptyNote('Nobody matches.'))
                            : Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _PersonCard(shown[i]),
                              ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      );
}

class _PersonCard extends StatelessWidget {
  const _PersonCard(this.person);
  final Employee person;

  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(14),
        onTap: () => showPremiumBottomSheet(context,
            isScrollControlled: true, builder: (_) => _ProfileSheet(person)),
        child: Row(children: [
          PersonPhoto(person),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(person.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 3),
                Text(
                    [person.role, person.department]
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                    style: mutedText),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.inkFaint),
        ]),
      );
}

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet(this.person);
  final Employee person;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late Future<ColleagueProfile> _profile = _load();

  Future<ColleagueProfile> _load() =>
      HrisApi.instance.colleague(widget.person.id ?? '');

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: FutureBuilder<ColleagueProfile>(
              future: _profile,
              builder: (context, snap) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: AppColors.line,
                          borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ..._header(snap.data),
                  const SizedBox(height: 20),
                  if (snap.hasError) ...[
                    EmptyNote(errorText(
                        snap.error!, 'Unable to load this profile.')),
                    TextButton(
                        onPressed: () => setState(() => _profile = _load()),
                        child: const Text('Try again')),
                  ] else if (snap.data == null)
                    Padding(
                      padding: const EdgeInsets.all(48),
                      child: Center(
                          child: CircularProgressIndicator(
                              color: AppColors.brandRed)),
                    )
                  else
                    ..._details(snap.data!),
                ],
              ),
            ),
          ),
        ),
      );

  /// Every photo once: the profile photo is often one of the featured ones.
  List<String> _photos(ColleagueProfile? d) =>
      {widget.person.photo, ...?d?.featured}.where((u) => u.isNotEmpty).toList();

  void _view(List<String> photos, int index) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => _PhotoViewer(widget.person.name, photos, index)));

  List<Widget> _header(ColleagueProfile? d) {
    final p = widget.person;
    return [
      Center(
        child: Semantics(
          button: p.photo.isNotEmpty,
          label: p.photo.isEmpty ? null : 'View photo',
          child: GestureDetector(
            onTap: p.photo.isEmpty ? null : () => _view(_photos(d), 0),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.card,
                border: Border.all(
                    color: AppColors.brandRed.withValues(alpha: 0.35),
                    width: 2),
              ),
              child: PersonPhoto(p, size: 104),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Text(d?.fullName ?? p.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 20,
              height: 1.25,
              fontWeight: FontWeight.w800,
              color: AppColors.ink)),
      if (p.role.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(p.role,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.inkSoft, fontSize: 14)),
      ],
      if (p.department.isNotEmpty) ...[
        const SizedBox(height: 10),
        Center(
            child: LookPill(StatusLook(p.department, AppColors.inkSoft))),
      ],
    ];
  }

  List<Widget> _details(ColleagueProfile d) {
    final rows = [
      if (d.nickname.isNotEmpty)
        _row(Icons.face_rounded, 'Nickname', d.nickname),
      if (d.mobile.isNotEmpty)
        _row(Icons.smartphone_rounded, 'Mobile', d.mobile, copy: true),
      if (d.telephone.isNotEmpty)
        _row(Icons.phone_rounded, 'Telephone', d.telephone, copy: true),
      if (d.email.isNotEmpty)
        _row(Icons.mail_rounded, 'Email', d.email, copy: true),
    ];
    final photos = _photos(d);
    return [
      if (rows.isEmpty)
        const EmptyNote('No contact details in HRIS.')
      else
        SoftCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 64),
              r,
            ],
          ]),
        ),
      // The profile photo alone is already at the top.
      if (d.featured.isNotEmpty && photos.length > 1) ...[
        const SizedBox(height: 18),
        const SmallCapsHeader('Photos'),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) => Semantics(
              button: true,
              label: 'View photo ${i + 1}',
              child: GestureDetector(
                onTap: () => _view(photos, i),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(photos[i],
                      width: 96,
                      height: 96,
                      cacheWidth: 300,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      errorBuilder: (_, _, _) => const _NoPhoto()),
                ),
              ),
            ),
          ),
        ),
      ],
    ];
  }

  Widget _row(IconData icon, String label, String value, {bool copy = false}) =>
      Padding(
        padding: EdgeInsets.fromLTRB(14, 10, copy ? 4 : 14, 10),
        child: Row(children: [
          IconBadge(
              icon: icon, color: AppColors.inkSoft, size: 36, iconSize: 18),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: mutedText),
                const SizedBox(height: 1),
                // One line; a long e-mail shrinks instead of breaking in two.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink)),
                ),
              ],
            ),
          ),
          if (copy) _CopyButton(label, value),
        ]),
      );
}

/// Copies a value, and shows a check for a moment instead of a pop-up.
class _CopyButton extends StatefulWidget {
  const _CopyButton(this.label, this.value);
  final String label, value;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  Timer? _done;

  @override
  void dispose() {
    _done?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.value));
    if (!mounted) return;
    _done?.cancel();
    setState(() => _done = Timer(const Duration(seconds: 2), () {
          if (mounted) setState(() => _done = null);
        }));
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: _done == null ? 'Copy ${widget.label.toLowerCase()}' : 'Copied',
        onPressed: _copy,
        icon: Icon(_done == null ? Icons.copy_rounded : Icons.check_rounded,
            size: 19,
            color: _done == null ? AppColors.inkFaint : AppColors.success),
      );
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) => Container(
        width: 96,
        height: 96,
        color: AppColors.fieldFill,
        child: const Icon(Icons.broken_image_outlined,
            color: AppColors.inkFaint),
      );
}

/// The photos full screen: swipe between them, pinch to zoom.
class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer(this.name, this.photos, this.start);
  final String name;
  final List<String> photos;
  final int start;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final _pages = PageController(initialPage: widget.start);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(widget.name,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700)),
        ),
        body: PageView.builder(
          controller: _pages,
          itemCount: widget.photos.length,
          itemBuilder: (_, i) => InteractiveViewer(
            maxScale: 4,
            child: Center(
              child: Image.network(widget.photos[i],
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const _NoPhoto()),
            ),
          ),
        ),
      );
}

/// The office phone directory: locals, telephone and Viber numbers.
class PhoneDirectoryScreen extends StatefulWidget {
  const PhoneDirectoryScreen({super.key, required this.phones});
  final List<OfficePhone> phones;

  @override
  State<PhoneDirectoryScreen> createState() => _PhoneDirectoryScreenState();
}

class _PhoneDirectoryScreenState extends State<PhoneDirectoryScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final shown = widget.phones
        .where((p) => '${p.name} ${p.alias} ${p.position} ${p.location} ${p.local}'
            .toLowerCase()
            .contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Phone directory')),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: TextField(
              onChanged: (v) => setState(() => _q = v.trim()),
              decoration: const InputDecoration(
                  hintText: 'Search name, position, location or local',
                  prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
              itemCount: shown.isEmpty ? 1 : shown.length,
              itemBuilder: (_, i) => shown.isEmpty
                  ? const Center(child: EmptyNote('Nobody matches.'))
                  : _phone(shown[i]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _phone(OfficePhone p) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SoftCard(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.alias.isEmpty ? p.name : '${p.name} (${p.alias})',
                      style: cardTitle),
                  Text(
                      [p.position, p.location]
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
                      style: mutedText),
                  const SizedBox(height: 6),
                  for (final (label, value) in [
                    ('Local', p.local),
                    ('Tel.', p.telephone),
                    ('Viber', p.viber),
                  ])
                    if (value.isNotEmpty)
                      SelectableText('$label $value',
                          style: const TextStyle(
                              fontSize: 13.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            if (p.telephone.isNotEmpty)
              IconButton(
                  tooltip: 'Call ${p.name}',
                  onPressed: () => _call(context, p.telephone),
                  icon: Icon(Icons.call_rounded, color: AppColors.brandRed)),
          ]),
        ),
      );
}
