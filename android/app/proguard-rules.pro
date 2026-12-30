# Règles de réduction (R8) propres à CORABEILLE.
# flutter_callkit_incoming garde une classe d'avatar écrite pour l'ancienne bibliothèque d'images Coil 1
# (coil.bitmap, coil.size) qu'il ne charge jamais ; depuis l'ajout du module Didit (0.142.0), Coil 2 est
# présent et R8 signale ces anciennes classes comme absentes. Elles ne sont pas utilisées : avertissement coupé.
-dontwarn coil.bitmap.**
-dontwarn coil.size.**
-dontwarn coil.transform.**
