# App Store listing

Texts for App Store Connect. Character limits are in brackets. Don't use other companies' trademarks (Word, Excel, VS Code, …) in the name, subtitle or keywords; Apple rejects them there.

## App information

| Field | Value |
|---|---|
| Name [30] | TheRightMac |
| Bundle ID | com.oguzkaragoz.therightmac |
| SKU | therightmac-mac |
| Primary language | Turkish |
| Category | Utilities (secondary: Developer Tools) |
| Content rights | Contains no third-party content |
| Age rating | 4+ (answer "None" to everything) |
| Price | Free (or your choice) |
| Privacy policy URL | https://github.com/Tetracon05/TheRightMac/blob/main/PRIVACY.md |
| Support URL | https://github.com/Tetracon05/TheRightMac/issues |
| App Privacy | Data Not Collected |
| Encryption | No (already declared in Info.plist) |
| Copyright | 2026 Oguz Karagoz |

## Türkçe

**Alt başlık [30]:** Finder için sağ tık menüsü

**Tanıtım metni [170]:** Finder'da sağ tıklayın, yeni belge oluşturun, Terminal'i o klasörde açın, yolu kopyalayın. Menüde ne olacağına siz karar verin.

**Anahtar kelimeler [100]:** finder,sağ tık,menü,yeni dosya,terminal,yol kopyala,kes yapıştır,belge,şablon,geliştirici

**Açıklama [4000]:**

TheRightMac, Finder'ın sağ tık menüsüne eksik olan kısayolları ekler.

YENİ BELGE
Bulunduğunuz klasörde tek tıkla boş belge oluşturun: .docx, .xlsx, .pptx, .txt, .md, .rtf ve boş dosya. İsterseniz .py, .sh, .js, .ts, .html, .css, .json, .yaml, .csv, .swift, .ipynb, .tex ve .gitignore da ekleyebilirsiniz. Panodaki görseli ya da metni doğrudan dosya olarak kaydedebilirsiniz.

UYGULAMADA AÇ
Klasörü Terminal'de ya da iTerm'de açın; dosyaları ve klasörleri yüklü kod düzenleyicinizde açın. Yalnızca Mac'inizde yüklü olan uygulamalar menüde görünür.

KOPYALA
Yolu, adı, Terminal'e hazır tırnaklı yolu, dosya URL'sini ya da SHA-256 özetini panoya kopyalayın.

KES VE TAŞI
Dosyaları Kes ile işaretleyin, başka bir klasörde Buraya Yapıştır ile taşıyın.

DOSYA İŞLEMLERİ
Sembolik bağ oluşturun, betikleri çalıştırılabilir yapın.

MENÜ SİZİN
Ayarlar penceresinde her öğeyi gösterin ya da gizleyin, sürükleyerek sıralayın, alt menülere gruplayın, simgeleri açıp kapatın. Arayüz Türkçe ve İngilizcedir.

GİZLİLİK
Veri toplanmaz, internete bağlanılmaz. Hiçbir dosyanın üzerine yazılmaz; aynı adda dosya varsa "Adsız Belge 2" gibi yeni bir ad seçilir.

Kurulumdan sonra Sistem Ayarları ▸ Genel ▸ Oturum Açma Öğeleri ve Uzantılar ▸ Dosya Sağlayıcıları / Finder bölümünden TheRightMac uzantısını açın. İlk dosya işleminde, çalışmasına izin vereceğiniz klasörü (örneğin ev klasörünüzü) bir kez seçersiniz.

## English

**Subtitle [30]:** Right-click menu for Finder

**Promotional text [170]:** Right-click in Finder to create new documents, open Terminal in that folder, or copy a path. You decide what's in the menu.

**Keywords [100]:** finder,right click,context menu,new file,terminal,copy path,cut paste,template,developer

**Description [4000]:**

TheRightMac adds the shortcuts Finder's right-click menu is missing.

NEW DOCUMENT
Create a blank document in the current folder with one click: .docx, .xlsx, .pptx, .txt, .md, .rtf and empty files. Optionally add .py, .sh, .js, .ts, .html, .css, .json, .yaml, .csv, .swift, .ipynb, .tex and .gitignore. Save the image or text on your clipboard straight to a file.

OPEN IN
Open a folder in Terminal or iTerm; open files and folders in your installed code editor. Only apps installed on your Mac appear in the menu.

COPY
Copy the path, name, a Terminal-ready quoted path, the file URL or the SHA-256 checksum.

CUT AND MOVE
Mark files with Cut, then move them with Paste Here in another folder.

FILE ACTIONS
Make symbolic links and make scripts executable.

YOUR MENU
In the settings window, show or hide each item, drag to reorder, group items into submenus, and turn icons on or off. The interface is in English and Turkish.

PRIVACY
No data is collected and nothing connects to the internet. Nothing is ever overwritten; if a file with the same name exists, a new name like "Untitled Document 2" is chosen.

After installing, turn on the TheRightMac extension in System Settings ▸ General ▸ Login Items & Extensions ▸ File Providers / Finder. On the first file action, you choose once which folder it may work in (for example your home folder).

## Review notes (App Review Information ▸ Notes)

TheRightMac is a Finder Sync extension. To test: open the app once, enable the extension in System Settings ▸ General ▸ Login Items & Extensions (Finder extensions), then right-click inside any Finder window. The extension is sandboxed and cannot access files itself; file actions are performed by the embedded helper "TheRightMac Helper" (Contents/Library/LoginItems), which asks the user once for a folder via an open panel and keeps a security-scoped bookmark. No account or network access is required.
