// Takes the README screenshots from a web build running against the seeded
// emulators. See README.md for the steps.
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');

const baseUrl = process.env.BASE_URL ?? 'http://localhost:4000';
const outDir = process.env.OUT_DIR ?? path.join(__dirname, '../../docs/screenshots');

const phone = { width: 390, height: 844 };
const desktop = { width: 1280, height: 800 };

const shots = [
  { name: 'dashboard', url: '/dashboard' },
  { name: 'nutrition', url: '/tracking', tab: 'Meals' },
  { name: 'exercises', url: '/exercises' },
  { name: 'weekly-plan', url: '/exercises', tab: 'This Week' },
  { name: 'profile', url: '/profile' },
  { name: 'progress-post', url: '/profile', click: [65, 370] },
  { name: 'measurements', url: '/measurements' },
  { name: 'chat', url: '/social/chat/sample-group' },
];

// On start-up the Auth SDK checks a saved session with production before the
// app points it at the emulator, which would sign the sample user out.
async function keepAuthLocal(context) {
  await context.route(
    /https:\/\/(identitytoolkit|securetoken)\.googleapis\.com/,
    async (route) => {
      const request = route.request();
      const headers = {
        'access-control-allow-origin': '*',
        'access-control-allow-headers': '*',
      };
      if (request.method() === 'OPTIONS') return route.fulfill({ status: 204, headers });
      const response = await fetch(
        request.url().replace('https://', 'http://localhost:9099/'),
        {
          method: request.method(),
          headers: { 'content-type': request.headers()['content-type'] ?? 'application/json' },
          body: request.postData() ?? undefined,
        },
      );
      return route.fulfill({
        status: response.status,
        headers: { ...headers, 'content-type': 'application/json' },
        body: await response.text(),
      });
    },
  );
}

// Flutter draws to a canvas; its accessibility tree is what gives Playwright
// real elements to find.
async function enableSemantics(page) {
  const placeholder = page.locator('flt-semantics-placeholder');
  await placeholder.waitFor({ state: 'attached' });
  await placeholder.evaluate((element) => element.click());
}

async function signIn(context) {
  const page = await context.newPage();
  await page.goto(`${baseUrl}/login`);
  await enableSemantics(page);
  for (const [index, text] of ['alex@example.com', 'password1'].entries()) {
    await page.locator('input').nth(index).click();
    await page.waitForTimeout(300);
    await page.keyboard.type(text);
  }
  await page.getByRole('button', { name: 'Log in' }).click();
  await page.waitForURL((url) => !url.pathname.startsWith('/login'));
  await page.waitForTimeout(1500);
  await page.close();
}

async function capture(browser, { folder, viewport, theme, names }) {
  const dir = path.join(outDir, folder);
  fs.mkdirSync(dir, { recursive: true });
  const context = await browser.newContext({ viewport, deviceScaleFactor: 2 });
  await context.addInitScript(
    (value) => localStorage.setItem('flutter.theme_mode', JSON.stringify(value)),
    theme,
  );
  await keepAuthLocal(context);
  await signIn(context);

  const page = await context.newPage();
  for (const shot of shots) {
    if (names && !names.includes(shot.name)) continue;
    await page.goto(baseUrl + shot.url);
    // Not 'networkidle': Firestore keeps a connection open.
    await page.waitForTimeout(4500);
    if (shot.tab) {
      await enableSemantics(page);
      await page.getByRole('tab', { name: shot.tab }).click();
      await page.mouse.move(0, 0);
      await page.waitForTimeout(1500);
    }
    if (shot.click) {
      await page.mouse.click(...shot.click);
      await page.waitForTimeout(2000);
    }
    await page.screenshot({ path: path.join(dir, `${shot.name}.jpg`), type: 'jpeg', quality: 82 });
    console.log(`${folder}/${shot.name}.jpg`);
  }
  await context.close();
}

async function main() {
  const only = process.argv.slice(2);
  const browser = await chromium.launch();
  const sets = [
    { folder: 'light', viewport: phone, theme: 'light' },
    {
      folder: 'dark', viewport: phone, theme: 'dark',
      names: ['dashboard', 'nutrition', 'exercises', 'profile'],
    },
    {
      folder: 'desktop', viewport: desktop, theme: 'light',
      names: ['dashboard', 'exercises'],
    },
  ];
  for (const set of sets) {
    if (!only.length || only.includes(set.folder)) await capture(browser, set);
  }
  await browser.close();
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
