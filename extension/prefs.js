// Tuỳ chọn của riêng tiện ích, nằm trong trình duyệt này. Không có gì bí mật.
const defaults = { theme: '', big: false, submit: false };

export const prefs = async () => ({ ...defaults, ...(await chrome.storage.local.get('prefs')).prefs });

export async function setPref(name, value) {
  await chrome.storage.local.set({ prefs: { ...(await prefs()), [name]: value } });
  await dress();
}

/** Áp nền sáng, nền tối và cỡ chữ cho trang đang mở. */
export async function dress() {
  const { theme, big } = await prefs();
  document.documentElement.dataset.theme = theme;
  document.documentElement.classList.toggle('big-text', big);
}
