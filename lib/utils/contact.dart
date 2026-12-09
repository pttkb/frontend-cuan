import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Buka app email ke [email]. Kalau tidak ada app email, alamatnya disalin
/// dan diberi tahu lewat SnackBar (dulu tap diam saja, E17).
Future<void> contactByEmail(
  BuildContext context,
  String email, {
  String subject = 'Bantuan Cuan',
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final uri = Uri(
    scheme: 'mailto',
    path: email,
    query: 'subject=${Uri.encodeComponent(subject)}',
  );
  var opened = false;
  try {
    opened = await launchUrl(uri);
  } catch (_) {}
  if (opened) return;
  await copyText(messenger, email, 'Alamat email disalin: $email');
}

/// Salin [text] lalu tampilkan [message].
Future<void> copyText(
  ScaffoldMessengerState? messenger,
  String text,
  String message,
) async {
  await Clipboard.setData(ClipboardData(text: text));
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Buka tautan dari dokumen (Markdown) di browser.
Future<void> openLink(BuildContext context, String? href) async {
  final uri = Uri.tryParse(href ?? '');
  if (uri == null) return;
  if (uri.scheme == 'mailto') {
    await contactByEmail(context, uri.path);
    return;
  }
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!opened) {
    await copyText(messenger, href!, 'Tautan disalin.');
  }
}
