import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../database/database_helper.dart';
import '../../models/company_profile_model.dart';
import '../../models/field_definition_model.dart';
import '../../models/style_enums.dart';
import '../../models/ticket_layout_item_model.dart';
import '../../providers/app_data_provider.dart';
import '../../utils/turkish_text.dart';

/// Kantar fişinde hangi satırların, hangi sırada, aktif/pasif olarak
/// görüneceğini yönettiğimiz ekran. Ayrıca kullanıcı burada tamamen
/// yeni, kendi tanımladığı bir alan (örn. "DORSE NO") oluşturup fişe
/// ekleyebilir — bu, farklı firmaların farklı bilgi ihtiyaçlarına
/// (örn. "ÇIKIŞ TARİH-SAAT") kod değişmeden uyum sağlamayı mümkün kılar.
///
/// Fiş düzeni artık TÜM şirketler için ortak değil, [company] parametresiyle
/// verilen şirkete ÖZELDİR — başka bir şirketin düzenine dokunulmaz.
class LayoutSettingsScreen extends StatefulWidget {
  final CompanyProfile company;

  const LayoutSettingsScreen({super.key, required this.company});

  @override
  State<LayoutSettingsScreen> createState() => _LayoutSettingsScreenState();
}

class _LayoutSettingsScreenState extends State<LayoutSettingsScreen> {
  final _db = DatabaseHelper.instance;

