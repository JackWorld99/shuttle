import 'package:flutter/widgets.dart';
import 'package:localsend_app/util/native/platform_check.dart';

/// In logical pixels: at 125% display scaling a 900 pixels wide window is only 720 wide
const shareMeDesktopMinWidth = 720.0;

/// A PC window with enough room for dialogs; a narrower one has the phone's sheets
bool useDesktopLayout(BuildContext context) {
  return checkPlatformIsDesktop() && MediaQuery.sizeOf(context).width >= shareMeDesktopMinWidth;
}
