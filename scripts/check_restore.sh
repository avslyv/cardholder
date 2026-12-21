#!/bin/sh
# Exercise the baseline and a real archive restore without opening the app DB.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d /tmp/cardholder-restore.XXXXXXXX)
cleanup() {
  if [ -f "$work/db/postmaster.pid" ]; then
    pg_ctl -D "$work/db" -m fast -w stop >/dev/null || return 1
  fi
  case "$work" in /tmp/cardholder-restore.????????) find "$work" -depth -delete ;; esac
}
trap cleanup EXIT
export PGHOST="$work" PGUSER=cardholder PGPORT=15998 PGDATABASE=postgres
unset PGSERVICE PGHOSTADDR PGOPTIONS
initdb -D "$work/db" --encoding=UTF8 --locale=C --auth-local=trust --auth-host=reject -U "$PGUSER" >/dev/null
pg_ctl -D "$work/db" -l "$work/log" -o "-h '' -k $work -p $PGPORT" -w start >/dev/null
psql -Xq -v ON_ERROR_STOP=1 -1 -f backend/migrations/000001_baseline.sql
# Generate 1000 distinct synthetic 320x320 JPEGs, with no external image files.
cat > "$work/photos.go" <<'GO'
package main

import (
  "bytes"
  "encoding/hex"
  "fmt"
  "image"
  "image/color"
  "image/jpeg"
)

func main() {
  for i := 0; i < 1000; i++ {
    img := image.NewGray(image.Rect(0,0,320,320))
    for bit := 0; bit < 10; bit++ {
      if i & (1 << bit) != 0 {
        for y := 0; y < 320; y++ {
          for x := bit * 32; x < (bit+1)*32; x++ {
            img.SetGray(x,y,color.Gray{Y: 255})
          }
        }
      }
    }
    var buf bytes.Buffer
    if err := jpeg.Encode(&buf,img,nil); err != nil { panic(err) }
    fmt.Println(hex.EncodeToString(buf.Bytes()))
  }
}
GO
go run "$work/photos.go" > "$work/photos"
psql -Xq -v ON_ERROR_STOP=1 <<SQL
CREATE TEMP TABLE fixture (id uuid DEFAULT gen_random_uuid(), data text);
\copy fixture(data) FROM '$work/photos'
INSERT INTO users (email, password_hash) VALUES ('restore@example.test','unused');
INSERT INTO cards (id, user_id, full_name, photo_jpeg, photo_version)
SELECT f.id, u.id, 'Fixture', decode(f.data,'hex'), sha256(decode(f.data,'hex')) FROM fixture f CROSS JOIN users u;
SQL
manifest() {
  psql -XAt -v ON_ERROR_STOP=1 -d "$1" -c "SELECT id, encode(sha256(photo_jpeg),'hex')
    FROM cards WHERE photo_version=sha256(photo_jpeg) ORDER BY id"
}
manifest postgres > "$work/before"
test "$(cut -d'|' -f2 "$work/before" | sort -u | wc -l | tr -d ' ')" = 1000
pg_dump -Fc -f "$work/backup" postgres
createdb restored
pg_restore --exit-on-error -d restored "$work/backup"
manifest restored > "$work/after"
cmp "$work/before" "$work/after"
echo 'Verified 1000 distinct JPEGs, card UUIDs and SHA-256 versions after pg_restore.'
