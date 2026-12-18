// Re-renders the 1024×1024 icon PNGs from the SVG sources in Resources/Icons.
// Usage: node scripts/render-icons.js        (needs `npm i playwright` or a global Playwright)
//
// AppIcon.svg is full-bleed artwork, rendered twice:
//   - Resources/Icons/AppIcon.png: on a rounded, shadowed tile inside the 1024 canvas, as macOS
//     icons are drawn (build-app.sh turns it into AppIcon.icns with sips + iconutil);
//   - iOS/ProEncrypter/Assets.xcassets/AppIcon.appiconset/AppIcon.png: square and opaque, as
//     iOS wants it (the system rounds the corners).
// DocumentIcon.svg is rendered as is.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const iconsDir = path.join(root, 'Resources', 'Icons');
const read = (name) => fs.readFileSync(path.join(iconsDir, name), 'utf8');

/** The macOS tile: 824 pt with a 185 pt corner radius and a soft drop shadow, centred. */
const macTile = (svg) => `
  <div style="position:absolute;left:100px;top:100px;width:824px;height:824px;border-radius:185px;
              overflow:hidden;box-shadow:0 10px 28px rgba(0,0,0,0.28)">
    <div style="width:1024px;height:1024px;transform:scale(${824 / 1024});transform-origin:0 0">${svg}</div>
  </div>`;

const renders = [
  { html: macTile(read('AppIcon.svg')), out: path.join(iconsDir, 'AppIcon.png'), transparent: true },
  { html: read('AppIcon.svg'), out: path.join(root, 'iOS/ProEncrypter/Assets.xcassets/AppIcon.appiconset/AppIcon.png'), transparent: false },
  { html: read('DocumentIcon.svg'), out: path.join(iconsDir, 'DocumentIcon.png'), transparent: true },
];

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 }, deviceScaleFactor: 1 });
  for (const { html, out, transparent } of renders) {
    await page.setContent(`<html><body style="margin:0;background:transparent;position:relative">${html}</body></html>`);
    await page.screenshot({ path: out, omitBackground: transparent, clip: { x: 0, y: 0, width: 1024, height: 1024 } });
    console.log(`Rendered ${path.relative(root, out)}`);
  }
  await browser.close();
})();
