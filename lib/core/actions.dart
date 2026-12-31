import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';
import 'widgets.dart';

Future<void> dialPhone(BuildContext context, String phone) async {
  final cleaned = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (cleaned.isEmpty) {
    await showAppSnack(
      context,
      'No phone number is saved for this contact.',
      icon: Icons.phone_disabled_rounded,
      color: AppColors.warning,
    );
    return;
  }
  var opened = false;
  try {
    opened = await launchUrl(Uri(scheme: 'tel', path: cleaned), mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    await showAppSnack(
      context,
      'No phone dialer is available on this device.',
      icon: Icons.phone_disabled_rounded,
      color: AppColors.warning,
    );
  }
}

Future<void> copyText(BuildContext context, String text, {String message = 'Copied to clipboard.'}) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      await showAppSnack(context, message, icon: Icons.check_circle_rounded, color: AppColors.safe);
    }
  } catch (_) {
    if (context.mounted) {
      await showAppSnack(context, 'Could not copy. Select and copy manually.', icon: Icons.info_outline_rounded, color: AppColors.warning);
    }
  }
}
