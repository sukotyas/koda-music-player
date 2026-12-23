import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/collection.dart';
import '../koda.dart';
import 'cover.dart';
import 'layout.dart';
import 'logo.dart';
import 'now_playing.dart';
import 'pages/collection_pages.dart';
import 'pages/home_page.dart';
import 'pages/library_page.dart';
import 'pages/search_page.dart';
import 'pages/settings_page.dart';
import 'shell_controller.dart';
import 'theme.dart';
import 'widgets/playlist_dialogs.dart';
import 'widgets/queue_view.dart';

/// The frame around every page: sidebar and player bar when there is room, tabs
/// and a mini player when there isn't.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _controller = ShellController();
  final _content = GlobalKey();
  StreamSubscription<String>? _messages;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final messenger = ScaffoldMessenger.of(context);
    _messages ??= context.koda.player.messages.listen((message) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    });
  }

  @override
  void dispose() {
    unawaited(_messages?.cancel());
    _controller.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final typing =
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null;
    final player = context.koda.player;
    final keyboard = HardwareKeyboard.instance;
    final command = Platform.isMacOS || Platform.isIOS
        ? keyboard.isMetaPressed
        : keyboard.isControlPressed;

    final VoidCallback? action = switch (event.logicalKey) {
      LogicalKeyboardKey.space when !typing => player.toggle,
      LogicalKeyboardKey.arrowRight when command && !typing => player.next,
      LogicalKeyboardKey.arrowLeft when command && !typing => player.previous,
      LogicalKeyboardKey.keyF || LogicalKeyboardKey.keyK when command =>
        () => _controller.select(KodaTab.search),
      _ => null,
    };
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return ShellScope(
      controller: _controller,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final content = IndexedStack(
            key: _content,
            index: _controller.tab.index,
            children: [
              _tab(KodaTab.home, const HomePage()),
              _tab(KodaTab.search, const SearchPage()),
              _tab(KodaTab.library, const LibraryPage()),
            ],
          );
          return PopScope(
            canPop: !_controller.canGoBack,
            onPopInvokedWithResult: (popped, _) {
              if (!popped) _controller.back();
            },
            child: Focus(
              autofocus: true,
              onKeyEvent: _onKey,
              child: Scaffold(
                body: wide
                    ? Row(
                        children: [
                          const _Sidebar(),
                          Expanded(
                            child: _WithQueue(
                              open: _controller.queueOpen,
                              child: content,
                            ),
                          ),
                        ],
                      )
                    : content,
                bottomNavigationBar: wide
                    ? const PlayerBar()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const MiniPlayer(),
                          NavigationBar(
                            selectedIndex: _controller.tab.index,
                            onDestinationSelected: (i) {
                              final tab = KodaTab.values[i];
                              _controller.select(
                                tab,
                                // The second tap asks for the keyboard.
                                focusSearch: tab == _controller.tab,
                              );
                            },
                            destinations: const [
                              NavigationDestination(
                                icon: Icon(Icons.home_rounded),
                                label: 'Home',
                              ),
                              NavigationDestination(
                                icon: Icon(Icons.search_rounded),
                                label: 'Search',
                              ),
                              NavigationDestination(
                                icon: Icon(Icons.library_music_rounded),
                                label: 'Library',
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tab(KodaTab tab, Widget start) => HeroControllerScope.none(
    child: Navigator(
      key: _controller.navigators[tab],
      observers: [_controller.observers[tab]!],
      onGenerateInitialRoutes: (_, _) => [
        MaterialPageRoute<void>(builder: (_) => start),
      ],
    ),
  );
}

/// The page with the queue beside it, or over it in a small window.
class _WithQueue extends StatelessWidget {
  const _WithQueue({required this.open, required this.child});
  final bool open;
  final Widget child;

  static const _panelWidth = 320.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final beside = box.maxWidth - _panelWidth >= 420;
      return Stack(
        children: [
          Positioned.fill(
            right: open && beside ? _panelWidth : 0,
            child: child,
          ),
          if (open)
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: _panelWidth,
              child: Material(
                color: KodaColors.surface,
                elevation: beside ? 0 : 12,
                child: const QueueView(header: SizedBox(height: 12)),
              ),
            ),
        ],
      );
    },
  );
}

class _Sidebar extends StatelessWidget {
  const _Sidebar();

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final shell = context.shell;
    final text = Theme.of(context).textTheme;

    void openPlaylist(Playlist playlist) => shell.openFromSidebar(
      PlaylistPage(playlist.id),
      name: 'playlist/${playlist.id}',
    );

    return Container(
      width: 232,
      color: KodaColors.surface,
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: Listenable.merge([shell, koda.collection, koda.library]),
          builder: (context, _) {
            final page = shell.tab == KodaTab.library ? shell.page : null;
            return SafeArea(
              right: false,
              bottom: false,
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: Row(children: [KodaWordmark()]),
                  ),
                  _Item(
                    icon: const Icon(Icons.home_rounded),
                    label: 'Home',
                    selected: shell.tab == KodaTab.home,
                    onTap: () => shell.select(KodaTab.home),
                  ),
                  _Item(
                    icon: const Icon(Icons.search_rounded),
                    label: 'Search',
                    selected: shell.tab == KodaTab.search,
                    onTap: () => shell.select(KodaTab.search),
                  ),
                  const SizedBox(height: 12),
                  for (final list in libraryLists)
                    _Item(
                      icon: Icon(list.icon),
                      label: list.title,
                      selected: page == list.name,
                      onTap: () =>
                          shell.openFromSidebar(list.page, name: list.name),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Playlists',
                            style: text.titleMedium!.copyWith(
                              color: KodaColors.muted,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'New playlist',
                          icon: const Icon(Icons.add_rounded),
                          onPressed: () => unawaited(
                            createPlaylistAndOpen(context, openPlaylist),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        for (final playlist in koda.collection.playlists)
                          _Item(
                            icon: Cover(playlistCover(playlist), size: 24),
                            label: playlist.name,
                            selected: page == 'playlist/${playlist.id}',
                            onTap: () => openPlaylist(playlist),
                          ),
                      ],
                    ),
                  ),
                  const Divider(),
                  const SizedBox(height: 8),
                  _Item(
                    icon: koda.library.refreshing
                        ? const Padding(
                            padding: EdgeInsets.all(2),
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          )
                        : const Icon(Icons.refresh_rounded),
                    label: koda.library.refreshing
                        ? 'Refreshing…'
                        : 'Refresh songs',
                    selected: false,
                    onTap: koda.library.refreshing
                        ? null
                        : koda.library.refresh,
                  ),
                  _Item(
                    icon: const Icon(Icons.settings_outlined),
                    label: 'Settings',
                    selected: page == 'settings',
                    onTap: () => shell.openFromSidebar(
                      const SettingsPage(),
                      name: 'settings',
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? KodaColors.text : KodaColors.muted;
    return Semantics(
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        child: Material(
          color: selected ? KodaColors.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: rowHeight(context, 38, text: 21),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  IconTheme(
                    data: IconThemeData(
                      size: 22,
                      color: selected ? KodaColors.accent : KodaColors.muted,
                    ),
                    child: SizedBox.square(
                      dimension: 24,
                      child: Center(child: icon),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium!
                          .copyWith(color: color),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
