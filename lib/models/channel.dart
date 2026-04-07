// 频道模型
class Channel {
  final int? id;
  final String name; // 频道名称
  final String logo; // 频道标志 URL
  final String url; // 播放地址
  final String group; // 分组名称
  final bool isFavorite; // 是否收藏
  final bool isAvailable; // 是否可用状态

  Channel({
    this.id,
    required this.name,
    this.logo = '',
    required this.url,
    this.group = 'Default',
    this.isFavorite = false,
    this.isAvailable = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'logo': logo,
      'url': url,
      'group_name': group,
      'is_favorite': isFavorite ? 1 : 0,
      'is_available': isAvailable ? 1 : 0,
    };
  }

  factory Channel.fromMap(Map<String, dynamic> map) {
    return Channel(
      id: map['id'],
      name: map['name'],
      logo: map['logo'] ?? '',
      url: map['url'],
      group: map['group_name'] ?? 'Default',
      isFavorite: (map['is_favorite'] ?? 0) == 1,
      isAvailable: (map['is_available'] ?? 1) == 1,
    );
  }

  Channel copyWith({
    int? id,
    String? name,
    String? logo,
    String? url,
    String? group,
    bool? isFavorite,
    bool? isAvailable,
  }) {
    return Channel(
      id: id ?? this.id,
      name: name ?? this.name,
      logo: logo ?? this.logo,
      url: url ?? this.url,
      group: group ?? this.group,
      isFavorite: isFavorite ?? this.isFavorite,
      isAvailable: isAvailable ?? this.isAvailable,
    );
  }
}

// M3U 源模型
class M3uSource {
  final int? id;
  final String name;
  final String url;
  final DateTime? lastUpdate;

  M3uSource({
    this.id,
    required this.name,
    required this.url,
    this.lastUpdate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'url': url,
      'last_update': lastUpdate?.toIso8601String(),
    };
  }

  factory M3uSource.fromMap(Map<String, dynamic> map) {
    return M3uSource(
      id: map['id'],
      name: map['name'],
      url: map['url'],
      lastUpdate: map['last_update'] != null 
          ? DateTime.parse(map['last_update']) 
          : null,
    );
  }
}
