import 'package:flutter_test/flutter_test.dart';
import 'package:nyam_makaaan2/models/restaurant_model.dart';

void main() {
  Restaurant restaurant({
    String open = '09:00',
    String close = '17:00',
    bool? manualStatus,
  }) {
    return Restaurant(
      id: 'restaurant-1',
      name: 'Test Resto',
      address: 'Test address',
      openTime: open,
      closeTime: close,
      isOpenOverride: manualStatus,
      timeZoneOffsetMinutes: 0,
    );
  }

  test('scheduled status follows daily opening hours', () {
    expect(restaurant().isOpenAt(DateTime.utc(2026, 12, 10, 9)), isTrue);
    expect(restaurant().isOpenAt(DateTime.utc(2026, 12, 10, 16, 59)), isTrue);
    expect(restaurant().isOpenAt(DateTime.utc(2026, 12, 10, 17)), isFalse);
  });

  test('scheduled status supports hours that pass midnight', () {
    final lateRestaurant = restaurant(open: '20:00', close: '02:00');
    expect(lateRestaurant.isOpenAt(DateTime.utc(2026, 12, 10, 23)), isTrue);
    expect(lateRestaurant.isOpenAt(DateTime.utc(2026, 12, 11, 1, 59)), isTrue);
    expect(lateRestaurant.isOpenAt(DateTime.utc(2026, 12, 11, 2)), isFalse);
  });

  test('scheduled status reads hours saved in the nested map', () {
    final loadedRestaurant = Restaurant.fromMap({
      'id': 'restaurant-1',
      'name': 'Test Resto',
      'address': 'Test address',
      'openTime': '',
      'closeTime': '',
      'openingHours': {'open': '08:00', 'close': '22:00'},
      'timeZoneOffsetMinutes': 0,
    });

    expect(loadedRestaurant.isOpenAt(DateTime.utc(2026, 12, 10, 9)), isTrue);
    expect(loadedRestaurant.isOpenAt(DateTime.utc(2026, 12, 10, 22)), isFalse);
  });

  test('override uses stored status and invalid hours are unknown', () {
    expect(
      restaurant(manualStatus: false).isOpenAt(DateTime.utc(2026, 12, 10, 12)),
      isFalse,
    );
    expect(
      restaurant(open: 'not-a-time').isOpenAt(DateTime.utc(2026, 12, 10, 12)),
      isNull,
    );
    expect(
      restaurant(
        open: '09:00',
        close: '09:00',
      ).isOpenAt(DateTime.utc(2026, 12, 10, 12)),
      isNull,
    );
  });

  test('legacy manual status is retained as an override', () {
    final legacyData = {
      'id': 'restaurant-1',
      'name': 'Test Resto',
      'address': 'Test address',
      'openTime': '09:00',
      'closeTime': '17:00',
      'timeZoneOffsetMinutes': 0,
      'operatingStatusMode': 'manual',
      'isOpen': false,
    };
    final loadedRestaurant = Restaurant.fromMap(legacyData);
    final overrideClearedRestaurant = Restaurant.fromMap({
      ...legacyData,
      'isOpenOverride': null,
      'isOpen': true,
    });

    expect(loadedRestaurant.isOpenAt(DateTime.utc(2026, 12, 10, 12)), isFalse);
    expect(
      overrideClearedRestaurant.isOpenAt(DateTime.utc(2026, 12, 10, 12)),
      isTrue,
    );
  });

  test('rejected restaurant actions depend on its first rejection reason', () {
    final incompleteRestaurant = Restaurant(
      id: 'restaurant-1',
      name: 'Test Resto',
      address: 'Test address',
      status: 'rejected',
      rejectionCount: 1,
      rejectionReasonCode: 'incomplete_information',
    );
    final locationRejectedRestaurant = Restaurant(
      id: 'restaurant-2',
      name: 'Test Resto',
      address: 'Test address',
      status: 'rejected',
      rejectionCount: 1,
      rejectionReasonCode: 'location_unverified',
    );

    expect(incompleteRestaurant.canEditAfterRejection, isTrue);
    expect(incompleteRestaurant.canAppeal, isFalse);
    expect(locationRejectedRestaurant.canEditAfterRejection, isFalse);
    expect(locationRejectedRestaurant.canAppeal, isTrue);
  });

  test('second rejection and pending appeal disable owner actions', () {
    final secondRejection = Restaurant(
      id: 'restaurant-1',
      name: 'Test Resto',
      address: 'Test address',
      status: 'rejected',
      rejectionCount: 2,
      rejectionReasonCode: 'incomplete_information',
    );
    final pendingAppeal = Restaurant(
      id: 'restaurant-2',
      name: 'Test Resto',
      address: 'Test address',
      status: 'appeal_pending',
      rejectionCount: 1,
      rejectionReasonCode: 'location_unverified',
      appealStatus: 'pending',
    );

    expect(secondRejection.canEditAfterRejection, isFalse);
    expect(secondRejection.canAppeal, isFalse);
    expect(pendingAppeal.canAppeal, isFalse);
  });
}
