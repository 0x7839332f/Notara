<div align="center">

<img src="assets/icon.png" width="112" alt="Notara ikonu">

# Notara

**Windows için küçük ve şık bir hızlı not uygulaması.**<br>
Nerede olursan ol <kbd>Ctrl</kbd>+<kbd>Enter</kbd>'a bas, notunu yaz, işine dön.

[![Son sürüm](https://img.shields.io/github/v/release/0x7839332f/Notara?style=flat-square&color=F6C177&label=s%C3%BCr%C3%BCm)](https://github.com/0x7839332f/Notara/releases/latest)
[![Lisans: MIT](https://img.shields.io/badge/lisans-MIT-8AB4F8?style=flat-square)](LICENSE)
![Windows 10 / 11](https://img.shields.io/badge/Windows-10%20%7C%2011-C4A7E7?style=flat-square)
![English · Türkçe](https://img.shields.io/badge/dil-English%20%C2%B7%20T%C3%BCrk%C3%A7e-9CCFD8?style=flat-square)

[English](README.md) · **Türkçe**

<img src="assets/screenshots/quick-note-tr.png" width="640" alt="Masaüstünün üstünde açılan hızlı not kutusu">

</div>

---

## Neden Notara?

Çoğu not uygulamasında tek kelime yazabilmek için önce uygulamayı açman, doğru yeri bulman ve birkaç yere tıklaman gerekir. Notara ise yoluna çıkmaz. Tek bir kısayol küçük bir kutu açar, <kbd>Enter</kbd> notu kaydeder ve kutu kaybolur. Notlarını düzenlemek istediğinde kategoriler, arama ve düzenleme içeren bir pencere var. Hepsi koyu, hafif şeffaf, yuvarlak köşeli bir tasarımda ve yumuşak animasyonlarla.

<div align="center">
<img src="assets/screenshots/notes-tr.png" width="820" alt="Kategoriler ve notlarla Notara not penceresi">
</div>

## Özellikler

- **Her yerden hızlı not.** <kbd>Ctrl</kbd>+<kbd>Enter</kbd> (ya da <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd>) ne yapıyor olursan ol üstte küçük bir kutu açar.
- **Kategoriler.** Oluştur, adını değiştir, rengini değiştir, sil. Hızlı kutuda <kbd>Tab</kbd> ile kategori seçebilirsin.
- **Düzenle, sil, ara.** Notu düzenlemek için çift tıkla. Silinen not ya da kategori geri alınabilir.
- **Türkçe ve İngilizce.** Varsayılan olarak Windows'un dilini kullanır, tek tıkla değiştirebilirsin. Yeni bir dil eklemek için tek bir JSON dosyası yeterli.
- **Kendini günceller.** Yeni sürüm çıktığında *Güncelle* düğmesi belirir. Tek tıkla indirir, doğrular ve yeniden başlar.
- **Windows ile başlar.** Tepside sessizce bekler, oturum açtığında notlarını gösterir.
- **Hafif ve gizli.** Hesap yok, bulut yok, veri toplama yok. Notların bilgisayarındaki düz bir JSON dosyasında durur.
- **Ekstra kurulum gerektirmez.** Windows 10 ve 11 ile zaten gelen PowerShell ve .NET ile çalışır.

## Kurulum

**PowerShell**'i aç ve şunu yapıştır:

```powershell
irm https://raw.githubusercontent.com/0x7839332f/Notara/main/install.ps1 | iex
```

Kurulum betiği son sürümü indirir, SHA-256 doğrulamasını yapar ve Notara'yı `%LOCALAPPDATA%\Programs\Notara` klasörüne kurar. Başlat menüsüne ve başlangıca ekler. Yönetici izni gerekmez.

<details>
<summary><b>Elle kurmak mı istiyorsun?</b></summary>

1. [Son sürümden](https://github.com/0x7839332f/Notara/releases/latest) `notara-x.y.z.zip` dosyasını indir ve klasöre çıkar.
2. `install.ps1` dosyasına sağ tıklayıp **PowerShell ile çalıştır**'ı seç ya da şunu çalıştır:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\install.ps1
   ```
   Windows ile açılmasını istemiyorsan sonuna `-NoStartup` ekle.

</details>

## Kullanım

| Nerede | Kısayol | Ne yapar |
|---|---|---|
| Her yerde | <kbd>Ctrl</kbd>+<kbd>Enter</kbd> · <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd> | Hızlı not kutusunu açar |
| Hızlı kutu | <kbd>Enter</kbd> ya da <kbd>Ctrl</kbd>+<kbd>Enter</kbd> | Notu kaydeder |
| Hızlı kutu | <kbd>Shift</kbd>+<kbd>Enter</kbd> | Yeni satır |
| Hızlı kutu | <kbd>Tab</kbd> / <kbd>Shift</kbd>+<kbd>Tab</kbd> | Kategoriyi değiştirir |
| Hızlı kutu | <kbd>Esc</kbd> | Kapatır (taslak silinmez) |
| Not penceresi | <kbd>Ctrl</kbd>+<kbd>N</kbd> | Yeni not |
| Not penceresi | <kbd>Ctrl</kbd>+<kbd>F</kbd> | Arama |
| Not penceresi | Nota çift tıkla | Düzenler |
| Not penceresi | <kbd>Esc</kbd> | Tepsiye gizler |

Not penceresini açmak için tepsi ikonuna tıkla ya da Başlat menüsünde **Notara** yaz. Güncellemeleri denetlemek, dili değiştirmek ya da çıkmak için tepsi ikonuna sağ tıkla.

> **Bilgin olsun:** Notara çalışırken <kbd>Ctrl</kbd>+<kbd>Enter</kbd> her yerde ona ait olur. Başka bir uygulamada bu kısayola ihtiyacın varsa <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd> kullan ya da tepsiden Notara'dan çık.

## Güncellemeler

Notara açıldıktan birkaç saniye sonra, sonra da 6 saatte bir GitHub'da yeni sürüm olup olmadığına bakar. Yeni sürüm varsa not penceresinde ve tepsi menüsünde **Güncelle** düğmesi belirir. Güncelleme şöyle çalışır:

1. Sürüm paketini ve `.sha256` doğrulama dosyasını yalnızca bu deponun Releases sayfasından indirir.
2. Doğrulama tutmazsa devam etmez.
3. Program dosyalarını değiştirip yeniden başlar. Notlarına asla dokunulmaz.

## Verilerin

| Ne | Nerede |
|---|---|
| Notlar, kategoriler, ayarlar | `%APPDATA%\Notara\notes.json` |
| Program dosyaları | `%LOCALAPPDATA%\Programs\Notara` |
| Hata kaydı (sadece bir sorun olursa) | `%APPDATA%\Notara\error.log` |

`notes.json` düz ve okunabilir bir JSON dosyası. Yedekleyebilir, eşitleyebilir ya da başka bir bilgisayara taşıyabilirsin.

## Kaldırma

```powershell
powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\Programs\Notara\uninstall.ps1"
```

Notların `%APPDATA%\Notara` içinde kalır. Onları da silmek için sonuna `-RemoveData` ekle.

## Sık sorulanlar

<details>
<summary><b>Neden PowerShell ile yazıldı?</b></summary>

Böylece bilgisayarında zaten olanların dışında hiçbir şeye ihtiyaç duymuyor ve herkes ne yaptığını satır satır okuyabiliyor. Güvenmen gereken derlenmiş bir dosya yok. Pencereler gerçek WPF ile çiziliyor (birçok Windows uygulamasının kullandığı arayüz altyapısı); PowerShell sadece parçaları birbirine bağlıyor.
</details>

<details>
<summary><b>Kısayol çalışmıyor.</b></summary>

Başka bir uygulama o kısayolu kullanıyor olabilir. Bu durumda Notara tepsiden bir uyarı gösterir. <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>N</kbd> ve tepsi ikonu her zaman çalışır. Ayrıca tam ekran (exclusive) modda çalışan oyunlar kutuyu gizleyebilir; oyunu kenarlıksız ya da pencereli modda çalıştır.
</details>

<details>
<summary><b>Kendi dilimi ekleyebilir miyim?</b></summary>

Tabii! `locales/en.json` dosyasını `locales/<kod>.json` olarak kopyala (örneğin `de.json`), değerleri çevir ve bir pull request aç. Dil menüsünde kendiliğinden görünür.
</details>

## Katkı

Issue ve pull request'lere açığız. Uygulamanın tamamı tek bir dosyada: [`Notara.ps1`](Notara.ps1). Gerçek notlarına dokunmadan bir değişikliği denemek için ayrı bir veri klasörüyle çalıştır:

```powershell
powershell -STA -ExecutionPolicy Bypass -File .\Notara.ps1 -DataDir "$env:TEMP\notara-dev"
```

<details>
<summary><b>Yeni sürüm yayınlama (geliştiriciler için)</b></summary>

1. `Notara.ps1` içindeki `$AppVersion` değerini artır ve commit'le.
2. `.\tools\release.ps1 -Notes "Neler değişti"` komutunu çalıştır.

Betik `dist\notara-<sürüm>.zip` ve `.sha256` dosyalarını oluşturur, push'lar ve GitHub sürümünü yayınlar. Herkesin Notara'sı bunu kendiliğinden fark eder. `tools\build-icon.ps1` ikonu koddan yeniden çizer.
</details>

## Lisans

[MIT](LICENSE) © 2026 [0x7839332f](https://github.com/0x7839332f)
