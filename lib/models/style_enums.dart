/// Şirket başlık metninin (fiş üstündeki serbest metin bloğu) hizalanma
/// şekli.
enum HeaderAlignment {
  left('left', 'Sola Yaslı'),
  center('center', 'Ortalı'),
  right('right', 'Sağa Yaslı');

  final String dbValue;
  final String label;
  const HeaderAlignment(this.dbValue, this.label);

  static HeaderAlignment fromDb(String value) {
    return HeaderAlignment.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => HeaderAlignment.center,
    );
  }
}

/// Fiş üzerindeki ayırıcı çizginin görsel stilini belirler.
enum DividerStyle {
  dashed('dashed', 'Kesikli Çizgi (- - - -)'),
  solid('solid', 'Düz Çizgi (————)'),
  dotted('dotted', 'Noktalı Çizgi (······)'),
  none('none', 'Çizgi Yok');

  final String dbValue;
  final String label;
  const DividerStyle(this.dbValue, this.label);

  static DividerStyle fromDb(String value) {
    return DividerStyle.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => DividerStyle.dashed,
    );
  }
}

/// PDF çıktısının kağıt boyutu.
enum PdfPageSizeOption {
  a4('A4', 'A4 (210 x 297 mm)'),
  a5('A5', 'A5 (148 x 210 mm)');

  final String dbValue;
  final String label;
  const PdfPageSizeOption(this.dbValue, this.label);

  static PdfPageSizeOption fromDb(String value) {
    return PdfPageSizeOption.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => PdfPageSizeOption.a4,
    );
  }
}

/// Bir fiş satırındaki alanın veri tipi -> form ekranında hangi input
/// widget'ının kullanılacağını belirler.
enum FieldValueType {
  text('text', 'Metin'),
  number('number', 'Sayı'),
  datetime('datetime', 'Tarih-Saat'),
  date('date', 'Tarih'),
  time('time', 'Saat'),
  weight('weight', 'Ağırlık (KG)');

  final String dbValue;
  final String label;
  const FieldValueType(this.dbValue, this.label);

  static FieldValueType fromDb(String value) {
    return FieldValueType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => FieldValueType.text,
    );
  }
}

// NOT: Eskiden burada sabit bir "AppFontFamily" enum'u (Google Fonts
// listesi) vardı. Artık font seçimi proje içindeki `assets/fonts/`
// klasörüne atılan dosyalardan DİNAMİK olarak geliyor — bkz.
// `lib/services/custom_font_service.dart`. Bu yüzden [CompanyProfile]
// modelindeki `headerFontFamily` / `bodyFontFamily` alanları artık
// doğrudan dosya adına (uzantısız) karşılık gelen serbest bir metindir,
// sabit bir enum'a bağlı değildir.
