// Re-renders Resources/Icons/*.png (1024×1024) from the SVG sources next to them.
// Usage: node scripts/render-icons.js        (needs `npm i playwright` or a global Playwright)
// build-app.sh turns the PNGs into .icns files with sips + iconutil.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const iconsDir = path.join(__dirname, '..', 'Resources', 'Icons');

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 }, deviceScaleFactor: 1 });
  for (const name of ['AppIcon', 'DocumentIcon']) {
    const svg = fs.readFileSync(path.join(iconsDir, `${name}.svg`), 'utf8');
    await page.setContent(`<html><body style="margin:0;background:transparent">${svg}</body></html>`);
    await page.screenshot({
      path: path.join(iconsDir, `${name}.png`),
      omitBackground: true,
      clip: { x: 0, y: 0, width: 1024, height: 1024 },
    });
    console.log(`Rendered ${name}.png`);
  }
  await browser.close();
})();
