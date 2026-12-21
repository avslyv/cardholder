package api_test

import (
	"bytes"
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"image"
	"image/jpeg"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"cardholder/backend/internal/api"
	"cardholder/backend/internal/models"
	"cardholder/backend/internal/repository"
	"cardholder/backend/internal/service"

	"github.com/jackc/pgx/v5/pgconn"
)

func (s *testStore) CardPhoto(_ context.Context, owner, id string) ([]byte, error) {
	for _, card := range s.cards[owner] {
		if card.ID == id {
			if card.PhotoVersion == "" {
				return nil, models.ErrPhotoNotFound
			}
			return s.photos[id], nil
		}
	}
	return nil, models.ErrCardNotFound
}

func (s *testStore) SetCardPhoto(_ context.Context, owner, id, expectedVersion string, jpeg []byte) (models.Card, error) {
	for i, card := range s.cards[owner] {
		if card.ID != id {
			continue
		}
		if bytes.Equal(jpeg, s.photos[id]) {
			return card, nil
		}
		if card.PhotoVersion != expectedVersion {
			return models.Card{}, models.ErrCardChanged
		}
		card.PhotoVersion = ""
		if jpeg != nil {
			card.PhotoVersion = fmt.Sprintf("%x", sha256.Sum256(jpeg))
		}
		s.photos[id] = jpeg
		card.UpdatedAt = time.Now()
		s.cards[owner][i] = card
		return card, nil
	}
	return models.Card{}, models.ErrCardNotFound
}

func TestPhotos(t *testing.T) {
	checkPhotos(t, api.New(service.New(newTestStore(), time.Now), nil))
}

func TestPostgresPhotos(t *testing.T) {
	db := openTestDatabase(t)
	store := repository.NewPostgres(db)
	if err := store.Initialize(t.Context()); err != nil {
		t.Fatal(err)
	}
	checkPhotos(t, api.New(service.New(store, time.Now), nil))
	var count int
	if err := db.QueryRow(t.Context(), "SELECT count(*) FROM cards").Scan(&count); err != nil || count != 0 {
		t.Fatalf("cards left after deletion: %d, %v", count, err)
	}
}

func TestPostgresPhotoColumns(t *testing.T) {
	db := openTestDatabase(t)
	ctx := t.Context()
	if err := repository.NewPostgres(db).Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(ctx, `WITH owner AS (
		INSERT INTO users (email, password_hash) VALUES ('photo@example.test', 'unused') RETURNING id
	) INSERT INTO cards (id, user_id, full_name) SELECT gen_random_uuid(), id, 'Анна' FROM owner`); err != nil {
		t.Fatal(err)
	}
	for _, tc := range []struct {
		name          string
		jpeg, version []byte
	}{
		{"missing version", []byte{1}, nil},
		{"missing JPEG", nil, make([]byte, 32)},
		{"empty JPEG", []byte{}, make([]byte, 32)},
		{"oversized JPEG", make([]byte, 65537), make([]byte, 32)},
		{"short version", []byte{1}, make([]byte, 31)},
	} {
		_, err := db.Exec(ctx, "UPDATE cards SET photo_jpeg=$1, photo_version=$2", tc.jpeg, tc.version)
		var pgErr *pgconn.PgError
		if !errors.As(err, &pgErr) || pgErr.Code != "23514" {
			t.Errorf("%s: expected check violation, got %v", tc.name, err)
		}
	}
	if _, err := db.Exec(ctx, "UPDATE cards SET photo_jpeg=$1, photo_version=sha256($1)", make([]byte, 65536)); err != nil {
		t.Fatalf("64 KiB should be accepted: %v", err)
	}
}

func TestPostgresPhotoAfterRestart(t *testing.T) {
	db := openTestDatabase(t)
	ctx := t.Context()
	store := repository.NewPostgres(db)
	if err := store.Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	var owner, id string
	if err := db.QueryRow(ctx, `WITH account AS (
		INSERT INTO users (email, password_hash) VALUES ('photo@example.test', 'unused') RETURNING id
	) INSERT INTO cards (id, user_id, full_name) SELECT gen_random_uuid(), id, 'Анна' FROM account
	RETURNING user_id::text, id::text`).Scan(&owner, &id); err != nil {
		t.Fatal(err)
	}
	var data bytes.Buffer
	if err := jpeg.Encode(&data, image.NewGray(image.Rect(0, 0, 320, 320)), nil); err != nil {
		t.Fatal(err)
	}
	saved, err := store.SetCardPhoto(ctx, owner, id, "", data.Bytes())
	if err != nil {
		t.Fatal(err)
	}

	store = repository.NewPostgres(db)
	if err := store.Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	cards, err := store.ListCards(ctx, owner)
	if err != nil || len(cards) != 1 || cards[0] != saved {
		t.Fatalf("card metadata changed after restart: %+v, %v", cards, err)
	}
	got, err := store.CardPhoto(ctx, owner, id)
	if err != nil || !bytes.Equal(got, data.Bytes()) {
		t.Fatalf("photo changed after restart: %v", err)
	}
}

