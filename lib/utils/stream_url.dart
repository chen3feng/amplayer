// Validation and detection helpers for HTTP(S) internet radio URLs.

/// Result of validating user-entered stream URL text.
class StreamUrlValidation {
  final String? url;
  final String? error;

  const StreamUrlValidation._(this.url, this.error);

  bool get isValid => url != null;
}

/// Whether [value] looks like an HTTP(S) stream URL.
///
/// Used to distinguish internet radio entries from local file paths in
/// playlists, history and persisted tracks.
bool isStreamUrl(String value) {
  final raw = value.trim();
  if (raw.isEmpty) return false;
  final uri = Uri.tryParse(raw);
  if (uri == null) return false;
  final scheme = uri.scheme.toLowerCase();
  return (scheme == 'http' || scheme == 'https') && uri.host.isNotEmpty;
}

/// Validates a user-entered stream URL and returns a normalised URL or a
/// user-facing error message.
StreamUrlValidation validateStreamUrl(String input) {
  final raw = input.trim();
  if (raw.isEmpty) {
    return const StreamUrlValidation._(null, 'Enter a stream URL');
  }
  if (RegExp(r'\s').hasMatch(raw)) {
    return const StreamUrlValidation._(null, 'URL must not contain spaces');
  }
  final uri = Uri.tryParse(raw);
  if (uri == null) {
    return const StreamUrlValidation._(null, 'Invalid URL');
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme.isEmpty) {
    return const StreamUrlValidation._(
      null,
      'URL must start with http:// or https://',
    );
  }
  if (scheme != 'http' && scheme != 'https') {
    return const StreamUrlValidation._(
      null,
      'Only http:// and https:// stream URLs are supported',
    );
  }
  if (!uri.hasAuthority || uri.host.isEmpty) {
    return const StreamUrlValidation._(null, 'Invalid URL: missing host');
  }
  return StreamUrlValidation._(uri.toString(), null);
}
