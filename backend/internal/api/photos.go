package api

import (
	"errors"
	"io"
	"mime"
	"net/http"
	"regexp"

	"cardholder/backend/internal/models"
	"cardholder/backend/internal/service"
	"github.com/go-chi/chi/v5"
)

var photoVersionPattern = regexp.MustCompile(`^[0-9a-f]{64}$`)

// No header means the editor saw a card without a photo.
func expectedPhotoVersion(w http.ResponseWriter, r *http.Request) (string, bool) {
	values := r.Header.Values("X-Expected-Photo-Version")
	if len(values) == 0 {
		return "", true
	}
	if len(values) != 1 || !photoVersionPattern.MatchString(values[0]) {
		writeError(w, http.StatusBadRequest, "invalid_input", "Некорректная версия фотографии")
		return "", false
	}
	return values[0], true
}

func (h *handler) getPhoto(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	photo, err := h.service.CardPhoto(r.Context(), auth.owner, chi.URLParam(r, "id"))
	if err != nil {
		h.serviceError(w, err)
		return
	}
	w.Header().Set("Content-Type", "image/jpeg")
	_, _ = w.Write(photo)
}

func (h *handler) putPhoto(w http.ResponseWriter, r *http.Request) {
	expected, ok := expectedPhotoVersion(w, r)
	if !ok {
		return
	}
	media, _, err := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if err != nil || media != "image/jpeg" {
		writeError(w, http.StatusUnsupportedMediaType, "unsupported_media_type", "Ожидается Content-Type: image/jpeg")
		return
	}
	data, err := io.ReadAll(http.MaxBytesReader(w, r.Body, service.MaxPhotoBytes))
	var tooLarge *http.MaxBytesError
	if errors.As(err, &tooLarge) {
		writeError(w, http.StatusRequestEntityTooLarge, "body_too_large", "Фото должно занимать не больше 64 КиБ")
		return
	}
	if err != nil {
		writeError(w, http.StatusBadRequest, "invalid_input", "Не удалось прочитать фотографию")
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	card, err := h.service.PutPhoto(r.Context(), auth.owner, chi.URLParam(r, "id"), expected, data)
	h.writePhotoResult(w, card, err)
}

func (h *handler) deletePhoto(w http.ResponseWriter, r *http.Request) {
	expected, ok := expectedPhotoVersion(w, r)
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	card, err := h.service.DeletePhoto(r.Context(), auth.owner, chi.URLParam(r, "id"), expected)
	h.writePhotoResult(w, card, err)
}

func (h *handler) writePhotoResult(w http.ResponseWriter, card models.Card, err error) {
	if errors.Is(err, models.ErrCardChanged) {
		writeError(w, http.StatusConflict, "card_changed", "Фото изменилось. Обновите список и откройте визитку заново")
		return
	}
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, card)
}
