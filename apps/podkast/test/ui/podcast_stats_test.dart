import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/ui/podcast/podcast_stats.dart';

void main() {
  group('cadence', () {
    test('in words', () {
      expect(formatCadence(const Duration(days: 1)), 'Daily');
      expect(formatCadence(const Duration(days: 7)), 'Weekly');
      expect(formatCadence(const Duration(days: 14)), 'Every 2 weeks');
      expect(formatCadence(const Duration(days: 30)), 'Monthly');
      expect(formatCadence(const Duration(days: 10)), 'Every ~10 days');
    });
  });
}
