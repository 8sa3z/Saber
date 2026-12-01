import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/arabic_words.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../data/repositories.dart';
import '../../models/models.dart';

enum ReceiptSize { a5, roll80 }

/// وصل القبض PDF بمقاسين: A5 وطابعة حرارية 80mm
class ReceiptPrinter {
  static pw.Font? _regular;
  static pw.Font? _bold;
  static pw.Font? _heading;
  static pw.MemoryImage? _logo;

  static Future<void> _loadAssets() async {
    _regular ??= pw.Font.ttf(await rootBundle.load('assets/fonts/pdf/Tajawal-400-pdf.ttf'));
    _bold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/pdf/Tajawal-700-pdf.ttf'));
    _heading ??= pw.Font.ttf(await rootBundle.load('assets/fonts/pdf/Cairo-700-pdf.ttf'));
    _logo ??= pw.MemoryImage((await rootBundle.load('assets/images/logo_small.png')).buffer.asUint8List());
  }

  static Future<Uint8List> build(Payment p, int remaining, ReceiptSize size) async {
    await _loadAssets();
    final roll = size == ReceiptSize.roll80;
    final format = roll ? PdfPageFormat.roll80 : PdfPageFormat.a5;
    final doc = pw.Document(
      title: 'وصل رقم ${p.receiptNo}',
      author: AppConfig.clinicName,
      theme: pw.ThemeData.withFont(base: _regular!, bold: _bold!),
    );

    final base = roll ? 8.5 : 11.0;

    // مكتبة pdf تُخطئ في موضع المسافة بعد الحروف العربية غير المتصلة (مثل "دينار عراقي")،
    // لذلك نرسم كل كلمة كعنصر مستقل داخل Wrap من اليمين لليسار.
    pw.Widget words(String text, pw.TextStyle style, {bool center = false}) {
      final parts = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      return pw.Wrap(
        spacing: (style.fontSize ?? base) * 0.3,
        runSpacing: 2,
        alignment: center ? pw.WrapAlignment.center : pw.WrapAlignment.start,
        children: [for (final w in parts) pw.Text(w, style: style)],
      );
    }
    pw.Widget row(String label, String value, {bool strong = false}) => pw.Padding(
      padding: pw.EdgeInsets.symmetric(vertical: roll ? 2 : 4),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: roll ? 62 : 110,
            child: words(label, pw.TextStyle(fontSize: base, color: PdfColors.grey700)),
          ),
          pw.Expanded(
            child: words(
              value,
              pw.TextStyle(fontSize: strong ? base + 2 : base, fontWeight: strong ? pw.FontWeight.bold : null),
            ),
          ),
        ],
      ),
    );

    final gold = PdfColor.fromHex('#8C6A2A');
    final content = pw.Directionality(
      textDirection: pw.TextDirection.rtl,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(
            child: pw.Image(_logo!, width: roll ? 54 : 70, height: roll ? 54 : 70),
          ),
          pw.SizedBox(height: 4),
          words(
            AppConfig.clinicName,
            pw.TextStyle(font: _heading, fontSize: roll ? 10 : 14, color: gold),
            center: true,
          ),
          pw.SizedBox(height: roll ? 6 : 10),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 4),
            decoration: pw.BoxDecoration(
              border: pw.Border.symmetric(horizontal: pw.BorderSide(color: gold, width: 0.8)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                words('وصل قبض', pw.TextStyle(font: _heading, fontSize: roll ? 11 : 15)),
                words('رقم: ${p.receiptNo}', pw.TextStyle(fontSize: roll ? 10 : 13, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          if (p.isCancelled)
            pw.Container(
              margin: const pw.EdgeInsets.only(top: 6),
              padding: const pw.EdgeInsets.all(4),
              color: PdfColors.red50,
              child: words(
                'ملغي — ${p.cancelReason ?? ''}',
                pw.TextStyle(color: PdfColors.red800, fontWeight: pw.FontWeight.bold),
                center: true,
              ),
            ),
          pw.SizedBox(height: roll ? 6 : 10),
          row('التاريخ', '${Fmt.date(p.paidOn)}  (${Fmt.dateNumeric(p.paidOn)})'),
          row('اسم المريض', '${p.patientName ?? ''}${p.patientFileNo != null ? '  — ملف ${p.patientFileNo}' : ''}'),
          row('المبلغ', Fmt.iqd(p.amount), strong: true),
          row('كتابةً', ArabicWords.iqd(p.amount)),
          row('طريقة الدفع', '${p.method.label}${p.referenceNo != null ? ' — ${p.referenceNo}' : ''}'),
          row('المتبقي', Fmt.iqd(remaining), strong: true),
          row('المستلم', p.receivedByName ?? ''),
          if ((p.notes ?? '').isNotEmpty) row('ملاحظات', p.notes!),
          pw.SizedBox(height: roll ? 10 : 24),
          if (!roll)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                words('توقيع المستلم: ..................', const pw.TextStyle(fontSize: 10)),
                words('الختم', const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
              ],
            ),
          pw.SizedBox(height: roll ? 6 : 16),
          pw.Divider(color: PdfColors.grey400, thickness: 0.5),
          words(
            'شكراً لثقتكم — نتمنى لكم ابتسامة جميلة',
            pw.TextStyle(fontSize: roll ? 7.5 : 9, color: PdfColors.grey700),
            center: true,
          ),
          words(
            'طُبع في ${Fmt.dateTime(Baghdad.now())}',
            pw.TextStyle(fontSize: roll ? 6.5 : 8, color: PdfColors.grey500),
            center: true,
          ),
        ],
      ),
    );

    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: roll ? const pw.EdgeInsets.fromLTRB(8, 10, 8, 14) : const pw.EdgeInsets.all(28),
        build: (_) => content,
      ),
    );
    return doc.save();
  }

  static String _fileName(Payment p) => 'receipt-${p.receiptNo}.pdf';

  static Future<void> printReceipt(Payment p, int remaining, ReceiptSize size) async {
    await Printing.layoutPdf(
      name: _fileName(p),
      format: size == ReceiptSize.roll80 ? PdfPageFormat.roll80 : PdfPageFormat.a5,
      onLayout: (_) => build(p, remaining, size),
    );
    await AdminRepo.logEvent('print_receipt', 'وصل رقم ${p.receiptNo}');
  }

  static Future<void> shareReceipt(Payment p, int remaining, ReceiptSize size) async {
    final bytes = await build(p, remaining, size);
    await Printing.sharePdf(bytes: bytes, filename: _fileName(p));
    await AdminRepo.logEvent('share_receipt', 'وصل رقم ${p.receiptNo}');
  }
}

/// المتبقي بعد دفعة معينة (لإعادة طباعة وصل قديم بأرقامه الصحيحة وقتها)
int remainingAfter(Payment p, PatientBilling billing) {
  final paidUpTo = billing.payments
      .where((x) => !x.isCancelled && x.receiptNo <= p.receiptNo)
      .fold<int>(0, (s, x) => s + x.amount);
  return math.max(0, billing.total - paidUpTo);
}
