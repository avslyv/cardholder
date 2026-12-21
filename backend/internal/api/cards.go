package api

import (
	"net/http"

	"cardholder/backend/internal/models"

	"github.com/go-chi/chi/v5"
)

type cardList struct {
	Cards    []models.Card `json:"cards"`
	Personal *models.Card  `json:"personal_card,omitempty"`
}

func (h *handler) listCards(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	cards, err := h.service.ListCards(r.Context(), auth.owner)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	// Older clients only see the collection, including during bulk export.
	result := cardList{Cards: cards}
	for i := range cards {
		if cards[i].IsPersonal {
			personal := cards[i]
			result.Personal = &personal
			result.Cards = append(cards[:i], cards[i+1:]...)
			break
		}
	}
	writeJSON(w, http.StatusOK, result)
}

func (h *handler) createCard(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCardBytes, models.CardCreate{CardInput: models.CardInput{Kind: models.Person}})
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	card, err := h.service.CreateCard(r.Context(), auth.owner, input)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, card)
}

func (h *handler) updateCard(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCardBytes, models.CardUpdate{CardInput: models.CardInput{Kind: models.Person}})
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	card, err := h.service.UpdateCard(r.Context(), auth.owner, chi.URLParam(r, "id"), input)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, card)
}

func (h *handler) mergeCards(w http.ResponseWriter, r *http.Request) {
	input, ok := readJSON(w, r, maxCardBytes, models.CardMerge{CardInput: models.CardInput{Kind: models.Person}})
	if !ok {
		return
	}
	auth := r.Context().Value(authKey{}).(authenticated)
	card, err := h.service.MergeCards(r.Context(), auth.owner, chi.URLParam(r, "id"), input)
	if err != nil {
		h.serviceError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, card)
}

func (h *handler) deleteCard(w http.ResponseWriter, r *http.Request) {
	auth := r.Context().Value(authKey{}).(authenticated)
	if err := h.service.DeleteCard(r.Context(), auth.owner, chi.URLParam(r, "id")); err != nil {
		h.serviceError(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
