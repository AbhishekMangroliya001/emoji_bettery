import 'package:flutter_test/flutter_test.dart';
import 'package:emoji_bettery/main.dart';

void main() {
  test('mood changes with battery level', () {
    expect(moodFor(100).emoji, '😎');
    expect(moodFor(50).emoji, '🙂');
    expect(moodFor(3).emoji, '💀');
    expect(moodFor(100, charging: true).emoji, '🥳');
  });
}
