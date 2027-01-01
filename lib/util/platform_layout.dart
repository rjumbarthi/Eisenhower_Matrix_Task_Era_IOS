import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart' show BuildContext, View;

enum KaalPlatform { mobile, desktop, web }

KaalPlatform currentPlatform() {
  if (kIsWeb) return KaalPlatform.web;
  if (Platform.isAndroid || Platform.isIOS) return KaalPlatform.mobile;
  if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) return KaalPlatform.desktop;
  return KaalPlatform.mobile;
}

bool get isDesktop => currentPlatform() == KaalPlatform.desktop;
bool get isMobile  => currentPlatform() == KaalPlatform.mobile;
bool get isWeb     => kIsWeb;

/// A desktop window wide enough for a sidebar instead of the phone's bottom
/// bar. Read from the window itself: the screens beside the sidebar are told
/// they are narrower than it.
bool isWideDesktop(BuildContext context) {
  if (!isDesktop) return false;
  final view = View.of(context);
  return view.physicalSize.width / view.devicePixelRatio >= 720;
}

/// True where flutter_web_auth_2 catches the OAuth redirect with a loopback
/// `http://localhost` server (Windows, Linux). macOS uses
/// ASWebAuthenticationSession like iOS, which needs the custom app scheme.
bool get usesLoopbackOAuth =>
    !kIsWeb && (Platform.isWindows || Platform.isLinux);

/// True when the app should render as a centered phone-width column over the
/// wallpaper (desktop windows and web browsers) rather than edge-to-edge as on
/// a real phone. On a narrow browser the width cap is a no-op, so it stays
/// full-width on mobile-sized viewports.
bool get isCenteredLayout => isDesktop || isWeb;
