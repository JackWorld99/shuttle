import 'dart:convert';
import 'dart:io';

/// PC: how often a build has already been installed by itself, kept in a file next to the downloaded update.
///
/// Shuttle closes and opens again each time. If it never works out on a PC (say, some program always holds on to one of the
/// files), that must not go on every 5 minutes: after two attempts in a row there is one a day.
class QuietInstalls {
  static const fileName = 'quiet-installs.json';

  final int build;
  final int count;
  final DateTime last;

  const QuietInstalls({required this.build, required this.count, required this.last});

  /// null: none yet
  static QuietInstalls? read(Directory folder) {
    try {
      final json = jsonDecode(File('${folder.path}${Platform.pathSeparator}$fileName').readAsStringSync()) as Map<String, dynamic>;
      return QuietInstalls(build: json['build'] as int, count: json['count'] as int, last: DateTime.parse(json['last'] as String));
    } catch (_) {
      return null;
    }
  }

  static bool mayInstall(QuietInstalls? before, {required int build, required DateTime now}) {
    if (before == null || before.build != build || before.count < 2) return true;
    return now.difference(before.last).abs() >= const Duration(days: 1);
  }

  static void add(Directory folder, {required int build, required DateTime now}) {
    final before = read(folder);
    final count = before != null && before.build == build ? before.count + 1 : 1;
    File('${folder.path}${Platform.pathSeparator}$fileName').writeAsStringSync(
      jsonEncode({'build': build, 'count': count, 'last': now.toIso8601String()}),
      flush: true,
    );
  }
}
