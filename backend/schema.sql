CREATE TABLE IF NOT EXISTS products (
    sku  TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    unit TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS stock_snapshots (
    sku      TEXT NOT NULL REFERENCES products(sku),
    day      DATE NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity >= 0),
    PRIMARY KEY (sku, day)
);

CREATE TABLE IF NOT EXISTS customer_orders (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id TEXT NOT NULL,
    request_id UUID NOT NULL,
    confirmed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (customer_id, request_id)
);

CREATE TABLE IF NOT EXISTS order_lines (
    order_id BIGINT NOT NULL REFERENCES customer_orders(id),
    sku TEXT NOT NULL REFERENCES products(sku),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    PRIMARY KEY (order_id, sku)
);

ALTER TABLE customer_orders ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'confirmée'
    CHECK (status IN ('confirmée','expédiée','annulée'));
ALTER TABLE products ADD COLUMN IF NOT EXISTS lead_days integer NOT NULL DEFAULT 7 CHECK (lead_days BETWEEN 1 AND 90);
ALTER TABLE products ADD COLUMN IF NOT EXISTS safety_stock integer NOT NULL DEFAULT 2 CHECK (safety_stock >= 0);
ALTER TABLE products
    ADD COLUMN IF NOT EXISTS categorie TEXT
        CHECK (categorie IN ('Visage', 'Corps')),
    ADD COLUMN IF NOT EXISTS format_ml INTEGER
        CHECK (format_ml > 0);
ALTER TABLE customer_orders ADD COLUMN IF NOT EXISTS closed_at timestamptz;

CREATE TABLE IF NOT EXISTS stock_users (
    login text PRIMARY KEY, display_name text NOT NULL,
    role text NOT NULL CHECK (role IN ('client','responsable','analyste','admin')),
    salt text NOT NULL, digest text NOT NULL
);
CREATE TABLE IF NOT EXISTS stock_sessions (
    token_hash text PRIMARY KEY, login text NOT NULL REFERENCES stock_users,
    expires_at timestamptz NOT NULL DEFAULT (now() + interval '8 hours')
);
CREATE TABLE IF NOT EXISTS receipts (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    login text NOT NULL REFERENCES stock_users, request_id uuid NOT NULL,
    sku text NOT NULL REFERENCES products, quantity integer NOT NULL CHECK(quantity>0),
    received_at timestamptz NOT NULL DEFAULT now(), UNIQUE(login,request_id)
);
CREATE TABLE IF NOT EXISTS datasets (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, title text NOT NULL,
    description text NOT NULL, category text NOT NULL, source text NOT NULL,
    owner_login text NOT NULL REFERENCES stock_users, imported_at timestamptz NOT NULL DEFAULT now(),
    total_rows integer NOT NULL, rejected integer NOT NULL, issues jsonb NOT NULL
);
CREATE TABLE IF NOT EXISTS dataset_sales (
    dataset_id bigint REFERENCES datasets ON DELETE CASCADE, sku text REFERENCES products,
    day date NOT NULL, sold integer NOT NULL CHECK(sold>=0), available boolean NOT NULL,
    PRIMARY KEY(dataset_id,sku,day)
);
CREATE TABLE IF NOT EXISTS analyses (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, dataset_id bigint NOT NULL REFERENCES datasets ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(), result jsonb NOT NULL
);
CREATE INDEX IF NOT EXISTS order_lines_sku_idx ON order_lines(sku);

CREATE OR REPLACE VIEW available_stock AS
WITH latest_stock AS (
    SELECT DISTINCT ON (sku) sku, quantity
    FROM stock_snapshots
    WHERE day<=CURRENT_DATE
    ORDER BY sku, day DESC
),
reservations AS (
    SELECT sku, SUM(quantity) AS reserved
    FROM order_lines JOIN customer_orders ON customer_orders.id=order_lines.order_id
    WHERE customer_orders.status='confirmée'
    GROUP BY sku
)
SELECT
    s.sku,
    GREATEST(0, s.quantity - COALESCE(r.reserved, 0)) AS quantity
FROM latest_stock AS s
LEFT JOIN reservations AS r ON r.sku = s.sku;

CREATE TABLE IF NOT EXISTS product_images (
    sku TEXT PRIMARY KEY REFERENCES products(sku) ON DELETE CASCADE,
    content_type TEXT NOT NULL
        CHECK (content_type IN ('image/jpeg', 'image/png', 'image/webp')),
    image_data BYTEA NOT NULL
        CHECK (octet_length(image_data) BETWEEN 1 AND 5242880)
);

CREATE TABLE IF NOT EXISTS supplier_orders (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sku TEXT NOT NULL REFERENCES products(sku),
    supplier_name TEXT NOT NULL CHECK (length(trim(supplier_name)) > 0),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    created_by TEXT NOT NULL REFERENCES stock_users(login),
    request_id UUID NOT NULL,
    ordered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    receipt_id BIGINT UNIQUE REFERENCES receipts(id),
    UNIQUE (created_by, request_id)
);


ALTER TABLE products
    ADD COLUMN IF NOT EXISTS prix_dh NUMERIC(10, 2)
    CHECK (prix_dh >= 0);

ALTER TABLE order_lines
    ADD COLUMN IF NOT EXISTS prix_unitaire_dh NUMERIC(10, 2)
    CHECK (prix_unitaire_dh >= 0);

ALTER TABLE customer_orders
    ADD COLUMN IF NOT EXISTS delivery_address VARCHAR(250),
    ADD COLUMN IF NOT EXISTS delivery_city    VARCHAR(100),
    ADD COLUMN IF NOT EXISTS delivery_phone   VARCHAR(30);
ALTER TABLE stock_users
    ADD COLUMN IF NOT EXISTS delivery_address VARCHAR(250),
    ADD COLUMN IF NOT EXISTS delivery_city VARCHAR(100),
    ADD COLUMN IF NOT EXISTS delivery_phone VARCHAR(30);
