const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "Just now" / "5m ago" / "2h ago" / "Yesterday" / "3 days ago" /
/// "Dec 1, 2026". Same wording as the website and hris_server.
String timeAgo(DateTime at, {DateTime? now}) {
  final age = (now ?? DateTime.now()).difference(at);
  if (age.inMinutes < 1) return 'Just now';
  if (age.inMinutes < 60) return '${age.inMinutes}m ago';
  if (age.inHours < 24) return '${age.inHours}h ago';
  if (age.inDays == 1) return 'Yesterday';
  if (age.inDays < 7) return '${age.inDays} days ago';
  final d = at.toLocal();
  return '${_months[d.month - 1]} ${d.day}, ${d.year}';
}
