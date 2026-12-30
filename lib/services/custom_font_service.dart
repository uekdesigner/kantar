import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Proje içindeki `assets/fonts/` klasörüne atılan font dosyalarını
/// (.ttf / .otf) OTOMATİK olarak tarayıp uygulamaya "font ailesi" olarak
/// sunan servis.
///
/// Nasıl çalışır:
/// - `pubspec.yaml` içinde `assets:` altına `- assets/fonts/` eklenmiş
///   olmalı (bkz. proje kökündeki pubspec.yaml). Bu satır sayesinde o
///   klasöre attığın HER dosya, kod değiştirmeden uygulamaya gömülür.
/// - Uygulama açılışta Flutter'ın kendi ürettiği `AssetManifest.json`
///   dosyasını okur ve `assets/fonts/` altındaki tüm .ttf/.otf dosyalarını
///   bulur. Her dosyanın adı (uzantısız) bir "font ailesi" olarak Şirket
///   Düzenle ekranındaki açılır listede görünür.
/// - Yani yeni bir font eklemek için TEK YAPMAN GEREKEN: .ttf dosyasını
///   `assets/fonts/` klasörüne atmak (uygulamayı yeniden derlemen gerekir,
///   çünkü Flutter varlıkları derleme zamanında pakete gömer).
///
/// KALIN (BOLD) DESTEĞİ:
/// Bir fontun kalın halini de kullanmak istiyorsan, aynı klasöre
/// `<FontAdı>-Bold.ttf` (örn. "Montserrat.ttf" + "Montserrat-Bold.ttf")
/// adıyla ikinci bir dosya ekle; "Kalın (Bold)" anahtarı açıldığında bu
/// dosya otomatik kullanılır. Bulunamazsa normal ağırlık kullanılmaya
/// devam eder (fiş basılmaya devam eder, sadece kalınlaşmaz).
class CustomFontService {
  CustomFontService._();

  static const String fontsAssetDir = 'assets/fonts/';
  static const List<String> _supportedExtensions = ['.ttf', '.otf'];

  static List<String>? _cachedFamilies;
  static Map<String, String>? _cachedFamilyToPath;
  static final Set<String> _registeredInApp = {};

  /// `assets/fonts/` klasöründe bulunan tüm font ailelerinin adını
  /// (alfabetik sırayla) döner. Klasör boşsa boş liste döner.
  static Future<List<String>> loadAvailableFontFamilies() async {
    await _ensureScanned();
    return _cachedFamilies!;
  }

  /// Verilen font ailesinin (regular ya da bold) ham byte verisini döner.
  /// Aile hiç bulunamazsa `null` döner — bu durumda çağıran taraf
  /// (PdfService) yerleşik bir yedek fonta düşer.
  static Future<ByteData?> loadFontBytes(String family,
      {bool bold = false}) async {
    await _ensureScanned();
    final map = _cachedFamilyToPath!;
    if (bold) {
      final boldPath =
          map['$family-Bold'] ?? map['${family}Bold'] ?? map['$family Bold'];
      if (boldPath != null) return rootBundle.load(boldPath);
    }
    final path = map[family];
    if (path == null) return null;
    return rootBundle.load(path);
  }

  /// Bu fontu Flutter'ın kendi metin render motoruna kaydeder — uygulama
  /// İÇİNDE (PDF değil) bu fontla yazı göstermek istenirse kullanılır
  /// (örn. ileride canlı önizleme eklenirse). Aynı aile birden fazla kez
  /// yüklenmeye çalışılmaz.
  static Future<void> ensureRegisteredForApp(String family) async {
    await _ensureScanned();
    if (_registeredInApp.contains(family)) return;
    final path = _cachedFamilyToPath![family];
    if (path == null) return;
    final loader = FontLoader(family)..addFont(rootBundle.load(path));
    await loader.load();
    _registeredInApp.add(family);
  }

  static Future<void> _ensureScanned() async {
    if (_cachedFamilies != null) return;
    final families = <String>[];
    final familyToPath = <String, String>{};
    try {
      final manifestJson = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> manifest =
          json.decode(manifestJson) as Map<String, dynamic>;
      final fontPaths = manifest.keys
          .where((k) =>
              k.startsWith(fontsAssetDir) &&
              _supportedExtensions.any((ext) => k.toLowerCase().endsWith(ext)))
          .toList()
        ..sort();

      for (final path in fontPaths) {
        final fileName = path.split('/').last;
        final dotIndex = fileName.lastIndexOf('.');
        final family =
            dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
        // "-Bold" / "Bold" ile biten dosyalar ayrı bir "aile" olarak
        // listeye eklenmez; sadece ilgili normal ailenin kalın varyantı
        // olarak kullanılır (bkz. loadFontBytes).
        if (family.endsWith('-Bold') || family.endsWith('Bold')) {
          familyToPath[family] = path; // yine de erişilebilir olsun
          continue;
        }
        families.add(family);
        familyToPath[family] = path;
      }
    } catch (_) {
      // AssetManifest okunamazsa (örn. klasör hiç yoksa) sessizce boş
      // liste döner; PdfService yerleşik yedek fonta düşer.
    }
    _cachedFamilies = families;
    _cachedFamilyToPath = familyToPath;
  }
}
