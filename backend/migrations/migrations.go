package migrations

import (
	"context"
	_ "embed"
	"fmt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

//go:embed 000001_baseline.sql
var baseline string

// Apply creates the application's tables and indexes if they are missing.
func Apply(ctx context.Context, db *pgxpool.Pool) error {
	return pgx.BeginFunc(ctx, db, func(tx pgx.Tx) error {
		// Serialize concurrent starts before checking for existing relations.
		if _, err := tx.Exec(ctx, "SELECT pg_advisory_xact_lock(641593814325744001)"); err != nil {
			return fmt.Errorf("lock schema: %w", err)
		}
		_, err := tx.Exec(ctx, baseline)
		return err
	})
}
