# CLAUDE.md

Garanti ve iade sürelerini takip eden iOS uygulaması. Fişi fotoğraflar, cihaz üzerinde okur, süre dolmadan yerel bildirimle hatırlatır. Sunucu, hesap, analiz yok; veriler SwiftData ile cihazda.

- **Adlar:** proje/target/scheme `Receiptly`; kullanıcıya görünen ad dile göre değişir — Türkçe **Saklafiş**, İngilizce **Covertill** (`InfoPlist.xcstrings`). Bundle ID `com.gayeugur.receiptly`; değiştirme.
- **Hedef:** iOS 26.5+, Xcode 26.6+, SwiftUI + SwiftData + Vision + VisionKit + TipKit. Harici paket yok.
- **Eşzamanlılık:** `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. Ana iş parçacığına bağlı olmaması gereken saf yardımcılar (`Format`, `ReceiptParser`, `ReceiptExport`) `nonisolated`; ağır OCR işi `@concurrent`.

## Derleme ve çalıştırma

```bash
xcodebuild -project Receiptly.xcodeproj -scheme Receiptly -destination 'generic/platform=iOS Simulator' build
```

Değişiklikten sonra build'in **uyarısız** geçtiğini kontrol et (`grep -E "error:|warning:"`). Test hedefi yok.

Simülatörde: `xcrun simctl install/launch <cihaz> com.gayeugur.receiptly`. Dil denemek için `-AppleLanguages "(en)" -AppleLocale en_US`. İpuçlarını sıfırlamak için (yalnızca DEBUG) `-resetTips`.

## Mimari (MVVM)

```
Receiptly/App/          ReceiptlyApp: bağımlılıkları bir kez kurar
Receiptly/Models/       Receipt (@Model), ReceiptKind (garanti/iade), DurationUnit, WarrantyStatus
Receiptly/ViewModels/   Liste, form, detay — SwiftUI import etmez
Receiptly/Views/        Ekranlar; Components/ ve Tips/ (TipKit)
Receiptly/Services/     ReceiptStore, VisionReceiptReader, ReceiptParser, WarrantyReminder, ReceiptExport, ForegroundNotifications
Receiptly/Utilities/    Format: tarih, tutar, süre biçimlendirme, arama anahtarı
Tools/                  render-app-icon.swift — ikonu kodla çizer
AppStore/               Mağaza metinleri (TR/EN), gizlilik politikası, ekran görüntüleri
```

- View'lar yalnızca çizer ve eylemi ViewModel'e iletir. SwiftData'ya, Vision'a, bildirimlere doğrudan erişmez.
- Servisler protokol arkasında: `ReceiptStoring`, `ReceiptReading`, `WarrantyReminding`. ViewModel'ler bunları init'te alır.
- SwiftUI'a özgü tipler (`PhotosPickerItem`, `Color`) ViewModel'e girmez; View dönüştürüp düz veri geçer.
- Model şeması değişince mevcut verileri koru: yeniden adlandırmada `@Attribute(originalName:)`, yeni alanlara varsayılan değer.

## Yerelleştirme

- Kaynak dil **Türkçe** (`developmentRegion = tr`), yedek dil İngilizce. Koddaki metinler Türkçe yazılır, İngilizcesi `Localizable.xcstrings`'e eklenir.
- `Text("...")` literal'leri kendiliğinden çevrilir. Değişken üzerinden geçen metinler (ViewModel, servis, `String` döndüren fonksiyon) **`String(localized:)`** ile yazılmalı, yoksa çevrilmez.
- Yeni metin eklediğinde katalogda hem `tr` hem `en` karşılığı olmalı. Türkçe karşılık eksikse iOS İngilizceye düşer.
- Sayılı metinler (`%lld gün`) İngilizcede `plural` varyasyonu ister; sayıyı içermeyen tekil/çoğul metinler için ayrı anahtar kullan (ör. `daysLeft.label.one/other`).
- Katalogdaki anahtarlar derleyicinin ürettiği `.stringsdata` dosyalarından çıkarılabilir; kullanılmayan anahtarları temizle.
- Varsayılan parametreli `Format` fonksiyonları `.map(Format.currency)` gibi referansla geçilemez; `.map { Format.currency($0) }` yaz.

## Fiş okuma (`ReceiptParser`)

- Vision sol ve sağ sütunu ayrı parçalar olarak döndürür; `rows(from:)` parçaları yüksekliğe göre gerçek satırlara birleştirir. Tüm kurallar bu satırlar üzerinde çalışır.
- Eğik fotoğraf: fişin eğimi uzun satırların `slope` değerinden (ağırlıklı medyan) bulunur ve satırlar buna göre hizalanır. Vision kısa parçalarda eğimi çoğu zaman tam 0 döndürür; bunlar hesaba katılmaz.
- Tutar biçimleri: `24.999,00`, `18.999, 00` (OCR boşluğu), `$1,099.00`, kuruşsuz yalnızca `TL`/`₺` ile (`1.250 TL`). Rakam arasındaki `O` sıfır, harf arasındaki `0` O sayılır.
- Toplam: öncelik `GENEL TOPLAM` > `ÖDENECEK` > `VERGİLER DAHİL` > `TOPLAM` > `TUTAR` > kart ödemesi; ara toplam, KDV, taksit, indirim satırları atlanır. Tutar etiketin alt satırında olabilir. Tek ürünlü fişte ürüne ödenen toplam yazılır; tek ürünün fiyatı okunamadıysa adı toplamla önerilir.
- Tarih: `TARİH`/`DATE` satırı önce; `gg.aa.yyyy`, `yyyy-aa-gg`, ABD `aa/gg/yyyy` (gün 12'yi aşıyorsa), `3 Şubat 2025`, `March 3, 2025`.
- Ürünler: isim ve fiyat aynı satırda, fiyat bir alt satırda ya da isim iki satıra bölünmüş olabilir; adres satırları (`looksLikeAddress`) isme karışmaz. 5+ haneli sayılar (barkod) atılır, model numaraları kalır.
- Karşılaştırmalarda `upper(_:)` kullan (Türkçe büyük harf + aksan katlama).
- Kural değiştirirken `ReceiptParser.swift`'i tek başına bir Mac betiğiyle derleyip ürettiğin örnek fiş görselleri üzerinde eski ve yeni sonucu karşılaştır; mevcut fişlerin bozulmadığını doğrula.

## Bilinen tuzaklar

- **Türkçe I/ı:** `"ARCELIK".lowercased()` Türkçe yerelde `"arcelık"` olur. Aramada daima `Format.searchKey` (POSIX katlama) kullan.
- **Belge tarayıcısı simülatörde çalışmaz** (`VNDocumentCameraViewController.isSupported == false`). Simülatörde "Fotoğraftan oku" yolunu kullan; örnek fişleri `xcrun simctl addmedia` ile ekle.
- **Ekran geçişleri:** bir sheet/fullScreenCover kapanmadan diğeri açılmaz. Sonraki ekranı `onDismiss` içinde aç (tarayıcı → form, ipucu → tarayıcı); sabit süreli bekleme kullanma.
- **Bildirimler:**
  - Uygulama her açılışta `refreshAll` ile tüm bildirimleri yeniden kurar (silinmiş kayıt artıkları, dil değişimi, 64 bildirim sınırı). En yakın 30 kayıt takip edilir.
  - Uzun sürelerde 30 gün, 90 günden kısa sürelerde 3 gün önce ve bitiş günü, saat 10:00.
  - Bildirimler `timeSensitive`; `Receiptly.entitlements` bu yetkiyi içerir.
  - Cihaz saatini ileri almak bildirimleri test etmez. Geçici olarak `UNTimeIntervalNotificationTrigger` ile birkaç saniyeye çekip dene, sonra geri al.
- **Geçici test/tanı kodu** (hızlı tetikleyici, bildirim listesi yazdırma, zorla açılan özellikler) doğrulamadan sonra mutlaka kaldırılır; projede bırakılmaz.

## Tasarım

- Vurgu rengi çelik mavisi (`AccentColor`), özet kartı ve ikon antrasit. Durum renkleri (yeşil/turuncu/kırmızı) yalnızca aciliyet için; normal kayıtlar nötr renkte.
- Açık ve koyu temada, Türkçe ve İngilizcede kontrol et.
- İkonu değiştirirsen `Tools/render-app-icon.swift`'i düzenleyip çalıştır; PNG'leri elle düzenleme:
  `swift Tools/render-app-icon.swift Receiptly/Assets.xcassets/AppIcon.appiconset`

## App Store

`AppStore/` altındaki metinler App Store Connect sınırlarına göre yazıldı (ad/alt başlık 30, tanıtım 170, anahtar kelime 100, açıklama 4000 karakter). Metin değiştirirsen sınırları yeniden say. Uygulama veri toplamadığı için gizlilik cevabı "Data Not Collected"; analiz, çökme raporu ya da iCloud eklenirse bu ve gizlilik politikası güncellenmeli.
