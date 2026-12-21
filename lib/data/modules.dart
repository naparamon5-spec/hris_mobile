import 'api_client.dart';
import 'app_session.dart';
import 'appraisals.dart';

/// Which optional modules this person may open. The server switches them on per
/// company and checks every call again; this only decides what the menu shows.
class ModuleAccess {
  const ModuleAccess({
    this.appraisals = false,
    this.managesAppraisals = false,
    this.managesMemos = false,
    this.minReplyDays = 0,
  });

  final bool appraisals, managesAppraisals, managesMemos;

  /// The shortest time an employee gets to answer a Notice to Explain.
  final int minReplyDays;

  static Future<ModuleAccess> load([ApiClient? client]) async {
    final api = client ?? AppSession.instance.api;
    // An older server has neither module: treat any failure as "off".
    Future<Json> ask(String path) async {
      try {
        return asJson(await api.get(path));
      } catch (_) {
        return const {};
      }
    }

    final (appraisal, memo) =
        await (ask('/appraisals/access'), ask('/memos/access')).wait;
    return ModuleAccess(
      appraisals: appraisal['enabled'] == true,
      managesAppraisals: appraisal['canManage'] == true,
      managesMemos: memo['canManage'] == true,
      minReplyDays: (memo['minReplyDays'] as num?)?.toInt() ?? 0,
    );
  }
}
