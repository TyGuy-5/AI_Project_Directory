/**
 * app.js
 * Homepage controller for Atelier Culinaire:
 * - Recipe index loading & card rendering
 * - Instant live search across titles, descriptions, and tags
 * - Category pill filtering
 * - Theme switcher (Light, Dark, System) with persistence
 */

document.addEventListener("DOMContentLoaded", async () => {
  let recipes = [];

  // Theme setup
  initTheme();

  try {
    const res = await fetch("data/recipes.json");
    if (res.ok) {
      recipes = await res.json();
    }
  } catch (err) {
    console.warn("Could not load recipes.json via fetch, checking fallback...", err);
  }

  // Fallback cache if opened directly via file://
  if (!recipes || recipes.length === 0) {
    recipes = getEmbeddedRecipeFallback();
  }

  initCatalog(recipes);
});

function initCatalog(recipes) {
  let activeCategory = "All";
  let searchQuery = "";

  const gridContainer = document.getElementById("recipe-grid-container");
  const countBadge = document.getElementById("recipe-count-badge");
  const searchInput = document.getElementById("recipe-search-input");
  const categoryPills = document.querySelectorAll(".pill-filter");

  function filterRecipes() {
    return recipes.filter(r => {
      const matchesCategory = activeCategory === "All" || r.category.toLowerCase() === activeCategory.toLowerCase();
      const q = searchQuery.toLowerCase().trim();
      const matchesSearch = !q ||
        r.title.toLowerCase().includes(q) ||
        r.description.toLowerCase().includes(q) ||
        (r.tags && r.tags.some(t => t.toLowerCase().includes(q))) ||
        (r.category && r.category.toLowerCase().includes(q));

      return matchesCategory && matchesSearch;
    });
  }

  function renderGrid() {
    const filtered = filterRecipes();
    if (countBadge) {
      countBadge.textContent = `${filtered.length} ${filtered.length === 1 ? 'Recipe' : 'Recipes'}`;
    }

    if (!gridContainer) return;

    if (filtered.length === 0) {
      gridContainer.innerHTML = `
        <div style="grid-column: 1 / -1; padding: 4rem 1rem; text-align: center;">
          <span class="eyebrow">No Results</span>
          <h3 style="font-size: 1.5rem; margin-top: 0.5rem;">No matching recipes found</h3>
          <p style="color: var(--text-secondary); max-width: 400px; margin: 0.5rem auto 1.5rem;">Try adjusting your search terms or clearing the active category filter.</p>
          <button class="btn btn-secondary" onclick="resetFilters()">Reset All Filters</button>
        </div>
      `;
      return;
    }

    gridContainer.innerHTML = filtered.map(r => `
      <article class="recipe-card">
        <a href="recipe.html?r=${encodeURIComponent(r.slug)}" style="display: flex; flex-direction: column; flex-grow: 1;">
          <div class="card-thumb">
            <img src="${r.image || 'assets/images/placeholder.jpg'}" alt="${r.title}" loading="lazy">
            <span class="card-category-tag">${r.category}</span>
          </div>
          <div class="card-content">
            <h3>${r.title}</h3>
            <p>${r.description}</p>
            <div class="card-footer">
              <div class="metrics">
                <span>⏱ ${r.total_time}</span>
                <span>•</span>
                <span>${r.difficulty}</span>
              </div>
              <span style="font-weight: 500; color: var(--text-primary);">View Recipe →</span>
            </div>
          </div>
        </a>
      </article>
    `).join("");
  }

  // Category filter handlers
  categoryPills.forEach(pill => {
    pill.addEventListener("click", () => {
      categoryPills.forEach(p => p.classList.remove("active"));
      pill.classList.add("active");
      activeCategory = pill.dataset.category || "All";
      renderGrid();
    });
  });

  // Search input handler
  if (searchInput) {
    searchInput.addEventListener("input", (e) => {
      searchQuery = e.target.value;
      renderGrid();
    });
  }

  window.resetFilters = function() {
    activeCategory = "All";
    searchQuery = "";
    if (searchInput) searchInput.value = "";
    categoryPills.forEach(p => {
      p.classList.toggle("active", p.dataset.category === "All");
    });
    renderGrid();
  };

  // Initial render
  renderGrid();
}

