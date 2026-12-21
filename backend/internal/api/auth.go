package api

import (
	"context"
	"errors"
	"net/http"
	"strings"

	"cardholder/backend/internal/models"
)

type authKey struct{}

type authenticated struct {
	owner string
	token string
}

func (h *handler) requireAuth(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		token, ok := bearerToken(r)
		if !ok {
			h.serviceError(w, models.ErrUnauthorized)
			return
		}
		owner, err := h.service.Authenticate(r.Context(), token)
		if err != nil {
			h.serviceError(w, err)
			return
		}
		ctx := context.WithValue(r.Context(), authKey{}, authenticated{owner: owner, token: token})
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func bearerToken(r *http.Request) (string, bool) {
	fields := strings.Fields(r.Header.Get("Authorization"))
	if len(fields) != 2 || !strings.EqualFold(fields[0], "Bearer") {
		return "", false
	}
	return fields[1], true
}

func (h *handler) register(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCredentialsBytes, models.Credentials{})
	if !ok {
		return
	}
	session, err := h.service.Register(r.Context(), input)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, session)
}

func (h *handler) login(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCredentialsBytes, models.Credentials{})
	if !ok {
		return
	}
	session, err := h.service.Login(r.Context(), input)
	if errors.Is(err, models.ErrUnauthorized) {
		w.Header().Set("WWW-Authenticate", "Bearer")
		writeError(w, http.StatusUnauthorized, "unauthorized", "Неверный email или пароль")
		return
	}
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, session)
}

func (h *handler) logout(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	if err := h.service.Logout(r.Context(), auth.token); err != nil {
		h.serviceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *handler) recoveryStatus(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	exists, err := h.service.HasRecoveryCode(r.Context(), auth.owner)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]bool{"has_code": exists})
}

func (h *handler) changePassword(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCredentialsBytes, models.PasswordChange{})
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	err := h.service.ChangePassword(r.Context(), auth.owner, auth.token, input)
	if errors.Is(err, models.ErrUnauthorized) {
		writeError(w, http.StatusForbidden, "invalid_password", "Проверьте текущий пароль")
		return
	}
	if err != nil {
		h.serviceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *handler) issueRecoveryCode(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCredentialsBytes, models.RecoveryRequest{})
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	code, err := h.service.IssueRecoveryCode(r.Context(), auth.owner, input)
	if errors.Is(err, models.ErrRecoveryExists) {
		writeError(w, http.StatusConflict, "recovery_code_exists", "Резервный код уже создан")
		return
	}
	if errors.Is(err, models.ErrUnauthorized) {
		writeError(w, http.StatusForbidden, "invalid_password", "Проверьте текущий пароль")
		return
	}
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, code)
}

func (h *handler) resetPassword(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCredentialsBytes, models.PasswordReset{})
	if !ok {
		return
	}
	code, err := h.service.ResetPassword(r.Context(), input)
	if errors.Is(err, models.ErrUnauthorized) {
		writeError(w, http.StatusForbidden, "invalid_recovery_code", "Проверьте почту и резервный код")
		return
	}
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, code)
}
