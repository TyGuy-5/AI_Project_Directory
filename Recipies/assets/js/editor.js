/**
 * editor.js
 * Recipe Studio & Authoring Environment:
 * - Live real-time Apple editorial preview
 * - Automatic ingredient weight calculation from conversions.csv
 * - Markdown frontmatter generator
 * - 1-Click .md file export to drop into recipes/ directory
 */

document.addEventListener("DOMContentLoaded", async () => {
  if (window.conversionEngine) {
    await window.conversionEngine.loadCSV();
  }

  const form = document.getElementById("recipe-editor-form");
  const livePreview = document.getElementById("editor-live-preview");
  const copyMdBtn = document.getElementById("btn-copy-md");
  const downloadMdBtn = document.getElementById("btn-download-md");

  // Form inputs
  const inputTitle = document.getElementById("edit-title");
  const inputCategory = document.getElementById("edit-category");
  const inputPrep = document.getElementById("edit-prep");
  const inputCook = document.getElementById("edit-cook");
  const inputTotal = document.getElementById("edit-total");
  const inputServings = document.getElementById("edit-servings");
  const inputDifficulty = document.getElementById("edit-difficulty");
  const inputImage = document.getElementById("edit-image");
  const inputDesc = document.getElementById("edit-desc");
  const inputTags = document.getElementById("edit-tags");
  const inputNotes = document.getElementById("edit-notes");
  const inputIngredients = document.getElementById("edit-ingredients");
  const inputMethod = document.getElementById("edit-method");

  function slugify(text) {
    return text.toString().toLowerCase()
      .replace(/\s+/g, '-')
      .replace(/[^\w\-]+/g, '')
      .replace(/\-\-+/g, '-')
      .replace(/^-+/, '')
      .replace(/-+$/, '');
  }

  function parseIngredientsText(rawText) {
    const lines = rawText.split("\n");
    const groups = [];
    let currentGroup = { name: "Ingredients", items: [] };

    for (let line of lines) {
      const trimmed = line.trim();
      if (!trimmed) continue;

      if (trimmed.startsWith("###") || trimmed.startsWith("[")) {
        if (currentGroup.items.length > 0) {
          groups.push(currentGroup);
        }
        const groupTitle = trimmed.replace(/^[#\[\]\s]+/, "").replace(/[\]\s]+$/, "");
        currentGroup = { name: groupTitle, items: [] };
      } else {
        const cleaned = trimmed.replace(/^[-*•\d\.]+\s*/, "");
        // Check if there are grams specified, or try calculating
        let grams = null;
        const gMatch = cleaned.match(/\((\d+(?:\.\d+)?)\s*(?:g|grams)\)/i);
        if (gMatch) {
          grams = parseFloat(gMatch[1]);
        }

        // Try parsing measure
        const measureRegex = /^([\d\s/.,½¼¾⅓⅔⅛]+)\s*(cups?|c|tbsp|tablespoons?|tsp|teaspoons?|g|grams?|kg|oz|ounces?|lbs?|ml)\b\s*(?:of\s+)?(.*)$/i;
        const m = cleaned.replace(/\s*\(.*?\)/, "").match(measureRegex);

        let qty = "";
        let unit = "";
        let name = cleaned.replace(/\s*\(.*?\)/, "");

        if (m) {
          qty = m[1].trim();
          unit = m[2].trim().toLowerCase();
          name = m[3].trim();
        }

        if (!grams && window.conversionEngine && qty && unit) {
          grams = window.conversionEngine.calculateGrams(qty, unit, name);
        }

        currentGroup.items.push({
          raw: cleaned,
          qty,
          unit,
          name,
          grams
        });
      }
    }

    if (currentGroup.items.length > 0) {
      groups.push(currentGroup);
    }
    return groups;
  }

  function parseMethodText(rawText) {
    return rawText.split("\n")
      .map(line => line.trim())
      .filter(line => line.length > 0)
      .map(line => line.replace(/^\d+[\.\)]\s*/, ""));
  }

  function updatePreview() {
    const title = inputTitle.value.trim() || "Recipe Title";
    const category = inputCategory.value || "Baking";
    const prep = inputPrep.value.trim() || "—";
    const cook = inputCook.value.trim() || "—";
    const total = inputTotal.value.trim() || "—";
    const servings = inputServings.value.trim() || "—";
    const difficulty = inputDifficulty.value || "Easy";
    const image = inputImage.value.trim() || "assets/images/placeholder.jpg";
    const desc = inputDesc.value.trim() || "Recipe description will appear here as you type.";
    const notes = inputNotes.value.trim();

    const ingGroups = parseIngredientsText(inputIngredients.value);
    const methodSteps = parseMethodText(inputMethod.value);

    let ingHtml = "";
    ingGroups.forEach(grp => {
      if (grp.name && grp.name !== "Ingredients") {
        ingHtml += `<h4 class="group-subtitle">${grp.name}</h4>`;
      }
      ingHtml += `<ul class="ingredients-list" style="margin-bottom: 1rem;">`;
      grp.items.forEach(item => {
        const gramsBadge = item.grams ? `<span class="badge" style="font-size: 0.65rem; margin-left: 6px;">≈ ${Math.round(item.grams)}g</span>` : "";
        ingHtml += `
          <li class="ingredient-item">
            <span class="ingredient-text">
              <strong>${item.raw}</strong>
              ${gramsBadge}
            </span>
          </li>
        `;
      });
      ingHtml += `</ul>`;
    });

    let methodHtml = "";
    methodSteps.forEach((step, idx) => {
      let formatted = step.replace(/\*\*(.*?)\*\*/g, "<strong>$1</strong>");
      methodHtml += `
        <div class="step-card" style="padding: 1rem; margin-bottom: 0.75rem;">
          <div class="step-number" style="width: 32px; height: 32px; font-size: 0.95rem;">${idx + 1}</div>
          <div class="step-text" style="font-size: 1rem;">${formatted}</div>
        </div>
      `;
    });

    livePreview.innerHTML = `
      <div style="border-bottom: 1px solid var(--border-subtle); padding-bottom: 1.25rem; margin-bottom: 1.25rem;">
        <span class="eyebrow">${category}</span>
        <h2 style="font-size: 1.85rem; margin-bottom: 0.4rem;">${title}</h2>
        <p class="lead" style="font-size: 1.05rem; margin-bottom: 0.75rem;">${desc}</p>
        <div style="display: flex; gap: 12px; font-family: var(--font-sans); font-size: 0.75rem; color: var(--text-secondary);">
          <span>⏱ Prep: ${prep}</span>
          <span>•</span>
          <span>🔥 Cook: ${cook}</span>
          <span>•</span>
          <span>🍽 ${servings} Servings</span>
          <span>•</span>
          <span>${difficulty}</span>
        </div>
      </div>

      ${notes ? `
        <div class="editorial-note" style="margin-bottom: 1.5rem; padding: 0.75rem 1rem;">
          <p style="margin: 0; font-size: 0.95rem;">${notes}</p>
        </div>
      ` : ""}

      <div style="display: grid; grid-template-columns: 1fr; gap: 1.5rem;">
        <div>
          <h3 style="font-size: 1.25rem; border-bottom: 1px solid var(--border-subtle); padding-bottom: 0.5rem; margin-bottom: 0.75rem;">Ingredients</h3>
          ${ingHtml || '<p style="color: var(--text-tertiary); font-style: italic;">Add ingredients on the left...</p>'}
        </div>
        <div>
          <h3 style="font-size: 1.25rem; border-bottom: 1px solid var(--border-subtle); padding-bottom: 0.5rem; margin-bottom: 0.75rem;">Method</h3>
          ${methodHtml || '<p style="color: var(--text-tertiary); font-style: italic;">Add method steps on the left...</p>'}
        </div>
      </div>
    `;
  }

  function generateMarkdown() {
    const title = inputTitle.value.trim() || "Untitled Recipe";
    const slug = slugify(title);
    const category = inputCategory.value || "Baking";
    const prep = inputPrep.value.trim() || "15 mins";
    const cook = inputCook.value.trim() || "30 mins";
    const total = inputTotal.value.trim() || "45 mins";
    const servings = parseInt(inputServings.value) || 4;
    const difficulty = inputDifficulty.value || "Moderate";
    const image = inputImage.value.trim() || "assets/images/placeholder.jpg";
    const desc = inputDesc.value.trim();
    const tagsArr = inputTags.value.split(",").map(t => t.trim()).filter(Boolean);
    const notes = inputNotes.value.trim();

    const ingGroups = parseIngredientsText(inputIngredients.value);
    const methodSteps = parseMethodText(inputMethod.value);

    let md = `---
title: "${title.replace(/"/g, '\\"')}"
slug: "${slug}"
category: "${category}"
prep_time: "${prep}"
cook_time: "${cook}"
total_time: "${total}"
servings: ${servings}
difficulty: "${difficulty}"
image: "${image}"
description: "${desc.replace(/"/g, '\\"')}"
tags: [${tagsArr.map(t => `"${t}"`).join(", ")}]
featured: false
---

`;

    if (notes) {
      md += `## Notes from the Kitchen\n${notes}\n\n`;
    }

    md += `## Ingredients\n\n`;
    ingGroups.forEach(grp => {
      if (grp.name && grp.name !== "Ingredients") {
        md += `### ${grp.name}\n`;
      }
      grp.items.forEach(item => {
        let line = item.raw;
        // If grams was auto-calculated and user didn't write it, append it neatly!
        if (item.grams && !item.raw.includes("g)")) {
          line = `${item.raw} (${Math.round(item.grams)} g)`;
        }
        md += `- ${line}\n`;
      });
      md += `\n`;
    });

    md += `## Method\n\n`;
    methodSteps.forEach((step, idx) => {
      md += `${idx + 1}. ${step}\n`;
    });

    return md;
  }

  // Live input listener
  const allInputs = [
    inputTitle, inputCategory, inputPrep, inputCook, inputTotal,
    inputServings, inputDifficulty, inputImage, inputDesc,
    inputTags, inputNotes, inputIngredients, inputMethod
  ];

  allInputs.forEach(input => {
    if (input) {
      input.addEventListener("input", updatePreview);
    }
  });

  // Copy Markdown
  if (copyMdBtn) {
    copyMdBtn.addEventListener("click", () => {
      const md = generateMarkdown();
      navigator.clipboard.writeText(md).then(() => {
        const origText = copyMdBtn.textContent;
        copyMdBtn.textContent = "✓ Copied Markdown!";
        copyMdBtn.classList.add("btn-primary");
        setTimeout(() => {
          copyMdBtn.textContent = origText;
          copyMdBtn.classList.remove("btn-primary");
        }, 2200);
      });
    });
  }

  // Download .md File
  if (downloadMdBtn) {
    downloadMdBtn.addEventListener("click", () => {
      const title = inputTitle.value.trim() || "untitled-recipe";
      const slug = slugify(title);
      const md = generateMarkdown();

      const blob = new Blob([md], { type: "text/markdown;charset=utf-8" });
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `${slug}.md`;
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(url);
    });
  }

  // Initial preview render
  updatePreview();
});
