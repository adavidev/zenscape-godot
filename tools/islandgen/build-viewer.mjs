// node build-viewer.mjs <out.html>  -> inlines islandgen.js into the viewer template
import { readFileSync, writeFileSync } from 'node:fs';
const gen = readFileSync(new URL('./islandgen.js', import.meta.url), 'utf8').replace(/^export /gm, '');
const tpl = readFileSync(new URL('./viewer-template.html', import.meta.url), 'utf8');
writeFileSync(process.argv[2] ?? 'island-viewer.html', tpl.replace('/*__ISLANDGEN__*/', () => gen));
