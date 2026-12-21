// Dates of the appraisal and memo modules. The server sends times in UTC and
// calendar dates as "2026-12-16"; everyone reads them in Manila time.

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Dec 16, 2026", or "Dec 16, 2026, 5:30 PM" with [time]. Empty when [iso]
/// isn't a time.
String manilaDate(String? iso, {bool time = false}) {
  final at = DateTime.tryParse(iso ?? '');
  if (at == null) return '';
  final d = at.toUtc().add(const Duration(hours: 8));
  final day = '${_months[d.month - 1]} ${d.day}, ${d.year}';
  if (!time) return day;
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final minute = d.minute.toString().padLeft(2, '0');
  return '$day, $hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "2026-12-16" -> "Dec 16, 2026".
String dayLabel(String? ymd) {
  final d = parseDay(ymd);
  return d == null ? '' : '${_months[d.month - 1]} ${d.day}, ${d.year}';
}

/// A calendar date as a UTC midnight, so adding days never slips.
DateTime? parseDay(String? ymd) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(ymd ?? '');
  if (m == null) return null;
  return DateTime.utc(
      int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

String toYmd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Today's date in Manila, whatever the phone's time zone.
String manilaToday([DateTime? now]) =>
    toYmd((now ?? DateTime.now()).toUtc().add(const Duration(hours: 8)));

String addDays(String ymd, int days) =>
    toYmd(parseDay(ymd)!.add(Duration(days: days)));
