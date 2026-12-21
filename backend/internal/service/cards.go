package service

import (
	"context"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"cardholder/backend/internal/models"
)

var uuidPattern = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`)
var cardIDv4 = regexp.MustCompile(`(?i)^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$`)
var cardColorPattern = regexp.MustCompile(`^#[0-9a-fA-F]{6}$`)

func (s *Service) ListCards(ctx context.Context, owner string) ([]models.Card, error) {
	return s.store.ListCards(ctx, owner)
}

func (s *Service) CreateCard(ctx context.Context, owner string, input models.CardCreate) (models.Card, error) {
	if err := normalizeCard(&input.CardInput, s.now()); err != nil {
		return models.Card{}, err
	}
	if !cardIDv4.MatchString(input.ID) {
		return models.Card{}, models.InputError("Укажите UUID версии 4 в поле id")
	}
	input.ID = strings.ToLower(input.ID)
	return s.store.CreateCard(ctx, owner, input)
}

func (s *Service) UpdateCard(ctx context.Context, owner, id string, input models.CardUpdate) (models.Card, error) {
	if err := validateCardID(id); err != nil {
		return models.Card{}, err
	}
	if err := normalizeCard(&input.CardInput, s.now()); err != nil {
		return models.Card{}, err
	}
	return s.store.UpdateCard(ctx, owner, id, input)
}

func (s *Service) MergeCards(ctx context.Context, owner, id string, input models.CardMerge) (models.Card, error) {
	if err := validateCardID(id); err != nil {
		return models.Card{}, err
	}
	if err := validateCardID(input.DuplicateID); err != nil {
		return models.Card{}, err
	}
	if strings.EqualFold(id, input.DuplicateID) || input.UpdatedAt.IsZero() || input.DuplicateUpdatedAt.IsZero() {
		return models.Card{}, models.InputError("Укажите две разные визитки и даты их обновления")
	}
	if err := normalizeCard(&input.CardInput, s.now()); err != nil {
		return models.Card{}, err
	}
	input.DuplicateID = strings.ToLower(input.DuplicateID)
	return s.store.MergeCards(ctx, owner, strings.ToLower(id), input)
}

func (s *Service) DeleteCard(ctx context.Context, owner, id string) error {
	if err := validateCardID(id); err != nil {
		return err
	}
	return s.store.DeleteCard(ctx, owner, id)
}

func validateCardID(id string) error {
	if !uuidPattern.MatchString(id) {
		return models.InputError("Некорректный идентификатор визитки")
	}
	return nil
}

// Match the original host and port before either platform normalizes them.
// Dart's Uri parser accepts signed/hex ports and escapes some invalid host characters.
var cardAuthority = regexp.MustCompile(`^(?:[^\s/?#@%\\:\[\]{}|^\x60"<>]+|\[[0-9A-Fa-f:.]+\])(?::([0-9]*))?$`)

func validCardURL(raw string) bool {
	u, err := url.Parse(raw)
	if err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Hostname() == "" || u.User != nil {
		return false
	}
	_, authority, _ := strings.Cut(raw, "://")
	if end := strings.IndexAny(authority, "/?#"); end >= 0 {
		authority = authority[:end]
	}
	if !cardAuthority.MatchString(authority) || strings.ContainsFunc(raw, unicode.IsSpace) || strings.Contains(raw, "\\") {
		return false
	}
	if port := u.Port(); port != "" {
		if _, err := strconv.ParseUint(port, 10, 16); err != nil {
			return false
		}
	}
	// url.Parse does not check percent escapes in RawQuery.
	_, err = url.QueryUnescape(u.RawQuery)
	return err == nil
}

