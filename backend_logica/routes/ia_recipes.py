from fastapi import APIRouter, HTTPException, Depends
from pydantic import BaseModel
import mysql.connector
import random

router = APIRouter()

# ---------- CONEXIÓN BBDD ----------
def get_db():
    conn = mysql.connector.connect(
        host="127.0.0.1",
        user="root",
        password="password_segura",
        database="precios_comparados"
    )
    try:
        yield conn
    finally:
        conn.close()

# ---------- MODELOS ----------
class RecipeConstraints(BaseModel):
    max_calories: int | None = None
    max_price: float | None = None
    n_recipes: int = 1

class Ingredient(BaseModel):
    product_id: int
    name: str
    brand: str | None = None
    chain: str | None = None
    store: str | None = None
    pack_qty: float | None = None
    uom_code: str | None = None
    unit_price: float
    pack_price: float
    total_kcal: float       

class RecipeResponse(BaseModel):
    recipe_name: str
    total_price: float
    total_kcal: float
    ingredients: list[Ingredient]

class RecipeRequest(BaseModel):
    user_id: int
    focus: str | None = None  # "ahorrar" o "dieta"


# ---------- PALABRAS CLAVE ----------
PROTEIN_KEYWORDS = ["pollo", "pavo", "ternera", "cerdo", "atun", "atún", "huevo", "huevos", "salmon", "salmón"]
CARB_KEYWORDS    = ["arroz", "pasta", "espagueti", "macarrones", "patata", "patatas", "quinoa", "cuscús", "pan"]
VEG_KEYWORDS     = ["cebolla", "tomate", "pimiento", "espinaca", "espinacas", "calabacín", "zanahoria", "brócoli", "lechuga"]
EXTRA_KEYWORDS   = ["aceite", "sal", "pimienta", "ajo", "salsa", "especias"]

# ---------- UTILIDADES SQL ----------
def fetch_products_by_keywords(cur, keywords, limit=50):
    """
    Busca productos por palabras clave y devuelve, para cada producto,
    información de precio y tienda/cadena.
    """
    if not keywords:
        return []

    like_clauses = " OR ".join(["p.name LIKE %s" for _ in keywords])

    sql = f"""
        SELECT
            p.product_id,
            p.name,
            p.brand,

            -- precios
            MIN(poe.price_per_base) AS unit_price,
            MIN(poe.price_total)    AS pack_price,

            -- info de envase
            p.pack_qty,
            p.uom_code,

            -- info de tienda/cadena (escojo una cualquiera con MIN)
            MIN(s.name)   AS store_name,
            MIN(ch.name)  AS chain_name

        FROM product p
        JOIN price_obs_enriched poe
            ON poe.product_id = p.product_id
        JOIN store s
            ON s.store_id = poe.store_id
        JOIN chain ch
            ON ch.chain_id = s.chain_id
        WHERE ({like_clauses})
        GROUP BY
            p.product_id,
            p.name,
            p.brand,
            p.pack_qty,
            p.uom_code
        ORDER BY unit_price ASC
        LIMIT %s
    """

    params = [f"%{k}%" for k in keywords] + [limit]
    cur.execute(sql, params)
    rows = cur.fetchall()
    return rows





def calc_totals(p_row):

    price = float(p_row["unit_price"])
    total_kcal = 0.0
    return price, total_kcal



