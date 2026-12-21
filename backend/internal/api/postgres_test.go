package api_test

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"net/http"
	"os"
	"reflect"
	"slices"
	"strings"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

func TestPostgresInitializesOnlyApplicationTables(t *testing.T) {
	pool := openTestDatabase(t)
	ctx := t.Context()
	store := repository.NewPostgres(pool)
	for range 2 {
		if err := store.Initialize(ctx); err != nil {
			t.Fatal(err)
		}
	}

	// Contact and design fields come from the API. Account, ownership,
	// versioning and relationship columns have separate storage rules.
	want := map[string][]string{
		"users":       {"id", "email", "password_hash", "recovery_code_hash"},
		"sessions":    {"token_hash", "user_id", "created_at", "expires_at"},
		"cards":       {"id", "user_id", "is_personal", "photo_jpeg", "photo_version", "created_at", "updated_at"},
		"stacks":      {"id", "user_id", "name", "is_favorites", "created_at"},
		"stack_cards": {"user_id", "stack_id", "card_id"},
	}
	for _, field := range reflect.VisibleFields(reflect.TypeFor[models.CardInput]()) {
		name, _, _ := strings.Cut(field.Tag.Get("json"), ",")
		want["cards"] = append(want["cards"], name)
	}
	rows, err := pool.Query(t.Context(), `
		SELECT t.tablename, ARRAY(
			SELECT column_name::text FROM information_schema.columns
			WHERE table_schema = t.schemaname AND table_name = t.tablename
		)
		FROM pg_tables t WHERE t.schemaname = current_schema()
	`)
	if err != nil {
		t.Fatal(err)
	}
	var table string
	var got []string
	_, err = pgx.ForEachRow(rows, []any{&table, &got}, func() error {
		expected, ok := want[table]
		slices.Sort(expected)
		slices.Sort(got)
		if !ok || !slices.Equal(got, expected) {
			t.Errorf("%s columns = %v, want %v", table, got, expected)
		}
		delete(want, table)
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	for table := range want {
		t.Errorf("missing table %s", table)
	}
}

func TestPostgresInitializationDoesNotCreateStacks(t *testing.T) {
	db := openTestDatabase(t)
	store := repository.NewPostgres(db)
	ctx := t.Context()
	if err := store.Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	// Only registration creates favorites. Bypass it to detect writes on startup.
	if _, err := db.Exec(ctx, `INSERT INTO users (email, password_hash) VALUES ('owner@example.test', 'unused')`); err != nil {
		t.Fatal(err)
	}
	if err := store.Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	var users, stacks int
	if err := db.QueryRow(ctx, `SELECT (SELECT count(*) FROM users), (SELECT count(*) FROM stacks)`).Scan(&users, &stacks); err != nil {
		t.Fatal(err)
	}
	if users != 1 || stacks != 0 {
		t.Fatalf("initialization changed data: %d users, %d stacks", users, stacks)
	}
}

func TestPostgresCardDefaults(t *testing.T) {
	db := openTestDatabase(t)
	ctx := t.Context()
	store := repository.NewPostgres(db)
	if err := store.Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	var owner string
	if err := db.QueryRow(ctx, `INSERT INTO users (email, password_hash)
		VALUES ('owner@example.test', 'unused') RETURNING id::text`).Scan(&owner); err != nil {
		t.Fatal(err)
	}
	_, err := db.Exec(ctx, `INSERT INTO cards (user_id, full_name) VALUES ($1::text::uuid, 'Иван')`, owner)
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) || pgErr.Code != "23502" || pgErr.ColumnName != "id" {
		t.Fatalf("expected a missing card ID violation, got %v", err)
	}

	const id = "648a4d5e-25d5-4db4-bd45-9db48c3c6024"
	if _, err := db.Exec(ctx, `INSERT INTO cards (id, user_id, full_name, phone, company)
		VALUES ($1::text::uuid, $2::text::uuid, 'Иван', '+7 000', 'Маяк')`, id, owner); err != nil {
		t.Fatal(err)
	}
	cards, err := store.ListCards(ctx, owner)
	if err != nil || len(cards) != 1 {
		t.Fatalf("expected one card, got %d: %v", len(cards), err)
	}
	want := models.CardInput{
		Kind: models.Person, FullName: "Иван", Phone: "+7 000", Company: "Маяк",
		Icon: "badge", Pattern: "waves", Finish: "plain",
	}
	card := cards[0]
	if card.ID != id || card.CardInput != want || card.IsPersonal || card.PhotoVersion != "" ||
		card.CreatedAt.IsZero() || !card.CreatedAt.Equal(card.UpdatedAt) {
		t.Fatalf("unexpected card defaults: %+v", card)
	}
}

func TestPostgresRequiresNameForCardKind(t *testing.T) {
	pool := openTestDatabase(t)
	ctx := t.Context()
	if err := repository.NewPostgres(pool).Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `WITH owner AS (
		INSERT INTO users (email, password_hash) VALUES ('org@example.test', 'unused') RETURNING id)
		INSERT INTO cards (id, user_id, kind, company) SELECT gen_random_uuid(), id, 'company', 'Маяк' FROM owner`); err != nil {
		t.Fatal(err)
	}
	for _, query := range []string{
		`UPDATE cards SET kind='person'`,
		`UPDATE cards SET company='   '`,
		`UPDATE cards SET kind='other', full_name='Иван'`,
	} {
		if _, err := pool.Exec(ctx, query); err == nil {
			t.Fatalf("invalid card allowed: %s", query)
		}
	}
}

