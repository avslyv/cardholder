package api_test

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"
)

func (s *testStore) HasRecoveryCode(_ context.Context, owner string) (bool, error) {
	_, exists := s.codes[owner]
	return exists, nil
}

func (s *testStore) SetRecoveryCode(_ context.Context, user models.User, digest []byte, replace bool) error {
	if !replace && s.codes[user.Email] != "" {
		return models.ErrRecoveryExists
	}
	s.codes[user.Email] = string(digest)
	return nil
}

func (s *testStore) ChangePassword(_ context.Context, user models.User, passwordHash string, keepSession []byte) error {
	user.PasswordHash = passwordHash
	s.users[user.Email] = user
	for token, session := range s.sessions {
		if session.userID == user.ID && token != string(keepSession) {
			delete(s.sessions, token)
		}
	}
	return nil
}

func (s *testStore) ResetPassword(_ context.Context, email, passwordHash string, digest, replacement []byte) error {
	if s.codes[email] != string(digest) {
		return models.ErrUnauthorized
	}
	user := s.users[email]
	user.PasswordHash = passwordHash
	s.users[email] = user
	s.codes[email] = string(replacement)
	for token, session := range s.sessions {
		if session.userID == user.ID {
			delete(s.sessions, token)
		}
	}
	return nil
}

const (
	issuePath      = "/api/v1/recovery-codes"
	resetPath      = "/api/v1/password-resets"
	oldCredentials = `{"email":"owner@example.com","password":"a long passphrase"}`
)

func issueCode(t *testing.T, handler http.Handler, token string) string {
	t.Helper()
	response := request(handler, http.MethodPost, issuePath, oldCredentials, token)
	requireStatus(t, response, http.StatusCreated)
	var code models.RecoveryCode
	decode(t, response, &code)
	if len(code.Code) != 24 || response.Header().Get("Cache-Control") != "no-store" {
		t.Fatal("expected a non-cacheable recovery code")
	}
	return code.Code
}

func resetBody(code string) string {
	return fmt.Sprintf(`{"email":" OWNER@EXAMPLE.COM ","code":%q,"password":"new password"}`, code)
}

func TestRecoveryRequiresOwnerAndPassword(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	owner := registerUser(t, handler, "owner@example.com")
	other := registerUser(t, handler, "other@example.com")
	requireStatus(t, request(handler, http.MethodPost, issuePath, oldCredentials, ""), 401)
	requireStatus(t, request(handler, http.MethodPost, issuePath, oldCredentials, other.Token), 403)
	requireStatus(t, request(handler, http.MethodPost, issuePath,
		`{"email":"owner@example.com","password":"wrong password"}`, owner.Token), 403)
	first := issueCode(t, handler, owner.Token)
	requireStatus(t, request(handler, http.MethodPost, issuePath, oldCredentials, owner.Token), 409)
	replaced := request(handler, http.MethodPost, issuePath, strings.TrimSuffix(oldCredentials, "}")+`,"replace":true}`, owner.Token)
	requireStatus(t, replaced, 201)
	var replacement models.RecoveryCode
	decode(t, replaced, &replacement)
	second := replacement.Code
	old := request(handler, http.MethodPost, resetPath, resetBody(first), "")
	requireStatus(t, old, 403)
	for _, address := range []string{"unknown@example.com", "other@example.com"} {
		body := strings.Replace(resetBody(second), "OWNER@EXAMPLE.COM", address, 1)
		bad := request(handler, http.MethodPost, resetPath, body, "")
		requireStatus(t, bad, 403)
		if bad.Body.String() != old.Body.String() {
			t.Fatal("recovery failure disclosed account state")
		}
	}
	requireStatus(t, request(handler, http.MethodPost, resetPath,
		strings.Replace(resetBody(second), "new password", "short", 1), ""), 400)
	requireStatus(t, request(handler, http.MethodPost, resetPath, resetBody(""), ""), 403)
	requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", owner.Token), 200)
	formatted := strings.ToLower(second[:4] + "-" + second[4:])
	reset := request(handler, http.MethodPost, resetPath, resetBody(formatted), "")
	requireStatus(t, reset, 200)
	var next models.RecoveryCode
	decode(t, reset, &next)
	requireStatus(t, request(handler, http.MethodPost, resetPath, resetBody(second), ""), 403)
	requireStatus(t, request(handler, http.MethodPost, resetPath, resetBody(next.Code), ""), 200)
	requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", owner.Token), 401)
	requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", other.Token), 200)
}

