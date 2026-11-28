# TheRightMac

Finder sağ tık menüsüne kısayollar ekleyen bir Finder Sync uzantısı.

**Menü öğeleri:** Burada Terminal Aç · VS Code'da Aç (yüklüyse) · Yeni Belge ▸ (Word, Excel, PowerPoint, txt, md, rtf, boş) · Yolu Kopyala

Bu öğeler hem klasörün boş alanına hem de seçili öğelere sağ tıklayınca görünür. Tek bir klasör seçiliyse işlem o klasörde, değilse açık olan pencerenin klasöründe yapılır.

## Ayarlar

**TheRightMac ▸ Ayarlar… (⌘,)** ya da uygulamadaki düğmeler iki sekmeli ayarlar penceresini açar.

**Genel:** Dil (Sistem Dili / Türkçe / English): uygulama ve Finder menüsü birlikte değişir. Finder uzantısının durumu ve sürüm de buradadır.

**Menü:**

- Kutuyu kaldırarak bir öğeyi gizle; **Kaldır** ile menüden tamamen çıkar (Ekle ile geri gelir).
- Öğeleri sürükleyerek ya da ↑/↓ düğmeleriyle sırala.
- **Ekle** menüsü, menüde olmayan tüm seçenekleri kategoriye göre listeler; ayrıca **Grup** (alt menü) ve **Ayırıcı** ekler. Grup adı ve simgesi değiştirilebilir; gruplar iç içe olamaz.
- **Menüde simgeleri göster** ile simgeleri aç/kapat. **Önizle** menünün Finder'daki hâlini gösterir.

Varsayılan menü: Terminal, VS Code, Yeni Belge (Word, Excel, PowerPoint, txt, md, rtf, boş), Yolu Kopyala. Aşağıdakiler varsayılan menüde yoktur, **Ekle** ile eklenir:

| Kategori | Seçenekler |
|---|---|
| Uygulamada Aç | iTerm, Cursor, Zed, Sublime Text, Metin Düzenleyici (uygulama yüklü değilse menüde görünmez) |
| Yeni Belge | .py ve .sh (çalıştırılabilir), .js, .ts, .html, .css, .json, .yaml, .csv, .swift, .ipynb, .tex, .gitignore, Panodan Dosya Oluştur (görsel → .png, metin → .txt) |
| Kopyala | Adı, Terminal için tırnaklı yol, Dosya URL'si, SHA-256 özeti |
| Dosya İşlemleri | Sembolik bağ oluştur, Çalıştırılabilir yap (chmod +x) |

Ayarlar, uygulama ile uzantının ortak App Group klasöründe (`~/Library/Group Containers/<TEAM>.local.therightmac/menu.json`) tutulur. Uzantı menüyü her açılışta bu dosyayı okur, yani değişiklikler Finder'ı yeniden başlatmadan yansır. Eylem kataloğu (`MenuAction.swift`), dil (`Localization.swift`), model ve menü kurucusu `Shared/` altında, iki hedefte de derlenir.

## Derleme ve kurulum

```bash
xcodegen generate
xcodebuild -project TheRightMac.xcodeproj -scheme TheRightMac -configuration Release -derivedDataPath build/dd build
pluginkit -r build/dd/Build/Products/Release/TheRightMac.app/Contents/PlugIns/FinderExtension.appex
rm -rf /Applications/TheRightMac.app && mv build/dd/Build/Products/Release/TheRightMac.app /Applications/
open /Applications/TheRightMac.app
pluginkit -e use -i com.oguzkaragoz.therightmac.FinderExtension
```

Derleme klasöründe kalan bir kopya da Finder'a kaydolursa menü öğeleri **iki kez** görünür. Bu yüzden uygulama kopyalanmaz, taşınır (`mv`) ve derleme kopyasının kaydı silinir (`pluginkit -r`). Yine de çift görünürse kayıtlı kopyaları `pluginkit -m -A -D -v -i com.oguzkaragoz.therightmac.FinderExtension` ile listeleyip /Applications dışındakileri `pluginkit -r <yol>` ile kaldırın ve `killall Finder` çalıştırın.

Menü görünmezse: Sistem Ayarları → Genel → Giriş Öğeleri ve Uzantılar → Dosya Sağlayıcı / Finder uzantıları bölümünden etkinleştir, ya da `killall Finder` çalıştır.

## Dağıtım (imzalı ve notarize)

İndirenlerin karantinayla uğraşmaması için uygulama **Developer ID** ile imzalanır ve Apple'a **notarize** ettirilir. Bunu `Tools/release.sh` yapar; GitHub Actions da aynı betiği çalıştırır.

**Bir kez hazırlık** (Apple Developer Program üyeliği onaylandıktan sonra):

1. Xcode → Settings → Accounts → ücretli takım → Manage Certificates → **+** → **Developer ID Application**.
2. Team ID: developer.apple.com → Account → Membership details.
3. Yerel notarize için account.apple.com'da uygulamaya özel parola oluşturup kaydet:
   ```bash
   xcrun notarytool store-credentials therightmac --apple-id <apple-id> --team-id <TEAM_ID>
   ```

