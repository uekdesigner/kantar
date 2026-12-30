/// Aktif fiş şablonundaki TEK BİR SATIRI temsil eder.
///
/// [fieldKey] null ise bu satır bir "boş satır" (spacer) demektir;
/// görselde alan grupları arasındaki boşlukları oluşturmak için kullanılır
/// (kullanıcı ayarlar ekranındaki combobox'ı boş bırakırsa bu satır
/// otomatik spacer olarak eklenir).
///
/// [sortOrder] küçükten büyüğe fişteki basılma sırasını belirler.
/// [isActive] false olan satırlar tanımlı kalır ama fişte basılmaz —
/// böylece kullanıcı bir alanı geçici olarak kapatıp sonra tekrar
/// açabilir, sırasını kaybetmez.
///
/// [companyProfileId] bu satırın HANGİ şirket profiline ait olduğunu
/// belirtir — fiş düzeni artık tüm şirketler için ortak değil, her
/// şirketin kendi düzeni vardır.
class TicketLayoutItem {
  final int? id;
  final String? fieldKey; // null => boş satır (spacer)
  final int sortOrder;
  final bool isActive;
  final int? companyProfileId;

  const TicketLayoutItem({
    this.id,
    required this.fieldKey,
    required this.sortOrder,
    this.isActive = true,
    this.companyProfileId,
  });

  bool get isSpacer => fieldKey == null;

  factory TicketLayoutItem.fromMap(Map<String, dynamic> map) {
    return TicketLayoutItem(
      id: map['id'] as int?,
      fieldKey: map['field_key'] as String?,
      sortOrder: map['sort_order'] as int,
      isActive: (map['is_active'] as int) == 1,
      companyProfileId: map['company_profile_id'] as int?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'field_key': fieldKey,
      'sort_order': sortOrder,
      'is_active': isActive ? 1 : 0,
      'company_profile_id': companyProfileId,
    };
  }

  TicketLayoutItem copyWith({
    String? fieldKey,
    bool clearFieldKey = false,
    int? sortOrder,
    bool? isActive,
    int? companyProfileId,
  }) {
    return TicketLayoutItem(
      id: id,
      fieldKey: clearFieldKey ? null : (fieldKey ?? this.fieldKey),
      sortOrder: sortOrder ?? this.sortOrder,
      isActive: isActive ?? this.isActive,
      companyProfileId: companyProfileId ?? this.companyProfileId,
    );
  }

  /// Referans görseldeki fişe karşılık gelen varsayılan satır sırası.
  /// Uygulama ilk kurulumda (ve her yeni şirket eklendiğinde) bu düzeni
  /// seed eder.
  static List<TicketLayoutItem> get seedDefaultLayout {
    const order = <String?>[
      'entry_datetime',
      null, // boşluk
      'plate_number',
      'driver_name',
      null, // boşluk
      'customer_company',
      'goods_type',
      'origin_location',
      'destination_location',
      'explanation',
      'operator_name',
      null, // boşluk
      'first_weight',
            'second_weight',
      'net_weight',
    ];
    return List.generate(
      order.length,
      (i) => TicketLayoutItem(fieldKey: order[i], sortOrder: i),
    );
  }
}
