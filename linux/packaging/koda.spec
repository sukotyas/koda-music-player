# Used by package.sh, which passes version and files.
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none
# Libraries that Koda brings along are nobody else's business.
%global __provides_exclude_from ^/usr/lib/koda/.*$
%global __requires_exclude ^lib(app|flutter_linux_gtk|.*_plugin)\\.so.*$

Name:     koda
Version:  %{koda_version}
Release:  1
Summary:  A music player for a public web folder
License:  MIT
# Koda loads these while running, so rpm can't find out by itself.
Requires: libEGL.so.1()(64bit)
Requires: libGLESv2.so.2()(64bit)
Requires: (libmpv.so.2()(64bit) or libmpv.so.1()(64bit))
Recommends: xdg-desktop-portal

%description
Plays the .m4a files in a public web folder, with playlists, likes and
downloads. No account needed.

%install
cp -a %{koda_files}/. %{buildroot}/

%files
/usr/bin/koda
/usr/lib/koda
/usr/share/applications/com.koda.koda.desktop
/usr/share/doc/koda
/usr/share/icons/hicolor/*/apps/com.koda.koda.png
