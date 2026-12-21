package api_test

import (
	"context"
	"encoding/json"
	"net/http"
	"slices"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"
)

func (s *testStore) MergeCards(ctx context.Context, owner, id string, m models.CardMerge) (models.Card, error) {
	if !s.hasCard(owner, id) || !s.hasCard(owner, m.DuplicateID) {
		return models.Card{}, models.ErrCardNotFound
	}
	for _, c := range s.cards[owner] {
		if c.ID == id && (!c.UpdatedAt.Equal(m.UpdatedAt) || c.Kind != m.Kind) || c.ID == m.DuplicateID && (!c.UpdatedAt.Equal(m.DuplicateUpdatedAt) || c.Kind != m.Kind) {
			return models.Card{}, models.ErrCardChanged
		}
	}
	for _, stack := range s.stacks[owner] {
		if slices.Contains(stack.CardIDs, m.DuplicateID) {
			_ = s.SetMembership(ctx, owner, stack.ID, id, true)
		}
	}
	if err := s.DeleteCard(ctx, owner, m.DuplicateID); err != nil {
		return models.Card{}, err
	}
	return s.UpdateCard(ctx, owner, id, models.CardUpdate{CardInput: m.CardInput})
}

func TestMergeCards(t *testing.T) { checkMerge(t, api.New(service.New(newTestStore(), time.Now), nil)) }
func TestPostgresMergeCards(t *testing.T) {
	store := repository.NewPostgres(openTestDatabase(t))
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	checkMerge(t, api.New(service.New(store, time.Now), nil))
}

func checkMerge(t *testing.T, h http.Handler) {
	t.Helper()
	owner := registerUser(t, h, "owner@example.com").Token
	other := registerUser(t, h, "other@example.com").Token
	create := func(token string) models.Card {
		res := request(h, "POST", "/api/v1/cards", newCardBody(`{"full_name":"Алла"}`), token)
		requireStatus(t, res, 201)
		var c models.Card
		decode(t, res, &c)
		return c
	}
	first, second, foreign := create(owner), create(owner), create(other)
	stacks := func() []models.Stack {
		res := request(h, "GET", "/api/v1/stacks", "", owner)
		requireStatus(t, res, 200)
		var data struct {
			Stacks []models.Stack `json:"stacks"`
		}
		decode(t, res, &data)
		return data.Stacks
	}
	requireStatus(t, request(h, "POST", "/api/v1/stacks", `{"name":"Работа","card_id":"`+first.ID+`"}`, owner), 201)
	for _, s := range stacks() {
		requireStatus(t, request(h, "PUT", "/api/v1/stacks/"+s.ID+"/cards/"+second.ID, "", owner), 204)
	}
	path := "/api/v1/cards/" + first.ID + "/merges"
	submit := func(c models.Card, status int) {
		t.Helper()
		body, err := json.Marshal(models.CardMerge{CardInput: models.CardInput{FullName: " Алла Орлова ", ShowContacts: true}, DuplicateID: c.ID, UpdatedAt: first.UpdatedAt, DuplicateUpdatedAt: c.UpdatedAt})
		if err != nil {
			t.Fatal(err)
		}
		requireStatus(t, request(h, "POST", path, string(body), owner), status)
	}
	requireStatus(t, request(h, "POST", path, "{}", ""), 401)
	requireStatus(t, request(h, "POST", path, "{}", owner), 400)
	submit(first, 400)
	submit(foreign, 404)
	stale := second
	stale.UpdatedAt = stale.UpdatedAt.Add(time.Second)
	submit(stale, 409)
	if cards := listCards(t, h, owner); len(cards) != 2 || cards[0].FullName != "Алла" || cards[1].FullName != "Алла" {
		t.Fatal(cards)
	}
	submit(second, 200)
	submit(second, 404)
	if cards := listCards(t, h, owner); len(cards) != 1 || cards[0].ID != first.ID || cards[0].FullName != "Алла Орлова" || !cards[0].ShowContacts {
		t.Fatal(cards)
	}
	if cards := listCards(t, h, other); len(cards) != 1 || cards[0].ID != foreign.ID {
		t.Fatal(cards)
	}
	for _, s := range stacks() {
		if !slices.Equal(s.CardIDs, []string{first.ID}) {
			t.Fatal(s)
		}
	}
}
