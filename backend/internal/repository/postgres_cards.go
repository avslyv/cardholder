package repository

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cardholder/backend/internal/models"

	"github.com/jackc/pgx/v5"
)

const cardColumns = `id::text, full_name, company, position, phone, email, icon, color, pattern, finish, show_contacts,
	url, address, coalesce(to_char(birthday, 'YYYY-MM-DD'), ''), social_profile, messenger, notes, kind, created_at, updated_at,
    coalesce(encode(photo_version, 'hex'), ''), is_personal`

func (p *Postgres) ListCards(ctx context.Context, owner string) ([]models.Card, error) {
	rows, err := p.pool.Query(ctx, `
		SELECT `+cardColumns+` FROM cards
		WHERE user_id = $1::text::uuid ORDER BY created_at DESC, id DESC
	`, owner)
	if err != nil {
		return nil, fmt.Errorf("query cards: %w", err)
	}
	cards, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (models.Card, error) {
		return scanCard(row)
	})
	if err != nil {
		return nil, fmt.Errorf("list cards: %w", err)
	}
	return cards, nil
}

func (p *Postgres) CreateCard(ctx context.Context, owner string, input models.CardCreate) (models.Card, error) {
	card, err := scanCard(p.pool.QueryRow(ctx, `
		INSERT INTO cards (user_id, full_name, company, position, phone, email, icon, color, pattern, show_contacts,
			url, address, birthday, social_profile, messenger, notes, kind, is_personal, finish, id)
		VALUES ($1::text::uuid, $2, $3, $4, $5, $6, $7, $8, $9, $10,
			$11, $12, NULLIF($13, '')::date, $14, $15, $16, $17, $18, $19, $20::text::uuid)
		ON CONFLICT DO NOTHING
		RETURNING `+cardColumns, owner, input.FullName, input.Company, input.Position, input.Phone, input.Email,
		input.Icon, input.Color, input.Pattern, input.ShowContacts,
		input.URL, input.Address, input.Birthday, input.SocialProfile, input.Messenger, input.Notes, input.Kind, input.IsPersonal, input.Finish, input.ID))
	if err == nil {
		return card, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return models.Card{}, fmt.Errorf("insert card: %w", err)
	}

	// A concurrent INSERT may have committed while we waited. Read its
	// current fields in a fresh snapshot, scoped to this owner. An existing
	// profile with a different ID is the other possible unique conflict.
	card, err = scanCard(p.pool.QueryRow(ctx, `SELECT `+cardColumns+` FROM cards
		WHERE user_id = $1::text::uuid AND (id = $2::text::uuid OR ($3 AND is_personal))
		ORDER BY (id = $2::text::uuid) DESC LIMIT 1`, owner, input.ID, input.IsPersonal))
	if errors.Is(err, pgx.ErrNoRows) {
		return models.Card{}, models.ErrCardIDConflict
	}
	if err != nil {
		return models.Card{}, fmt.Errorf("check existing card: %w", err)
	}
	if card.ID != input.ID {
		return models.Card{}, models.ErrPersonalCardExists
	}
	if card.IsPersonal != input.IsPersonal || card.CardInput != input.CardInput {
		return models.Card{}, models.ErrCardIDConflict
	}
	return card, nil
}

func (p *Postgres) UpdateCard(ctx context.Context, owner, id string, input models.CardUpdate) (models.Card, error) {
	if input.ExpectedUpdatedAt == nil {
		return updateCard(ctx, p.pool, owner, id, input.CardInput)
	}
	var card models.Card
	err := pgx.BeginFunc(ctx, p.pool, func(tx pgx.Tx) error {
		var version time.Time
		err := tx.QueryRow(ctx, `SELECT updated_at FROM cards
			WHERE user_id=$1::text::uuid AND id=$2::text::uuid FOR UPDATE`, owner, id).Scan(&version)
		if errors.Is(err, pgx.ErrNoRows) {
			return models.ErrCardNotFound
		}
		if err != nil {
			return err
		}
		if !version.Equal(*input.ExpectedUpdatedAt) {
			return models.ErrCardChanged
		}
		card, err = updateCard(ctx, tx, owner, id, input.CardInput)
		return err
	})
	return card, err
}

type cardWriter interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}

