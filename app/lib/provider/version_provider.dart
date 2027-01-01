import 'package:localsend_app/util/shareme_update/installed_version.dart';
import 'package:refena_flutter/refena_flutter.dart';

class VersionData {
  final String version;
  final String buildNumber;
  final String combinedString;

  VersionData({
    required this.version,
    required this.buildNumber,
  }) : combinedString = '$version ($buildNumber)';
}

final versionProvider = FutureProvider((ref) async {
  final installed = await readInstalledVersion(); // Shuttle: upstream takes PackageInfo's
  return VersionData(
    version: installed.version,
    buildNumber: '${installed.build}',
  );
}, debugLabel: 'VersionProvider');
