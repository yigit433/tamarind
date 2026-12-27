![Tamarind: geliştirici önbelleklerini, projeleri ve Docker'ı temizle, Mac'ini menü çubuğundan yönet](docs/banner.png)

[English](README.md) | **Türkçe**

# Tamarind

Geliştirici önbelleklerini, proje klasörlerini ve Docker kalıntılarını temizleyen bir macOS uygulaması. Hızlı sistem kontrolleri de var; anahtarlara menü çubuğundan da ulaşılır.

Henüz indirilebilir, imzalı bir sürüm yok; [Geliştirme](#geliştirme) bölümündeki gibi kaynaktan derleyebilirsin.

## Kontroller

- **Anahtarlar:** karanlık mod, uyanık tut (süre seçilebilir), masaüstü ikonlarını gizle, sesi kapat
- **Hızlı modlar:** Sunum ve Odak
- **Araçlar:** ekran koruyucu, çöpü boşaltma ve Klavye Temizliği. Klavye Temizliği, Control + Esc 3 saniye basılı tutulana kadar klavyeyi ve trackpad'i kilitler; kilit 5 dakika sonra kendiliğinden de açılır.

Karanlık mod ve çöpü boşaltma Otomasyon, klavye temizliği Erişilebilirlik izni ister. İzinler ilk kullanımda sorulur.

## Temizlik

- **Önbellekler** (npm, Bun, Cargo, Go, Homebrew, Xcode ve diğerleri) kalıcı olarak silinir; araçlar onları yeniden oluşturur.
- **Projeler** (`node_modules`, `target`, `.next`, `dist`, `.venv`, `Pods`) Çöp Sepeti'ne taşınır ve yalnızca senin eklediğin klasörlerde aranır.
- **Docker** derleme önbelleği, kullanılmayan imajlar ve durmuş konteynerler yerel Docker üzerinden silinir. Volume'lara hiç dokunulmaz.

Her öğe hem plan yapılırken hem de temizlenmeden hemen önce güvenlik kurallarından geçer.
Yapılan temizlikler `~/Library/Application Support/Tamarind/history.jsonl` dosyasına kaydedilir.

## Geliştirme

macOS 14 ve Xcode 27 gerekir.

```bash
swift test
open App/Tamarind.xcodeproj
```

`swift run tamarind-scan --plan --projects ~/code` planı yalnızca gösterir, hiçbir şey silemez.
Temizliği güvenle denemek için, uygulamanın Debug derlemeleri `TAMARIND_HOME` ile verilen klasörü ev klasörün yerine kullanır.

## Sürüm yayınlama

Bir kez yapılacaklar:

1. **Developer ID Application** sertifikası oluştur.
2. `xcrun notarytool store-credentials tamarind` komutunu çalıştır.
3. Sparkle'ın `generate_keys` aracını çalıştır, açık anahtarı `App/Config/Tamarind.xcconfig` dosyasına yaz ve özel anahtarı yedekle.

Her sürümde `App/Config/Tamarind.xcconfig` içindeki iki sürüm numarasını da artır, sonra:

```bash
TEAM_ID=ABCDE12345 NOTARY_PROFILE=tamarind scripts/release.sh
```

## Lisans

[MIT](LICENSE)