func checkPhotos(t *testing.T, h http.Handler) {
	t.Helper()
	token := registerUser(t, h, "owner@example.test").Token
	other := registerUser(t, h, "other@example.test").Token
	var card models.Card
	decode(t, request(h, "POST", "/api/v1/cards", newCardBody(`{"full_name":"Иван"}`), token), &card)
	path := "/api/v1/cards/" + card.ID
	write := func(method, token string, data []byte, version string, code int) *httptest.ResponseRecorder {
		t.Helper()
		r := httptest.NewRequest(method, path+"/photo", bytes.NewReader(data))
		r.Header.Set("Authorization", "Bearer "+token)
		if method == "PUT" {
			r.Header.Set("Content-Type", "image/jpeg")
		}
		if version != "" {
			r.Header.Set("X-Expected-Photo-Version", version)
		}
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		requireStatus(t, w, code)
		if code == 409 && !bytes.Contains(w.Body.Bytes(), []byte(`"card_changed"`)) {
			t.Fatalf("unexpected conflict: %s", w.Body)
		}
		return w
	}
	put := func(token string, data []byte, code int) models.Card {
		t.Helper()
		w := write("PUT", token, data, "", code)
		var saved models.Card
		if code == 200 {
			decode(t, w, &saved)
		}
		return saved
	}
	encode := func(width int, gray uint8) []byte {
		photo := image.NewGray(image.Rect(0, 0, width, 320))
		for i := range photo.Pix {
			photo.Pix[i] = gray
		}
		var b bytes.Buffer
		if err := jpeg.Encode(&b, photo, nil); err != nil {
			t.Fatal(err)
		}
		return b.Bytes()
	}
	for _, method := range []string{"GET", "PUT", "DELETE"} {
		requireStatus(t, request(h, method, path+"/photo", "", ""), 401)
	}
	requireStatus(t, request(h, "GET", path+"/photo", "", token), 404)
	requireStatus(t, request(h, "PUT", path+"/photo", "{}", token), 415)
	put(token, []byte("not jpeg"), 400)
	put(token, encode(321, 0), 400)
	put(token, make([]byte, 65537), 413)
	data := append(encode(320, 0), []byte("private-trailer")...)
	put(token, data[:len(data)/2], 400)
	// The upload limit is inclusive. Re-encoding must discard the padding.
	data = append(data, make([]byte, 65536-len(data))...)
	saved := put(token, data, 200)
	if bytes.Contains(request(h, "GET", "/api/v1/cards", "", token).Body.Bytes(), []byte(`"photo_jpeg"`)) {
		t.Fatal("list must not include JPEG bytes")
	}
	if saved.PhotoVersion == "" || !saved.UpdatedAt.After(card.UpdatedAt) || saved != listCards(t, h, token)[0] {
		t.Fatalf("missing metadata: %+v", saved)
	}
	if repeated := put(token, data, 200); repeated != saved {
		t.Fatal("duplicate PUT rewrote the card")
	}
	put(other, data, 404)
	for _, method := range []string{"GET", "DELETE"} {
		requireStatus(t, request(h, method, path+"/photo", "", other), 404)
	}
	get := request(h, "GET", path+"/photo", "", token)
	requireStatus(t, get, 200)
	img, err := jpeg.Decode(bytes.NewReader(get.Body.Bytes()))
	if err != nil || img.Bounds() != image.Rect(0, 0, 320, 320) || get.Header().Get("Content-Type") != "image/jpeg" ||
		bytes.Contains(get.Body.Bytes(), []byte("private-trailer")) || fmt.Sprintf("%x", sha256.Sum256(get.Body.Bytes())) != saved.PhotoVersion {
		t.Fatal("incorrect JPEG response")
	}
	var edited models.Card
	decode(t, request(h, "PUT", path, `{"full_name":"Анна"}`, token), &edited)
	if edited.PhotoVersion != saved.PhotoVersion {
		t.Fatal("text edit changed photo")
	}
	var next models.Card
	replacement := encode(320, 255)
	decode(t, write("PUT", token, replacement, saved.PhotoVersion, 200), &next)
	if next.PhotoVersion == saved.PhotoVersion {
		t.Fatal("photo version unchanged")
	}
	// A stale editor must not replace or remove the newer picture, even
	// if the editor was opened before the first photo was uploaded.
	write("DELETE", token, nil, "invalid", 400)
	write("PUT", token, data, "invalid", 400)
	write("DELETE", other, nil, next.PhotoVersion, 404)
	for _, stale := range []string{saved.PhotoVersion, ""} {
		write("DELETE", token, nil, stale, 409)
		write("PUT", token, data, stale, 409)
	}
	write("PUT", token, replacement, saved.PhotoVersion, 200)
	if got := listCards(t, h, token)[0]; got != next {
		t.Fatal("stale edit or retry changed the card")
	}
	removed := write("DELETE", token, nil, next.PhotoVersion, 200)
	repeated := write("DELETE", token, nil, next.PhotoVersion, 200)
	if !bytes.Equal(removed.Body.Bytes(), repeated.Body.Bytes()) {
		t.Fatal("duplicate DELETE changed the card")
	}
	missing := request(h, "GET", path+"/photo", "", token)
	requireStatus(t, missing, 404)
	if !bytes.Contains(missing.Body.Bytes(), []byte(`"photo_not_found"`)) {
		t.Fatal(missing.Body.String())
	}
	if listCards(t, h, token)[0].PhotoVersion != "" {
		t.Fatal("version survived delete")
	}
	write("PUT", token, data, next.PhotoVersion, 409)
	put(token, data, 200)
	requireStatus(t, request(h, "DELETE", path, "", token), 204)
	requireStatus(t, request(h, "GET", path+"/photo", "", token), 404)
}

