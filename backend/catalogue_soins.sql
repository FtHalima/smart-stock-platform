WITH nouveaux_produits AS (
    INSERT INTO products (sku, name, unit)
    VALUES
        ('GEL_NETTOYANT', 'Gel nettoyant doux', 'flacon'),
        ('EAU_MICELLAIRE', 'Eau micellaire', 'flacon'),
        ('SOLAIRE_VISAGE', 'Crème solaire visage SPF 50', 'tube'),
        ('LAIT_CORPS', 'Lait hydratant corps', 'flacon'),
        ('GEL_DOUCHE', 'Gel douche doux', 'flacon'),
        ('BAUME_CORPS', 'Baume nourrissant corps', 'pot')
    ON CONFLICT (sku) DO NOTHING
    RETURNING sku
)
INSERT INTO stock_snapshots (sku, day, quantity)
SELECT sku, CURRENT_DATE, 0
FROM nouveaux_produits;

ALTER TABLE products
    ADD COLUMN IF NOT EXISTS categorie TEXT
        CHECK (categorie IN ('Visage', 'Corps')),
    ADD COLUMN IF NOT EXISTS format_ml INTEGER
        CHECK (format_ml > 0);

UPDATE products AS p
SET categorie = soin.categorie,
    format_ml = soin.format_ml
FROM (
    VALUES
        ('SERUM',          'Visage',  30),
        ('CREME',          'Visage',  50),
        ('GEL_NETTOYANT',  'Visage', 200),
        ('EAU_MICELLAIRE', 'Visage', 250),
        ('SOLAIRE_VISAGE', 'Visage',  50),
        ('LAIT_CORPS',     'Corps',  400),
        ('GEL_DOUCHE',     'Corps',  250),
        ('BAUME_CORPS',    'Corps',  200)
) AS soin(sku, categorie, format_ml)
WHERE p.sku = soin.sku;

UPDATE products AS p
SET prix_dh = tarif.prix_dh
FROM (
    VALUES
        ('SERUM',          362.00),
        ('CREME',          174.00),
        ('GEL_NETTOYANT',  184.00),
        ('EAU_MICELLAIRE',  71.00),
        ('SOLAIRE_VISAGE', 156.00),
        ('EAU_THERMAL',     85.00),
        ('LAIT_CORPS',     118.00),
        ('GEL_DOUCHE',      69.00),
        ('BAUME_CORPS',    110.00)
) AS tarif(sku, prix_dh)
WHERE p.sku = tarif.sku
  AND p.prix_dh IS NULL;
