import 'dart:convert';

/// The `channel_data` returned by the auth endpoint for presence channels.
class ChannelData {
  /// The user id of the channel data.
  final String userId;

  /// The user info of the channel data.
  final dynamic userInfo;

  /// Creates a [ChannelData].
  const ChannelData({required this.userId, this.userInfo});

  /// Creates a new instance from a json map.
  ///
  /// Numeric user ids are converted to strings.
  factory ChannelData.fromJson(Map<dynamic, dynamic> json) => ChannelData(
        userId: (json['user_id'] ?? '').toString(),
        userInfo: json['user_info'],
      );

  /// Creates a new instance from a json string.
  ///
  /// Returns `null` when [jsonString] encodes `null`, and throws a
  /// [FormatException] when it is not a valid JSON object.
  static ChannelData? fromJsonString(String jsonString) {
    final Object? json;
    try {
      json = jsonDecode(jsonString);
    } on FormatException {
      throw FormatException(
        'Invalid channel_data json string "$jsonString", cannot decode json',
      );
    }

    if (json == null) return null;

    if (json is! Map) {
      throw FormatException(
        'Invalid channel_data [$json], expected Map got ${json.runtimeType}',
      );
    }

    return ChannelData.fromJson(json);
  }

  /// Converts the instance to a json map.
  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'user_info': userInfo,
      };

  /// Converts the instance to a json string.
  String toJsonString() => jsonEncode(toJson());
}
