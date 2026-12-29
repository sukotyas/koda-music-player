#!/bin/bash
# Turns a finished `flutter build linux` into installers: a .deb for Ubuntu,
# Mint and Debian, and an .rpm for Fedora. Runs on Linux and needs dpkg-dev and
# rpm. The optional argument is the folder for the installers.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=$(mkdir -p "${1:-$root/build}" && cd "${1:-$root/build}" && pwd)
bundle=$root/build/linux/x64/release/bundle
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' "$root/pubspec.yaml")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# What ends up on the computer, the same for both.
files=$work/files
install -d "$files/usr/bin" "$files/usr/lib"
cp -r "$bundle" "$files/usr/lib/koda"
# Only there when the building computer has Java. Android needs it, Linux doesn't.
rm -f "$files/usr/lib/koda/lib/libdartjni.so"
ln -s ../lib/koda/koda "$files/usr/bin/koda"
install -Dm644 -t "$files/usr/share/applications" "$here/com.koda.koda.desktop"
install -Dm644 -t "$files/usr/share/doc/koda" "$here/copyright"
for icon in "$here"/icons/*.png; do
  side=$(basename "$icon" .png)
  install -Dm644 "$icon" \
    "$files/usr/share/icons/hicolor/${side}x${side}/apps/com.koda.koda.png"
done
strip --strip-unneeded "$files/usr/lib/koda/koda"
chmod -R u=rwX,go=rX "$files"
find "$files/usr/lib/koda" -type f -exec chmod 644 {} +
chmod 755 "$files/usr/lib/koda/koda"

# .deb
mkdir -p "$work/shlibs/debian" "$work/deb"
echo 'Source: koda' > "$work/shlibs/debian/control"
libraries=$(cd "$work/shlibs" && dpkg-shlibdeps -O --ignore-missing-info \
  -l"$files/usr/lib/koda/lib" \
  "$files/usr/lib/koda/koda" "$files"/usr/lib/koda/lib/libflutter_linux_gtk.so \
  | sed -n 's/^shlibs:Depends=//p')
# Koda loads these while running, so the line above can't find them.
loaded_later='libegl1, libgles2, libmpv2 | libmpv1'
cp -a "$files/." "$work/deb/"
mkdir "$work/deb/DEBIAN"
cat > "$work/deb/DEBIAN/control" <<CONTROL
Package: koda
Version: $version
Architecture: amd64
Maintainer: Koda <koda@example.com>
Installed-Size: $(du -sk "$files" | cut -f1)
Depends: $libraries, $loaded_later
Recommends: xdg-desktop-portal
Section: sound
Priority: optional
Description: Music player for a public web folder
 Plays the .m4a files in a public web folder, with playlists, likes and
 downloads. No account needed.
CONTROL
(cd "$work/deb" && find usr -type f -exec md5sum {} +) > "$work/deb/DEBIAN/md5sums"
chmod 644 "$work/deb/DEBIAN/"*
dpkg-deb --root-owner-group -Zxz --build "$work/deb" "$out/Koda-$version.deb"

# .rpm
rpmbuild -bb --quiet --target x86_64 \
  --define "_topdir $work/rpm" \
  --define "koda_version $version" \
  --define "koda_files $files" \
  --define '_binary_payload w19.zstdio' \
  "$here/koda.spec"
cp "$work"/rpm/RPMS/x86_64/*.rpm "$out/Koda-$version.rpm"
echo "Made $out/Koda-$version.deb and $out/Koda-$version.rpm"
