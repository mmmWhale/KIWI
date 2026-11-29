import fs from 'node:fs';
import vm from 'node:vm';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

const html = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
const cssFiles = ['base.css', 'liquid-glass.css', 'duo-hardware.css', 'widgets.css'];
const css = cssFiles.map(f => fs.readFileSync(path.join(__dirname, 'styles', f), 'utf8')).join('\n');

function stripESM(code) {
  return code
    .replace(/^import[\s\S]*?from\s+['"][^'"]+['"];?\s*$/gm, '')
    .replace(/^export\s+/gm, '');
}

const jsFiles = ['dot-matrix.js', 'state.js', 'widgets-render.js', 'main.js'];
const combinedJS = jsFiles.map(f => stripESM(fs.readFileSync(path.join(__dirname, 'js', f), 'utf8'))).join('\n\n');

// Syntax-check bundled JS with Node's VM compiler
new vm.Script(combinedJS);

const out = html
  .replace(/<link rel="stylesheet"[^>]+>\s*/g, '')
  .replace('</head>', `<style>\n${css}\n</style>\n</head>`)
  .replace('<script type="module" src="./js/main.js"></script>', `<script>\n(() => {\n${combinedJS}\n})();\n</script>`);

const target = path.join(__dirname, 'standalone.html');
fs.writeFileSync(target, out, 'utf8');
console.log(`Built standalone preview: ${target} (${out.length} bytes)`);
