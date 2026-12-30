import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../models/company_profile_model.dart';
import '../models/field_definition_model.dart';
import '../models/ticket_layout_item_model.dart';
import '../models/ticket_model.dart';
import '../services/pdf_service.dart';

/// Kaydedilen fişin PDF önizlemesini gösterir.
///
/// `printing` paketinin `PdfPreview` widget'ı kullanılıyor çünkü:
/// - Sayfa üzerinde parmakla sıkıştırıp/açarak (pinch) yakınlaştırma
///   ve ekranın üstünde +/- yakınlaştırma butonları HAZIR gelir.
/// - Yazdır ve Paylaş butonları da otomatik ekleniyor, ayrıca kod
///   yazmaya gerek yok.
class PdfPreviewScreen extends StatelessWidget {
  final Ticket ticket;
  final CompanyProfile profile;
  final List<TicketLayoutItem> layout;
  final List<FieldDefinition> fieldDefinitions;

  const PdfPreviewScreen({
    super.key,
    required this.ticket,
    required this.profile,
    required this.layout,
    required this.fieldDefinitions,
  });

  @override
  Widget build(BuildContext context) {
    final fileName = PdfService.suggestedFileName(ticket, fieldDefinitions);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fiş Önizleme'),
      ),
      body: PdfPreview(
        // Sayfa formatı zaten ayarlarda (A4/A5) belirlendiği için
        // kullanıcının PdfPreview üzerinden tekrar değiştirmesine
        // gerek yok — sadeleştirmek için kapatıldı.
        canChangePageFormat: false,
        canDebug: false,
        allowSharing: true,
        allowPrinting: true,
        pdfFileName: fileName,
        // Varsayılan zoom seviyesi: sayfa genişliği ekrana sığacak
        // şekilde başlasın, kullanıcı pinch/zoom butonlarıyla detaya insin.
        initialPageFormat: null,
        build: (format) => PdfService.generateTicketPdf(
          ticket: ticket,
          profile: profile,
          layout: layout,
          fieldDefinitions: fieldDefinitions,
        ),
        onError: (context, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'PDF önizleme hatası:\n$error',
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
