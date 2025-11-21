from fastapi import FastAPI, HTTPException, Depends
from fastapi.responses import PlainTextResponse
from fastapi.middleware.cors import CORSMiddleware
import requests
import json
import pandas as pd
from io import StringIO
from typing import List, Dict
from routes import ia_recipes
from routes.ia_recipes import RecipeResponse, get_random_recipe_title


app = FastAPI(
    title="Mercadona Category API",
    version="1.0.0",
    description="Expone datos de categorías de Mercadona en formato JSON o CSV."
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

API_BASE = "https://tienda.mercadona.es/api/categories/{category}/"

def fetch_category(category_id: int, lang: str = "es", wh: str = "vlc1", timeout: int = 10) -> dict:
    url = API_BASE.format(category=category_id)
    params = {"lang": lang, "wh": wh}
    try:
        r = requests.get(url, params=params, timeout=timeout)
        r.raise_for_status()
    except requests.exceptions.RequestException as e:
        raise HTTPException(status_code=502, detail=f"Error al obtener datos de Mercadona: {e}")

    try:
        return r.json()
    except json.JSONDecodeError:
        raise HTTPException(status_code=502, detail="Respuesta JSON inválida desde Mercadona.")

def flatten_products(data: dict) -> list[dict]:
    categoria_principal = data.get("name", "N/A")
    productos = []
    for subcategoria in data.get("categories", []):
        nombre_subcategoria = subcategoria.get("name")
        for producto in subcategoria.get("products", []):
            precios = producto.get("price_instructions", {}) or {}
            productos.append({
                "Categoria": categoria_principal,
                "Subcategoria": nombre_subcategoria,
                "Nombre_Producto": producto.get("display_name", ""),
                "Envase": producto.get("packaging", ""),
                "Precio_Total": precios.get("unit_price"),
                "Precio_Referencia": precios.get("reference_price"),
                "Formato_Referencia": precios.get("reference_format", "")
            })
    return productos

@app.get("/health")
def health():
    return {"status": "ok"}

@app.get("/mercadona/category/{category_id}")
def get_category(category_id: int, lang: str = "es", wh: str = "vlc1"):
    data = fetch_category(category_id, lang, wh)
    filas = flatten_products(data)
    return {
        "categoria": data.get("name"),
        "category_id": category_id,
        "total": len(filas),
        "productos": filas
    }

@app.get("/mercadona/category/{category_id}/best_prices")
def best_prices(category_id: int, lang: str = "es", wh: str = "vlc1"):
    data = fetch_category(category_id=category_id, lang=lang, wh=wh)
    filas = flatten_products(data)

    mejores: Dict[str, dict] = {}
    for p in filas:
        sub = p.get("Subcategoria")
        name = p.get("Nombre_Producto")
        price = p.get("Precio_Total")
        if sub is None or name is None or price is None:
            continue
        try:
            price_num = float(price)
        except (TypeError, ValueError):
            try:
                price_num = float(str(price).replace("€", "").replace(",", "."))
            except Exception:
                continue

        if sub not in mejores or price_num < mejores[sub]["price"]:
            mejores[sub] = {
                "subcategory_name": sub,
                "subcategory_id": None,
                "name": name,
                "price": price_num,
                "currency": "€",
            }

    return {"items": list(mejores.values())}

@app.post("/ia/recipe/suggest", response_model=ia_recipes.RecipeResponse)
def suggest_recipe_main(
    payload: ia_recipes.RecipeRequest,
    db = Depends(ia_recipes.get_db)
):
    """
    Versión del endpoint /ia/recipe/suggest definida directamente en main.py,
    usando la lógica y modelos que ya tienes en routes/ia_recipes.py
    """
    cur = db.cursor(dictionary=True)
    focus = (payload.focus or "").lower()
    recipe_title = get_random_recipe_title(cur)
    # Puedes ajustar estos valores por defecto según lo que quieras
    if focus == "ahorrar":
        # receta muy barata, sin límite de kcal
        max_price = 100.0
        max_kcal = None
    elif focus == "dieta":
        # receta “de dieta”: límite de kcal razonable, precio más laxo
        max_price = 10.0
        max_kcal = 600.0
    else:
        # sin enfoque: límites neutrales o sin límites
        max_price = None
        max_kcal = None

    cur = db.cursor(dictionary=True)

    # Usamos la función de ia_recipes para construir la receta
    r = ia_recipes.build_single_recipe(
        cur,
        name=recipe_title,
        max_price=max_price,
        max_kcal=max_kcal,
        focus=focus
    )

    cur.close()

    if not r:
        raise HTTPException(
            status_code=404,
            detail="No se ha podido generar ninguna receta con los parámetros actuales."
        )

    return r
