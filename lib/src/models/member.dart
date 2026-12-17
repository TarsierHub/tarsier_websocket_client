/// Represents a member of a presence channel.
class Member {
  /// The member's id.
  final String id;

  /// The member's info, as returned by the auth endpoint (`user_info`).
  final dynamic info;

  /// Creates a [Member].
  const Member({required this.id, this.info});

  /// Creates a new instance from a map containing `user_id`/`id` and
  /// optionally `user_info`/`info`.
  ///
  /// Numeric ids are converted to strings.
  factory Member.fromMap(Map<dynamic, dynamic> data) => Member(
        id: (data['user_id'] ?? data['id'] ?? '').toString(),
        info: data['user_info'] ?? data['info'],
      );

  /// Converts the member to a map.
  Map<String, dynamic> toMap() => {'user_id': id, 'user_info': info};

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Member && other.id == id);

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Member(id: $id, info: $info)';
}
