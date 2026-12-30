import { accounts, addFromImage, linked, LinkError, pair, unlink } from './link.js';

const t = (key) => chrome.i18n.getMessage(key);
const main = document.getElementById('main');

/** Dựng thẻ HTML. Chữ luôn đi qua textContent, vì tên tài khoản và tên miền là dữ liệu lạ. */
function el(tag, props = {}, ...children) {
  const e = Object.assign(document.createElement(tag), props);
  e.append(...children);
  return e;
}
const show = (...nodes) => main.replaceChildren(...nodes);

function browserName() {
  const brands = (navigator.userAgentData?.brands ?? []).map((b) => b.brand);
  if (navigator.brave) return 'Brave';
  for (const [brand, name] of [['Microsoft Edge', 'Edge'], ['Opera', 'Opera'], ['Google Chrome', 'Chrome'], ['Chromium', 'Chromium']]) {
    if (brands.includes(brand)) return name;
  }
  return navigator.userAgent.includes('Firefox') ? 'Firefox' : 'Browser';
}

const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
const url = tab?.url ? new URL(tab.url) : null;
const local = url && ['localhost', '127.0.0.1'].includes(url.hostname);
// Kết nối không mã hoá thì không biết chắc đang ở đúng trang, nên không gợi ý và không nhớ gì.
const host = url && (url.protocol === 'https:' || (url.protocol === 'http:' && local)) ? url.hostname : '';
if (host) document.getElementById('site').replaceChildren(el('bdi', { textContent: host }));

function connect(error) {
  const code = el('input', { id: 'code', placeholder: 'XXXX-XXXX-XXXX-XXXX', autocomplete: 'off', spellcheck: false, ariaLabel: t('code') });
  const go = el('button', { className: 'main', textContent: t('connect') });
  const form = el('form', {}, ...(error ? [el('p', { className: 'warn', textContent: t(error) })] : []), el('p', { textContent: t('connectBody') }), code, go);
  form.onsubmit = async (e) => {
    e.preventDefault();
    go.disabled = true;
    try {
      await pair(code.value, browserName());
      await start();
    } catch (x) {
      if (x.kind === 'badCode') connect('badCode');
      else fail(x);
    }
  };
  show(form);
  code.focus();
}

function fail(e) {
  const kind = e instanceof LinkError ? e.kind : 'noApp';
  if (kind === 'unlinked') return void unlink().then(() => connect('unlinked'));
  const again = el('button', { className: 'main', textContent: t('retry'), onclick: start });
  show(el('p', { textContent: t(kind === 'gone' ? 'none' : kind) }), again);
  again.focus();
}

async function choose(account) {
  main.querySelectorAll('button').forEach((b) => (b.disabled = true));
  // Người dùng có thể đã bật "hỏi trước khi gửi mã" trong ứng dụng.
  const slow = setTimeout(() => show(el('p', { textContent: t('waiting') })), 700);
  const { code, error } = await chrome.runtime.sendMessage({ account: account.id, host, page: url?.hostname ?? '', tab: tab.id });
  clearTimeout(slow);
  if (error) return fail(new LinkError(error));
  if (!code) {
    show(el('p', { className: 'center', textContent: t('filled') }));
    setTimeout(() => window.close(), 700);
    return;
  }
  const copy = el('button', { className: 'main', textContent: t('copy') });
  copy.onclick = async () => {
    await navigator.clipboard.writeText(code);
    copy.textContent = t('copied');
  };
  show(el('p', { textContent: t('noField') }), el('div', { className: 'big', textContent: code }), copy);
  copy.focus();
}

async function addAccount() {
  main.querySelectorAll('button').forEach((b) => (b.disabled = true));
  try {
    const picture = await chrome.tabs.captureVisibleTab({ format: 'jpeg', quality: 92 });
    await addFromImage(picture.slice(picture.indexOf(',') + 1));
    show(el('p', { textContent: t('added') }));
  } catch (e) {
    // Không chụp được là trang của trình duyệt hoặc kho tiện ích, coi như không thấy mã.
    fail(e instanceof LinkError ? e : new LinkError('noQr'));
  }
}

const row = (a) =>
  el('button', { className: 'account', onclick: () => choose(a) },
    el('i', { textContent: [...a.title][0]?.toUpperCase() ?? '?', ariaHidden: 'true' }),
    el('span', {}, el('b', { textContent: a.title }), ...(a.name ? [el('small', { textContent: a.name })] : [])));

async function start() {
  if (!(await linked())) return connect();
  let list;
  try {
    list = await accounts(host);
  } catch (e) {
    return fail(e);
  }
  const plain = (s) => s.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replaceAll('đ', 'd');
  const others = el('div');
  const search = el('input', { type: 'search', placeholder: t('search'), ariaLabel: t('search') });
  const render = () => {
    const words = plain(search.value).split(/\s+/).filter(Boolean);
    const found = list.others.filter((a) => words.every((w) => plain(`${a.title} ${a.name}`).includes(w)));
    others.replaceChildren(...(found.length ? found.map(row) : [el('p', { textContent: t('none') })]));
  };
  search.oninput = render;
  search.onkeydown = (e) => e.key === 'Enter' && others.querySelector('button')?.click();
  render();
  const known = list.known.map(row);
  show(
    ...known,
    ...(known.length ? [el('h2', { textContent: t('others') })] : host ? [el('p', { className: 'warn', textContent: t('newSite') })] : []),
    search, others,
    el('button', { className: 'add', textContent: t('addFromPage'), onclick: addAccount }));
  (known[0] ?? search).focus();
}

await start();
