package api

import (
	"net"
	"net/http"
	"net/netip"
	"strconv"
	"sync"
	"time"
)

const authAttemptsPerMinute = 20
const maxTrackedNetworks = 4096

type credentialLimiter struct {
	mu      sync.Mutex
	until   time.Time
	attempt map[string]uint8
}

func (l *credentialLimiter) limit(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		retry := l.retryAfter(networkOf(r.RemoteAddr), time.Now())
		if retry > 0 {
			seconds := (retry + time.Second - 1) / time.Second
			w.Header().Set("Retry-After", strconv.FormatInt(int64(seconds), 10))
			writeError(w, http.StatusTooManyRequests, "rate_limited", "Слишком много попыток. Повторите позже")
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (l *credentialLimiter) retryAfter(network string, now time.Time) time.Duration {
	l.mu.Lock()
	defer l.mu.Unlock()
	if !now.Before(l.until) {
		l.until = now.Truncate(time.Minute).Add(time.Minute)
		l.attempt = make(map[string]uint8)
	}
	count := l.attempt[network]
	if count >= authAttemptsPerMinute || (count == 0 && len(l.attempt) >= maxTrackedNetworks) {
		return l.until.Sub(now)
	}
	l.attempt[network] = count + 1
	return 0
}

func networkOf(remoteAddr string) string {
	host, _, err := net.SplitHostPort(remoteAddr)
	if err != nil {
		host = remoteAddr
	}
	address, err := netip.ParseAddr(host)
	if err != nil {
		return "unknown"
	}
	address = address.Unmap().WithZone("")
	if address.Is6() {
		return netip.PrefixFrom(address, 64).Masked().String()
	}
	return address.String()
}
