package service

import (
	"bytes"
	"context"
	"image"
	"image/jpeg"

	"cardholder/backend/internal/models"
)

const MaxPhotoBytes = 64 * 1024

func (s *Service) CardPhoto(ctx context.Context, owner, id string) ([]byte, error) {
	if err := validateCardID(id); err != nil {
		return nil, err
	}
	return s.store.CardPhoto(ctx, owner, id)
}

func (s *Service) DeletePhoto(ctx context.Context, owner, id, expectedVersion string) (models.Card, error) {
	if err := validateCardID(id); err != nil {
		return models.Card{}, err
	}
	return s.store.SetCardPhoto(ctx, owner, id, expectedVersion, nil)
}

func (s *Service) PutPhoto(ctx context.Context, owner, id, expectedVersion string, data []byte) (models.Card, error) {
	if err := validateCardID(id); err != nil {
		return models.Card{}, err
	}
	// Reject oversized dimensions before allocating the pixel buffer.
	config, err := jpeg.DecodeConfig(bytes.NewReader(data))
	if err != nil || config.Width != 320 || config.Height != 320 {
		return models.Card{}, models.InputError("Нужен JPEG размером 320 × 320 пикселей")
	}
	photo, err := jpeg.Decode(bytes.NewReader(data))
	if err != nil {
		return models.Card{}, models.InputError("Не удалось прочитать фотографию")
	}
	clean, err := encodePhoto(photo, MaxPhotoBytes)
	if err != nil {
		return models.Card{}, err
	}
	return s.store.SetCardPhoto(ctx, owner, id, expectedVersion, clean)
}

func encodePhoto(photo image.Image, limit int) ([]byte, error) {
	// Only keep pixels. Discard EXIF, comments, and any trailing data.
	var clean bytes.Buffer
	for _, quality := range []int{86, 75, 60} {
		clean.Reset()
		if err := jpeg.Encode(&clean, photo, &jpeg.Options{Quality: quality}); err != nil {
			return nil, err
		}
		if clean.Len() <= limit {
			return clean.Bytes(), nil
		}
	}
	return nil, models.InputError("Не удалось сжать фотографию до 64 КиБ")
}
