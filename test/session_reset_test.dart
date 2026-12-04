import 'package:flutter_test/flutter_test.dart';
import 'package:mizolive/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('resetSession wipes account A data before account B logs in', () async {
    SharedPreferences.setMockInitialValues({
      'pl_user_name': 'Account A',
      'pl_kyc_status': 'approved',
      'pl_seller_application': 'approved',
    });
    final s = AppState.instance;
    s.userName = 'Account A';
    s.coins = 500;
    s.sellerApplicationStatus = 'approved';
    s.fansClubJoined.add('host-1');
    s.followedHostIds.add('host-2');
    s.bio = 'private bio of A';

    s.resetSession();

    expect(s.userName, 'New User');
    expect(s.coins, 0);
    expect(s.sellerApplicationStatus, 'none');
    expect(s.fansClubJoined, isEmpty);
    expect(s.followedHostIds, isEmpty);
    expect(s.bio, '');
    expect(s.groups, isEmpty);
    expect(s.transferHistory, isEmpty);

    // Persisted copies of account A must be gone too.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pl_user_name'), isNull);
    expect(prefs.getString('pl_kyc_status'), isNull);
    expect(prefs.getString('pl_seller_application'), isNull);
  });
}
