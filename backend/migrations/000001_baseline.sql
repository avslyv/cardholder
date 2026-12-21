CREATE TABLE IF NOT EXISTS users (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    email varchar(254) NOT NULL UNIQUE CHECK (email <> ''),
    password_hash text NOT NULL,
    recovery_code_hash bytea CHECK (octet_length(recovery_code_hash) = 32)
);

CREATE TABLE IF NOT EXISTS sessions (
    token_hash bytea PRIMARY KEY CHECK (octet_length(token_hash) = 32),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL CHECK (expires_at > created_at)
);

CREATE INDEX IF NOT EXISTS sessions_user_id_idx ON sessions (user_id);
CREATE INDEX IF NOT EXISTS sessions_expires_at_idx ON sessions (expires_at);

CREATE TABLE IF NOT EXISTS cards (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    is_personal boolean NOT NULL DEFAULT false,
    kind varchar(10) NOT NULL DEFAULT 'person',
    full_name varchar(120) NOT NULL DEFAULT '',
    company varchar(120) NOT NULL DEFAULT '',
    position varchar(120) NOT NULL DEFAULT '',
    phone varchar(32) NOT NULL DEFAULT '',
    email varchar(254) NOT NULL DEFAULT '',
    created_at timestamptz NOT NULL DEFAULT now(),
    url varchar(2048) NOT NULL DEFAULT '',
    address varchar(512) NOT NULL DEFAULT '',
    birthday date,
    social_profile varchar(512) NOT NULL DEFAULT '',
    messenger varchar(512) NOT NULL DEFAULT '',
    notes varchar(2000) NOT NULL DEFAULT '',
    icon varchar(16) NOT NULL DEFAULT 'badge',
    color varchar(7) NOT NULL DEFAULT '' CHECK (color = '' OR color ~ '^#[0-9A-F]{6}$'),
    pattern varchar(16) NOT NULL DEFAULT 'waves',
    finish varchar(16) NOT NULL DEFAULT 'plain',
    show_contacts boolean NOT NULL DEFAULT false,
    photo_jpeg bytea STORAGE EXTERNAL CHECK (octet_length(photo_jpeg) BETWEEN 1 AND 65536),
    photo_version bytea CHECK (octet_length(photo_version) = 32),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT cards_photo_pair_check CHECK ((photo_jpeg IS NULL) = (photo_version IS NULL)),
    CONSTRAINT cards_kind_name_check CHECK (
        (kind = 'person' AND full_name ~ '[^[:space:]]') OR
        (kind = 'company' AND company ~ '[^[:space:]]')
    )
);

CREATE INDEX IF NOT EXISTS cards_owner_created_id_idx ON cards (user_id, created_at DESC, id DESC);

CREATE UNIQUE INDEX IF NOT EXISTS cards_personal_owner_idx
    ON cards (user_id) WHERE is_personal;

-- A shared owner in both foreign keys prevents cross-account memberships.
CREATE UNIQUE INDEX IF NOT EXISTS cards_owner_id_idx ON cards (user_id, id);

CREATE TABLE IF NOT EXISTS stacks (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name varchar(60) NOT NULL CHECK (name <> '' AND name = btrim(name)),
    is_favorites boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (user_id, id),
    CHECK (is_favorites = (name = 'Избранное'))
);

CREATE UNIQUE INDEX IF NOT EXISTS stacks_owner_name_idx
    ON stacks (user_id, lower(name COLLATE pg_unicode_fast));

CREATE TABLE IF NOT EXISTS stack_cards (
    user_id uuid NOT NULL,
    stack_id uuid NOT NULL,
    card_id uuid NOT NULL,
    PRIMARY KEY (stack_id, card_id),
    FOREIGN KEY (user_id, stack_id) REFERENCES stacks(user_id, id) ON DELETE CASCADE,
    FOREIGN KEY (user_id, card_id) REFERENCES cards(user_id, id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS stack_cards_card_id_idx ON stack_cards (card_id);
