package api_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/service"
)

func TestAccountCanCreateEditAndDeleteCards(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	checkCardLifecycle(t, handler)
}

func checkCardLifecycle(t *testing.T, handler http.Handler) {
	t.Helper()
	owner := registerUser(t, handler, "owner@example.com")
	first := request(handler, http.MethodPost, "/api/v1/cards",
		newCardBody(`{"full_name":" Иван Петров ","company":" Студия ","phone":"+7 900 000 00 00"}`), owner.Token)
	requireStatus(t, first, http.StatusCreated)
	var card models.Card
	decode(t, first, &card)
	if card.CreatedAt.IsZero() || !card.UpdatedAt.Equal(card.CreatedAt) {
		t.Fatalf("incorrect initial card timestamps: %+v", card)
	}
	if card.ID == "" || card.Kind != models.Person || card.FullName != "Иван Петров" || card.Company != "Студия" ||
		card.Phone != "+7 900 000 00 00" || card.Position != "" || card.Email != "" ||
		card.Icon != "badge" || card.Pattern != "waves" || card.Finish != "plain" || card.Color != "" || card.ShowContacts {
		t.Fatalf("incorrect normalized card: %+v", card)
	}

	second := request(handler, http.MethodPost, "/api/v1/cards",
		newCardBody(`{"full_name":"Маша Смирнова","email":"Masha@example.com",
		  "url":" https://studio.example/ ","address":" Москва ","birthday":"2000-02-29",
		  "social_profile":" @studio ","messenger":" Telegram @masha ","notes":" Эскизы\r\nв пятницу ",
		  "icon":"camera","color":"#11ffee","pattern":"rings","finish":" holographic ","show_contacts":true}`), owner.Token)
	requireStatus(t, second, http.StatusCreated)
	var newer models.Card
	decode(t, second, &newer)
	if newer.URL != "https://studio.example/" || newer.Address != "Москва" || newer.Birthday != "2000-02-29" ||
		newer.SocialProfile != "@studio" || newer.Messenger != "Telegram @masha" || newer.Notes != "Эскизы\nв пятницу" {
		t.Fatalf("incorrect contact details: %+v", newer)
	}
	if newer.Icon != "camera" || newer.Color != "#11FFEE" || newer.Pattern != "rings" || newer.Finish != "holographic" || !newer.ShowContacts {
		t.Fatalf("incorrect appearance on creation: %+v", newer)
	}

	organization := request(handler, http.MethodPost, "/api/v1/cards",
		newCardBody(`{"kind":"company","company":" Маяк ","notes":"Отдел продаж","icon":"emojiFox"}`), owner.Token)
	requireStatus(t, organization, http.StatusCreated)
	var org models.Card
	decode(t, organization, &org)
	if org.Kind != models.Company || org.Company != "Маяк" || org.FullName != "" || org.Notes != "Отдел продаж" || org.Icon != "emojiFox" {
		t.Fatalf("incorrect company: %+v", org)
	}
	orgPath := "/api/v1/cards/" + org.ID
	for _, kind := range []models.CardKind{models.Person, models.Company} {
		body := fmt.Sprintf(`{"kind":%q,"company":"Маяк","full_name":"Иван","position":"Директор"}`, kind)
		requireStatus(t, request(handler, http.MethodPut, orgPath, body, owner.Token), http.StatusOK)
		saved := listCards(t, handler, owner.Token)[0]
		if saved.ID != org.ID || saved.Kind != kind || saved.Company != "Маяк" || saved.FullName != "Иван" || saved.Position != "Директор" {
			t.Fatalf("incorrect card after switching kind: %+v", saved)
		}
	}
	requireStatus(t, request(handler, http.MethodDelete, orgPath, "", owner.Token), http.StatusNoContent)
	for _, invalid := range []string{
		`{"kind":"company","company":"  ","full_name":"Иван"}`,
		`{"kind":"person","company":"Маяк"}`,
		`{"kind":"other","company":"Маяк","full_name":"Иван"}`,
		`{"kind":"","full_name":"Иван"}`, `{"kind":true,"full_name":"Иван"}`,
	} {
		requireStatus(t, request(handler, http.MethodPost, "/api/v1/cards", newCardBody(invalid), owner.Token), http.StatusBadRequest)
	}

	other := registerUser(t, handler, "other@example.com")
	if cards := listCards(t, handler, other.Token); len(cards) != 0 {
		t.Fatalf("other account sees %d cards", len(cards))
	}
	path := "/api/v1/cards/" + card.ID
	payload := `{"full_name":"Иван Петров","position":"Дизайнер",
		"url":"https://example.test","address":"Казань","birthday":"1998-12-01",
		"social_profile":"@ivan","messenger":"@art","notes":"Встреча",
		"icon":"smile","color":"#123ABC","pattern":"dots","finish":"metal","show_contacts":true}`
	requireStatus(t, request(handler, http.MethodPut, path, payload, other.Token), http.StatusNotFound)
	requireStatus(t, request(handler, http.MethodDelete, path, "", other.Token), http.StatusNotFound)

	updated := request(handler, http.MethodPut, path, payload, owner.Token)
	requireStatus(t, updated, http.StatusOK)
	var modified models.Card
	decode(t, updated, &modified)
	if !modified.CreatedAt.Equal(card.CreatedAt) || !modified.UpdatedAt.After(card.UpdatedAt) {
		t.Fatalf("incorrect timestamps after editing: %+v", modified)
	}
	if modified.ID != card.ID || modified.Position != "Дизайнер" || modified.Company != "" || modified.Phone != "" ||
		modified.URL != "https://example.test" || modified.Address != "Казань" || modified.Birthday != "1998-12-01" ||
		modified.SocialProfile != "@ivan" || modified.Messenger != "@art" || modified.Notes != "Встреча" ||
		modified.Icon != "smile" || modified.Color != "#123ABC" || modified.Pattern != "dots" || modified.Finish != "metal" || !modified.ShowContacts {
		t.Fatalf("PUT must replace editable fields without changing ID: %+v", modified)
	}
	cards := listCards(t, handler, owner.Token)
	if len(cards) != 2 || cards[0] != newer || cards[1] != modified {
		t.Fatalf("cards must be listed newest first, edit must not reorder: %+v", cards)
	}
	cleared := request(handler, http.MethodPut, path, `{"full_name":"Иван Петров"}`, owner.Token)
	requireStatus(t, cleared, http.StatusOK)
	decode(t, cleared, &modified)
	if modified.CardInput != (models.CardInput{Kind: models.Person, FullName: "Иван Петров", Icon: "badge", Pattern: "waves", Finish: "plain"}) {
		t.Fatalf("PUT retained omitted fields: %+v", modified)
	}
	requireStatus(t, request(handler, http.MethodDelete, path, "", owner.Token), http.StatusNoContent)
	requireStatus(t, request(handler, http.MethodPut, path, payload, owner.Token), http.StatusNotFound)
	requireStatus(t, request(handler, http.MethodDelete, path, "", owner.Token), http.StatusNotFound)
	cards = listCards(t, handler, owner.Token)
	if len(cards) != 1 || cards[0] != newer {
		t.Fatalf("list after deletion = %+v", cards)
	}
}

