import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/data/contact_links.dart';
import 'package:kartholder/data/contact_uri.dart';
import 'package:kartholder/features/holder/card_details.dart';
import 'package:kartholder/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('profile handles, international numbers and shared links', () {
    for (final (service, value, url) in [
      (
        ContactService.instagram,
        '@vera.photo',
        'https://www.instagram.com/vera.photo/',
      ),
      (ContactService.x, 'vera_kim', 'https://x.com/vera_kim'),
      (
        ContactService.linkedin,
        'vera-kim',
        'https://www.linkedin.com/in/vera-kim/',
      ),
      (
        ContactService.facebook,
        '@vera.kim',
        'https://www.facebook.com/vera.kim',
      ),
      (ContactService.vk, 'id112233', 'https://vk.com/id112233'),
      (ContactService.telegram, ' @vera_kim ', 'https://t.me/vera_kim'),
      (
        ContactService.telegram,
        '+7 (999) 555-22-11',
        'https://t.me/+79995552211',
      ),
      (
        ContactService.whatsapp,
        '+1 (202) 555-0123',
        'https://wa.me/12025550123',
      ),
      (ContactService.whatsapp, '8 999 555 22 11', 'https://wa.me/79995552211'),
      (
        ContactService.signal,
        '+7 999 555 22 11',
        'https://signal.me/#p/+79995552211',
      ),
      (
        ContactService.signal,
        'signal.me/#eu/abc_123',
        'https://signal.me/#eu/abc_123',
      ),
      (
        ContactService.wechat,
        'https://weixin.qq.com/r/abc_12',
        'https://weixin.qq.com/r/abc_12',
      ),
      (
        ContactService.telegram,
        't.me/vera?text=hi%20there',
        'https://t.me/vera?text=hi%20there',
      ),
      (
        ContactService.facebook,
        'http://m.facebook.com/profile.php?id=567',
        'https://m.facebook.com/profile.php?id=567',
      ),
      (ContactService.messenger, 'Telegram @vera_kim', 'https://t.me/vera_kim'),
      (
        ContactService.socialProfile,
        'https://social.example/test',
        'https://social.example/test',
      ),
    ]) {
      expect(contactUri(service, value)?.toString(), url, reason: value);
    }
  });

  test('incomplete or unrelated addresses remain copyable text', () {
    for (final (service, value) in [
      (ContactService.signal, 'abc.123'),
      (ContactService.wechat, 'wxid_1234'),
      (ContactService.telegram, 'https://t.me.example.com/vera'),
      (ContactService.vk, 'https://vk.com@other.example/test'),
      (ContactService.telegram, 'javascript:alert(1)'),
      (ContactService.messenger, 'file:///path'),
      (ContactService.socialProfile, '@unlabelled'),
      (ContactService.whatsapp, '+7 999 555 22 11 доб. 22'),
      (ContactService.x, '../settings'),
      (ContactService.instagram, '   '),
    ]) {
      expect(contactUri(service, value), isNull, reason: value);
    }
  });

  testWidgets('tap opens the app before the browser and copy never launches', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <(String, bool)>[];
    final copied = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      final url = call.arguments['url'] as String;
      final appOnly = call.arguments['universalLinksOnly'] as bool;
      calls.add((url, appOnly));
      if (url.contains('wa.me') && appOnly) {
        throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
      }
      if (url.contains('instagram.com')) return false;
      return !appOnly || url.contains('t.me');
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: Kit.theme,
        home: CardDetails(
          card: ContactCard(
            id: 'a',
            fields: const CardFields(
              fullName: 'Вера Ким',
              email: 'vera+art?work@example.org',
              url: 'https://kontur.example/gallery?tag=1#photo',
              socialProfile: '1:@vera.photo,5:id112233',
              messenger: '1:@vera_kim,2:+1 (202) 555-0123,4:wxid_1234',
            ),
          ),
          stacks: null,
          onSave: (_, _) => throw UnimplementedError(),
          onPhoto: (_, _) => throw UnimplementedError(),
          onDelete: () => throw UnimplementedError(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Скопировать почту'));
    await tap(find.byTooltip('Скопировать URL'));
    await tap(find.byTooltip('Скопировать контакт Telegram'));
    expect(copied, [
      'vera+art?work@example.org',
      'https://kontur.example/gallery?tag=1#photo',
      '@vera_kim',
    ]);
    await tap(find.text('wxid_1234'));
    expect(calls, isEmpty);
    await tap(find.text('vera+art?work@example.org'));
    await tap(find.text('https://kontur.example/gallery?tag=1#photo'));
    expect(calls, [
      ('mailto:vera%2Bart%3Fwork@example.org', false),
      ('https://kontur.example/gallery?tag=1#photo', false),
    ]);
    calls.clear();
    await tap(find.text('@vera_kim'));
    expect(calls, [('https://t.me/vera_kim', !kIsWeb)]);
    calls.clear();
    await tap(find.text('WhatsApp*'));
    expect(calls, [
      if (!kIsWeb) ('https://wa.me/12025550123', true),
      ('https://wa.me/12025550123', false),
    ]);
    calls.clear();
    await tap(find.text('id112233'));
    expect(calls, [
      if (!kIsWeb) ('https://vk.com/id112233', true),
      ('https://vk.com/id112233', false),
    ]);
    await tap(find.text('Instagram*'));
    expect(find.textContaining('Не удалось открыть ссылку'), findsOneWidget);
  });
}
