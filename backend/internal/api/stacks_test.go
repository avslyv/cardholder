package api_test

import (
	"context"
	"fmt"
	"net/http"
	"slices"
	"strings"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"
)

func (s *testStore) stackID() string {
	s.nextStack++
	return fmt.Sprintf("10000000-0000-4000-8000-%012d", s.nextStack)
}

func (s *testStore) ListStacks(_ context.Context, owner string) ([]models.Stack, error) {
	return s.stacks[owner], nil
}
func (s *testStore) stack(owner, id string) (*models.Stack, error) {
	for i, stack := range s.stacks[owner] {
		if stack.ID == id {
			return &s.stacks[owner][i], nil
		}
	}
	return nil, models.ErrStackNotFound
}
func (s *testStore) CreateStack(ctx context.Context, owner, name, cardID string) (models.Stack, error) {
	for _, stack := range s.stacks[owner] {
		if strings.EqualFold(stack.Name, name) {
			return models.Stack{}, models.ErrStackNameTaken
		}
	}
	stack := models.Stack{ID: s.stackID(), Name: name, CardIDs: []string{}}
	if cardID != "" {
		if !s.hasCard(owner, cardID) {
			return models.Stack{}, models.ErrCardNotFound
		}
		stack.CardIDs = append(stack.CardIDs, cardID)
	}
	s.stacks[owner] = append(s.stacks[owner], stack)
	return stack, nil
}
func (s *testStore) RenameStack(_ context.Context, owner, id, name string) error {
	stack, err := s.stack(owner, id)
	if err != nil {
		return err
	}
	if stack.IsFavorites {
		return models.ErrStackProtected
	}
	for _, other := range s.stacks[owner] {
		if other.ID != id && strings.EqualFold(other.Name, name) {
			return models.ErrStackNameTaken
		}
	}
	stack.Name = name
	return nil
}
func (s *testStore) DeleteStack(_ context.Context, owner, id string) error {
	stack, err := s.stack(owner, id)
	if err != nil {
		return err
	}
	if stack.IsFavorites {
		return models.ErrStackProtected
	}
	s.stacks[owner] = slices.DeleteFunc(s.stacks[owner], func(v models.Stack) bool { return v.ID == id })
	return nil
}
func (s *testStore) hasCard(owner, id string) bool {
	return slices.ContainsFunc(s.cards[owner], func(v models.Card) bool { return v.ID == id && !v.IsPersonal })
}
func (s *testStore) SetMembership(_ context.Context, owner, stackID, cardID string, present bool) error {
	stack, err := s.stack(owner, stackID)
	if err != nil {
		return err
	}
	if !s.hasCard(owner, cardID) {
		return models.ErrCardNotFound
	}
	if present && !slices.Contains(stack.CardIDs, cardID) {
		stack.CardIDs = append(stack.CardIDs, cardID)
	}
	if !present {
		stack.CardIDs = slices.DeleteFunc(stack.CardIDs, func(id string) bool { return id == cardID })
	}
	return nil
}

func TestStacks(t *testing.T) {
	checkStacks(t, api.New(service.New(newTestStore(), time.Now), nil))
}

func TestPostgresStacks(t *testing.T) {
	pool := openTestDatabase(t)
	store := repository.NewPostgres(pool)
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	checkStacks(t, api.New(service.New(store, time.Now), nil))
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	var count int
	if err := pool.QueryRow(t.Context(), "SELECT count(*) FROM stacks WHERE is_favorites").Scan(&count); err != nil || count != 2 {
		t.Fatalf("favorites after restart: %d, %v", count, err)
	}
	if _, err := pool.Exec(t.Context(), `INSERT INTO stack_cards (user_id,stack_id,card_id)
 SELECT s.user_id,s.id,c.id FROM stacks s JOIN cards c ON s.user_id<>c.user_id LIMIT 1`); err == nil {
		t.Fatal("cross-account foreign key accepted")
	}
}

