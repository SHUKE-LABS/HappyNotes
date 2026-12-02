import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../apis/client_version_policy_api.dart';
import '../models/client_version_policy.dart';
import '../services/client_version_update_service.dart';

typedef StorePolicyLoader = Future<ClientVersionPolicy> Function(
    String platform);

/// A small web-only entry point to the native stores. Store URLs are read from
/// the existing anonymous client-version policy endpoint, so no store URL is
/// embedded in the client.
class GetTheAppEntry extends StatefulWidget {
  final StorePolicyLoader? policyLoader;

  const GetTheAppEntry({
    super.key,
    this.policyLoader,
  });

  static Future<ClientVersionPolicy> _loadPolicy(String platform) {
    return ClientVersionPolicyApi().getPolicy(platform);
  }

  @override
  State<GetTheAppEntry> createState() => _GetTheAppEntryState();
}

class _GetTheAppEntryState extends State<GetTheAppEntry> {
  late Future<Map<String, Uri?>> _linksFuture;

  @override
  void initState() {
    super.initState();
    _linksFuture = _loadLinks();
  }

  Future<Map<String, Uri?>> _loadLinks() async {
    final links = <String, Uri?>{};
    for (final platform in const ['android', 'ios']) {
      try {
        final loader = widget.policyLoader ?? GetTheAppEntry._loadPolicy;
        final policy = await loader(platform);
        final uri = Uri.tryParse(policy.storeUrl);
        links[platform] =
            uri != null && ClientVersionUpdateService.isValidStoreUri(uri)
                ? uri
                : null;
      } catch (_) {
        links[platform] = null;
      }
    }
    return links;
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Get the app', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
                'Long-note editing and subscriptions are available in the app.'),
            const SizedBox(height: 12),
            FutureBuilder<Map<String, Uri?>>(
              future: _linksFuture,
              builder: (context, snapshot) {
                final links = snapshot.data ?? const <String, Uri?>{};
                final buttons = <Widget>[];
                final android = links['android'];
                final ios = links['ios'];
                if (android != null) {
                  buttons.add(_storeButton(
                    context,
                    label: 'Google Play',
                    icon: Icons.android,
                    uri: android,
                  ));
                }
                if (ios != null) {
                  buttons.add(_storeButton(
                    context,
                    label: 'App Store',
                    icon: Icons.apple,
                    uri: ios,
                  ));
                }
                if (buttons.isEmpty) {
                  return const Text('Store links are not available yet.');
                }
                return Wrap(spacing: 8, runSpacing: 8, children: buttons);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _storeButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required Uri uri,
  }) {
    return OutlinedButton.icon(
      onPressed: () => launchUrl(uri, mode: LaunchMode.externalApplication),
      icon: Icon(icon),
      label: Text(label),
    );
  }
}
