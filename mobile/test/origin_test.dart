import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/origin.dart';

void main() {
  test(
    'release requires a single HTTPS origin without credentials or path',
    () {
      for (final value in [
        '',
        'http://example.test',
        'https://',
        'https://a@b',
        'https://host:99999',
        'https://host/path',
        'https://host?key=value',
        'https://host#abc',
        'https://bad host',
      ]) {
        expect(
          () => apiOrigin(value, release: true),
          throwsFormatException,
          reason: value,
        );
      }
      expect(
        apiOrigin('https://api.example.test:8443/', release: true).port,
        8443,
      );
      expect(
        apiOrigin('http://127.0.0.1:18080', release: false).host,
        '127.0.0.1',
      );
    },
  );
}
