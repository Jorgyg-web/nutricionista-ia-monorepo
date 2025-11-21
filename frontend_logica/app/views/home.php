<?php
$title = $title ?? 'Inicio';
$view = 'home';
?>
<h2>Bienvenido</h2>

<?php if (!isset($_SESSION['username'])): ?>

  <div class="card login">
    <h2>Tu asistente de recetas inteligentes</h2>
    <p class="muted">
      Para personalizar los mejores precios según tus gustos e intolerancias,
      primero debes iniciar sesión.
    </p>
    <p class="LogInP">
      <a class="btn LogInBtn" href="/?r=login">Iniciar sesión</a>
    </p>
  </div>

<?php else: ?>

  <div class="card home">
    <h2>Configura tu receta personalizada</h2>
    <p class="muted" style="margin-bottom: 20px;">
      Cuéntame qué te gusta, qué no puedes tomar y si prefieres <strong>ahorrar</strong> o
      centrarte más en <strong>dieta</strong>. Generaré una propuesta adaptada.
    </p>

    <form id="prefsForm" class="form">
      <div class="row">

        <!-- GUSTOS / OBJETIVOS -->
        <div class="full-width">
          <label for="likes">Gustos / objetivos</label>
          <textarea
            name="likes"
            id="likes"
            rows="3"
            placeholder="Ej: productos integrales, alto en proteína, frutas, sin azúcar añadido..."></textarea>
        </div>

        <!-- ENFOQUE: AHORRAR / DIETA -->
        <div class="full-width">
          <label>¿En qué quieres enfocarte?</label>
          <div class="radio-group">
            <label class="radio-pill">
              <input type="radio" name="focus" value="ahorrar" checked>
              <span>Ahorrar dinero</span>
            </label>
            <label class="radio-pill">
              <input type="radio" name="focus" value="dieta">
              <span>Dieta / comer más sano</span>
            </label>
          </div>
          <p class="muted" style="margin-top:6px; text-align:left;">
            Elige si prefieres priorizar el <strong>precio</strong> o una opción más
            <strong>ligera en calorías</strong>.
          </p>
        </div>

        <!-- INTOLERANCIAS DINÁMICAS -->
        <div class="full-width">
          <label>Intolerancias / alergias</label>

          <div id="intolerancesWrapper" class="tag-input-group">
            <!-- Primer input visible por defecto -->
            <div class="intolerance-row">
              <input
                type="text"
                name="intolerance[]"
                class="intolerance-input"
                list="intolerancesList"
                placeholder="Ej: sin lactosa, sin gluten, frutos secos..."
              />
            </div>
          </div>

          <!-- Sugerencias (datalist) -->
          <datalist id="intolerancesList">
            <option value="Sin gluten"></option>
            <option value="Sin lactosa"></option>
            <option value="Frutos secos"></option>
            <option value="Huevo"></option>
            <option value="Mariscos"></option>
            <option value="Soja"></option>
            <option value="Sésamo"></option>
            <option value="Sulfitos"></option>
            <option value="Mostaza"></option>
            <option value="Pescado"></option>
            <option value="Cacahuetes"></option>
            <option value="Celíaco"></option>
            <option value="Vegano"></option>
          </datalist>

          <!-- Botón para añadir más inputs -->
          <button type="button" id="addIntolerance" class="btn-ghost">
            <span class="plus">+</span>
            Añadir otra intolerancia
          </button>

          <!-- Campo oculto que se envía realmente al backend PHP -->
          <textarea name="intolerances" id="intolerances" hidden></textarea>
        </div>

        <!-- BOTÓN ENVIAR -->
        <div class="full-width LogInBtn" style="margin-top: 8px;">
          <button class="btn" type="submit" id="prefsSubmit">
            Guardar preferencias y generar receta
          </button>
        </div>
      </div>
    </form>

    <!-- Zona por si quieres pintar productos/precios más adelante -->
    <div id="results" style="margin-top: 20px;"></div>
  </div>

  <!-- CARD DONDE MOSTRAMOS LA RECETA DE LA IA -->
  <div class="card" id="aiRecipe" style="margin-top:16px; display:none;">
    <h2>Tu receta personalizada</h2>
    <h3 id="aiRecipeTitle" style="margin-top: 4px;"></h3>

    <!-- Totales receta -->
    <p id="aiRecipeSummary" class="muted" style="margin-top: 4px;"></p>

    <!-- Lista detallada de ingredientes -->
    <ul id="aiRecipeIngredients" style="margin-top: 12px;"></ul>
  </div>


