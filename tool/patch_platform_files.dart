// Adds what the app needs to the platform files that `flutter create .` generates (they are not
// in this repo): internet + location permissions on Android, the location and camera reasons on iOS.
// (Android needs no camera permission: the photo is taken by the phone's camera app.)
// Safe to run again -- it only adds what is missing.
//
//     dart run tool/patch_platform_files.dart
import 'dart:io';

const _androidPermissions = [
  'android.permission.INTERNET',
  'android.permission.ACCESS_FINE_LOCATION',
  'android.permission.ACCESS_COARSE_LOCATION',
];

const _iosReasons = {
  'NSLocationWhenInUseUsageDescription': 'SFA uses your location to check you are at the customer when you start a '
      'call, and to show you on the route map.',
  'NSCameraUsageDescription': 'SFA takes a photo of the outlet when you start a call.',
};

void main() {
  var changed = false;
  final manifest = File('android/app/src/main/AndroidManifest.xml');
  if (!manifest.existsSync()) {
    stderr.writeln('android/app/src/main/AndroidManifest.xml not found -- run `flutter create .` first.');
  } else {
    var xml = manifest.readAsStringSync();
    final missing = _androidPermissions.where((p) => !xml.contains('"$p"')).toList();
    if (missing.isNotEmpty) {
      final lines = missing.map((p) => '    <uses-permission android:name="$p" />\n').join();
      final at = xml.indexOf('<application');
      if (at < 0) {
        stderr.writeln('No <application> tag in AndroidManifest.xml; add these by hand:\n$lines');
      } else {
        xml = xml.replaceRange(at, at, '${lines.trimLeft()}\n    ');
        manifest.writeAsStringSync(xml);
        changed = true;
        stdout.writeln('AndroidManifest.xml: added ${missing.join(', ')}');
      }
    } else {
      stdout.writeln('AndroidManifest.xml: permissions already there');
    }
  }

  final plist = File('ios/Runner/Info.plist');
  if (plist.existsSync()) {
    var text = plist.readAsStringSync();
    for (final entry in _iosReasons.entries) {
      if (text.contains(entry.key)) {
        stdout.writeln('Info.plist: ${entry.key} already there');
        continue;
      }
      final at = text.lastIndexOf('</dict>');
      if (at < 0) break;
      text = text.replaceRange(at, at, '\t<key>${entry.key}</key>\n\t<string>${entry.value}</string>\n');
      changed = true;
      stdout.writeln('Info.plist: added ${entry.key}');
    }
    plist.writeAsStringSync(text);
  }
  if (changed) stdout.writeln('Done. Rebuild the app (flutter run) for the changes to take effect.');
}
