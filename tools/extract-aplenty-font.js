const fs = require('fs');
const path = require('path');
const opentype = require('opentype.js');

const FONT_PATH = '/Users/natkoersch/Downloads/aplenty-font/AplentyRegular-owWJq.ttf';
const OUTPUT_PATH = path.resolve(__dirname, '../research/aplenty-glyphs.json');
const FONT_SIZE = 160;
const DECIMALS = 2;
const CHARS = [
  ...'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
  ...'abcdefghijklmnopqrstuvwxyz',
  ...'0123456789',
  ...' .,!?;:\'"-–—_+=*/\\()[]{}<>@#$%^&%&~`|'
];

function uniqueChars(chars) {
  return [...new Set(chars)];
}

function splitPathData(pathData) {
  if (!pathData) return [];
  return pathData
    .match(/M[^M]*/g)
    ?.map((segment) => segment.trim())
    .filter(Boolean) ?? [];
}

function normalizeAdvanceWidth(font, glyph) {
  const unitsPerEm = font.unitsPerEm || 1000;
  const rawAdvance = glyph.advanceWidth || font.unitsPerEm;
  return Number(((rawAdvance / unitsPerEm) * FONT_SIZE).toFixed(DECIMALS));
}

opentype.load(FONT_PATH, (err, font) => {
  if (err) {
    console.error(`Failed to load font: ${FONT_PATH}`);
    throw err;
  }

  const glyphs = {};
  let maxWidth = 0;

  for (const char of uniqueChars(CHARS)) {
    const glyph = font.charToGlyph(char);
    const pathObject = glyph.getPath(0, FONT_SIZE, FONT_SIZE);
    const pathData = pathObject.toPathData(DECIMALS);
    const paths = splitPathData(pathData);
    const advanceWidth = normalizeAdvanceWidth(font, glyph);

    maxWidth = Math.max(maxWidth, advanceWidth);

    glyphs[char] = {
      char,
      glyphIndex: glyph.index,
      name: glyph.name,
      unicode: char.codePointAt(0),
      advanceWidth,
      leftSideBearing: Number((((glyph.leftSideBearing || 0) / font.unitsPerEm) * FONT_SIZE).toFixed(DECIMALS)),
      path: pathData,
      paths
    };
  }

  const output = {
    font: {
      path: FONT_PATH,
      familyName: font.names.fontFamily?.en || font.names.fullName?.en || 'Unknown',
      styleName: font.names.fontSubfamily?.en || 'Regular',
      fullName: font.names.fullName?.en || 'Unknown',
      unitsPerEm: font.unitsPerEm,
      ascender: font.ascender,
      descender: font.descender,
      fontSize: FONT_SIZE,
      maxAdvanceWidth: maxWidth
    },
    chars: glyphs
  };

  fs.mkdirSync(path.dirname(OUTPUT_PATH), { recursive: true });
  fs.writeFileSync(OUTPUT_PATH, JSON.stringify(output, null, 2));

  console.log(`Wrote ${Object.keys(glyphs).length} glyphs to ${OUTPUT_PATH}`);
  console.log(`Example A path: ${glyphs['A']?.path || '(missing)'}`);
});
