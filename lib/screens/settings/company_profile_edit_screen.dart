import 'package:flutter/material.dart';

import '../../database/database_helper.dart';
import '../../models/company_profile_model.dart';
import '../../models/style_enums.dart';
import '../../services/custom_font_service.dart';
import 'dart:io'; // Dosya okuma için gerekli
import 'package:flutter/services.dart'; // FontLoader için gerekli

/// Tek bir şirket profilinin oluşturulduğu/düzenlendiği ekran.
///
/// [existing] null ise YENİ profil oluşturulur; dolu ise o profil
/// düzenlenip güncellenir. Başlık artık tek bir serbest metin kutusu
/// ([headerText]) — kullanıcı şirket adını, adresini, telefonunu vb.
/// istediği satır sayısında yazabilir; "Ortalı" veya "Sağa Yaslı"
/// hizalamayı da burada seçer.
///
/// NOT: "Ayırıcı Çizgi Stili" (kesikli/düz/noktalı) artık burada değil,
/// ANA EKRANDAKİ sabit üst alandan seçiliyor — o yüzden bu ekranda
/// gösterilmiyor.
///
/// Font seçimi artık sabit bir Google Fonts listesi değil; proje
/// içindeki `assets/fonts/` klasörüne atılan dosyalardan DİNAMİK olarak
/// geliyor (bkz. [CustomFontService]).
class CompanyProfileEditScreen extends StatefulWidget {
  final CompanyProfile? existing;
  const CompanyProfileEditScreen({super.key, this.existing});

  @override
  State<CompanyProfileEditScreen> createState() =>
      _CompanyProfileEditScreenState();
}

class _CompanyProfileEditScreenState extends State<CompanyProfileEditScreen> {
  final _db = DatabaseHelper.instance;

  late final TextEditingController _profileNameCtrl;
  late final TextEditingController _headerTextCtrl;

  late HeaderAlignment _alignment;
  String _headerFont = '';
  late double _headerFontSize;
  late bool _headerBold;
  String _bodyFont = '';
  late double _bodyFontSize;
  late bool _bodyBold;
  late PdfPageSizeOption _pageSize;
  late bool _weightUnitUppercase;
  late double _marginLeftMm;
  late double _marginRightMm;
  late double _marginTopMm;
  late double _marginBottomMm;

  List<String> _availableFonts = [];
  bool _fontsLoading = true;

  bool _saving = false;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _profileNameCtrl = TextEditingController(text: e?.profileName ?? '');
    _headerTextCtrl = TextEditingController(
      text: e?.headerText ?? 'ŞİRKET ADI\nADRES\nTEL: 0000 000 00 00',
    );
    _alignment = HeaderAlignment.fromDb(e?.headerAlignment ?? 'center');
    _headerFont = e?.headerFontFamily ?? '';
    _headerFontSize = e?.headerFontSize ?? 14;
    _headerBold = e?.headerBold ?? true;
    _bodyFont = e?.bodyFontFamily ?? '';
    _bodyFontSize = e?.bodyFontSize ?? 11;
    _bodyBold = e?.bodyBold ?? true;
    _pageSize = PdfPageSizeOption.fromDb(e?.pdfPageSize ?? 'A4');
    _weightUnitUppercase = e?.weightUnitUppercase ?? true;
    _marginLeftMm = e?.marginLeftMm ?? 11.3;
    _marginRightMm = e?.marginRightMm ?? 11.3;
    _marginTopMm = e?.marginTopMm ?? 11.3;
    _marginBottomMm = e?.marginBottomMm ?? 11.3;
    _loadFonts();
  }

