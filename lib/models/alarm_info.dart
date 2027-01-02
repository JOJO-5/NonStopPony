enum RepeatType {
  once,
  daily,
  weekdays,
  weekends,
  singleRest,
  doubleRest,
  custom,
}

enum AlarmTaskType {
  none,
  math,
  sequence,
}

/// Represents a selectable ringtone with a display title, system URI, and type.
class RingtoneInfo {
  final String title;
  final String uri;
  final String type; // 'default', 'alarm', 'notification', 'ringtone', 'custom'

  const RingtoneInfo({required this.title, required this.uri, this.type = 'alarm'});

  /// The built-in default alarm sound.
  static const defaultRingtone = RingtoneInfo(title: '默认', uri: 'default', type: 'default');

  factory RingtoneInfo.fromMap(Map<dynamic, dynamic> map) {
    return RingtoneInfo(
      title: map['title'] as String? ?? '未知',
      uri: map['uri'] as String? ?? 'default',
      type: map['type'] as String? ?? 'alarm',
    );
  }

  Map<String, String> toMap() => {'title': title, 'uri': uri, 'type': type};
}

/// Bounds-safe enum deserialization from an integer index.
/// Returns [fallback] if [index] is null or out of range.
T _safeEnum<T>(List<T> values, int? index, T fallback) {
  if (index == null || index < 0 || index >= values.length) return fallback;
  return values[index];
}
class AlarmInfo {
  final int? id;
  final int hour;
  final int minute;
  final RepeatType repeatType;
  final List<int> weekdays;
  final String? label;
  final bool vibrate;
  final int snoozeMinutes;
  final bool isEnabled;
  final String ringtone;  // URI string: 'default' for built-in, or content:// / file:// URI
  final String ringtoneTitle;  // Display name for the ringtone

  /// Separate wake-up time for Saturday (only used when [repeatType] is
  /// [RepeatType.singleRest] and week type resolves to single-rest).
  /// Defaults to same as [hour]/[minute] when not set.
  final int saturdayHour;
  final int saturdayMinute;

  final AlarmTaskType taskType;

  /// Read from the existing storage timestamp. Only save/edit/toggle writes it.
  final int? updatedAtMillis;

  AlarmInfo.create({
    this.id,
    required this.hour,
    required this.minute,
    this.repeatType = RepeatType.once,
    List<int>? weekdays,
    this.label,
    this.vibrate = true,
    this.snoozeMinutes = 5,
    this.isEnabled = true,
    this.ringtone = 'default',
    this.ringtoneTitle = '默认',
    int? saturdayHour,
    int? saturdayMinute,
    this.taskType = AlarmTaskType.none,
    this.updatedAtMillis,
  })  : weekdays = weekdays ?? [],
        saturdayHour = saturdayHour ?? hour,
        saturdayMinute = saturdayMinute ?? minute;

  AlarmInfo({
    this.id,
    required this.hour,
    required this.minute,
    required this.repeatType,
    required this.weekdays,
    this.label,
    required this.vibrate,
    required this.snoozeMinutes,
    required this.isEnabled,
    this.ringtone = 'default',
    this.ringtoneTitle = '默认',
    int? saturdayHour,
    int? saturdayMinute,
    this.taskType = AlarmTaskType.none,
    this.updatedAtMillis,
  })  : saturdayHour = saturdayHour ?? hour,
        saturdayMinute = saturdayMinute ?? minute;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'hour': hour,
      'minute': minute,
      'repeatType': repeatType.index,
      'weekdays': weekdays.join(','),
      'label': label,
      'vibrate': vibrate ? 1 : 0,
      'snoozeMinutes': snoozeMinutes,
      'isEnabled': isEnabled ? 1 : 0,
      'ringtone': ringtone,
      'ringtoneTitle': ringtoneTitle,
      'saturdayHour': saturdayHour,
      'saturdayMinute': saturdayMinute,
      'taskType': taskType.index,
    };
  }

  factory AlarmInfo.fromMap(Map<String, dynamic> map) {
    final weekdaysStr = map['weekdays'] as String? ?? '';
    final weekdays = weekdaysStr.isEmpty
        ? <int>[]
        : weekdaysStr
            .split(',')
            .where((s) => int.tryParse(s) != null)
            .map((s) => int.parse(s))
            .toList();

    return AlarmInfo(
      id: map['id'] as int?,
      updatedAtMillis: map['updatedAt'] as int?,
      hour: map['hour'] as int,
      minute: map['minute'] as int,
      repeatType: _safeEnum(RepeatType.values, map['repeatType'] as int?, RepeatType.once),
      weekdays: weekdays,
      label: map['label'] as String?,
      vibrate: (map['vibrate'] as int) == 1,
      snoozeMinutes: map['snoozeMinutes'] as int,
      isEnabled: (map['isEnabled'] as int) == 1,
      ringtone: map['ringtone'] as String? ?? 'default',
      ringtoneTitle: map['ringtoneTitle'] as String? ?? '默认',
      saturdayHour: map['saturdayHour'] as int? ?? (map['hour'] as int),
      saturdayMinute: map['saturdayMinute'] as int? ?? (map['minute'] as int),
      taskType: _safeEnum(AlarmTaskType.values, map['taskType'] as int?, AlarmTaskType.none),
    );
  }

  AlarmInfo copyWith({
    int? id,
    int? hour,
    int? minute,
    RepeatType? repeatType,
    List<int>? weekdays,
    String? label,
    bool clearLabel = false,
    bool? vibrate,
    int? snoozeMinutes,
    bool? isEnabled,
    String? ringtone,
    String? ringtoneTitle,
    int? saturdayHour,
    int? saturdayMinute,
    AlarmTaskType? taskType,
  }) {
    return AlarmInfo(
      id: id ?? this.id,
      updatedAtMillis: updatedAtMillis,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      repeatType: repeatType ?? this.repeatType,
      weekdays: weekdays ?? List<int>.from(this.weekdays),
      label: clearLabel ? null : (label ?? this.label),
      vibrate: vibrate ?? this.vibrate,
      snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
      isEnabled: isEnabled ?? this.isEnabled,
      ringtone: ringtone ?? this.ringtone,
      ringtoneTitle: ringtoneTitle ?? this.ringtoneTitle,
      saturdayHour: saturdayHour ?? this.saturdayHour,
      saturdayMinute: saturdayMinute ?? this.saturdayMinute,
      taskType: taskType ?? this.taskType,
    );
  }
}