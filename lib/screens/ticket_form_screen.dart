import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../database/database_helper.dart';
import '../models/company_profile_model.dart';
import '../models/field_definition_model.dart';
import '../models/style_enums.dart';
import '../models/ticket_layout_item_model.dart';
import '../models/ticket_model.dart';
import '../providers/app_data_provider.dart';
import '../utils/turkish_text.dart';
import 'pdf_preview_screen.dart';
import 'settings/company_profile_list_screen.dart';

/// Kantar fişi veri giriş formu.
///
/// Form, sabit bir alan listesi yerine [AppDataProvider.activeLayout]
/// üzerinden AKTİF şirketin fiş düzenini okuyup satırları dinamik olarak
/// çizer. Ekranın en üstünde şirket seçimi ve fişin ayırıcı ÇİZGİ STİLİ
/// (kesikli/düz/noktalı) seçimi vardır. Bu üst alan artık listenin bir
/// PARÇASI: klavye açıldığında tüm içerik (header dahil) birlikte yukarı
/// kayabiliyor, böylece odaklanılan alan klavyenin üstünde rahatça
/// görünebiliyor. Şirket değiştiğinde form, o şirkete özel fiş düzenine
/// göre kendini yeniden kurar.
class TicketFormScreen extends StatefulWidget {
  const TicketFormScreen({super.key});

  @override
  State<TicketFormScreen> createState() => _TicketFormScreenState();
}

class _TicketFormScreenState extends State<TicketFormScreen> {
  final _db = DatabaseHelper.instance;
  final _formKey = GlobalKey<FormState>();

  // Metin/sayı/ağırlık alanlarının o anki değerleri.
  final Map<String, String> _values = {};
  // Tarih/tarih-saat alanlarının o anki değerleri.
  final Map<String, DateTime> _dateTimeValues = {};
  // Autocomplete için alan başına daha önce girilmiş değerler.
  final Map<String, List<String>> _autocompleteOptions = {};
  // Autocomplete widget'larının kendi controller instance'larına birden
  // fazla listener eklenmesini önlemek için.
  final Set<TextEditingController> _listenerAttached = {};

  bool _optionsLoaded = false;
  bool _saving = false;

