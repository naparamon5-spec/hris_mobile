/// Leave of absence filing rules shared by the create / edit form. The server
/// checks the same thing (hris-server utils/legacyRules.js loaRangeProblem),
/// so this only spares the user a round trip and explains it in a dialog.
library;

/// Why a From–To range can't be filed as one leave, or null when it can.
class LeaveRangeProblem {
  const LeaveRangeProblem(this.title, this.message);
  final String title;
  final String message;
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

/// One leave must not run across a weekend (pay cut-offs not checked for now): a Friday + Monday leave is filed
/// as two leaves, not one Fri–Mon leave that would also charge Sat and Sun.
/// A leave on weekend days only (for those who work weekends) is allowed.
LeaveRangeProblem? leaveRangeProblem(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  if (!b.isAfter(a)) return null;
  DateTime? weekend;
  var weekday = false;
  for (var d = a; !d.isAfter(b); d = d.add(const Duration(days: 1))) {
    if (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday) {
      weekend ??= d;
    } else {
      weekday = true;
    }
  }
  if (weekend != null && weekday) {
    return LeaveRangeProblem(
      'Weekend in between',
      'Leave cannot include a weekend (${_months[weekend.month - 1]} '
          '${weekend.day}). Please file the days before and after the weekend '
          'as separate leaves.',
    );
  }
  return null;
}
