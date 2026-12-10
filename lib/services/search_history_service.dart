import 'package:cloud_firestore/cloud_firestore.dart';

class SearchHistoryService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const int _maxHistoryItems = 8;

  Future<List<String>> getSearches(String userId) async {
    final snapshot = await _firestore.collection('users').doc(userId).get();
    final searches = snapshot.data()?['searchHistory'];
    if (searches is! List) return [];
    return searches.whereType<String>().toList();
  }

  Future<List<String>> addSearch(String userId, String query) async {
    final normalizedQuery = query.trim();
    if (normalizedQuery.isEmpty) return getSearches(userId);

    final userRef = _firestore.collection('users').doc(userId);
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      final storedSearches = snapshot.data()?['searchHistory'];
      final searches = storedSearches is List
          ? storedSearches.whereType<String>().toList()
          : <String>[];
      final updatedSearches = [
        normalizedQuery,
        ...searches.where(
          (search) => search.toLowerCase() != normalizedQuery.toLowerCase(),
        ),
      ].take(_maxHistoryItems).toList();

      transaction.set(userRef, {
        'searchHistory': updatedSearches,
      }, SetOptions(merge: true));
      return updatedSearches;
    });
  }

  Future<List<String>> removeSearch(String userId, String query) async {
    final userRef = _firestore.collection('users').doc(userId);
    return _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userRef);
      final storedSearches = snapshot.data()?['searchHistory'];
      final searches = storedSearches is List
          ? storedSearches.whereType<String>().toList()
          : <String>[];
      final updatedSearches = searches
          .where((search) => search != query)
          .toList();
      transaction.set(userRef, {
        'searchHistory': updatedSearches,
      }, SetOptions(merge: true));
      return updatedSearches;
    });
  }

  Future<void> clearSearches(String userId) async {
    await _firestore.collection('users').doc(userId).update({
      'searchHistory': <String>[],
    });
  }
}
