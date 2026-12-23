#!/bin/bash
# Compila, monta .build/Encaixe.app (oculto, para não duplicar no Spotlight) e gera o instalador build/Encaixe.dmg
# Uso: ./build.sh [--install]   (--install substitui a versão em /Applications e abre)
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --product Encaixe
APP=".build/Encaixe.app"
rm -rf "$APP"
mkdir -p build "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp "$(swift build -c release --show-bin-path)/Encaixe" "$APP/Contents/MacOS/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.encaixe.app</string>
<key>CFBundleName</key><string>Encaixe</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleExecutable</key><string>Encaixe</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
# Certificado local do Recorte: com uma assinatura fixa, a permissão de Acessibilidade vale entre versões.
if security find-certificate -c "Recorte Dev" >/dev/null 2>&1; then
  codesign --force --timestamp=none --sign "Recorte Dev" "$APP"
else
  codesign --force --sign - "$APP"
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Encaixe -srcfolder "$STAGE" -format UDZO build/Encaixe.dmg
echo "Pronto: $APP e build/Encaixe.dmg"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Encaixe && sleep 1 || true
  rm -rf /Applications/Encaixe.app
  cp -R "$APP" /Applications/
  open /Applications/Encaixe.app
fi
