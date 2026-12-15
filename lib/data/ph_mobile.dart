import 'package:flutter/services.dart';

/// Philippine mobile numbers: +63 then 10 digits starting with 9.
/// Same rule as the website (utils/phMobile.js) and hris_server.

/// The 10 digits after +63, from anything typed or pasted: "0917 123 4567",
/// "+63 917 123 4567" and "917-123-4567" all give "9171234567".
String phMobileDigits(String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  final start = digits.indexOf('9');
  if (start < 0) return '';
  final local = digits.substring(start);
  return local.length > 10 ? local.substring(0, 10) : local;
}

bool isPhMobile(String input) => phMobileDigits(input).length == 10;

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
