/**
 * conversions.js
 * High-precision culinary volume-to-weight conversion engine and CSV parser.
 * Works seamlessly via fetch or embedded master database fallback (for file:// protocol).
 */

const MASTER_CONVERSIONS_FALLBACK = [
  { ingredient: "All-Purpose Flour", category: "Flours & Grains", density_g_per_cup: 120, g_per_tbsp: 7.5, g_per_tsp: 2.5, default_unit: "cup", notes: "Standard dip-and-sweep or fluffed into cup" },
  { ingredient: "Bread Flour", category: "Flours & Grains", density_g_per_cup: 127, g_per_tbsp: 7.9, g_per_tsp: 2.6, default_unit: "cup", notes: "Higher protein wheat flour" },
  { ingredient: "Whole Wheat Flour", category: "Flours & Grains", density_g_per_cup: 130, g_per_tbsp: 8.1, g_per_tsp: 2.7, default_unit: "cup", notes: "Denser than all-purpose" },
  { ingredient: "Cake Flour", category: "Flours & Grains", density_g_per_cup: 114, g_per_tbsp: 7.1, g_per_tsp: 2.4, default_unit: "cup", notes: "Lower protein, soft milled" },
  { ingredient: "Almond Flour", category: "Flours & Grains", density_g_per_cup: 96, g_per_tbsp: 6.0, g_per_tsp: 2.0, default_unit: "cup", notes: "Blanched finely ground almonds" },
  { ingredient: "Rolled Oats", category: "Flours & Grains", density_g_per_cup: 90, g_per_tbsp: 5.6, g_per_tsp: 1.9, default_unit: "cup", notes: "Old-fashioned rolled whole oats" },
  { ingredient: "Semolina Flour", category: "Flours & Grains", density_g_per_cup: 167, g_per_tbsp: 10.4, g_per_tsp: 3.5, default_unit: "cup", notes: "Coarse durum wheat for pasta" },
  { ingredient: "Granulated Sugar", category: "Sugars & Sweeteners", density_g_per_cup: 200, g_per_tbsp: 12.5, g_per_tsp: 4.2, default_unit: "cup", notes: "Standard white cane or beet sugar" },
  { ingredient: "Brown Sugar (Packed)", category: "Sugars & Sweeteners", density_g_per_cup: 220, g_per_tbsp: 13.8, g_per_tsp: 4.6, default_unit: "cup", notes: "Firmly packed light or dark brown" },
  { ingredient: "Powdered Sugar", category: "Sugars & Sweeteners", density_g_per_cup: 120, g_per_tbsp: 7.5, g_per_tsp: 2.5, default_unit: "cup", notes: "Sifted confectioners sugar (10x)" },
  { ingredient: "Honey", category: "Sugars & Sweeteners", density_g_per_cup: 340, g_per_tbsp: 21.3, g_per_tsp: 7.1, default_unit: "cup", notes: "Liquid clover or wildflower honey" },
  { ingredient: "Pure Maple Syrup", category: "Sugars & Sweeteners", density_g_per_cup: 312, g_per_tbsp: 19.5, g_per_tsp: 6.5, default_unit: "cup", notes: "Grade A amber pure maple syrup" },
  { ingredient: "Molasses", category: "Sugars & Sweeteners", density_g_per_cup: 328, g_per_tbsp: 20.5, g_per_tsp: 6.8, default_unit: "cup", notes: "Unsulphured dark molasses" },
  { ingredient: "Butter (Unsalted)", category: "Dairy & Fats", density_g_per_cup: 227, g_per_tbsp: 14.2, g_per_tsp: 4.7, default_unit: "cup", notes: "1 cup equals 2 sticks (8 oz)" },
  { ingredient: "Olive Oil (Extra Virgin)", category: "Dairy & Fats", density_g_per_cup: 216, g_per_tbsp: 13.5, g_per_tsp: 4.5, default_unit: "cup", notes: "High quality finishing or cooking oil" },
  { ingredient: "Vegetable / Canola Oil", category: "Dairy & Fats", density_g_per_cup: 218, g_per_tbsp: 13.6, g_per_tsp: 4.5, default_unit: "cup", notes: "Neutral baking and frying oil" },
  { ingredient: "Heavy Whipping Cream", category: "Dairy & Fats", density_g_per_cup: 238, g_per_tbsp: 14.9, g_per_tsp: 5.0, default_unit: "cup", notes: "36% to 40% milkfat cream" },
  { ingredient: "Whole Milk", category: "Dairy & Fats", density_g_per_cup: 245, g_per_tbsp: 15.3, g_per_tsp: 5.1, default_unit: "cup", notes: "Standard whole cow milk" },
  { ingredient: "Buttermilk", category: "Dairy & Fats", density_g_per_cup: 242, g_per_tbsp: 15.1, g_per_tsp: 5.0, default_unit: "cup", notes: "Cultured whole or low-fat buttermilk" },
  { ingredient: "Greek Yogurt (Plain)", category: "Dairy & Fats", density_g_per_cup: 285, g_per_tbsp: 17.8, g_per_tsp: 5.9, default_unit: "cup", notes: "Strained whole milk yogurt" },
  { ingredient: "Sour Cream", category: "Dairy & Fats", density_g_per_cup: 240, g_per_tbsp: 15.0, g_per_tsp: 5.0, default_unit: "cup", notes: "Cultured rich sour cream" },
  { ingredient: "Water", category: "Liquids", density_g_per_cup: 237, g_per_tbsp: 14.8, g_per_tsp: 4.9, default_unit: "cup", notes: "Pure water at room temperature (1 ml = 1 g)" },
  { ingredient: "Diamond Crystal Kosher Salt", category: "Salts & Leaveners", density_g_per_cup: 144, g_per_tbsp: 9.0, g_per_tsp: 3.0, default_unit: "tsp", notes: "Light hollow crystal salt; half density of table salt" },
  { ingredient: "Morton Kosher Salt", category: "Salts & Leaveners", density_g_per_cup: 240, g_per_tbsp: 15.0, g_per_tsp: 5.0, default_unit: "tsp", notes: "Denser coarse crystal flake salt" },
  { ingredient: "Fine Sea Salt / Table Salt", category: "Salts & Leaveners", density_g_per_cup: 288, g_per_tbsp: 18.0, g_per_tsp: 6.0, default_unit: "tsp", notes: "Fine granulated kitchen salt" },
  { ingredient: "Baking Powder", category: "Salts & Leaveners", density_g_per_cup: 192, g_per_tbsp: 12.0, g_per_tsp: 4.0, default_unit: "tsp", notes: "Double-acting chemical leavener" },
  { ingredient: "Baking Soda", category: "Salts & Leaveners", density_g_per_cup: 288, g_per_tbsp: 18.0, g_per_tsp: 6.0, default_unit: "tsp", notes: "Pure sodium bicarbonate" },
  { ingredient: "Active Dry Yeast", category: "Salts & Leaveners", density_g_per_cup: 144, g_per_tbsp: 9.0, g_per_tsp: 3.0, default_unit: "tsp", notes: "1 packet = 7g or 2 1/4 tsp" },
  { ingredient: "Instant / Rapid Yeast", category: "Salts & Leaveners", density_g_per_cup: 144, g_per_tbsp: 9.0, g_per_tsp: 3.0, default_unit: "tsp", notes: "Requires no blooming" },
  { ingredient: "Cocoa Powder (Unsweetened)", category: "Baking Staples", density_g_per_cup: 100, g_per_tbsp: 6.3, g_per_tsp: 2.1, default_unit: "cup", notes: "Dutch-process or natural cocoa" },
  { ingredient: "Cornstarch", category: "Baking Staples", density_g_per_cup: 128, g_per_tbsp: 8.0, g_per_tsp: 2.7, default_unit: "tbsp", notes: "Pure starch thickening agent" },
  { ingredient: "Chocolate Chips (Semi-Sweet)", category: "Baking Staples", density_g_per_cup: 170, g_per_tbsp: 10.6, g_per_tsp: 3.5, default_unit: "cup", notes: "Standard morsels" },
  { ingredient: "Parmesan / Pecorino (Finely Grated)", category: "Cheese & Savory", density_g_per_cup: 100, g_per_tbsp: 6.3, g_per_tsp: 2.1, default_unit: "cup", notes: "Microplaned hard cheese" },
  { ingredient: "Walnuts (Chopped)", category: "Nuts & Seeds", density_g_per_cup: 115, g_per_tbsp: 7.2, g_per_tsp: 2.4, default_unit: "cup", notes: "Medium chopped walnut pieces" },
  { ingredient: "Pecans (Chopped)", category: "Nuts & Seeds", density_g_per_cup: 110, g_per_tbsp: 6.9, g_per_tsp: 2.3, default_unit: "cup", notes: "Medium chopped pecan pieces" },
  { ingredient: "Ground Cinnamon", category: "Spices & Extracts", density_g_per_cup: 125, g_per_tbsp: 7.8, g_per_tsp: 2.6, default_unit: "tsp", notes: "Finely ground Saigon or Ceylon cinnamon" },
  { ingredient: "Vanilla Extract", category: "Spices & Extracts", density_g_per_cup: 208, g_per_tbsp: 13.0, g_per_tsp: 4.3, default_unit: "tsp", notes: "Pure bourbon vanilla extract" }
];

