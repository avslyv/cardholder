Uri apiOrigin(String value, {required bool release}) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.port < 1 ||
      uri.port > 65535 ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      !(uri.scheme == 'https' || (!release && uri.scheme == 'http'))) {
    throw const FormatException(
      'Укажите HTTPS-адрес API без пути, логина и параметров.',
    );
  }
  return uri;
}