**Yerelde sürüm çıkarma:**

```bash
TEAM_ID=<TEAM_ID> NOTARY_PROFILE=therightmac Tools/release.sh 1.2
```

Çıktı `dist/TheRightMac-1.2.zip` (+ `.sha256`). Notarize olmadan denemek için: `SIGN_IDENTITY="Apple Development" NOTARIZE=0`.

**GitHub Actions** (`.github/workflows/release.yml`, gizli değişkenler eklendikten sonra **Settings → Secrets and variables → Actions → Variables**'a `CI_RELEASE = true` ekleyince etkinleşir): `v1.2` gibi bir etiket gönderilince derler, imzalar, notarize eder ve GitHub Release'e yükler. Depoda **Settings → Environments → release** ortamını oluşturup yalnızca `v*` etiketlerine izin verin ve şu gizli değişkenleri ekleyin:

| Ad | İçerik |
|---|---|
| `APPLE_TEAM_ID` | Team ID |
| `MACOS_CERT_P12_BASE64` | Developer ID sertifikası: Anahtar Zinciri Erişimi'nden .p12 olarak dışa aktar, `base64 -i cert.p12 \| pbcopy` |
| `MACOS_CERT_PASSWORD` | .p12 parolası |
| `NOTARY_API_KEY_P8_BASE64` | App Store Connect → Users and Access → Integrations → API anahtarı (.p8), base64 |
| `NOTARY_API_KEY_ID` | Key ID |
| `NOTARY_API_ISSUER_ID` | Issuer ID |
| `SPARKLE_PRIVATE_KEY` | Güncelleme imza anahtarı (aşağıya bak) |

### Uygulama içi güncellemeler (GitHub sürümü)

GitHub sürümü güncellemeleri **Sparkle** ile alır: uygulama `https://github.com/Tetracon05/TheRightMac/releases/latest/download/appcast.xml` akışını denetler, yeni sürüm varsa indirir, imzasını doğrular ve kurar. Ayarlar ▸ Genel'de "Güncellemeleri otomatik denetle" ve "Şimdi Denetle", uygulama menüsünde "Güncellemeleri Denetle…" bulunur. App Store sürümünde Sparkle yoktur; güncellemeleri App Store yapar.

Her güncelleme zip'i bir **EdDSA anahtarıyla** imzalanır; uygulama yalnızca bu anahtarla imzalanmış güncellemeyi kurar. Genel anahtar `project.yml`'deki `SPARKLE_PUBLIC_KEY`'dedir, özel anahtar bu Mac'in anahtar zincirindedir. **Özel anahtarı kaybetmeyin**: kaybolursa mevcut kullanıcılara bir daha güncelleme gönderilemez. CI için dışa aktarıp gizli değişken yapın:

```bash
build/dd/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys -x sparkle_private_key
gh secret set SPARKLE_PRIVATE_KEY --env release < sparkle_private_key && rm sparkle_private_key
```

Not: Team ID değişirse ayar klasörü (`<TEAM_ID>.local.therightmac`) de değişir; o sürümle ilk açılışta menü düzeni varsayılana döner.

## Yeni öğe ekleme

- `Shared/MenuAction.swift` içindeki `MenuAction` enum'unun **sonuna** yeni bir durum ekle; `category`, `title` (`Loc.s("Türkçe", "English")` ile), `symbol`, gerekiyorsa `appBundleID` ya da `template` ver. İkili (zip tabanlı) biçimler için hazır dosyayı `FinderExtension/Templates/` içine koyup `resource:` ile adını ver.
- Eylemin işini `FinderExtension/FinderSync.swift` içindeki `handle(_:)` yap.
- Yeni eylem kendiliğinden menüye girmez, Ayarlar ▸ Ekle listesinde çıkar. Varsayılan düzende görünmesi isteniyorsa `MenuConfig.default` içine de koy.

## Notlar

- Finder Sync uzantıları sandbox içinde çalışmak zorunda. Sağ tık menüsünden seçilen klasörler sandbox açısından "kullanıcı seçimi" sayılmaz. Bu yüzden uzantı, klasörlere yazabilmek için `temporary-exception.files.absolute-path.read-write` yetkisiyle imzalanıyor. Kişisel kullanım için sorun değil, ama App Store bu yetkiyi kabul etmez.
- Masaüstü ve Belgeler gibi korumalı klasörlerde macOS ilk seferde erişim izni sorabilir.

## Uygulama simgesi

Simge Icon Composer biçiminde (`App/AppIcon.icon`): açık stilde açık zemin ve siyah çizim, koyu stilde koyu zemin ve beyaz çizim. Yuvarlatılmış kare maskesini ve gölgeyi macOS uygular. Hangi varyantın görüneceğini Sistem Ayarları → Görünüm → Simge ve widget stili belirler.

Yeniden üretmek için:

```bash
swift Tools/make_icon.swift App/AppIcon.icon
```
