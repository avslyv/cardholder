import 'package:flutter_test/flutter_test.dart';
import 'package:kartholder/data/cardholder_api.dart';
import 'package:kartholder/features/holder/contact_widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<String?> avatarText(WidgetTester tester, CardFields fields) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: ContactAvatar(ContactCard(id: '1', fields: fields)),
        ),
      ),
    );
    return tester.widget<Text>(find.byType(Text)).data;
  }

  testWidgets('company avatars use one initial from the brand name', (
    tester,
  ) async {
    const cases = {
      'Кофейня «Полдень»': 'П',
      'Веломастерская «Ход»': 'Х',
      'Студия «Такт»': 'Т',
      'Ветклиника «Лапа»': 'Л',
      'Кофейня "Полдень"': 'П',
      'Школа музыки „такт“': 'Т',
      'Клиника “ Лапа ”': 'Л',
      'Кофейня Полдень': 'П',
      'Веломастерская Ход': 'Х',
      'Пиксельный лес': 'П',
      '«Тихий сад»': 'Т',
      'Маяк « »': 'М',
      'ООО 2ГИС': '2',
      'Ход': 'Х',
    };
    for (final entry in cases.entries) {
      final fields = CardFields(
        kind: CardKind.company,
        company: entry.key,
        fullName: 'Пётр Власов',
      );
      expect(await avatarText(tester, fields), entry.value, reason: entry.key);
    }
  });

  testWidgets('personal avatars keep both initials even with a company', (
    tester,
  ) async {
    const fields = CardFields(
      fullName: 'Пётр Власов',
      company: 'Веломастерская «Ход»',
    );
    expect(await avatarText(tester, fields), 'ПВ');
  });
}
