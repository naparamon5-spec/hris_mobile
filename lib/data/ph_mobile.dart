import 'package:flutter/services.dart';

/// Philippine mobile numbers: +63 then 10 digits starting with 9.
/// Same rule as the website (utils/phMobile.js) and hris_server.

/// The 10 digits after +63, from anything typed or pasted: "0917 123 4567",
/// "+63 917 123 4567" and "917-123-4567" all give "9171234567".
String phMobileDigits(String input) {
  // Only a 0 / 63 in front of the 9 is dropped. Other digits stay visible (and
  // are reported as wrong), so the field never looks like it ignores typing.
  final local = input
      .replaceAll(RegExp(r'\D'), '')
      .replaceFirst(RegExp(r'^0*(?:63)?0*(?=9)'), '');
  return local.length > 10 ? local.substring(0, 10) : local;
}

bool isPhMobile(String input) =>
    RegExp(r'^9\d{9}$').hasMatch(phMobileDigits(input));

/// Shown right away when what is typed can't become a mobile number. A lone
/// 0, 6 or 63 may still be the start of 09… / 639….
String? phMobileError(String input) {
  final d = phMobileDigits(input);
  if (d.isEmpty || d.startsWith('9') || RegExp(r'^0*(?:6|63)?0*$').hasMatch(d)) {
    return null;
  }
  return 'The number must start with 9';
}

/// "9171234567" -> "917-123-4567"; also works while only part is typed.
String phMobileDashed(String input) {
  final d = phMobileDigits(input);
  if (d.length <= 3) return d;
  if (d.length <= 6) return '${d.substring(0, 3)}-${d.substring(3)}';
  return '${d.substring(0, 3)}-${d.substring(3, 6)}-${d.substring(6)}';
}

/// Keeps a field to those 10 digits, shown as 917-123-4567 while typing.
class PhMobileFormatter extends TextInputFormatter {
  const PhMobileFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = phMobileDashed(newValue.text);
    if (text == newValue.text) return newValue;
    // Keep the cursor after the same digit it was on.
    final end = newValue.selection.end;
    final cursor = end < 0
        ? text.length
        : phMobileDashed(newValue.text.substring(0, end)).length;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}