func checkStacks(t *testing.T, h http.Handler) {
	t.Helper()
	owner := registerUser(t, h, "owner@example.com").Token
	other := registerUser(t, h, "other@example.com").Token
	const path = "/api/v1/stacks"
	list := func(token string) []models.Stack {
		t.Helper()
		res := request(h, "GET", path, "", token)
		requireStatus(t, res, 200)
		var data struct {
			Stacks []models.Stack `json:"stacks"`
		}
		decode(t, res, &data)
		return data.Stacks
	}
	requireStatus(t, request(h, "GET", path, "", ""), 401)
	stacks := list(owner)
	if len(stacks) != 1 || !stacks[0].IsFavorites || stacks[0].Name != "Избранное" || stacks[0].CardIDs == nil {
		t.Fatalf("bad default: %+v", stacks)
	}
	fav := path + "/" + stacks[0].ID
	const rename = `{"name":"Новая"}`
	requireStatus(t, request(h, "PUT", fav, rename, owner), 403)
	requireStatus(t, request(h, "DELETE", fav, "", owner), 403)
	for _, body := range []string{`{"name":" "}`, `{"name":"a\nb"}`, `{"name":"` + strings.Repeat("ю", 61) + `"}`, `{"name":"Для работы","card_id":"bad"}`, `{"name":"test","is_favorites":true}`} {
		requireStatus(t, request(h, "POST", path, body, owner), 400)
	}
	for _, name := range []string{"избранное", " Все визитки "} {
		requireStatus(t, request(h, "POST", path, `{"name":"`+name+`"}`, owner), 409)
	}
	requireStatus(t, request(h, "DELETE", path+"/bad", "", owner), 400)
	requireStatus(t, request(h, "PUT", fav+"/cards/bad", "", owner), 400)
	create := func(token string) string {
		res := request(h, "POST", "/api/v1/cards", newCardBody(`{"full_name":"Иван"}`), token)
		requireStatus(t, res, 201)
		var c models.Card
		decode(t, res, &c)
		return c.ID
	}
	id, foreign := create(owner), create(other)
	body := `{"name":" Работа ","card_id":"` + id + `"}`
	requireStatus(t, request(h, "POST", path, body, other), 404)
	if len(list(other)) != 1 {
		t.Fatal("failed create left a stack")
	}
	requireStatus(t, request(h, "POST", path, `{"name":"`+strings.Repeat("ю", 60)+`"}`, other), 201)
	res := request(h, "POST", path, body, owner)
	requireStatus(t, res, 201)
	var stack models.Stack
	decode(t, res, &stack)
	if stack.Name != "Работа" || stack.IsFavorites || !slices.Equal(stack.CardIDs, []string{id}) {
		t.Fatalf("bad new stack: %+v", stack)
	}
	custom := path + "/" + stack.ID
	requireStatus(t, request(h, "POST", path, `{"name":"работа"}`, owner), 409)
	requireStatus(t, request(h, "POST", path, `{"name":"работа"}`, other), 201)
	requireStatus(t, request(h, "PUT", custom, rename, other), 404)
	requireStatus(t, request(h, "DELETE", custom, "", other), 404)
	for _, method := range []string{"PUT", "DELETE"} {
		requireStatus(t, request(h, method, custom+"/cards/"+foreign, "", owner), 404)
		requireStatus(t, request(h, method, custom+"/cards/"+foreign, "", other), 404)
	}
	for range 2 {
		requireStatus(t, request(h, "PUT", fav+"/cards/"+id, "", owner), 204)
	}
	requireStatus(t, request(h, "PUT", custom, rename, owner), 204)
	stacks = list(owner)
	if len(stacks) != 2 || stacks[1].Name != "Новая" || !slices.Equal(stacks[0].CardIDs, []string{id}) || !slices.Equal(stacks[1].CardIDs, []string{id}) {
		t.Fatalf("bad memberships: %+v", stacks)
	}
	for range 2 {
		requireStatus(t, request(h, "DELETE", fav+"/cards/"+id, "", owner), 204)
	}
	stacks = list(owner)
	if len(stacks[0].CardIDs) != 0 || len(stacks[1].CardIDs) != 1 {
		t.Fatalf("wrong removal: %+v", stacks)
	}
	requireStatus(t, request(h, "DELETE", custom, "", owner), 204)
	if len(list(owner)) != 1 || len(listCards(t, h, owner)) != 1 {
		t.Fatal("deleting stack should preserve card")
	}
	requireStatus(t, request(h, "PUT", fav+"/cards/"+id, "", owner), 204)
	requireStatus(t, request(h, "DELETE", "/api/v1/cards/"+id, "", owner), 204)
	if len(list(owner)[0].CardIDs) != 0 {
		t.Fatal("deleted card remains in favorites")
	}
}