  // TextField/InputDecorator'ların standarda göre daha kısa (yaklaşık
  // üçte bir daha dar) görünmesini sağlayan ortak ayarlar.
  static const EdgeInsets _fieldContentPadding =
      EdgeInsets.symmetric(horizontal: 12, vertical: 8);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<AppDataProvider>();
    if (!provider.isLoading && !_optionsLoaded) {
      _optionsLoaded = true;
      _initializeDefaults(provider);
      _loadAutocompleteOptions(provider);
    }
  }

  void _initializeDefaults(AppDataProvider provider) {
    for (final item in provider.activeLayout) {
      if (item.isSpacer) continue;
      final def = provider.fieldByKey[item.fieldKey];
      if (def == null) continue;
      // "Giriş Tarih-Saat" gibi alanlar formu açar açmaz "şimdi" ile
      // doldurulsun ki kullanıcı çoğu zaman hiç dokunmasın.
      if (def.fieldKey == 'entry_datetime' &&
          (def.type == FieldValueType.datetime ||
              def.type == FieldValueType.date)) {
        _dateTimeValues[def.fieldKey] = DateTime.now();
      }
    }
  }

  Future<void> _loadAutocompleteOptions(AppDataProvider provider) async {
    for (final item in provider.activeLayout) {
      if (item.isSpacer) continue;
      final def = provider.fieldByKey[item.fieldKey];
      if (def == null || def.type != FieldValueType.text) continue;
      final options = await _db.getDistinctValuesForField(def.fieldKey);
      _autocompleteOptions[def.fieldKey] = options;
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickDateTime(String fieldKey, {required bool dateOnly}) async {
    final now = DateTime.now();
    final initial = _dateTimeValues[fieldKey] ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null) return;
    if (dateOnly) {
      setState(() => _dateTimeValues[fieldKey] = date);
      return;
    }
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return;
    setState(() {
      _dateTimeValues[fieldKey] =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  /// "Saat" tipi alanlar için: tarih sorulmaz, sadece saat/dakika seçilir.
  /// Depolama kolaylığı olsun diye yine [_dateTimeValues] içinde tutulur;
  /// tarih kısmı önemsizdir (görüntülemede ve PDF'te sadece HH:mm basılır).
  Future<void> _pickTimeOnly(String fieldKey) async {
    final now = DateTime.now();
    final initial = _dateTimeValues[fieldKey] ?? now;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return;
    setState(() {
      _dateTimeValues[fieldKey] =
          DateTime(now.year, now.month, now.day, time.hour, time.minute);
    });
  }

  Map<String, String> _collectValues(AppDataProvider provider) {
    final result = <String, String>{};
    for (final item in provider.activeLayout) {
      if (item.isSpacer) continue;
      final def = provider.fieldByKey[item.fieldKey];
      if (def == null) continue;
      if (def.type == FieldValueType.datetime ||
          def.type == FieldValueType.date ||
          def.type == FieldValueType.time) {
        final dt = _dateTimeValues[def.fieldKey];
        result[def.fieldKey] = dt?.toIso8601String() ?? '';
      } else {
        result[def.fieldKey] = _values[def.fieldKey] ?? '';
      }
    }
        if (result.containsKey('net_weight')) {
      result['net_weight'] = _netWeight();
    }
    return result;
  }
  /// İki tartım arasındaki fark; biri boşsa boş döner.
  String _netWeight() {
    final first = int.tryParse(_values['first_weight'] ?? '');
    final second = int.tryParse(_values['second_weight'] ?? '');
    if (first == null || second == null) return '';
    return (first - second).abs().toString();
  }
  Future<void> _save(AppDataProvider provider) async {
    if ((_values['plate_number'] ?? '').trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plaka No zorunludur.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final values = _collectValues(provider);
      final ticket = Ticket(createdAt: DateTime.now(), values: values);
      final id = await _db.insertTicket(ticket);
      final saved = Ticket(id: id, createdAt: ticket.createdAt, values: values);

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PdfPreviewScreen(
            ticket: saved,
            profile: provider.activeCompany!,
            layout: provider.activeLayout,
            fieldDefinitions: provider.fieldDefinitions,
          ),
        ),
      );
      // Önizlemeden dönünce yeni fiş girmeye hazır olsun diye formu temizle.
      // Geri dönüş (pop) geçiş animasyonu tam bitmeden setState tetiklenirse
      // Navigator/Hero mekanizmasında geçici çakışmalara yol açabildiği için
      // bir sonraki çizim çerçevesine erteleniyor.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resetForm(provider);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kaydedilirken hata oluştu: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _resetForm(AppDataProvider provider) {
    setState(() {
      _values.clear();
      _dateTimeValues.clear();
      _listenerAttached.clear();
      _initializeDefaults(provider);
    });
  }

  /// Ana ekrandaki sabit combobox'tan farklı bir şirket seçildiğinde
  /// çağrılır: o şirketi aktif yapar, formu (o şirketin kendi fiş
  /// düzenine göre) tamamen sıfırlar ve otomatik tamamlama seçeneklerini
  /// yeniden yükler.
  Future<void> _onCompanyChanged(
      int? companyId, AppDataProvider provider) async {
    if (companyId == null || companyId == provider.activeCompany?.id) return;
    await provider.selectCompany(companyId);
    if (!mounted) return;
    setState(() {
      _values.clear();
      _dateTimeValues.clear();
      _autocompleteOptions.clear();
      _listenerAttached.clear();
    });
    _initializeDefaults(provider);
    await _loadAutocompleteOptions(provider);
  }

  Future<void> _onDividerStyleChanged(
      DividerStyle? style, AppDataProvider provider) async {
    if (style == null) return;
    await provider.updateActiveDividerStyle(style.dbValue);
  }

  Future<void> _openSettings(AppDataProvider provider) async {
    // Artık ara bir "Ayarlar" menüsü yok: ayarlar ikonu doğrudan Şirketler
    // listesini açar. Şirket ekleme/düzenleme/silme ve her şirketin kendi
    // fiş düzenine erişim (liste ikonu) zaten bu ekranın içinde.
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CompanyProfileListScreen()),
    );
    if (!mounted) return;
    // Ayarlardan dönünce (font/düzen/şirket değişmiş olabilir) her şeyi
    // veritabanından tazele ve formu güncel düzenle yeniden kur.
    await provider.reload();
    if (!mounted) return;
    setState(() {
      _values.clear();
      _dateTimeValues.clear();
      _autocompleteOptions.clear();
      _listenerAttached.clear();
    });
    _initializeDefaults(provider);
    await _loadAutocompleteOptions(provider);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppDataProvider>();

    if (provider.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (provider.error != null || provider.activeCompany == null) {
      return Scaffold(
        body: Center(child: Text('Veri yüklenemedi: ${provider.error}')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Yeni Kantar Fişi'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Ayarlar',
            onPressed: () => _openSettings(provider),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Formu Temizle',
            onPressed: () => _resetForm(provider),
          ),
        ],
      ),
      // Klavye açıldığında body otomatik daralsın; içerik tek bir
      // ListView olduğu için odaklanılan alan otomatik olarak klavyenin
      // üstüne kayar (EditableText -> Scrollable.ensureVisible).
      resizeToAvoidBottomInset: true,
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          // Klavye kapalıyken de, açıkken de kaydırma davranışı tutarlı
          // olsun diye her zaman kaydırılabilir bırakılıyor.
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            // --- ÜST ALAN (artık sabit değil, listenin parçası) ---
            // Şirket seçimi ve ayırıcı çizgi stili burada; klavye açılınca
            // diğer alanlarla birlikte yukarı kayabiliyor.
            _buildHeaderCard(context, provider),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            // --- FİŞ ALANLARI ---
            for (final item in provider.activeLayout)
              _buildRow(context, provider, item),
            const SizedBox(height: 90), // FAB'la üst üste binmesin
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag:
            null, // Bu FAB'ın Hero geçiş animasyonuna hiç girmemesi için kapatıldı
        onPressed: _saving ? null : () => _save(provider),
        icon: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.picture_as_pdf_outlined),
        label: Text(_saving ? 'Kaydediliyor...' : 'Kaydet ve Fiş Oluştur'),
      ),
    );
  }

  /// Şirket seçimi + seçili şirket adı + ayırıcı çizgi stili seçiminin
  /// bulunduğu üst kart. Artık sabit (pinned) değil; ListView'in ilk
  /// elemanı olarak diğer alanlarla birlikte kayıyor.
  Widget _buildHeaderCard(BuildContext context, AppDataProvider provider) {
    final CompanyProfile activeCompany = provider.activeCompany!;
    final currentDividerStyle = DividerStyle.fromDb(activeCompany.dividerStyle);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<int>(
          initialValue: activeCompany.id,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Şirket',
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: _fieldContentPadding,
            prefixIcon: Icon(Icons.business_outlined),
          ),
          items: provider.allCompanyProfiles
              .map((p) => DropdownMenuItem(
                    value: p.id,
                    child: Text(p.profileName, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: (id) => _onCompanyChanged(id, provider),
        ),
        const SizedBox(height: 6),
        // Seçilen combobox'ın hemen altında, o an hangi şirket için fiş
        // düzenlendiğini net şekilde gösterir.
        Text(
          'Seçili Şirket: ${activeCompany.profileName}',
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<DividerStyle>(
          initialValue: currentDividerStyle,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Ayırıcı Çizgi Stili',
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: _fieldContentPadding,
            prefixIcon: Icon(Icons.horizontal_rule),
          ),
          items: DividerStyle.values
              .map((d) => DropdownMenuItem(
                    value: d,
                    child: Text(d.label, overflow: TextOverflow.ellipsis),
                  ))
              .toList(),
          onChanged: (style) => _onDividerStyleChanged(style, provider),
        ),
      ],
    );
  }

  Widget _buildRow(
      BuildContext context, AppDataProvider provider, TicketLayoutItem item) {
    if (item.isSpacer) {
      return const SizedBox(height: 22);
    }
    final def = provider.fieldByKey[item.fieldKey];
    if (def == null) return const SizedBox.shrink();
    if (def.fieldKey == 'net_weight') {
      final net = _netWeight();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InputDecorator(
          isEmpty: net.isEmpty,
          decoration: InputDecoration(
            labelText: displayFieldLabel(def.label, def.labelUppercase),
            border: const OutlineInputBorder(),
            suffixText: 'KG',
            isDense: true,
            contentPadding: _fieldContentPadding,
          ),
          child: Text(net),
        ),
      );
    }
    switch (def.type) {
      case FieldValueType.datetime:
        return _buildDateTimeTile(def, dateOnly: false);
      case FieldValueType.date:
        return _buildDateTimeTile(def, dateOnly: true);
      case FieldValueType.time:
        return _buildTimeTile(def);
      case FieldValueType.weight:
        return _buildNumericField(def, isWeight: true);
      case FieldValueType.number:
        return _buildNumericField(def, isWeight: false);
      case FieldValueType.text:
        return _buildTextField(def);
    }
  }

  Widget _buildDateTimeTile(FieldDefinition def, {required bool dateOnly}) {
    final value = _dateTimeValues[def.fieldKey];
    final formatted = value == null
        ? 'Seçilmedi'
        : DateFormat(dateOnly ? 'dd/MM/yyyy' : 'dd/MM/yyyy HH:mm')
            .format(value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _pickDateTime(def.fieldKey, dateOnly: dateOnly),
        borderRadius: BorderRadius.circular(4),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: displayFieldLabel(def.label, def.labelUppercase),
            border: const OutlineInputBorder(),
            suffixIcon: const Icon(Icons.calendar_today_outlined),
            isDense: true,
            contentPadding: _fieldContentPadding,
          ),
          child: Text(formatted),
        ),
      ),
    );
  }

  Widget _buildTimeTile(FieldDefinition def) {
    final value = _dateTimeValues[def.fieldKey];
    final formatted =
        value == null ? 'Seçilmedi' : DateFormat('HH:mm').format(value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _pickTimeOnly(def.fieldKey),
        borderRadius: BorderRadius.circular(4),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: displayFieldLabel(def.label, def.labelUppercase),
            border: const OutlineInputBorder(),
            suffixIcon: const Icon(Icons.access_time_outlined),
            isDense: true,
            contentPadding: _fieldContentPadding,
          ),
          child: Text(formatted),
        ),
      ),
    );
  }

  Widget _buildNumericField(FieldDefinition def, {required bool isWeight}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        initialValue: _values[def.fieldKey],
        decoration: InputDecoration(
          labelText: displayFieldLabel(def.label, def.labelUppercase),
          border: const OutlineInputBorder(),
          suffixText: isWeight ? 'KG' : null,
          isDense: true,
          contentPadding: _fieldContentPadding,
        ),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) {
          _values[def.fieldKey] = v;
          if (isWeight) setState(() {}); // NET anında güncellensin
        },
      ),
    );
  }

  Widget _buildTextField(FieldDefinition def) {
    final isPlate = def.fieldKey == 'plate_number';
    final options = _autocompleteOptions[def.fieldKey] ?? const [];

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _AutocompleteField(
        label: displayFieldLabel(def.label, def.labelUppercase),
        initialValue: _values[def.fieldKey] ?? '',
        options: options,
        uppercaseInput: isPlate,
        onChanged: (v) => _values[def.fieldKey] = v,
      ),
    );
  }
}