class ConversionEngine {
  constructor() {
    this.conversions = [...MASTER_CONVERSIONS_FALLBACK];
    this.isLoaded = false;
  }

  async loadCSV(csvPath = "data/conversions.csv") {
    try {
      const res = await fetch(csvPath);
      if (!res.ok) throw new Error(`HTTP error ${res.status}`);
      const text = await res.text();
      const parsed = this.parseCSVText(text);
      if (parsed.length > 0) {
        this.conversions = parsed;
      }
      this.isLoaded = true;
      return this.conversions;
    } catch (err) {
      console.warn("Using embedded conversion database fallback:", err);
      this.isLoaded = true;
      return this.conversions;
    }
  }

  parseCSVText(csvText) {
    const lines = csvText.trim().split("\n");
    if (lines.length < 2) return [];

    const headers = lines[0].split(",").map(h => h.trim());
    const data = [];

    for (let i = 1; i < lines.length; i++) {
      const line = lines[i].trim();
      if (!line) continue;
      // Handle commas inside quotes if any
      const row = [];
      let inQuotes = false;
      let currentVal = "";
      for (let c of line) {
        if (c === '"') {
          inQuotes = !inQuotes;
        } else if (c === ',' && !inQuotes) {
          row.push(currentVal.trim());
          currentVal = "";
        } else {
          currentVal += c;
        }
      }
      row.push(currentVal.trim());

      const item = {
        ingredient: row[0] || "",
        category: row[1] || "General",
        density_g_per_cup: parseFloat(row[2]) || 0,
        g_per_tbsp: parseFloat(row[3]) || 0,
        g_per_tsp: parseFloat(row[4]) || 0,
        default_unit: row[5] || "cup",
        notes: row[6] || ""
      };
      if (item.ingredient) data.push(item);
    }
    return data;
  }

