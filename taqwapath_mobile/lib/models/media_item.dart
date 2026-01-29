class MediaItem {
  const MediaItem({
    required this.id,
    required this.album,
    required this.title,
    required this.artist,
    this.artUri,
  });

  final String id;
  final String album;
  final String title;
  final String artist;
  final Uri? artUri;
}
