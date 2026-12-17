import '../models/collection.dart';
import '../models/member.dart';
import 'private_channel.dart';

/// Represents a presence channel.
///
/// A presence channel extends a private channel by keeping track of the
/// members subscribed to the channel. [members] is filled when the
/// subscription succeeds and kept up to date as members join and leave.
class PresenceChannel extends PrivateChannel {
  /// Creates an instance of [PresenceChannel].
  ///
  /// The [client] parameter specifies the Pusher client, and [name] specifies
  /// the name of the channel.
  PresenceChannel({
    required super.client,
    required super.name,
  });

  final _members = Collection<Member>();

  /// Binds a callback to the member added event.
  ///
  /// The [callback] receives the raw member data (`user_id`, `user_info`).
  void onMemberAdded(Function callback) =>
      bind('pusher:member_added', callback);

  /// Binds a callback to the member removed event.
  ///
  /// The [callback] receives the raw member data (`user_id`).
  void onMemberRemoved(Function callback) =>
      bind('pusher:member_removed', callback);

  /// The current user's member information in the channel.
  ///
  /// Returns `null` until the channel has been authorized.
  @override
  Member? get member =>
      userId != null ? _members.get(userId!) ?? super.member : null;

  /// All members currently in the channel.
  List<Member> get members => _members.all();

  /// The number of members currently in the channel.
  int get memberCount => _members.length;

  /// Returns the member with the given [id], or `null`.
  Member? getMember(String id) => _members.get(id);

  @override
  void handleInternalEvent(String event, dynamic data) {
    super.handleInternalEvent(event, data);

    switch (event) {
      case 'pusher:subscription_succeeded':
        _onSubscriptionSucceeded(data);
      case 'pusher:member_added':
        if (data is Map) {
          options.log('MEMBER_ADDED', channel: name, data: data);
          final member = Member.fromMap(data);
          _members.add(member.id, member, override: true);
        }
      case 'pusher:member_removed':
        if (data is Map) {
          options.log('MEMBER_REMOVED', channel: name, data: data);
          final id = data['user_id'] ?? data['id'];
          if (id != null) _members.remove(id.toString());
        }
    }
  }

  void _onSubscriptionSucceeded(dynamic data) {
    _members.clear();

    final presence = data is Map ? data['presence'] : null;
    if (presence is! Map) return;

    final hash = presence['hash'];
    if (hash is Map) {
      hash.forEach((id, info) {
        _members.add(id.toString(), Member(id: id.toString(), info: info));
      });
    }

    final ids = presence['ids'];
    if (ids is List) {
      for (final id in ids) {
        _members.add(id.toString(), Member(id: id.toString()));
      }
    }
  }

  @override
  void resetSubscription() {
    super.resetSubscription();
    _members.clear();
  }
}
