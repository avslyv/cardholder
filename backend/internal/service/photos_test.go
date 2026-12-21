package service

import (
	"bytes"
	"image"
	"image/jpeg"
	"testing"
)

func TestEncodePhotoKeepsBestQualityAtLimit(t *testing.T) {
	photo := image.NewGray(image.Rect(0, 0, 320, 320))
	for i := range photo.Pix {
		photo.Pix[i] = byte(i)
	}
	var best bytes.Buffer
	if err := jpeg.Encode(&best, photo, &jpeg.Options{Quality: 86}); err != nil {
		t.Fatal(err)
	}
	// Measure the reference with the current encoder, independent of Go version.
	got, err := encodePhoto(photo, best.Len())
	if err != nil || !bytes.Equal(got, best.Bytes()) {
		t.Fatalf("unexpected quality at the exact limit: %d bytes, %v", len(got), err)
	}
	smaller, err := encodePhoto(photo, best.Len()-1)
	if err != nil || len(smaller) >= best.Len() {
		t.Fatalf("expected a smaller JPEG: %d bytes, %v", len(smaller), err)
	}
	if _, err := encodePhoto(photo, 1); err == nil {
		t.Fatal("an impossible size limit must fail")
	}
}
