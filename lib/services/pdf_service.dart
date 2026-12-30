import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/company_profile_model.dart';
import '../models/field_definition_model.dart';
import '../models/style_enums.dart';
import '../models/ticket_layout_item_model.dart';
import '../models/ticket_model.dart';
import 'custom_font_service.dart';
import '../utils/turkish_text.dart';

/// Kantar fişi PDF'ini üreten, önizleyen ve yazdıran servis.
///
/// Tasarım kararları (neden böyle yazıldı):
/// - Başlık, artık sabit 3 satır (ad/adres/tel) değil; [CompanyProfile.headerText]
///   içindeki serbest metin `\n` karakterine göre satırlara bölünüp
///   [CompanyProfile.headerAlignment]'a göre ortalı veya sağa yaslı basılır.
///   Böylece kullanıcı istediği kadar satır, istediği içerikle başlık
///   oluşturabilir.
/// - Etiket/değer hizalaması metne boşluk ekleyerek DEĞİL, sabit genişlikli
///   bir Row sütunu ile yapılır. Böylece kullanıcı orantısız (monospace
///   olmayan) bir gövde fontu seçse bile ":" işaretleri yine de aynı
///   dikey hizada kalır.
/// - Sütun genişliği, o an aktif olan alanların EN UZUN etiketinin
///   SEÇİLİ FONTA GÖRE GERÇEK basılı genişliği ölçülerek hesaplanır
///   (kaba bir "karakter sayısı x sabit katsayı" tahmini DEĞİL). Bu sayede
///   hangi bayi/gövde fontu seçilirse seçilsin (geniş/dar, kalın/normal)
///   etiket her zaman tek satıra sığar, ikinci satıra kırılmaz.
/// - A5 gibi küçük kağıtlarda çok satır varsa font boyutu otomatik
///   küçültülerek tek sayfaya sığdırılır (yaklaşık/heuristic hesap).
/// - Fontlar artık internetten (Google Fonts) DEĞİL, projenin kendi
///   `assets/fonts/` klasöründen ([CustomFontService]) yükleniyor; bu
///   sayede uygulama internetsiz ortamda da (kantar sahalarında sık
///   karşılaşılan bir durum) fiş basabiliyor. Klasörde bulunamayan bir
///   font varsa (silinmiş/adı değişmiş), fişin hiç basılamamasındansa
///   yerleşik (Helvetica) fontla devam edilir.
class PdfService {
  PdfService._();

  static final Map<String, pw.Font> _fontCache = {};

  static Future<pw.Font> _loadFont(String family, {required bool bold}) async {
    final cacheKey = '$family-${bold ? 'bold' : 'regular'}';
    if (_fontCache.containsKey(cacheKey)) return _fontCache[cacheKey]!;
    final font = await _resolveCustomFont(family, bold: bold);
    _fontCache[cacheKey] = font;
    return font;
  }

  static Future<pw.Font> _resolveCustomFont(String family,
      {required bool bold}) async {
    final bytes = await CustomFontService.loadFontBytes(family, bold: bold);
    if (bytes != null) return pw.Font.ttf(bytes);
    // "assets/fonts/" klasöründe bu isimde bir dosya yoksa (örn. eski bir
    // Google Fonts adı kalmışsa ya da dosya silinmişse) fiş basımı
    // durmasın diye PDF standardı yerleşik bir fonta düşülür.
    return bold ? pw.Font.helveticaBold() : pw.Font.helvetica();
  }

  // ===========================================================
  // TÜRKÇE METİN YARDIMCILARI
  // ===========================================================
  // NOT: `turkishUpperCase` artık burada değil, ortak
  // `lib/utils/turkish_text.dart` dosyasında — hem bu servis hem de
  // form/ayar ekranları AYNI fonksiyonu kullansın diye (tutarlı
  // büyük harf dönüşümü).

  static String _formatTurkishThousands(num value) {
    final isNegative = value < 0;
    final intPart = value.abs().round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      final posFromEnd = intPart.length - i;
      buffer.write(intPart[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) buffer.write('.');
    }
    return (isNegative ? '-' : '') + buffer.toString();
  }

