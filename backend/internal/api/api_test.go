package api_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"testing/synctest"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"

	"github.com/go-chi/chi/v5"
)

func TestRegisterRejectsShortPassword(t *testing.T) {
	handler := api.New(service.New(nil, time.Now), nil)
	response := request(handler, http.MethodPost, "/api/v1/users",
		`{"email":"owner@example.com","password":"short"}`, "")
	requireStatus(t, response, http.StatusBadRequest)

	var body struct {
		Error struct {
			Code string `json:"code"`
		} `json:"error"`
	}
	decode(t, response, &body)
	if body.Error.Code != "invalid_input" {
		t.Fatalf("error code = %q, want invalid_input", body.Error.Code)
	}
}

func request(handler http.Handler, method, path, body, token string) *httptest.ResponseRecorder {
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	if body != "" {
		req.Header.Set("Content-Type", "application/json")
	}
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, req)
	return response
}

func requireStatus(t *testing.T, response *httptest.ResponseRecorder, want int) {
	t.Helper()
	if response.Code != want {
		t.Fatalf("HTTP status = %d, want %d; body: %s", response.Code, want, response.Body)
	}
}

func decode(t *testing.T, response *httptest.ResponseRecorder, dest any) {
	t.Helper()
	if err := json.Unmarshal(response.Body.Bytes(), dest); err != nil {
		t.Fatalf("invalid JSON response %q: %v", response.Body, err)
	}
}

func TestRegisterCreatesUsableSessionAndCanonicalEmail(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	response := request(handler, http.MethodPost, "/api/v1/users",
		`{"email":" OWner@EXAMPLE.com ","password":"a long passphrase"}`, "")
	requireStatus(t, response, http.StatusCreated)
	var session models.Session
	decode(t, response, &session)
	if session.Email != "owner@example.com" || len(session.Token) != 43 {
		t.Fatalf("unexpected session format: email=%q, token length=%d", session.Email, len(session.Token))
	}
	response = request(handler, http.MethodGet, "/api/v1/cards", "", session.Token)
	requireStatus(t, response, http.StatusOK)
	if response.Body.String() != "{\"cards\":[]}\n" {
		t.Fatalf("new account should have an empty collection; got %s", response.Body)
	}
}

func TestLoginIssuesIndependentSessionAndLogoutRevokesIt(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	const credentials = `{"email":"owner@example.com","password":"a long passphrase"}`
	created := request(handler, http.MethodPost, "/api/v1/users", credentials, "")
	requireStatus(t, created, http.StatusCreated)
	var first models.Session
	decode(t, created, &first)

	wrong := request(handler, http.MethodPost, "/api/v1/sessions",
		`{"email":"owner@example.com","password":"wrong password"}`, "")
	requireStatus(t, wrong, http.StatusUnauthorized)
	loggedIn := request(handler, http.MethodPost, "/api/v1/sessions", credentials, "")
	requireStatus(t, loggedIn, http.StatusOK)
	var second models.Session
	decode(t, loggedIn, &second)
	if first.Token == second.Token || len(second.Token) != 43 {
		t.Fatal("login did not create an independent session")
	}

	loggedOut := request(handler, http.MethodDelete, "/api/v1/sessions/current", "", second.Token)
	requireStatus(t, loggedOut, http.StatusNoContent)
	if loggedOut.Body.Len() != 0 {
		t.Fatal("204 response must have no body")
	}
	requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", second.Token), http.StatusUnauthorized)
	requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", first.Token), http.StatusOK)
}

func TestSessionValidity(t *testing.T) {
	checkSessionValidity(t, newTestStore())
}

func checkSessionValidity(t *testing.T, store repository.StoreRepository) {
	t.Helper()
	const credentials = `{"email":"owner@example.com","password":"a long passphrase"}`
	const ttl = 7 * 24 * time.Hour
	var now time.Time
	handler := api.New(service.New(store, func() time.Time { return now }), nil)
	check := func(path string, status int, issued time.Time) {
		t.Helper()
		now = issued
		response := request(handler, http.MethodPost, path, credentials, "")
		requireStatus(t, response, status)
		var session models.Session
		decode(t, response, &session)
		// PostgreSQL stores timestamps with microsecond precision.
		for _, tc := range []struct {
			offset time.Duration
			want   int
		}{
			{-time.Microsecond, http.StatusUnauthorized},
			{0, http.StatusOK},
			{ttl - time.Microsecond, http.StatusOK},
			{ttl, http.StatusUnauthorized},
		} {
			now = issued.Add(tc.offset)
			res := request(handler, http.MethodGet, "/api/v1/cards", "", session.Token)
			if res.Code != tc.want {
				t.Errorf("%s at offset %s: HTTP %d, want %d", path, tc.offset, res.Code, tc.want)
			}
		}
	}
	start := time.Date(2026, 12, 10, 12, 0, 0, 123456000, time.UTC)
	check("/api/v1/users", http.StatusCreated, start)
	check("/api/v1/sessions", http.StatusOK, start.Add(time.Hour))
}

