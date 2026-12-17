import 'dart:async';

import 'package:tarsier_websocket_client/src/collections/events_listeners.collection.dart';
import 'package:tarsier_websocket_client/src/models/collection.dart';
import 'package:tarsier_websocket_client/tarsier_websocket_client.dart';
import 'package:test/test.dart';

void main() {
  group('Member', () {
    test('fromMap converts numeric ids and reads info', () {
      final member = Member.fromMap({
        'user_id': 42,
        'user_info': {'n': 'A'}
      });
      expect(member.id, '42');
      expect(member.info, {'n': 'A'});
      expect(member, const Member(id: '42'));
      expect(member.toMap(), {
        'user_id': '42',
        'user_info': {'n': 'A'}
      });
    });

    test('fromMap accepts id/info keys', () {
      final member = Member.fromMap({'id': 'x', 'info': 1});
      expect(member.id, 'x');
      expect(member.info, 1);
    });
  });

  group('ChannelData', () {
    test('parses a JSON string with a numeric user id', () {
      final data = ChannelData.fromJsonString('{"user_id":7,"user_info":{}}');
      expect(data!.userId, '7');
      expect(data.userInfo, <String, dynamic>{});
    });

    test('returns null for null and throws for invalid JSON', () {
      expect(ChannelData.fromJsonString('null'), isNull);
      expect(() => ChannelData.fromJsonString('{'), throwsFormatException);
      expect(() => ChannelData.fromJsonString('[1]'), throwsFormatException);
    });
  });

  group('AuthData', () {
    test('keeps the raw channel_data string untouched', () {
      const raw = '{"user_info": {"b":1,"a":2}, "user_id": "1"}';
      final data = AuthData.fromJson({'auth': 'k:sig', 'channel_data': raw});
      expect(data.auth, 'k:sig');
      expect(data.channelDataRaw, raw);
      expect(data.channelData!.userId, '1');
    });

    test('encodes a channel_data map', () {
      final data = AuthData.fromJson({
        'auth': 'k:sig',
        'channel_data': {'user_id': 3},
        'shared_secret': 's',
      });
      expect(data.channelDataRaw, '{"user_id":3}');
      expect(data.sharedSecret, 's');
    });
  });

  group('Collection', () {
    test('adds, overrides and removes items', () {
      final collection = Collection<int>()
        ..add('a', 1)
        ..add('a', 2);
      expect(collection.get('a'), 1);
      collection.add('a', 3, override: true);
      expect(collection.get('a'), 3);
      expect(collection.ids, ['a']);
      expect(collection.length, 1);
      collection.remove('a');
      expect(collection.isEmpty, isTrue);
    });
  });

  group('EventsListenersCollection', () {
    late EventsListenersCollection listeners;
    setUp(() => listeners = EventsListenersCollection());

    test('calls listeners with 0, 1 or 2 arguments', () {
      final calls = <String>[];
      listeners
        ..bind('e', () => calls.add('none'))
        ..bind('e', (dynamic data) => calls.add('data:$data'))
        ..bind('e', (Map<String, dynamic> data) => calls.add('typed'))
        ..bind('e', (dynamic data, String channel) => calls.add('ch:$channel'));

      listeners.handleEvent('e', <String, dynamic>{'a': 1}, 'room');
      expect(calls, ['none', 'data:{a: 1}', 'typed', 'ch:room']);

      calls.clear();
      listeners
        ..bind(
            'e', (dynamic data, String? channel) => calls.add('opt:$channel'))
        ..handleEvent('e', <String, dynamic>{});
      // A listener requiring a non-null channel is skipped without one.
      expect(calls, ['none', 'data:{}', 'typed', 'opt:null']);
    });

    test('wildcard listeners receive the event map', () {
      dynamic received;
      listeners.bind('*', (dynamic data) => received = data);
      listeners.handleEvent('e', 1, 'room');
      expect(received, {'event': 'e', 'data': 1, 'channel': 'room'});
    });

    test('binds a listener only once and unbinds it', () {
      var count = 0;
      void listener() => count++;
      listeners
        ..bind('e', listener)
        ..bind('e', listener)
        ..handleEvent('e', null);
      expect(count, 1);
      listeners
        ..unbind('e', listener)
        ..handleEvent('e', null);
      expect(count, 1);
      expect(listeners.hasListeners('e'), isFalse);
    });

    test('supports unbinding while handling an event', () {
      final calls = <int>[];
      late void Function() first;
      first = () {
        calls.add(1);
        listeners.unbind('e', first);
      };
      listeners
        ..bind('e', first)
        ..bind('e', () => calls.add(2))
        ..handleEvent('e', null)
        ..handleEvent('e', null);
      expect(calls, [1, 2, 2]);
    });

    test('a throwing listener does not stop the others', () {
      final errors = <Object>[];
      var called = false;
      runZonedGuarded(() {
        listeners
          ..bind('e', () => throw StateError('boom'))
          ..bind('e', () => called = true)
          ..handleEvent('e', null);
      }, (error, _) => errors.add(error));
      expect(called, isTrue);
      expect(errors.single, isA<StateError>());
    });
  });

  group('Backoff', () {
    test('ConstantBackoff', () {
      const backoff = ConstantBackoff(Duration(seconds: 1));
      expect(backoff.next(), const Duration(seconds: 1));
      expect(backoff.next(), const Duration(seconds: 1));
    });

    test('LinearBackoff', () {
      final backoff = LinearBackoff(
        initial: const Duration(seconds: 1),
        increment: const Duration(seconds: 2),
        maximum: const Duration(seconds: 5),
      );
      expect(
        [backoff.next(), backoff.next(), backoff.next(), backoff.next()],
        [
          const Duration(seconds: 1),
          const Duration(seconds: 3),
          const Duration(seconds: 5),
          const Duration(seconds: 5),
        ],
      );
      backoff.reset();
      expect(backoff.next(), const Duration(seconds: 1));
    });

    test('BinaryExponentialBackoff', () {
      final backoff = BinaryExponentialBackoff(
        initial: const Duration(milliseconds: 100),
        maximumStep: 3,
      );
      expect(
        [backoff.next(), backoff.next(), backoff.next(), backoff.next()],
        [
          const Duration(milliseconds: 100),
          const Duration(milliseconds: 200),
          const Duration(milliseconds: 400),
          const Duration(milliseconds: 400),
        ],
      );
      backoff.reset();
      expect(backoff.next(), const Duration(milliseconds: 100));
    });
  });

  group('SocketConnectionState', () {
    test('equality', () {
      expect(const Connected(), const Connected());
      expect(const Connected(), isNot(const Reconnected()));
      expect(
        const Disconnected(code: 1000, reason: 'bye'),
        const Disconnected(code: 1000, reason: 'bye'),
      );
      expect(
        const Disconnected(code: 1000),
        isNot(const Disconnected(code: 1001)),
      );
    });
  });
}
