import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../koda.dart';
import '../layout.dart';
import '../theme.dart';
import '../widgets/source_form.dart';
import 'collection_pages.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final text = Theme.of(context).textTheme;
    final margin = pageMargin(context);
    final inset = EdgeInsets.symmetric(horizontal: margin);

    Widget heading(String title) => Padding(
      padding: EdgeInsets.fromLTRB(margin, 32, margin, 8),
      child: Text(title, style: text.titleLarge),
    );

    return Material(
      color: KodaColors.background,
      child: ListenableBuilder(
        listenable: Listenable.merge([
          koda.settings,
          koda.library,
          koda.downloads,
        ]),
        builder: (context, _) => ListView(
          padding: EdgeInsets.only(
            top: MediaQuery.paddingOf(context).top,
            bottom: 32,
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PageBackButton(),
                    Padding(
                      padding: inset,
                      child: Text('Settings', style: text.headlineLarge),
                    ),
                    heading('Music folder'),
                    Padding(
                      padding: inset,
                      child: const SourceForm(action: 'Save'),
                    ),
                    heading('Downloads'),
                    SwitchListTile(
                      contentPadding: inset,
                      title: const Text('Download on Wi-Fi only'),
                      subtitle: const Text(
                        'Streaming still uses mobile data when there is no '
                        'Wi-Fi.',
                      ),
                      value: koda.settings.wifiOnly,
                      onChanged: (on) => koda.settings.wifiOnly = on,
                    ),
                    ListTile(
                      contentPadding: inset,
                      title: const Text('Used by downloads'),
                      subtitle: Text(
                        '${formatBytes(koda.downloads.totalBytes)}, '
                        '${countSongs(koda.downloads.songs.length)}',
                      ),
                    ),
                    heading('Playlists and likes'),
                    Padding(
                      padding: inset,
                      child: Text(
                        'These live only on this device. Export them to a file '
                        'to back them up or bring them to another device. '
                        'Importing adds to what is already there.',
                        style: text.bodySmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: inset,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.upload_file_rounded),
                            label: const Text('Export to file'),
                            onPressed: () => unawaited(_export(context)),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.file_open_outlined),
                            label: const Text('Import from file'),
                            onPressed: () => unawaited(_import(context)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _say(ScaffoldMessengerState messenger, String message) =>
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));

  static Future<void> _export(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final collection = context.koda.collection;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    try {
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Export playlists and likes',
        fileName: 'koda-$today.json',
        mimeType: 'application/json',
        bytes: utf8.encode(collection.export()),
      );
      if (saved != null) _say(messenger, 'Exported playlists and likes');
    } on Exception {
      _say(messenger, "Couldn't save the file.");
    }
  }

  static Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final collection = context.koda.collection;
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Import playlists and likes',
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (files.isEmpty) return;
      final bytes = await files.first.readAsBytes();
      final added = collection.import(utf8.decode(bytes));
      _say(
        messenger,
        added.playlistSongs == 0 && added.likes == 0 && added.playlists == 0
            ? 'Everything in this file is already here'
            : 'Added ${countSongs(added.playlistSongs)} to '
                  '${added.playlists} playlist${added.playlists == 1 ? '' : 's'} '
                  'and ${added.likes} like${added.likes == 1 ? '' : 's'}',
      );
    } on FormatException catch (e) {
      _say(messenger, e.message);
    } on Exception {
      _say(messenger, "Couldn't open the file.");
    }
  }
}
