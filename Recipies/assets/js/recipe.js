/**
 * recipe.js
 * Dedicated controller for recipe detail view:
 * - Dynamic slug loading from recipes.json
 * - Servings scaling (0.5x to 4x)
 * - Volume (Cups/Spoons) <-> Weight (Grams) auto-conversion
 * - Interactive ingredient checklist
 * - Cooking Mode (fullscreen step-by-step iPad/kitchen view)
 * - Built-in synthesized kitchen timer
 */

document.addEventListener("DOMContentLoaded", async () => {
  // Ensure conversion engine is loaded
  if (window.conversionEngine) {
    await window.conversionEngine.loadCSV();
  }

  const urlParams = new URLSearchParams(window.location.search);
  const slug = urlParams.get("r");

  let recipes = [];
  try {
    const res = await fetch("data/recipes.json");
    if (res.ok) {
      recipes = await res.json();
    }
  } catch (e) {
    console.warn("Could not fetch data/recipes.json:", e);
  }

  // Fallback to sample recipe if recipes.json unavailable
  let recipe = recipes.find(r => r.slug === slug);
  if (!recipe && recipes.length > 0) {
    recipe = recipes[0]; // default to first
  }

  if (!recipe) {
    renderNotFound();
    return;
  }

  initRecipePage(recipe);
});

function renderNotFound() {
  const container = document.getElementById("recipe-container");
  if (container) {
    container.innerHTML = `
      <div class="container container-narrow" style="padding: 6rem 0; text-align: center;">
        <span class="eyebrow">Recipe Not Found</span>
        <h1>Culinary Archive Error</h1>
        <p class="lead">The requested recipe could not be located in the archive.</p>
        <a href="index.html" class="btn btn-primary" style="margin-top: 1rem;">Return to Archive</a>
      </div>
    `;
  }
}

