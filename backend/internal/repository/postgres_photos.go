package repository

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"

	"cardholder/backend/internal/models"

	"github.com/jackc/pgx/v5"
)

func (p *Postgres) CardPhoto(ctx context.Context, owner, id string) ([]byte, error) {
	var jpeg []byte
	err := p.pool.QueryRow(ctx, `
		SELECT photo_jpeg FROM cards
		WHERE user_id = $1::text::uuid AND id = $2::text::uuid`, owner, id).Scan(&jpeg)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, models.ErrCardNotFound
	}
	if err != nil {
		return nil, fmt.Errorf("read photo: %w", err)
	}
	if jpeg == nil {
		return nil, models.ErrPhotoNotFound
	}
	return jpeg, nil
}

// Lock before comparing versions so even a repeated DELETE waits for a pending PUT.
func (p *Postgres) SetCardPhoto(ctx context.Context, owner, id, expectedVersion string, jpeg []byte) (models.Card, error) {
	var version []byte
	if jpeg != nil {
		sum := sha256.Sum256(jpeg)
		version = sum[:]
	}
	var card models.Card
	err := pgx.BeginTxFunc(ctx, p.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		var err error
		card, err = scanCard(tx.QueryRow(ctx, "SELECT "+cardColumns+`
			FROM cards WHERE user_id = $1::text::uuid AND id = $2::text::uuid FOR UPDATE`, owner, id))
		if errors.Is(err, pgx.ErrNoRows) {
			return models.ErrCardNotFound
		}
		if err != nil {
			return err
		}

		// A retry after a lost response may already have the desired result.
		if card.PhotoVersion == hex.EncodeToString(version) {
			return nil
		}
		if card.PhotoVersion != expectedVersion {
			return models.ErrCardChanged
		}
		card, err = scanCard(tx.QueryRow(ctx, `
			UPDATE cards SET photo_jpeg = $3, photo_version = $4, updated_at = clock_timestamp()
			WHERE user_id = $1::text::uuid AND id = $2::text::uuid
			RETURNING `+cardColumns, owner, id, jpeg, version))
		return err
	})
	if err != nil {
		return models.Card{}, fmt.Errorf("change photo: %w", err)
	}
	return card, nil
}
