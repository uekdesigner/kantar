import 'style_enums.dart';

/// Bir "Şirket Profili": kullanıcı birden fazla şirket için ayrı ayrı
/// fiş görünümü tanımlayabilir (örn. "A Şirketi", "B Şirketi"), her
/// birinin kendi başlık metni, hizalaması ve font/stil ayarları olur.
///
/// [profileName] sadece uygulama içi listede görünen isimdir (örn.
/// "A Şirketi") — fişin üzerinde BASILMAZ. Fişte gerçekten görünecek
/// metin [headerText] alanıdır; kullanıcı buraya şirket adı, adresi,
/// telefonu ve istediği başka her şeyi serbestçe, kendi satırlarına
/// bölerek yazabilir (örn. "KÜÇÜKLER HAFRİYAT\nKÜÇÜKAHMETLER KÖYÜ / DÜZCE
/// \nTEL: 0542 836 66 49").
///
/// Aynı anda sadece BİR profil [isActive] = true olabilir; form ve PDF
/// üretimi her zaman aktif profili kullanır.
///
/// [marginLeftMm]/[marginRightMm]/[marginTopMm]/[marginBottomMm]: PDF
/// çıktısının kağıt kenarlarından bırakılacak boşluk, MİLİMETRE
/// cinsinden. Her şirkete özeldir (bazı yazıcılar/kağıtlar farklı
/// boşluk isteyebilir).
class CompanyProfile {
  final int? id;
  final String profileName;
  final String headerText;
  final String headerAlignment; // HeaderAlignment.dbValue

  // --- Başlık (Header) Stil Ayarları ---
  final String headerFontFamily; // assets/fonts içindeki dosya adı
  final double headerFontSize;
  final bool headerBold;

  // --- Gövde (Body) Stil Ayarları ---
  final String bodyFontFamily; // assets/fonts içindeki dosya adı
  final double bodyFontSize;
  final bool bodyBold;

  // --- Fiş Görsel Ayarları ---
  final String dividerStyle; // DividerStyle.dbValue
  final String pdfPageSize; // PdfPageSizeOption.dbValue
  final bool weightUnitUppercase; // true: "KG", false: "kg"

  // --- Sayfa Kenar Boşlukları (mm) ---
  final double marginLeftMm;
  final double marginRightMm;
  final double marginTopMm;
  final double marginBottomMm;

  final bool isActive;

  const CompanyProfile({
    this.id,
    required this.profileName,
    required this.headerText,
    required this.headerAlignment,
    required this.headerFontFamily,
    required this.headerFontSize,
    required this.headerBold,
    required this.bodyFontFamily,
    required this.bodyFontSize,
    required this.bodyBold,
    required this.dividerStyle,
    required this.pdfPageSize,
    this.weightUnitUppercase = true,
    this.marginLeftMm = 11.3,
    this.marginRightMm = 11.3,
    this.marginTopMm = 11.3,
    this.marginBottomMm = 11.3,
    this.isActive = false,
  });

  /// Uygulama ilk kurulumda seed edilecek varsayılan profil (referans
  /// görseldeki bilgilerle).
  factory CompanyProfile.defaults() {
    return const CompanyProfile(
      profileName: 'Varsayılan Şirket',
      headerText: 'KÜÇÜKLER HAFRİYAT VE TARIM ÜRN.\n'
          'KÜÇÜKAHMETLER KÖYÜ / DÜZCE\n'
          'TEL: 0542 836 66 49',
      headerAlignment: 'center',
      headerFontFamily: 'Courier Prime',
      headerFontSize: 14,
      headerBold: true,
      bodyFontFamily: 'Courier Prime',
      bodyFontSize: 11,
      bodyBold: true,
      dividerStyle: 'dashed',
      pdfPageSize: 'A4',
      weightUnitUppercase: true,
      marginLeftMm: 11.3,
      marginRightMm: 11.3,
      marginTopMm: 11.3,
      marginBottomMm: 11.3,
      isActive: true,
    );
  }

