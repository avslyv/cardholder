package repository

import (
	"context"
	"errors"
	"fmt"
	"time"

	"cardholder/backend/internal/models"
	"cardholder/backend/migrations"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type Postgres struct {
	pool *pgxpool.Pool
}

var _ StoreRepository = (*Postgres)(nil)

func NewPostgres(pool *pgxpool.Pool) *Postgres {
	return &Postgres{pool: pool}
}

// Initialize verifies the connection and prepares the schema before serving requests.
func (p *Postgres) Initialize(ctx context.Context) error {
	if err := p.pool.Ping(ctx); err != nil {
		return fmt.Errorf("connect to PostgreSQL: %w", err)
	}
	if err := migrations.Apply(ctx, p.pool); err != nil {
		return fmt.Errorf("initialize PostgreSQL schema: %w", err)
	}
	return nil
}

func (p *Postgres) CreateUserWithSession(
	ctx context.Context, email, passwordHash string, tokenHash []byte, createdAt, expiresAt time.Time,
) error {
	result, err := p.pool.Exec(ctx, `
		WITH account AS (
			INSERT INTO users (email, password_hash) VALUES ($1, $2)
			ON CONFLICT (email) DO NOTHING
			RETURNING id
		), favorites AS (
			INSERT INTO stacks (user_id, name, is_favorites)
			SELECT id, 'Избранное', true FROM account
		)
		INSERT INTO sessions (token_hash, user_id, created_at, expires_at)
		SELECT $3, id, $4, $5 FROM account
	`, email, passwordHash, tokenHash, createdAt, expiresAt)
	if err != nil {
		return fmt.Errorf("insert account and session: %w", err)
	}
	if result.RowsAffected() == 0 {
		return models.ErrEmailTaken
	}
	return nil
}

func (p *Postgres) UserByEmail(ctx context.Context, email string) (models.User, error) {
	var user models.User
	err := p.pool.QueryRow(ctx, `
		SELECT id::text, email, password_hash FROM users WHERE email = $1
	`, email).Scan(&user.ID, &user.Email, &user.PasswordHash)
	if errors.Is(err, pgx.ErrNoRows) {
		return models.User{}, models.ErrUnauthorized
	}
	if err != nil {
		return models.User{}, fmt.Errorf("select account: %w", err)
	}
	return user, nil
}

func (p *Postgres) CreateSession(ctx context.Context, user models.User, tokenHash []byte, createdAt, expiresAt time.Time) error {
	// Serialize with password resets and reject logins verified against an old password.
	result, err := p.pool.Exec(ctx, `
		INSERT INTO sessions (token_hash, user_id, created_at, expires_at)
		SELECT $1, id, $2, $3 FROM users WHERE id = $4::text::uuid AND password_hash = $5 FOR UPDATE
	`, tokenHash, createdAt, expiresAt, user.ID, user.PasswordHash)
	if err != nil {
		return fmt.Errorf("insert session: %w", err)
	}
	if result.RowsAffected() == 0 {
		return models.ErrUnauthorized
	}
	return nil
}

func (p *Postgres) HasRecoveryCode(ctx context.Context, owner string) (bool, error) {
	var exists bool
	err := p.pool.QueryRow(ctx, `
		SELECT recovery_code_hash IS NOT NULL FROM users WHERE id = $1::text::uuid
	`, owner).Scan(&exists)
	if errors.Is(err, pgx.ErrNoRows) {
		return false, models.ErrUnauthorized
	}
	return exists, err
}

func (p *Postgres) SetRecoveryCode(ctx context.Context, user models.User, digest []byte, replace bool) error {
	result, err := p.pool.Exec(ctx, `
		UPDATE users SET recovery_code_hash = $1 WHERE id = $2::text::uuid AND password_hash = $3
			AND ($4 OR recovery_code_hash IS NULL)
	`, digest, user.ID, user.PasswordHash, replace)
	if err != nil {
		return fmt.Errorf("set recovery code: %w", err)
	}
	if result.RowsAffected() == 0 {
		if !replace {
			return models.ErrRecoveryExists
		}
		return models.ErrUnauthorized
	}
	return nil
}

func (p *Postgres) ChangePassword(ctx context.Context, user models.User, passwordHash string, keepSession []byte) error {
	return pgx.BeginFunc(ctx, p.pool, func(tx pgx.Tx) error {
		result, err := tx.Exec(ctx, `
			UPDATE users SET password_hash = $1 WHERE id = $2::text::uuid AND password_hash = $3
			AND EXISTS (SELECT 1 FROM sessions WHERE user_id = users.id AND token_hash = $4)
		`, passwordHash, user.ID, user.PasswordHash, keepSession)
		if err != nil {
			return fmt.Errorf("change password: %w", err)
		}
		if result.RowsAffected() == 0 {
			return models.ErrUnauthorized
		}
		_, err = tx.Exec(ctx, `
			DELETE FROM sessions WHERE user_id = $1::text::uuid AND token_hash <> $2
		`, user.ID, keepSession)
		return err
	})
}

func (p *Postgres) ResetPassword(ctx context.Context, email, passwordHash string, digest, replacement []byte) error {
	return pgx.BeginFunc(ctx, p.pool, func(tx pgx.Tx) error {
		var id string
		err := tx.QueryRow(ctx, `
			UPDATE users SET password_hash = $1, recovery_code_hash = $2
			WHERE email = $3 AND recovery_code_hash = $4 RETURNING id::text
		`, passwordHash, replacement, email, digest).Scan(&id)
		if errors.Is(err, pgx.ErrNoRows) {
			return models.ErrUnauthorized
		}
		if err != nil {
			return fmt.Errorf("reset password: %w", err)
		}
		if _, err := tx.Exec(ctx, "DELETE FROM sessions WHERE user_id = $1::text::uuid", id); err != nil {
			return fmt.Errorf("revoke sessions: %w", err)
		}
		return nil
	})
}

func (p *Postgres) SessionOwner(ctx context.Context, tokenHash []byte, now time.Time) (string, error) {
	var owner string
	err := p.pool.QueryRow(ctx, `
		SELECT user_id::text FROM sessions
		WHERE token_hash = $1 AND created_at <= $2 AND expires_at > $2
	`, tokenHash, now).Scan(&owner)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", models.ErrUnauthorized
	}
	if err != nil {
		return "", fmt.Errorf("select session owner: %w", err)
	}
	return owner, nil
}

func (p *Postgres) DeleteSession(ctx context.Context, tokenHash []byte) error {
	_, err := p.pool.Exec(ctx, "DELETE FROM sessions WHERE token_hash = $1", tokenHash)
	if err != nil {
		return fmt.Errorf("delete session: %w", err)
	}
	return nil
}

func (p *Postgres) DeleteExpiredSessions(ctx context.Context) error {
	_, err := p.pool.Exec(ctx, "DELETE FROM sessions WHERE expires_at <= now()")
	if err != nil {
		return fmt.Errorf("delete expired sessions: %w", err)
	}
	return nil
}
