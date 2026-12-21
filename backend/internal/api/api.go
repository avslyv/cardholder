package api

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"mime"
	"net/http"
	"strings"
	"unicode/utf8"

	"cardholder/backend/internal/models"
	"cardholder/backend/internal/service"

	"github.com/go-chi/chi/v5"
)

const (
	maxCredentialsBytes = 8 * 1024
	maxCardBytes        = 32 * 1024
)

type handler struct {
	service *service.Service
	log     *slog.Logger
}

func New(svc *service.Service, logger *slog.Logger) http.Handler {
	if logger == nil {
		logger = slog.Default()
	}
	h := &handler{service: svc, log: logger}
	r := chi.NewRouter()
	r.Use(noStore)
	r.NotFound(func(w http.ResponseWriter, _ *http.Request) {
		writeError(w, http.StatusNotFound, "not_found", "Ресурс не найден")
	})
	r.MethodNotAllowed(methodNotAllowed(r))
	limiter := &credentialLimiter{}
	r.With(limiter.limit).Post("/api/v1/users", h.register)
	r.With(limiter.limit).Post("/api/v1/sessions", h.login)
	r.With(limiter.limit).Post("/api/v1/password-resets", h.resetPassword)
	r.Group(func(r chi.Router) {
		r.Use(h.requireAuth)
		r.Get("/api/v1/recovery-codes", h.recoveryStatus)
		r.With(limiter.limit).Post("/api/v1/recovery-codes", h.issueRecoveryCode)
		r.With(limiter.limit).Put("/api/v1/password", h.changePassword)
		r.Delete("/api/v1/sessions/current", h.logout)
		r.Get("/api/v1/stacks", h.listStacks)
		r.Post("/api/v1/stacks", h.createStack)
		r.Put("/api/v1/stacks/{stackId}", h.renameStack)
		r.Delete("/api/v1/stacks/{stackId}", h.deleteStack)
		r.Put("/api/v1/stacks/{stackId}/cards/{id}", h.setMembership)
		r.Delete("/api/v1/stacks/{stackId}/cards/{id}", h.setMembership)
		r.Get("/api/v1/cards", h.listCards)
		r.Post("/api/v1/cards", h.createCard)
		r.Post("/api/v1/cards/{id}/merges", h.mergeCards)
		r.Put("/api/v1/cards/{id}", h.updateCard)
		r.Delete("/api/v1/cards/{id}", h.deleteCard)
		r.Get("/api/v1/cards/{id}/photo", h.getPhoto)
		r.Put("/api/v1/cards/{id}/photo", h.putPhoto)
		r.Delete("/api/v1/cards/{id}/photo", h.deletePhoto)
	})
	return r
}

func noStore(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		next.ServeHTTP(w, r)
	})
}

func methodNotAllowed(router chi.Router) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		methods := []string{http.MethodGet, http.MethodPost, http.MethodPut, http.MethodDelete}
		allowed := make([]string, 0, len(methods))
		for _, method := range methods {
			if router.Match(chi.NewRouteContext(), method, r.URL.Path) {
				allowed = append(allowed, method)
			}
		}
		w.Header().Set("Allow", strings.Join(allowed, ", "))
		writeError(w, http.StatusMethodNotAllowed, "method_not_allowed", "Метод запроса не поддерживается")
	}
}

type errorBody struct {
	Error errorDetails `json:"error"`
}

type errorDetails struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, errorBody{Error: errorDetails{Code: code, Message: message}})
}

func writeJSON(w http.ResponseWriter, status int, data any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(data)
}

func (h *handler) serviceError(w http.ResponseWriter, err error) {
	var invalid models.InputError
	switch {
	case errors.As(err, &invalid):
		writeError(w, http.StatusBadRequest, "invalid_input", string(invalid))
	case errors.Is(err, models.ErrStackNotFound):
		writeError(w, http.StatusNotFound, "stack_not_found", "Стопка не найдена")
	case errors.Is(err, models.ErrStackNameTaken):
		writeError(w, http.StatusConflict, "stack_name_taken", "Стопка с таким названием уже есть")
	case errors.Is(err, models.ErrStackProtected):
		writeError(w, http.StatusForbidden, "protected_stack", "Избранное нельзя переименовать или удалить")
	case errors.Is(err, models.ErrPersonalCardExists):
		writeError(w, http.StatusConflict, "personal_card_exists", "Личная визитка уже создана. Обновите список визиток")
	case errors.Is(err, models.ErrPhotoNotFound):
		writeError(w, http.StatusNotFound, "photo_not_found", "Фото не найдено")
	case errors.Is(err, models.ErrCardIDConflict):
		writeError(w, http.StatusConflict, "card_id_conflict", "Идентификатор визитки занят. Обновите список")
	case errors.Is(err, models.ErrCardChanged):
		writeError(w, http.StatusConflict, "card_changed", "Визитки изменились. Обновите список и сравните их заново")
	case errors.Is(err, models.ErrCardNotFound):
		writeError(w, http.StatusNotFound, "card_not_found", "Визитка не найдена")
	case errors.Is(err, models.ErrUnauthorized):
		w.Header().Set("WWW-Authenticate", "Bearer")
		writeError(w, http.StatusUnauthorized, "unauthorized", "Войдите в аккаунт")
	case errors.Is(err, models.ErrEmailTaken):
		writeError(w, http.StatusConflict, "email_taken", "Этот email уже зарегистрирован")
	default:
		h.log.Error("request failed", "error", err)
		writeError(w, http.StatusInternalServerError, "internal_error", "Не удалось выполнить запрос")
	}
}

func readJSON[T any](w http.ResponseWriter, r *http.Request, maxBodyBytes int64, value T) (T, bool) {
	contentType, _, err := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if err != nil || contentType != "application/json" {
		writeError(w, http.StatusUnsupportedMediaType, "unsupported_media_type", "Ожидается Content-Type: application/json")
		return value, false
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxBodyBytes))
	var tooLarge *http.MaxBytesError
	if errors.As(err, &tooLarge) {
		writeError(w, http.StatusRequestEntityTooLarge, "body_too_large", "Слишком большой запрос")
		return value, false
	}
	body = bytes.TrimSpace(body)
	if err == nil && utf8.Valid(body) && scalarObject(body) {
		reader := json.NewDecoder(bytes.NewReader(body))
		reader.DisallowUnknownFields()
		if err := reader.Decode(&value); err == nil && reader.Decode(new(any)) == io.EOF {
			return value, true
		}
	}
	writeError(w, http.StatusBadRequest, "invalid_input", "Передайте один корректный JSON-объект")
	return value, false
}

// The typed decoder checks field types but accepts null, case-insensitive
// aliases and repeated keys (last value wins).
func scalarObject(body []byte) bool {
	d := json.NewDecoder(bytes.NewReader(body))
	if start, err := d.Token(); err != nil || start != json.Delim('{') {
		return false
	}
	seen := make(map[string]bool)
	for d.More() {
		key, err := d.Token()
		name, ok := key.(string)
		if err != nil || !ok || seen[name] || strings.ToLower(name) != name {
			return false
		}
		seen[name] = true
		value, err := d.Token()
		if err != nil {
			return false
		}
		switch value.(type) {
		case string, bool:
		default:
			return false
		}
	}
	// The typed decoder checks closing delimiters and the complete schema.
	return true
}
