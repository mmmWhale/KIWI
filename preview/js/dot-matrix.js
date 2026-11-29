// vTimer-Inspired 5x7 LED Dot-Matrix SVG Typography & Matrix Progress Engine

const GLYPHS_5X7 = {
  '0': [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
  '1': [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
  '2': [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
  '3': [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
  '4': [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
  '5': [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
  '6': [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
  '7': [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
  '8': [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
  '9': [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
  ':': [0b00000, 0b00100, 0b00100, 0b00000, 0b00100, 0b00100, 0b00000],
  '.': [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00110, 0b00110],
  '%': [0b11001, 0b11010, 0b00010, 0b00100, 0b01000, 0b01011, 0b10011],
  '$': [0b00100, 0b01111, 0b10100, 0b01110, 0b00101, 0b11110, 0b00100],
  '¥': [0b10001, 0b01010, 0b00100, 0b11111, 0b00100, 0b11111, 0b00100],
  '/': [0b00001, 0b00010, 0b00010, 0b00100, 0b01000, 0b01000, 0b10000],
  '-': [0b00000, 0b00000, 0b00000, 0b11111, 0b00000, 0b00000, 0b00000],
  '+': [0b00000, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0b00000],
  '°': [0b01100, 0b10010, 0b10010, 0b01100, 0b00000, 0b00000, 0b00000],
  ' ': [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b00000],
  'A': [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
  'B': [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
  'C': [0b01110, 0b10001, 0b10000, 0b10000, 0b10000, 0b10001, 0b01110],
  'D': [0b11100, 0b10010, 0b10001, 0b10001, 0b10001, 0b10010, 0b11100],
  'E': [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
  'G': [0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01110],
  'H': [0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
  'M': [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
  'P': [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
  'Q': [0b01110, 0b10001, 0b10001, 0b10001, 0b10101, 0b10010, 0b01101],
  'R': [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
  'S': [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
  'U': [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110]
};

export function renderDotMatrixSVG(text, {
  dotSize = 3.2,
  gap = 1.1,
  charGap = 3.8,
  color = 'var(--matrix-primary)',
  square = false,
  glow = true,
  showGhost = true
} = {}) {
  const chars = String(text || '').toUpperCase().split('');
  if (!chars.length) return '';

  const pitch = dotSize + gap;
  let cursorX = 0;
  const shapes = [];

  chars.forEach((ch, idx) => {
    const rows = GLYPHS_5X7[ch] || GLYPHS_5X7[' '];
    const narrow = ch === ':' || ch === '.';
    const colStart = narrow ? 1 : 0;
    const colEnd = narrow ? 3 : 4;

    for (let r = 0; r < 7; r++) {
      const mask = rows[r];
      for (let c = colStart; c <= colEnd; c++) {
        const bit = (mask >> (4 - c)) & 1;
        const x = +(cursorX + (c - colStart) * pitch).toFixed(2);
        const y = +(r * pitch).toFixed(2);

        if (bit === 1) {
          if (square) {
            shapes.push(`<rect x="${x}" y="${y}" width="${dotSize}" height="${dotSize}" rx="${+(dotSize * 0.22).toFixed(2)}" fill="${color}"/>`);
          } else {
            const rad = +(dotSize / 2).toFixed(2);
            shapes.push(`<circle cx="${+(x + rad).toFixed(2)}" cy="${+(y + rad).toFixed(2)}" r="${rad}" fill="${color}"/>`);
          }
        } else if (showGhost) {
          if (square) {
            shapes.push(`<rect x="${x}" y="${y}" width="${dotSize}" height="${dotSize}" rx="${+(dotSize * 0.2).toFixed(2)}" fill="var(--matrix-inactive)"/>`);
          } else {
            const rad = +(dotSize / 2).toFixed(2);
            shapes.push(`<circle cx="${+(x + rad).toFixed(2)}" cy="${+(y + rad).toFixed(2)}" r="${rad}" fill="var(--matrix-inactive)"/>`);
          }
        }
      }
    }

    const colsRendered = colEnd - colStart + 1;
    cursorX += colsRendered * pitch - gap + (idx < chars.length - 1 ? charGap : 0);
  });

  const height = +(7 * pitch - gap).toFixed(2);
  const width = +Math.max(1, cursorX).toFixed(2);
  const glowStyle = glow ? `filter: drop-shadow(0 0 4px var(--matrix-glow));` : '';

  return `<svg class="matrix-svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" style="${glowStyle}" role="img" aria-label="${text}">${shapes.join('')}</svg>`;
}

export function renderDotGridSVG({
  total = 20,
  active = 12,
  cols = 10,
  dotSize = 4.6,
  gap = 2.4,
  color = 'var(--matrix-primary)',
  square = false,
  pulseCurrent = true
} = {}) {
  const safeTotal = Math.max(1, total);
  const safeActive = Math.max(0, Math.min(safeTotal, active));
  const rows = Math.ceil(safeTotal / cols);
  const pitch = dotSize + gap;
  const width = +(cols * pitch - gap).toFixed(2);
  const height = +(rows * pitch - gap).toFixed(2);
  const rad = +(dotSize / 2).toFixed(2);

  const nodes = [];
  for (let i = 0; i < safeTotal; i++) {
    const r = Math.floor(i / cols);
    const c = i % cols;
    const x = +(c * pitch).toFixed(2);
    const y = +(r * pitch).toFixed(2);
    const isCurrent = pulseCurrent && i === safeActive - 1;
    const isLit = i < safeActive;

    const fill = isCurrent ? '#ffffff' : (isLit ? color : 'var(--matrix-inactive)');
    const stroke = isCurrent ? ` stroke="${color}" stroke-width="1.2"` : '';

    if (square) {
      nodes.push(`<rect x="${x}" y="${y}" width="${dotSize}" height="${dotSize}" rx="${+(dotSize * 0.24).toFixed(2)}" fill="${fill}"${stroke}/>`);
    } else {
      nodes.push(`<circle cx="${+(x + rad).toFixed(2)}" cy="${+(y + rad).toFixed(2)}" r="${rad}" fill="${fill}"${stroke}/>`);
    }
  }

  return `<svg class="matrix-svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}">${nodes.join('')}</svg>`;
}
