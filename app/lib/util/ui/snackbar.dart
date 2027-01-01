import 'package:flutter/material.dart';
import 'package:localsend_app/widget/shareme/notice.dart';

extension SnackbarExt on BuildContext {
  void showSnackBar(String text) => showNotice(this, text);
}