function initRecipePage(recipe) {
  document.title = `${recipe.title} — Celotta Recipies`;

  // State
  let currentServings = Number(recipe.base_servings) || 4;
  const baseServings = currentServings;
  let activeUnit = "volume"; // 'volume' or 'weight'
  let currentStepIndex = 0;

  // Render Header & Meta
  document.getElementById("recipe-category").textContent = recipe.category;
  document.getElementById("recipe-title").textContent = recipe.title;
  document.getElementById("recipe-description").textContent = recipe.description;

  document.getElementById("meta-prep").textContent = recipe.prep_time;
  document.getElementById("meta-cook").textContent = recipe.cook_time;
  document.getElementById("meta-total").textContent = recipe.total_time;
  document.getElementById("meta-difficulty").textContent = recipe.difficulty;

  const heroImg = document.getElementById("recipe-hero-img");
  if (heroImg) {
    heroImg.src = recipe.image || "assets/images/placeholder.jpg";
    heroImg.alt = recipe.title;
  }

  // Editorial Notes
  const notesContainer = document.getElementById("recipe-notes");
  if (notesContainer) {
    if (recipe.notes) {
      notesContainer.innerHTML = `
        <div class="editorial-note">
          <span class="eyebrow" style="color: var(--accent-secondary); margin-bottom: 4px;">Kitchen Notes</span>
          <p style="margin-bottom: 0;">${recipe.notes}</p>
        </div>
      `;
    } else {
      notesContainer.innerHTML = "";
    }
  }

  // Render Ingredients
  function renderIngredients() {
    const listContainer = document.getElementById("ingredients-container");
    if (!listContainer) return;

    const ratio = currentServings / baseServings;
    let html = "";

    recipe.ingredient_groups.forEach(group => {
      if (group.group_name && group.group_name !== "Ingredients") {
        html += `<h4 class="group-subtitle">${group.group_name}</h4>`;
      }
      html += `<ul class="ingredients-list">`;

      group.items.forEach((item, idx) => {
        let displayAmount = "";
        let displayUnit = "";
        let displayName = item.name;

        if (activeUnit === "weight") {
          // Weight calculation
          let grams = item.grams ? item.grams * ratio : null;
          if (!grams && window.conversionEngine) {
            const scaledQty = (window.conversionEngine.parseQuantityToFloat(item.quantity_str) || 0) * ratio;
            grams = window.conversionEngine.calculateGrams(scaledQty, item.unit, item.name);
          }

          if (grams) {
            displayAmount = Math.round(grams);
            displayUnit = "g";
          } else {
            // Fallback to scaled volume if cannot convert to weight (e.g. "2 eggs")
            const baseQty = window.conversionEngine.parseQuantityToFloat(item.quantity_str);
            displayAmount = baseQty ? window.conversionEngine.formatQuantity(baseQty * ratio) : item.quantity_str;
            displayUnit = item.unit || "";
          }
        } else {
          // Volume calculation
          const baseQty = window.conversionEngine.parseQuantityToFloat(item.quantity_str);
          if (baseQty) {
            displayAmount = window.conversionEngine.formatQuantity(baseQty * ratio);
            displayUnit = item.unit || "";
          } else {
            displayAmount = item.quantity_str || "";
            displayUnit = item.unit || "";
          }
        }

        const uniqueId = `ing-${idx}-${item.name.replace(/[^a-zA-Z0-9]/g, "")}`;
        html += `
          <li class="ingredient-item" onclick="toggleIngredient(this, '${uniqueId}')">
            <input type="checkbox" id="${uniqueId}" aria-label="${displayName}">
            <span class="ingredient-text">
              <span class="ingredient-amount tabular-nums">${displayAmount} ${displayUnit}</span>
              <span class="ingredient-name">${displayName}</span>
            </span>
          </li>
        `;
      });
      html += `</ul>`;
    });

    listContainer.innerHTML = html;
  }

  // Render Method Steps
  function renderMethodSteps() {
    const methodContainer = document.getElementById("method-steps-container");
    if (!methodContainer) return;

    let html = "";
    recipe.method_steps.forEach((step, index) => {
      // Highlight bold titles if in format **Title**: Description
      let formattedText = step;
      if (step.includes("**")) {
        formattedText = step.replace(/\*\*(.*?)\*\*/g, "<strong>$1</strong>");
      }

      html += `
        <div class="step-card" id="step-card-${index}">
          <div class="step-number">${index + 1}</div>
          <div class="step-text">${formattedText}</div>
        </div>
      `;
    });

    methodContainer.innerHTML = html;
  }

  // Initial renders
  renderIngredients();
  renderMethodSteps();

  // Servings Stepper handlers
  const servingCountEl = document.getElementById("current-servings-count");
  if (servingCountEl) {
    servingCountEl.textContent = `${currentServings} Servings`;
  }

  const decBtn = document.getElementById("btn-servings-dec");
  const incBtn = document.getElementById("btn-servings-inc");

  if (decBtn) {
    decBtn.addEventListener("click", () => {
      if (currentServings > 1) {
        currentServings = currentServings <= 2 ? currentServings - 0.5 : currentServings - 1;
        servingCountEl.textContent = `${currentServings} Servings`;
        renderIngredients();
      }
    });
  }

  if (incBtn) {
    incBtn.addEventListener("click", () => {
      currentServings = currentServings < 2 ? currentServings + 0.5 : currentServings + 1;
      servingCountEl.textContent = `${currentServings} Servings`;
      renderIngredients();
    });
  }

  // Unit switcher buttons (Volume vs Weight)
  const unitButtons = document.querySelectorAll("[data-unit-toggle]");
  unitButtons.forEach(btn => {
    btn.addEventListener("click", () => {
      unitButtons.forEach(b => b.classList.remove("active"));
      btn.classList.add("active");
      activeUnit = btn.dataset.unitToggle;
      renderIngredients();
    });
  });

  // Cooking Mode
  const openCookingBtn = document.getElementById("btn-start-cooking");
  const closeCookingBtn = document.getElementById("btn-close-cooking");
  const cookingOverlay = document.getElementById("cooking-mode-overlay");
  const cookingStepBadge = document.getElementById("cooking-step-badge");
  const cookingStepText = document.getElementById("cooking-step-text");
  const cookingPrevBtn = document.getElementById("cooking-btn-prev");
  const cookingNextBtn = document.getElementById("cooking-btn-next");

  function updateCookingModeStep() {
    if (!cookingStepText || !recipe.method_steps) return;
    const totalSteps = recipe.method_steps.length;
    cookingStepBadge.textContent = `Step ${currentStepIndex + 1} of ${totalSteps}`;

    let stepText = recipe.method_steps[currentStepIndex];
    if (stepText.includes("**")) {
      stepText = stepText.replace(/\*\*(.*?)\*\*/g, "<strong>$1</strong>");
    }
    cookingStepText.innerHTML = stepText;

    if (cookingPrevBtn) cookingPrevBtn.disabled = currentStepIndex === 0;
    if (cookingNextBtn) {
      cookingNextBtn.textContent = currentStepIndex === totalSteps - 1 ? "Finish Cooking" : "Next Step →";
    }
  }

  if (openCookingBtn && cookingOverlay) {
    openCookingBtn.addEventListener("click", () => {
      cookingOverlay.classList.add("open");
      document.body.style.overflow = "hidden";
      currentStepIndex = 0;
      updateCookingModeStep();
    });
  }

  if (closeCookingBtn && cookingOverlay) {
    closeCookingBtn.addEventListener("click", () => {
      cookingOverlay.classList.remove("open");
      document.body.style.overflow = "";
    });
  }

  if (cookingPrevBtn) {
    cookingPrevBtn.addEventListener("click", () => {
      if (currentStepIndex > 0) {
        currentStepIndex--;
        updateCookingModeStep();
      }
    });
  }

  if (cookingNextBtn) {
    cookingNextBtn.addEventListener("click", () => {
      if (currentStepIndex < recipe.method_steps.length - 1) {
        currentStepIndex++;
        updateCookingModeStep();
      } else {
        // Finished
        cookingOverlay.classList.remove("open");
        document.body.style.overflow = "";
      }
    });
  }

  // Keyboard navigation for Cooking Mode
  document.addEventListener("keydown", (e) => {
    if (!cookingOverlay || !cookingOverlay.classList.contains("open")) return;
    if (e.key === "Escape") {
      cookingOverlay.classList.remove("open");
      document.body.style.overflow = "";
    } else if (e.key === "ArrowRight" || e.key === " " || e.key === "Enter") {
      if (currentStepIndex < recipe.method_steps.length - 1) {
        currentStepIndex++;
        updateCookingModeStep();
      }
    } else if (e.key === "ArrowLeft") {
      if (currentStepIndex > 0) {
        currentStepIndex--;
        updateCookingModeStep();
      }
    }
  });

  // Print button
  const printBtn = document.getElementById("btn-print-recipe");
  if (printBtn) {
    printBtn.addEventListener("click", () => window.print());
  }

  // Initialize Kitchen Timer
  initKitchenTimer();
}