<?php endif; ?>

<script>
const prefsForm   = document.getElementById('prefsForm');
const prefsSubmit = document.getElementById('prefsSubmit');
const results     = document.getElementById('results'); // para precios si lo usas después

// 🔹 INTOLERANCIAS DINÁMICAS
const intolerancesWrap   = document.getElementById('intolerancesWrapper');
const addIntoleranceBtn  = document.getElementById('addIntolerance');
const hiddenIntolerances = document.getElementById('intolerances');

// 🔹 RECETA IA
const aiRecipeCard        = document.getElementById('aiRecipe');
const aiRecipeTitle       = document.getElementById('aiRecipeTitle');
const aiRecipeIngredients = document.getElementById('aiRecipeIngredients');

// Añadir un nuevo input de intolerancia al pulsar "+"
if (addIntoleranceBtn && intolerancesWrap) {
  addIntoleranceBtn.addEventListener('click', () => {
    const row = document.createElement('div');
    row.className = 'intolerance-row';

    row.innerHTML = `
      <input
        type="text"
        name="intolerance[]"
        class="intolerance-input"
        list="intolerancesList"
        placeholder="Ej: sin lactosa, sin gluten, frutos secos..."
      />
    `;

    intolerancesWrap.appendChild(row);
  });
}

// Helper para intentar parsear JSON y, si viene HTML, mostrarlo como error
async function safeJson(res) {
  const text = await res.text();
  try {
    return JSON.parse(text);
  } catch (e) {
    console.error('Respuesta no JSON:', text);
    throw new Error('Respuesta no válida del servidor (no es JSON). Mira la consola para más detalles.');
  }
}

// Render de productos (si más adelante quieres seguir usando best_prices)
function renderItems(items){
  if(!items || !items.length){
    results.innerHTML = '<p class="muted">No hay datos.</p>';
    return;
  }

  results.innerHTML = items.map(item => `
    <div class="col">
      <div class="card">
        <h3>${item.name}</h3>
        <p class="muted">${item.category_name ?? ''}</p>
        <p><strong>${item.price.toFixed(2)} €</strong> — ${item.store_name}</p>
      </div>
    </div>
  `).join('');
}

// (opcional) Llamada a tu API de precios (Node)
async function fetchBestPrices(){
  if (!results) return;
  results.innerHTML = '';
  try {
    const res = await fetch('http://127.0.0.1:8000/mercadona/category/112/best_prices?lang=es&wh=vlc1');
    if(!res.ok) throw new Error('HTTP ' + res.status);
    const data = await safeJson(res);
    renderItems(data.items);
  } catch (e){
    results.innerHTML = `<div class="flash err">Error: ${e.message}</div>`;
  }
}

