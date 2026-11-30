import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../models/models.dart';
import '../utils/format.dart';

class ReceiptPdfService {
  static const PdfColor _brandDark = PdfColor.fromInt(0xFF00264A);
  static const PdfColor _brandPrimary = PdfColor.fromInt(0xFF0057A3);
  static const PdfColor _brandSoft = PdfColor.fromInt(0xFFE6F0FA);
  static const PdfColor _success = PdfColor.fromInt(0xFF12A150);
  static const PdfColor _successSoft = PdfColor.fromInt(0xFFE3F6EB);
  static const PdfColor _warning = PdfColor.fromInt(0xFFE08A00);
  static const PdfColor _warningSoft = PdfColor.fromInt(0xFFFFF2DB);
  static const PdfColor _text = PdfColor.fromInt(0xFF0B1B2E);
  static const PdfColor _muted = PdfColor.fromInt(0xFF5B6B7F);
  static const PdfColor _border = PdfColor.fromInt(0xFFE1E8F0);
  static const PdfColor _surfaceAlt = PdfColor.fromInt(0xFFF4F7FB);

  static Future<pw.MemoryImage?> _loadLogo() async {
    try {
      final bytes = await rootBundle.load('assets/images/gym_logo.png');
      return pw.MemoryImage(bytes.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  static String _sanitizeFilename(String raw) =>
      raw.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  /// Generates an itemized Invoice PDF and opens the native share/save sheet.
  static Future<void> shareInvoicePdf(
    BuildContext context, {
    required InvoiceView invoice,
    required Member? member,
    required String gymName,
    String? gymAddress,
    String? gymPhone,
  }) async {
    final box = context.findRenderObject() as RenderBox?;
    final shareOrigin = box != null ? (box.localToGlobal(Offset.zero) & box.size) : null;

    final logo = await _loadLogo();
    final doc = pw.Document(
      title: '$gymName Invoice ${invoice.invoiceNumber}',
      author: gymName,
    );

    final isPaid = invoice.status == 'paid' || (double.tryParse(invoice.balance) ?? 0) <= 0;
    final discount = double.tryParse(invoice.discountAmount ?? '0') ?? 0;
    final tax = double.tryParse(invoice.taxAmount ?? '0') ?? 0;

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _buildHeader(
              logo: logo,
              gymName: gymName,
              gymAddress: gymAddress,
              gymPhone: gymPhone,
              docType: 'INVOICE',
              docNumber: invoice.invoiceNumber,
              statusLabel: isPaid ? 'PAID' : (invoice.status ?? 'PENDING').toUpperCase(),
              isPaid: isPaid,
            ),
            pw.SizedBox(height: 24),
            _buildPartyAndMetaRow(
              member: member,
              metaRows: [
                ('Invoice No.', invoice.invoiceNumber),
                ('Issue Date', AppFormat.formatDate(invoice.createdAt)),
                if (invoice.dueDate != null && invoice.dueDate!.isNotEmpty)
                  ('Due Date', AppFormat.formatDate(invoice.dueDate)),
                ('Status', AppFormat.titleCase(invoice.status ?? (isPaid ? 'paid' : 'unpaid'))),
              ],
            ),
            pw.SizedBox(height: 24),

            // Line items table
            pw.Container(
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: const pw.BoxDecoration(
                      color: _surfaceAlt,
                      borderRadius: pw.BorderRadius.vertical(top: pw.Radius.circular(7)),
                    ),
                    child: pw.Row(
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            'DESCRIPTION',
                            style: pw.TextStyle(
                              fontSize: 9.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _muted,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        pw.Text(
                          'AMOUNT',
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                            color: _muted,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (invoice.items.isEmpty)
                    _tableRow('Membership / Gym Services', AppFormat.money(invoice.subtotal))
                  else
                    for (final item in invoice.items)
                      _tableRow(item.description ?? 'Gym Service', AppFormat.money(item.amount)),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // Totals summary
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 230,
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: _surfaceAlt,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: _border),
                ),
                child: pw.Column(
                  children: [
                    _summaryLine('Subtotal', AppFormat.money(invoice.subtotal)),
                    if (discount > 0)
                      _summaryLine('Discount', '- ${AppFormat.money(invoice.discountAmount)}', valueColor: _success),
                    if (tax > 0) _summaryLine('Tax', AppFormat.money(invoice.taxAmount)),
                    pw.Divider(color: _border, height: 14),
                    _summaryLine('Total', AppFormat.money(invoice.totalAmount), bold: true),
                    _summaryLine('Amount Paid', AppFormat.money(invoice.paidAmount), valueColor: _success),
                    _summaryLine(
                      'Balance Due',
                      AppFormat.money(invoice.balance),
                      bold: true,
                      valueColor: isPaid ? _success : _warning,
                    ),
                  ],
                ),
              ),
            ),

            pw.Spacer(),
            _buildFooter(gymName),
          ],
        ),
      ),
    );