# ---------- GENERADOR DE UNA RECETA ----------
def build_single_recipe(
    cur,
    name: str,
    max_price: float | None,
    max_kcal: float | None,
    focus: str | None = None
) -> RecipeResponse | None:
    print("\n[build_single_recipe] INICIO")
    print(f"  name={name!r}, max_price={max_price}, max_kcal={max_kcal}, focus={focus!r}")

    focus = (focus or "").lower()

    try:
        proteins = fetch_products_by_keywords(cur, PROTEIN_KEYWORDS, limit=30)
        print(f"[build_single_recipe] Proteínas encontradas: {len(proteins)}")
    except Exception as e:
        print(f"[build_single_recipe] ERROR al buscar proteínas: {e}")
        return None

    try:
        carbs = fetch_products_by_keywords(cur, CARB_KEYWORDS, limit=30)
        print(f"[build_single_recipe] Carbohidratos encontrados: {len(carbs)}")
    except Exception as e:
        print(f"[build_single_recipe] ERROR al buscar carbohidratos: {e}")
        return None

    try:
        vegs = fetch_products_by_keywords(cur, VEG_KEYWORDS, limit=50)
        print(f"[build_single_recipe] Verduras encontradas: {len(vegs)}")
    except Exception as e:
        print(f"[build_single_recipe] ERROR al buscar verduras: {e}")
        return None

    try:
        extras = fetch_products_by_keywords(cur, EXTRA_KEYWORDS, limit=20)
        print(f"[build_single_recipe] Extras encontrados: {len(extras)}")
    except Exception as e:
        print(f"[build_single_recipe] ERROR al buscar extras: {e}")
        return None

    if not proteins:
        print("[build_single_recipe] ABORT: lista de proteínas vacía")
        return None
    if not carbs:
        print("[build_single_recipe] ABORT: lista de carbohidratos vacía")
        return None
    if not vegs:
        print("[build_single_recipe] ABORT: lista de verduras vacía")
        return None
    if not extras:
        print("[build_single_recipe] ABORT: lista de extras vacía")
        return None

    best_combo = None
    best_score = None

    intentos = 0
    descartadas_por_precio = 0
    descartadas_por_kcal = 0
    errores_calc_totals = 0

    print("[build_single_recipe] Empiezo bucle de búsqueda de combinaciones (200 intentos máx.)")

    for _ in range(200):
        intentos += 1

        try:
            prot = random.choice(proteins)
            carb = random.choice(carbs)
            veg1 = random.choice(vegs)
            veg2 = random.choice(vegs)
            extra = random.choice(extras)
        except Exception as e:
            print(f"[build_single_recipe] ERROR al elegir productos aleatorios: {e}")
            continue

        selected = [prot, carb, veg1, veg2, extra]

        total_price = 0.0
        total_kcal = 0.0

        for p in selected:
            try:
                p_price, p_kcal = calc_totals(p)
            except Exception as e:
                errores_calc_totals += 1
                print(f"[build_single_recipe] ERROR en calc_totals para producto {p}: {e}")
                total_price = None
                break

            if p_price is None:
                errores_calc_totals += 1
                print(f"[build_single_recipe] calc_totals devolvió None para {p}")
                total_price = None
                break

            total_price += p_price
            total_kcal += p_kcal

        if total_price is None:
            continue

        if max_price is not None and total_price > max_price:
            descartadas_por_precio += 1
            continue

        if max_kcal is not None and total_kcal > max_kcal:
            descartadas_por_kcal += 1
            continue

        if focus == "ahorrar":
            score = -total_price
        elif focus == "dieta":
            score = -total_kcal
        else:
            score = 0.0
            if max_price:
                score += total_price / max_price
            if max_kcal:
                score += total_kcal / max_kcal

        if best_score is None or score > best_score:
            best_score = score
            best_combo = (selected, total_price, total_kcal)

    # ---- FUERA DEL BUCLE ----
    if not best_combo:
        print("[build_single_recipe] FIN sin combinación válida.")
        print(f"  intentos_totales={intentos}")
        print(f"  descartadas_por_precio={descartadas_por_precio}")
        print(f"  descartadas_por_kcal={descartadas_por_kcal}")
        print(f"  errores_calc_totals={errores_calc_totals}")
        return None

    selected, total_price, total_kcal = best_combo

    print("[build_single_recipe] ¡Encontrada mejor combinación!")
    print(f"  total_price={total_price}, total_kcal={total_kcal}, score={best_score}")
    print("  Productos seleccionados (product_id, name, unit_price):")
    for p in selected:
        try:
            print(f"    - {p['product_id']} | {p['name']} | unit_price={p.get('unit_price')}")
        except Exception as e:
            print(f"      (ERROR imprimiendo producto {p}: {e})")

    ingredients: list[Ingredient] = []
    for p in selected:
        try:
            ing_price, ing_kcal = calc_totals(p)

            ingredients.append(
                Ingredient(
                    product_id = p["product_id"],
                    name       = p["name"],
                    brand      = p.get("brand"),
                    chain      = p.get("chain_name"),
                    store      = p.get("store_name"),
                    pack_qty   = p.get("pack_qty"),
                    uom_code   = p.get("uom_code"),
                    unit_price = float(p["unit_price"]),
                    pack_price = float(p["pack_price"]),
                    total_kcal = round(ing_kcal, 0),
                )
            )
        except Exception as e:
            print(f"[build_single_recipe] ERROR construyendo Ingredient para {p}: {e}")

    print(f"[build_single_recipe] Ingredientes finales construidos: {len(ingredients)}")

    return RecipeResponse(
        recipe_name = name,
        total_price = round(total_price, 2),
        total_kcal  = round(total_kcal, 0),
        ingredients = ingredients,
    )


# ---------- ENDPOINT POR RESTRICCIONES EXPLÍCITAS ----------
@router.post("/recipes/by_constraints", response_model=list[RecipeResponse])
def recommend_recipes(
    constraints: RecipeConstraints,
    db = Depends(get_db)
):
    cur = db.cursor(dictionary=True)

    # Reparte los límites totales entre las recetas que quieres
    per_recipe_max_kcal = None
    per_recipe_max_price = None

    if constraints.max_calories is not None:
        per_recipe_max_kcal = constraints.max_calories / constraints.n_recipes
    if constraints.max_price is not None:
        per_recipe_max_price = constraints.max_price / constraints.n_recipes

    recipes: list[RecipeResponse] = []

    for i in range(constraints.n_recipes):
        r = build_single_recipe(
            cur,
            name=f"Receta {i+1}",
            max_price=per_recipe_max_price,
            max_kcal=per_recipe_max_kcal,
            focus=None  # aquí no usamos enfoque, es puramente por restricciones
        )
        if not r:
            # si no puede generar más recetas que cumplan, salimos
            break
        recipes.append(r)

    cur.close()

    if not recipes:
        raise HTTPException(
            status_code=404,
            detail="No se han encontrado combinaciones de productos que cumplan las restricciones."
        )

    return recipes

def get_random_recipe_title(cur) -> str:
    """
    Devuelve el título de una receta de la tabla `recipes`.
    Si no hay ninguna, devuelve un genérico.
    """
    try:
        cur.execute("SELECT title FROM recipes ORDER BY RAND() LIMIT 1")
        row = cur.fetchone()
        if row and "title" in row:
            return row["title"]
    except Exception as e:
        print(f"[get_random_recipe_title] ERROR: {e}")
    return "Receta personalizada"
