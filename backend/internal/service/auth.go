package service

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"
	"net/mail"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"cardholder/backend/internal/models"

	"golang.org/x/crypto/bcrypt"
)

const sessionTTL = 7 * 24 * time.Hour
const tokenBytes = 32

var tokenEncoding = base64.RawURLEncoding.Strict()

func (s *Service) Register(ctx context.Context, input models.Credentials) (models.Session, error) {
	email, err := normalizeCredentials(input)
	if err != nil {
		return models.Session{}, err
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(input.Password), bcrypt.DefaultCost)
	if err != nil {
		return models.Session{}, fmt.Errorf("hash password: %w", err)
	}
	token, digest := newToken()
	createdAt := s.now()
	if err := s.store.CreateUserWithSession(ctx, email, string(hash), digest[:], createdAt, createdAt.Add(sessionTTL)); err != nil {
		return models.Session{}, err
	}
	return models.Session{Token: token, Email: email}, nil
}

// This cost-10 dummy hash makes failed logins do the same bcrypt work for unknown emails.
const dummyPasswordHash = "$2a$10$eQzc.UCw8WNAoDs9osOave8TXnlCUKgKwl/lb9XfwIL7mBEDLSLOS"

func (s *Service) Login(ctx context.Context, input models.Credentials) (models.Session, error) {
	user, err := s.verifyCredentials(ctx, input)
	if err != nil {
		return models.Session{}, err
	}
	token, digest := newToken()
	createdAt := s.now()
	if err := s.store.CreateSession(ctx, user, digest[:], createdAt, createdAt.Add(sessionTTL)); err != nil {
		return models.Session{}, err
	}
	return models.Session{Token: token, Email: user.Email}, nil
}

func (s *Service) verifyCredentials(ctx context.Context, input models.Credentials) (models.User, error) {
	email, err := normalizeCredentials(input)
	if err != nil {
		return models.User{}, err
	}
	user, err := s.store.UserByEmail(ctx, email)
	if errors.Is(err, models.ErrUnauthorized) {
		_ = bcrypt.CompareHashAndPassword([]byte(dummyPasswordHash), []byte(input.Password))
		return models.User{}, models.ErrUnauthorized
	}
	if err != nil {
		return models.User{}, err
	}
	if err := bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(input.Password)); err != nil {
		return models.User{}, models.ErrUnauthorized
	}
	return user, nil
}

func (s *Service) Logout(ctx context.Context, token string) error {
	digest, ok := parseToken(token)
	if !ok {
		return models.ErrUnauthorized
	}
	return s.store.DeleteSession(ctx, digest[:])
}

func (s *Service) Authenticate(ctx context.Context, token string) (string, error) {
	digest, ok := parseToken(token)
	if !ok {
		return "", models.ErrUnauthorized
	}
	return s.store.SessionOwner(ctx, digest[:], s.now())
}

func newToken() (string, [sha256.Size]byte) {
	var raw [tokenBytes]byte
	// crypto/rand.Read fills the buffer or terminates the process.
	_, _ = rand.Read(raw[:])
	return tokenEncoding.EncodeToString(raw[:]), sha256.Sum256(raw[:])
}

func parseToken(token string) ([sha256.Size]byte, bool) {
	if len(token) != tokenEncoding.EncodedLen(tokenBytes) {
		return [sha256.Size]byte{}, false
	}
	raw, err := tokenEncoding.DecodeString(token)
	if err != nil || len(raw) != tokenBytes {
		return [sha256.Size]byte{}, false
	}
	return sha256.Sum256(raw), true
}

func normalizeCredentials(input models.Credentials) (string, error) {
	email := strings.ToLower(strings.TrimSpace(input.Email))
	if !isEmail(email) {
		return "", models.InputError("Укажите корректный email")
	}
	return email, validatePassword(input.Password)
}

func validatePassword(password string) error {
	if len(password) < 8 || len(password) > 72 || !utf8.ValidString(password) ||
		strings.TrimSpace(password) == "" || strings.ContainsFunc(password, unicode.IsControl) {
		return models.InputError("Пароль должен занимать от 8 до 72 байт без управляющих символов")
	}
	return nil
}

func isEmail(email string) bool {
	if len(email) > 254 || strings.ContainsFunc(email, func(r rune) bool {
		return unicode.IsSpace(r) || unicode.IsControl(r)
	}) {
		return false
	}
	address, err := mail.ParseAddress(email)
	if err != nil || address.Address != email {
		return false
	}
	_, domain, found := strings.Cut(email, "@")
	if !found || !strings.Contains(domain, ".") {
		return false
	}
	for label := range strings.SplitSeq(domain, ".") {
		if label == "" || strings.HasPrefix(label, "-") || strings.HasSuffix(label, "-") {
			return false
		}
		for _, r := range label {
			if r != '-' && !unicode.IsLetter(r) && !unicode.IsDigit(r) {
				return false
			}
		}
	}
	return true
}
