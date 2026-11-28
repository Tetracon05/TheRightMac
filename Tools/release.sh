#!/usr/bin/env bash
# TheRightMac dağıtım derlemesi: derle → Developer ID ile imzala → notarize et → zımbala → zip + DMG.
#
# Kullanım:
#   TEAM_ID=ABCDE12345 NOTARY_PROFILE=therightmac Tools/release.sh 1.2
#
# Ortam değişkenleri:
#   TEAM_ID          (zorunlu) Apple Developer Team ID.
#   SIGN_IDENTITY    İmza kimliği. Varsayılan "Developer ID Application".
#                    Yerel deneme için "Apple Development" verip NOTARIZE=0 ile çalıştırılabilir.
#   NOTARIZE         1 (varsayılan) ya da 0. 0 ise notarize/zımbalama atlanır (dağıtıma uygun olmaz).
#   NOTARY_PROFILE   Yerel Mac: `xcrun notarytool store-credentials <ad>` ile kaydedilen profil adı.
#   NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID
#                    CI: App Store Connect API anahtarı (.p8 dosyası, Key ID, Issuer ID).
#   BUILD_NUMBER     CFBundleVersion. Varsayılan sürümün kendisi (Sparkle sürümleri bununla karşılaştırır).
#   SPARKLE_KEY_FILE Güncelleme imza anahtarı dosyası (CI). Yoksa anahtar zincirindeki anahtar kullanılır.
#   GITHUB_REPOSITORY  owner/repo; appcast'teki indirme adresi için. Varsayılan Tetracon05/TheRightMac.
#
# Çıktı: dist/TheRightMac-<sürüm>.dmg (ilk kurulum), .zip (Sparkle güncellemeleri), .sha256'lar ve appcast.xml
set -euo pipefail
cd "$(dirname "$0")/.."

die() { echo "hata: $*" >&2; exit 1; }

: "${TEAM_ID:?TEAM_ID gerekli (developer.apple.com → Account → Membership details)}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
NOTARIZE="${NOTARIZE:-1}"
VERSION="${1:-$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' project.yml | head -1)}"
VERSION="${VERSION#v}"
[[ -n "$VERSION" ]] || die "sürüm belirlenemedi; argüman olarak verin (ör. 1.2)"
BUILD_NUMBER="${BUILD_NUMBER:-$VERSION}"
REPO="${GITHUB_REPOSITORY:-Tetracon05/TheRightMac}"

# Notarize kimlik bilgileri
NOTARY_AUTH=()
if [[ "$NOTARIZE" == "1" ]]; then
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        NOTARY_AUTH=(--keychain-profile "$NOTARY_PROFILE")
    elif [[ -n "${NOTARY_KEY_PATH:-}" && -n "${NOTARY_KEY_ID:-}" && -n "${NOTARY_ISSUER_ID:-}" ]]; then
        NOTARY_AUTH=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
    else
        die "notarize için NOTARY_PROFILE ya da NOTARY_KEY_PATH/NOTARY_KEY_ID/NOTARY_ISSUER_ID verin (ya da NOTARIZE=0)"
    fi
fi

command -v xcodegen >/dev/null || die "xcodegen yok (brew install xcodegen)"
# Developer ID sertifikasının adında parantez içinde Team ID bulunur; Apple Development'ta bulunmaz.
if [[ "$SIGN_IDENTITY" == Developer\ ID* ]]; then
    security find-identity -v -p codesigning | grep -q "\"$SIGN_IDENTITY: .*($TEAM_ID)\"" \
        || die "anahtar zincirinde \"$SIGN_IDENTITY\" ($TEAM_ID) sertifikası yok"
else
    security find-identity -v -p codesigning | grep -q "\"$SIGN_IDENTITY" \
        || die "anahtar zincirinde \"$SIGN_IDENTITY\" sertifikası yok"
fi

# İmza kimliğinin parmak izi (Sparkle'ı ve DMG'yi imzalamak için). Developer ID'de yalnızca TEAM_ID'nin sertifikası.
id_pattern="\"$SIGN_IDENTITY"
[[ "$SIGN_IDENTITY" == Developer\ ID* ]] && id_pattern="\"$SIGN_IDENTITY: .*($TEAM_ID)\""
IDENTITY_HASH="$(security find-identity -v -p codesigning | grep "$id_pattern" | head -1 | awk '{print $2}')"
[[ -n "$IDENTITY_HASH" ]] || die "imza kimliği bulunamadı: $SIGN_IDENTITY"

