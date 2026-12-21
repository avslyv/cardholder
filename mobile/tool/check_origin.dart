import 'dart:io';

import 'package:kartholder/data/origin.dart';

void main() {
  try {
    apiOrigin(Platform.environment['API_BASE_URL'] ?? '', release: true);
  } on FormatException catch (error) {
    stderr.writeln('API_BASE_URL: ${error.message}');
    exitCode = 2;
  }
}
