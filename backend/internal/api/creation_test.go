package api_test

import (
	"fmt"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"
)

var testCardNumber atomic.Uint64

// Add an explicit UUID without re-encoding JSON (including duplicate-key fixtures).
func newCardBody(body string) string {
	return fmt.Sprintf(`{"id":"00000000-0000-4000-8000-%012x",`, testCardNumber.Add(1)) + body[1:]
}

func TestPostgresCreationRetries(t *testing.T) {
	db := openTestDatabase(t)
	store := repository.NewPostgres(db)
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	h := api.New(service.New(store, time.Now), nil)
	owner := registerUser(t, h, "owner@example.test")
	other := registerUser(t, h, "other@example.test")
	const path = "/api/v1/cards"
	const id = "648a4d5e-25d5-4db4-bd45-9db48c3c6024"
	const body = `{"id":"` + id + `","full_name":"Иван"}`
	create := func(token, payload string) *httptest.ResponseRecorder {
		return request(h, "POST", path, payload, token)
	}
	for _, invalid := range []string{
		`{"full_name":"Иван"}`, `{"id":null,"full_name":"Иван"}`,
		`{"id":"bad","full_name":"Иван"}`, strings.Replace(body, "-4db4-", "-1db4-", 1),
		strings.Replace(body, "-bd45-", "-0d45-", 1),
	} {
		requireStatus(t, create(owner.Token, invalid), 400)
	}
	responses := make(chan *httptest.ResponseRecorder, 8)
	for range cap(responses) {
		go func() { responses <- create(owner.Token, body) }()
	}
	var first models.Card
	for range cap(responses) {
		r := <-responses
		requireStatus(t, r, 201)
		var saved models.Card
		decode(t, r, &saved)
		if saved.ID != id || (first.ID != "" && first != saved) {
			t.Fatal("different responses to the same creation")
		}
		first = saved
	}
	if len(listCards(t, h, owner.Token)) != 1 {
		t.Fatal("duplicate cards")
	}
	requireStatus(t, create(owner.Token, strings.Replace(body, id, strings.ToUpper(id), 1)), 201)
	for _, response := range []*httptest.ResponseRecorder{
		create(other.Token, body),
		create(owner.Token, strings.Replace(body, "Иван", "Ольга", 1)),
		create(owner.Token, strings.Replace(body, "{", `{"is_personal":true,`, 1)),
	} {
		requireStatus(t, response, 409)
		if !strings.Contains(response.Body.String(), "card_id_conflict") || strings.Contains(response.Body.String(), "Иван") {
			t.Fatalf("unexpected conflict: %s", response.Body)
		}
	}
	if len(listCards(t, h, other.Token)) != 0 {
		t.Fatal("foreign UUID created a card")
	}
	single := path + "/" + first.ID
	requireStatus(t, request(h, "PUT", single, body, owner.Token), 400)
	update := `{"full_name":"Анна","expected_updated_at":"` + first.UpdatedAt.Format(time.RFC3339Nano) + `"}`
	requireStatus(t, request(h, "PUT", single, update, owner.Token), 200)
	requireStatus(t, request(h, "PUT", single, update, owner.Token), 409)
	requireStatus(t, request(h, "PUT", single, update, other.Token), 404)
	requireStatus(t, create(owner.Token, body), 409)
	requireStatus(t, request(h, "DELETE", single, "", owner.Token), 204)
	// Deletion frees the primary key. A late POST now creates a fresh card.
	requireStatus(t, create(owner.Token, body), 201)
	if got := listCards(t, h, owner.Token); len(got) != 1 || got[0].ID != id || got[0].FullName != "Иван" {
		t.Fatalf("bad recreation: %+v", got)
	}
	const profile = `{"id":"448a4d5e-25d5-4db4-bd45-9db48c3c6024","is_personal":true,"full_name":"Я"}`
	requireStatus(t, create(owner.Token, profile), 201)
	requireStatus(t, create(owner.Token, profile), 201)
	requireStatus(t, create(owner.Token, strings.Replace(profile, "448a", "558a", 1)), 409)
}
