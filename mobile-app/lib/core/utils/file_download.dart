// Cross-platform text-file download.
//
// On web this triggers a real browser download (Blob + anchor). On other
// platforms it's a no-op returning false, since the app ships no native
// file/share package — callers should keep the in-app copyable preview as the
// fallback there.
export 'file_download_stub.dart'
    if (dart.library.html) 'file_download_web.dart';