func registerUser(t *testing.T, handler http.Handler, email string) models.Session {
	t.Helper()
	response := request(handler, http.MethodPost, "/api/v1/users",
		`{"email":"`+email+`","password":"a long passphrase"}`, "")
	requireStatus(t, response, http.StatusCreated)
	var session models.Session
	decode(t, response, &session)
	return session
}

func listCards(t *testing.T, handler http.Handler, token string) []models.Card {
	t.Helper()
	response := request(handler, http.MethodGet, "/api/v1/cards", "", token)
	requireStatus(t, response, http.StatusOK)
	var list struct {
		Cards []models.Card `json:"cards"`
	}
	decode(t, response, &list)
	return list.Cards
}

func (s *testStore) ListCards(_ context.Context, owner string) ([]models.Card, error) {
	return append([]models.Card{}, s.cards[owner]...), nil
}

func (s *testStore) CreateCard(_ context.Context, owner string, input models.CardCreate) (models.Card, error) {
	for account, cards := range s.cards {
		for _, existing := range cards {
			if existing.ID != input.ID {
				continue
			}
			if owner == account && existing.CardInput == input.CardInput && existing.IsPersonal == input.IsPersonal {
				return existing, nil
			}
			return models.Card{}, models.ErrCardIDConflict
		}
	}
	if input.IsPersonal {
		for _, existing := range s.cards[owner] {
			if existing.IsPersonal {
				return models.Card{}, models.ErrPersonalCardExists
			}
		}
	}
	now := time.Now()
	card := models.Card{
		ID: input.ID, CardInput: input.CardInput, IsPersonal: input.IsPersonal,
		CreatedAt: now, UpdatedAt: now,
	}
	s.cards[owner] = append([]models.Card{card}, s.cards[owner]...)
	return card, nil
}

