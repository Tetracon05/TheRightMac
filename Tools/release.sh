#!/usr/bin/env bash
# TheRightMac dağıtım derlemesi: derle → Developer ID ile imzala → notarize et → zımbala → zip.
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
#   BUILD_NUMBER     CFBundleVersion. Varsayılan 1.
#
# Çıktı: dist/TheRightMac-<sürüm>.zip ve .sha256
set -euo pipefail
cd "$(dirname "$0")/.."

die() { echo "hata: $*" >&2; exit 1; }

: "${TEAM_ID:?TEAM_ID gerekli (developer.apple.com → Account → Membership details)}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
NOTARIZE="${NOTARIZE:-1}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
VERSION="${1:-$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' project.yml | head -1)}"
VERSION="${VERSION#v}"
[[ -n "$VERSION" ]] || die "sürüm belirlenemedi; argüman olarak verin (ör. 1.2)"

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
rm -f "$ZIP" "$ZIP.sha256"

if [[ "$NOTARIZE" == "1" ]]; then
    echo "==> Notarize (birkaç dakika sürebilir)"
    ditto -c -k --keepParent "$APP" "$ZIP"
    out="$(xcrun notarytool submit "$ZIP" "${NOTARY_AUTH[@]}" --wait --output-format json)"
    status="$(plutil -extract status raw - <<<"$out" 2>/dev/null || echo unknown)"
    id="$(plutil -extract id raw - <<<"$out" 2>/dev/null || echo "")"
    if [[ "$status" != "Accepted" ]]; then
        echo "$out" >&2
        [[ -n "$id" ]] && xcrun notarytool log "$id" "${NOTARY_AUTH[@]}" >&2 || true
        die "notarize başarısız: $status"
    fi
    echo "==> Zımbalama"
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    spctl --assess --type execute --verbose=2 "$APP"
    rm -f "$ZIP"
else
    echo "==> NOTARIZE=0: notarize atlandı (bu zip başka Mac'lerde karantinaya takılır)"
fi

ditto -c -k --keepParent "$APP" "$ZIP"
(cd dist && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
echo "==> Hazır: $ZIP"
