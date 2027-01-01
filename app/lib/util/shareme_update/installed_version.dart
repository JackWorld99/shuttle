import 'package:flutter/foundation.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Which version of Shuttle is installed here.
///
/// On Windows the version is read from Shuttle.exe, while the app itself is another file (data\app.so). An update that was cut off
/// once left files of two builds behind (2027-01-01): Settings showed 2335, the UI was still the one before, and Shuttle never
/// repaired that, because it believed it was up to date. So the build the app's code was made with counts as well: if the two
/// differ, the older one is the version, and the update runs again.
class InstalledVersion {
  final String version;
  final int build;

  /// Shuttle.exe and the app's code are of the same build
  final bool complete;

  const InstalledVersion({required this.version, required this.build, required this.complete});

  /// [codeBuild] is 0 if the code doesn't know its build (tests, test builds).
  factory InstalledVersion.of({required String programVersion, required int programBuild, required String codeVersion, required int codeBuild}) {
    if (codeBuild == 0 || codeBuild == programBuild) return InstalledVersion(version: programVersion, build: programBuild, complete: true);
    return codeBuild < programBuild
        ? InstalledVersion(version: codeVersion, build: codeBuild, complete: false)
        : InstalledVersion(version: programVersion, build: programBuild, complete: false);
  }
}

/// `flutter build` hands its --build-name and --build-number to the code under these names.
const _codeVersion = String.fromEnvironment('FLUTTER_BUILD_NAME');
const _codeBuild = int.fromEnvironment('FLUTTER_BUILD_NUMBER');

Future<InstalledVersion> readInstalledVersion() async {
  final info = await PackageInfo.fromPlatform();
  final build = int.tryParse(info.buildNumber) ?? 0;
  // Everywhere else the system installs an app as a whole
  final windows = checkPlatform([TargetPlatform.windows]);
  return InstalledVersion.of(
    programVersion: info.version,
    programBuild: build,
    codeVersion: _codeVersion,
    codeBuild: windows ? _codeBuild : 0,
  );
}
