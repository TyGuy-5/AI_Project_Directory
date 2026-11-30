#!/usr/bin/env python3
"""
scripts/build.py
Zero-dependency recipe compiler and site manifest generator.
Scans recipes/*.md, parses frontmatter and markdown content, and compiles
a unified data/recipes.json manifest for static performance and instant offline browsing.
"""

import os
import re
import json
import glob
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
RECIPES_DIR = BASE_DIR / "recipes"
DATA_DIR = BASE_DIR / "data"
OUTPUT_JSON = DATA_DIR / "recipes.json"

def parse_frontmatter(content):
    """Extract YAML-like frontmatter between --- markers without external pyyaml."""
    meta = {}
    body = content
    match = re.match(r"^---\s*\n(.*?)\n---\s*\n(.*)$", content, re.DOTALL)
    if match:
        fm_text, body = match.groups()
        for line in fm_text.splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            if ":" in line:
                key, val = line.split(":", 1)
                key = key.strip()
                val = val.strip()
                # strip inline comments
                if "#" in val and not val.startswith('"') and not val.startswith("'"):
                    val = val.split("#", 1)[0].strip()
                # parse booleans
                if val.lower() == "true":
                    val = True
                elif val.lower() == "false":
                    val = False
                # parse numbers
                elif re.match(r"^-?\d+$", val):
                    val = int(val)
                elif re.match(r"^-?\d+\.\d+$", val):
                    val = float(val)
                # parse arrays: ["A", "B"]
                elif val.startswith("[") and val.endswith("]"):
                    items = re.findall(r'["\'](.*?)["\']', val)
                    val = items
                # parse quoted strings
                elif (val.startswith('"') and val.endswith('"')) or (val.startswith("'") and val.endswith("'")):
                    val = val[1:-1]
                meta[key] = val
    return meta, body

def parse_ingredient_line(raw_line):
    """
    Parses a single ingredient string into structured components:
    e.g. '2 cups all-purpose flour (240 g)' or '1 tsp coarse sea salt (6 g)'
    Returns dict with raw, quantity, unit, name, grams.
    """
    cleaned = raw_line.strip().lstrip("-*•").strip()
    if not cleaned:
        return None

    # Check for embedded grams in parentheses, e.g. (240 g) or (6g)
    grams = None
    grams_match = re.search(r"\(\s*(\d+(?:\.\d+)?)\s*(?:g|grams)\s*\)", cleaned, re.IGNORECASE)
    if grams_match:
        grams = float(grams_match.group(1))

    # Strip the parenthesis from the text for easier component detection
    without_parens = re.sub(r"\s*\(.*?\)", "", cleaned).strip()

    # Try matching standard volume/measure prefixes: e.g. "1 1/2 cups", "2 tbsp", "1/2 tsp", "200 g"
    measure_regex = r"^([\d\s/.,½¼¾⅓⅔⅛]+)\s*(cups?|c|tbsp|tablespoons?|tbs|tsp|teaspoons?|g|grams?|kg|oz|ounces?|lbs?|pounds?|ml|liters?|l|pinch|cloves?|slices?|stalks?|bunch|dash|quarts?|pts?|pints?)\b\s*(?:of\s+)?(.*)$"
    m = re.match(measure_regex, without_parens, re.IGNORECASE)

    quantity_str = ""
    unit = ""
    name = without_parens

    if m:
        quantity_str = m.group(1).strip()
        unit = m.group(2).strip().lower()
        name = m.group(3).strip()
    else:
        # Check if line begins with bare number, e.g. "2 large eggs" or "3 lemons"
        num_m = re.match(r"^([\d\s/.,½¼¾⅓⅔⅛]+)\s+(.*)$", without_parens)
        if num_m:
            quantity_str = num_m.group(1).strip()
            name = num_m.group(2).strip()

    return {
        "raw": cleaned,
        "quantity_str": quantity_str,
        "unit": unit,
        "name": name,
        "grams": grams
    }