  List<TicketLayoutItem> _layout = [];
  List<FieldDefinition> _allFields = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final layout =
        await _db.getFullLayout(companyProfileId: widget.company.id!);
    final fields = await _db.getAllFieldDefinitions();
    setState(() {
      _layout = layout;
      _allFields = fields;
      _loading = false;
    });
  }

  String _labelFor(String? fieldKey) {
    if (fieldKey == null) return '(Boş Satır)';
    final match = _allFields.where((f) => f.fieldKey == fieldKey);
    if (match.isEmpty) return fieldKey;
    final f = match.first;
    return displayFieldLabel(f.label, f.labelUppercase);
  }

  bool _isCustom(String? fieldKey) {
    if (fieldKey == null) return false;
    final match = _allFields.where((f) => f.fieldKey == fieldKey);
    return match.isNotEmpty && !match.first.isSystem;
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _layout.removeAt(oldIndex);
      _layout.insert(newIndex, item);
    });
  }

  void _toggleActive(int index, bool value) {
    setState(() {
      _layout[index] = _layout[index].copyWith(isActive: value);
    });
  }

  void _removeRow(int index) {
    setState(() => _layout.removeAt(index));
  }

  void _addSpacerRow() {
    setState(() {
      _layout.add(TicketLayoutItem(fieldKey: null, sortOrder: _layout.length));
    });
  }

  Future<void> _openAddExistingFieldDialog() async {
    final usedKeys =
        _layout.where((i) => !i.isSpacer).map((i) => i.fieldKey).toSet();
    final available =
        _allFields.where((f) => !usedKeys.contains(f.fieldKey)).toList();

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Eklenebilecek başka hazır alan yok.')),
      );
      return;
    }

    final selected = await showDialog<FieldDefinition>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Var Olan Alan Ekle'),
        children: available.map((f) {
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(context, f),
            child: Row(
              children: [
                Icon(f.isSystem ? Icons.lock_outline : Icons.edit_outlined,
                    size: 18),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(
                        '${displayFieldLabel(f.label, f.labelUppercase)}  (${f.type.label})')),
                if (!f.isSystem)
                  IconButton(
                    icon: const Icon(Icons.delete_outline,
                        size: 18, color: Colors.red),
                    tooltip: 'Bu özel alanı havuzdan tamamen sil',
                    onPressed: () async {
                      Navigator.pop(context);
                      await _db.deleteCustomFieldDefinition(f.fieldKey);
                      await _load();
                    },
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );

    if (selected != null) {
      setState(() {
        _layout.add(TicketLayoutItem(
            fieldKey: selected.fieldKey, sortOrder: _layout.length));
      });
    }
  }

  Future<void> _openCreateCustomFieldDialog() async {
    final labelCtrl = TextEditingController();
    var selectedType = FieldValueType.text;
    var labelUppercase = true;
    var valueUppercase = true;

    const compactPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

    // AlertDialog yerine bottom sheet kullanılıyor: klavye açıldığında
    // AlertDialog ekranın ortasında sıkışıp içeriği daraltıyordu; bottom
    // sheet ise `isScrollControlled` ile klavyenin TAM ÜSTÜNE oturur ve
    // gerektiğinde kendi içinde kayar — küçük ekranlarda çok daha
    // kullanışlı.
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          // Klavye açıldığında içerik klavyenin üstünde kalsın diye.
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.grey[350],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Text(
                    'Yeni Özel Alan Oluştur',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: labelCtrl,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      labelText: 'Alan Adı (örn. Giriş Tarih)',
                      border: OutlineInputBorder(),
                      isDense: true,
                      contentPadding: compactPadding,
                    ),
                    // "characters" yerine "words" kullanılıyor ki kullanıcı
                    // "Giriş Tarih" gibi sadece ilk harfleri büyük bir
                    // etiketi de rahatça yazabilsin.
                    textCapitalization: TextCapitalization.words,
                    autofocus: true,
                    onChanged: (_) => setSheetState(() {}),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<FieldValueType>(
                    initialValue: selectedType,
                    isExpanded: true,
                    style: const TextStyle(fontSize: 14, color: Colors.black),
                    decoration: const InputDecoration(
                      labelText: 'Veri Tipi',
                      border: OutlineInputBorder(),
                      isDense: true,
                      contentPadding: compactPadding,
                    ),
                    items: FieldValueType.values
                        .map((t) => DropdownMenuItem(
                              value: t,
                              child: Text(t.label,
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) =>
                        setSheetState(() => selectedType = v ?? selectedType),
                  ),
                  const SizedBox(height: 2),
                  _CompactToggleRow(
                    label: 'Etiket BÜYÜK HARF',
                    value: labelUppercase,
                    example: displayFieldLabel(
                      labelCtrl.text.trim().isEmpty
                          ? 'Giriş Tarih'
                          : labelCtrl.text.trim(),
                      labelUppercase,
                    ),
                    onChanged: (v) => setSheetState(() => labelUppercase = v),
                  ),
                  if (selectedType == FieldValueType.text)
                    _CompactToggleRow(
                      label: 'Girecek yazı fişte BÜYÜK HARF olsun',
                      value: valueUppercase,
                      example: displayFieldLabel(
                          'İstanbul\'dan geldi', valueUppercase),
                      onChanged: (v) => setSheetState(() => valueUppercase = v),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Vazgeç'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: labelCtrl.text.trim().isEmpty
                              ? null
                              : () => Navigator.pop(context, true),
                          child: const Text('Oluştur ve Ekle'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (created == true && labelCtrl.text.trim().isNotEmpty) {
      final newField = await _db.addCustomFieldDefinition(
        label: labelCtrl.text.trim(),
        valueType: selectedType.dbValue,
        labelUppercase: labelUppercase,
        valueUppercase: valueUppercase,
      );
      setState(() {
        _allFields.add(newField);
        _layout.add(TicketLayoutItem(
            fieldKey: newField.fieldKey, sortOrder: _layout.length));
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      // Görüntülenen sıraya göre sortOrder'ları yeniden hesapla.
      final reordered = [
        for (var i = 0; i < _layout.length; i++)
          _layout[i].copyWith(sortOrder: i),
      ];
      await _db.replaceLayout(
        companyProfileId: widget.company.id!,
        items: reordered,
      );
      if (mounted) {
        await context.read<AppDataProvider>().reload();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Fiş düzeni kaydedildi.')),
        );
        Navigator.pop(context);
      }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Fiş Düzeni — ${widget.company.profileName}'),
        actions: [
          IconButton(
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            tooltip: 'Kaydet',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Bu düzen sadece "${widget.company.profileName}" şirketi için geçerlidir. '
                      'Satırları sürükleyerek sırala, anahtarla aç/kapat yap.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Colors.grey[600]),
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: _layout.length,
                    onReorder: _onReorder,
                    itemBuilder: (context, index) {
                      final item = _layout[index];
                      final isCustom = _isCustom(item.fieldKey);
                      return Card(
                        key: ValueKey(
                            'layout_row_$index-${item.fieldKey}-${item.hashCode}'),
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          leading: ReorderableDragStartListener(
                            index: index,
                            child: const Icon(Icons.drag_handle),
                          ),
                          title: Text(
                            _labelFor(item.fieldKey),
                            style: TextStyle(
                              fontStyle: item.isSpacer
                                  ? FontStyle.italic
                                  : FontStyle.normal,
                              color: item.isSpacer ? Colors.grey[600] : null,
                            ),
                          ),
                          subtitle: isCustom ? const Text('Özel alan') : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!item.isSpacer)
                                Switch(
                                  value: item.isActive,
                                  onChanged: (v) => _toggleActive(index, v),
                                ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                tooltip: 'Satırı Kaldır',
                                onPressed: () => _removeRow(index),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openAddExistingFieldDialog,
                  icon: const Icon(Icons.playlist_add, size: 18),
                  label: const Text('Hazır Alan'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openCreateCustomFieldDialog,
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  label: const Text('Özel Alan'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _addSpacerRow,
                  icon: const Icon(Icons.space_bar, size: 18),
                  label: const Text('Boş Satır'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tek satırlık, minimal bir açma/kapama satırı — `SwitchListTile`'ın
/// başlık+altyazı ile kapladığı fazladan yüksekliği kısaltmak için
/// özel olarak kullanılıyor (özellikle bottom sheet'in klavyeyle
/// birlikte az yer kaldığı durumlarda önemli).
///
/// [example] verilirse, anahtarın o an ne yaptığını GÖRÜNÜR kılmak için
/// altında küçük gri bir "Örnek: ..." satırı gösterilir — anahtarın
/// kendisi hiçbir görsel değişiklik yaratmadığı için (etkisi ancak
/// sonradan fiş basılınca ortaya çıkıyor), kullanıcı "tıklayınca bir şey
/// olmuyor" diye kafası karışmasın diye eklendi.
class _CompactToggleRow extends StatelessWidget {
  final String label;
  final bool value;
  final String? example;
  final ValueChanged<bool> onChanged;

  const _CompactToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.example,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label, style: const TextStyle(fontSize: 13)),
                ),
                Transform.scale(
                  scale: 0.8,
                  child: Switch(value: value, onChanged: onChanged),
                ),
              ],
            ),
            if (example != null && example!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'Örnek: $example',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey[600],
                      fontStyle: FontStyle.italic),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
