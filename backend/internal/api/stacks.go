package api

import (
	"net/http"

	"cardholder/backend/internal/models"

	"github.com/go-chi/chi/v5"
)

const maxStackBytes = 2048

func (h *handler) listStacks(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	stacks, err := h.service.ListStacks(r.Context(), auth.owner)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string][]models.Stack{"stacks": stacks})
}

func (h *handler) createStack(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxStackBytes, struct {
		Name   string  `json:"name"`
		CardID *string `json:"card_id"`
	}{})
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	stack, err := h.service.CreateStack(r.Context(), auth.owner, input.Name, input.CardID)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, stack)
}

func (h *handler) renameStack(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxStackBytes, struct {
		Name string `json:"name"`
	}{})
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	if err := h.service.RenameStack(r.Context(), auth.owner, chi.URLParam(r, "stackId"), input.Name); err != nil {
		h.serviceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *handler) deleteStack(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	if err := h.service.DeleteStack(r.Context(), auth.owner, chi.URLParam(r, "stackId")); err != nil {
		h.serviceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *handler) setMembership(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	if err := h.service.SetMembership(r.Context(), auth.owner, chi.URLParam(r, "stackId"),
		chi.URLParam(r, "id"), r.Method == http.MethodPut); err != nil {
		h.serviceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