DD="build/release"
APP="$DD/Build/Products/Release/TheRightMac.app"
APPEX="$APP/Contents/PlugIns/FinderExtension.appex"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
ZIP="dist/TheRightMac-$VERSION.zip"

# Derleme kopyası Finder'a kaydolursa sağ tık menüsü iki kez görünür; işimiz bitince kaydı sil.
cleanup() {
    if [[ -d "$APP" ]]; then
        pluginkit -r "$APPEX" 2>/dev/null || true
        "$LSREGISTER" -u "$APP" 2>/dev/null || true
    fi
    rm -rf "$DD"
}
trap cleanup EXIT

echo "==> TheRightMac $VERSION ($BUILD_NUMBER), takım $TEAM_ID, imza \"$SIGN_IDENTITY\""
xcodegen generate --quiet
rm -rf "$DD"
xcodebuild -project TheRightMac.xcodeproj -scheme TheRightMac -configuration Release \
    -derivedDataPath "$DD" \
    -destination "generic/platform=macOS" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    build | { command -v xcbeautify >/dev/null && xcbeautify || grep -E "error:|warning:|BUILD"; }
[[ -d "$APP" ]] || die "derleme başarısız"
pluginkit -r "$APPEX" 2>/dev/null || true

# Sparkle'ın yardımcı programları kendi imzalarıyla gelir; notarize ve sandbox'lı kurulum için
# hepsi bizim sertifikamızla, güçlendirilmiş çalışma ortamı ve zaman damgasıyla yeniden imzalanmalı.
SPK="$APP/Contents/Frameworks/Sparkle.framework"
if [[ -d "$SPK" ]]; then
    echo "==> Sparkle yeniden imzalanıyor"
    sign() { codesign -f -s "$IDENTITY_HASH" -o runtime --timestamp "$@"; }
    APP_ENTS="$DD/app.entitlements.plist"
    codesign -d --entitlements - --xml "$APP" > "$APP_ENTS" 2>/dev/null
    for item in "$SPK/Versions/B/XPCServices/Installer.xpc" \
                "$SPK/Versions/B/XPCServices/Downloader.xpc" \
                "$SPK/Versions/B/Autoupdate" \
                "$SPK/Versions/B/Updater.app"; do
        [[ -e "$item" ]] && sign --preserve-metadata=entitlements "$item"
    done
    sign "$SPK"
    sign --entitlements "$APP_ENTS" "$APP"
fi

