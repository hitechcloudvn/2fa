import { accounts, codeOf, hostOf } from './link.js';
import { fillCode } from './fill.js';
import { prefs } from './prefs.js';

/**
 * Lấy mã rồi điền. Chạy ở nền, vì bảng của tiện ích đóng ngay khi người dùng bấm sang cửa sổ ứng dụng để
 * đồng ý. Trả về mã khi trang không có ô nào phù hợp.
 */
async function choose({ account, host, page, tab }) {
  const { code, left } = await codeOf(account, host), { submit } = await prefs();
  const run = async (args, frameIds) => {
    try {
      return await chrome.scripting.executeScript({ target: { tabId: tab, ...(frameIds ? { frameIds } : { allFrames: true }) }, func: fillCode, args });
    } catch {
      return []; // Trang của trình duyệt hoặc kho tiện ích: không được chạm vào.
    }
  };
  const best = (await run([page, null, false])).filter((f) => f.result).sort((a, b) => b.result - a.result)[0];
  return best && (await run([page, code, submit], [best.frameId]))[0]?.result ? {} : { code, left };
}

chrome.runtime.onMessage.addListener((question, sender, reply) => {
  choose(question).then(reply, (e) => reply({ error: e.kind ?? 'noApp' }));
  return true;
});

/** Dấu nhỏ trên biểu tượng tiện ích, tự mất sau một lúc. */
async function badge(tab, text) {
  await chrome.action.setBadgeText({ tabId: tab, text });
  setTimeout(() => chrome.action.setBadgeText({ tabId: tab, text: '' }).catch(() => {}), 2000);
}

/**
 * Điền ngay không mở bảng, khi trang đã gắn với đúng một tài khoản. Chưa gắn, có nhiều tài khoản, hoặc có gì
 * trục trặc thì mở bảng để người dùng đọc địa chỉ rồi tự chọn.
 */
async function quickFill(tab) {
  const url = tab?.url ? new URL(tab.url) : null, host = hostOf(url);
  try {
    if (host) {
      const { known } = await accounts(host);
      if (known.length === 1 && !(await choose({ account: known[0].id, host, page: url.hostname, tab: tab.id })).code) {
        return await badge(tab.id, '✓');
      }
    }
  } catch {
    // Bảng sẽ hỏi lại ứng dụng và nói rõ lỗi.
  }
  // Trình duyệt cũ không cho tự mở bảng: báo để người dùng bấm vào biểu tượng.
  await chrome.action.openPopup().catch(() => badge(tab.id, '!'));
}

chrome.runtime.onInstalled.addListener(() =>
  chrome.contextMenus.create({ id: 'fill', title: chrome.i18n.getMessage('quickFill'), contexts: ['editable'] }));
chrome.contextMenus.onClicked.addListener((_, tab) => quickFill(tab));
chrome.commands.onCommand.addListener((name, tab) => name === 'fill' && quickFill(tab));
