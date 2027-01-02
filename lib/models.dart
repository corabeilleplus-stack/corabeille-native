// Données renvoyées par l'API de l'application (contrat : docs/api/APPLICATION-NATIVE.md du site).
String _s(dynamic v) => v == null ? '' : '$v';
String? _o(dynamic v) => v == null || '$v'.isEmpty ? null : '$v';
int? _i(dynamic v) => v is num ? v.round() : int.tryParse('${v ?? ''}');
List<Map<String, dynamic>> _list(dynamic v) => [
  for (final x in (v as List? ?? const []))
    if (x is Map<String, dynamic>) x,
];

/// Type de contenu, tel que l'API le nomme dans ses adresses.
enum ContentType { produits, formations, evenements, articles }

/// Élément de liste commun (produit, formation, évènement, article).
class Item {
  Item({
    required this.type,
    required this.id,
    required this.title,
    this.summary = '',
    this.image,
    this.priceXof,
    this.comparePriceXof,
    this.inStock = true,
    this.category,
    this.startsAt,
    this.place,
    this.meta,
    this.raw = const {},
  });

  final ContentType type;
  final String id;
  final String title;
  final String summary;
  final String? image;
  final int? priceXof;
  final int? comparePriceXof;
  final bool inStock;
  final String? category;
  final DateTime? startsAt;
  final String? place;
  final String? meta;
  final Map<String, dynamic> raw;

  factory Item.fromJson(ContentType t, Map<String, dynamic> j) {
    switch (t) {
      case ContentType.produits:
        return Item(
          type: t,
          id: _s(j['id']),
          title: _s(j['name']),
          summary: _s(j['description']),
          image: _o(j['image']),
          priceXof: _i(j['price_xof']),
          comparePriceXof: _i(j['compare_price_xof']),
          inStock: j['in_stock'] != false,
          category: _o(j['category']),
          meta: _o(j['delivery']),
          raw: j,
        );
      case ContentType.formations:
        return Item(
          type: t,
          id: _s(j['id']),
          title: _s(j['title']),
          summary: _s(j['summary']),
          image: _o(j['image']),
          priceXof: _i(j['price_xof']),
          meta: _o(j['level']),
          raw: j,
        );
      case ContentType.evenements:
        return Item(
          type: t,
          id: _s(j['id']),
          title: _s(j['title']),
          summary: _s(j['summary']),
          image: _o(j['image']),
          startsAt: DateTime.tryParse(_s(j['starts_at'])),
          place: _o(j['place']),
          meta: _o(j['type']),
          raw: j,
        );
      case ContentType.articles:
        return Item(
          type: t,
          id: _s(j['id']),
          title: _s(j['title']),
          summary: _s(j['excerpt']),
          image: _o(j['image']),
          category: _o(j['category']),
          meta: _o(j['author']),
          raw: j,
        );
    }
  }

  /// Texte long de la fiche (description complète, contenu d'article).
  String get body => _s(raw['content'] ?? raw['description'] ?? summary);
  List<String> get images => [
    for (final x in (raw['images'] as List? ?? const []))
      if (x is String) x,
    if ((raw['images'] as List? ?? const []).isEmpty && image != null) image!,
  ];
  List<Item> get variants => [
    for (final v in _list(raw['variants']))
      Item.fromJson(ContentType.produits, v),
  ];
}

class Company {
  Company({
    required this.phone,
    required this.phoneLabel,
    required this.email,
    required this.whatsapp,
  });
  final String phone;
  final String phoneLabel;
  final String email;
  final String whatsapp;
  factory Company.fromJson(Map<String, dynamic>? j) => Company(
    phone: _s(j?['phone']),
    phoneLabel: _s(j?['phone_label']),
    email: _s(j?['email']),
    whatsapp: _s(j?['whatsapp']),
  );
}

/// Annonce du Fil (la même que sur le Fil du site), servie par la vitrine.
class Announcement {
  Announcement({required this.id, required this.title, this.body, this.imageUrl, this.linkPath, this.linkLabel, this.pinned = false});
  final String id;
  final String title;
  final String? body;
  final String? imageUrl;
  final String? linkPath;
  final String? linkLabel;
  final bool pinned;

  factory Announcement.fromJson(Map<String, dynamic> j) => Announcement(
        id: '${j['id']}',
        title: '${j['title'] ?? ''}',
        body: j['body'] as String?,
        imageUrl: (j['image_url'] as String?)?.startsWith('https://') == true ? j['image_url'] as String : null,
        linkPath: j['link_path'] as String?,
        linkLabel: j['link_label'] as String?,
        pinned: j['pinned'] == true,
      );
}

class Showcase {
  Showcase({
    this.announcements = const [],
    required this.company,
    required this.products,
    required this.formations,
    required this.events,
    required this.posts,
  });
  final List<Announcement> announcements;
  final Company company;
  final List<Item> products;
  final List<Item> formations;
  final List<Item> events;
  final List<Item> posts;

