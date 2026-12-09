// Edge IT Vault (iOS): renders the padlock app icon and the in-app logo from the same padlock
// drawing the Android app and the extension use (project logo concept E).
//   node Scripts/edge/brand/render.js       (needs Playwright; run from the repo root)
// Writes:
//   Bitwarden/Application/Support/Assets.xcassets/AppIcon.appiconset/Icon-1024.png  (opaque, square)
//   Bitwarden/Application/Support/AppIcon.icon/Assets/padlock.svg                   (Icon Composer layer)
//   BitwardenShared/.../Images.xcassets/logo.imageset/logo*.png                      (landing screen)
//   Bitwarden/Application/Support/Assets.xcassets/logoBitwarden.imageset/logo*.png  (launch screen)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '../../..');
const NAVY = '#06004F', BLUE = '#436BE2', LIGHT = '#A9BCF5';
const E = `<g transform="translate(-17.28 263.00) scale(0.9375)" fill="#FFFFFF">
<path d="M341.67,92.33l-.25.55h-.95c.4-.17.8-.36,1.2-.55Z"/>
<path d="M245.54,159.06c25.19-6.65,52.12-16.1,79.28-27.94l-12.61,27.94h-66.67Z"/>
<path d="M356.16,59.43l-14.49,32.9-.25.55h-86.62l-11.84,32.7c-16.18,3.41-31.24,5.37-44.43,5.71l31.29-71.86h126.34Z"/>
<path d="M384.07 0 369.1 33.93 237.76 33.93 250.35 0 384.07 0Z"/></g>`;
const lock = `<path d="M160 230 V170 a96 96 0 0 1 192 0 V230" fill="none" stroke="${LIGHT}" stroke-width="40" stroke-linecap="round"/>
<rect x="96" y="220" width="320" height="236" rx="44" fill="${BLUE}"/>${E}`;
// Full-bleed square icon (App Store needs opaque 1024x1024, iOS rounds the corners itself).
const iconSvg = (s) => `<svg xmlns="http://www.w3.org/2000/svg" width="${s}" height="${s}" viewBox="0 0 512 512">
<rect width="512" height="512" fill="${NAVY}"/><g transform="translate(256 262) scale(0.86) translate(-256 -262)">${lock}</g></svg>`;
// Icon Composer layer: padlock only, on transparent background (navy fill comes from icon.json).
const layerSvg = `<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">${lock}</svg>\n`;
// Landing/launch logo: padlock tile + "Edge IT Vault", 282x44 at 1x.
const logoHtml = (k) => `<html><body style="margin:0;background:transparent">
<div style="display:flex;align-items:center;gap:${10*k}px;height:${44*k}px;width:${282*k}px;font-family:Inter;font-weight:700;font-size:${30*k}px;color:${BLUE};letter-spacing:-0.3px">
<svg xmlns="http://www.w3.org/2000/svg" width="${44*k}" height="${44*k}" viewBox="0 0 512 512"><rect x="0" y="0" width="512" height="512" rx="110" fill="${NAVY}"/><g transform="translate(256 262) scale(0.82) translate(-256 -262)">${lock}</g></svg>
<span style="white-space:nowrap">Edge IT Vault</span></div></body></html>`;
(async () => {
  const b = await chromium.launch();
  const pg = await b.newPage({ viewport: { width: 1024, height: 1024 } });
  await pg.setContent(`<html><body style="margin:0">${iconSvg(1024)}</body></html>`);
  await pg.screenshot({ path: path.join(ROOT, 'Bitwarden/Application/Support/Assets.xcassets/AppIcon.appiconset/Icon-1024.png'), clip: { x: 0, y: 0, width: 1024, height: 1024 } });
  fs.writeFileSync(path.join(ROOT, 'Bitwarden/Application/Support/AppIcon.icon/Assets/padlock.svg'), layerSvg);
  const dirs = ['BitwardenShared/UI/Platform/Application/Support/Images.xcassets/logo.imageset',
                'Bitwarden/Application/Support/Assets.xcassets/logoBitwarden.imageset'];
  for (const k of [1, 2, 3]) {
    await pg.setViewportSize({ width: 282 * k, height: 44 * k });
    await pg.setContent(logoHtml(k)); await pg.waitForTimeout(200);
    const name = k === 1 ? 'logo.png' : `logo@${k}x.png`;
    for (const d of dirs) await pg.screenshot({ path: path.join(ROOT, d, name), omitBackground: true, clip: { x: 0, y: 0, width: 282 * k, height: 44 * k } });
  }
  await b.close();
})();
