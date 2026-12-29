# Koda

A music player for Android, Mac and Linux that plays `.m4a` files straight from
a public web folder. No account, no server software of its own.

## Installing

Download the file for your device from the
[latest release](../../releases/latest):

| For                                      | File   | How |
| ---------------------------------------- | ------ | --- |
| Android 7.0 or newer                     | `.apk` | Open it on the phone, and allow installing from this source when Android asks. |
| macOS 12 or newer                        | `.dmg` | Drag Koda into Applications. The first time, macOS blocks it: choose **Open Anyway** in System Settings > Privacy & Security. |
| Ubuntu 22.04, Mint 21, Debian 12 or newer | `.deb` | Double-click it, or run `sudo apt install ./Koda-*.deb`. |
| Fedora                                   | `.rpm` | Run `sudo dnf install ./Koda-*.rpm`. Not tested on Fedora yet. |

The Linux files are for 64-bit Intel and AMD computers. To update, install the
newer file the same way. Playlists, likes and downloads stay.

Koda comes without any music. The first time it opens, it asks for the web
address of your own folder.

## Naming songs

Koda learns everything from the filename:

```
Artist_Title.m4a
Artist_Title_feat Another Artist.m4a
Artist 1; Artist 2_Title_feat Tyler, The Creator; Jay-Z.m4a
```

- The first `_` ends the artist. The last `_feat ` starts the featured artists.
- `Artist - Title.m4a` works too, when the name has no `_`.
- `;` separates artists. Commas don't, because some names contain one.
- Likes, playlists and downloads remember songs by filename, so settle the names
  before making playlists.

To change commas between featured artists into semicolons, preview first and then
add `--apply`:

```bash
dart run tool/rename_feat.dart /path/to/music
```

## Hosting the folder

Any page that links to the `.m4a` files in its folder works, such as the folder
listing of a web server. It should also use HTTPS and support range requests
(nginx and Apache do), which seeking depends on.

nginx:

```nginx
location /music/ {
    autoindex on;
}
```

Apache, in the folder's `.htaccess`:

```apache
Options +Indexes
```

Files must contain AAC audio. Apple Lossless also uses `.m4a`, but many Android
phones can't play it.

To build a copy of Koda with an address already filled in, add this to any
command below:

```
--dart-define=KODA_SOURCE_URL=https://example.com/music/
```

## Building

| For     | Command                       | Result |
| ------- | ----------------------------- | ------ |
| Mac     | `flutter build macos`         | `build/macos/Build/Products/Release/Koda.app` |
| Android | `flutter build apk`           | `build/app/outputs/flutter-apk/app-release.apk` |
| Linux   | `tool/build_linux.sh`         | `build/Koda-<version>.deb` and `build/Koda-<version>.rpm` |

- **Android:** release builds are signed with this computer's debug key. That is
  fine for family, but updates only install over the old version when they are
  built on the same computer.
- **Linux:** the script needs Docker, because Linux apps can only be built on
  Linux. Its first run downloads about 600 MB. On a Linux computer,
  `flutter build linux` and then `linux/packaging/package.sh` does the same
  without Docker.
- **Sharing a build:** an APK records the path of the folder it was made in, and
  a Mac app the path of Flutter's package folder. Both can include your username.
  To leave it out, build from a copy of the project in a neutral folder, such as
  `/tmp/koda`, and put `PUB_CACHE=/tmp/koda-packages` before the build command.
  The Linux script already works that way.
- **iPhone:** on hold. The project is set up for it, but it has never been built
  or tested. To try, open `ios/Runner.xcworkspace` in Xcode, choose your team
  under Signing & Capabilities, connect the iPhone and run
  `flutter run --release`. With a free Apple ID the app stops opening after
  7 days and has to be installed again.
- **Windows:** the project is prepared for it, but the audio engine still needs a
  Windows plugin (`just_audio_windows` or `just_audio_media_kit`).

## Developing

`tool/fake_server.dart` imitates nginx and Apache with a set of short generated
songs, including awkward names and one broken file:

```bash
dart run tool/fake_server.dart
```

Then use `http://localhost:8787/nginx/` as the folder address.

```bash
flutter test
```

```bash
flutter test integration_test/app_test.dart -d macos
```

The second one plays real (muted) audio and needs the fake server running.
`flutter test tool/make_icons.dart` redraws the app icons.

| Folder          | What is in it |
| --------------- | ------------- |
| `lib/library`   | Filenames, folder listings, search |
| `lib/data`      | Settings, likes, playlists, history, connection |
| `lib/downloads` | The download queue and saved songs |
| `lib/player`    | Queue order, playback, lock screen controls |
| `lib/ui`        | Screens and cover drawings |