func TestPostgresConcurrentPhotoWrites(t *testing.T) {
	db := openTestDatabase(t)
	store := repository.NewPostgres(db)
	ctx, cancel := context.WithTimeout(t.Context(), 15*time.Second)
	defer cancel()
	if err := store.Initialize(ctx); err != nil {
		t.Fatal(err)
	}
	h := api.New(service.New(store, time.Now), nil)
	token := registerUser(t, h, "photos@example.test").Token
	var c models.Card
	decode(t, request(h, "POST", "/api/v1/cards", newCardBody(`{"full_name":"Иван"}`), token), &c)
	path := "/api/v1/cards/" + c.ID + "/photo"
	var buf bytes.Buffer
	if err := jpeg.Encode(&buf, image.NewGray(image.Rect(0, 0, 320, 320)), nil); err != nil {
		t.Fatal(err)
	}
	put := httptest.NewRequest("PUT", path, &buf).WithContext(ctx)
	put.Header.Set("Authorization", "Bearer "+token)
	put.Header.Set("Content-Type", "image/jpeg")
	del := httptest.NewRequest("DELETE", path, nil).WithContext(ctx)
	del.Header.Set("Authorization", "Bearer "+token)

	// A scheduling barrier only. Wait for PUT, then DELETE to queue behind
	// the same row lock before allowing either writer to continue.
	barrier, err := db.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer barrier.Rollback(context.Background())
	var pid int
	if err := barrier.QueryRow(ctx, "SELECT pg_backend_pid() FROM cards WHERE id=$1 FOR UPDATE", c.ID).Scan(&pid); err != nil {
		t.Fatal(err)
	}
	queue := func(r *http.Request, n int) <-chan *httptest.ResponseRecorder {
		done := make(chan *httptest.ResponseRecorder, 1)
		go func() {
			w := httptest.NewRecorder()
			h.ServeHTTP(w, r)
			done <- w
		}()
		for {
			var count int
			err := db.QueryRow(ctx, `WITH RECURSIVE blocked(pid) AS (
				SELECT $1::int UNION
				SELECT a.pid FROM pg_stat_activity a JOIN blocked b ON b.pid = ANY(pg_blocking_pids(a.pid))
			) SELECT count(*)-1 FROM blocked`, pid).Scan(&count)
			if err != nil {
				t.Fatal(err)
			}
			if count >= n {
				return done
			}
			select {
			case w := <-done:
				t.Fatalf("request bypassed lock: %d %s", w.Code, w.Body.String())
			case <-time.After(5 * time.Millisecond):
			}
		}
	}
	upload := queue(put, 1)
	remove := queue(del, 2)
	if err := barrier.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	uploaded := <-upload
	requireStatus(t, uploaded, 200)
	requireStatus(t, <-remove, 409)
	var saved models.Card
	decode(t, uploaded, &saved)
	if got := listCards(t, h, token)[0]; got != saved {
		t.Fatal("queued stale DELETE removed the newer photo")
	}
	deleteCurrent := func() *httptest.ResponseRecorder {
		r := httptest.NewRequest("DELETE", path, nil)
		r.Header.Set("Authorization", "Bearer "+token)
		r.Header.Set("X-Expected-Photo-Version", saved.PhotoVersion)
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		requireStatus(t, w, 200)
		return w
	}
	removed := deleteCurrent()
	check := func() {
		t.Helper()
		var absent bool
		if err := db.QueryRow(ctx, `SELECT photo_version IS NULL AND photo_jpeg IS NULL
			FROM cards WHERE id=$1`, c.ID).Scan(&absent); err != nil || !absent {
			t.Fatalf("DELETE left version or JPEG behind: %v", err)
		}
		got := request(h, "GET", path, "", token)
		requireStatus(t, got, 404)
		if !bytes.Contains(got.Body.Bytes(), []byte("photo_not_found")) {
			t.Fatal(got.Body.String())
		}
	}
	check()
	retry := deleteCurrent()
	if !bytes.Equal(removed.Body.Bytes(), retry.Body.Bytes()) {
		t.Fatal("repeat DELETE changed timestamps")
	}
	check()
}
