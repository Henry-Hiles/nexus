import "package:flutter/widgets.dart";

class const Suggestion({
  required final String title,
  final String? subtitle,
  final Widget? leading,
  required final VoidCallback onSelect,
});