// ... (diğer kodların aynen kalıyor)

  Future<void> _loadFonts() async {
    final fonts = await CustomFontService.loadAvailableFontFamilies();
    if (!mounted) return;

    // --- FONT ÖNİZLEMESİ İÇİN DİNAMİK YÜKLEME KODU ---
    // Her bir font adını Flutter sistemine dinamik olarak kaydediyoruz
    for (String fontName in fonts) {
      try {
        final fontLoader = FontLoader(fontName);

        // assets/fonts/ klasöründeki font dosyasının yolunu buluyoruz
        // NOT: CustomFontService font dosyalarını nereden okuyorsa orayı hedeflemeliyiz.
        // Eğer cihazın yerel depolama alanındaysa (File), alttaki yorum satırını açabilirsin.

        // 1. Durum: Eğer fontlar assets içindeyse (pubspec.yaml tanımlıysa):
        fontLoader.addFont(rootBundle.load('assets/fonts/$fontName.ttf'));

        // 2. Durum: Eğer fontlar cihazın yerel klasöründeyse (Uygulama dizini vb.):
        // final file = File('/senin/font/dizinin/$fontName.ttf');
        // if (await file.exists()) {
        //   fontLoader.addFont(Uint8List.fromList(await file.readAsBytes()).then((b) => ByteData.view(b.buffer)));
        // }

        await fontLoader.load();
      } catch (e) {
        debugPrint('$fontName fontu sisteme yüklenirken hata oluştu: $e');
      }
    }
    // ------------------------------------------------

    setState(() {
      _availableFonts = fonts;
      _fontsLoading = false;

      if (_headerFont.isEmpty || !fonts.contains(_headerFont)) {
        _headerFont = fonts.isNotEmpty ? fonts.first : '';
      }
      if (_bodyFont.isEmpty || !fonts.contains(_bodyFont)) {
        _bodyFont = fonts.isNotEmpty ? fonts.first : '';
      }
    });
  }

  @override
  void dispose() {
    _profileNameCtrl.dispose();
    _headerTextCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _profileNameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Şirket adı (liste için) zorunludur.')),
      );
      return;
    }
    if (_headerTextCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Başlık metni boş olamaz.')),
      );
      return;
    }
    if (_headerFont.isEmpty || _bodyFont.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Hiç font bulunamadı. Önce "assets/fonts" klasörüne bir .ttf dosyası ekleyip uygulamayı yeniden başlatmalısın.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final profile = CompanyProfile(
        id: widget.existing?.id,
        profileName: name,
        headerText: _headerTextCtrl.text.trim(),
        headerAlignment: _alignment.dbValue,
        headerFontFamily: _headerFont,
        headerFontSize: _headerFontSize,
        headerBold: _headerBold,
        bodyFontFamily: _bodyFont,
        bodyFontSize: _bodyFontSize,
        bodyBold: _bodyBold,
        // Ayırıcı çizgi stili artık bu ekranda değişmiyor; düzenlenen bir
        // profilse mevcut değeri aynen korunur, yeni bir profilse
        // varsayılan olarak "kesikli" ile başlar (ana ekrandan istenildiği
        // zaman değiştirilebilir).
        dividerStyle:
            widget.existing?.dividerStyle ?? DividerStyle.dashed.dbValue,
        pdfPageSize: _pageSize.dbValue,
        weightUnitUppercase: _weightUnitUppercase,
        marginLeftMm: _marginLeftMm,
        marginRightMm: _marginRightMm,
        marginTopMm: _marginTopMm,
        marginBottomMm: _marginBottomMm,
        isActive: widget.existing?.isActive ?? false,
      );

      if (_isNew) {
        final newId = await _db.insertCompanyProfile(profile);
        // İlk profilse (uygulamada başka şirket yoksa) otomatik aktif yap.
        final all = await _db.getAllCompanyProfiles();
        if (all.length == 1) {
          await _db.setActiveCompanyProfile(newId);
        }
      } else {
        await _db.updateCompanyProfile(profile);
      }

      if (mounted) Navigator.pop(context, true);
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
        title: Text(_isNew ? 'Yeni Şirket Ekle' : 'Şirketi Düzenle'),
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SectionHeader('Profil Adı'),
          TextField(
            controller: _profileNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Örn: A Şirketi',
              helperText:
                  'Sadece uygulama içi listede görünür, fişin üzerine basılmaz.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          _SectionHeader('Fiş Başlık Metni'),
          TextField(
            controller: _headerTextCtrl,
            maxLines: 5,
            minLines: 3,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              helperText:
                  'Her satırı Enter ile ayır (şirket adı, adres, telefon, vb.)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<HeaderAlignment>(
            segments: HeaderAlignment.values
                .map((a) => ButtonSegment(value: a, label: Text(a.label)))
                .toList(),
            selected: {_alignment},
            onSelectionChanged: (s) => setState(() => _alignment = s.first),
          ),
          const SizedBox(height: 24),
          if (!_fontsLoading && _availableFonts.isEmpty) _NoFontsWarning(),
          _SectionHeader('Başlık Yazı Stili'),
          _FontDropdown(
            value: _headerFont.isEmpty ? null : _headerFont,
            availableFonts: _availableFonts,
            loading: _fontsLoading,
            onChanged: (v) => setState(() => _headerFont = v),
          ),
          _FontSizeSlider(
            label: 'Başlık Boyutu',
            value: _headerFontSize,
            onChanged: (v) => setState(() => _headerFontSize = v),
          ),
          SwitchListTile(
            title: const Text('Kalın (Bold)'),
            subtitle: const Text(
                'Aynı klasörde "<Font Adı>-Bold" dosyası varsa kullanılır.'),
            value: _headerBold,
            onChanged: (v) => setState(() => _headerBold = v),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 16),
          _SectionHeader('Gövde Yazı Stili (Plaka, Şoför vb. Tüm Satırlar)'),
          _FontDropdown(
            value: _bodyFont.isEmpty ? null : _bodyFont,
            availableFonts: _availableFonts,
            loading: _fontsLoading,
            onChanged: (v) => setState(() => _bodyFont = v),
          ),
          _FontSizeSlider(
            label: 'Gövde Boyutu',
            value: _bodyFontSize,
            onChanged: (v) => setState(() => _bodyFontSize = v),
          ),
          SwitchListTile(
            title: const Text('Kalın (Bold)'),
            subtitle: const Text(
                'Aynı klasörde "<Font Adı>-Bold" dosyası varsa kullanılır.'),
            value: _bodyBold,
            onChanged: (v) => setState(() => _bodyBold = v),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 24),
          _SectionHeader('Fiş Görünümü'),
          DropdownButtonFormField<PdfPageSizeOption>(
            initialValue: _pageSize,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'PDF Sayfa Boyutu', border: OutlineInputBorder()),
            items: PdfPageSizeOption.values
                .map((p) => DropdownMenuItem(
                    value: p,
                    child: Text(p.label, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) => setState(() => _pageSize = v ?? _pageSize),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('Ağırlık Birimi Büyük Harf'),
            subtitle: Text(
                _weightUnitUppercase ? 'Örnek: 19.070 KG' : 'Örnek: 19.070 kg'),
            value: _weightUnitUppercase,
            onChanged: (v) => setState(() => _weightUnitUppercase = v),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 24),
          _SectionHeader('Sayfa Kenar Boşlukları (mm)'),
          _MarginSlider(
            label: 'Sol',
            value: _marginLeftMm,
            onChanged: (v) => setState(() => _marginLeftMm = v),
          ),
          _MarginSlider(
            label: 'Sağ',
            value: _marginRightMm,
            onChanged: (v) => setState(() => _marginRightMm = v),
          ),
          _MarginSlider(
            label: 'Üst',
            value: _marginTopMm,
            onChanged: (v) => setState(() => _marginTopMm = v),
          ),
          _MarginSlider(
            label: 'Alt',
            value: _marginBottomMm,
            onChanged: (v) => setState(() => _marginBottomMm = v),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Text(text,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold)),
    );
  }
}

