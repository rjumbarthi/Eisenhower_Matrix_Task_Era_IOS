import 'dart:convert';
import '../l10n/now.dart';

const kMaxRules = 10; // Apple caps concurrent schedules.
const _everyDay = {1, 2, 3, 4, 5, 6, 7};

/// One block rule. A null limit means the rule doesn't use that limit.
/// The JSON shape is also read by Kotlin (blocker/BlockerStore.kt).
class BlockRule {
  final String id;
  final String name;
  final List<String> apps; // package names
  final bool enabled;
  final bool strict;
  final Set<int> days; // schedule weekdays, 1 = Monday
  final int? startMin, endMin; // minutes after midnight
  final int? dailyMinutes;
  final int? reelLimit; // 0 = block reels
  final int createdAt;

  const BlockRule({
    required this.id,
    required this.name,
    required this.apps,
    this.enabled = true,
    this.strict = false,
    this.days = _everyDay,
    this.startMin,
    this.endMin,
    this.dailyMinutes,
    this.reelLimit,
    this.createdAt = 0,
  });

  bool get hasSchedule => startMin != null && endMin != null;

  /// Why this rule can't be saved, or null.
  String? get error {
    if (apps.isEmpty) return trNow("Choose at least one app");
    if (!hasSchedule && dailyMinutes == null && reelLimit == null) return trNow("Add a limit");
    if (hasSchedule) {
      if (days.isEmpty) return trNow("Choose at least one day");
      // An end earlier than the start runs past midnight.
      if ((endMin! - startMin!) % 1440 < 15) return trNow('A schedule needs at least 15 minutes');
    }
    final r = reelLimit;
    if (r != null && r != 0 && (r < 100 || r > 1000)) return trNow("Reel limit is 100 to 1000, or block all");
    return null;
  }

  BlockRule copyWith({String? id, String? name, List<String>? apps, bool? enabled, bool? strict, int? createdAt}) =>
      BlockRule(
        id: id ?? this.id,
        name: name ?? this.name,
        apps: apps ?? this.apps,
        enabled: enabled ?? this.enabled,
        strict: strict ?? this.strict,
        days: days,
        startMin: startMin,
        endMin: endMin,
        dailyMinutes: dailyMinutes,
        reelLimit: reelLimit,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'apps': apps,
        'enabled': enabled,
        'strict': strict,
        'days': days.toList()..sort(),
        'startMin': startMin,
        'endMin': endMin,
        'dailyMinutes': dailyMinutes,
        'reelLimit': reelLimit,
        'createdAt': createdAt,
      };

  factory BlockRule.fromJson(Map<String, dynamic> j) => BlockRule(
        id: j['id'] as String,
        name: j['name'] as String,
        apps: (j['apps'] as List).cast<String>(),
        enabled: j['enabled'] as bool,
        strict: j['strict'] as bool,
        days: (j['days'] as List).cast<int>().toSet(),
        startMin: j['startMin'] as int?,
        endMin: j['endMin'] as int?,
        dailyMinutes: j['dailyMinutes'] as int?,
        reelLimit: j['reelLimit'] as int?,
        createdAt: j['createdAt'] as int,
      );
}

String encodeRules(List<BlockRule> rules) => jsonEncode([for (final r in rules) r.toJson()]);

/// Null means the stored text can't be read: block nothing and tell the user.
List<BlockRule>? decodeRules(String? raw) {
  if (raw == null) return [];
  try {
    return [for (final j in jsonDecode(raw) as List) BlockRule.fromJson(j as Map<String, dynamic>)];
  } catch (_) {
    return null;
  }
}

/// What is actually enforced. Without Pro only the oldest rule runs, with no
/// strict mode or reel limit. Stored rules are never rewritten.
List<BlockRule> effectiveRules(List<BlockRule> rules, bool isPro) {
  if (isPro || rules.isEmpty) return rules;
  final oldest = rules.reduce((a, b) => b.createdAt < a.createdAt ? b : a);
  return [
    for (final r in rules)
      BlockRule(
        id: r.id,
        name: r.name,
        apps: r.apps,
        enabled: r.enabled && r.id == oldest.id && (r.hasSchedule || r.dailyMinutes != null),
        days: r.days,
        startMin: r.startMin,
        endMin: r.endMin,
        dailyMinutes: r.dailyMinutes,
        createdAt: r.createdAt,
      ),
  ];
}

bool canAddRule(List<BlockRule> rules, bool isPro) => rules.length < (isPro ? kMaxRules : 1);

/// Post Mode is refused during Focus lock and while a strict rule blocks [pkg].
bool postModeAllowed(List<BlockRule> rules, String pkg, Set<String> blockingIds, bool focusOn) =>
    !focusOn && !rules.any((r) => r.strict && blockingIds.contains(r.id) && r.apps.contains(pkg));

/// Templates that prefill the rule editor; the user still picks the apps.
final sleepPresets = [
  BlockRule(id: '', name: 'Wind-down', apps: [], startMin: 21 * 60 + 30, endMin: 22 * 60 + 30),
  BlockRule(id: '', name: trNow("Overnight"), apps: [], startMin: 22 * 60 + 30, endMin: 6 * 60 + 30),
  BlockRule(id: '', name: trNow("Morning"), apps: [], startMin: 6 * 60 + 30, endMin: 7 * 60 + 30),
];
