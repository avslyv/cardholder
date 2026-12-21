package service

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base32"
	"fmt"
	"strings"

	"cardholder/backend/internal/models"

	"golang.org/x/crypto/bcrypt"
)

func newRecoveryCode() (models.RecoveryCode, [sha256.Size]byte) {
	var raw [15]byte // 120 random bits, 24 base32 characters without padding.
	_, _ = rand.Read(raw[:])
	code := base32.StdEncoding.EncodeToString(raw[:])
	return models.RecoveryCode{Code: code}, sha256.Sum256([]byte(code))
}

func (s *Service) HasRecoveryCode(ctx context.Context, owner string) (bool, error) {
	return s.store.HasRecoveryCode(ctx, owner)
}

func (s *Service) IssueRecoveryCode(ctx context.Context, owner string, input models.RecoveryRequest) (models.RecoveryCode, error) {
	user, err := s.verifyCredentials(ctx, input.Credentials)
	if err != nil {
		return models.RecoveryCode{}, err
	}
	if user.ID != owner {
		return models.RecoveryCode{}, models.ErrUnauthorized
	}
	code, digest := newRecoveryCode()
	if err := s.store.SetRecoveryCode(ctx, user, digest[:], input.Replace); err != nil {
		return models.RecoveryCode{}, err
	}
	return code, nil
}

func (s *Service) ChangePassword(ctx context.Context, owner, token string, input models.PasswordChange) error {
	if err := validatePassword(input.NewPassword); err != nil {
		return err
	}
	if input.Password == input.NewPassword {
		return models.InputError("Новый пароль должен отличаться от текущего")
	}
	user, err := s.verifyCredentials(ctx, input.Credentials)
	if err != nil {
		return err
	}
	digest, ok := parseToken(token)
	if !ok || user.ID != owner {
		return models.ErrUnauthorized
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(input.NewPassword), bcrypt.DefaultCost)
	if err != nil {
		return fmt.Errorf("hash password: %w", err)
	}
	return s.store.ChangePassword(ctx, user, string(hash), digest[:])
}

func (s *Service) ResetPassword(ctx context.Context, input models.PasswordReset) (models.RecoveryCode, error) {
	email, err := normalizeCredentials(input.Credentials)
	if err != nil {
		return models.RecoveryCode{}, err
	}
	code := strings.ToUpper(strings.NewReplacer("-", "", " ", "").Replace(strings.TrimSpace(input.Code)))
	if len(code) != 24 {
		return models.RecoveryCode{}, models.ErrUnauthorized
	}
	digest := sha256.Sum256([]byte(code))
	hash, err := bcrypt.GenerateFromPassword([]byte(input.Password), bcrypt.DefaultCost)
	if err != nil {
		return models.RecoveryCode{}, fmt.Errorf("hash password: %w", err)
	}
	next, replacement := newRecoveryCode()
	if err := s.store.ResetPassword(ctx, email, string(hash), digest[:], replacement[:]); err != nil {
		return models.RecoveryCode{}, err
	}
	return next, nil
}
