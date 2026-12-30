import 'package:happy_notes/exceptions/api_exception.dart';
import '../apis/mastodon_user_account_api.dart';
import '../entities/mastodon_user_account.dart';

class MastodonUserAccountService {
  final MastodonUserAccountApi _mastodonUserAccountApi;
  MastodonUserAccountService({required MastodonUserAccountApi mastodonUserAccountApi})
      : _mastodonUserAccountApi = mastodonUserAccountApi;

  Future<List<MastodonUserAccount>> getAll() async {
    List<dynamic> apiResult = (await _mastodonUserAccountApi.getAll()).data['data'];
    return apiResult.map((json) => MastodonUserAccount.fromJson(json)).toList();
  }

  Future<bool> add(MastodonUserAccount setting) async {
    final apiResult = (await _mastodonUserAccountApi.add(setting)).data;
    if (!apiResult['successful']) throw ApiException(apiResult);
    return true;
  }

  /// Saves the sync rule: 2 = public notes, 3 = notes with the #mastodon tag, 4 = both.
  Future<void> setSyncType(MastodonUserAccount setting, int syncType) async {
    final apiResult = (await _mastodonUserAccountApi.setSyncType(setting, syncType)).data;
    if (!apiResult['successful']) throw ApiException(apiResult);
  }

  Future<bool> delete(MastodonUserAccount setting) async {
    final apiResult = (await _mastodonUserAccountApi.delete(setting)).data;
    if (!apiResult['successful']) throw ApiException(apiResult);
    return true;
  }

  Future<bool> disable(MastodonUserAccount setting) async {
    final apiResult = (await _mastodonUserAccountApi.disable(setting)).data;
    if (!apiResult['successful']) throw ApiException(apiResult);
    return true;
  }

  Future<bool> activate(MastodonUserAccount setting) async {
    final apiResult = (await _mastodonUserAccountApi.activate(setting)).data;
    if (!apiResult['successful']) throw ApiException(apiResult);
    return true;
  }

  Future<void> setState(String state) async {
    final apiResult = (await _mastodonUserAccountApi.setState(state)).data;
    if (!apiResult['successful']) throw ApiException(apiResult);
  }
}
