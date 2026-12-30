import { codeOf } from './link.js';
import { fillCode } from './fill.js';

/**
 * Lấy mã rồi điền. Chạy ở nền, vì bảng của tiện ích đóng ngay khi người dùng bấm sang cửa sổ ứng dụng để
 * đồng ý. Trả về mã khi trang không có ô nào phù hợp.
 */
async function choose({ account, host, page, tab }) {
  const { code } = await codeOf(account, host);
  const run = async (args, frameIds) => {
    try {
      return await chrome.scripting.executeScript({ target: { tabId: tab, ...(frameIds ? { frameIds } : { allFrames: true }) }, func: fillCode, args });
    } catch {
      return []; // Trang của trình duyệt hoặc kho tiện ích: không được chạm vào.
    }
  };
  const best = (await run([page, null])).filter((f) => f.result).sort((a, b) => b.result - a.result)[0];
  return best && (await run([page, code], [best.frameId]))[0]?.result ? {} : { code };
}

chrome.runtime.onMessage.addListener((question, sender, reply) => {
  choose(question).then(reply, (e) => reply({ error: e.kind ?? 'noApp' }));
  return true;
});
