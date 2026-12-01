// node build-viewer.mjs <out.html>  -> inlines islandgen.js and medtown.js into the viewer template
import { readFileSync, writeFileSync } from 'node:fs';
const strip = (f) => readFileSync(new URL(f, import.meta.url), 'utf8').replace(/^import .*$/gm, '').replace(/^export /gm, '');
const gen = strip('./islandgen.js') + '\n' + strip('./medtown.js');
const tpl = readFileSync(new URL('./viewer-template.html', import.meta.url), 'utf8');
writeFileSync(process.argv[2] ?? 'island-viewer.html', tpl.replace('/*__ISLANDGEN__*/', () => gen));
