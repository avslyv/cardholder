package main

import (
	"context"
	"log/slog"
	"strings"
	"testing"
)

func TestStartupRequiresDatabase(t *testing.T) {
	for _, test := range []struct{ name, dsn, want string }{
		{"missing", "", "DATABASE_URL is required"},
		{"malformed", "postgres://127.0.0.1:bad", "configure PostgreSQL"},
		{"unreachable", "host=/no-such-cardholder-socket user=test dbname=test", "connect to PostgreSQL"},
	} {
		t.Run(test.name, func(t *testing.T) {
			t.Setenv("DATABASE_URL", test.dsn)
			err := run(context.Background(), slog.Default())
			if err == nil || !strings.Contains(err.Error(), test.want) {
				t.Fatalf("startup error = %v, want %q", err, test.want)
			}
		})
	}
}