function initTheme() {
  const savedTheme = localStorage.getItem("atelier_theme") || "system";
  applyTheme(savedTheme);

  const themeToggleBtn = document.getElementById("theme-toggle-btn");
  if (themeToggleBtn) {
    themeToggleBtn.addEventListener("click", () => {
      const current = document.documentElement.getAttribute("data-theme") || "system";
      const next = current === "light" ? "dark" : (current === "dark" ? "light" : (window.matchMedia("(prefers-color-scheme: dark)").matches ? "light" : "dark"));
      applyTheme(next);
      localStorage.setItem("atelier_theme", next);
    });
  }
}

function applyTheme(theme) {
  document.documentElement.setAttribute("data-theme", theme);
  const themeToggleBtn = document.getElementById("theme-toggle-btn");
  if (themeToggleBtn) {
    const isDark = theme === "dark" || (theme === "system" && window.matchMedia("(prefers-color-scheme: dark)").matches);
    themeToggleBtn.innerHTML = isDark ? `
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
        <circle cx="12" cy="12" r="5"></circle>
        <line x1="12" y1="1" x2="12" y2="3"></line>
        <line x1="12" y1="21" x2="12" y2="23"></line>
        <line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line>
        <line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line>
        <line x1="1" y1="12" x2="3" y2="12"></line>
        <line x1="21" y1="12" x2="23" y2="12"></line>
        <line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line>
        <line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line>
      </svg>
    ` : `
      <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
        <path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"></path>
      </svg>
    `;
    themeToggleBtn.setAttribute("aria-label", isDark ? "Switch to Light Mode" : "Switch to Dark Mode");
  }
}

// Fallback recipes if local file:// blocks fetch
function getEmbeddedRecipeFallback() {
  return [
    {
      title: "Country Sourdough Boule",
      slug: "country-sourdough-boule",
      category: "Baking",
      prep_time: "45 mins active (24h ferment)",
      cook_time: "45 mins",
      total_time: "25 hours",
      servings: 1,
      difficulty: "Advanced",
      image: "assets/images/sourdough.jpg",
      description: "A 75% hydration naturally leavened loaf with a deeply blistered, caramelized crust and a custardy, wild crumb.",
      tags: ["Naturally Leavened", "Baking", "Wild Yeast"]
    },
    {
      title: "Classic Roman Cacio e Pepe",
      slug: "classic-roman-cacio-e-pepe",
      category: "Pasta",
      prep_time: "10 mins",
      cook_time: "15 mins",
      total_time: "25 mins",
      servings: 2,
      difficulty: "Moderate",
      image: "assets/images/cacio-pepe.jpg",
      description: "Pecorino Romano DOP, coarsely crushed toasted Tellicherry black peppercorns, and bronze-die tonnarelli emulsified into a glossy silk.",
      tags: ["Roman Classic", "Pasta", "Weeknight"]
    },
    {
      title: "Brown Butter & Sea Salt Chocolate Chip Cookies",
      slug: "brown-butter-chocolate-chip-cookies",
      category: "Desserts",
      prep_time: "25 mins (plus 24h chill)",
      cook_time: "14 mins",
      total_time: "24 hours 40 mins",
      servings: 12,
      difficulty: "Easy",
      image: "assets/images/cookies.jpg",
      description: "Nutty browned butter, chopped bittersweet chocolate wafers, and Maldon flakes with a chewy center and caramelized rippled edges.",
      tags: ["Baking", "Cookies", "Chocolate"]
    },
    {
      title: "Sicilian Lemon Olive Oil Cake",
      slug: "lemon-olive-oil-cake",
      category: "Baking",
      prep_time: "20 mins",
      cook_time: "50 mins",
      total_time: "1 hour 10 mins",
      servings: 8,
      difficulty: "Easy",
      image: "assets/images/olive-oil-cake.jpg",
      description: "An intoxicatingly tender crumb infused with grassy extra virgin olive oil, fresh lemon zest, and subtle hints of rosemary.",
      tags: ["Baking", "Citrus", "Olive Oil"]
    },
    {
      title: "Slow-Roasted Tomato & Whipped Ricotta Galette",
      slug: "slow-roasted-tomato-galette",
      category: "Savory",
      prep_time: "40 mins (plus 1h chill)",
      cook_time: "45 mins",
      total_time: "2 hours 25 mins",
      servings: 6,
      difficulty: "Moderate",
      image: "assets/images/galette.jpg",
      description: "Flaky rough-puff rye crust filled with garlic-herb whipped ricotta, caramelized heirloom tomatoes, and crisp thyme.",
      tags: ["Pastry", "Heirloom Produce", "Savory Tart"]
    }
  ];
}