func (s *testStore) UpdateCard(_ context.Context, owner, id string, input models.CardUpdate) (models.Card, error) {
	for i, card := range s.cards[owner] {
		if card.ID == id {
			if input.ExpectedUpdatedAt != nil && !card.UpdatedAt.Equal(*input.ExpectedUpdatedAt) {
				return models.Card{}, models.ErrCardChanged
			}
			card.CardInput = input.CardInput
			card.UpdatedAt = time.Now()
			s.cards[owner][i] = card
			return card, nil
		}
	}
	return models.Card{}, models.ErrCardNotFound
}

func (s *testStore) DeleteCard(ctx context.Context, owner, id string) error {
	for i, card := range s.cards[owner] {
		if card.ID == id {
			for _, stack := range s.stacks[owner] {
				_ = s.SetMembership(ctx, owner, stack.ID, id, false)
			}
			s.cards[owner] = append(s.cards[owner][:i], s.cards[owner][i+1:]...)
			return nil
		}
	}
	return models.ErrCardNotFound
}

func TestCardValidationUsesCharacterLength(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	owner := registerUser(t, handler, "owner@example.com")

	for _, test := range []struct {
		name         string
		input        models.CardInput
		expectedCode int
	}{
		{"required name", models.CardInput{FullName: "   "}, http.StatusBadRequest},
		{"long name", models.CardInput{FullName: strings.Repeat("Я", 121)}, http.StatusBadRequest},
		{"long company", models.CardInput{FullName: "Аня", Company: strings.Repeat("Я", 121)}, http.StatusBadRequest},
		{"long job", models.CardInput{FullName: "Аня", Position: strings.Repeat("Я", 121)}, http.StatusBadRequest},
		{"long phone", models.CardInput{FullName: "Аня", Phone: strings.Repeat("0", 33)}, http.StatusBadRequest},
		{"bad email", models.CardInput{FullName: "Аня", Email: "invalid"}, http.StatusBadRequest},
		{"url scheme", models.CardInput{FullName: "Аня", URL: "javascript:alert(1)"}, http.StatusBadRequest},
		{"url host", models.CardInput{FullName: "Аня", URL: "https://"}, http.StatusBadRequest},
		{"url spaces", models.CardInput{FullName: "Аня", URL: "https://example.test/a b"}, http.StatusBadRequest},
		{"empty URL credentials", models.CardInput{FullName: "Аня", URL: "https://@example.org"}, http.StatusBadRequest},
		{"broken URL query", models.CardInput{FullName: "Аня", URL: "https://example.org?q=10%"}, http.StatusBadRequest},
		{"broken URL hex", models.CardInput{FullName: "Аня", URL: "https://example.org?q=%GG"}, http.StatusBadRequest},
		{"long url", models.CardInput{FullName: "Аня", URL: "https://a/" + strings.Repeat("x", 2039)}, http.StatusBadRequest},
		{"long address", models.CardInput{FullName: "Аня", Address: strings.Repeat("Я", 513)}, http.StatusBadRequest},
		{"long social", models.CardInput{FullName: "Аня", SocialProfile: strings.Repeat("Я", 513)}, http.StatusBadRequest},
		{"long messenger", models.CardInput{FullName: "Аня", Messenger: strings.Repeat("Я", 513)}, http.StatusBadRequest},
		{"long notes", models.CardInput{FullName: "Аня", Notes: strings.Repeat("Я", 2001)}, http.StatusBadRequest},
		{"notes control", models.CardInput{FullName: "Аня", Notes: "а\x00б"}, http.StatusBadRequest},
		{"invalid birthday", models.CardInput{FullName: "Аня", Birthday: "2023-02-29"}, http.StatusBadRequest},
		{"year zero", models.CardInput{FullName: "Аня", Birthday: "0000-01-01"}, http.StatusBadRequest},
		{"future birthday", models.CardInput{FullName: "Аня", Birthday: "2999-01-01"}, http.StatusBadRequest},
		{"unknown icon", models.CardInput{FullName: "Аня", Icon: "missing"}, http.StatusBadRequest},
		{"unknown emoji", models.CardInput{FullName: "Аня", Icon: "emojiMissing"}, http.StatusBadRequest},
		{"unknown pattern", models.CardInput{FullName: "Аня", Pattern: "unknown"}, http.StatusBadRequest},
		{"unknown finish", models.CardInput{FullName: "Аня", Finish: "unknown"}, http.StatusBadRequest},
		{"invalid color", models.CardInput{FullName: "Аня", Color: "#FFFFFG"}, http.StatusBadRequest},
		{"transparent color", models.CardInput{FullName: "Аня", Color: "#00FFFFFF"}, http.StatusBadRequest},
		{"embedded control", models.CardInput{FullName: "А\x00ня"}, http.StatusBadRequest},
		{"maximum characters", models.CardInput{
			FullName:      strings.Repeat("Я", 120),
			Company:       strings.Repeat("Я", 120),
			Position:      strings.Repeat("Я", 120),
			Phone:         strings.Repeat("0", 32),
			URL:           "http://a/" + strings.Repeat("x", 2039),
			Birthday:      "0001-01-01",
			Address:       strings.Repeat("Я", 512),
			SocialProfile: strings.Repeat("Я", 512),
			Messenger:     strings.Repeat("Я", 512),
			Notes:         strings.Repeat("🌿", 2000),
		}, http.StatusCreated},
	} {
		t.Run(test.name, func(t *testing.T) {
			body, err := json.Marshal(test.input)
			if err != nil {
				t.Fatal(err)
			}
			requireStatus(t,
				request(handler, http.MethodPost, "/api/v1/cards", newCardBody(string(body)), owner.Token),
				test.expectedCode)
		})
	}

	const invalidPath = "/api/v1/cards/not-a-uuid"
	requireStatus(t, request(handler, http.MethodDelete, invalidPath, "", owner.Token), http.StatusBadRequest)
	requireStatus(t, request(handler, http.MethodPut, invalidPath, `{"full_name":"Аня"}`, owner.Token), http.StatusBadRequest)

	card := listCards(t, handler, owner.Token)[0]
	requireStatus(t, request(handler, http.MethodPut, "/api/v1/cards/"+card.ID, `{"full_name":" "}`, owner.Token), http.StatusBadRequest)
	if cards := listCards(t, handler, owner.Token); len(cards) != 1 || cards[0] != card {
		t.Fatalf("invalid input modified card state: %+v", cards)
	}
}

