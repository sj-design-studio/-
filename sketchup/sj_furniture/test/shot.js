// 입력 창을 실제 브라우저로 띄워 화면을 찍는다. 계산은 진짜 Ruby 엔진(bridge_cli.rb)이 한다.
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const path = require('path');

const root = path.resolve(__dirname, '..');
const outDir = process.argv[2] || path.join(root, 'test', 'shots');
require('fs').mkdirSync(outDir, { recursive: true });
const ruby = (action, input) =>
  execFileSync('ruby', [path.join(root, 'test', 'bridge_cli.rb'), action], { input: input || '' }).toString();

async function open(browser, width, height) {
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 2 });
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
  await page.exposeFunction('__ruby', ruby);
  await page.addInitScript(() => {
    window.__calls = [];
    window.sketchup = {
      sj_ready: () => window.__ruby('ready', '').then((r) => window.SJ.receive('init', JSON.parse(r))),
      sj_preview: (json) => window.__ruby('preview', json).then((r) => window.SJ.receive('preview', JSON.parse(r))),
      sj_build: (json) => { window.__calls.push(['build', json]); window.SJ.receive('done', { message: '붙박이장 — 화면을 클릭해 놓을 자리를 정하세요.' }); },
      sj_apply: (json) => window.__calls.push(['apply', json]),
      sj_load: () => window.__calls.push(['load']),
      sj_csv: (json) => window.__calls.push(['csv', json]),
    };
  });
  await page.goto('file://' + path.join(root, 'src', 'sj_furniture', 'html', 'dialog.html'));
  await page.waitForFunction(() => document.querySelectorAll('#preview rect').length > 5);
  return { page, errors };
}

const settle = (page) => page.waitForTimeout(450);

(async () => {
  const browser = await chromium.launch();
  const { page, errors } = await open(browser, 440, 820);

  await page.screenshot({ path: path.join(outDir, '01_default.png') });

  // 도어 보기
  await page.click('#viewDoors');
  await settle(page);
  await (await page.$('.preview-section')).screenshot({ path: path.join(outDir, '03_doors.png') });
  await page.click('#viewInside');

  // 내역서 F-04 구성: EP 162 + 600 + 855×3 + 427 + 서라 30 = 3784
  await page.fill('#f_width', '3784');
  await page.click('#detail summary');
  await page.selectOption('[data-key="left"]', 'ep');
  await page.fill('[data-key="left_w"]', '162');
  await page.click('#bayPlus');
  await page.click('#bayPlus');
  const layouts = ['appliance', 'short2', 'short2', 'long_drawer', 'shelf'];
  const widths = ['600', '855', '855', '855', '427'];
  for (let i = 0; i < 5; i++) {
    await page.selectOption(`.bay[data-bay="${i}"] select`, layouts[i]);
    await page.fill(`.bay[data-bay="${i}"] .bay-main input`, widths[i]);
  }
  await settle(page);
  await page.screenshot({ path: path.join(outDir, '04_f04.png') });
  await (await page.$('.preview-section')).screenshot({ path: path.join(outDir, '05_f04_preview.png') });

  // 재단 목록
  await page.click('#btnCut');
  await settle(page);
  await page.screenshot({ path: path.join(outDir, '06_cutlist.png') });
  await page.click('#sheetClose');

  // 오류 상태: 칸 너비 합이 안 맞을 때
  await page.fill('.bay[data-bay="4"] .bay-main input', '500');
  await settle(page);
  await page.evaluate(() => document.getElementById('main').scrollTo(0, 150));
  await page.screenshot({ path: path.join(outDir, '07_error.png') });
  const errorText = await page.textContent('#previewError');
  const buildDisabled = await page.isDisabled('#btnBuild');

  // 다른 종류들
  for (const [i, name] of ['하부장', '상부장', '키큰장', '세탁기장', '신발장', '라커'].entries()) {
    await page.evaluate(() => document.getElementById('main').scrollTo(0, 0));
    await page.click(`#types button:has-text("${name}")`);
    await settle(page);
    await (await page.$('.preview-section')).screenshot({ path: path.join(outDir, `1${i}_${name}.png`) });
  }

  // 만들기 버튼이 현재 입력값을 그대로 보내는지
  await page.click('#btnBuild');
  const calls = await page.evaluate(() => window.__calls);
  const sent = JSON.parse(calls[calls.length - 1][1]);
  const status = await page.textContent('#status');

  // 좁은 창(최소 폭)
  const narrow = await open(browser, 380, 620);
  await narrow.page.screenshot({ path: path.join(outDir, '20_narrow.png') });
  const overflow = await narrow.page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth);

  console.log(JSON.stringify({
    errors: errors.concat(narrow.errors), errorText, buildDisabled,
    sentType: sent.type, sentBays: sent.bays.length, status, narrowOverflow: overflow,
  }, null, 1));
  await browser.close();
})().catch((e) => { console.error(e); process.exit(1); });