  findMatch(ingredientName) {
    if (!ingredientName) return null;
    const clean = ingredientName.toLowerCase().trim();

    // Exact match
    let match = this.conversions.find(c => c.ingredient.toLowerCase() === clean);
    if (match) return match;

    // Word inclusion match
    const cleanWords = clean.replace(/[^a-z0-9\s]/g, " ").split(/\s+/).filter(w => w.length > 2);

    let bestMatch = null;
    let highestScore = 0;

    for (let item of this.conversions) {
      const targetWords = item.ingredient.toLowerCase().replace(/[^a-z0-9\s]/g, " ").split(/\s+/);
      let score = 0;
      for (let w of cleanWords) {
        if (targetWords.includes(w)) {
          score += 3;
        } else if (item.ingredient.toLowerCase().includes(w)) {
          score += 1;
        }
      }
      if (score > highestScore) {
        highestScore = score;
        bestMatch = item;
      }
    }

    // Threshold check
    return highestScore >= 3 ? bestMatch : null;
  }

  parseQuantityToFloat(qtyStr) {
    if (!qtyStr) return 0;
    if (typeof qtyStr === 'number') return qtyStr;
    const s = qtyStr.toString().trim();

    // Handle vulgar fractions: ½ ¼ ¾ ⅓ ⅔ ⅛
    const vulgarMap = { '½': 0.5, '¼': 0.25, '¾': 0.75, '⅓': 0.333, '⅔': 0.667, '⅛': 0.125 };
    let total = 0;
    let processed = s;

    for (let [vf, val] of Object.entries(vulgarMap)) {
      if (processed.includes(vf)) {
        total += val;
        processed = processed.replace(vf, "").trim();
      }
    }

    if (!processed && total > 0) return total;

    // Handle mixed numbers like "1 1/2" or "2 1/4"
    const parts = processed.split(/\s+/);
    for (let part of parts) {
      if (part.includes("/")) {
        const [num, den] = part.split("/").map(Number);
        if (den && !isNaN(num) && !isNaN(den)) {
          total += num / den;
        }
      } else {
        const n = parseFloat(part);
        if (!isNaN(n)) total += n;
      }
    }
    return total;
  }

