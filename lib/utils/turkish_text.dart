/// Türkçe karakterleri DOĞRU şekilde büyük harfe çeviren yardımcı
/// fonksiyon. Dart'ın yerleşik `String.toUpperCase()` metodu Türkçe'ye
/// özgü nokta farkını uygulamaz (örn. 'i' -> 'I' yapar, oysa Türkçe'de
/// 'İ' olmalı; 'ı' de yanlışlıkla 'I' değil kendi büyük hali kalmalı).
/// Bu yüzden hem PDF çıktısında hem uygulama içi etiket/değer
/// gösteriminde HER YERDE bu fonksiyon kullanılır, asla çıplak
/// `toUpperCase()` değil.
String turkishUpperCase(String input) {
  return input
      .replaceAll('i', 'İ')
      .replaceAll('ı', 'I')
      .replaceAll('ğ', 'Ğ')
      .replaceAll('ü', 'Ü')
      .replaceAll('ş', 'Ş')
      .replaceAll('ö', 'Ö')
      .replaceAll('ç', 'Ç')
      .toUpperCase();
}

/// Bir alan etiketini (örn. "Giriş Tarih"), o alan için tanımlı
/// `labelUppercase` ayarına göre gösterime hazırlar: true ise TAMAMEN
/// BÜYÜK HARF, false ise kullanıcının yazdığı şekliyle (örn. sadece ilk
/// harfleri büyük) olduğu gibi bırakılır.
String displayFieldLabel(String label, bool uppercase) =>
    uppercase ? turkishUpperCase(label) : label;