type testStore struct {
	stacks    map[string][]models.Stack
	nextStack int
	codes     map[string]string
	photos    map[string][]byte
	users     map[string]models.User
	sessions  map[string]testSession
	cards     map[string][]models.Card
}

type testSession struct {
	userID    string
	createdAt time.Time
	expiresAt time.Time
}

func newTestStore() *testStore {
	return &testStore{
		stacks:   make(map[string][]models.Stack),
		codes:    make(map[string]string),
		photos:   make(map[string][]byte),
		users:    make(map[string]models.User),
		sessions: make(map[string]testSession),
		cards:    make(map[string][]models.Card),
	}
}

func (s *testStore) CreateUserWithSession(
	ctx context.Context, email, passwordHash string, tokenHash []byte, createdAt, expiresAt time.Time,
) error {
	if _, exists := s.users[email]; exists {
		return models.ErrEmailTaken
	}
	user := models.User{ID: email, Email: email, PasswordHash: passwordHash}
	s.users[email] = user
	s.stacks[email] = []models.Stack{{ID: s.stackID(), Name: "Избранное", IsFavorites: true, CardIDs: []string{}}}
	return s.CreateSession(ctx, user, tokenHash, createdAt, expiresAt)
}

func (s *testStore) CreateSession(_ context.Context, user models.User, tokenHash []byte, createdAt, expiresAt time.Time) error {
	s.sessions[string(tokenHash)] = testSession{userID: user.ID, createdAt: createdAt, expiresAt: expiresAt}
	return nil
}

func (s *testStore) SessionOwner(_ context.Context, tokenHash []byte, now time.Time) (string, error) {
	session, ok := s.sessions[string(tokenHash)]
	if !ok || now.Before(session.createdAt) || !now.Before(session.expiresAt) {
		return "", models.ErrUnauthorized
	}
	return session.userID, nil
}

func (s *testStore) UserByEmail(_ context.Context, email string) (models.User, error) {
	user, ok := s.users[email]
	if !ok {
		return models.User{}, models.ErrUnauthorized
	}
	return user, nil
}

func (s *testStore) DeleteSession(_ context.Context, tokenHash []byte) error {
	delete(s.sessions, string(tokenHash))
	return nil
}

func TestCredentialRateLimitIsSharedAcrossLoginAndRegistration(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		handler := api.New(service.New(nil, time.Now), nil)
		const badBody = `{"email":"owner@example.com","password":"short"}`
		for attempt := 0; attempt < 20; attempt++ {
			response := request(handler, http.MethodPost, "/api/v1/users", badBody, "")
			requireStatus(t, response, http.StatusBadRequest)
		}

		time.Sleep(28*time.Second + 250*time.Millisecond)
		response := request(handler, http.MethodPost, "/api/v1/sessions", badBody, "")
		requireStatus(t, response, http.StatusTooManyRequests)
		if header := response.Header().Get("Retry-After"); header != "32" {
			t.Fatalf("Retry-After = %q, want 32 seconds rounded up", header)
		}

		time.Sleep(750 * time.Millisecond)
		response = request(handler, http.MethodPost, "/api/v1/sessions", badBody, "")
		requireStatus(t, response, http.StatusTooManyRequests)
		if header := response.Header().Get("Retry-After"); header != "31" {
			t.Fatalf("Retry-After = %q, want 31 whole seconds until the next minute", header)
		}

		newAddress := httptest.NewRequest(http.MethodPost, "/api/v1/sessions", strings.NewReader(badBody))
		newAddress.RemoteAddr = "198.51.100.7:14012"
		newAddress.Header.Set("Content-Type", "application/json")
		other := httptest.NewRecorder()
		handler.ServeHTTP(other, newAddress)
		requireStatus(t, other, http.StatusBadRequest)

		time.Sleep(31 * time.Second)
		response = request(handler, http.MethodPost, "/api/v1/sessions", badBody, "")
		requireStatus(t, response, http.StatusBadRequest)
		if header := response.Header().Get("Retry-After"); header != "" {
			t.Fatalf("unexpected Retry-After after rate limit reset: %q", header)
		}
	})
}

