package api_test

import (
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"
)

func TestPersonalCard(t *testing.T) {
	checkPersonalCard(t, api.New(service.New(newTestStore(), time.Now), nil))
}

func TestPostgresPersonalCard(t *testing.T) {
	store := repository.NewPostgres(openTestDatabase(t))
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	checkPersonalCard(t, api.New(service.New(store, time.Now), nil))
}

func checkPersonalCard(t *testing.T, h http.Handler) {
	const path = "/api/v1/cards"
	owner := registerUser(t, h, "owner@example.test").Token
	other := registerUser(t, h, "other@example.test").Token
	const input = `{"is_personal":true,"full_name":"Артём","company":"МТС","position":"Lead Go","url":"https://www.linkedin.com/in/avslyv/","notes":"Студент МФТИ"}`
	create := func(token, body string) models.Card {
		t.Helper()
		res := request(h, "POST", path, newCardBody(body), token)
		requireStatus(t, res, 201)
		var card models.Card
		decode(t, res, &card)
		return card
	}
	check := func(token string, personal *models.Card, contacts ...models.Card) {
		t.Helper()
		res := request(h, "GET", path, "", token)
		requireStatus(t, res, 200)
		var data struct {
			Personal *models.Card  `json:"personal_card"`
			Cards    []models.Card `json:"cards"`
		}
		decode(t, res, &data)
		if (data.Personal == nil) != (personal == nil) || personal != nil && *data.Personal != *personal {
			t.Fatalf("unexpected personal card: %+v", data.Personal)
		}
		if data.Cards == nil || len(data.Cards) != len(contacts) {
			t.Fatalf("unexpected collection: %+v", data.Cards)
		}
		for i, card := range contacts {
			if data.Cards[i] != card {
				t.Fatalf("unexpected contact: %+v", data.Cards[i])
			}
		}
	}

	requireStatus(t, request(h, "POST", path, newCardBody(`{"is_personal":true}`), owner), 400)
	mine := create(owner, input)
	check(owner, &mine)
	check(other, nil)
	requireStatus(t, request(h, "POST", path, newCardBody(input), owner), 409)
	theirs := create(other, input)
	contact := create(owner, `{"full_name":"Артём"}`)
	check(owner, &mine, contact)
	idPath := path + "/" + mine.ID
	requireStatus(t, request(h, "PUT", idPath, input, owner), 400)
	const update = `{"full_name":"Артём","position":"Lead Go Developer"}`
	requireStatus(t, request(h, "PUT", idPath, update, other), 404)
	requireStatus(t, request(h, "DELETE", idPath, "", other), 404)
	requireStatus(t, request(h, "POST", "/api/v1/stacks", `{"name":"Работа","card_id":"`+mine.ID+`"}`, owner), 404)
	var stacks struct {
		Stacks []models.Stack `json:"stacks"`
	}
	decode(t, request(h, "GET", "/api/v1/stacks", "", owner), &stacks)
	requireStatus(t, request(h, "PUT", "/api/v1/stacks/"+stacks.Stacks[0].ID+"/cards/"+mine.ID, "", owner), 404)
	for _, pair := range [][2]models.Card{{mine, contact}, {contact, mine}} {
		keep, duplicate := pair[0], pair[1]
		body, err := json.Marshal(models.CardMerge{CardInput: keep.CardInput, DuplicateID: duplicate.ID, UpdatedAt: keep.UpdatedAt, DuplicateUpdatedAt: duplicate.UpdatedAt})
		if err != nil {
			t.Fatal(err)
		}
		requireStatus(t, request(h, "POST", path+"/"+keep.ID+"/merges", string(body), owner), 404)
	}
	res := request(h, "PUT", idPath, update, owner)
	requireStatus(t, res, 200)
	var edited models.Card
	decode(t, res, &edited)
	if edited.ID != mine.ID || edited.Position != "Lead Go Developer" {
		t.Fatal(edited)
	}
	check(owner, &edited, contact)
	requireStatus(t, request(h, "DELETE", idPath, "", owner), 204)
	check(owner, nil, contact)
	check(other, &theirs)
	create(owner, input)
}