  formatQuantity(val) {
    if (val === 0 || !val) return "0";
    if (Math.abs(val - Math.round(val)) < 0.04) {
      return Math.round(val).toString();
    }
    // common fractions
    const whole = Math.floor(val);
    const frac = val - whole;
    let fracStr = "";
    if (Math.abs(frac - 0.5) < 0.05) fracStr = "1/2";
    else if (Math.abs(frac - 0.25) < 0.05) fracStr = "1/4";
    else if (Math.abs(frac - 0.75) < 0.05) fracStr = "3/4";
    else if (Math.abs(frac - 0.333) < 0.06) fracStr = "1/3";
    else if (Math.abs(frac - 0.667) < 0.06) fracStr = "2/3";
    else if (Math.abs(frac - 0.125) < 0.05) fracStr = "1/8";
    else return val.toFixed(1).replace(/\.0$/, "");

    return whole > 0 ? `${whole} ${fracStr}` : fracStr;
  }

  calculateGrams(amount, unit, ingredientName) {
    const qty = this.parseQuantityToFloat(amount);
    if (!qty || isNaN(qty)) return null;

    const u = (unit || "").toLowerCase().trim();
    if (u === "g" || u === "grams" || u === "gram") {
      return Math.round(qty);
    }
    if (u === "kg" || u === "kilograms") {
      return Math.round(qty * 1000);
    }
    if (u === "oz" || u === "ounces" || u === "ounce") {
      return Math.round(qty * 28.3495);
    }
    if (u === "lb" || u === "lbs" || u === "pounds") {
      return Math.round(qty * 453.592);
    }

    const match = this.findMatch(ingredientName);
    if (!match) return null;

    let grams = 0;
    if (u === "cup" || u === "cups" || u === "c") {
      grams = qty * match.density_g_per_cup;
    } else if (u === "tbsp" || u === "tablespoon" || u === "tablespoons" || u === "tbs") {
      grams = qty * match.g_per_tbsp;
    } else if (u === "tsp" || u === "teaspoon" || u === "teaspoons") {
      grams = qty * match.g_per_tsp;
    } else if (u === "ml" || u === "milliliters") {
      grams = qty * (match.density_g_per_cup / 237);
    } else {
      return null;
    }

    return Math.round(grams);
  }

  search(query = "", category = "All") {
    let results = this.conversions;
    if (category && category !== "All") {
      results = results.filter(item => item.category === category);
    }
    if (query) {
      const q = query.toLowerCase().trim();
      results = results.filter(item =>
        item.ingredient.toLowerCase().includes(q) ||
        item.category.toLowerCase().includes(q) ||
        item.notes.toLowerCase().includes(q)
      );
    }
    return results;
  }
}

// Global singleton instance
window.conversionEngine = new ConversionEngine();