func TestAllRoutesUseVersionedAPIPaths(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	routes := handler.(chi.Routes)
	if err := chi.Walk(routes, func(method, path string, _ http.Handler, _ ...func(http.Handler) http.Handler) error {
		if !strings.HasPrefix(path, "/api/v1/") {
			t.Errorf("unexpected public route: %s %s", method, path)
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
}

func TestJSONInputAndRoutingErrors(t *testing.T) {
	handler := api.New(service.New(nil, time.Now), nil)
	for _, test := range []struct {
		name, method, path, body string
		want                     int
	}{
		{"wrong media type", http.MethodPost, "/api/v1/users", "", http.StatusUnsupportedMediaType},
		{"unknown field", http.MethodPost, "/api/v1/users", `{"telephone":"123"}`, http.StatusBadRequest},
		{"second object", http.MethodPost, "/api/v1/users", `{}{}`, http.StatusBadRequest},
		{"wrong shape", http.MethodPost, "/api/v1/users", `[]`, http.StatusBadRequest},
		{"whitespace only", http.MethodPost, "/api/v1/users", " \t\n", http.StatusBadRequest},
		{"oversized", http.MethodPost, "/api/v1/users", strings.Repeat("x", 8193), http.StatusRequestEntityTooLarge},
		{"missing route", http.MethodGet, "/api/v1/unknown", "", http.StatusNotFound},
		{"wrong method", http.MethodGet, "/api/v1/users", "", http.StatusMethodNotAllowed},
	} {
		t.Run(test.name, func(t *testing.T) {
			response := request(handler, test.method, test.path, test.body, "")
			requireStatus(t, response, test.want)
			if response.Header().Get("Cache-Control") != "no-store" {
				t.Fatal("expected Cache-Control: no-store")
			}
			if test.want == http.StatusMethodNotAllowed && response.Header().Get("Allow") != "POST" {
				t.Fatalf("wrong Allow methods: %v", response.Header().Values("Allow"))
			}
			var body struct {
				Error struct {
					Code string `json:"code"`
				} `json:"error"`
			}
			decode(t, response, &body)
			if body.Error.Code == "" {
				t.Fatal("expected error code")
			}
		})
	}
}

func TestCredentialValidationUsesByteLengthAndEmailSyntax(t *testing.T) {
	maxEmail := strings.Repeat("a", 64) + "@" + strings.Repeat("b", 63) + "." +
		strings.Repeat("c", 63) + "." + strings.Repeat("d", 58) + ".ru"
	for _, test := range []struct {
		name, email, password string
		want                  int
	}{
		{"exact min", "client@example.com", "abcdefgh", http.StatusCreated},
		{"exact max", "client@example.com", strings.Repeat("Ж", 36), http.StatusCreated},
		{"over max", "client@example.com", strings.Repeat("Ж", 37), http.StatusBadRequest},
		{"white space password", "client@example.com", "        ", http.StatusBadRequest},
		{"control in password", "client@example.com", "abcdefghi\n", http.StatusBadRequest},
		{"missing domain suffix", "client@local", "abcdefgh", http.StatusBadRequest},
		{"address with name", "Client <client@example.com>", "abcdefgh", http.StatusBadRequest},
		{"multiple addresses", "client@example.com,client@other.com", "abcdefgh", http.StatusBadRequest},
		{"embedded Unicode whitespace", "cli\u00a0ent@example.com", "abcdefgh", http.StatusBadRequest},
		{"254 byte email", maxEmail, "abcdefgh", http.StatusCreated},
		{"255 byte email", maxEmail + "x", "abcdefgh", http.StatusBadRequest},
	} {
		t.Run(test.name, func(t *testing.T) {
			handler := api.New(service.New(newTestStore(), time.Now), nil)
			body, err := json.Marshal(models.Credentials{Email: test.email, Password: test.password})
			if err != nil {
				t.Fatal(err)
			}
			requireStatus(t, request(handler, http.MethodPost, "/api/v1/users", string(body), ""), test.want)
		})
	}
}

func TestProtectedRoutesRejectMissingAndInvalidTokens(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	for _, token := range []string{"", "short", strings.Repeat("+", 43), strings.Repeat("z", 42) + "Z", strings.Repeat("Z", 42) + "Y"} {
		response := request(handler, http.MethodGet, "/api/v1/cards", "", token)
		requireStatus(t, response, http.StatusUnauthorized)
		if response.Header().Get("WWW-Authenticate") != "Bearer" {
			t.Fatal("expected Bearer authentication challenge")
		}
	}
}

func TestLoginWithoutAccountReturnsSameErrorAsWrongPassword(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	registerUser(t, handler, "owner@example.com")
	known := request(handler, http.MethodPost, "/api/v1/sessions",
		`{"email":"owner@example.com","password":"wrong password"}`, "")
	unknown := request(handler, http.MethodPost, "/api/v1/sessions",
		`{"email":"wrong@example.com","password":"wrong password"}`, "")
	requireStatus(t, known, http.StatusUnauthorized)
	requireStatus(t, unknown, http.StatusUnauthorized)
	if known.Body.String() != unknown.Body.String() {
		t.Fatalf("login errors differ: %s vs %s", known.Body, unknown.Body)
	}
}

type unavailableCardStore struct {
	*testStore
}

func (unavailableCardStore) ListCards(context.Context, string) ([]models.Card, error) {
	return nil, errors.New("database connection failed")
}

func TestUnexpectedCardFailureReturnsGenericErrorAndLogsCause(t *testing.T) {
	var logs bytes.Buffer
	logger := slog.New(slog.NewTextHandler(&logs, nil))
	handler := api.New(service.New(unavailableCardStore{newTestStore()}, time.Now), logger)
	session := registerUser(t, handler, "owner@example.com")
	response := request(handler, http.MethodGet, "/api/v1/cards", "", session.Token)
	requireStatus(t, response, http.StatusInternalServerError)
	if strings.Contains(response.Body.String(), "database connection failed") {
		t.Fatal("internal database error leaked into the response")
	}
	var body struct {
		Error struct {
			Code string `json:"code"`
		} `json:"error"`
	}
	decode(t, response, &body)
	if body.Error.Code != "internal_error" {
		t.Fatalf("error code = %q, want internal_error", body.Error.Code)
	}
	if !strings.Contains(logs.String(), "database connection failed") {
		t.Fatalf("configured logger did not receive the database error: %q", &logs)
	}
}

func TestAuthorizationAcceptsBearerSchemeCaseInsensitively(t *testing.T) {
	handler := api.New(service.New(newTestStore(), time.Now), nil)
	session := registerUser(t, handler, "owner@example.com")
	for _, test := range []struct {
		name, header string
		want         int
	}{
		{"case insensitive scheme", "bEaReR " + session.Token, http.StatusOK},
		{"unsupported scheme", "Basic " + session.Token, http.StatusUnauthorized},
		{"unexpected third part", "Bearer " + session.Token + " invalid", http.StatusUnauthorized},
	} {
		t.Run(test.name, func(t *testing.T) {
			req := httptest.NewRequest(http.MethodGet, "/api/v1/cards", nil)
			req.Header.Set("Authorization", test.header)
			response := httptest.NewRecorder()
			handler.ServeHTTP(response, req)
			requireStatus(t, response, test.want)
		})
	}
}

func TestCredentialLimitStillServesKnownNetworksAtCapacity(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		handler := api.New(service.New(nil, time.Now), nil)
		attempt := func(network int) *httptest.ResponseRecorder {
			body := strings.NewReader(`{"email":"owner@example.com","password":"short"}`)
			req := httptest.NewRequest(http.MethodPost, "/api/v1/users", body)
			req.RemoteAddr = fmt.Sprintf("198.18.%d.%d:12000", network/256, network%256)
			req.Header.Set("Content-Type", "application/json")
			response := httptest.NewRecorder()
			handler.ServeHTTP(response, req)
			return response
		}

		const networksPerMinute = 4096
		for i := 0; i < networksPerMinute; i++ {
			requireStatus(t, attempt(i), http.StatusBadRequest)
		}
		requireStatus(t, attempt(networksPerMinute), http.StatusTooManyRequests)
		requireStatus(t, attempt(0), http.StatusBadRequest)

		time.Sleep(time.Minute)
		requireStatus(t, attempt(networksPerMinute), http.StatusBadRequest)
	})
}
