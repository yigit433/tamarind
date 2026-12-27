![Tamarind: geliştirici önbelleklerini, projeleri ve Docker'ı temizle, Mac'ini menü çubuğundan yönet](docs/banner.png)

[English](README.md) | **Türkçe**

# Tamarind

Geliştirici önbelleklerini, proje klasörlerini ve Docker kalıntılarını temizleyen bir macOS uygulaması. Hızlı sistem kontrolleri de var; anahtarlara menü çubuğundan da ulaşılır.

## Kurulum

[Son sürümden](https://github.com/yigit433/tamarind/releases/latest) zip dosyasını indir, aç ve Tamarind'i Uygulamalar klasörüne taşı. macOS 14 veya üstü gerekir; Apple silicon ve Intel Mac'lerde çalışır.

Tamarind, Apple'ın noter onayından geçmedi. İlk açılışta macOS uygulamayı engeller: Sistem Ayarları → Gizlilik ve Güvenlik bölümünde **Yine de Aç**'ı seç. Sonraki sürümler uygulamanın içinden kurulur.

## Kontroller

- **Anahtarlar:** karanlık mod, uyanık tut (süre seçilebilir), masaüstü ikonlarını gizle, sesi kapat
- **Hızlı modlar:** Sunum ve Odak
- **Araçlar:** ekran koruyucu, çöpü boşaltma ve Klavye Temizliği. Klavye Temizliği, Control + Esc 3 saniye basılı tutulana kadar klavyeyi ve trackpad'i kilitler; kilit 5 dakika sonra kendiliğinden de açılır.

Karanlık mod ve çöpü boşaltma Otomasyon, klavye temizliği Erişilebilirlik izni ister. İzinler ilk kullanımda sorulur.

## Temizlik

- **Önbellekler** (npm, Bun, Cargo, Go, Homebrew, Xcode ve diğerleri) kalıcı olarak silinir; araçlar onları yeniden oluşturur.
- **Projeler** (`node_modules`, `target`, `.next`, `dist`, `.venv`, `Pods`) Çöp Sepeti'ne taşınır ve yalnızca senin eklediğin klasörlerde aranır. Bir filtre, 90 gündür dokunulmayanları gösterir.
- **Docker** derleme önbelleği, kullanılmayan imajlar ve durmuş konteynerler yerel Docker üzerinden silinir. Volume'lara hiç dokunulmaz.

Boş alan seçtiğin sınırın altına inince bir bildirim ne kadar yer açılabileceğini söyler. Bunun için Tamarind'in açık olması gerekir; Ayarlar'dan girişte açılmasını sağlayabilirsin.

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

Bir kez, güncellemelerin doğrulandığı anahtarı oluştur, ekrana yazılan açık anahtarı `App/Config/Tamarind.xcconfig` dosyasına koy ve özel anahtarı yedekle:

```bash
generate_keys --account tamarind-updates
```

`generate_keys`, Sparkle'ın `bin` klasöründedir. Özel anahtar kaybolursa bir daha güncelleme yayınlanamaz.

Her sürümde `App/Config/Tamarind.xcconfig` içindeki iki sürüm numarasını da artır, sonra derle ve `build/release/SÜRÜM` klasörünü `vSÜRÜM` adlı GitHub sürümü olarak yayınla:

```bash
scripts/release.sh
```

Bu, Apple Development sertifikasıyla imzalar. Developer ID sertifikan ve kayıtlı bir noter profilin varsa `NOTARY_PROFILE=tamarind scripts/release.sh` noter onayını da alır.

## Lisans

[MIT](LICENSE)