  static String _formatValue(FieldDefinition def, String? raw,
      {required bool weightUnitUppercase}) {
    if (raw == null || raw.trim().isEmpty) return '';
    switch (def.type) {
      case FieldValueType.datetime:
        final dt = DateTime.tryParse(raw);
        return dt != null ? DateFormat('dd/MM/yyyy HH:mm').format(dt) : raw;
      case FieldValueType.date:
        final dt = DateTime.tryParse(raw);
        return dt != null ? DateFormat('dd/MM/yyyy').format(dt) : raw;
      case FieldValueType.time:
        final dt = DateTime.tryParse(raw);
        return dt != null ? DateFormat('HH:mm').format(dt) : raw;
      case FieldValueType.weight:
        final n = double.tryParse(raw.replaceAll(',', '.'));
        final unit = weightUnitUppercase ? 'KG' : 'kg';
        return n != null ? '${_formatTurkishThousands(n)} $unit' : raw;
      case FieldValueType.number:
        final n = double.tryParse(raw.replaceAll(',', '.'));
        return n != null ? _formatTurkishThousands(n) : raw;
      case FieldValueType.text:
        return def.valueUppercase ? turkishUpperCase(raw) : raw;
    }
  }

  /// Bir metnin, verilen [font] ve [fontSize] ile PDF'e basıldığında
  /// gerçekte kaç point genişlik kaplayacağını, PDF motorunun kendi font
  /// metriklerinden (glyph advance width) ölçer. Karakter sayısına dayalı
  /// bir tahmin DEĞİLDİR; bu yüzden fonttan fonta değişen genişlik
  /// farklarında (geniş/dar, kalın/normal, Türkçe karakterler) her zaman
  /// doğru sonuç verir.
  static double _measureTextWidth(
    pw.Font font,
    String text,
    double fontSize,
    pw.Context context,
  ) {
    final resolved = font.getFont(context);
    final metrics = resolved.stringMetrics(text);
    return metrics.width * fontSize;
  }

  // ===========================================================
  // PDF ÜRETİMİ
  // ===========================================================

