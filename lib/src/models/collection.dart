/// A collection of items that can be added, removed, and retrieved by ID.
class Collection<T> {
  final Map<String, T> _items = {};

  /// Adds an item to the collection.
  ///
  /// An existing item with the same [id] is only replaced when [override]
  /// is `true`.
  void add(String id, T item, {bool override = false}) {
    if (override) {
      _items[id] = item;
    } else {
      _items.putIfAbsent(id, () => item);
    }
  }

  /// Removes an item from the collection.
  void remove(String id) => _items.remove(id);

  /// Checks if the collection contains an item with the given ID.
  bool contains(String id) => _items.containsKey(id);

  /// Gets an item from the collection by its ID.
  T? get(String id) => _items[id];

  /// Gets all items in the collection.
  List<T> all() => _items.values.toList();

  /// The IDs of all items in the collection.
  List<String> get ids => _items.keys.toList();

  /// The number of items in the collection.
  int get length => _items.length;

  /// Whether the collection is empty.
  bool get isEmpty => _items.isEmpty;

  /// Clears the collection.
  void clear() => _items.clear();

  /// Iterates over a snapshot of all items in the collection.
  void forEach(void Function(T) f) => all().forEach(f);
}
