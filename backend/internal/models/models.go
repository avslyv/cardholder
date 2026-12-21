package models

import (
	"errors"
	"time"
)

var (
	ErrUnauthorized       = errors.New("unauthorized")
	ErrStackNotFound      = errors.New("stack not found")
	ErrStackNameTaken     = errors.New("stack name taken")
	ErrStackProtected     = errors.New("protected stack")
	ErrCardChanged        = errors.New("card changed")
	ErrPersonalCardExists = errors.New("personal card already exists")
	ErrCardIDConflict     = errors.New("card id conflict")
	ErrPhotoNotFound      = errors.New("photo not found")
	ErrCardNotFound       = errors.New("card not found")
	ErrEmailTaken         = errors.New("email taken")
	ErrRecoveryExists     = errors.New("recovery code already exists")
)

type InputError string

func (e InputError) Error() string { return string(e) }

type Credentials struct {
	Email    string `json:"email"`
	Password string `json:"password"`
}

type PasswordReset struct {
	Credentials
	Code string `json:"code"`
}

type PasswordChange struct {
	Credentials
	NewPassword string `json:"new_password"`
}

type RecoveryRequest struct {
	Credentials
	Replace bool `json:"replace"`
}

type RecoveryCode struct {
	Code string `json:"code"`
}

type Session struct {
	Token string `json:"token"`
	Email string `json:"email"`
}

type User struct {
	ID           string
	Email        string
	PasswordHash string
}

type Stack struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	IsFavorites bool     `json:"is_favorites"`
	CardIDs     []string `json:"card_ids"`
}

type CardKind string

const (
	Person  CardKind = "person"
	Company CardKind = "company"
)

type CardInput struct {
	Kind          CardKind `json:"kind,omitempty"`
	FullName      string   `json:"full_name"`
	Company       string   `json:"company"`
	Position      string   `json:"position"`
	Phone         string   `json:"phone"`
	Email         string   `json:"email"`
	URL           string   `json:"url"`
	Address       string   `json:"address"`
	Birthday      string   `json:"birthday"`
	SocialProfile string   `json:"social_profile"`
	Messenger     string   `json:"messenger"`
	Notes         string   `json:"notes"`
	Icon          string   `json:"icon"`
	Color         string   `json:"color"`
	Pattern       string   `json:"pattern"`
	Finish        string   `json:"finish"`
	ShowContacts  bool     `json:"show_contacts"`
}

// A card belongs to either the profile or the collection for its lifetime.
type CardCreate struct {
	CardInput
	IsPersonal bool   `json:"is_personal,omitempty"`
	ID         string `json:"id"`
}

type CardUpdate struct {
	CardInput
	ExpectedUpdatedAt *time.Time `json:"expected_updated_at,omitempty"`
}

type CardMerge struct {
	CardInput
	DuplicateID        string    `json:"duplicate_id"`
	UpdatedAt          time.Time `json:"updated_at"`
	DuplicateUpdatedAt time.Time `json:"duplicate_updated_at"`
}

type Card struct {
	ID string `json:"id"`
	CardInput
	IsPersonal   bool      `json:"-"`
	PhotoVersion string    `json:"photo_version,omitempty"`
	CreatedAt    time.Time `json:"created_at"`
	UpdatedAt    time.Time `json:"updated_at"`
}
