import 'package:intl/intl.dart';

String formatBytes(int bytes, {int decimals = 1}) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var i = 0;
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024;
    i++;
  }
  final text = value >= 100 ? value.toStringAsFixed(0) : value.toStringAsFixed(decimals);
  return '$text ${units[i]}';
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

// Made once: building a DateFormat parses its pattern, and the gallery
// labels thousands of photos.
final _weekday = DateFormat.EEEE();
final _monthDay = DateFormat.MMMMd();
final _fullDay = DateFormat.yMMMMd();
final _time = DateFormat.jm();
final _shortMonthDay = DateFormat.MMMd();
final _shortFullDay = DateFormat.yMMMd();
final _monthYear = DateFormat.yMMMM();

/// "Today", "Yesterday", "Monday", "March 3" or "March 3, 2024".
String dayLabel(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7 && diff > 0) return _weekday.format(date);
  if (date.year == now.year) return _monthDay.format(date);
  return _fullDay.format(date);
}

/// "March 2024".
String monthLabel(DateTime date) => _monthYear.format(date);

String shortDate(DateTime date) {
  final now = DateTime.now();
  if (date.year == now.year && date.month == now.month && date.day == now.day) {
    return _time.format(date);
  }
  if (date.year == now.year) return _shortMonthDay.format(date);
  return _shortFullDay.format(date);
}

String fullDate(DateTime date) => DateFormat.yMMMMd().add_jm().format(date);