  bool get isEmpty =>
      announcements.isEmpty && products.isEmpty && formations.isEmpty && events.isEmpty && posts.isEmpty;

  factory Showcase.fromJson(Map<String, dynamic> j) => Showcase(
    announcements: [for (final x in _list(j['announcements'])) Announcement.fromJson(x)],
    company: Company.fromJson(j['company'] as Map<String, dynamic>?),
    products: [
      for (final x in _list(j['products']))
        Item.fromJson(ContentType.produits, x),
    ],
    formations: [
      for (final x in _list(j['formations']))
        Item.fromJson(ContentType.formations, x),
    ],
    events: [
      for (final x in _list(j['events']))
        Item.fromJson(ContentType.evenements, x),
    ],
    posts: [
      for (final x in _list(j['posts'])) Item.fromJson(ContentType.articles, x),
    ],
  );
}

class Page<T> {
  Page({required this.items, this.nextPage});
  final List<T> items;
  final int? nextPage;
}

/// Compte de la personne connectée (`GET /api/app/v1/moi`).
class Me {
  /// Compte client (commandes, abonnements, parrainage).
  bool get isMember => role == 'member';
  bool get isAdmin => role == 'admin';

  Me({
    required this.id,
    this.fullName,
    this.city,
    this.district,
    this.phone,
    this.phoneVerified = false,
    this.email,
    this.complete,
    this.missing = const [],
    this.role = 'member',
    this.spaces = const ['membre'],
    this.displayPrefs,
    this.avatar,
    this.cover,
  });

  /// Photo de profil et photo de couverture (adresses signées de notre stockage), ou null.
  final String? avatar;
  final String? cover;

  /// Réglages d'affichage du compte (mêmes que le site), ou null.
  final Object? displayPrefs;
  final String id;
  final String? fullName;
  final String? city;
  final String? district;
  final String? phone;
  final bool phoneVerified;
  final String? email;
  final bool? complete;
  final List<String> missing;
  final String role;
  final List<String> spaces;

  factory Me.fromJson(Map<String, dynamic> j) {
    final acc = j['account'] as Map<String, dynamic>? ?? const {};
    return Me(
      id: _s(j['id']),
      fullName: _o(j['full_name']),
      city: _o(j['city']),
      district: _o(j['district']),
      phone: _o(j['phone']),
      phoneVerified: j['phone_verified'] == true,
      email: _o(j['email']),
      complete: acc['complete'] is bool ? acc['complete'] as bool : null,
      missing: [for (final m in (acc['missing'] as List? ?? const [])) '$m'],
      role: _o(j['role']) ?? 'member',
      spaces: [
        for (final s in (j['spaces'] as List? ?? const ['membre'])) '$s',
      ],
      displayPrefs: j['display_prefs'],
      avatar: _o(j['avatar']),
      cover: _o(j['cover']),
    );
  }
}

class OrderSummary {
  OrderSummary({
    required this.id,
    required this.number,
    required this.status,
    required this.totalXof,
    required this.paid,
    this.createdAt,
    this.lines = const [],
  });
  final String id;
  final String number;
  final String status;
  final int totalXof;
  final bool paid;
  final DateTime? createdAt;
  final List<String> lines;

  factory OrderSummary.fromJson(Map<String, dynamic> j) => OrderSummary(
    id: _s(j['id']),
    number: _s(j['order_number'] ?? j['id']),
    status: _s(j['status']),
    totalXof: _i(j['total_xof']) ?? 0,
    paid: j['payment_verified'] == true,
    createdAt: DateTime.tryParse(_s(j['created_at'])),
    lines: [
      for (final l in _list(j['items'])) '${l['quantity']} × ${l['name']}',
    ],
  );
}

class OrderLine {
  OrderLine({
    required this.name,
    required this.quantity,
    required this.totalXof,
  });
  final String name;
  final int quantity;
  final int totalXof;
}

class OrderDetail {
  OrderDetail({
    required this.lines,
    required this.steps,
    required this.canCancel,
  });
  final List<OrderLine> lines;
  final List<(String, DateTime?)> steps;
  final bool canCancel;

  factory OrderDetail.fromJson(Map<String, dynamic> j) => OrderDetail(
    lines: [
      for (final l in _list(j['items']))
        OrderLine(
          name: _s(l['name']),
          quantity: _i(l['quantity']) ?? 0,
          totalXof: _i(l['line_total_xof']) ?? 0,
        ),
    ],
    steps: [
      for (final s in _list(j['steps']))
        (_s(s['status']), DateTime.tryParse(_s(s['at']))),
    ],
    canCancel: (j['cancel'] as Map?)?['allowed'] == true,
  );
}
