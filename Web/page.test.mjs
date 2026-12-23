// Tests of the page in a simulated browser (jsdom) wired to the real WebAssembly model.
// They need the built site: run Scripts/build-site.sh first, then `npm test`. Without it they are skipped.
import test from 'node:test';
import assert from 'node:assert/strict';
import { JSDOM } from 'jsdom';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const site = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', 'Site');
const built = fs.existsSync(path.join(site, 'model.wasm'));

test('the page, in a simulated browser', { skip: built ? false : 'build the site first: Scripts/build-site.sh' }, async () => {
  const load = file => import(pathToFileURL(path.join(site, file)).href);
  const THREE = await load('vendor/three-0.170.0/build/three.module.min.js');
  const { fetchModel, fetchResources, ModelSession } = await load('runner.js');
  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const until = async (condition, ms = 8000) => { const end = Date.now() + ms; while (!condition() && Date.now() < end) await sleep(20); };

  const server = http.createServer((req, res) => {
    const file = path.join(site, decodeURIComponent(new URL(req.url, 'http://x').pathname));
    if (!file.startsWith(site) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'Content-Type': file.endsWith('.wasm') ? 'application/wasm' : 'application/octet-stream' });
    fs.createReadStream(file).pipe(res);
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const base = `http://127.0.0.1:${server.address().port}/`;

  try {
    const html = fs.readFileSync(path.join(site, 'index.html'), 'utf8');
    const pageScript = html.match(/<script type="module">([\s\S]*?)<\/script>/)[1];
    const markup = html.replace(/<script[\s\S]*?<\/script>/g, '');

    // The model builder is replaced by one that runs the real WebAssembly model in this process
    const url = base + 'model.wasm';
    const [bytes, res] = await Promise.all([fetchModel(url), fetchResources(url)]);
    const session = new ModelSession(await WebAssembly.compile(bytes), res);
    const { catalog } = await session.listParameters();
    const model = name => catalog.models.find(m => m.name === name);
    const param = (name, label) => model(name).parameters.find(p => p.label === label);
    const defaults = name => Object.fromEntries(model(name).parameters.map(p => [p.key, p.default]));
    const requested = [];
    class ModelBuilder {
      async load() { return { catalog }; }
      async export(name, values) { requested.push([name, values]); return session.export(name, values); }
    }
    const modules = { three: THREE, 'builder.js': { ModelBuilder }, 'apps.js': await load('apps.js') };
    const script = pageScript.replace(/^import\s+([\s\S]*?)\s+from\s+"([^"]+)";?[ \t]*$/gm, (all, what, from) => {
      const name = from === 'three' ? 'three' : from.replace(/^.*\//, '').replace(/\?.*$/, '');
      const star = what.match(/^\*\s+as\s+(\w+)$/);
      return star ? `const ${star[1]} = __m[${JSON.stringify(name)}];` : `const ${what} = __m[${JSON.stringify(name)}];`;
    }) + '\nreturn { value: label => valueOf(params().find(p => p.label === label)), current: () => current.name };';

    const open = async (storage, hash = '') => {
      const w = new JSDOM(markup, { pretendToBeVisual: true, url: base + hash }).window;
      w.ResizeObserver = class { observe() {} };
      w.HTMLCanvasElement.prototype.getContext = () => null;
      if (storage !== undefined) w.localStorage.setItem('pegboard-hook-settings', storage);
      const errors = [];
      w.addEventListener('error', e => errors.push(e.message));
      const api = await new Function('__m', 'window', 'document', 'location', 'URL', 'Blob', 'ResizeObserver', 'localStorage',
        'return (async () => {' + script + '})();')(modules, w, w.document, w.location, URL, w.Blob, w.ResizeObserver, w.localStorage);
      const d = w.document;
      await until(() => !d.getElementById('download').disabled);
      return { w, d, api, errors };
    };
    const sizeOf = data => {
      const view = new DataView(data.buffer, data.byteOffset, data.byteLength), n = view.getUint32(80, true);
      const lo = [Infinity, Infinity, Infinity], hi = [-Infinity, -Infinity, -Infinity];
      for (let i = 0; i < n; i++) for (let v = 0; v < 3; v++) for (let a = 0; a < 3; a++) {
        const x = view.getFloat32(84 + i * 50 + 12 + v * 12 + a * 4, true);
        lo[a] = Math.min(lo[a], x); hi[a] = Math.max(hi[a], x);
      }
      return hi.map((x, a) => +(x - lo[a]).toFixed(2));
    };
    const latest = async name => { await until(() => requested.some(r => r[0] === name)); return requested.filter(r => r[0] === name).at(-1)[1]; };

    const { w, d, api, errors } = await open();
    const click = el => el.dispatchEvent(new w.MouseEvent('click', { bubbles: true }));
    const shapeButton = name => d.querySelector(`#shapes button[data-shape="${name}"]`);

    // --- one button per shape, in the model's order, and the first one shown ---
    assert.deepEqual([...d.querySelectorAll('#shapes button')].map(b => b.dataset.shape), ['hook', 'tool-holder', 'shelf', 'fit-test']);
    assert.equal(shapeButton('hook').getAttribute('aria-pressed'), 'true');
    assert.match(shapeButton('hook').textContent, /^Hook/);
    assert.ok(d.getElementById('loading').classList.contains('done'), 'the loading screen goes away');
    assert.equal(d.querySelector('#apps a[aria-current="page"]')?.href, 'https://printerators.github.io/pegboard-hooks/', 'the Generators menu marks this app');
    assert.equal(d.querySelector('#apps a.home')?.href, 'https://printerators.github.io/', 'the header reads Printerators /');
    assert.equal(d.querySelector('#apps summary')?.textContent, 'Pegboard Hooks', 'Pegboard Hooks');

    // --- controls for every setting of the shape: buttons for the board, sliders for numbers and counts ---
    assert.equal(d.querySelectorAll('#params .param').length, model('hook').parameters.length);
    assert.deepEqual([...d.querySelectorAll('.param[data-label="Board"] .seg button')].map(b => b.textContent), ['IKEA Skådis', 'Pegboard 1/4"', 'Pegboard 1/8"']);
    assert.equal(d.querySelector('.param[data-label="Hooks"] input[type=range]').step, '1', 'a count moves in whole steps');

    // --- the default hook, on Skådis, standing up as it prints: 53.9 deep, 12 wide and 53.52 tall (worked out in
    //     PegboardTests.swift) ---
    assert.deepEqual(await latest('hook'), defaults('hook'), 'built with the defaults');
    assert.deepEqual(sizeOf((await session.export('hook', defaults('hook'))).data), [53.9, 12, 53.52]);

    // --- another shape: its own settings, with the shared ones kept ---
    click(shapeButton('shelf'));
    assert.equal(api.current(), 'shelf');
    assert.ok(d.querySelector('.param[data-label="Sides"] input[type=checkbox]').checked, 'the shelf has its sides switch, on by default');
    assert.equal(d.querySelector('.param[data-label="Hooks"]'), null, 'and none of the hook\'s settings');
    assert.deepEqual(await latest('shelf'), defaults('shelf'), 'built with the shelf\'s own defaults: its thickness is not the hook\'s');

    // --- the board is shared: chosen on the shelf, it is used for the hook too ---
    requested.length = 0;
    click(d.querySelector('.param[data-label="Board"] .seg button[data-value="pegboardQuarter"]'));
    assert.equal((await latest('shelf'))[param('shelf', 'Board').key], 'pegboardQuarter');
    const sides = d.querySelector('.param[data-label="Sides"] input');
    sides.checked = false; sides.dispatchEvent(new w.Event('input', { bubbles: true }));
    await until(() => requested.at(-1)?.[1][param('shelf', 'Sides').key] === false);
    assert.equal(requested.at(-1)[1][param('shelf', 'Sides').key], false, 'the switch turns the sides off');
    click(shapeButton('hook'));
    assert.equal((await latest('hook'))[param('hook', 'Board').key], 'pegboardQuarter', 'the hook hangs on the same board');
    assert.equal(d.querySelector('.param[data-label="Board"] button[aria-pressed=true]').dataset.value, 'pegboardQuarter');

    // --- sliders and number boxes ---
    const hooks = d.querySelector('.param[data-label="Hooks"] input[type=range]');
    requested.length = 0;
    hooks.value = '3'; hooks.dispatchEvent(new w.Event('input', { bubbles: true }));
    assert.equal(d.querySelector('.param[data-label="Hooks"] input[type=number]').value, '3', 'the number box follows the slider');
    assert.equal((await latest('hook'))[param('hook', 'Hooks').key], 3);
    const reachBox = d.querySelector('.param[data-label="Reach"] input[type=number]');
    reachBox.value = '999'; reachBox.dispatchEvent(new w.Event('change', { bubbles: true }));
    assert.equal(api.value('Reach'), param('hook', 'Reach').maximum, 'a value above the range is held to the maximum');

    // --- the download is the STL of the shape and settings shown ---
    let saved = null;
    const createObjectURL = URL.createObjectURL;
    URL.createObjectURL = blob => { saved = blob; return 'blob:test'; };
    let name = '';
    w.HTMLAnchorElement.prototype.click = function () { name = this.download; };
    await d.getElementById('download').onclick();
    URL.createObjectURL = createObjectURL;
    assert.equal(name, 'pegboard-hook.stl');
    const expected = (await session.export('hook', requested.at(-1)[1])).data;
    assert.deepEqual(sizeOf(new Uint8Array(await saved.arrayBuffer())), sizeOf(expected));
    // three 12 mm hooks 30 apart make it 72 wide
    assert.equal(sizeOf(expected)[1], 72);

    // --- the shape and settings are kept, and bad saved values are not trusted ---
    await sleep(400);
    const kept = JSON.parse(w.localStorage.getItem('pegboard-hook-settings'));
    assert.equal(kept.shape, 'hook');
    assert.equal(kept.values.Board, 'pegboardQuarter');
    const again = await open(JSON.stringify(kept));
    assert.equal(again.api.current(), 'hook');
    assert.equal(again.d.querySelector('.param[data-label="Hooks"] input[type=number]').value, '3', 'a reloaded page shows the saved settings');
    const hostile = await open(JSON.stringify({ shape: 'nope', values: { Board: 'bogus', 'hook/Hooks': 99, 'hook/Reach': 'far', 'shelf/Sides': 'yes' } }));
    assert.equal(hostile.api.current(), 'hook', 'an unknown shape falls back to the first');
    assert.equal(hostile.api.value('Board'), param('hook', 'Board').default, 'an unknown board falls back to the default');
    assert.equal(hostile.api.value('Hooks'), param('hook', 'Hooks').maximum, 'a count out of range is held to the range');
    assert.equal(hostile.api.value('Reach'), param('hook', 'Reach').default, 'a value that is not a number falls back to the default');
    click(hostile.d.querySelector('#shapes button[data-shape="shelf"]'));
    assert.equal(hostile.api.value('Sides'), param('shelf', 'Sides').default, 'a switch that is not true or false falls back to the default');
    const broken = await open('{not json');
    assert.equal(broken.api.current(), 'hook', 'unreadable storage is ignored');

    // --- Share copies a link with the shape and its settings; the link opens them, and saves nothing until something
    //     changes ---
    let copied = '';
    w.prompt = (message, text) => { copied = text; };
    await d.getElementById('share').onclick();
    const shared = new URLSearchParams(new URL(copied).hash.slice(1));
    assert.equal(shared.get('shape'), 'hook');
    assert.equal(shared.get(param('hook', 'Board').key), 'pegboardQuarter');
    assert.equal(shared.get(param('hook', 'Hooks').key), '3');
    assert.equal(shared.get(param('shelf', 'Sides').key), null, 'only the settings of the shape shown');
    const k = (shape, label) => param(shape, label).key;
    const hash = `#shape=shelf&${k('shelf', 'Board')}=skadis&${k('shelf', 'Sides')}=false&${k('shelf', 'Thickness')}=thick`;
    const mine = JSON.stringify({ shape: 'hook', values: { Board: 'pegboardEighth', 'hook/Hooks': 2 } });
    const linked = await open(mine, hash);
    assert.equal(linked.api.current(), 'shelf', 'the link opens its shape');
    assert.equal(linked.api.value('Board'), 'skadis', 'with its settings');
    assert.equal(linked.api.value('Sides'), false, 'a switch too');
    assert.equal(linked.api.value('Thickness'), param('shelf', 'Thickness').default, 'and one that is not a number is the default');
    await sleep(400);
    assert.equal(linked.w.localStorage.getItem('pegboard-hook-settings'), mine, 'the visitor\'s own settings are kept');
    assert.equal(linked.w.location.hash, hash, 'and the link stays in the address bar');
    click(linked.d.querySelector('#shapes button[data-shape="hook"]'));
    assert.equal(linked.w.location.hash, '', 'a change takes the link out of the address bar');
    assert.equal(linked.api.value('Hooks'), 2, 'and the other shapes have the visitor\'s settings');
    const odd = await open(undefined, '#shape=nope&board=skadis');
    assert.equal(odd.api.current(), 'hook', 'a link to an unknown shape opens the first');

    // --- reset puts the shape's settings back ---
    click(d.getElementById('reset'));
    for (const p of model('hook').parameters) assert.deepEqual(api.value(p.label), p.default, `${p.label} is reset`);

    // --- no WebGL here, so the preview says so, and the page threw nothing ---
    await sleep(300);
    assert.match(d.getElementById('pvMsg').textContent, /WebGL/);
    assert.deepEqual([...errors, ...again.errors, ...hostile.errors, ...broken.errors, ...linked.errors, ...odd.errors], []);
  } finally {
    server.close();
  }
});
