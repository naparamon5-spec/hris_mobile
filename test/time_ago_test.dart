import 'package:flutter_test/flutter_test.dart';
import 'package:hris_mobile/data/mock_data.dart';
import 'package:hris_mobile/data/time_ago.dart';

void main() {
  final at = DateTime.utc(2026, 12, 15, 5);
  String after(Duration d) => timeAgo(at, now: at.add(d));

  test('moves from Just now to minutes, hours and days', () {
    expect(after(const Duration(seconds: 59)), 'Just now');
    expect(after(const Duration(seconds: 60)), '1m ago');
    expect(after(const Duration(minutes: 59, seconds: 59)), '59m ago');
    expect(after(const Duration(minutes: 60)), '1h ago');
    expect(after(const Duration(hours: 24)), 'Yesterday');
    expect(after(const Duration(days: 3)), '3 days ago');
    expect(after(const Duration(days: 8)), 'Dec 15, 2026');
  });

  test('uses created_at, or the server text when it is missing', () {
    final fresh = AppNotification.fromJson({
      'title': 'A',
      'time': 'Just now',
      'created_at': DateTime.now()
          .toUtc()
          .subtract(const Duration(minutes: 5))
          .toIso8601String(),
    });
    expect(fresh.timeLabel, '5m ago');
    expect(fresh.copyWith(unread: false).timeLabel, '5m ago');
    expect(
      AppNotification.fromJson({'title': 'A', 'time': '2h ago'}).timeLabel,
      '2h ago',
    );
  });
}
