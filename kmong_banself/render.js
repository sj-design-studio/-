// HTML → PDF/PNG 렌더러. build.py 가 호출한다.
//   node render.js jobs.json
//   jobs: [{html, pdf}]  또는  [{html, png, width, scale, fullPage, clip}]
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
  const browser = await chromium.launch();
  let i = 0;
  async function worker() {
    while (i < jobs.length) {
      const j = jobs[i++];
      const ctx = await browser.newContext(j.png ? { viewport: { width: j.width || 652, height: j.height || 900 }, deviceScaleFactor: j.scale || 2 } : {});
      const page = await ctx.newPage();
      await page.goto('file://' + j.html, { waitUntil: 'load' });
      await page.evaluate(() => document.fonts.ready);
      if (j.pdf) await page.pdf({ path: j.pdf, preferCSSPageSize: true, printBackground: true });
      if (j.png) {
        if (j.selector) await page.locator(j.selector).first().screenshot({ path: j.png });
        else await page.screenshot({ path: j.png, fullPage: j.fullPage !== false });
      }
      if (j.measure) {
        const m = await page.evaluate((sel) => Array.from(document.querySelectorAll(sel)).map(e => { const r = e.getBoundingClientRect(); return { id: e.id, top: r.top + window.scrollY, height: r.height }; }), j.measure);
        fs.writeFileSync(j.measureOut, JSON.stringify(m));
      }
      await ctx.close();
    }
  }
  await Promise.all(Array.from({ length: 4 }, worker));
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