func normalizeCard(input *models.CardInput, now time.Time) error {
	for _, field := range []struct {
		value   *string
		max     int
		message models.InputError
	}{
		{&input.FullName, 120, "Проверьте имя и фамилию. Максимум 120 символов"},
		{&input.Company, 120, "Проверьте название компании. Максимум 120 символов"},
		{&input.Position, 120, "Проверьте должность. Максимум 120 символов"},
		{&input.Phone, 32, "Проверьте телефон. Максимум 32 символа"},
		{&input.URL, 2048, "Проверьте URL. Максимум 2048 символов"},
		{&input.Address, 512, "Проверьте адрес. Максимум 512 символов"},
		{&input.SocialProfile, 512, "Проверьте профиль в соцсети. Максимум 512 символов"},
		{&input.Messenger, 512, "Проверьте мессенджер. Максимум 512 символов"},
	} {
		*field.value = strings.TrimSpace(*field.value)
		if utf8.RuneCountInString(*field.value) > field.max || strings.ContainsFunc(*field.value, unicode.IsControl) {
			return field.message
		}
	}
	switch input.Kind {
	case models.Person:
		if input.FullName == "" {
			return models.InputError("Укажите имя и фамилию")
		}
	case models.Company:
		if input.Company == "" {
			return models.InputError("Укажите название компании")
		}
	default:
		return models.InputError("Неизвестный тип визитки")
	}
	input.Email = strings.TrimSpace(input.Email)
	if input.Email != "" && !isEmail(input.Email) {
		return models.InputError("Укажите корректный email")
	}
	if input.URL != "" && !validCardURL(input.URL) {
		return models.InputError("Укажите ссылку с https:// или http://")
	}
	input.Birthday = strings.TrimSpace(input.Birthday)
	if input.Birthday != "" {
		date, err := time.Parse(time.DateOnly, input.Birthday)
		if err != nil || date.Year() < 1 || date.After(now) {
			return models.InputError("Проверьте дату рождения. Формат ГГГГ-ММ-ДД, не позднее сегодняшнего дня")
		}
	}
	input.Notes = strings.ReplaceAll(strings.TrimSpace(input.Notes), "\r\n", "\n")
	input.Notes = strings.ReplaceAll(input.Notes, "\r", "\n")
	if utf8.RuneCountInString(input.Notes) > 2000 || strings.ContainsFunc(input.Notes, func(r rune) bool {
		return r != '\n' && unicode.IsControl(r)
	}) {
		return models.InputError("Проверьте заметки. Максимум 2000 символов")
	}
	input.Icon = strings.TrimSpace(input.Icon)
	switch input.Icon {
	case "":
		input.Icon = "badge"
	case "badge", "smile", "happy", "heart", "star", "work", "camera", "palette", "code", "music",
		"rocket", "bolt", "diamond", "fire", "trophy",
		"sun", "moon", "flower", "leaf", "paw",
		"school", "book", "science", "medicine", "scales",
		"laptop", "brush", "mic", "headphones", "gamepad",
		"home", "car", "plane", "globe", "pin",
		"coffee", "restaurant", "fitness", "football", "bike",
		"emojiSmile", "emojiLaugh", "emojiLove", "emojiCool", "emojiParty",
		"emojiHeart", "emojiStar", "emojiFire", "emojiSparkles", "emojiRocket",
		"emojiWave", "emojiLike", "emojiClap", "emojiHandshake", "emojiMuscle",
		"emojiCat", "emojiDog", "emojiFox", "emojiPanda", "emojiUnicorn",
		"emojiSun", "emojiRainbow", "emojiClover", "emojiBlossom", "emojiSunflower",
		"emojiBriefcase", "emojiLaptop", "emojiBulb", "emojiTarget", "emojiCrown",
		"emojiArt", "emojiCamera", "emojiGuitar", "emojiGame", "emojiBall",
		"emojiCoffee", "emojiPizza", "emojiCake", "emojiDiamond", "emojiGlobe":
	default:
		return models.InputError("Выберите значок визитки")
	}
	input.Pattern = strings.TrimSpace(input.Pattern)
	switch input.Pattern {
	case "":
		input.Pattern = "waves"
	case "waves", "rings", "stripes", "dots", "none",
		"sparkles", "honeycomb", "flowers", "mountains", "orbits",
		"diamonds", "zigzag", "checkers", "arches", "rays",
		"leaves", "confetti", "equalizer", "skyline", "sunset",
		"cubes", "weave", "pinwheels", "maze", "circuit",
		"hearts", "paws", "notes", "clouds", "ripples",
		"forest", "sailboat", "balloon", "compass", "planet":
	default:
		return models.InputError("Выберите рисунок визитки")
	}
	input.Finish = strings.TrimSpace(input.Finish)
	switch input.Finish {
	case "":
		input.Finish = "plain"
	case "plain", "matte", "holographic", "embossed", "glass", "metal":
	default:
		return models.InputError("Выберите покрытие визитки")
	}
	input.Color = strings.TrimSpace(input.Color)
	if input.Color != "" && !cardColorPattern.MatchString(input.Color) {
		return models.InputError("Укажите цвет в формате #RRGGBB")
	}
	input.Color = strings.ToUpper(input.Color)
	return nil
}
