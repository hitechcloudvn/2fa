import { accounts, bye, linked, unlink } from './link.js';
import { dress, prefs, setPref } from './prefs.js';

const t = (key) => chrome.i18n.getMessage(key), $ = (id) => document.getElementById(id);
document.querySelectorAll('[data-t]').forEach((e) => (e.textContent = t(e.dataset.t)));
document.title = `${t('settings')} · HiTechCloud 2FA`;
await dress();

const now = await prefs();
document.querySelectorAll('[name=theme]').forEach((e) => {
  e.checked = e.value === now.theme;
  e.onchange = () => setPref('theme', e.value);
});
for (const name of ['big', 'submit']) {
  $(name).checked = now[name];
  $(name).onchange = (e) => setPref(name, e.target.checked);
}

for (const { name, shortcut } of await chrome.commands.getAll()) {
  const title = document.createElement('dt'), key = document.createElement('dd');
  title.textContent = t(name === 'fill' ? 'quickFill' : 'openPopup');
  key.textContent = shortcut || '–';
  $('keys').append(title, key);
}
// Firefox có hàm riêng, các trình duyệt dùng Chromium thì có trang riêng.
$('change').onclick = () => chrome.commands.openShortcutSettings?.() ?? chrome.tabs.create({ url: 'chrome://extensions/shortcuts' });

async function state() {
  const link = await linked();
  $('disconnect').hidden = !link;
  if (!link) return void ($('state').textContent = t('notConnected'));
  try {
    await accounts('');
    $('state').textContent = t('connected');
  } catch (e) {
    $('state').textContent = t(e.kind ?? 'noApp');
  }
}
$('disconnect').onclick = async () => {
  $('disconnect').disabled = true;
  // Ứng dụng đang tắt hoặc là bản cũ thì vẫn bỏ khoá ở đây. Trong ứng dụng, tên trình duyệt có thể còn lại.
  await bye().catch(() => {});
  await unlink();
  $('disconnect').disabled = false;
  await state();
};
await state();
