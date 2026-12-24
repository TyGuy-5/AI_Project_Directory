// LiteSheet Safe Formula Evaluation Engine

export function colIndexToLetter(colIdx) {
  let temp = colIdx + 1;
  let letter = '';
  while (temp > 0) {
    const mod = (temp - 1) % 26;
    letter = String.fromCharCode(65 + mod) + letter;
    temp = Math.floor((temp - mod) / 26);
  }
  return letter;
}

export function colLetterToIndex(colStr) {
  const str = colStr.toUpperCase();
  let idx = 0;
  for (let i = 0; i < str.length; i++) {
    idx = idx * 26 + (str.charCodeAt(i) - 64);
  }
  return idx - 1;
}

export function parseCellCoord(ref) {
  const match = ref.toUpperCase().match(/^([A-Z]+)([0-9]+)$/);
  if (!match) return null;
  const col = colLetterToIndex(match[1]);
  const row = parseInt(match[2], 10) - 1;
  return { col, row };
}

export function expandRange(rangeStr) {
  const parts = rangeStr.toUpperCase().split(':');
  if (parts.length === 1) return [parts[0]];
  if (parts.length !== 2) return [];

  const start = parseCellCoord(parts[0]);
  const end = parseCellCoord(parts[1]);
  if (!start || !end) return [];

  const minCol = Math.min(start.col, end.col);
  const maxCol = Math.max(start.col, end.col);
  const minRow = Math.min(start.row, end.row);
  const maxRow = Math.max(start.row, end.row);

  const cells = [];
  for (let r = minRow; r <= maxRow; r++) {
    for (let c = minCol; c <= maxCol; c++) {
      cells.push(`${colIndexToLetter(c)}${r + 1}`);
    }
  }
  return cells;
}

export function getCellValue(cellId, cellsData, visited = new Set()) {
  const key = cellId.toUpperCase();
  if (visited.has(key)) return '#CYCLE!';
  const cell = cellsData[key];
  if (!cell) return 0;
  if (typeof cell.raw === 'string' && cell.raw.startsWith('=')) {
    const nextVisited = new Set(visited);
    nextVisited.add(key);
    const evaluated = evaluateFormula(cell.raw, cellsData, nextVisited);
    const num = Number(evaluated);
    return evaluated === '' || isNaN(num) ? evaluated : num;
  }
  const val = cell.computed !== undefined ? cell.computed : cell.raw;
  if (val === undefined || val === null || val === '') return 0;
  const num = Number(val);
  return isNaN(num) ? val : num;
}

