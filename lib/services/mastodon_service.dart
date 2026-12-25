import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:happy_notes/entities/mastodon_user_account.dart';
import 'package:happy_notes/services/mastodon_user_account_service.dart';
import '../app_config.dart';
import 'mastodon_application_service.dart';
import 'seq_logger.dart';

class MastodonService {
  final MastodonApplicationService _mastodonApplicationService;
  final MastodonUserAccountService _mastodonUserAccountService;

  MastodonService(
      {required MastodonApplicationService mastodonApplicationService,
      required MastodonUserAccountService mastodonUserAccountService,
      this.pollInterval = const Duration(seconds: 2),
      this.maxPollAttempts = 150})
      : _mastodonApplicationService = mastodonApplicationService,
        _mastodonUserAccountService = mastodonUserAccountService;

  final Duration pollInterval;
  final int maxPollAttempts;

  late String redirectUri;
  String? instanceUrl;
  String? accessToken;

  /// [openUrl] shows the instance's authorize page to the user (see `openAuthUrl`).
  Future<List<MastodonUserAccount>> authorize(
      String instanceUrl, Future<void> Function(Uri url) openUrl) async {
    this.instanceUrl = instanceUrl;

    var application = await _mastodonApplicationService.get(instanceUrl);
    application ??=
        await _mastodonApplicationService.createApplication(instanceUrl);
    var clientId = application.clientId;
    final state = _generateState();

    await _mastodonUserAccountService.setState(state);

    // Step 2: Get authorization code
    final authUrl =
        Uri.parse('$instanceUrl/oauth/authorize').replace(queryParameters: {
      'client_id': clientId,
      'response_type': 'code',
      'redirect_uri': AppConfig.mastodonRedirectUri(instanceUrl),
      'scope': application.scopes,
      'state': state,
    });

    await openUrl(authUrl);
    return await waitForAuthorization();
  }

  /// The API's anonymous callback identifies the user by this value alone, so it
  /// must be unguessable. 24 bytes encode to base64url without `=` padding.
  static String _generateState() {
    final random = Random.secure();
    return base64Url.encode(List<int>.generate(24, (_) => random.nextInt(256)));
  }

  @visibleForTesting
  Future<List<MastodonUserAccount>> waitForAuthorization() async {
    for (var attempt = 0; attempt < maxPollAttempts; attempt++) {
      final userList = await _mastodonUserAccountService.getAll();
      if (userList.any((element) => element.instanceUrl == instanceUrl)) {
        return userList;
      }

      SeqLogger.info("Waiting for Mastodon authorization completion");
      if (attempt + 1 < maxPollAttempts) {
        await Future.delayed(pollInterval);
      }
    }

    throw TimeoutException('Timed out waiting for Mastodon authorization');
  }
}