# Hem Apple Silicon hem Intel Mac'lerde çalışmalı.
for bin in "$APP/Contents/MacOS/TheRightMac" "$APPEX/Contents/MacOS/FinderExtension"; do
    archs="$(lipo -archs "$bin")"
    [[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || die "evrensel değil ($archs): $bin"
done

echo "==> İmza denetimi"
codesign --verify --deep --strict --verbose=2 "$APP"
for target in "$APP" "$APPEX"; do
    ents="$(codesign -d --entitlements - --xml "$target" 2>/dev/null)"
    grep -q "$TEAM_ID.local.therightmac" <<<"$ents" || die "App Group kimliği $TEAM_ID ile başlamıyor: $target"
    if [[ "$SIGN_IDENTITY" == Developer\ ID* ]] && grep -q "get-task-allow" <<<"$ents"; then
        die "get-task-allow var; notarize reddeder: $target"
    fi
done

mkdir -p dist
DMG="dist/TheRightMac-$VERSION.dmg"
rm -f "$ZIP" "$ZIP.sha256" "$DMG" "$DMG.sha256" dist/appcast.xml

# Dosyayı Apple'a notarize için gönderir ve sonucu bekler.
# Yükleme/ağ hatasında set -e betiği sessizce bitirmesin diye çıktı gösterilir; bir kez yeniden dener.
notarize() {
    local file="$1" out="" status id attempt
    for attempt in 1 2; do
        if out="$(xcrun notarytool submit "$file" "${NOTARY_AUTH[@]}" --wait --output-format json 2>&1)"; then
            break
        fi
        echo "notarytool başarısız (deneme $attempt): $out" >&2
        [[ $attempt == 2 ]] && die "notarize gönderilemedi: $file"
        sleep 10
    done
    status="$(plutil -extract status raw - <<<"$out" 2>/dev/null || echo unknown)"
    id="$(plutil -extract id raw - <<<"$out" 2>/dev/null || echo "")"
    if [[ "$status" != "Accepted" ]]; then
        echo "$out" >&2
        [[ -n "$id" ]] && xcrun notarytool log "$id" "${NOTARY_AUTH[@]}" >&2 || true
        die "notarize başarısız ($status): $file"
    fi
}

if [[ "$NOTARIZE" == "1" ]]; then
    echo "==> Notarize: uygulama (birkaç dakika sürebilir)"
    ditto -c -k --keepParent "$APP" "$ZIP"
    notarize "$ZIP"
    rm -f "$ZIP"
    echo "==> Zımbalama: uygulama"
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    spctl --assess --type execute --verbose=2 "$APP"
else
    echo "==> NOTARIZE=0: notarize atlandı (bu dosyalar başka Mac'lerde karantinaya takılır)"
fi

# Güncellemeler (Sparkle) zip'i kullanır.
ditto -c -k --keepParent "$APP" "$ZIP"
(cd dist && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")

# İlk kurulum için DMG: arka planlı, uygulama ve Uygulamalar kısayolu yan yana (sürükle-bırak).
# Pencere düzeni Tools/dmg/settings.py'de; dmgbuild Finder'ı kullanmadan yazar (CI'da da çalışır).
echo "==> DMG"
TOOLS_VENV="build/tools-venv"
if [[ ! -x "$TOOLS_VENV/bin/dmgbuild" ]]; then
    python3 -m venv "$TOOLS_VENV"
    "$TOOLS_VENV/bin/pip" install -q "dmgbuild>=1.6,<2"
fi
"$TOOLS_VENV/bin/dmgbuild" -s Tools/dmg/settings.py \
    -D app="$APP" -D icon="$APP/Contents/Resources/AppIcon.icns" -D background=Tools/dmg/background.tiff \
    "TheRightMac" "$DMG" >/dev/null
codesign -s "$IDENTITY_HASH" --timestamp "$DMG"
if [[ "$NOTARIZE" == "1" ]]; then
    echo "==> Notarize: DMG"
    notarize "$DMG"
    xcrun stapler staple "$DMG"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi
(cd dist && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")

# Sparkle güncelleme akışı: zip'i EdDSA ile imzala, appcast.xml yaz.
# Akış adresi (SUFeedURL) her zaman en son Release'teki appcast.xml'i gösterir.
# appcast.xml'siz bir sürüm tüm kullanıcıların güncellemesini keser; araç bulunamazsa dur.
SIGN_UPDATE="$(find "$DD/SourcePackages/artifacts" -type f -name sign_update -perm -u+x 2>/dev/null | head -1)"
[[ -n "$SIGN_UPDATE" ]] || die "Sparkle sign_update bulunamadı; appcast.xml yazılamaz"
{
    echo "==> Güncelleme akışı (appcast.xml)"
    if [[ -n "${SPARKLE_KEY_FILE:-}" ]]; then
        sig="$("$SIGN_UPDATE" --ed-key-file "$SPARKLE_KEY_FILE" "$ZIP")"
    else
        sig="$("$SIGN_UPDATE" "$ZIP")"
    fi
    [[ "$sig" == *edSignature* ]] || die "güncelleme imzalanamadı: $sig"
    url="https://github.com/$REPO/releases/download/v$VERSION/$(basename "$ZIP")"
    cat > dist/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>TheRightMac</title>
    <item>
      <title>$VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <link>https://github.com/$REPO/releases/tag/v$VERSION</link>
      <sparkle:version>$BUILD_NUMBER</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <enclosure url="$url" type="application/octet-stream" $sig/>
    </item>
  </channel>
</rss>
XML
    xmllint --noout dist/appcast.xml
}
echo "==> Hazır: $ZIP"
