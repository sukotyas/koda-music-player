import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/collection.dart';
import '../../koda.dart';
import '../cover.dart';
import '../layout.dart';

/// Asks for a playlist name. Returns null when cancelled.
Future<String?> askPlaylistName(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (context) => _NameDialog(title, action, initial),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog(this.title, this.action, this.initial);
  final String title;
  final String action;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isNotEmpty) Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(hintText: 'Playlist name'),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      ValueListenableBuilder(
        valueListenable: _name,
        builder: (context, value, _) => FilledButton(
          onPressed: value.text.trim().isEmpty ? null : _submit,
          child: Text(widget.action),
        ),
      ),
    ],
  );
}

/// Lets the listener pick a playlist for [songs], or make a new one.
Future<void> showAddToPlaylist(BuildContext context, List<String> songs) async {
  final collection = context.koda.collection;
  final messenger = ScaffoldMessenger.of(context);

  void report(String playlist, int added) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          added == 0
              ? 'Already in $playlist'
              : 'Added ${added == 1 ? '' : '${countSongs(added)} '}to $playlist',
        ),
      ),
    );

  Future<void> createNew() async {
    final name = await askPlaylistName(
      context,
      title: 'New playlist',
      action: 'Create',
    );
    if (name == null) return;
    final playlist = collection.createPlaylist(name, songs);
    report(playlist.name, playlist.songs.length);
  }

  if (collection.playlists.isEmpty) return createNew();

  const newPlaylist = Object();
  final chosen = await showDialog<Object>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Add to playlist'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, newPlaylist),
          child: const Row(
            children: [
              SizedBox.square(dimension: 40, child: Icon(Icons.add_rounded)),
              SizedBox(width: 12),
              Text('New playlist'),
            ],
          ),
        ),
        for (final playlist in collection.playlists)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, playlist),
            child: Row(
              children: [
                Cover(playlistCover(playlist), size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(playlist.name, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
      ],
    ),
  );
  if (chosen is Playlist) {
    report(chosen.name, collection.addToPlaylist(chosen, songs));
  } else if (identical(chosen, newPlaylist) && context.mounted) {
    await createNew();
  }
}

/// Follows the playlist, not its name, so renaming keeps the cover.
CoverDesign playlistCover(Playlist playlist) =>
    CoverDesign(colors: playlist.id, drawing: playlist.id);