func TestPostgresConcurrentRecovery(t *testing.T) {
	pool := openTestDatabase(t)
	store := repository.NewPostgres(pool)
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	handler := api.New(service.New(store, time.Now), nil)
	owner := registerUser(t, handler, "owner@example.com")
	stale, err := store.UserByEmail(t.Context(), owner.Email)
	if err != nil {
		t.Fatal(err)
	}
	login := request(handler, http.MethodPost, "/api/v1/sessions", oldCredentials, "")
	requireStatus(t, login, 200)
	var second models.Session
	decode(t, login, &second)
	requireStatus(t, request(handler, http.MethodPost, "/api/v1/cards", newCardBody(`{"full_name":"Иван"}`), owner.Token), 201)
	body := resetBody(issueCode(t, handler, owner.Token))
	statuses := make(chan int, 2)
	for range 2 {
		go func() { statuses <- request(handler, http.MethodPost, resetPath, body, "").Code }()
	}
	a, b := <-statuses, <-statuses
	if !(a == 200 && b == 403 || a == 403 && b == 200) {
		t.Fatalf("concurrent recovery returned %d and %d", a, b)
	}
	for _, token := range []string{owner.Token, second.Token} {
		requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", token), 401)
	}
	now := time.Now()
	if err := store.CreateSession(t.Context(), stale, make([]byte, 32), now, now.Add(time.Hour)); err != models.ErrUnauthorized {
		t.Fatalf("stale login returned %v", err)
	}
	requireStatus(t, request(handler, http.MethodPost, "/api/v1/sessions", oldCredentials, ""), 401)
	login = request(handler, http.MethodPost, "/api/v1/sessions", strings.Replace(oldCredentials, "a long passphrase", "new password", 1), "")
	requireStatus(t, login, 200)
	var restored models.Session
	decode(t, login, &restored)
	if cards := listCards(t, handler, restored.Token); len(cards) != 1 || cards[0].FullName != "Иван" {
		t.Fatal("lost cards after recovery")
	}
}

func TestPasswordChange(t *testing.T) {
	checkPasswordChange(t, api.New(service.New(newTestStore(), time.Now), nil))
}

func TestPostgresPasswordChange(t *testing.T) {
	store := repository.NewPostgres(openTestDatabase(t))
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	checkPasswordChange(t, api.New(service.New(store, time.Now), nil))
}

func checkPasswordChange(t *testing.T, h http.Handler) {
	t.Helper()
	const changePath = "/api/v1/password"
	const body = `{"email":"owner@example.com","password":"a long passphrase","new_password":"changed password"}`
	requireStatus(t, request(h, http.MethodPut, changePath, body, ""), 401)
	requireStatus(t, request(h, http.MethodGet, issuePath, "", ""), 401)
	owner := registerUser(t, h, "owner@example.com")
	other := registerUser(t, h, "other@example.com")
	checkCode := func(token string, want bool) {
		response := request(h, http.MethodGet, issuePath, "", token)
		requireStatus(t, response, 200)
		if strings.TrimSpace(response.Body.String()) != fmt.Sprintf(`{"has_code":%t}`, want) {
			t.Fatal("incorrect recovery status or additional fields")
		}
	}
	checkCode(owner.Token, false)
	code := issueCode(t, h, owner.Token)
	checkCode(owner.Token, true)
	checkCode(other.Token, false)
	requireStatus(t, request(h, http.MethodPost, issuePath, oldCredentials, owner.Token), 409)
	login := request(h, http.MethodPost, "/api/v1/sessions", oldCredentials, "")
	requireStatus(t, login, 200)
	var second models.Session
	decode(t, login, &second)
	requireStatus(t, request(h, http.MethodPut, changePath, body, other.Token), 403)
	requireStatus(t, request(h, http.MethodPut, changePath, strings.Replace(body, "a long passphrase", "wrong password", 1), owner.Token), 403)
	for _, password := range []string{"short", "a long passphrase"} {
		requireStatus(t, request(h, http.MethodPut, changePath, strings.Replace(body, "changed password", password, 1), owner.Token), 400)
	}
	checkCode(second.Token, true)
	requireStatus(t, request(h, http.MethodPut, changePath, body, owner.Token), 204)
	checkCode(owner.Token, true)
	checkCode(other.Token, false)
	requireStatus(t, request(h, http.MethodGet, issuePath, "", second.Token), 401)
	requireStatus(t, request(h, http.MethodPost, "/api/v1/sessions", oldCredentials, ""), 401)
	requireStatus(t, request(h, http.MethodPost, "/api/v1/sessions", strings.Replace(oldCredentials, "a long passphrase", "changed password", 1), ""), 200)
	requireStatus(t, request(h, http.MethodPost, resetPath, resetBody(code), ""), 200)
}