    final fileName = '${_sanitizeFilename(gymName)}_Invoice_${_sanitizeFilename(invoice.invoiceNumber)}.pdf';
    await _saveAndShare(doc, fileName, '$gymName Invoice ${invoice.invoiceNumber}', shareOrigin);
  }

  /// Generates an official Payment Receipt PDF and opens the native share/save sheet.
  static Future<void> sharePaymentReceiptPdf(
    BuildContext context, {
    required PaymentView payment,
    required Member? member,
    required String gymName,
    String? gymAddress,
    String? gymPhone,
  }) async {
    final box = context.findRenderObject() as RenderBox?;
    final shareOrigin = box != null ? (box.localToGlobal(Offset.zero) & box.size) : null;

    final logo = await _loadLogo();
    final receiptNo = (payment.transactionId != null && payment.transactionId!.isNotEmpty)
        ? payment.transactionId!
        : 'RCP-${payment.id.length > 8 ? payment.id.substring(0, 8).toUpperCase() : payment.id}';

    final doc = pw.Document(
      title: '$gymName Payment Receipt $receiptNo',
      author: gymName,
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _buildHeader(
              logo: logo,
              gymName: gymName,
              gymAddress: gymAddress,
              gymPhone: gymPhone,
              docType: 'PAYMENT RECEIPT',
              docNumber: receiptNo,
              statusLabel: 'PAID',
              isPaid: true,
            ),
            pw.SizedBox(height: 24),
            _buildPartyAndMetaRow(
              member: member,
              metaRows: [
                ('Receipt Ref.', receiptNo),
                ('Payment Date', AppFormat.formatDateTime(payment.createdAt)),
                ('Payment Method', AppFormat.titleCase(payment.method)),
                ('Status', 'Confirmed'),
              ],
            ),
            pw.SizedBox(height: 28),

            // Amount Received Highlight Box
            pw.Container(
              padding: const pw.EdgeInsets.all(22),
              decoration: pw.BoxDecoration(
                color: _brandSoft,
                borderRadius: pw.BorderRadius.circular(10),
                border: pw.Border.all(color: _brandPrimary, width: 1.2),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'AMOUNT RECEIVED',
                        style: pw.TextStyle(
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          color: _brandPrimary,
                          letterSpacing: 0.8,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Membership & Fitness Services',
                        style: const pw.TextStyle(fontSize: 12, color: _text),
                      ),
                    ],
                  ),
                  pw.Text(
                    AppFormat.money(payment.amount),
                    style: pw.TextStyle(
                      fontSize: 24,
                      fontWeight: pw.FontWeight.bold,
                      color: _brandDark,
                    ),
                  ),
                ],
              ),
            ),

            pw.Spacer(),
            _buildFooter(gymName),
          ],
        ),
      ),
    );

    final fileName = '${_sanitizeFilename(gymName)}_Receipt_${_sanitizeFilename(receiptNo)}.pdf';
    await _saveAndShare(doc, fileName, '$gymName Payment Receipt $receiptNo', shareOrigin);
  }

  static pw.Widget _buildHeader({
    required pw.MemoryImage? logo,
    required String gymName,
    required String? gymAddress,
    required String? gymPhone,
    required String docType,
    required String docNumber,
    required String statusLabel,
    required bool isPaid,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(18),
      decoration: pw.BoxDecoration(
        color: _brandDark,
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Row(
            children: [
              if (logo != null) ...[
                pw.Container(
                  width: 48,
                  height: 48,
                  padding: const pw.EdgeInsets.all(5),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.Image(logo, fit: pw.BoxFit.contain),
                ),
                pw.SizedBox(width: 12),
              ],
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    gymName.isEmpty ? 'FitMaxim' : gymName,
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                  if (gymAddress != null && gymAddress.isNotEmpty)
                    pw.Text(
                      gymAddress,
                      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey300),
                    ),
                  if (gymPhone != null && gymPhone.isNotEmpty)
                    pw.Text(
                      gymPhone,
                      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey300),
                    ),
                ],
              ),
            ],
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                docType,
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                  letterSpacing: 1,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                docNumber,
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey300),
              ),
              pw.SizedBox(height: 6),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: pw.BoxDecoration(
                  color: isPaid ? _successSoft : _warningSoft,
                  borderRadius: pw.BorderRadius.circular(20),
                ),
                child: pw.Text(
                  statusLabel,
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: isPaid ? _success : _warning,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildPartyAndMetaRow({
    required Member? member,
    required List<(String, String)> metaRows,
  }) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: _surfaceAlt,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: _border),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'BILLED TO MEMBER',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: _muted,
                    letterSpacing: 0.6,
                  ),
                ),
                pw.SizedBox(height: 6),
                pw.Text(
                  member?.fullName ?? 'Member',
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _text),
                ),
                if (member != null) ...[
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Member ID: ${member.registrationNumber}',
                    style: const pw.TextStyle(fontSize: 10.5, color: _muted),
                  ),
                  if (member.phone.isNotEmpty)
                    pw.Text(
                      'Phone: ${member.phone}',
                      style: const pw.TextStyle(fontSize: 10.5, color: _muted),
                    ),
                  if (member.email != null && member.email!.isNotEmpty)
                    pw.Text(
                      'Email: ${member.email}',
                      style: const pw.TextStyle(fontSize: 10.5, color: _muted),
                    ),
                ],
              ],
            ),
          ),
        ),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: _surfaceAlt,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: _border),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'DETAILS',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: _muted,
                    letterSpacing: 0.6,
                  ),
                ),
                pw.SizedBox(height: 6),
                for (final row in metaRows)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 4),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(row.$1, style: const pw.TextStyle(fontSize: 10.5, color: _muted)),
                        pw.Text(
                          row.$2,
                          style: pw.TextStyle(
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                            color: _text,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _tableRow(String description, String amount) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _border, width: 0.8)),
      ),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(description, style: const pw.TextStyle(fontSize: 11.5, color: _text)),
          ),
          pw.Text(
            amount,
            style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: _text),
          ),
        ],
      ),
    );
  }

  static pw.Widget _summaryLine(
    String label,
    String value, {
    bool bold = false,
    PdfColor? valueColor,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: bold ? _text : _muted,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: valueColor ?? _text,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(String gymName) {
    final displayGym = gymName.isEmpty ? 'FitMaxim' : gymName;
    return pw.Column(
      children: [
        pw.Divider(color: _border),
        pw.SizedBox(height: 6),
        pw.Text(
          'Computer-generated document from $displayGym Member Portal · Valid for wellness & reimbursement claims.',
          textAlign: pw.TextAlign.center,
          style: const pw.TextStyle(fontSize: 9.5, color: _muted),
        ),
      ],
    );
  }

  static Future<void> _saveAndShare(
    pw.Document doc,
    String fileName,
    String subject,
    Rect? shareOrigin,
  ) async {
    final tmp = await getTemporaryDirectory();
    final dir = await Directory('${tmp.path}/receipts').create(recursive: true);
    final unique = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final file = File('${dir.path}/${unique}_$fileName');
    try {
      final bytes = await doc.save();
      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf', name: fileName)],
          subject: subject,
          sharePositionOrigin: shareOrigin,
        ),
      );
    } finally {
      // Receipts contain member PII; don't leave them in the cache.
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}
