import 'style_enums.dart';

/// "Alan Havuzu": Kantar fişinde görünebilecek her olası bilgi satırı
/// burada tanımlıdır (örn. Plaka No, Şoför, Çıkış Tarih-Saat...).
///
/// Sistem tarafından önceden tanımlanmış (isSystem = true) alanlar
/// silinemez ama pasif hale getirilebilir. Kullanıcının sonradan
/// eklediği özel alanlar (örn. "Dorse No") isSystem = false olur ve
/// tamamen silinebilir.
///
/// Bir alanın "aktif fişte görünüp görünmediği" bilgisi burada DEĞİL,
/// [TicketLayoutItem] tablosunda tutulur — çünkü aynı alan havuzu
/// farklı fiş şablonlarında farklı sırada/durumda kullanılabilir.
///
/// [labelUppercase]: bu alanın ETİKETİ (örn. "GİRİŞ TARİH") formda ve
/// fişte tamamen büyük harfle mi gösterilsin, yoksa [label] alanına
/// yazıldığı şekliyle mi (örn. sadece ilk harfleri büyük, "Giriş
/// Tarih") bırakılsın. Varsayılan `true` — eski/sistem alanların
/// görünümü değişmesin diye.
///
/// [valueUppercase]: bu alan METİN tipindeyse (bkz. [FieldValueType.text]),
/// kullanıcının girdiği değer FİŞTE basılırken tamamen büyük harfe mi
/// çevrilsin, yoksa yazıldığı gibi mi kalsın. Sayı/tarih/saat/ağırlık
/// tipi alanlar için bu ayarın bir etkisi yoktur.
class FieldDefinition {
  final int? id;
  final String fieldKey; // benzersiz, örn: "plate_number", "exit_datetime"
  final String label; // ekranda görünen ad, örn: "PLAKA NO"
  final String valueType; // FieldValueType.dbValue
  final bool isSystem; // true: önceden tanımlı, false: kullanıcı eklemiş
  final DateTime createdAt;
  final bool labelUppercase;
  final bool valueUppercase;

  const FieldDefinition({
    this.id,
    required this.fieldKey,
    required this.label,
    required this.valueType,
    required this.isSystem,
    required this.createdAt,
    this.labelUppercase = true,
    this.valueUppercase = true,
  });

  FieldValueType get type => FieldValueType.fromDb(valueType);

  factory FieldDefinition.fromMap(Map<String, dynamic> map) {
    return FieldDefinition(
      id: map['id'] as int?,
      fieldKey: map['field_key'] as String,
      label: map['label'] as String,
      valueType: map['value_type'] as String,
      isSystem: (map['is_system'] as int) == 1,
      createdAt: DateTime.parse(map['created_at'] as String),
      labelUppercase: (map['label_uppercase'] as int? ?? 1) == 1,
      valueUppercase: (map['value_uppercase'] as int? ?? 1) == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'field_key': fieldKey,
      'label': label,
      'value_type': valueType,
      'is_system': isSystem ? 1 : 0,
      'created_at': createdAt.toIso8601String(),
      'label_uppercase': labelUppercase ? 1 : 0,
      'value_uppercase': valueUppercase ? 1 : 0,
    };
  }

  /// Sistemde hazır gelen varsayılan alan listesi (uygulama ilk kurulumda
  /// bu listeyi veritabanına seed eder). Kullanıcı istediği kadarını
  /// "Fiş Düzeni" ekranından aktif hale getirip sıralayabilir.
  static List<FieldDefinition> get seedDefaults {
    final now = DateTime.now();
    final defs = <(String, String, FieldValueType)>[
      ('entry_datetime', 'GİRİŞ TARİH-SAAT', FieldValueType.datetime),
      ('exit_datetime', 'ÇIKIŞ TARİH-SAAT', FieldValueType.datetime),
      ('plate_number', 'PLAKA NO', FieldValueType.text),
      ('driver_name', 'ŞOFÖR', FieldValueType.text),
      ('customer_company', 'FİRMA ADI', FieldValueType.text),
      ('goods_type', 'MALIN CİNSİ', FieldValueType.text),
      ('origin_location', 'GELDİĞİ YER', FieldValueType.text),
      ('destination_location', 'GİTTİĞİ YER', FieldValueType.text),
      ('explanation', 'AÇIKLAMA', FieldValueType.text),
      ('operator_name', 'OPERATÖR', FieldValueType.text),
      ('first_weight', '1. TARTIM', FieldValueType.weight),
      ('second_weight', '2. TARTIM', FieldValueType.weight),
      ('net_weight', 'NET', FieldValueType.weight),
    ];
    return defs
        .map((d) => FieldDefinition(
              fieldKey: d.$1,
              label: d.$2,
              valueType: d.$3.dbValue,
              isSystem: true,
              createdAt: now,
              // Sistem alanları eskisi gibi tamamen büyük harf kalsın.
              labelUppercase: true,
              valueUppercase: true,
            ))
        .toList();
  }
}