/// `assets/fonts/` klasöründe font bulunamadığında gösterilen uyarı.
class _NoFontsWarning extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.amber),
      ),
      child: const Row(
        children: [
          Icon(Icons.warning_amber_outlined, color: Colors.amber),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Hiç font bulunamadı. "assets/fonts" klasörüne bir veya daha fazla '
              '.ttf dosyası ekleyip pubspec.yaml içinde tanımladıktan sonra '
              'uygulamayı yeniden başlat.',
              style: TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _FontDropdown extends StatelessWidget {
  final String? value;
  final List<String> availableFonts;
  final bool loading;
  final ValueChanged<String> onChanged;

  const _FontDropdown({
    required this.value,
    required this.availableFonts,
    required this.loading,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(),
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: availableFonts.contains(value) ? value : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Font Ailesi',
        helperText: 'assets/fonts klasöründeki dosyalardan geliyor',
        border: OutlineInputBorder(),
      ),
      items: availableFonts.map((f) {
        // İkinci kodda olan canlı önizleme tasarım satırını buraya entegre ettik.
        // GoogleFonts yerine yerel klasörden yüklenen font ailesini (f) veriyoruz.
        final previewStyle = TextStyle(fontFamily: f, fontSize: 16);
        return DropdownMenuItem<String>(
          value: f,
          child: Row(
            children: [
              Text('123:/çıiğöşü', style: previewStyle),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  f,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: availableFonts.isEmpty
          ? null
          : (v) {
              if (v != null) onChanged(v);
            },
    );
  }
}

class _FontSizeSlider extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  const _FontSizeSlider(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
            width: 110, child: Text('$label: ${value.toStringAsFixed(0)}pt')),
        Expanded(
          child: Slider(
            min: 8,
            max: 22,
            divisions: 14,
            value: value.clamp(8, 22),
            label: value.toStringAsFixed(0),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// 0-40mm arası, 0.5mm hassasiyetle kenar boşluğu ayarlayan slider.
/// A4/A5 gibi standart kağıtlarda tipik kenar boşlukları bu aralıkta
/// kalır; kullanıcı yazıcısına/kağıdına göre serbestçe ayarlayabilir.
class _MarginSlider extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  const _MarginSlider(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
            width: 110, child: Text('$label: ${value.toStringAsFixed(1)}mm')),
        Expanded(
          child: Slider(
            min: 0,
            max: 40,
            divisions: 80,
            value: value.clamp(0, 40),
            label: '${value.toStringAsFixed(1)}mm',
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
