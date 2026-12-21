import 'package:flutter/foundation.dart';

import '../../data/cardholder_api.dart';

typedef SavePhoto = Future<ContactCard> Function(
  ContactCard original,
  Uint8List? bytes,
);
typedef SaveFields = Future<ContactCard> Function(
  CardFields fields,
  ContactCard? original,
);

/// One editor session. Field and photo writes have independent outcomes.
/// Keep the confirmed ID for retries, even if the image response is lost.
class CardSaveController {
  CardSaveController(this.original, this._saveFields, this._savePhoto);
  final ContactCard? original;
  final SaveFields _saveFields;
  final SavePhoto _savePhoto;

  ContactCard? _confirmed;
  bool _photoUncertain = false;
  bool _missing = false;
  bool pending = false;
  ContactCard? get confirmed => _missing ? null : _confirmed;
  bool get needsPhotoDelete =>
      _photoUncertain || original?.photoVersion != null;

  String get discardMessage {
    if (_missing) return 'Визитка удалена. Изменения в форме потеряются.';
    if (_photoUncertain) {
      return 'Результат изменения фото неизвестен. Обновите визитки после выхода.';
    }
    if (_confirmed != null) {
      return 'Поля визитки сохранены. Изменения фото потеряются.';
    }
    return original == null
        ? 'Введённые данные потеряются.'
        : 'На визитке останутся прежние данные.';
  }

  Future<ContactCard> save(
    CardFields fields, {
    required bool changePhoto,
    Uint8List? photo,
  }) async {
    if (pending) throw StateError('Save already in progress');
    if (_missing) {
      throw const ApiFailure(
        'Визитка не найдена. Обновите список.',
        status: 404,
      );
    }
    pending = true;
    try {
      var card = _confirmed ?? original;
      if (card == null ||
          !mapEquals(card.fields.toJson(), fields.toJson()) ||
          (!changePhoto && _confirmed == null)) {
        try {
          card = await _saveFields(fields, card);
          _confirmed = card;
        } on ApiFailure catch (failure) {
          if (failure.status == 404) _missing = true;
          if (card == null && failure.creationUnconfirmed) {
            throw ApiFailure(
              'Нет подтверждения сохранения. Повторите попытку в этой форме. Второй экземпляр визитки не появится.',
              status: failure.status,
            );
          }
          rethrow;
        }
      }
      if (!changePhoto) return card;
      try {
        final updated = await _savePhoto(original ?? card, photo);
        _photoUncertain = false;
        return updated;
      } on ApiFailure catch (failure) {
        if (failure.status == 404) {
          _missing = true;
          _photoUncertain = false;
          throw const ApiFailure(
            'Не удалось обновить фото. Визитка не найдена. Обновите список.',
            status: 404,
          );
        }
        // A later rejection cannot rule out an earlier successful upload.
        if (failure.status == 409) _photoUncertain = false;
        if (failure.creationUnconfirmed) _photoUncertain = true;
        final fieldsResult = _confirmed == null
            ? ''
            : 'Поля визитки сохранены. ';
        final message = _photoUncertain
            ? 'Не удалось обновить фото в приложении. Сервер не подтвердил изменение. Повторите попытку.'
            : 'Не удалось обновить фото. ${failure.message}';
        throw ApiFailure('$fieldsResult$message', status: failure.status);
      }
    } finally {
      pending = false;
    }
  }
}
