// Lecture des réponses JSON du serveur, en un seul endroit (nettoyage du 10/12/2026 : ces
// petites fonctions étaient recopiées dans une vingtaine d'écrans).

/// Objet JSON, ou objet vide si la valeur n'en est pas un.
Map<String, dynamic> jsonMap(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

/// Liste d'objets JSON (les éléments qui ne sont pas des objets deviennent des objets vides).
List<Map<String, dynamic>> jsonList(dynamic v) => [for (final x in (v as List? ?? const [])) jsonMap(x)];

/// Nombre entier, ou 0.
int asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// Nombre entier arrondi, ou null s'il n'y en a pas.
int? asIntOrNull(dynamic v) => v is num ? v.round() : int.tryParse('${v ?? ''}');
