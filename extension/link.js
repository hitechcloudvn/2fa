// Nói chuyện với ứng dụng trên máy này. Phía ứng dụng: packages/authcore/lib/src/browser_link.dart
const ports = [47280, 47281, 47282, 47283, 47284];
const text = new TextEncoder();
function toBase64(bytes) {
  // Từng khúc một, vì ảnh chụp trang có thể tới vài triệu byte.
  let s = '';
  for (let i = 0; i < bytes.length; i += 8192) s += String.fromCharCode(...bytes.subarray(i, i + 8192));
  return btoa(s);
}
const fromBase64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
const random = (n) => crypto.getRandomValues(new Uint8Array(n));

/** kind: noApp, locked, unlinked, badCode, refused, gone, noQr, unsupported. */
export class LinkError extends Error {
  constructor(kind) {
    super(kind);
    this.kind = kind;
  }
}

const aes = (bytes) => crypto.subtle.importKey('raw', bytes, 'AES-GCM', false, ['encrypt', 'decrypt']);

async function seal(key, kind, json) {
  const iv = random(12);
  const data = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: text.encode(kind) }, key, text.encode(JSON.stringify(json)));
  const out = new Uint8Array(12 + data.byteLength);
  out.set(iv);
  out.set(new Uint8Array(data), 12);
  return toBase64(out);
}

async function open(key, kind, sealed) {
  const b = fromBase64(sealed);
  const data = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: b.slice(0, 12), additionalData: text.encode(kind) }, key, b.slice(12));
  return JSON.parse(new TextDecoder().decode(data));
}

/**
 * Hỏi lần lượt các cổng. Chương trình khác có thể đang chiếm cổng, nên chỉ tin câu trả lời mà `read` mở
 * được bằng khoá chung; không ai mở được thì mới báo lỗi, ưu tiên lỗi có nghĩa nhất.
 */
async function call(path, body, read) {
  let worst = 'noApp';
  for (const port of ports) {
    let r;
    try {
      r = await fetch(`http://127.0.0.1:${port}${path}`, { method: 'POST', body, credentials: 'omit' });
    } catch {
      continue;
    }
    if (r.status === 423) worst = 'locked';
    else if (r.status === 401 || r.status === 410) worst = path === '/v1/pair' ? 'badCode' : 'unlinked';
    else if (r.ok) {
      try {
        return await read(await r.text());
      } catch (e) {
        if (e instanceof LinkError) throw e;
      }
    }
  }
  throw new LinkError(worst);
}

/**
 * Tên miền dùng để gợi ý và ghi nhớ tài khoản. Kết nối không mã hoá thì không biết chắc đang ở đúng trang,
 * nên trả về chuỗi rỗng.
 */
export function hostOf(url) {
  const local = ['localhost', '127.0.0.1'].includes(url?.hostname);
  return url && (url.protocol === 'https:' || (url.protocol === 'http:' && local)) ? url.hostname : '';
}

export async function linked() {
  return (await chrome.storage.local.get('link')).link ?? null;
}

export const unlink = () => chrome.storage.local.remove('link');

export async function pair(input, name) {
  const code = input.toUpperCase().replace(/[^0-9A-Z]/g, '').replaceAll('O', '0').replace(/[IL]/g, '1');
  if (code.length !== 16) throw new LinkError('badCode');
  const nonce = random(16);
  const material = await crypto.subtle.importKey('raw', text.encode(code), 'HKDF', false, ['deriveKey']);
  const key = await crypto.subtle.deriveKey(
    { name: 'HKDF', hash: 'SHA-256', salt: nonce, info: text.encode('htc2fa-browser-1') },
    material, { name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt']);
  const body = JSON.stringify({ n: toBase64(nonce), d: await seal(key, 'pair', { name }) });
  const link = await call('/v1/pair', body, (t) => open(key, 'paired', t));
  await chrome.storage.local.set({ link: { id: link.id, key: link.key } });
}

async function ask(question) {
  const link = await linked();
  if (!link) throw new LinkError('unlinked');
  const key = await aes(fromBase64(link.key));
  const r = toBase64(random(12));
  const body = JSON.stringify({ id: link.id, d: await seal(key, 'ask', { ...question, r, t: Date.now() }) });
  const answer = await call('/v1/ask', body, (t) => open(key, `answer|${r}`, t));
  if (answer.error) throw new LinkError(answer.error);
  return answer;
}

export const accounts = (host) => ask({ op: 'list', host });
/** Gửi ảnh chụp trang để ứng dụng tự tìm mã QR. Người dùng xem lại rồi mới thêm. */
export const addFromImage = (image) => ask({ op: 'add', image });
/** Quên lựa chọn của người dùng cho trang này. */
export const forget = (account, host) => ask({ op: 'forget', account, host });
/** Báo ứng dụng bỏ trình duyệt này khỏi danh sách. */
export const bye = () => ask({ op: 'bye' });
export const codeOf = (account, host) => ask({ op: 'code', account, host });
