import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { chromium } from 'playwright';

const root = process.cwd();
const mime = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.webmanifest': 'application/manifest+json',
  '.png': 'image/png',
  '.ico': 'image/x-icon'
};
const server = http.createServer((req, res) => {
  const pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
  const relative = pathname === '/' ? 'index.html' : pathname.replace(/^\/+/, '');
  const file = path.resolve(root, relative);
  if (!file.startsWith(root + path.sep) && file !== path.join(root, 'index.html')) {
    res.writeHead(403).end('Forbidden');
    return;
  }
  fs.readFile(file, (error, data) => {
    if (error) {
      res.writeHead(404).end('Not found');
      return;
    }
    res.writeHead(200, { 'content-type': mime[path.extname(file)] || 'application/octet-stream' });
    res.end(data);
  });
});

await new Promise(resolve => server.listen(4173, '127.0.0.1', resolve));
let browser;
try {
  browser = await chromium.launch({ headless: true, args: ['--no-sandbox'] });
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  const pageErrors = [];

  page.on('pageerror', error => pageErrors.push(error.stack || error.message));
  await page.route('**/@supabase/supabase-js@2*', route => route.fulfill({
    status: 200,
    contentType: 'application/javascript',
    body: [
      'window.supabase = {',
      '  createClient: function () {',
      '    return {',
      '      auth: {',
      '        onAuthStateChange: function () {},',
      '        getSession: async function () { return { data: { session: null }, error: null }; },',
      '        signOut: async function () { return { error: null }; }',
      '      },',
      '      rpc: async function () { return { data: [{ id: "00000000-0000-4000-8000-000000000001", name: "Assemblée de test" }], error: null }; },',
      '      from: function () { throw new Error("Appel de base de données inattendu dans le test de démarrage"); }',
      '    };',
      '  }',
      '};'
    ].join('\n')
  }));

  await page.goto('http://127.0.0.1:4173/', { waitUntil: 'domcontentloaded' });
  await page.locator('#apHome').waitFor({ state: 'visible', timeout: 10000 });
  assert.match(await page.locator('h1').first().innerText(), /SUIVI DE ZONE CMCI/i);

  assert.equal(await page.locator('#apBtnGoogle').count(), 1, 'Bouton Google absent');
  assert.equal(await page.locator('#apBtnFacebook').count(), 1, 'Bouton Facebook absent');
  assert.equal(await page.locator('#apOAuth').isHidden(), true, 'Écran OAuth visible à tort');

  await page.getByRole('button', { name: /Se connecter/ }).first().click();
  await page.locator('#apLogin').waitFor({ state: 'visible' });
  assert.equal(await page.locator('#apLoginId').count(), 1);
  assert.equal(await page.locator('#apLoginPass').getAttribute('type'), 'password');
  await page.locator('#apLogin input[type=checkbox]').check();
  assert.equal(await page.locator('#apLoginPass').getAttribute('type'), 'text');
  await page.locator('#apLogin input[type=checkbox]').uncheck();
  assert.equal(await page.locator('#apLoginPass').getAttribute('type'), 'password');

  await page.getByRole('button', { name: /Retour/ }).click();
  await page.getByRole('button', { name: /Créer un compte/ }).click();
  await page.locator('#apRegister').waitFor({ state: 'visible' });
  await page.waitForFunction(() => document.querySelector('#apRegAsm')?.options.length > 1);
  assert.equal(await page.locator('#apRegAsm option').nth(1).innerText(), 'Assemblée de test');
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth + 1), 'Débordement horizontal sur écran mobile');
  await page.waitForFunction(async () => !!(await navigator.serviceWorker.getRegistration()), null, { timeout: 10000 });

  assert.deepEqual(pageErrors, [], 'Erreurs JavaScript dans le navigateur');
  console.log('OK : démarrage, accueil, connexion, inscription et chargement de la liste des assemblées.');
} finally {
  if (browser) await browser.close();
  await new Promise(resolve => server.close(resolve));
}