/// Önceden girilmiş değerlerle otomatik tamamlama öneren metin alanı.
/// Plaka No alanı için otomatik büyük harf dönüşümü de burada uygulanır.
class _AutocompleteField extends StatelessWidget {
  final String label;
  final String initialValue;
  final List<String> options;
  final bool uppercaseInput;
  final ValueChanged<String> onChanged;

  const _AutocompleteField({
    required this.label,
    required this.initialValue,
    required this.options,
    required this.onChanged,
    this.uppercaseInput = false,
  });

  @override
  Widget build(BuildContext context) {
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: initialValue),
      optionsBuilder: (TextEditingValue textEditingValue) {
        if (textEditingValue.text.trim().isEmpty) return const Iterable.empty();
        final query = textEditingValue.text.toLowerCase();
        return options.where((o) => o.toLowerCase().contains(query));
      },
      onSelected: onChanged,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            isDense: true,
            contentPadding: _TicketFormScreenState._fieldContentPadding,
          ),
          textCapitalization: uppercaseInput
              ? TextCapitalization.characters
              : TextCapitalization.words,
          inputFormatters: uppercaseInput ? [UpperCaseTextFormatter()] : null,
          onChanged: onChanged,
        );
      },
    );
  }
}

/// Plaka No gibi alanlarda kullanıcı ne yazarsa yazsın otomatik büyük
/// harfe çevirir (Türk plakaları sadece Latin harf/rakam içerdiği için
/// basit `toUpperCase()` burada güvenlidir, Türkçe özel karakter sorunu
/// oluşmaz).
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}