func TestPostgresHTTP(t *testing.T) {
	pool := openTestDatabase(t)
	store := repository.NewPostgres(pool)
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	handler := api.New(service.New(store, time.Now), nil)
	checkCardLifecycle(t, handler)

	// Simulate application restart using the same PostgreSQL database.
	store = repository.NewPostgres(pool)
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatalf("second initialization: %v", err)
	}
	handler = api.New(service.New(store, time.Now), nil)
	body := `{"email":"OWNER@example.com","password":"a long passphrase"}`
	requireStatus(t, request(handler, http.MethodPost, "/api/v1/users", body, ""), http.StatusConflict)
	login := request(handler, http.MethodPost, "/api/v1/sessions", body, "")
	requireStatus(t, login, http.StatusOK)
	var session models.Session
	decode(t, login, &session)
	cards := listCards(t, handler, session.Token)
	if len(cards) != 1 || cards[0].FullName != "Маша Смирнова" || cards[0].Email != "Masha@example.com" ||
		cards[0].Birthday != "2000-02-29" || cards[0].Notes != "Эскизы\nв пятницу" ||
		cards[0].Color != "#11FFEE" || cards[0].Icon != "camera" || cards[0].Pattern != "rings" || cards[0].Finish != "holographic" || !cards[0].ShowContacts {
		t.Fatalf("login after restart did not restore card data: %+v", cards)
	}
	requireStatus(t, request(handler, http.MethodDelete, "/api/v1/sessions/current", "", session.Token), http.StatusNoContent)
	requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", session.Token), http.StatusUnauthorized)
}

func openTestDatabase(t *testing.T) *pgxpool.Pool {
	t.Helper()
	if testing.Short() {
		t.Skip("PostgreSQL integration test")
	}
	dsn := os.Getenv("TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("set TEST_DATABASE_URL to run PostgreSQL integration")
	}
	admin, err := pgxpool.New(t.Context(), dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(admin.Close)

	var suffix [8]byte
	_, _ = rand.Read(suffix[:])
	schema := "test_cardholder_" + hex.EncodeToString(suffix[:])
	identifier := pgx.Identifier{schema}.Sanitize()
	if _, err := admin.Exec(t.Context(), "CREATE SCHEMA "+identifier); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		if _, err := admin.Exec(ctx, "DROP SCHEMA "+identifier+" CASCADE"); err != nil {
			t.Errorf("remove integration test schema: %v", err)
		}
	})
	config, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		t.Fatal(err)
	}
	config.ConnConfig.RuntimeParams["search_path"] = schema
	pool, err := pgxpool.NewWithConfig(t.Context(), config)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return pool
}

func TestPostgresConcurrentRegistration(t *testing.T) {
	pool := openTestDatabase(t)
	store := repository.NewPostgres(pool)
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	handler := api.New(service.New(store, time.Now), nil)
	const body = `{"email":"owner@example.com","password":"a long passphrase"}`
	start := make(chan struct{})
	statuses := make(chan int, 2)
	for i := 0; i < cap(statuses); i++ {
		go func() {
			<-start
			response := request(handler, http.MethodPost, "/api/v1/users", body, "")
			statuses <- response.Code
		}()
	}
	close(start)
	first, second := <-statuses, <-statuses
	if first > second {
		first, second = second, first
	}
	if first != http.StatusCreated || second != http.StatusConflict {
		t.Fatalf("concurrent registration expected 201 and 409, got %d and %d", first, second)
	}
}

func TestPostgresSessionValidity(t *testing.T) {
	store := repository.NewPostgres(openTestDatabase(t))
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	checkSessionValidity(t, store)
}

func TestPostgresSessionCleanupAndOwnerCascade(t *testing.T) {
	db := openTestDatabase(t)
	ctx := t.Context()
	store := repository.NewPostgres(db)
	if err := store.Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	handler := api.New(service.New(store, time.Now), nil)
	owner := registerUser(t, handler, "first@example.test")
	other := registerUser(t, handler, "second@example.test")
	for _, account := range []models.Session{owner, other} {
		requireStatus(t, request(handler, http.MethodPost, "/api/v1/cards", newCardBody(`{"full_name":"Иван"}`), account.Token), http.StatusCreated)
	}
	_, err := db.Exec(ctx, "UPDATE sessions SET expires_at = created_at")
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) || pgErr.Code != "23514" {
		t.Fatalf("expected a check violation for a zero-length session, got %v", err)
	}
	if _, err := db.Exec(ctx, `UPDATE sessions SET created_at=now()-interval '8 days', expires_at=now()-interval '1 day'
		WHERE user_id=(SELECT id FROM users WHERE email=$1)`, owner.Email); err != nil {
		t.Fatal(err)
	}
	requireStatus(t, request(handler, http.MethodGet, "/api/v1/cards", "", owner.Token), http.StatusUnauthorized)
	if err := store.DeleteExpiredSessions(ctx); err != nil {
		t.Fatal(err)
	}
	var sessions int
	if err := db.QueryRow(ctx, `SELECT count(*) FROM sessions`).Scan(&sessions); err != nil || sessions != 1 {
		t.Fatalf("remaining sessions = %d, error = %v", sessions, err)
	}
	if cards := listCards(t, handler, other.Token); len(cards) != 1 {
		t.Fatalf("other account cards = %d", len(cards))
	}
	if _, err := db.Exec(ctx, `DELETE FROM users WHERE email=$1`, other.Email); err != nil {
		t.Fatal(err)
	}
	var cards int
	if err := db.QueryRow(ctx, `SELECT (SELECT count(*) FROM sessions), (SELECT count(*) FROM cards)`).Scan(&sessions, &cards); err != nil || sessions != 0 || cards != 1 {
		t.Fatalf("cascade left %d sessions, %d cards, error = %v", sessions, cards, err)
	}
}
