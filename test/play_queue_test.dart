import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:koda/library/song.dart';
import 'package:koda/player/play_queue.dart';

void main() {
  final songs = [
    for (final t in 'abcdef'.split('')) Song.fromFileName('X_$t.m4a'),
  ];
  final extra = [
    for (final t in 'xyz'.split('')) Song.fromFileName('X_$t.m4a'),
  ];
  String order(PlayQueue q) => q.entries.map((e) => e.song.title).join();
  String? title(QueueEntry? e) => e?.song.title;
  late PlayQueue queue;
  setUp(() => queue = PlayQueue(Random(1)));

  void advance() => queue.jumpTo(queue.next!.id);

  test('plays in order from the chosen song and then stops', () {
    queue.replace(songs, start: 4);
    expect(title(queue.current), 'e');
    expect(title(queue.previous), 'd');
    advance();
    expect(title(queue.current), 'f');
    expect(queue.next, isNull);
    expect(queue.following, isNull);
  });

  test('repeat all wraps in both directions', () {
    queue
      ..replace(songs, start: 5)
      ..repeat = QueueRepeat.all;
    expect(title(queue.following), 'a');
    queue.jumpTo(queue.next!.id);
    expect(title(queue.previous), 'f');
  });

  test('repeat one loops by itself, but the next button moves on', () {
    queue
      ..replace(songs, start: 0)
      ..repeat = QueueRepeat.one;
    expect(queue.following, isNull);
    expect(title(queue.next), 'b');
  });

  test('shuffle keeps the current song and plays everything once', () {
    queue
      ..replace(songs, start: 2)
      ..setShuffled(true);
    expect(title(queue.current), 'c');
    expect(queue.index, 0);
    expect(order(queue).split('')..sort(), 'abcdef'.split(''));
  });

  test('shuffle reaches many different orders, evenly', () {
    final orders = <String>{};
    final second = <String, int>{};
    for (var seed = 0; seed < 1000; seed++) {
      final q = PlayQueue(Random(seed))
        ..replace(songs, start: 2)
        ..setShuffled(true);
      orders.add(order(q));
      second.update(order(q)[1], (n) => n + 1, ifAbsent: () => 1);
    }
    expect(orders.length, greaterThan(110)); // of 120 possible
    expect(second.values, everyElement(inInclusiveRange(140, 260)));
  });

  test('turning shuffle off continues in the original order', () {
    queue
      ..replace(songs, start: 2)
      ..setShuffled(true);
    advance();
    final now = title(queue.current);
    queue.setShuffled(false);
    expect(order(queue), 'abcdef');
    expect(title(queue.current), now);
  });

  test('shuffle stays on for the next list', () {
    queue
      ..replace(songs, shuffle: true)
      ..replace(songs, start: 3);
    expect(queue.shuffled, isTrue);
    expect(title(queue.current), 'd');
    queue.replace(songs, start: 3, shuffle: false);
    expect(order(queue), 'abcdef');
  });

  test('play next goes first; add to queue keeps its order', () {
    queue
      ..replace(songs, start: 0)
      ..add(extra[0])
      ..add(extra[1])
      ..playNext(extra[2]);
    expect(order(queue), 'azxybcdef');
  });

  test('songs added by hand survive shuffling on and off', () {
    queue
      ..replace(songs, start: 1)
      ..add(extra[0])
      ..setShuffled(true);
    expect(order(queue), startsWith('bx'));
    advance();
    expect(title(queue.current), 'x');
    queue.setShuffled(false);
    expect(order(queue), 'abxcdef');
    expect(title(queue.current), 'x');
  });

  test('adding to an empty queue makes the song current', () {
    queue.add(extra[0]);
    expect(title(queue.current), 'x');
  });

  test('remove, move and clear leave the current song alone', () {
    queue.replace(songs, start: 2);
    queue.remove(queue.entries[0].id);
    expect(title(queue.current), 'c');
    queue.remove(queue.current!.id);
    expect(title(queue.current), 'c');
    queue.moveUpcoming(2, 0);
    expect(order(queue), 'bcfde');
    queue.clearUpcoming();
    expect(order(queue), 'bc');
  });

  test('the same song can be queued twice', () {
    queue
      ..replace([songs[0]], start: 0)
      ..add(songs[0]);
    final ids = queue.entries.map((e) => e.id).toSet();
    expect(ids, hasLength(2));
  });
}
