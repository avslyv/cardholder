<p align="center">
  <a href="#демо-в-браузере"><img src="docs/media/banner.svg" width="100%" alt="Ваши визитки под рукой — Картхолдер для iOS и Android"></a>
</p>
<p align="center">
  <img src="docs/media/logo.svg" width="104" height="104" alt="Логотип Картхолдера">
</p>
<h1 align="center">Картхолдер</h1>
<p align="center">
  <a href="#запуск-с-сервером"><img src="https://flat.badgen.net/badge/platform/iOS%20%C2%B7%20Android/d6002a" alt="iOS и Android"></a>
  <a href="mobile/"><img src="https://flat.badgen.net/badge/client/Flutter/206ed5" alt="Flutter"></a>
  <a href="docs/openapi.json"><img src="https://flat.badgen.net/badge/API/Go%20%C2%B7%20chi/0089a1" alt="Go и chi"></a>
  <a href="docs/schema.puml"><img src="https://flat.badgen.net/badge/database/PostgreSQL/345d84" alt="PostgreSQL"></a>
</p>
<p align="center">
  <strong>Личная визитница для iOS и Android.</strong><br>
  Листайте визитки людей и компаний, собирайте их в стопки и делитесь контактами по QR-коду.<br>
  После входа в аккаунт на другом телефоне вам доступны те же визитки и стопки.
</p>
<p align="center">
  Небольшой проект в рамках курса МФТИ «Технические основы продуктового менеджмента».<br>
  Кейс «Мобильное приложение для хранения визиток».
</p>

<p align="center">
  <a href="https://editor.swagger.io/?url=https%3A%2F%2Fgist.githubusercontent.com%2Favslyv%2F2229ce246f2d0ed40a2123bbbb35bde9%2Fraw%2Fopenapi.json">Swagger</a> ·
  <a href="docs/openapi.json">OpenAPI</a> ·
  <a href="docs/cardholder.postman_collection.json">Postman</a> ·
  <a href="docs/schema.puml">Схема БД</a>
</p>

<p align="center">
  <img src="docs/screens/holder.png" width="30%" alt="Стопка визиток">
  <img src="docs/screens/detail.png" width="30%" alt="Данные контакта">
  <img src="docs/screens/edit.png" width="30%" alt="Редактирование визитки">
</p>

## Экраны приложения

<details>
<summary>Визитки людей и компаний</summary>

<p align="center">
  <img src="docs/screens/new.png" width="30%" alt="Новая визитка человека">
  <img src="docs/screens/company.png" width="30%" alt="Редактор компании">
  <img src="docs/screens/company-detail.png" width="30%" alt="Название и контактное лицо">
</p>

<p align="center">
  <img src="docs/screens/add-fields.png" width="30%" alt="Кнопки добавления полей">
  <img src="docs/screens/contact-fields.png" width="29%" alt="Новые данные и заметки в редакторе">
  <img src="docs/screens/contact-detail.png" width="30%" alt="Дополнительные данные Веры Ким">
</p>

<p align="center">
  <img src="docs/screens/pick-social.png" width="30%" alt="Выбор социальной сети для визитки">
  <img src="docs/screens/pick-messenger.png" width="30%" alt="Выбор мессенджера для визитки">
</p>

<p align="center">
  <img src="docs/screens/photo-crop.png" width="30%" alt="Масштаб и кадрирование">
  <img src="docs/screens/photo-detail.png" width="30%" alt="Контакт с фотографией">
</p>

<p align="center">
  <img src="docs/screens/invalid.png" width="30%" alt="Пустое имя при попытке добавить человека">
  <img src="docs/screens/delete.png" width="30%" alt="Окно подтверждения с именем удаляемого контакта">
</p>

</details>

<details>
<summary>Поиск, стопки и избранное</summary>

<p align="center">
  <img src="docs/screens/search-notes.png" width="30%" alt="Подсвечено слово «портреты» в заметке Веры Ким">
  <img src="docs/screens/filter-colors.png" width="30%" alt="Оттенки визиток из коллекции">
  <img src="docs/screens/alphabet.png" width="30%" alt="Список от А до Я с переходом по буквам справа">
</p>

<p align="center">
  <img src="docs/screens/new-stack.png" width="30%" alt="Название новой стопки">
  <img src="docs/screens/stack-picker.png" width="30%" alt="Визитка в избранном и в стопке Работа">
  <img src="docs/screens/stacks.png" width="30%" alt="Меню стопок со счётчиками">
</p>

<p align="center">
  <img src="docs/screens/favorites.png" width="30%" alt="Алиса отмечена звездой">
  <img src="docs/screens/stack.png" width="30%" alt="Визитка Алисы в личной стопке Работа">
</p>

<p align="center">
  <img src="docs/screens/birthdays.png" width="30%" alt="Визитки по ближайшим дням рождения">
  <img src="docs/screens/colleagues.png" width="30%" alt="Ася Миронова в разделе Коллеги у Алисы Морозовой">
</p>

</details>

<details>
<summary>Объединение дубликатов</summary>

<p align="center">
  <img src="docs/screens/duplicates.png" width="30%" alt="У двух записей Алисы совпали имя и почта">
  <img src="docs/screens/merge-cards.png" width="30%" alt="Сравнение имени, компании, должности и почты">
  <img src="docs/screens/merge-design.png" width="30%" alt="У двух записей разные рисунки, покрытия и настройки контактов">
</p>

</details>

<details>
<summary>Профиль и личная визитка</summary>

