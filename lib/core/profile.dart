// Accueil selon le profil (propriétaire, 08/12/2026 : « que le système reconnaisse le profil et
// ouvre directement son interface adaptée, comme sur le site et l'application web »).
// Même règle que homeFor (src/lib/spaces.jsx du site) :
//   administration et responsables → espace de l'équipe ; livreur → espace livreur ;
//   producteur → espace producteur ; technicien terrain → espace terrain ; membre → le Fil.
import '../models.dart';

/// Rôles de l'équipe interne (INTERNAL_ROLES du site, src/lib/roleConfig.js).
const kStaffRoles = {
  'admin',
  'operations_manager',
  'academic_manager',
  'commercial_manager',
  'shop_manager',
  'trainer',
  'marketing_manager',
  'accountant',
};

/// Page d'arrivée de la personne connectée.
String homeRouteFor(Me me) => homeRouteForRole(me.role);

String homeRouteForRole(String role) {
  if (kStaffRoles.contains(role)) return '/equipe';
  if (role == 'courier') return '/livreur';
  if (role == 'producer') return '/producteur';
  if (role == 'field_technician') return '/terrain';
  return '/fil';
}

/// Pages où une connexion peut se faire sans interrompre un achat ou une démarche en cours :
/// seulement là, l'application emmène la personne dans son espace dès qu'elle se connecte.
const kLandingFrom = {'/fil', '/moi'};
