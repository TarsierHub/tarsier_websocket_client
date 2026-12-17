## 2.0.0

### Breaking changes
- Requires Dart `>=3.5.0`.
- The vendored copies of `web_socket`/`web_socket_channel` were removed in favour
  of the official [`web_socket_channel`](https://pub.dev/packages/web_socket_channel) package.
  `WebSocketChannel`, `IOWebSocketChannel`, `HtmlWebSocketChannel` and friends are no
  longer exported: import them from `package:web_socket_channel` if you need them.
- `PusherClient.disconnect()` and `Channel.subscribe()` now return a `Future<void>`.
- `PusherClient.sendEvent()` and `PrivateChannel.trigger()` now return a `bool` telling
  whether the event was sent.
- `PusherClient.privateEncrypted()` now returns a `PrivateEncryptedChannel`.
- `PrivateEncryptedChannel.trigger()` throws an `UnsupportedError`.
- Public channels are only marked as `subscribed` once the server confirms the
  subscription.
- `PusherOptions.parameters` defaults to `{}` and is merged over the protocol defaults
  (`PusherOptions.defaultParameters`), so custom parameters no longer drop `protocol=7`.

### Fixed
- **Web support**: the package no longer imports `dart:io` or the deprecated `dart:html`
  and works on the web (JS and Wasm) as well as on every native platform.
- `PusherOptions.uri` recursed infinitely, which made `connect()` crash.
- Host values such as `localhost:6001`, `https://example.com` or `wss://host/path` are
  now parsed correctly, and a path is kept as prefix of `/app/<key>`.
- Presence channels: the member list is now filled from `subscription_succeeded`, the
  `channel_data` is sent back exactly as signed by the auth endpoint (fixes invalid
  signature errors), and numeric user ids are supported.
- `connection_state_changed` reported the same value for the previous and current state.
- Global listeners with a single parameter crashed on channel events; listeners may now
  take `()`, `(data)` or `(data, channel)`.
- `unbind()` on a channel removed the internal subscription handlers.
- Activity checks: the client now pings after `activity_timeout` without messages (using
  the server's value when lower) and reconnects when no pong arrives, instead of
  disconnecting for good.
- Invalid messages, failed authorizations and network errors no longer throw uncaught
  exceptions; they are reported through `pusher:error`, `pusher:subscription_error` and
  `connection_error` events.
- Reconnection now honours `maxReconnectionAttempts` and `reconnectGap`, re-subscribes
  every channel and follows the Pusher close codes (4000-4099: no reconnect,
  4200-4299: reconnect immediately).
- Closing with an invalid close code (e.g. `1006`) no longer throws.
- Logging no longer fails on values that are not JSON encodable, and auth headers are
  redacted from logs.
- `unsubscribe()` no longer throws when disconnected and no longer creates the channel.
- Stale authorization responses (after unsubscribe or reconnection) are ignored.

### Added
- `PusherAuthOptions.authorizer` for custom channel authorization.
- `PusherOptions.connectionTimeout`.
- `PusherClient.reconnect()`, `unbind(event, [listener])`, `unbindAll()`, `channels`,
  `getChannel()` and `reconnectionAttempts`.
- `Channel.onSubscriptionError()`, `onSubscriptionCount()`, `unbind(event, [listener])`,
  `unbindAll()` and `subscriptionCount` on every channel.
- `PresenceChannel.memberCount` and `getMember()`.
- `PrivateEncryptedChannel.onDecryptionError()`.
- `PusherAuthException`, `packageVersion`, and exports for `Member`, `AuthData`,
  `ChannelData`, `ConnectionStateChange` and `ChannelPrefixes`.
- `WebSocket.reconnect()`, `WebSocket.isConnected` and `WebSocket.send()` returning `bool`.
- A complete test suite running against a local Pusher-protocol server.

## 1.1.1
- Removed unwanted image description and image fix height

## 1.1.0
- Updated dependency versions to latest stable releases
- Improved Dart 3 analysis and linting configuration
- Bumped compatibility with all Dart 3.x SDKs
- Enhanced logging
- Updated and enhanced the main example

## 1.0.1
- Upgraded environment SDK constraint
- Upgraded some dependencies
- Added colorized log printing
- Added some necessary classes for enhancement
* Fixed issue of flutter pinning 
+ Added new flutter example project
+ Added initial github workflow


## 1.0.0-dev

- ### Added
    - Initial release of the `Tarsier WebSocket Client` package.
    - Implemented the `TarsierWebsocketClient` class for managing WebSocket connections and interacting with real-time events.
    - Added the following core components:
        - `PusherClient`: The primary client for managing WebSocket connections and handling events.
        - `PusherOptions`: Configuration options for customizing the WebSocket connection, authentication, and reconnection behavior.
        - `PusherAuthOptions`: Authentication settings for private and presence channels.
    - Introduced channel management with the following channel types:
        - `Public Channels`: Basic channels without authentication.
        - `Private Channels`: Secure channels requiring authentication.
        - `Presence Channels`: Channels for tracking online users and presence data.
        - `Private Encrypted Channels`: Secure and encrypted channels for sensitive data.
    - Added utilities for managing events:
        - `EventsListenersCollection`: Handles event listeners for individual channels and global events.
        - `ChannelsCollection`: Manages the lifecycle of channels (creation, subscription, unsubscription, and cleanup).
    - Implemented event decryption for encrypted channels using `SecretBox` from `pinenacl`.
    - Provided extensible support for event logging with customizable verbosity.
    - Included default and customizable handlers for activity and pong timeouts.
