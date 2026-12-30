import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'messages.dart';
import 'otp.dart';

final _random = Random.secure();

Uint8List randomBytes(int n) =>
    Uint8List.fromList(List.generate(n, (_) => _random.nextInt(256)));

String newId() => randomBytes(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Mã dự phòng dùng một lần mà dịch vụ cấp khi bật 2FA.
class RecoveryCode {
  const RecoveryCode(this.code, {this.used = false});
  final String code;
  final bool used;

  /// Tách từ đoạn văn bản người dùng dán vào, ở bất cứ dạng nào dịch vụ đưa ra: mỗi dòng một mã, nhiều cột,
  /// cách nhau bằng dấu phẩy, có số thứ tự, ô đánh dấu hay lời dặn kèm theo. [wholeLines] thì giữ nguyên từng dòng.
  static List<RecoveryCode> parse(String text, {bool wholeLines = false}) {
    if (wholeLines) return _unique(text.split(RegExp(r'[\n\r]+')).map((x) => x.trim()));
    final chunks = [
      // Số thứ tự giữa dòng cũng là chỗ ngắt: "1. abcd-1234 2. efgh-5678".
      for (final line in text.split(RegExp(r'[\n\r,;|\t]+|\s{2,}|\s+(?=\d{1,2}[.)]\s)')))
        if (line.trim().replaceFirst(RegExp(r'^(\d{1,2}[.)]|[-*•▪☐☑✓]|\[[ xX]?\])\s+'), '').trim() case final c when c.isNotEmpty) c,
    ];
    final hasDigit = RegExp(r'\d');
    final codes = chunks.any(hasDigit.hasMatch);
    return _unique([
      for (final c in chunks)
        // Lời dặn và tiêu đề nằm lẫn với mã: kết thúc bằng dấu câu, hoặc nhiều chữ mà không có số nào.
        if (!RegExp(r'[.:!?]$').hasMatch(c) && !(codes && c.contains(' ') && !hasDigit.hasMatch(c))) ..._split(c),
    ]);
  }

  static Iterable<String> _split(String chunk) {
    final parts = chunk.split(RegExp(r'\s+'));
    if (parts.length < 2) return parts;
    // Google viết một mã thành hai nhóm bốn số, dán từ hai cột ra thì thành bốn nhóm trên một dòng.
    if (parts.length.isEven && parts.every(RegExp(r'^\d{3,5}$').hasMatch)) {
      return [for (var i = 0; i < parts.length; i += 2) '${parts[i]} ${parts[i + 1]}'];
    }
    // Mỗi phần đủ dài và có số thì là một mã riêng.
    if (parts.every((p) => p.length >= 6 && p.contains(RegExp(r'\d')))) return parts;
    return [chunk];
  }

  static List<RecoveryCode> _unique(Iterable<String> codes) => [for (final c in {...codes}) if (c.isNotEmpty) RecoveryCode(c)];
}

/// Một tài khoản 2FA. Bất biến: mọi thay đổi tạo bản mới qua [copyWith] hoặc [edited].
class Account {
  Account({
    String? id,
    required this.issuer,
    required this.name,
    required this.secret,
    this.type = OtpType.totp,
    OtpAlgorithm algorithm = OtpAlgorithm.sha1,
    int? digits,
    int? period,
    this.counter = 0,
    this.pin = '',
    this.note = '',
    this.tags = const [],
    this.recovery = const [],
    this.pinned = false,
    this.hidden = false,
    this.icon,
    this.order = 0,
    this.usageCount = 0,
    this.lastUsed = 0,
    int? updatedAt,
    this.deletedAt,
    this.purged = false,
  })  : id = id ?? newId(),
        algorithm = type == OtpType.yandex ? OtpAlgorithm.sha256 : algorithm,
        digits = switch (type) { OtpType.steam => 5, OtpType.motp => 6, OtpType.yandex => 8, _ => digits ?? 6 },
        period = type == OtpType.motp ? 10 : (period ?? 30),
        updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  final String id, issuer, name, pin, note;
  final Uint8List secret;
  final OtpType type;
  final OtpAlgorithm algorithm;
  final int digits, period, counter;
  final List<String> tags;
  final List<RecoveryCode> recovery;
  final bool pinned;

  /// Không hiện ở danh sách chính và kết quả tìm kiếm, phải xác nhận lại người dùng mới xem được.
  final bool hidden;

  /// Tên biểu tượng người dùng chọn. Null nghĩa là tự đoán theo [issuer].
  final String? icon;

  /// Vị trí khi sắp xếp thủ công.
  final int order;

  /// Chỉ dùng trên máy này để sắp xếp, không xuất và không đồng bộ.
  final int usageCount, lastUsed;

  /// Mốc sửa cuối (mili giây), dùng để gộp khi đồng bộ.
  final int updatedAt;

  /// Mốc đưa vào thùng rác, null nếu đang dùng.
  final int? deletedAt;

  /// Đã xoá hẳn: chỉ còn dấu vết để máy khác biết mà xoá theo.
  final bool purged;

  bool get isActive => deletedAt == null && !purged;
  bool get inTrash => deletedAt != null && !purged;
  bool get isTimeBased => type != OtpType.hotp;
  String get title => issuer.isNotEmpty ? issuer : name;

  /// Hai tài khoản trùng khi sinh ra cùng một mã.
  bool sameSecretAs(Account o) =>
      type == o.type &&
      algorithm == o.algorithm &&
      digits == o.digits &&
      period == o.period &&
      pin == o.pin &&
      _sameBytes(secret, o.secret);

  static bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Account copyWith({
    String? id,
    String? issuer,
    String? name,
    Uint8List? secret,
    OtpType? type,
    OtpAlgorithm? algorithm,
    int? digits,
    int? period,
    int? counter,
    String? pin,
    String? note,
    List<String>? tags,
    List<RecoveryCode>? recovery,
    bool? pinned,
    bool? hidden,
    String? Function()? icon,
    int? order,
    int? usageCount,
    int? lastUsed,
    int? updatedAt,
    int? Function()? deletedAt,
    bool? purged,
  }) =>
      Account(
        id: id ?? this.id,
        issuer: issuer ?? this.issuer,
        name: name ?? this.name,
        secret: secret ?? this.secret,
        type: type ?? this.type,
        algorithm: algorithm ?? this.algorithm,
        digits: digits ?? this.digits,
        period: period ?? this.period,
        counter: counter ?? this.counter,
        pin: pin ?? this.pin,
        note: note ?? this.note,
        tags: tags ?? this.tags,
        recovery: recovery ?? this.recovery,
        pinned: pinned ?? this.pinned,
        hidden: hidden ?? this.hidden,
        icon: icon != null ? icon() : this.icon,
        order: order ?? this.order,
        usageCount: usageCount ?? this.usageCount,
        lastUsed: lastUsed ?? this.lastUsed,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt != null ? deletedAt() : this.deletedAt,
        purged: purged ?? this.purged,
      );

  /// Đánh dấu vừa sửa. Mốc mới luôn lớn hơn mốc cũ kể cả khi đồng hồ máy bị lùi.
  Account edited() =>
      copyWith(updatedAt: max(DateTime.now().millisecondsSinceEpoch, updatedAt + 1));

  /// Xoá hẳn: bỏ khoá và mọi thông tin riêng, chỉ giữ [id].
  Account tombstone() => Account(
      id: id, issuer: '', name: '', secret: Uint8List(0), updatedAt: updatedAt, deletedAt: deletedAt, purged: true);

  Map<String, Object?> toJson({bool includeUsage = false}) => {
        'id': id,
        'issuer': issuer,
        'name': name,
        'secret': base64.encode(secret),
        'type': type.name,
        'algorithm': algorithm.label,
        'digits': digits,
        'period': period,
        if (type == OtpType.hotp) 'counter': counter,
        if (pin.isNotEmpty) 'pin': pin,
        if (note.isNotEmpty) 'note': note,
        if (tags.isNotEmpty) 'tags': tags,
        if (recovery.isNotEmpty)
          'recovery': [for (final r in recovery) {'code': r.code, if (r.used) 'used': true}],
        if (pinned) 'pinned': true,
        if (hidden) 'hidden': true,
        'icon': ?icon,
        'order': order,
        'updatedAt': updatedAt,
        'deletedAt': ?deletedAt,
        if (purged) 'purged': true,
        if (includeUsage && usageCount > 0) 'usageCount': usageCount,
        if (includeUsage && lastUsed > 0) 'lastUsed': lastUsed,
      };

  factory Account.fromJson(Map<String, Object?> j) {
    final algorithm = OtpAlgorithm.tryParse(j['algorithm'] as String? ?? 'SHA1');
    final type = OtpType.values.asNameMap()[j['type']];
    if (algorithm == null || type == null) {
      throw FormatException(tr('Loại mã không được hỗ trợ: {0} {1}', 'Unsupported code type: {0} {1}', [j['type'], j['algorithm']]));
    }
    return Account(
      id: j['id'] as String,
      issuer: j['issuer'] as String? ?? '',
      name: j['name'] as String? ?? '',
      secret: base64.decode(j['secret'] as String),
      type: type,
      algorithm: algorithm,
      digits: checkDigits(j['digits'] as int? ?? 6),
      period: checkPeriod(j['period'] as int? ?? 30),
      counter: j['counter'] as int? ?? 0,
      pin: j['pin'] as String? ?? '',
      note: j['note'] as String? ?? '',
      tags: (j['tags'] as List? ?? const []).cast<String>(),
      recovery: [
        for (final r in j['recovery'] as List? ?? const [])
          RecoveryCode((r as Map)['code'] as String, used: r['used'] as bool? ?? false),
      ],
      pinned: j['pinned'] as bool? ?? false,
      hidden: j['hidden'] as bool? ?? false,
      icon: j['icon'] as String?,
      order: j['order'] as int? ?? 0,
      usageCount: j['usageCount'] as int? ?? 0,
      lastUsed: j['lastUsed'] as int? ?? 0,
      updatedAt: j['updatedAt'] as int,
      deletedAt: j['deletedAt'] as int?,
      purged: j['purged'] as bool? ?? false,
    );
  }
}

int checkDigits(int d) =>
    d >= 4 && d <= 10 ? d : throw FormatException(tr('Số chữ số không hợp lệ: {0}', 'Invalid number of digits: {0}', [d]));

int checkPeriod(int p) =>
    p >= 1 && p <= 86400 ? p : throw FormatException(tr('Chu kỳ không hợp lệ: {0}', 'Invalid period: {0}', [p]));
