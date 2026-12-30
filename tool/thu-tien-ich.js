// Chạy tiện ích thật trong Chromium với ứng dụng đang mở cổng. Gọi từ test/browser_test.dart.
const { chromium } = require('playwright');
const crypto = require('crypto');
const fs = require('fs');
const http = require('http');
const os = require('os');
const path = require('path');
const assert = require('assert');

const code = process.argv[2], shots = process.env.SHOTS;
const root = path.resolve(__dirname, '../extension');
// Chromium đặt mã tiện ích chưa đóng gói theo đường dẫn của nó.
const id = [...crypto.createHash('sha256').update(root).digest('hex').slice(0, 32)].map((c) => String.fromCharCode(97 + parseInt(c, 16))).join('');

function totp(secret, step = 0) {
  const bits = [...secret].map((c) => 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(c).toString(2).padStart(5, '0')).join('');
  const key = Buffer.from(bits.match(/.{8}/g).map((b) => parseInt(b, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(Date.now() / 30000) + step));
  const h = crypto.createHmac('sha1', key).update(counter).digest(), o = h[19] & 15;
  return String((h.readUInt32BE(o) & 0x7fffffff) % 1e6).padStart(6, '0');
}
const valid = (v) => [-1, 0, 1].some((s) => totp(process.env.MA_GITHUB, s) === v);

const pages = {
  '/mot-o': '<input type="search" name="q"><input type="email" name="email"><input name="otp" style="display:none"><input id="ma" autocomplete="one-time-code">',
  '/sau-o': '<input name="email">' + '<input class="so" maxlength="1" oninput="this.nextElementSibling?.focus()">'.repeat(6),
  '/ma-qr': `<h1>Bật xác thực hai lớp</h1><img width="240" src="data:image/png;base64,${process.env.ANH_QR}">`,
  '/khong-co': '<input type="email" name="email"><input name="search">',
};

(async () => {
  const server = http.createServer((q, r) => r.setHeader('content-type', 'text/html').end(pages[q.url] ?? '')).listen(0, '127.0.0.1');
  await new Promise((r) => server.once('listening', r));
  const site = `http://127.0.0.1:${server.address().port}`;
  const data = fs.mkdtempSync(path.join(os.tmpdir(), 'tien-ich-'));
  const browser = await chromium.launchPersistentContext(data, {
    channel: 'chromium', locale: 'vi-VN', deviceScaleFactor: 2,
    args: [`--disable-extensions-except=${root}`, `--load-extension=${root}`, '--lang=vi'],
  });
  try {
    const web = await browser.newPage();
    // Mở bảng của tiện ích thành một trang, coi như nó đang nằm trên trang web kia.
    const popup = async (address) => {
      await web.goto(site + address);
      const p = await browser.newPage();
      // Trong trang thử không có lượt bấm lên biểu tượng tiện ích, nên quyền chụp trang được thay bằng ảnh của Playwright.
      await p.exposeFunction('chup', async () => (await web.screenshot({ type: 'jpeg', quality: 92 })).toString('base64'));
      await p.setViewportSize({ width: 340, height: 420 });
      await p.addInitScript((url) => {
        const query = chrome.tabs.query.bind(chrome.tabs);
        chrome.tabs.query = async () => (await query({})).filter((t) => t.url === url);
        chrome.tabs.captureVisibleTab = async () => 'data:image/jpeg;base64,' + (await window.chup());
        window.close = () => (document.title = 'đã đóng');
      }, site + address);
      await p.goto(`chrome-extension://${id}/popup.html`);
      return p;
    };
    // Ảnh cho tài liệu ghi tên miền mẫu thay cho địa chỉ của trang thử.
    const shot = async (p, name, host) => {
      if (!shots) return;
      if (host) await p.locator('#site bdi').evaluate((e, h) => (e.textContent = h), host);
      await p.screenshot({ path: `${shots}/tien-ich-${name}.png` });
    };

    let p = await popup('/mot-o');
    await p.fill('#code', 'AAAA-AAAA-AAAA-AAAA');
    await p.keyboard.press('Enter');
    await p.waitForSelector('.warn');
    await shot(p, 'ket-noi');
    await p.fill('#code', code.toLowerCase());
    await p.keyboard.press('Enter');
    await p.waitForSelector('.account');
    assert.equal(await p.locator('.warn').count(), 1, 'trang lạ phải có lời nhắc');
    assert.equal(await p.locator('.account').count(), 2);
    await shot(p, 'trang-moi', 'kho.congty.vn');
    await p.keyboard.type('git');
    await p.keyboard.press('Enter');
    await p.waitForSelector('.center');
    assert(valid(await web.inputValue('#ma')), 'mã trong ô không đúng');
    assert.equal(await web.inputValue('[name=email]'), '');
    await p.close();

    p = await popup('/sau-o');
    await p.waitForSelector('h2');
    assert.equal(await p.locator('.warn').count(), 0, 'trang đã nhớ thì không nhắc nữa');
    assert.match(await p.locator(':focus').innerText(), /GitHub/);
    await shot(p, 'da-nho', 'github.com');
    await p.keyboard.press('Enter');
    await p.waitForSelector('.center');
    assert(valid((await web.locator('.so').evaluateAll((l) => l.map((e) => e.value))).join('')), 'sáu ô không đúng mã');
    await p.close();

    p = await popup('/khong-co');
    await p.waitForSelector('h2');
    await p.keyboard.press('Enter');
    await p.waitForSelector('.big');
    assert(valid(await p.innerText('.big')));
    await shot(p, 'chep');
    await p.close();

    p = await popup('/mot-o');
    await p.getByText('Google').click();
    await p.getByText('từ chối').waitFor();
    assert.equal(await web.inputValue('#ma'), '');
    await p.close();

    // Phím điền nhanh: trang đã nhớ thì điền luôn, không mở bảng.
    const worker = browser.serviceWorkers()[0] ?? (await browser.waitForEvent('serviceworker'));
    const press = (address) => worker.evaluate(async (url) => {
      const tab = (await chrome.tabs.query({})).find((t) => t.url === url);
      globalThis.opened = 0;
      chrome.action.openPopup = async () => void globalThis.opened++;
      chrome.commands.onCommand.dispatch('fill', tab);
    }, site + address);
    await web.goto(site + '/mot-o');
    await press('/mot-o');
    await web.waitForFunction(() => document.getElementById('ma').value.length === 6);
    assert(valid(await web.inputValue('#ma')), 'phím điền nhanh sai mã');
    await web.goto(site + '/khong-co');
    await press('/khong-co');
    for (let i = 0; i < 50 && !(await worker.evaluate(() => globalThis.opened)); i++) await web.waitForTimeout(100);
    assert.equal(await worker.evaluate(() => globalThis.opened), 1, 'trang không có ô thì phải mở bảng');

    p = await popup('/khong-co');
    await p.click('.add');
    await p.getByText('Không thấy mã QR 2FA').waitFor();
    await p.close();
    p = await popup('/ma-qr');
    await p.waitForSelector('.add');
    await shot(p, 'them', 'github.com');
    await p.click('.add');
    await p.getByText('Đã gửi sang ứng dụng').waitFor();
  } finally {
    await browser.close();
    server.close();
    fs.rmSync(data, { recursive: true, force: true });
  }
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
