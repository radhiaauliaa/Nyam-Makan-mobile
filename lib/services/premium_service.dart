import 'package:cloud_functions/cloud_functions.dart';

class PremiumService {
  final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'asia-southeast2',
  );

  Future<Map<String, dynamic>> getOwnerPremiumData(String restaurantId) async {
    return _call('getOwnerPremiumData', {'restaurantId': restaurantId});
  }

  Future<Map<String, dynamic>> startTrial(String restaurantId) async {
    return _call('startPremiumTrial', {'restaurantId': restaurantId});
  }

  Future<Map<String, dynamic>> submitRequest({
    required String restaurantId,
    required int durationMonths,
    required String paymentProofUrl,
  }) async {
    return _call('submitPremiumRequest', {
      'restaurantId': restaurantId,
      'durationMonths': durationMonths,
      'paymentProofUrl': paymentProofUrl,
    });
  }

  Future<Map<String, dynamic>> getAdminData() async {
    return _call('getPremiumAdminData', const {});
  }

  Future<void> setQris(String qrisImageUrl) async {
    await _call('setPremiumQris', {'qrisImageUrl': qrisImageUrl});
  }

  Future<void> reviewRequest({
    required String requestId,
    required String decision,
  }) async {
    await _call('reviewPremiumRequest', {
      'requestId': requestId,
      'decision': decision,
    });
  }

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> data,
  ) async {
    final result = await _functions.httpsCallable(name).call(data);
    final response = result.data;
    if (response is! Map) {
      throw StateError('Respons $name dari server tidak valid.');
    }
    return response.map((key, value) => MapEntry(key.toString(), value));
  }
}