func TestRejectAmbiguousCardInput(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	owner := registerUser(t, handler, "owner@example.com")
	for name, body := range map[string]string{
		"null":             `{"full_name":"Иван","phone":null}`,
		"client timestamp": `{"full_name":"Иван","created_at":"2020-01-01T00:00:00Z"}`,
		"null switch":      `{"full_name":"Иван","show_contacts":null}`,
		"string switch":    `{"full_name":"Иван","show_contacts":"true"}`,
		"boolean phone":    `{"full_name":"Иван","phone":false}`,
		"duplicate switch": `{"full_name":"Иван","show_contacts":true,"show_contacts":false}`,
		"duplicate":        `{"full_name":"Иван","full_name":"Пётр"}`,
		"alias":            `{"FULL_NAME":"Иван"}`,
		"invalid domain":   `{"full_name":"Иван","email":"a@-org.ru"}`,
		"underscore":       `{"full_name":"Иван","email":"a@bad_org.ru"}`,
	} {
		t.Run(name, func(t *testing.T) {
			requireStatus(t, request(handler, http.MethodPost, "/api/v1/cards", newCardBody(body), owner.Token), http.StatusBadRequest)
		})
	}
	if len(listCards(t, handler, owner.Token)) != 0 {
		t.Fatal("invalid cards persisted")
	}
}