def parse_markdown_recipe(filepath):
    """Parses a full recipe markdown file into clean structured recipe dict."""
    with open(filepath, "r", encoding="utf-8") as f:
        content = f.read()

    meta, body = parse_frontmatter(content)
    slug = meta.get("slug") or Path(filepath).stem

    # Defaults
    recipe = {
        "title": meta.get("title", Path(filepath).stem.replace("-", " ").title()),
        "slug": slug,
        "category": meta.get("category", "General"),
        "prep_time": meta.get("prep_time", "—"),
        "cook_time": meta.get("cook_time", "—"),
        "total_time": meta.get("total_time", "—"),
        "servings": meta.get("servings", 4),
        "base_servings": meta.get("servings", 4) if isinstance(meta.get("servings"), (int, float)) else 4,
        "difficulty": meta.get("difficulty", "Moderate"),
        "image": meta.get("image", "assets/images/placeholder.jpg"),
        "description": meta.get("description", ""),
        "tags": meta.get("tags", []),
        "featured": bool(meta.get("featured", False)),
        "notes": "",
        "ingredient_groups": [],
        "method_steps": [],
        "source_file": Path(filepath).name
    }

    # Split body into sections by ## headers
    sections = re.split(r"\n##\s+", "\n" + body)
    for sec in sections:
        sec = sec.strip()
        if not sec:
            continue
        lines = sec.splitlines()
        header = lines[0].strip().lower()
        content_lines = lines[1:]

        if "notes" in header or "kitchen" in header:
            recipe["notes"] = "\n".join(content_lines).strip()

        elif "ingredient" in header:
            current_group = {"group_name": "Ingredients", "items": []}
            for line in content_lines:
                line_str = line.strip()
                if not line_str:
                    continue
                if line_str.startswith("###"):
                    # New sub-heading within ingredients
                    if current_group["items"]:
                        recipe["ingredient_groups"].append(current_group)
                    sub_title = line_str.lstrip("#").strip()
                    current_group = {"group_name": sub_title, "items": []}
                elif line_str.startswith(("-", "*", "•")):
                    parsed = parse_ingredient_line(line_str)
                    if parsed:
                        current_group["items"].append(parsed)
            if current_group["items"]:
                recipe["ingredient_groups"].append(current_group)

        elif "method" in header or "direction" in header or "instruction" in header:
            steps = []
            current_step_text = []
            for line in content_lines:
                line_str = line.strip()
                step_match = re.match(r"^(\d+)\.\s+(.*)$", line_str)
                if step_match:
                    if current_step_text:
                        steps.append(" ".join(current_step_text))
                        current_step_text = []
                    current_step_text.append(step_match.group(2).strip())
                elif line_str and current_step_text:
                    current_step_text.append(line_str)
            if current_step_text:
                steps.append(" ".join(current_step_text))
            recipe["method_steps"] = steps

    return recipe

def build_manifest():
    """Compiles all markdown files in recipes/ (ignoring _template.md) into recipes.json."""
    recipes = []
    recipe_files = sorted(glob.glob(str(RECIPES_DIR / "*.md")))

    print(f"Scanning {RECIPES_DIR}...")
    for rf in recipe_files:
        filename = os.path.basename(rf)
        if filename.startswith("_") or filename.startswith("."):
            print(f"  Skipping template/system file: {filename}")
            continue
        try:
            r = parse_markdown_recipe(rf)
            recipes.append(r)
            print(f"  ✓ Compiled: {r['title']} ({filename})")
        except Exception as e:
            print(f"  ✗ Error compiling {filename}: {e}")

    DATA_DIR.mkdir(parents=True, exist_ok=True)
    with open(OUTPUT_JSON, "w", encoding="utf-8") as f:
        json.dump(recipes, f, indent=2, ensure_ascii=False)

    print(f"\nSuccessfully generated {OUTPUT_JSON} with {len(recipes)} recipes.")
    return recipes

if __name__ == "__main__":
    build_manifest()
