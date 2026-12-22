// Renders banner.html to docs/assets/banner.jpg, using the current screenshots.
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { chromium } = require('playwright');

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({
    viewport: { width: 1280, height: 640 },
    deviceScaleFactor: 2,
  });
  await page.goto(pathToFileURL(path.join(__dirname, 'banner.html')).href);
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({
    path: path.join(__dirname, '../../docs/assets/banner.jpg'),
    type: 'jpeg',
    quality: 86,
  });
  await browser.close();
})();