func updateCard(ctx context.Context, db cardWriter, owner, id string, input models.CardInput) (models.Card, error) {
	card, err := scanCard(db.QueryRow(ctx, `
        UPDATE cards SET full_name = $3, company = $4, position = $5, phone = $6, email = $7,
			icon = $8, color = $9, pattern = $10, show_contacts = $11, updated_at = clock_timestamp(),
			url = $12, address = $13, birthday = NULLIF($14, '')::date, social_profile = $15, messenger = $16, notes = $17, kind = $18, finish = $19
		WHERE user_id = $1::text::uuid AND id = $2::text::uuid
		RETURNING `+cardColumns, owner, id, input.FullName, input.Company, input.Position, input.Phone, input.Email,
		input.Icon, input.Color, input.Pattern, input.ShowContacts,
		input.URL, input.Address, input.Birthday, input.SocialProfile, input.Messenger, input.Notes, input.Kind, input.Finish))
	if errors.Is(err, pgx.ErrNoRows) {
		return models.Card{}, models.ErrCardNotFound
	}
	if err != nil {
		return models.Card{}, fmt.Errorf("update card: %w", err)
	}
	return card, nil
}

// The selected photo belongs to the surviving ID. Lock in UUID order even
// when two devices try to merge the same pair in opposite directions.
func (p *Postgres) MergeCards(ctx context.Context, owner, id string, m models.CardMerge) (models.Card, error) {
	var card models.Card
	err := pgx.BeginFunc(ctx, p.pool, func(tx pgx.Tx) error {
		rows, err := tx.Query(ctx, `
            SELECT id::text, updated_at, kind FROM cards
            WHERE user_id = $1::text::uuid AND NOT is_personal AND id IN ($2::text::uuid, $3::text::uuid)
            ORDER BY id FOR UPDATE`, owner, id, m.DuplicateID)
		if err != nil {
			return err
		}
		type version struct {
			ID      string
			Updated time.Time
			Kind    models.CardKind
		}
		versions, err := pgx.CollectRows(rows, pgx.RowToStructByPos[version])
		if err != nil {
			return err
		}
		if len(versions) != 2 {
			return models.ErrCardNotFound
		}
		for _, v := range versions {
			expected := m.UpdatedAt
			if v.ID == m.DuplicateID {
				expected = m.DuplicateUpdatedAt
			}
			if !v.Updated.Equal(expected) || v.Kind != m.Kind {
				return models.ErrCardChanged
			}
		}
		card, err = updateCard(ctx, tx, owner, id, m.CardInput)
		if err != nil {
			return err
		}
		if _, err = tx.Exec(ctx, `
            INSERT INTO stack_cards (user_id,stack_id,card_id)
            SELECT user_id,stack_id,$2::text::uuid FROM stack_cards
            WHERE user_id=$1::text::uuid AND card_id=$3::text::uuid
            ON CONFLICT DO NOTHING`, owner, id, m.DuplicateID); err != nil {
			return err
		}
		_, err = tx.Exec(ctx, `DELETE FROM cards WHERE user_id=$1::text::uuid AND id=$2::text::uuid`, owner, m.DuplicateID)
		return err
	})
	if err != nil {
		return models.Card{}, fmt.Errorf("merge cards: %w", err)
	}
	return card, nil
}

func (p *Postgres) DeleteCard(ctx context.Context, owner, id string) error {
	result, err := p.pool.Exec(ctx, `
		DELETE FROM cards WHERE user_id = $1::text::uuid AND id = $2::text::uuid
	`, owner, id)
	if err != nil {
		return fmt.Errorf("delete card: %w", err)
	}
	if result.RowsAffected() == 0 {
		return models.ErrCardNotFound
	}
	return nil
}

func scanCard(row pgx.Row) (models.Card, error) {
	var card models.Card
	err := row.Scan(&card.ID, &card.FullName, &card.Company, &card.Position, &card.Phone, &card.Email,
		&card.Icon, &card.Color, &card.Pattern, &card.Finish, &card.ShowContacts,
		&card.URL, &card.Address, &card.Birthday, &card.SocialProfile, &card.Messenger, &card.Notes, &card.Kind,
		&card.CreatedAt, &card.UpdatedAt, &card.PhotoVersion, &card.IsPersonal)
	return card, err
}
