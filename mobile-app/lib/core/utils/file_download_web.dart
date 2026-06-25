import 'dart:convert';
// ignore: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// Web implementation — triggers a real browser download by building a Blob
/// and clicking a hidden anchor. Used for the coordinator's CSV report export.
bool downloadTextFile(String filename, String content, {String mime = 'text/csv'}) {
  final bytes = utf8.encode(content);
  final blob = html.Blob(<dynamic>[bytes], mime);
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..download = filename
    ..style.display = 'none';
  html.document.body!.append(anchor);
  anchor.click();
  anchor.remove();
  html.Url.revokeObjectUrl(url);
  return true;
}
