import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

// Real installed version (pubspec `version:` name, e.g. "v1.0.4"). Empty until loaded.
final appVersionProvider = FutureProvider<String>(
    (ref) async => 'v${(await PackageInfo.fromPlatform()).version}');
