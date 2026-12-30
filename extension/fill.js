/**
 * Chạy trong trang web, chỉ khi người dùng vừa bấm. `code` null là chỉ chấm điểm xem khung này có ô
 * nhập mã không, `submit` là gửi luôn biểu mẫu sau khi điền. Trả về 0 khi không có. Hàm phải tự đủ, vì trình duyệt chép nguyên văn nó sang trang.
 */
export function fillCode(host, code, submit) {
  if (location.hostname !== host) return 0; // Trang đã chuyển đi trong lúc chờ.
  const shown = (e) => {
    const r = e.getBoundingClientRect(), s = getComputedStyle(e);
    return r.width > 4 && r.height > 4 && s.visibility !== 'hidden' && s.display !== 'none';
  };
  const types = ['text', 'tel', 'number', 'password', ''];
  const fields = [];
  (function walk(root) {
    for (const e of root.querySelectorAll('*')) {
      if (e.shadowRoot) walk(e.shadowRoot);
      if (e.localName === 'input' && types.includes((e.getAttribute('type') ?? '').toLowerCase()) && !e.disabled && !e.readOnly) fields.push(e);
    }
  })(document);
  const words = /otp|2fa|mfa|totp|two.?factor|two.?step|one.?time|passcode|pin.?code|auth.*code|verif|security.?code|mã xác|mã 2|xác thực|xác minh|验证码|驗證碼|認証|確認コード|인증/i;
  const not = /e-?mail|user|search|phone|card|cvv|cvc|zip|postal|coupon|promo|captcha|address/i;
  const about = (e) => [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), e.autocomplete, ...Array.from(e.labels ?? [], (l) => l.textContent)].join(' ');
  const score = (e) => {
    if (!shown(e)) return 0;
    if ((e.getAttribute('autocomplete') ?? '').includes('one-time-code')) return 100;
    const t = about(e);
    if (e.type === 'password' && !/otp|2fa|mfa|totp|one.?time/i.test(t)) return 0;
    if (words.test(t)) return 80;
    if (not.test(t)) return 0;
    if (/\bcode\b|\btoken\b|\bmã\b/i.test(t)) return 50;
    // Ô người dùng đang đặt con trỏ, không có dấu hiệu gì khác.
    return e === e.getRootNode().activeElement && !e.value ? 20 : 0;
  };
  const put = (e, v) => {
    e.focus();
    // React và các thư viện tương tự chỉ nhận thay đổi đi qua hàm gốc của trình duyệt.
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(e, v);
    e.dispatchEvent(new InputEvent('input', { bubbles: true, composed: true, data: v, inputType: 'insertText' }));
    e.dispatchEvent(new Event('change', { bubbles: true }));
  };
  // Chờ một nhịp: nhiều trang tự gửi khi đủ số, lúc đó ô đã trống, bị khoá hoặc biến mất thì thôi.
  const send = (e) => submit && setTimeout(() => e.isConnected && !e.disabled && e.value && e.form?.requestSubmit(), 400);
  // Mỗi chữ số một ô.
  const single = fields.filter((e) => e.maxLength === 1 && shown(e));
  if (single.length >= 4 && single.length <= 10 && (code === null || single.length === code.length)) {
    if (code !== null) {
      single.forEach((e, i) => put(e, code[i]));
      send(single[0]);
    }
    return 90;
  }
  const best = fields.map((e) => [score(e), e]).sort((a, b) => b[0] - a[0])[0];
  if (!best || !best[0]) return 0;
  if (code !== null) {
    put(best[1], code);
    send(best[1]);
  }
  return best[0];
}