export function evaluateFormula(formulaStr, cellsData, visited = new Set()) {
  if (typeof formulaStr !== 'string' || !formulaStr.startsWith('=')) {
    return formulaStr;
  }

  const expr = formulaStr.slice(1).trim();

  // Helper to extract numbers from arguments/ranges
  const getValues = (argsStr) => {
    const rawTokens = argsStr.split(',').map(s => s.trim());
    const values = [];
    for (const token of rawTokens) {
      if (token.includes(':')) {
        const expanded = expandRange(token);
        for (const cellId of expanded) {
          const val = getCellValue(cellId, cellsData, visited);
          if (val === '#CYCLE!') return ['#CYCLE!'];
          if (typeof val === 'number') values.push(val);
          else if (!isNaN(Number(val))) values.push(Number(val));
        }
      } else {
        const coord = parseCellCoord(token);
        if (coord) {
          const val = getCellValue(token, cellsData, visited);
          if (val === '#CYCLE!') return ['#CYCLE!'];
          if (typeof val === 'number') values.push(val);
          else if (!isNaN(Number(val))) values.push(Number(val));
        } else {
          const num = Number(token);
          if (!isNaN(num)) values.push(num);
        }
      }
    }
    return values;
  };

  // Check built-in functions: SUM, AVERAGE, MIN, MAX, COUNT, ROUND, IF, ABS, CONCAT
  const funcMatch = expr.match(/^([A-Z]+)\((.*)\)$/i);
  if (funcMatch) {
    const funcName = funcMatch[1].toUpperCase();
    const argsContent = funcMatch[2];

    switch (funcName) {
      case 'SUM': {
        const nums = getValues(argsContent);
        if (nums.includes('#CYCLE!')) return '#CYCLE!';
        return nums.reduce((acc, n) => acc + n, 0);
      }
      case 'AVERAGE':
      case 'AVG': {
        const nums = getValues(argsContent);
        if (nums.includes('#CYCLE!')) return '#CYCLE!';
        if (nums.length === 0) return 0;
        return Math.round((nums.reduce((acc, n) => acc + n, 0) / nums.length) * 100) / 100;
      }
      case 'MIN': {
        const nums = getValues(argsContent);
        if (nums.includes('#CYCLE!')) return '#CYCLE!';
        return nums.length ? Math.min(...nums) : 0;
      }
      case 'MAX': {
        const nums = getValues(argsContent);
        if (nums.includes('#CYCLE!')) return '#CYCLE!';
        return nums.length ? Math.max(...nums) : 0;
      }
      case 'COUNT': {
        const nums = getValues(argsContent);
        if (nums.includes('#CYCLE!')) return '#CYCLE!';
        return nums.length;
      }
      case 'ROUND': {
        const [target, decimals = '0'] = argsContent.split(',').map(s => s.trim());
        const evaled = evaluateFormula(target.startsWith('=') ? target : `=${target}`, cellsData, visited);
        if (evaled === '#CYCLE!') return '#CYCLE!';
        const val = Number(evaled);
        const dec = Math.max(0, Math.min(10, parseInt(decimals, 10) || 0));
        return isNaN(val) ? 0 : Number(val.toFixed(dec));
      }
      case 'ABS': {
        const evaled = evaluateFormula(`=${argsContent.trim()}`, cellsData, visited);
        if (evaled === '#CYCLE!') return '#CYCLE!';
        const val = Number(evaled);
        return isNaN(val) ? 0 : Math.abs(val);
      }
      case 'CONCAT': {
        const rawTokens = argsContent.split(',').map(s => s.trim().replace(/^['"]|['"]$/g, ''));
        return rawTokens.map(t => {
          const coord = parseCellCoord(t);
          if (coord) return getCellValue(t, cellsData);
          return t;
        }).join('');
      }
      case 'IF': {
        const [cond, trueVal, falseVal] = argsContent.split(',').map(s => s.trim());
        // Simple condition check like A1>10 or A1=5
        let condResult = false;
        try {
          const compMatch = cond.match(/^([A-Z0-9]+)\s*([><!=]=?)\s*([A-Z0-9'"]+)$/i);
          if (compMatch) {
            let left = parseCellCoord(compMatch[1]) ? getCellValue(compMatch[1], cellsData) : compMatch[1];
            let op = compMatch[2];
            let right = parseCellCoord(compMatch[3]) ? getCellValue(compMatch[3], cellsData) : compMatch[3].replace(/^['"]|['"]$/g, '');
            left = !isNaN(Number(left)) ? Number(left) : left;
            right = !isNaN(Number(right)) ? Number(right) : right;

            if (op === '>') condResult = left > right;
            else if (op === '>=') condResult = left >= right;
            else if (op === '<') condResult = left < right;
            else if (op === '<=') condResult = left <= right;
            else if (op === '==' || op === '=') condResult = left === right;
            else if (op === '!=') condResult = left !== right;
          }
        } catch (e) {
          condResult = false;
        }
        return condResult ? trueVal?.replace(/^['"]|['"]$/g, '') : falseVal?.replace(/^['"]|['"]$/g, '');
      }
    }
  }

  // Basic arithmetic evaluation with cell substitutions: e.g. A1 + B2 * 10
  try {
    let hasCycle = false;
    let sanitized = expr.replace(/\b([A-Z]+[0-9]+)\b/gi, (match) => {
      const val = getCellValue(match, cellsData, visited);
      if (val === '#CYCLE!') { hasCycle = true; return '0'; }
      return typeof val === 'number' ? val : 0;
    });
    if (hasCycle) return '#CYCLE!';

    // Only allow digits, decimals, basic operators, parens, and spaces
    if (/^[0-9+\-*/().\s^%]+$/.test(sanitized)) {
      sanitized = sanitized.replace(/\^/g, '**');
      // eslint-disable-next-line no-new-func
      const result = Function(`'use strict'; return (${sanitized})`)();
      if (typeof result === 'number') {
        if (!isFinite(result)) return '#DIV/0!';
        if (!isNaN(result)) return Math.round(result * 10000) / 10000;
      }
      return result;
    }
  } catch (err) {
    return '#VALUE!';
  }

  return expr;
}
