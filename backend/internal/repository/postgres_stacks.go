package repository

import (
	"context"
	"errors"

	"cardholder/backend/internal/models"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

func (p *Postgres) ListStacks(ctx context.Context, owner string) ([]models.Stack, error) {
	rows, err := p.pool.Query(ctx, `
		SELECT s.id::text, s.name, s.is_favorites,
			ARRAY(SELECT card_id::text FROM stack_cards WHERE stack_id = s.id ORDER BY card_id)
		FROM stacks s WHERE s.user_id = $1::text::uuid
		ORDER BY s.is_favorites DESC, s.created_at, s.id
	`, owner)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, pgx.RowToStructByPos[models.Stack])
}

func stackError(err error) error {
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" && pgErr.ConstraintName == "stacks_owner_name_idx" {
		return models.ErrStackNameTaken
	}
	return err
}

func (p *Postgres) CreateStack(ctx context.Context, owner, name, cardID string) (models.Stack, error) {
	stack := models.Stack{Name: name, CardIDs: []string{}}
	err := pgx.BeginFunc(ctx, p.pool, func(tx pgx.Tx) error {
		err := tx.QueryRow(ctx, `
			INSERT INTO stacks (user_id, name) VALUES ($1::text::uuid, $2) RETURNING id::text
		`, owner, name).Scan(&stack.ID)
		if err != nil || cardID == "" {
			return stackError(err)
		}
		var id string
		err = tx.QueryRow(ctx, `
			INSERT INTO stack_cards (user_id, stack_id, card_id)
			SELECT user_id, $2::text::uuid, id FROM cards
			WHERE user_id = $1::text::uuid AND id = $3::text::uuid AND NOT is_personal FOR KEY SHARE
			RETURNING card_id::text
		`, owner, stack.ID, cardID).Scan(&id)
		if errors.Is(err, pgx.ErrNoRows) {
			return models.ErrCardNotFound
		}
		stack.CardIDs = []string{id}
		return err
	})
	return stack, err
}

func (p *Postgres) changeStack(ctx context.Context, owner, id string, name *string) error {
	return pgx.BeginFunc(ctx, p.pool, func(tx pgx.Tx) error {
		var favorites bool
		err := tx.QueryRow(ctx, `
			SELECT is_favorites FROM stacks WHERE user_id = $1::text::uuid AND id = $2::text::uuid FOR UPDATE
		`, owner, id).Scan(&favorites)
		if errors.Is(err, pgx.ErrNoRows) {
			return models.ErrStackNotFound
		}
		if err != nil {
			return err
		}
		if favorites {
			return models.ErrStackProtected
		}
		if name == nil {
			_, err = tx.Exec(ctx, "DELETE FROM stacks WHERE id = $1::text::uuid", id)
		} else {
			_, err = tx.Exec(ctx, "UPDATE stacks SET name = $2 WHERE id = $1::text::uuid", id, *name)
		}
		return stackError(err)
	})
}

func (p *Postgres) RenameStack(ctx context.Context, owner, id, name string) error {
	return p.changeStack(ctx, owner, id, &name)
}

func (p *Postgres) DeleteStack(ctx context.Context, owner, id string) error {
	return p.changeStack(ctx, owner, id, nil)
}

func (p *Postgres) SetMembership(ctx context.Context, owner, stackID, cardID string, present bool) error {
	// Lock both parents until the write completes. Repeating either request is harmless.
	return pgx.BeginFunc(ctx, p.pool, func(tx pgx.Tx) error {
		var stackExists, cardExists bool
		err := tx.QueryRow(ctx, `
			SELECT EXISTS(SELECT FROM stacks WHERE user_id = $1::text::uuid AND id = $2::text::uuid FOR KEY SHARE),
			       EXISTS(SELECT FROM cards WHERE user_id = $1::text::uuid AND id = $3::text::uuid AND NOT is_personal FOR KEY SHARE)
		`, owner, stackID, cardID).Scan(&stackExists, &cardExists)
		if err != nil {
			return err
		}
		if !stackExists {
			return models.ErrStackNotFound
		}
		if !cardExists {
			return models.ErrCardNotFound
		}
		query := `DELETE FROM stack_cards WHERE user_id = $1::text::uuid AND stack_id = $2::text::uuid AND card_id = $3::text::uuid`
		if present {
			query = `INSERT INTO stack_cards (user_id, stack_id, card_id)
			         VALUES ($1::text::uuid, $2::text::uuid, $3::text::uuid) ON CONFLICT DO NOTHING`
		}
		_, err = tx.Exec(ctx, query, owner, stackID, cardID)
		return err
	})
}