  factory CompanyProfile.fromMap(Map<String, dynamic> map) {
    return CompanyProfile(
      id: map['id'] as int?,
      profileName: map['profile_name'] as String,
      headerText: map['header_text'] as String,
      headerAlignment: map['header_alignment'] as String,
      headerFontFamily: map['header_font_family'] as String,
      headerFontSize: (map['header_font_size'] as num).toDouble(),
      headerBold: (map['header_bold'] as int) == 1,
      bodyFontFamily: map['body_font_family'] as String,
      bodyFontSize: (map['body_font_size'] as num).toDouble(),
      bodyBold: (map['body_bold'] as int) == 1,
      dividerStyle: map['divider_style'] as String,
      pdfPageSize: map['pdf_page_size'] as String,
      weightUnitUppercase: (map['weight_unit_uppercase'] as int? ?? 1) == 1,
      marginLeftMm: (map['margin_left_mm'] as num?)?.toDouble() ?? 11.3,
      marginRightMm: (map['margin_right_mm'] as num?)?.toDouble() ?? 11.3,
      marginTopMm: (map['margin_top_mm'] as num?)?.toDouble() ?? 11.3,
      marginBottomMm: (map['margin_bottom_mm'] as num?)?.toDouble() ?? 11.3,
      isActive: (map['is_active'] as int) == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'profile_name': profileName,
      'header_text': headerText,
      'header_alignment': headerAlignment,
      'header_font_family': headerFontFamily,
      'header_font_size': headerFontSize,
      'header_bold': headerBold ? 1 : 0,
      'body_font_family': bodyFontFamily,
      'body_font_size': bodyFontSize,
      'body_bold': bodyBold ? 1 : 0,
      'divider_style': dividerStyle,
      'pdf_page_size': pdfPageSize,
      'weight_unit_uppercase': weightUnitUppercase ? 1 : 0,
      'margin_left_mm': marginLeftMm,
      'margin_right_mm': marginRightMm,
      'margin_top_mm': marginTopMm,
      'margin_bottom_mm': marginBottomMm,
      'is_active': isActive ? 1 : 0,
    };
  }

  CompanyProfile copyWith({
    String? profileName,
    String? headerText,
    String? headerAlignment,
    String? headerFontFamily,
    double? headerFontSize,
    bool? headerBold,
    String? bodyFontFamily,
    double? bodyFontSize,
    bool? bodyBold,
    String? dividerStyle,
    String? pdfPageSize,
    bool? weightUnitUppercase,
    double? marginLeftMm,
    double? marginRightMm,
    double? marginTopMm,
    double? marginBottomMm,
    bool? isActive,
  }) {
    return CompanyProfile(
      id: id,
      profileName: profileName ?? this.profileName,
      headerText: headerText ?? this.headerText,
      headerAlignment: headerAlignment ?? this.headerAlignment,
      headerFontFamily: headerFontFamily ?? this.headerFontFamily,
      headerFontSize: headerFontSize ?? this.headerFontSize,
      headerBold: headerBold ?? this.headerBold,
      bodyFontFamily: bodyFontFamily ?? this.bodyFontFamily,
      bodyFontSize: bodyFontSize ?? this.bodyFontSize,
      bodyBold: bodyBold ?? this.bodyBold,
      dividerStyle: dividerStyle ?? this.dividerStyle,
      pdfPageSize: pdfPageSize ?? this.pdfPageSize,
      weightUnitUppercase: weightUnitUppercase ?? this.weightUnitUppercase,
      marginLeftMm: marginLeftMm ?? this.marginLeftMm,
      marginRightMm: marginRightMm ?? this.marginRightMm,
      marginTopMm: marginTopMm ?? this.marginTopMm,
      marginBottomMm: marginBottomMm ?? this.marginBottomMm,
      isActive: isActive ?? this.isActive,
    );
  }
}
