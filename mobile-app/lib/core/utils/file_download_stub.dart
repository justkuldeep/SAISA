/// Non-web fallback. The app currently ships no native file/share package,
/// so on mobile we can't write the CSV to disk — callers should keep the
/// in-app preview (copyable) as the fallback. Returns false so the UI can
/// tell the user download isn't available on this platform.
bool downloadTextFile(String filename, String content, {String mime = 'text/plain'}) {
  return false;
}