// Strikethrough toggle
window.toggleIngredient = function(itemEl, checkboxId) {
  const cb = itemEl.querySelector('input[type="checkbox"]');
  if (event.target !== cb) {
    cb.checked = !cb.checked;
  }
  if (cb.checked) {
    itemEl.classList.add("checked");
  } else {
    itemEl.classList.remove("checked");
  }
};

// Kitchen Timer Engine
function initKitchenTimer() {
  let timerInterval = null;
  let remainingSeconds = 0;
  let isRunning = false;

  const displayEl = document.getElementById("timer-digits");
  const toggleBtn = document.getElementById("timer-toggle-btn");
  const resetBtn = document.getElementById("timer-reset-btn");
  const addMinuteBtn = document.getElementById("timer-add-min");

  if (!displayEl || !toggleBtn) return;

  function formatTime(secs) {
    const m = Math.floor(secs / 60);
    const s = secs % 60;
    return `${m.toString().padStart(2, "0")}:${s.toString().padStart(2, "0")}`;
  }

  function tick() {
    if (remainingSeconds <= 0) {
      clearInterval(timerInterval);
      isRunning = false;
      displayEl.classList.remove("running");
      toggleBtn.textContent = "Start";
      playTimerChime();
      alert("Kitchen Timer: Time is up!");
      return;
    }
    remainingSeconds--;
    displayEl.textContent = formatTime(remainingSeconds);
  }

  toggleBtn.addEventListener("click", () => {
    if (!isRunning) {
      if (remainingSeconds === 0) remainingSeconds = 300; // default 5 mins
      displayEl.textContent = formatTime(remainingSeconds);
      timerInterval = setInterval(tick, 1000);
      isRunning = true;
      displayEl.classList.add("running");
      toggleBtn.textContent = "Pause";
    } else {
      clearInterval(timerInterval);
      isRunning = false;
      displayEl.classList.remove("running");
      toggleBtn.textContent = "Resume";
    }
  });

  if (resetBtn) {
    resetBtn.addEventListener("click", () => {
      clearInterval(timerInterval);
      isRunning = false;
      remainingSeconds = 0;
      displayEl.textContent = "00:00";
      displayEl.classList.remove("running");
      toggleBtn.textContent = "Start";
    });
  }

  if (addMinuteBtn) {
    addMinuteBtn.addEventListener("click", () => {
      remainingSeconds += 60;
      displayEl.textContent = formatTime(remainingSeconds);
    });
  }
}

// Synthesize pleasant kitchen bell chime using Web Audio API
function playTimerChime() {
  try {
    const audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    const osc = audioCtx.createOscillator();
    const gain = audioCtx.createGain();

    osc.type = "sine";
    osc.frequency.setValueAtTime(880, audioCtx.currentTime); // A5 note
    osc.frequency.exponentialRampToValueAtTime(440, audioCtx.currentTime + 1.2);

    gain.gain.setValueAtTime(0.3, audioCtx.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, audioCtx.currentTime + 1.2);

    osc.connect(gain);
    gain.connect(audioCtx.destination);

    osc.start();
    osc.stop(audioCtx.currentTime + 1.2);
  } catch (e) {
    // Audio context not allowed or blocked
  }
}
