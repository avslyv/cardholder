package repository

import (
	"context"
	"time"

	"cardholder/backend/internal/models"
)

// StoreRepository defines the persistence operations used by the application.
type StoreRepository interface {
	CreateUserWithSession(ctx context.Context, email, passwordHash string, tokenHash []byte, createdAt, expiresAt time.Time) error
	UserByEmail(ctx context.Context, email string) (models.User, error)
	CreateSession(ctx context.Context, user models.User, tokenHash []byte, createdAt, expiresAt time.Time) error
	HasRecoveryCode(ctx context.Context, owner string) (bool, error)
	SetRecoveryCode(ctx context.Context, user models.User, digest []byte, replace bool) error
	ChangePassword(ctx context.Context, user models.User, passwordHash string, keepSession []byte) error
	ResetPassword(ctx context.Context, email, passwordHash string, digest, replacement []byte) error
	SessionOwner(ctx context.Context, tokenHash []byte, now time.Time) (string, error)
	DeleteSession(ctx context.Context, tokenHash []byte) error

	ListStacks(ctx context.Context, owner string) ([]models.Stack, error)
	CreateStack(ctx context.Context, owner, name, cardID string) (models.Stack, error)
	RenameStack(ctx context.Context, owner, id, name string) error
	DeleteStack(ctx context.Context, owner, id string) error
	SetMembership(ctx context.Context, owner, stackID, cardID string, present bool) error

	ListCards(ctx context.Context, owner string) ([]models.Card, error)
	CreateCard(ctx context.Context, owner string, input models.CardCreate) (models.Card, error)
	UpdateCard(ctx context.Context, owner, id string, input models.CardUpdate) (models.Card, error)
	MergeCards(ctx context.Context, owner, id string, merge models.CardMerge) (models.Card, error)
	DeleteCard(ctx context.Context, owner, id string) error

	CardPhoto(ctx context.Context, owner, id string) ([]byte, error)
	SetCardPhoto(ctx context.Context, owner, id, expectedVersion string, jpeg []byte) (models.Card, error)
}
