// Lecture d'une pièce envoyée (photo ou PDF) par un lien court du serveur : la photo s'ouvre dans
// l'application, le PDF dans le lecteur de l'appareil.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

bool isPdfUrl(String url) => Uri.tryParse(url)?.path.toLowerCase().endsWith('.pdf') ?? false;

Future<void> openDoc(BuildContext context, String url) async {
  if (!url.startsWith('https://')) return;
  if (isPdfUrl(url)) {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      child: InteractiveViewer(
        child: Image.network(url, errorBuilder: (_, _, _) => const Padding(padding: EdgeInsets.all(32), child: Icon(Icons.broken_image_outlined))),
      ),
    ),
  );
}
