import 'package:flutter_test/flutter_test.dart';
import 'package:server_core/server_core.dart';

void main() {
  test('progress report carries JellyFiesta queue ids and repeat mode', () {
    const report = PlaybackProgressReport(
      itemId: 'current',
      positionTicks: 1000,
      nowPlayingQueue: ['current', 'next', 'later'],
      repeatMode: 'RepeatAll',
    );

    final json = report.toJson();
    expect(json['NowPlayingQueue'], [
      {'Id': 'current'},
      {'Id': 'next'},
      {'Id': 'later'},
    ]);
    expect(json['RepeatMode'], 'RepeatAll');
  });

  test('omits empty queues and unknown repeat modes', () {
    const report = PlaybackProgressReport(itemId: 'current');
    expect(report.toJson().containsKey('NowPlayingQueue'), isFalse);
    expect(report.toJson().containsKey('RepeatMode'), isFalse);
  });
}
