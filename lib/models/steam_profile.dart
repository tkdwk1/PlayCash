class SteamProfile {
  const SteamProfile({
    required this.steamId,
    required this.personaName,
    this.avatarUrl,
    this.profileUrl,
    this.isPublic = false,
    this.isOnline = false,
    this.currentGame,
    this.currentGameId,
    this.pubgPlaytime2WeeksMin = 0,
    this.pubgPlaytimeForeverMin = 0,
  });

  final String steamId;
  final String personaName;
  final String? avatarUrl;
  final String? profileUrl;
  final bool isPublic;
  final bool isOnline;
  final String? currentGame;
  final String? currentGameId;
  final int pubgPlaytime2WeeksMin;
  final int pubgPlaytimeForeverMin;

  bool get isPlayingPubg => currentGameId == '578080' || (currentGame?.contains('BATTLEGROUNDS') ?? false);

  factory SteamProfile.fromJson(Map<String, dynamic> json) {
    return SteamProfile(
      steamId: (json['steamid'] ?? '').toString(),
      personaName: (json['personaname'] ?? 'Unknown Steam User').toString(),
      avatarUrl: (json['avatarfull'] ?? json['avatarmedium'] ?? json['avatar']) as String?,
      profileUrl: json['profileurl'] as String?,
      isPublic: json['communityvisibilitystate'] == 3,
      isOnline: (json['personastate'] ?? 0) != 0,
      currentGame: json['gameextrainfo'] as String?,
      currentGameId: json['gameid'] as String?,
    );
  }

  SteamProfile copyWithPlaytime({
    int? pubgPlaytime2WeeksMin,
    int? pubgPlaytimeForeverMin,
  }) {
    return SteamProfile(
      steamId: steamId,
      personaName: personaName,
      avatarUrl: avatarUrl,
      profileUrl: profileUrl,
      isPublic: isPublic,
      isOnline: isOnline,
      currentGame: currentGame,
      currentGameId: currentGameId,
      pubgPlaytime2WeeksMin: pubgPlaytime2WeeksMin ?? this.pubgPlaytime2WeeksMin,
      pubgPlaytimeForeverMin: pubgPlaytimeForeverMin ?? this.pubgPlaytimeForeverMin,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'steamId64': steamId,
      'steamPersonaName': personaName,
      'steamAvatarUrl': avatarUrl,
      'isPublic': isPublic,
      'currentGame': currentGame,
      'pubgPlaytime2WeeksMin': pubgPlaytime2WeeksMin,
      'pubgPlaytimeForeverMin': pubgPlaytimeForeverMin,
    };
  }
}