// 🔹 Llamar a la IA de recetas del backend con el enfoque (ahorrar/dieta)
async function fetchAiRecipe() {
  // user_id viene de PHP
  const userId = <?php echo isset($_SESSION['user_id']) ? (int)$_SESSION['user_id'] : 0; ?>;
  if (!userId) {
    throw new Error('Usuario no autenticado');
  }

  // Leer qué radio está seleccionada
  const focusInput = document.querySelector('input[name="focus"]:checked');
  const focus = focusInput ? focusInput.value : null; // "ahorrar" | "dieta" | null

  const payload = { user_id: userId };
  if (focus) {
    payload.focus = focus;
  }

  const res = await fetch('http://127.0.0.1:8000/ia/recipe/suggest', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload)
  });

  if (!res.ok) {
    const text = await res.text();
    console.error('Error HTTP en ia/recipe/suggest:', text);
    throw new Error('No se pudo generar la receta (HTTP ' + res.status + ')');
  }

  const data = await safeJson(res);

  aiRecipeCard.style.display = 'block';
  aiRecipeTitle.textContent =
    data.recipe_name ||
    data.name ||
    data.title ||
    data.recipe_title ||
    'Receta generada';


  // Totales de la receta (precio y kcal)
  const summaryEl = document.getElementById('aiRecipeSummary');
  const totalPrice = typeof data.total_price === 'number' ? data.total_price : null;
  const totalKcal  = typeof data.total_kcal  === 'number' ? data.total_kcal  : null;

  const summaryParts = [];
  if (totalPrice !== null) summaryParts.push(`Total aproximado: ${totalPrice.toFixed(2)} €`);
  if (totalKcal  !== null) summaryParts.push(`${totalKcal.toFixed(0)} kcal`);

  if (summaryEl) {
    summaryEl.textContent = summaryParts.join(' · ');
  }

  // Ingredientes detallados
  aiRecipeIngredients.innerHTML = (data.ingredients || []).map(i => {
    const chain = i.chain || '-';
    const store = i.store || '-';

    const packQty  = (typeof i.pack_qty === 'number') ? i.pack_qty : null;
    const uomCode  = i.uom_code || '';
    const packText = packQty !== null ? `${packQty} ${uomCode}`.trim() : (uomCode || '-');

    const unitPrice = (typeof i.unit_price === 'number') ? `${i.unit_price.toFixed(2)} €` : '-';
    const packPrice = (typeof i.pack_price === 'number') ? `${i.pack_price.toFixed(2)} €` : '-';

    const kcal = (typeof i.total_kcal === 'number') ? `${i.total_kcal.toFixed(0)} kcal` : '-';

    return `
      <li style="margin-bottom:8px;">
        <strong>${i.name}</strong>${i.brand ? ' — ' + i.brand : ''}<br>
        <small>Cadena: ${chain} · Tienda: ${store}</small><br>
        <small>Envase: ${packText} · Precio envase: ${packPrice} · Precio usado en la receta: ${unitPrice}</small><br>
        <small>Calorías ingrediente: ${kcal}</small>
      </li>
    `;
  }).join('');


}

<?php if (isset($_SESSION['username'])): ?>
// Solo si está logueado: primero guardamos preferencias en PHP, luego llamamos a la IA
if (prefsForm) {
  prefsForm.addEventListener('submit', async (e) => {
    e.preventDefault();

    // Construir el campo "intolerances" desde todos los inputs visibles
    if (intolerancesWrap && hiddenIntolerances) {
      const inputs = Array.from(
        intolerancesWrap.querySelectorAll('.intolerance-input')
      );

      const values = inputs
        .map(i => i.value.trim())
        .filter(v => v.length > 0);

      hiddenIntolerances.value = values.join(', ');
    }

    prefsSubmit.disabled = true;
    prefsSubmit.textContent = 'Guardando y generando receta...';

    try {
      // 1) Guardar preferencias en tu PHP
      const formData = new FormData(prefsForm);
      const res = await fetch('/?r=preferences.save', {
        method: 'POST',
        body: formData
      });

      if (!res.ok) {
        const text = await res.text();
        console.error('Error HTTP en preferences.save:', text);
        throw new Error('No se pudieron guardar las preferencias (HTTP ' + res.status + ')');
      }

      const data = await safeJson(res);
      if (!data.ok) {
        throw new Error(data.message || data.error || 'No se pudieron guardar las preferencias');
      }

      // 2) Llamar a la IA de recetas
      await fetchAiRecipe();

    } catch (err) {
      if (aiRecipeCard) {
        aiRecipeCard.style.display = 'block';
        aiRecipeTitle.textContent = 'Error al generar la receta';
        aiRecipeIngredients.innerHTML = `<li>${err.message}</li>`;
      } else {
        console.error(err);
      }
    } finally {
      prefsSubmit.disabled = false;
      prefsSubmit.textContent = 'Guardar preferencias y generar receta';
    }
  });
}
<?php endif; ?>
</script>
