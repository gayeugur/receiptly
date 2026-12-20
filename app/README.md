# Covertill · Saklafiş

Fişini fotoğrafla, garanti ve iade sürelerini takip et, süre dolmadan hatırlatma al.
Uygulamanın adı dile göre değişir: Türkçede **Saklafiş**, İngilizcede **Covertill**. Proje adı Receiptly.

*An iOS app that reads receipts on-device and reminds you before warranty and return periods expire. Turkish and English.*

## Özellikler

- **Fiş okuma** — VisionKit belge tarayıcısı ya da galeriden fotoğraf. Mağaza, tarih, ürünler ve tutarlar cihaz üzerinde (Vision) okunur.
- **Birden fazla ürün** — fişteki her ürün ayrı kayıt olur; garantisi olmayanlar işaretten çıkarılabilir.
- **Garanti ve iade** — varsayılan 2 yıl (garanti belgesi zorunlu ürünlerde yasal alt sınır) ya da 14 gün (mesafeli satışta cayma süresi); gün/ay/yıl olarak süre veya doğrudan bitiş tarihi.
- **Hatırlatmalar** — uzun sürelerde 30 gün önce, kısa sürelerde 3 gün önce ve bitiş günü; zaman duyarlı yerel bildirimler.
- **Arama ve dışa aktarma** — ürün/mağazaya göre arama (Türkçe karakter duyarsız), tüm kayıtları CSV olarak dışa aktarma.
- **Gizlilik** — hesap yok, sunucu yok, analiz yok. Tüm veriler cihazda (SwiftData).
- **Türkçe ve İngilizce** — String Catalog ile yerelleştirme.

## Gereksinimler

- Xcode 26.6+
- iOS 26.5+

## Çalıştırma

```bash
git clone <repo-adresi>
cd Receiptly
open Receiptly.xcodeproj
```

Xcode'da **Receiptly** scheme'ini seçip çalıştır. Gerçek cihaza kurmak için *Signing & Capabilities* sekmesinden kendi geliştirici ekibini seç.

> Kamerayla belge tarama simülatörde çalışmaz; simülatörde "Fotoğraftan oku" yolunu kullan.

## Proje yapısı (MVVM)

```
Receiptly/
├── App/            Uygulama giriş noktası, bağımlılıkların kurulumu
├── Models/         SwiftData modeli (Receipt), garanti/iade türleri
├── ViewModels/     Liste, form ve detay ekranlarının mantığı
├── Views/          SwiftUI ekranları
│   ├── Components/ Tekrar kullanılan görünümler
│   └── Tips/       TipKit ipuçları
├── Services/       Veri deposu, fiş okuma, ayıklama kuralları, bildirimler, dışa aktarma
└── Utilities/      Tarih/tutar biçimlendirme
Tools/              Uygulama ikonunu üreten betik
AppStore/           Mağaza metinleri, gizlilik politikası, ekran görüntüleri
```

Servisler protokollerin arkasındadır (`ReceiptStoring`, `ReceiptReading`, `WarrantyReminding`), ViewModel'ler somut sınıflara bağımlı değildir.

## Uygulama ikonu

İkon kodla çizilir. Rengi ya da şekli değiştirdikten sonra proje kökünden:

```bash
swift Tools/render-app-icon.swift Receiptly/Assets.xcassets/AppIcon.appiconset
```

## Gizlilik

Uygulama veri toplamaz. Ayrıntılar: [AppStore/04-gizlilik-politikasi-TR.md](AppStore/04-gizlilik-politikasi-TR.md) · [AppStore/05-privacy-policy-EN.md](AppStore/05-privacy-policy-EN.md)
