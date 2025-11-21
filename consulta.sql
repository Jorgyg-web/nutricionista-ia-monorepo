USE precios_comparados;

-- 0. USERS (usuarios de la aplicación)
CREATE TABLE IF NOT EXISTS users (
  user_id INT AUTO_INCREMENT PRIMARY KEY,
  email VARCHAR(255) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  full_name VARCHAR(255) NULL,
  role ENUM('admin','user') NOT NULL DEFAULT 'user',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_login_at TIMESTAMP NULL
);

CREATE TABLE IF NOT EXISTS user_preferences (
  id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT NOT NULL,
  likes TEXT NULL,          -- gustos, objetivos, preferencias
  intolerances TEXT NULL,   -- intolerancias, alergias
  focus VARCHAR(20) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_user_pref_user FOREIGN KEY (user_id)
    REFERENCES users(user_id),
  CONSTRAINT uq_user_pref_user UNIQUE (user_id)
);

USE precios_comparados;

-- Recetas
CREATE TABLE IF NOT EXISTS recipes (
  id INT AUTO_INCREMENT PRIMARY KEY,
  slug VARCHAR(100) NOT NULL UNIQUE,
  title VARCHAR(255) NOT NULL,
  description TEXT NULL,
  total_kcal INT NULL,
  servings   INT NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Ingredientes de cada receta
CREATE TABLE IF NOT EXISTS recipe_ingredients (
  id INT AUTO_INCREMENT PRIMARY KEY,
  recipe_id INT NOT NULL,
  ingredient VARCHAR(255) NOT NULL,
  quantity VARCHAR(100) NULL, -- texto libre: "200 g", "1 cucharada", etc.
  amount DECIMAL(10,2) NULL ,
  unit   VARCHAR(50)   NULL,
  position INT NOT NULL DEFAULT 1,
  FOREIGN KEY (recipe_id) REFERENCES recipes(id)
);


-- 1. CITY
CREATE TABLE IF NOT EXISTS city (
  city_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(200) NOT NULL,
  region VARCHAR(200) NULL,
  country VARCHAR(2) NOT NULL DEFAULT 'ES',
  CONSTRAINT uq_city UNIQUE (name, country, region)
);

-- 2. CHAIN (Cadena: Mercadona, DIA)
CREATE TABLE IF NOT EXISTS chain (
  chain_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(200) NOT NULL UNIQUE
);

-- 3. STORE (Tienda física o online)
CREATE TABLE IF NOT EXISTS store (
  store_id INT AUTO_INCREMENT PRIMARY KEY,
  chain_id INT NOT NULL,
  city_id INT, -- Puede ser NULL si es online genérico
  name VARCHAR(200) NULL,
  address VARCHAR(300) NULL,
  latitude FLOAT NULL,
  longitude FLOAT NULL,
  FOREIGN KEY (chain_id) REFERENCES chain(chain_id),
  FOREIGN KEY (city_id) REFERENCES city(city_id),
  CONSTRAINT uq_store UNIQUE (chain_id, city_id, name, address)
);

-- 4. CATEGORY
CREATE TABLE IF NOT EXISTS category (
  category_id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(200) NOT NULL UNIQUE,
  parent_id INT NULL,
  FOREIGN KEY (parent_id) REFERENCES category(category_id)
);

-- 5. UOM (Unidades de Medida)
CREATE TABLE IF NOT EXISTS uom (
  uom_code VARCHAR(20) PRIMARY KEY,
  to_base DECIMAL(18,6) NOT NULL,
  base_type VARCHAR(10) NOT NULL,
  CONSTRAINT ck_uom_base_type CHECK (base_type IN ('mass', 'volume', 'unit'))
);

-- 6. PRODUCT (Producto Maestro)
CREATE TABLE IF NOT EXISTS product (
  product_id INT AUTO_INCREMENT PRIMARY KEY,
  ean VARCHAR(50) NULL,
  name VARCHAR(300) NOT NULL,
  brand VARCHAR(200) NULL,
  category_id INT NULL,
  uom_code VARCHAR(20) NOT NULL,
  pack_qty DECIMAL(18,6) NOT NULL DEFAULT 1,
  is_private_label BOOLEAN NOT NULL DEFAULT 0,
  FOREIGN KEY (category_id) REFERENCES category(category_id),
  FOREIGN KEY (uom_code) REFERENCES uom(uom_code),
  CONSTRAINT uq_product UNIQUE (ean, name, brand, uom_code, pack_qty)
);

-- 7. PRICE_OBSERVATION (Precios)
CREATE TABLE IF NOT EXISTS price_observation (
  price_obs_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  product_id INT NOT NULL,
  store_id INT NOT NULL,
  price_total DECIMAL(10,2) NOT NULL,
  currency CHAR(3) NOT NULL DEFAULT 'EUR',
  observed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  source VARCHAR(200) NULL,
  FOREIGN KEY (product_id) REFERENCES product(product_id),
  FOREIGN KEY (store_id) REFERENCES store(store_id)
);

-- 8. ENTITY_EMBEDDING (Capa vectorial para búsquedas semánticas)
-- Aquí guardarás los vectores (embeddings) generados por tu modelo
-- para productos, tiendas o categorías.
CREATE TABLE IF NOT EXISTS entity_embedding (
  embedding_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  entity_type ENUM('product','store','category') NOT NULL,
  entity_id INT NOT NULL,
  model VARCHAR(100) NOT NULL,         -- p.ej. 'text-embedding-3-small'
  embedding LONGBLOB NOT NULL,         -- almacena el vector serializado (JSON, binario, etc.)
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_entity_embedding (entity_type, entity_id, model)
  -- Ojo: no se puede referenciar con FK a varias tablas a la vez;
  -- la aplicación debe asegurar que (entity_type, entity_id) exista.
);

-- VISTA: Precio Enriquecido (Calcula precio por unidad base)
CREATE OR REPLACE VIEW price_obs_enriched AS
SELECT
  po.price_obs_id,
  po.product_id,
  po.store_id,
  po.price_total,
  po.currency,
  po.observed_at,
  po.source,
  p.uom_code,
  p.pack_qty,
  u.base_type,
  u.to_base,
  CASE
    WHEN u.base_type IN ('mass', 'volume')
      THEN po.price_total / NULLIF(p.pack_qty * u.to_base, 0)
    ELSE po.price_total / NULLIF(p.pack_qty, 0)
  END AS price_per_base
FROM price_observation po
JOIN product p ON p.product_id = po.product_id
JOIN uom u ON u.uom_code = p.uom_code;


USE precios_comparados;

-- Opcional: si quieres limpiar antes (¡ojo! borra datos)
-- DELETE FROM recipe_ingredients;
-- DELETE FROM recipes;

INSERT INTO recipes (id, slug, title, description, total_kcal, servings)
VALUES
  (1,  'pechuga-pollo-arroz-integral', 'Pechuga de pollo a la plancha con arroz integral',
   'Receta sencilla y saludable a base de pollo a la plancha y arroz integral.', 650, 2),
  (2,  'atun-pasta-tomate', 'Pasta con atún y tomate',
   'Pasta rápida con atún en conserva y salsa de tomate.', 700, 2),
  (3,  'tortilla-espinacas', 'Tortilla de espinacas',
   'Tortilla jugosa con espinacas, ideal para cena ligera.', 450, 2),
  (4,  'arroz-verduras', 'Arroz con verduras salteadas',
   'Arroz blanco con mezcla de verduras salteadas.', 600, 2),
  (5,  'ensalada-pasta-atun', 'Ensalada de pasta con atún',
   'Ensalada fría de pasta, atún y verduras frescas.', 550, 2),
  (6,  'pollo-horno-patatas', 'Pollo al horno con patatas',
   'Muslos de pollo al horno con patatas y ajo.', 800, 3),
  (7,  'salteado-ternera-verduras', 'Salteado de ternera con verduras',
   'Salteado tipo wok con ternera y verduras variadas.', 650, 2),
  (8,  'pasta-espinacas-queso', 'Pasta con espinacas y queso',
   'Pasta corta con espinacas salteadas y queso fundido.', 700, 2),
  (9,  'huevos-revueltos-tomate', 'Huevos revueltos con tomate',
   'Huevos revueltos con tomate fresco y cebolla.', 400, 1),
  (10, 'cuscu-verduras', 'Cuscús con verduras',
   'Cuscús aromatizado con calabacín, zanahoria y pimiento.', 550, 2),
  (11, 'ensalada-garbanzos-atun', 'Ensalada de garbanzos con atún',
   'Ensalada completa con garbanzos, atún y verduras.', 600, 2),
  (12, 'salmon-horno-brocoli', 'Salmón al horno con brócoli',
   'Lomos de salmón al horno acompañados de brócoli al vapor.', 650, 2),
  (13, 'wok-pavo-arroz', 'Wok de pavo con arroz y verduras',
   'Salteado de pavo con arroz y verduras crujientes.', 700, 2),
  (14, 'quinoa-pollo-verduras', 'Quinoa con pollo y verduras',
   'Plato completo de quinoa con pollo y mezcla de verduras.', 650, 2),
  (15, 'pasta-boloñesa-ligera', 'Pasta boloñesa ligera',
   'Pasta con salsa boloñesa de ternera magra y tomate.', 800, 3),
  (16, 'hummus-pan-pita', 'Hummus con pan de pita y crudités',
   'Hummus casero servido con pan de pita y verduras crudas.', 500, 2),
  (17, 'revuelto-setas-espinacas', 'Revuelto de setas y espinacas',
   'Revuelto de huevos con setas y espinacas.', 450, 2),
  (18, 'lentejas-verduras', 'Lentejas guisadas con verduras',
   'Guiso de lentejas con zanahoria, pimiento y cebolla.', 750, 3),
  (19, 'ensalada-arroz-atun', 'Ensalada de arroz con atún',
   'Ensalada fría de arroz con atún, maíz y verduras.', 600, 2),
  (20, 'wrap-pollo-verduras', 'Wrap de pollo con verduras',
   'Tortilla de trigo rellena de pollo, lechuga y tomate.', 550, 2);

-- INGREDIENTES
INSERT INTO recipe_ingredients (recipe_id, ingredient, quantity, amount, unit, position)
VALUES
  -- 1. Pechuga de pollo a la plancha con arroz integral
  (1, 'Pechuga de pollo',          '200 g',       200, 'g',      1),
  (1, 'Arroz integral',            '120 g',       120, 'g',      2),
  (1, 'Aceite de oliva',           '1 cucharada',   1, 'cda',    3),
  (1, 'Sal',                       'al gusto',    NULL, NULL,    4),
  (1, 'Pimienta negra',            'al gusto',    NULL, NULL,    5),

  -- 2. Pasta con atún y tomate
  (2, 'Pasta corta',               '120 g',       120, 'g',      1),
  (2, 'Atún en lata',              '1 lata',        1, 'unidad', 2),
  (2, 'Salsa de tomate',           '80 g',         80, 'g',      3),
  (2, 'Aceite de oliva',           '1 cucharadita',1, 'cdita',   4),
  (2, 'Sal',                       'al gusto',    NULL, NULL,    5),

  -- 3. Tortilla de espinacas
  (3, 'Huevos',                    '3 unidades',    3, 'unidad', 1),
  (3, 'Espinacas frescas',         '60 g',         60, 'g',      2),
  (3, 'Aceite de oliva',           '1 cucharadita',1, 'cdita',   3),
  (3, 'Sal',                       'al gusto',    NULL, NULL,    4),

  -- 4. Arroz con verduras salteadas
  (4, 'Arroz blanco',              '120 g',       120, 'g',      1),
  (4, 'Zanahoria',                 '1 unidad',      1, 'unidad', 2),
  (4, 'Pimiento rojo',             '1/2 unidad', NULL, NULL,     3),
  (4, 'Cebolla',                   '1/2 unidad', NULL, NULL,     4),
  (4, 'Aceite de oliva',           '1 cucharada',   1, 'cda',    5),
  (4, 'Sal',                       'al gusto',    NULL, NULL,    6),

  -- 5. Ensalada de pasta con atún
  (5, 'Pasta corta',               '120 g',       120, 'g',      1),
  (5, 'Atún en lata',              '1 lata',        1, 'unidad', 2),
  (5, 'Tomate',                    '1 unidad',      1, 'unidad', 3),
  (5, 'Maíz dulce',                '40 g',         40, 'g',      4),
  (5, 'Aceite de oliva',           '1 cucharada',   1, 'cda',    5),
  (5, 'Sal',                       'al gusto',    NULL, NULL,    6),

  -- 6. Pollo al horno con patatas
  (6, 'Muslos de pollo',           '2 unidades',    2, 'unidad', 1),
  (6, 'Patatas',                   '2 unidades',    2, 'unidad', 2),
  (6, 'Ajo',                       '2 dientes',     2, 'unidad', 3),
  (6, 'Aceite de oliva',           '1 cucharada',   1, 'cda',    4),
  (6, 'Sal',                       'al gusto',    NULL, NULL,    5),
  (6, 'Pimienta',                  'al gusto',    NULL, NULL,    6),

  -- 7. Salteado de ternera con verduras
  (7, 'Ternera en tiras',          '150 g',       150, 'g',      1),
  (7, 'Brócoli',                   '80 g',         80, 'g',      2),
  (7, 'Zanahoria',                 '1 unidad',      1, 'unidad', 3),
  (7, 'Pimiento verde',            '1/2 unidad', NULL, NULL,     4),
  (7, 'Salsa de soja',             '1 cucharada',   1, 'cda',    5),
  (7, 'Aceite de oliva',           '1 cucharadita',1, 'cdita',   6),

  -- 8. Pasta con espinacas y queso
  (8, 'Pasta corta',               '120 g',       120, 'g',      1),
  (8, 'Espinacas frescas',         '60 g',         60, 'g',      2),
  (8, 'Queso rallado',             '30 g',         30, 'g',      3),
  (8, 'Aceite de oliva',           '1 cucharadita',1, 'cdita',   4),
  (8, 'Sal',                       'al gusto',    NULL, NULL,    5),

  -- 9. Huevos revueltos con tomate
  (9, 'Huevos',                    '2 unidades',    2, 'unidad', 1),
  (9, 'Tomate',                    '1 unidad',      1, 'unidad', 2),
  (9, 'Cebolla',                   '1/4 unidad', NULL, NULL,     3),
  (9, 'Aceite de oliva',           '1 cucharadita',1, 'cdita',   4),
  (9, 'Sal',                       'al gusto',    NULL, NULL,    5),

  -- 10. Cuscús con verduras
  (10,'Cuscús',                    '120 g',       120, 'g',      1),
  (10,'Calabacín',                 '1/2 unidad', NULL, NULL,     2),
  (10,'Zanahoria',                 '1 unidad',      1, 'unidad', 3),
  (10,'Pimiento rojo',             '1/2 unidad', NULL, NULL,     4),
  (10,'Aceite de oliva',           '1 cucharadita',1, 'cdita',   5),
  (10,'Sal',                       'al gusto',    NULL, NULL,    6),

  -- 11. Ensalada de garbanzos con atún
  (11,'Garbanzos cocidos',         '150 g',       150, 'g',      1),
  (11,'Atún en lata',              '1 lata',        1, 'unidad', 2),
  (11,'Tomate',                    '1 unidad',      1, 'unidad', 3),
  (11,'Cebolla',                   '1/4 unidad', NULL, NULL,     4),
  (11,'Aceite de oliva',           '1 cucharada',   1, 'cda',    5),
  (11,'Sal',                       'al gusto',    NULL, NULL,    6),

  -- 12. Salmón al horno con brócoli
  (12,'Lomo de salmón',            '150 g',       150, 'g',      1),
  (12,'Brócoli',                   '100 g',       100, 'g',      2),
  (12,'Aceite de oliva',           '1 cucharadita',1, 'cdita',   3),
  (12,'Sal',                       'al gusto',    NULL, NULL,    4),
  (12,'Pimienta',                  'al gusto',    NULL, NULL,    5),

  -- 13. Wok de pavo con arroz y verduras
  (13,'Pavo en tiras',             '150 g',       150, 'g',      1),
  (13,'Arroz blanco',              '120 g',       120, 'g',      2),
  (13,'Zanahoria',                 '1 unidad',      1, 'unidad', 3),
  (13,'Pimiento verde',            '1/2 unidad', NULL, NULL,     4),
  (13,'Salsa de soja',             '1 cucharada',   1, 'cda',    5),
  (13,'Aceite de oliva',           '1 cucharadita',1, 'cdita',   6),

  -- 14. Quinoa con pollo y verduras
  (14,'Quinoa',                    '100 g',       100, 'g',      1),
  (14,'Pechuga de pollo',          '120 g',       120, 'g',      2),
  (14,'Calabacín',                 '1/2 unidad', NULL, NULL,     3),
  (14,'Pimiento rojo',             '1/2 unidad', NULL, NULL,     4),
  (14,'Aceite de oliva',           '1 cucharadita',1, 'cdita',   5),
  (14,'Sal',                       'al gusto',    NULL, NULL,    6),

  -- 15. Pasta boloñesa ligera
  (15,'Pasta larga',               '120 g',       120, 'g',      1),
  (15,'Carne de ternera picada',   '100 g',       100, 'g',      2),
  (15,'Tomate triturado',          '120 g',       120, 'g',      3),
  (15,'Cebolla',                   '1/4 unidad', NULL, NULL,     4),
  (15,'Aceite de oliva',           '1 cucharadita',1, 'cdita',   5),
  (15,'Sal',                       'al gusto',    NULL, NULL,    6),

  -- 16. Hummus con pan de pita y crudités
  (16,'Garbanzos cocidos',         '150 g',       150, 'g',      1),
  (16,'Tahini',                    '20 g',         20, 'g',      2),
  (16,'Zumo de limón',             '1 cucharada',   1, 'cda',    3),
  (16,'Ajo',                       '1 diente',      1, 'unidad', 4),
  (16,'Aceite de oliva',           '1 cucharada',   1, 'cda',    5),
  (16,'Pan de pita',               '1 unidad',      1, 'unidad', 6),
  (16,'Zanahoria en bastones',     '50 g',         50, 'g',      7),

  -- 17. Revuelto de setas y espinacas
  (17,'Huevos',                    '3 unidades',    3, 'unidad', 1),
  (17,'Setas',                     '80 g',         80, 'g',      2),
  (17,'Espinacas frescas',         '50 g',         50, 'g',      3),
  (17,'Aceite de oliva',           '1 cucharadita',1, 'cdita',   4),
  (17,'Sal',                       'al gusto',    NULL, NULL,    5),

  -- 18. Lentejas guisadas con verduras
  (18,'Lentejas secas',            '120 g',       120, 'g',      1),
  (18,'Zanahoria',                 '1 unidad',      1, 'unidad', 2),
  (18,'Pimiento verde',            '1/2 unidad', NULL, NULL,     3),
  (18,'Cebolla',                   '1/2 unidad', NULL, NULL,     4),
  (18,'Ajo',                       '1 diente',      1, 'unidad', 5),
  (18,'Aceite de oliva',           '1 cucharada',   1, 'cda',    6),
  (18,'Sal',                       'al gusto',    NULL, NULL,    7),

  -- 19. Ensalada de arroz con atún
  (19,'Arroz blanco cocido',       '150 g',       150, 'g',      1),
  (19,'Atún en lata',              '1 lata',        1, 'unidad', 2),
  (19,'Maíz dulce',                '40 g',         40, 'g',      3),
  (19,'Pimiento rojo',             '1/4 unidad', NULL, NULL,     4),
  (19,'Aceite de oliva',           '1 cucharada',   1, 'cda',    5),
  (19,'Sal',                       'al gusto',    NULL, NULL,    6),

  -- 20. Wrap de pollo con verduras
  (20,'Tortilla de trigo',         '1 unidad',      1, 'unidad', 1),
  (20,'Pechuga de pollo',          '80 g',         80, 'g',      2),
  (20,'Lechuga',                   'hojas al gusto',NULL,NULL,   3),
  (20,'Tomate',                    '1/2 unidad', NULL, NULL,     4),
  (20,'Salsa de yogur o mayonesa', '1 cucharada',   1, 'cda',    5);
