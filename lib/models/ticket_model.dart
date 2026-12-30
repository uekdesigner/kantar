/// Tek bir kantar fişi kaydı.
///
/// Fiş alanları (plaka, şoför, tartım vb.) şirketten şirkete değişebildiği
/// için sabit sütunlar yerine [values] üzerinde `field_key -> değer`
/// eşlemesi (EAV - Entity/Attribute/Value) olarak tutulur. Hangi
/// field_key'lerin var olduğu [FieldDefinition] tablosundan, hangilerinin
/// bu fişte gerçekten kullanılacağı ise o anki [TicketLayoutItem]
/// şablonundan gelir.
///
/// [createdAt] listeleme/sıralama ve arama için tutulan sistem
/// zaman damgasıdır; kullanıcının girdiği "Giriş Tarih-Saat" ayrı bir
/// dinamik alan (values['entry_datetime']) olarak saklanır ve
/// değiştirilebilir, createdAt değişmez.
class Ticket {
  final int? id;
  final DateTime createdAt;

  /// field_key -> ham metin değeri (sayısal/tarih alanlar da string
  /// olarak saklanır, gösterim/parse işlemleri ilgili widget'ta yapılır)
  final Map<String, String> values;

  const Ticket({
    this.id,
    required this.createdAt,
    required this.values,
  });

  String? valueOf(String fieldKey) => values[fieldKey];

  Ticket copyWith({Map<String, String>? values}) {
    return Ticket(
      id: id,
      createdAt: createdAt,
      values: values ?? this.values,
    );
  }

  /// `tickets` tablosu satırından Ticket oluşturur; [valueRows] ise
  /// `ticket_values` tablosundan bu ticket_id'ye ait satırlardır.
  factory Ticket.fromMapAndValues(
    Map<String, dynamic> map,
    List<Map<String, dynamic>> valueRows,
  ) {
    final values = <String, String>{
      for (final row in valueRows)
        row['field_key'] as String: row['value'] as String? ?? '',
    };
    return Ticket(
      id: map['id'] as int?,
      createdAt: DateTime.parse(map['created_at'] as String),
      values: values,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'created_at': createdAt.toIso8601String(),
    };
  }

  /// Basit arama/liste önizlemesi için "en açıklayıcı" değerleri birleştirir.
  /// (örn. firma adı + plaka) — history ekranında satır başlığı olarak
  /// kullanılabilir.
  String previewLabel() {
    final plate = values['plate_number'];
    final company = values['customer_company'];
    final parts = [plate, company].where((e) => e != null && e.isNotEmpty);
    return parts.isEmpty ? 'Fiş #$id' : parts.join(' — ');
  }
}
