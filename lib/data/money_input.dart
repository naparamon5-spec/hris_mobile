import 'package:flutter/services.dart';

// Amounts shown as 10,000.00. Same rules as the website (utils/moneyInput.js).

final _other = RegExp(r'[^0-9.]');
final _amount = RegExp(r'^\d*\.?\d{0,2}$');

/// The plain number to send: "₱10,000.00" -> "10000.00".
String moneyPlain(String input) => input.replaceAll(_other, '');

String _grouped(String plain) {
  final dot = plain.indexOf('.');
  final whole = (dot < 0 ? plain : plain.substring(0, dot))
      .replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final commas = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return dot < 0 ? commas : '$commas${plain.substring(dot)}';
}

/// The finished amount, for when the field is left: "10000" -> "10,000.00".
String moneyFixed(String input) {
  final plain = moneyPlain(input);
  if (!RegExp(r'\d').hasMatch(plain) || !_amount.hasMatch(plain)) return input;
  final parts = plain.split('.');
  final whole = parts[0].isEmpty ? '0' : parts[0];
  final cents = (parts.length > 1 ? parts[1] : '').padRight(2, '0');
  return _grouped('$whole.$cents');
}

/// Keeps an amount field to numbers with up to 2 decimals, adding the commas
/// while typing. Anything else typed or pasted is ignored.
class MoneyFormatter extends TextInputFormatter {
  const MoneyFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final before = moneyPlain(oldValue.text);
    var plain = moneyPlain(newValue.text);
    // Deleting just the "." also drops the decimals: 100.00 must not turn
    // into 10,000.
    if (before.contains('.') && before.replaceFirst('.', '') == plain) {
      plain = before.substring(0, before.indexOf('.'));
    }
    if (!_amount.hasMatch(plain)) return oldValue;
    final text = _grouped(plain);
    if (text == newValue.text) return newValue;

    // Keep the cursor after the same digit, counted from the right.
    final end = newValue.selection.end;
    final after =
        end < 0 ? 0 : moneyPlain(newValue.text.substring(end)).length;
    var cursor = text.length;
    for (var left = after; left > 0 && cursor > 0; cursor--) {
      if (text[cursor - 1] != ',') left--;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}
