package service

import (
	"context"
	"strings"
	"unicode"
	"unicode/utf8"

	"cardholder/backend/internal/models"
)

func (s *Service) ListStacks(ctx context.Context, owner string) ([]models.Stack, error) {
	return s.store.ListStacks(ctx, owner)
}

func validateStackName(name string) error {
	if name == "" || utf8.RuneCountInString(name) > 60 || strings.ContainsFunc(name, unicode.IsControl) {
		return models.InputError("Введите название стопки от 1 до 60 символов")
	}
	if strings.EqualFold(name, "Избранное") || strings.EqualFold(name, "Все визитки") ||
		strings.EqualFold(name, "Ближайшие дни рождения") || strings.EqualFold(name, "Недавно просмотренные") {
		return models.ErrStackNameTaken
	}
	return nil
}

func validateStackID(id string) error {
	if !uuidPattern.MatchString(id) {
		return models.InputError("Некорректный идентификатор стопки")
	}
	return nil
}

func (s *Service) CreateStack(ctx context.Context, owner, name string, cardID *string) (models.Stack, error) {
	name = strings.TrimSpace(name)
	if err := validateStackName(name); err != nil {
		return models.Stack{}, err
	}
	var id string
	if cardID != nil {
		id = *cardID
		if err := validateCardID(id); err != nil {
			return models.Stack{}, err
		}
	}
	return s.store.CreateStack(ctx, owner, name, id)
}

func (s *Service) RenameStack(ctx context.Context, owner, id, name string) error {
	if err := validateStackID(id); err != nil {
		return err
	}
	name = strings.TrimSpace(name)
	if err := validateStackName(name); err != nil {
		return err
	}
	return s.store.RenameStack(ctx, owner, id, name)
}

func (s *Service) DeleteStack(ctx context.Context, owner, id string) error {
	if err := validateStackID(id); err != nil {
		return err
	}
	return s.store.DeleteStack(ctx, owner, id)
}

func (s *Service) SetMembership(ctx context.Context, owner, stackID, cardID string, present bool) error {
	if err := validateStackID(stackID); err != nil {
		return err
	}
	if err := validateCardID(cardID); err != nil {
		return err
	}
	return s.store.SetMembership(ctx, owner, stackID, cardID, present)
}
