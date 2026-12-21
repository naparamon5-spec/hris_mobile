import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'manila_date.dart';
import 'memos.dart';

/// Why a memo can't be made into a PDF here.
class MemoPdfException implements Exception {
  const MemoPdfException(this.message);
  final String message;
}

/// The lines at the top of a memo, on screen and on paper. HR's remarks are
/// internal and must never be added here.
List<(String, String)> memoFields(Memo m) {
  final ref = m.reference;
  String join(List<String> parts) => parts.where((s) => s.isNotEmpty).join(', ');
  return [
    if (m.type != null) ('Type', m.type!.name),
    ('Memo no.', m.memoNo.isEmpty ? 'Given when issued' : m.memoNo),
    ('Date', m.memoDate.isEmpty ? '-' : dayLabel(m.memoDate)),
    (
      'To',
      '${m.employee.name}\n${join([m.employee.position, m.employee.department])}'
          .trim()
    ),
    ('From', 'Human Resources'),
    ('Subject', m.subject.isEmpty ? '-' : m.subject),
    if (m.violation != null)
      (
        m.type?.hasReplyDeadline ?? false ? 'Alleged violation' : 'Violation',
        join([m.violation!.name, offenseLabel(m.offenseNo)])
      ),
    if (m.incidentDate.isNotEmpty) ('Incident date', dayLabel(m.incidentDate)),
    if (ref != null)
      (
        'Reference',
        join([ref.memoNo, ref.type?.name ?? '', dayLabel(ref.memoDate)])
      ),
    if (m.suspensionFrom.isNotEmpty)
      (
        'Suspension',
        dayLabel(m.suspensionFrom) +
            (m.suspensionTo.isEmpty || m.suspensionTo == m.suspensionFrom
                ? ''
                : ' to ${dayLabel(m.suspensionTo)}')
      ),
  ];
}

String replyLine(Memo m) => 'Please submit your written explanation on or '
    'before ${dayLabel(m.replyDue)}.';

/// The PDF's own fonts only have Western European letters. The usual typed
/// marks have a plain twin; anything else must not silently go missing from a
/// memo.
String _plain(String s) {
  const twins = {
    '‘': "'", '’': "'", '“': '"', '”': '"', '–': '-', '—': '-', //
    '…': '...', '•': '-', '₱': 'PHP ', '\u00a0': ' ', '\u202f': ' ',
    '\u200b': '', '\ufeff': '', '\t': '    ', '\r': '',
  };
  final out = twins.entries.fold(s, (t, e) => t.replaceAll(e.key, e.value));
  try {
    latin1.encode(out);
  } on ArgumentError {
    throw const MemoPdfException(
        'This memo has a symbol the app can\'t put in a PDF. Print it from the '
        'website instead.');
  }
  return out;
}

Future<Uint8List> buildMemoPdf(Memo m, String company) {
  const grey = PdfColor.fromInt(0xFF6B7280);
  final bold = pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold);
  pw.Widget sign(String name, String under) => pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(height: 34),
            pw.Container(height: 0.7, color: PdfColors.black),
            pw.SizedBox(height: 4),
            pw.Text(_plain(name), style: const pw.TextStyle(fontSize: 11)),
            pw.Text(under,
                style: const pw.TextStyle(fontSize: 9, color: grey)),
          ],
        ),
      );
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(56),
    maxPages: 60,
    build: (_) => [
      if (!m.isIssued)
        pw.Text(m.isDraft ? 'DRAFT, NOT ISSUED' : 'CANCELLED',
            style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.red700)),
      pw.Text(_plain(company), style: bold),
      pw.SizedBox(height: 4),
      pw.Text('MEMORANDUM',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 16),
      for (final (label, value) in memoFields(m))
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                  width: 110,
                  child: pw.Text(label,
                      style: const pw.TextStyle(fontSize: 11, color: grey))),
              pw.Expanded(
                  child: pw.Text(_plain(value),
                      style: const pw.TextStyle(fontSize: 11))),
            ],
          ),
        ),
      pw.SizedBox(height: 6),
      pw.Divider(height: 1, thickness: 0.7),
      pw.SizedBox(height: 14),
      // One widget per line, so a long memo can continue on the next page.
      for (final line in _plain(m.body).split('\n'))
        if (line.trim().isEmpty)
          pw.SizedBox(height: 14)
        else
          pw.Text(line,
              overflow: pw.TextOverflow.span,
              style: const pw.TextStyle(fontSize: 11, lineSpacing: 3)),
      if (m.replyDue.isNotEmpty) ...[
        pw.SizedBox(height: 14),
        pw.Text(replyLine(m), style: bold),
      ],
      pw.SizedBox(height: 26),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          sign(m.issuedBy.isEmpty ? 'Printed name and signature' : m.issuedBy,
              'Issued by, Human Resources'),
          pw.SizedBox(width: 40),
          sign(m.employee.name, 'Received by, signature and date'),
        ],
      ),
    ],
  ));
  return doc.save();
}
