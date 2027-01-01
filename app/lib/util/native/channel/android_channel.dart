import 'package:dart_mappable/dart_mappable.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

part 'android_channel.mapper.dart';

const _methodChannel = MethodChannel('org.localsend.localsend_app/localsend');
final _logger = Logger('AndroidSaf');

/// From Android 10 and above, we need to use the Storage Access Framework (SAF) to access files due to the scoped storage.
/// SAF itself is available from Android 4.4 (API level 19).
/// We implemented our own algorithm to build encode and decode content URIs.
/// Older versions might also work but the encoded content URI is not guaranteed to work with our algorithm.
const contentUriMinSdk = 27;

Future<PickDirectoryResult?> pickDirectoryAndroid() async {
  final result = await _methodChannel.invokeMethod<Map>('pickDirectory');
  if (result == null) {
    return null;
  }

  return PickDirectoryResultMapper.fromJson({
    'directoryUri': result['directoryUri'],
    'files': (result['files'] as List).map((e) => FileInfoMapper.fromJson((e as Map).cast<String, dynamic>())).toList(),
  });
}

Future<String?> pickDirectoryPathAndroid() async {
  final result = await _methodChannel.invokeMethod<String>('pickDirectoryPath');
  return result;
}

Future<List<FileInfo>?> pickFilesAndroid() async {
  final result = await _methodChannel.invokeMethod<List>('pickFiles');
  if (result == null) {
    return null;
  }

  return result.map((e) => FileInfoMapper.fromJson((e as Map).cast<String, dynamic>())).toList();
}

/// Returns the global "Download" directory, e.g. /storage/emulated/0/Download.
Future<String?> getDownloadsDirectoryAndroid() async {
  try {
    return await _methodChannel.invokeMethod<String>('getDownloadsDirectory');
  } catch (e) {
    _logger.warning('Could not get downloads directory', e);
    return null;
  }
}

Future<bool> getSystemAnimationsStatusAndroid() async {
  return await _methodChannel.invokeMethod('isAnimationsEnabled') ?? true;
}

/// Requests the "Nearby devices" permission gating local network access on Android 17+.
/// Returns true when granted or when running on an older Android version.
Future<bool> requestLocalNetworkPermissionAndroid() async {
  try {
    return await _methodChannel.invokeMethod<bool>('requestLocalNetworkPermission') ?? false;
  } catch (e) {
    _logger.warning('Could not request local network permission', e);
    return false;
  }
}

Future<void> openContentUri({
  required String uri,
}) async {
  _logger.info('Opening content URI: $uri');
  await _methodChannel.invokeMethod('openContentUri', {
    'uri': uri,
  });
}

/// Tells MainActivity that the Dart side is now subscribed to the share_handler media stream,
/// so share intents that were held back during app start can be replayed.
Future<void> flushPendingShareIntentsAndroid() async {
  try {
    await _methodChannel.invokeMethod('shareIntentReady');
  } catch (e) {
    _logger.warning('Could not flush pending share intents', e);
  }
}

/// Shuttle: the small picture Android keeps of a photo or video of the gallery (an encoded image). Null where there is none, and before
/// Android 10.
Future<Uint8List?> getSystemThumbnailAndroid({required String id, required bool isVideo}) async {
  return await _methodChannel.invokeMethod<Uint8List>('getSystemThumbnail', {'id': id, 'isVideo': isVideo});
}

/// Shuttle: the upper end of a very tall photo of the gallery (an encoded image), at least [width] pixels wide and of the shape [ratio]
/// (width by height). Null where the system can't read a part of it.
Future<Uint8List?> getPictureTopAndroid({required String id, required int width, required double ratio}) async {
  return await _methodChannel.invokeMethod<Uint8List>('getPictureTop', {'id': id, 'width': width, 'ratio': ratio});
}

/// Shuttle: with [uri], this very photo or video in it (the gallery as a whole if it was deleted since).
Future<void> openGallery({String? uri}) async {
  _logger.info('Opening gallery');
  await _methodChannel.invokeMethod('openGallery', {'uri': uri});
}

// Shuttle: the "Background receiving" group on the settings page

/// Shuttle: the action the native side recorded when the app was opened from the "send clipboard" quick settings tile (cleared once
/// read). Null if there is none.
Future<String?> takePendingActionAndroid() async {
  return await _methodChannel.invokeMethod<String>('takePendingAction');
}

/// Shuttle: when the tile is tapped while the app is already in the foreground, Android 10+ delivers the new intent without pausing
/// and resuming, so Dart never gets onResume; the native side therefore calls `onPendingAction` to tell us to fetch it. Pass null to
/// stop listening.
void listenPendingActionAndroid(void Function()? onPendingAction) {
  _methodChannel.setMethodCallHandler(
    onPendingAction == null
        ? null
        : (call) async {
            if (call.method == 'onPendingAction') onPendingAction();
          },
  );
}

/// Shuttle: a recognizable device name (name the owner gave the phone → marketing model name → model code), see
/// MainActivity.friendlyDeviceName.
Future<String?> getFriendlyDeviceNameAndroid() async {
  return _methodChannel.invokeMethod<String>('getFriendlyDeviceName');
}

Future<bool> isXiaomiAndroid() async {
  return await _methodChannel.invokeMethod<bool>('isXiaomi') ?? false;
}

/// Opens Xiaomi's "Autostart" settings, falling back to the system "App info" page. Returns miui / appDetails / none.
Future<String> openAutostartSettingsAndroid() async {
  return await _methodChannel.invokeMethod<String>('openAutostartSettings') ?? 'none';
}

/// Requests exemption from battery optimization, preferring the standard system allow / deny dialog (bypassing Xiaomi's chooser).
/// Returns android / other / appDetails / none.
Future<String> requestIgnoreBatteryOptimizationsAndroid() async {
  return await _methodChannel.invokeMethod<String>('requestIgnoreBatteryOptimizations') ?? 'none';
}

/// Opens Xiaomi's "Battery saver" settings, falling back to the system "App info" page. Returns miui / appDetails / none.
Future<String> openBatterySaverSettingsAndroid() async {
  return await _methodChannel.invokeMethod<String>('openBatterySaverSettings') ?? 'none';
}

@MappableClass()
class PickDirectoryResult with PickDirectoryResultMappable {
  final String directoryUri;
  final List<FileInfo> files;

  PickDirectoryResult({
    required this.directoryUri,
    required this.files,
  });
}

@MappableClass()
class FileInfo with FileInfoMappable {
  final String name;
  final int size;
  final String uri;

  /// RFC 3339 in UTC. Null when the document provider does not know it.
  final String? lastModified;

  FileInfo({
    required this.name,
    required this.size,
    required this.uri,
    required this.lastModified,
  });
}
