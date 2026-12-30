#!/usr/bin/env python3
"""Thêm câu chữ vào mọi ngôn ngữ từ các tệp tool/cau-chu/*.json, rồi chạy `flutter gen-l10n`.

    {"ui": {"khoá": {"vi": "...", "en": "...", ...}}, "core": {"English sentence": {"zh": "...", ...}}}

`ui` là chữ giao diện (lib/l10n/app_*.arb), cần đủ 16 ngôn ngữ. Chỗ điền viết {tên}, kiểu khai ở "@": {"n": "int"}.
`core` là thông báo của lõi (lib/src/ui/core_messages.dart), cần 14 ngôn ngữ, trừ vi và en.
Chạy lại nhiều lần không sao: khoá đã có thì được thay bằng bản mới.
"""
import json, pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
arbs = {p.stem[4:]: p for p in (root / 'lib/l10n').glob('app_*.arb')}
core = root / 'lib/src/ui/core_messages.dart'
data = {k: json.loads(p.read_text('utf8')) for k, p in arbs.items()}
code, bad = core.read_text('utf8'), []
holes = lambda s: sorted(set(re.findall(r'\{(\w+)[,}]', s)))
quote = lambda s: "'" + s.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$') + "'"

for part in sorted((root / 'tool/cau-chu').glob('*.json')):
    j = json.loads(part.read_text('utf8'))
    for key, words in j.get('ui', {}).items():
        types = words.pop('@', {})
        if set(words) != set(arbs):
            bad.append(f'{part.name}: {key}: sai bộ ngôn ngữ {sorted(set(words) ^ set(arbs))}')
            continue
        for lang, text in words.items():
            if holes(text) != holes(words['vi']):
                bad.append(f'{part.name}: {key}: {lang}: khác chỗ điền')
            data[lang][key] = text
        if holes(words['vi']):
            data['vi']['@' + key] = {'placeholders': {h: {'type': types.get(h, 'String')} for h in holes(words['vi'])}}
    langs = {m[1] for m in re.finditer(r"^  '(\w+)': \{$", code, re.M)}
    for sentence, words in j.get('core', {}).items():
        if set(words) != langs:
            bad.append(f'{part.name}: {sentence}: sai bộ ngôn ngữ {sorted(set(words) ^ langs)}')
            continue
        for lang, text in words.items():
            head = f"  '{lang}': {{\n"
            at = code.index(head) + len(head)
            end = code.index('\n  },', at)
            block = '\n'.join(x for x in code[at:end].split('\n') if not x.startswith(f'    {quote(sentence)}: '))
            code = code[:at] + block + f'\n    {quote(sentence)}: {quote(text)},' + code[end:]

if bad:
    sys.exit('\n'.join(bad))
for k, p in arbs.items():
    p.write_text(json.dumps(data[k], ensure_ascii=False, indent=2) + '\n', 'utf8')
core.write_text(code, 'utf8')