  static Future<Uint8List> generateTicketPdf({
    required Ticket ticket,
    required CompanyProfile profile,
    required List<TicketLayoutItem> layout,
    required List<FieldDefinition> fieldDefinitions,
  }) async {
    final fieldByKey = {for (final f in fieldDefinitions) f.fieldKey: f};
    final activeItems = layout.where((i) => i.isActive).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

    final pageFormat =
        PdfPageSizeOption.fromDb(profile.pdfPageSize) == PdfPageSizeOption.a5
            ? PdfPageFormat.a5
            : PdfPageFormat.a4;
    // Kenar boşlukları artık sabit değil, her şirket profiline özel ve
    // milimetre cinsinden ("Şirketi Düzenle" ekranından ayarlanır).
    // PDF motoru "point" birimi kullandığı için PdfPageFormat.mm ile
    // point'e çevriliyor.
    final effectiveFormat = pageFormat.copyWith(
      marginLeft: profile.marginLeftMm * PdfPageFormat.mm,
      marginRight: profile.marginRightMm * PdfPageFormat.mm,
      marginTop: profile.marginTopMm * PdfPageFormat.mm,
      marginBottom: profile.marginBottomMm * PdfPageFormat.mm,
    );

    final headerFontBold =
        await _loadFont(profile.headerFontFamily, bold: true);
    final headerFontRegular =
        await _loadFont(profile.headerFontFamily, bold: false);
    final headerFont = profile.headerBold ? headerFontBold : headerFontRegular;
    final bodyFontBold = await _loadFont(profile.bodyFontFamily, bold: true);
    final bodyFontRegular =
        await _loadFont(profile.bodyFontFamily, bold: false);
    final bodyFont = profile.bodyBold ? bodyFontBold : bodyFontRegular;

    final headerLines = profile.headerText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final alignment = HeaderAlignment.fromDb(profile.headerAlignment);
    final pwAlignment = switch (alignment) {
      HeaderAlignment.left => pw.Alignment.centerLeft,
      HeaderAlignment.center => pw.Alignment.center,
      HeaderAlignment.right => pw.Alignment.centerRight,
    };
    final textAlign = switch (alignment) {
      HeaderAlignment.left => pw.TextAlign.left,
      HeaderAlignment.center => pw.TextAlign.center,
      HeaderAlignment.right => pw.TextAlign.right,
    };
    final crossAxis = switch (alignment) {
      HeaderAlignment.left => pw.CrossAxisAlignment.start,
      HeaderAlignment.center => pw.CrossAxisAlignment.center,
      HeaderAlignment.right => pw.CrossAxisAlignment.end,
    };

    // --- Otomatik sığdırma (küçük kağıtlarda font küçültme) ---
    final nonSpacerCount = activeItems.where((i) => !i.isSpacer).length;
    final spacerCount = activeItems.where((i) => i.isSpacer).length;
    final availableHeight = effectiveFormat.availableHeight;

    final headerFontSize = profile.headerFontSize;
    var bodyFontSize = profile.bodyFontSize;

    double estimateTotalHeight(double headerSize, double bodySize) {
      final headerHeight = headerLines.length * headerSize * 1.5;
      const dividerHeight = 18.0;
      final bodyLinesHeight = nonSpacerCount * bodySize * 1.7;
      final spacerLinesHeight = spacerCount * bodySize * 1.1;
      const topBottomBuffer = 24.0;
      return headerHeight +
          dividerHeight +
          bodyLinesHeight +
          spacerLinesHeight +
          topBottomBuffer;
    }

    final estimated = estimateTotalHeight(headerFontSize, bodyFontSize);
    var effectiveHeaderFontSize = headerFontSize;
    if (estimated > availableHeight) {
      final scale = availableHeight / estimated;
      effectiveHeaderFontSize =
          (headerFontSize * scale).clamp(9.0, headerFontSize);
      bodyFontSize = (bodyFontSize * scale).clamp(7.0, bodyFontSize);
    }

    // Etiketlerin gerçekte basılacağı metin (büyük harf dönüşümü dahil) —
    // sütun genişliği ölçümü de render ile birebir aynı metin üzerinden
    // yapılmalı ki hesap gerçek genişlikle örtüşsün.
    final activeLabelTexts = activeItems.where((i) => !i.isSpacer).map((i) {
      final def = fieldByKey[i.fieldKey];
      if (def == null) return i.fieldKey ?? '';
      return displayFieldLabel(def.label, def.labelUppercase);
    }).toList();

    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: effectiveFormat,
        build: (context) {
          // Etiket sütunu genişliği, seçili gövde fontuyla EN UZUN
          // etiketin gerçekte kaplayacağı genişlik ölçülerek hesaplanır.
          // Bu, karakter sayısına dayalı kaba bir tahmin değil; bu yüzden
          // geniş/dar veya kalın/normal hangi bayi fontu seçilirse
          // seçilsin etiket her zaman tek satıra sığar.
          final labelColumnWidth = activeLabelTexts.isEmpty
              ? 0.0
              : activeLabelTexts
                      .map((t) =>
                          _measureTextWidth(bodyFont, t, bodyFontSize, context))
                      .reduce((a, b) => a > b ? a : b) +
                  8; // küçük güvenlik payı (yuvarlama farkları için)

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // --- BAŞLIK (serbest metin, çok satırlı, hizalanabilir) ---
              pw.Align(
                alignment: pwAlignment,
                child: pw.Column(
                  crossAxisAlignment: crossAxis,
                  children: [
                    for (var i = 0; i < headerLines.length; i++) ...[
                      if (i > 0)
                        pw.SizedBox(height: effectiveHeaderFontSize * 0.45),
                      pw.Text(
                        turkishUpperCase(headerLines[i]),
                        style: pw.TextStyle(
                          font: headerFont,
                          fontSize: i == 0
                              ? effectiveHeaderFontSize
                              : effectiveHeaderFontSize * 0.8,
                        ),
                        textAlign: textAlign,
                      ),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: effectiveHeaderFontSize * 0.8),

              // --- AYIRICI ÇİZGİ ---
              _buildDivider(
                DividerStyle.fromDb(profile.dividerStyle),
                effectiveFormat.availableWidth,
                bodyFontSize,
              ),
              pw.SizedBox(height: bodyFontSize * 0.9),

              // --- DİNAMİK FİŞ SATIRLARI ---
              ...activeItems.map((item) {
                if (item.isSpacer) {
                  return pw.SizedBox(height: bodyFontSize * 1.1);
                }
                final def = fieldByKey[item.fieldKey];
                if (def == null) return pw.SizedBox.shrink();
                final rawValue = ticket.valueOf(item.fieldKey!);
                final formattedValue = _formatValue(
                  def,
                  rawValue,
                  weightUnitUppercase: profile.weightUnitUppercase,
                );
                return pw.Padding(
                  padding: pw.EdgeInsets.only(bottom: bodyFontSize * 0.55),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(
                        width: labelColumnWidth,
                        child: pw.Text(
                          displayFieldLabel(def.label, def.labelUppercase),
                          style: pw.TextStyle(
                              font: bodyFont, fontSize: bodyFontSize),
                          // Etiket ölçümü zaten gerçek genişliğe göre
                          // yapıldığı için normalde kırılma olmaz; yine de
                          // yuvarlama/kenar durumlarına karşı güvenlik
                          // amacıyla tek satıra sabitleniyor.
                          maxLines: 1,
                          softWrap: false,
                          overflow: pw.TextOverflow.visible,
                        ),
                      ),
                      pw.Text(
                        ': ',
                        style: pw.TextStyle(
                            font: bodyFont, fontSize: bodyFontSize),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          formattedValue,
                          style: pw.TextStyle(
                              font: bodyFont, fontSize: bodyFontSize),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  /// Ayırıcı çizgiyi çizer.
  ///
  /// ÖNEMLİ: Eskiden kesikli/noktalı çizgi, tekrarlanan "." veya "-"
  /// KARAKTERLERİNDEN oluşan bir metindi ve "her karakter yaklaşık şu
  /// kadar genişlik kaplar" diye TAHMİN edilerek kaç kere tekrarlanacağı
  /// hesaplanıyordu. Bu tahmin gerçek font genişliğinden saptığında
  /// (özellikle nokta karakteri çoğu fontta çok dar olduğu için), çizgi
  /// sayfanın tamamını değil bir kısmını kaplayıp ortada kesiliyordu.
  ///
  /// Artık çizgi hiç metin kullanmadan, doğrudan VEKTÖR ÇİZİM olarak
  /// [availableWidth] kadar (tam sayfa genişliği) çiziliyor — bu yüzden
  /// hangi font seçili olursa olsun, HER ZAMAN tam oturur.
  static pw.Widget _buildDivider(
    DividerStyle style,
    double availableWidth,
    double fontSize,
  ) {
    if (style == DividerStyle.none) {
      return pw.SizedBox.shrink();
    }
    if (style == DividerStyle.solid) {
      return pw.Container(
        width: availableWidth,
        height: 1.1,
        color: PdfColors.black,
      );
    }

    final isDotted = style == DividerStyle.dotted;
    // Çizgi kalınlığı/boşluk oranı gövde font boyutuna göre ölçeklenir ki
    // büyük/küçük yazı tipi seçiminde de orantılı görünsün.
    final thickness = (fontSize * 0.09).clamp(0.7, 1.6);
    final segmentLength = isDotted ? thickness : fontSize * 0.34;
    final gapLength = isDotted ? fontSize * 0.24 : fontSize * 0.2;
    final rowHeight = thickness + 2;

    return pw.SizedBox(
      width: availableWidth,
      height: rowHeight,
      child: pw.CustomPaint(
        size: PdfPoint(availableWidth, rowHeight),
        painter: (canvas, size) {
          final y = size.y / 2;
          canvas.setColor(PdfColors.black);
          var x = 0.0;
          while (x < size.x) {
            if (isDotted) {
              canvas.drawEllipse(
                  x + thickness / 2, y, thickness / 2, thickness / 2);
              canvas.fillPath();
            } else {
              final endX =
                  (x + segmentLength) > size.x ? size.x : x + segmentLength;
              canvas
                ..setLineWidth(thickness)
                ..moveTo(x, y)
                ..lineTo(endX, y)
                ..strokePath();
            }
            x += segmentLength + gapLength;
          }
        },
      ),
    );
  }

  // ===========================================================
  // ÖNİZLEME / YAZDIRMA / PAYLAŞMA
  // ===========================================================

  static Future<void> previewAndPrint({
    required Ticket ticket,
    required CompanyProfile profile,
    required List<TicketLayoutItem> layout,
    required List<FieldDefinition> fieldDefinitions,
  }) async {
    final bytes = await generateTicketPdf(
      ticket: ticket,
      profile: profile,
      layout: layout,
      fieldDefinitions: fieldDefinitions,
    );
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: suggestedFileName(ticket, fieldDefinitions),
    );
  }

  static Future<void> sharePdf({
    required Ticket ticket,
    required CompanyProfile profile,
    required List<TicketLayoutItem> layout,
    required List<FieldDefinition> fieldDefinitions,
  }) async {
    final bytes = await generateTicketPdf(
      ticket: ticket,
      profile: profile,
      layout: layout,
      fieldDefinitions: fieldDefinitions,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: suggestedFileName(ticket, fieldDefinitions),
    );
  }

  static String suggestedFileName(
      Ticket ticket, List<FieldDefinition> fieldDefinitions) {
    final plateRaw = ticket.valueOf('plate_number') ?? '';
    final plate = _sanitizeForFilename(plateRaw);

    final entryRaw = ticket.valueOf('entry_datetime');
    final entryDate = entryRaw != null ? DateTime.tryParse(entryRaw) : null;
    final dateStr =
        DateFormat('ddMMyyyy').format(entryDate ?? ticket.createdAt);

    final parts = [
      'kantar_fisi',
      if (plate.isNotEmpty) plate,
      dateStr,
    ];
    return '${parts.join('_')}.pdf';
  }

  static String _sanitizeForFilename(String input) {
    const trMap = {
      'ç': 'c',
      'ğ': 'g',
      'ı': 'i',
      'ö': 'o',
      'ş': 's',
      'ü': 'u',
      'Ç': 'C',
      'Ğ': 'G',
      'İ': 'I',
      'Ö': 'O',
      'Ş': 'S',
      'Ü': 'U',
    };
    var s = input;
    trMap.forEach((tr, en) => s = s.replaceAll(tr, en));
    s = s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '');
    return s;
  }
}
