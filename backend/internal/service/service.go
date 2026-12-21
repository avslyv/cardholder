package service

import (
	"time"

	"cardholder/backend/internal/repository"
)

type Service struct {
	store repository.StoreRepository
	now   func() time.Time
}

func New(store repository.StoreRepository, now func() time.Time) *Service {
	return &Service{store: store, now: now}
}
