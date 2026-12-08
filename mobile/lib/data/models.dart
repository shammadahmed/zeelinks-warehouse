class Asset {
  const Asset({
    required this.id,
    required this.assetId,
    required this.category,
    required this.photoUrl,
    required this.createdAt,
    required this.source,
  });
  final int id;
  final String assetId, category, photoUrl, source;
  final DateTime createdAt;
  factory Asset.fromJson(Map<String, dynamic> json) => Asset(
    id: json['id'] as int,
    assetId: json['assetId'] as String,
    category: json['category'] as String,
    photoUrl: json['photoUrl'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    source: json['source'] as String,
  );
}

class CategoryCount {
  const CategoryCount(this.category, this.count);
  final String category;
  final int count;
  factory CategoryCount.fromJson(Map<String, dynamic> json) =>
      CategoryCount(json['category'] as String, json['count'] as int);
}

class AssetPage {
  const AssetPage({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.totalPages,
    required this.totalAssets,
    required this.totalCategories,
    required this.addedToday,
    required this.categories,
  });
  final List<Asset> items;
  final int total,
      page,
      limit,
      totalPages,
      totalAssets,
      totalCategories,
      addedToday;
  final List<CategoryCount> categories;
  factory AssetPage.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] as Map<String, dynamic>;
    return AssetPage(
      items: (json['items'] as List)
          .map((item) => Asset.fromJson(item as Map<String, dynamic>))
          .toList(),
      total: json['total'] as int,
      page: json['page'] as int,
      limit: json['limit'] as int,
      totalPages: json['totalPages'] as int,
      totalAssets: stats['totalAssets'] as int,
      totalCategories: stats['totalCategories'] as int,
      addedToday: stats['addedToday'] as int,
      categories: (json['categories'] as List)
          .map((item) => CategoryCount.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
