extension EscapeLinkText on String {
  /// Escapes this for use as the text of a markdown link.
  String get escapedLinkText =>
      replaceAllMapped(RegExp(r"[\\\[\]]"), (match) => "\\${match[0]}");

  String get unescapedLinkText =>
      replaceAllMapped(RegExp(r"\\([\\\[\]])"), (match) => match[1]!);
}