<p align="center">
  <img src="docs/screens/profile.png" width="30%" alt="Личная визитка в профиле">
  <img src="docs/screens/my-card.png" width="30%" alt="Контактные данные и заметка в личной визитке">
  <img src="docs/screens/my-qr.png" width="30%" alt="QR-код личной визитки">
</p>

<p align="center">
  <img src="docs/screens/my-qr-fields.png" width="30%" alt="Для передачи выбрано поле «Заметки»">
  <img src="docs/screens/my-qr-scan.png" width="30%" alt="Заметка в начале формы новой визитки">
</p>

</details>

<details>
<summary>QR-коды, импорт и экспорт контактов</summary>

<p align="center">
  <img src="docs/screens/qr.png" width="30%" alt="QR-код с именем и почтой Алисы">
  <img src="docs/screens/qr-fields.png" width="30%" alt="Включены почта и компания">
  <img src="docs/screens/qr-selected.png" width="30%" alt="Обновлённый QR-код с именем, почтой и компанией">
</p>

<p align="center">
  <img src="docs/screens/scan.png" width="30%" alt="Рамка сканера и выбор изображения">
  <img src="docs/screens/scan-review.png" width="30%" alt="Форма новой визитки с данными Алисы Морозовой">
</p>

<p align="center">
  <img src="docs/screens/transfer-help.png" width="30%" alt="Подсказки по переносу контактов в Картхолдер">
  <img src="docs/screens/import-list.png" width="30%" alt="Выбор контактов для импорта">
  <img src="docs/screens/export-confirm.png" width="30%" alt="Число визиток и предупреждение о передаче заметок при экспорте">
</p>

</details>

<details>
<summary>Управление стопкой и оформление</summary>

<p align="center">
  <img src="docs/screens/wallet-move.png" width="30%" alt="Алиса перемещена на второе место, стрелки подсвечены">
  <img src="docs/screens/list-move.png" width="30%" alt="Справа от каждой строки появились точки для перетаскивания">
  <img src="docs/screens/wallet-help.png" width="30%" alt="Инструкция по управлению стопкой на телефоне и компьютере">
</p>

<p align="center">
  <img src="docs/screens/wallet-textures.png" width="30%" alt="Образцы поверхностей в профиле">
  <img src="docs/screens/wallet-glass.png" width="30%" alt="Красный оттенок стекла под визиткой Алисы">
  <img src="docs/screens/wallet-next.png" width="30%" alt="После жеста вниз карман стал синим">
</p>

<p align="center">
  <img src="docs/screens/card-finish.png" width="30%" alt="Голография на образце и шесть вариантов покрытия">
  <img src="docs/screens/card-pattern.png" width="30%" alt="Палитра, десять цветов и все 35 вариантов фона">
</p>

<p align="center">
  <img src="docs/screens/contact-display.png" width="30%" alt="Три режима показа телефона и почты в меню действий">
  <img src="docs/screens/wallet-hidden.png" width="30%" alt="На визитке Даниила остались имя, должность и компания">
</p>

</details>

<details>
<summary>Вход, знакомство с приложением и восстановление пароля</summary>

<p align="center">
  <img src="docs/screens/login.png" width="30%" alt="Ссылка Забыли пароль под полем пароля">
  <img src="docs/screens/register.png" width="30%" alt="Почта и пароль нового аккаунта">
  <img src="docs/screens/empty.png" width="30%" alt="Добавление, сканирование и импорт визиток">
</p>

<p align="center">
  <img src="docs/screens/onboarding-add.png" width="30%" alt="Как создать визитку или импортировать контакты">
  <img src="docs/screens/onboarding-stacks.png" width="30%" alt="Как добавить визитку в стопку и избранное">
  <img src="docs/screens/onboarding-qr.png" width="30%" alt="Как показать и отсканировать QR-код">
</p>

<p align="center">
  <img src="docs/screens/recovery.png" width="30%" alt="Ввод резервного кода и нового пароля">
  <img src="docs/screens/recovery-code.png" width="30%" alt="Подтверждение текущего пароля для создания кода">
</p>

<p align="center">
  <img src="docs/screens/replace-code.png" width="30%" alt="Предупреждение о замене кода">
  <img src="docs/screens/change-password.png" width="30%" alt="Смена пароля с подтверждением текущего">
</p>

</details>

<details>
<summary>Веб-демо на компьютере</summary>

<p align="center">
  <img src="docs/screens/desktop.png" width="100%" alt="Широкое окно демо после прокрутки вниз. Слева в стопке и справа в списке выбран Даниил Ветров">
</p>

</details>

## Демо в браузере

Выполните `make run-demo` из корня проекта и нажмите **Войти в демо**. Нужны Flutter 3.50+ с поддержкой Web, Python 3 и Make. Демо работает без API и сохраняет изменения в браузере.

## Запуск с сервером

1. Запустите API и PostgreSQL командой `make run` (Docker Compose) или `make run-local` (Go 1.26 и PostgreSQL 18). Адрес API по умолчанию — `http://127.0.0.1:18080`.
2. В другом терминале выполните `flutter devices` и скопируйте ID устройства. Для клиента нужен Flutter 3.50+ с Dart 3.14.
3. Запустите клиент из корня проекта командой `make run-ios IOS_DEVICE=<ID>` для симулятора iOS или `make run-android ANDROID_DEVICE=<ID>` для эмулятора Android.

Тесты — `make test`. Все команды — `make help`.
