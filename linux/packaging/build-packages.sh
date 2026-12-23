#!/usr/bin/env bash
# Paquets Linux de CORABEILLE à partir de build/linux/x64/release/bundle :
#   dist/CORABEILLE-<version>-linux-x64.deb      (Ubuntu, Debian, Linux Mint…)
#   dist/CORABEILLE-<version>-linux-x64.tar.gz   (toute distribution : décompresser puis lancer)
# Usage : linux/packaging/build-packages.sh 0.2.0
set -euo pipefail
VERSION="$1"
BUNDLE=build/linux/x64/release/bundle
OUT=dist
mkdir -p "$OUT"

tar -C "$(dirname "$BUNDLE")" -czf "$OUT/CORABEILLE-$VERSION-linux-x64.tar.gz" \
  --transform "s/^bundle/CORABEILLE-$VERSION/" bundle

PKG=$(mktemp -d)
mkdir -p "$PKG/DEBIAN" "$PKG/opt/corabeille" "$PKG/usr/bin" \
  "$PKG/usr/share/applications" "$PKG/usr/share/icons/hicolor/512x512/apps"
cp -r "$BUNDLE"/. "$PKG/opt/corabeille/"
ln -s /opt/corabeille/corabeille "$PKG/usr/bin/corabeille"
cp linux/packaging/corabeille.desktop "$PKG/usr/share/applications/com.corabeille.app.desktop"
# Icône de saison si elle a été préparée (tool/season_icons.py), sinon le logo.
ICON=assets/brand/logo.png
[ -f build/season/linux-icon.png ] && ICON=build/season/linux-icon.png
cp "$ICON" "$PKG/usr/share/icons/hicolor/512x512/apps/com.corabeille.app.png"
SIZE=$(du -sk "$PKG/opt" | cut -f1)
cat > "$PKG/DEBIAN/control" <<CTRL
Package: corabeille
Version: $VERSION
Section: misc
Priority: optional
Architecture: amd64
Installed-Size: $SIZE
Depends: libgtk-3-0, libglib2.0-0
Maintainer: CORABEILLE <info@corabeille.com>
Homepage: https://corabeille.com/application
Description: Application CORABEILLE
 Miel, produits de la ruche et apiculture au Bénin.
CTRL
chmod -R u=rwX,go=rX "$PKG"
dpkg-deb --root-owner-group --build "$PKG" "$OUT/CORABEILLE-$VERSION-linux-x64.deb"
rm -rf "$PKG"
ls -la "$OUT"
