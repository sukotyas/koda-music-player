import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../koda.dart';
import '../../library/library.dart';
import '../cover.dart';
import '../layout.dart';
import '../shell_controller.dart';
import '../theme.dart';
import '../widgets/song_tile.dart';
import 'collection_pages.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.koda.library;
    final margin = pageMargin(context);
    return Material(
      color: KodaColors.background,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(margin, 16, margin, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: ValueListenableBuilder(
                    valueListenable: _query,
                    builder: (context, value, _) => TextField(
                      controller: _query,
                      focusNode: context.shell.searchFocus,
                      textInputAction: TextInputAction.search,
                      autocorrect: false,
                      decoration: InputDecoration(
                        hintText: 'Songs or artists',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: value.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: _query.clear,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: Listenable.merge([_query, library]),
                builder: (context, _) => _query.text.trim().isEmpty
                    ? ArtistGrid(library.artists)
                    : _Results(_query.text.trim(), library.search(_query.text)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results(this.query, this.results);
  final String query;
  final SearchResults results;

  @override
  Widget build(BuildContext context) {
    final koda = context.koda;
    final text = Theme.of(context).textTheme;
    final margin = pageMargin(context);
    final (:songs, :artists) = results;
    if (songs.isEmpty && artists.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: EdgeInsets.all(margin),
          child: Text(
            'Nothing matches “$query”.',
            style: text.bodyMedium!.copyWith(color: KodaColors.muted),
          ),
        ),
      );
    }
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (artists.isNotEmpty)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 72,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: margin, vertical: 10),
                itemCount: artists.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => _ArtistPill(artists[i]),
              ),
            ),
          ),
        SliverFixedExtentList.builder(
          itemCount: songs.length,
          itemExtent: SongTile.heightIn(context),
          itemBuilder: (context, i) => SongTile(
            key: ValueKey(songs[i].fileName),
            song: songs[i],
            onPlay: () => unawaited(koda.player.playSongs(songs, start: i)),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

class _ArtistPill extends StatelessWidget {
  const _ArtistPill(this.artist);
  final Artist artist;

  @override
  Widget build(BuildContext context) => Material(
    color: KodaColors.surface,
    shape: const StadiumBorder(),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => openArtist(context, artist),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 18, 6),
        child: Row(
          children: [
            Cover(CoverDesign.artist(artist.key), size: 40, round: true),
            const SizedBox(width: 10),
            Text(artist.name, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    ),
  );
}

void openArtist(BuildContext context, Artist artist) =>
    context.shell.open(ArtistPage(artist.name), name: 'artist/${artist.name}');

class ArtistGrid extends StatelessWidget {
  const ArtistGrid(this.artists, {super.key});
  final List<Artist> artists;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final margin = pageMargin(context);
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(margin, 12, margin, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 170,
        crossAxisSpacing: 16,
        mainAxisSpacing: 8,
        childAspectRatio:
            1 / (1 + 0.36 * MediaQuery.textScalerOf(context).scale(1)),
      ),
      itemCount: artists.length,
      itemBuilder: (context, i) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => openArtist(context, artists[i]),
        child: Column(
          children: [
            Flexible(
              child: Cover(CoverDesign.artist(artists[i].key), round: true),
            ),
            const SizedBox(height: 8),
            Text(
              artists[i].name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.titleMedium,
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class ArtistsPage extends StatelessWidget {
  const ArtistsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final library = context.koda.library;
    return Material(
      color: KodaColors.background,
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: library,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageBackButton(),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pageMargin(context)),
                child: Text(
                  'Artists',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
              ),
              Expanded(child: ArtistGrid(library.artists)),
            ],
          ),
        ),
      ),
    );
  }
}
