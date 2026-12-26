import 'instagram.dart';

/// For a version without downloads. Nothing is fetched from Instagram then: the person adds the video, which
/// needs no permission from Meta. Build it with --dart-define=OWN_VIDEOS_ONLY=true
const ownVideosOnly = bool.fromEnvironment('OWN_VIDEOS_ONLY');

enum Site {
  instagram('Instagram'),
  youtube('YouTube'),
  tiktok('TikTok'),
  facebook('Facebook');

  const Site(this.label);

  final String label;

  /// Whether the app gets the video by itself. For the others the person brings it.
  bool get fetchable => this == youtube || (this == instagram && !ownVideosOnly);

  /// What to do where the app may not fetch the video itself.
  String get howToBringVideo => switch (this) {
    instagram =>
      'In Instagram, tap Share, then Download, or make a screen recording. Then choose that '
          'video below.',
    tiktok => 'In TikTok, tap Share, then Save video. Then choose that video below.',
    youtube || facebook => 'Make a screen recording of it. Then choose that video below.',
  };
}

typedef Link = ({Site site, String code, Uri address});

final _youtube = RegExp(
  r'https?://(?:www\.|m\.)?(?:youtube\.com/(?:watch\?(?:[^\s#]*&)?v=|shorts/|live/)|youtu\.be/)'
  r'([\w-]{11})(?![\w-])',
);
final _tiktok = RegExp(r'https?://(?:www\.|m\.|vm\.|vt\.)?tiktok\.com/[^\s?#]+');
final _facebook = RegExp(
  r'https?://(?:(?:www\.|m\.|web\.)?facebook\.com/(?:reel/|share/[rv]/|[\w.]+/videos/|watch/?\?v=)'
  r'|fb\.watch/)[\w-]+',
);

/// The first video link in shared text, with tracking removed, or null.
Link? findLink(String text) {
  if (Instagram.find(text) case (:final code, :final address)) {
    return (site: Site.instagram, code: code, address: address);
  }
  if (_youtube.firstMatch(text)?[1] case final id?) {
    // Shorts are ordinary videos, and Gemini's pages only show this form.
    final address = Uri.https('www.youtube.com', '/watch', {'v': id});
    return (site: Site.youtube, code: 'yt_$id', address: address);
  }
  if (_tiktok.firstMatch(text)?[0] case final link?) return _other(Site.tiktok, 'tt', link);
  if (_facebook.firstMatch(text)?[0] case final link?) return _other(Site.facebook, 'fb', link);
  return null;
}

Link _other(Site site, String short, String link) {
  final address = Uri.parse(link);
  final parts = [
    ...address.pathSegments.where((part) => part.isNotEmpty),
    ?address.queryParameters['v'],
  ];
  final name = parts.isEmpty ? '' : parts.last.replaceAll(RegExp(r'[^\w-]'), '_');
  return (site: site, code: '${short}_$name', address: address.replace(scheme: 'https'));
}
