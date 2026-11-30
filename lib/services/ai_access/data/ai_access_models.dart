/// What an AI connection may do in WeGotPets, on top of the account's own
/// permissions (`0039_ai_access.sql`). [dbValue] is the scope's name in
/// `ai_connections.scopes`.
enum AiScope {
  /// See the pets, today's plan, the open problems and the chats.
  read('read'),

  /// Add reminders and log care.
  careWrite('care.write'),

  /// Follow problems and add health entries and events.
  healthWrite('health.write'),

  /// Send messages in the account's private chats.
  chatWrite('chat.write');

  const AiScope(this.dbValue);

  final String dbValue;

  /// The scopes a new connection gets: everything but chat.
  static const defaults = {
    AiScope.read,
    AiScope.careWrite,
    AiScope.healthWrite,
  };

  static AiScope? fromDb(Object? value) {
    for (final scope in AiScope.values) {
      if (scope.dbValue == value) return scope;
    }
    return null;
  }

  static Set<AiScope> setFromDb(Object? values) => {
    for (final value in (values as List?) ?? const []) ?fromDb(value),
  };
}

/// One AI client the account allowed in: Claude, ChatGPT, a home agent.
/// It acts as the account, with the account's permissions, and only within
/// its [scopes].
class AiConnection {
  const AiConnection({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.scopes,
    required this.createdAt,
    this.lastUsedAt,
    this.revokedAt,
  });

  final String id;

  /// The OAuth client's id, the `client_id` claim of its tokens.
  final String clientId;
  final String clientName;
  final Set<AiScope> scopes;
  final DateTime createdAt;

  /// When it last called a tool; `null` before its first call.
  final DateTime? lastUsedAt;

  /// Set once the account disconnected it; its tokens stop working.
  final DateTime? revokedAt;

  bool get isActive => revokedAt == null;

  bool has(AiScope scope) => scopes.contains(scope);

  AiConnection copyWith({Set<AiScope>? scopes, DateTime? revokedAt}) =>
      AiConnection(
        id: id,
        clientId: clientId,
        clientName: clientName,
        scopes: scopes ?? this.scopes,
        createdAt: createdAt,
        lastUsedAt: lastUsedAt,
        revokedAt: revokedAt ?? this.revokedAt,
      );

  factory AiConnection.fromJson(Map<String, dynamic> json) => AiConnection(
    id: json['id'] as String,
    clientId: json['client_id'] as String? ?? '',
    clientName: json['client_name'] as String? ?? '',
    scopes: AiScope.setFromDb(json['scopes']),
    createdAt: parseInstant(json['created_at']) ?? DateTime.now(),
    lastUsedAt: parseInstant(json['last_used_at']),
    revokedAt: parseInstant(json['revoked_at']),
  );
}

/// One thing an AI connection did: the tool it called and the row it made,
/// so the account can see it and undo it for a day.
class AiAction {
  const AiAction({
    required this.id,
    required this.connectionId,
    required this.clientName,
    required this.tool,
    required this.summary,
    required this.createdAt,
    required this.undoUntil,
    this.targetTable,
    this.targetId,
    this.undoneAt,
  });

  final String id;
  final String connectionId;
  final String clientName;

  /// The tool's name on the server (`create_reminder`, `send_chat_message`...).
  final String tool;

  /// What was made, in the words it was given ("Evening walk").
  final String summary;
  final DateTime createdAt;

  /// Until when Undo works.
  final DateTime undoUntil;
  final String? targetTable;
  final String? targetId;
  final DateTime? undoneAt;

  bool get isUndone => undoneAt != null;

  /// Whether Undo is still offered at [now].
  bool canUndo(DateTime now) => !isUndone && now.isBefore(undoUntil);

  AiAction withUndone(DateTime at) => AiAction(
    id: id,
    connectionId: connectionId,
    clientName: clientName,
    tool: tool,
    summary: summary,
    createdAt: createdAt,
    undoUntil: undoUntil,
    targetTable: targetTable,
    targetId: targetId,
    undoneAt: at,
  );

  factory AiAction.fromJson(Map<String, dynamic> json) {
    final createdAt = parseInstant(json['created_at']) ?? DateTime.now();
    return AiAction(
      id: json['id'] as String,
      connectionId: json['connection_id'] as String? ?? '',
      clientName: json['client_name'] as String? ?? '',
      tool: json['tool'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      createdAt: createdAt,
      undoUntil:
          parseInstant(json['undo_until']) ??
          createdAt.add(const Duration(hours: 24)),
      targetTable: json['target_table'] as String?,
      targetId: json['target_id'] as String?,
      undoneAt: parseInstant(json['undone_at']),
    );
  }
}

/// A timestamp as the server sends it, in local time; `null` for nothing.
DateTime? parseInstant(Object? value) {
  if (value is DateTime) return value.toLocal();
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value)?.toLocal();
  }
  return null;
}

/// Why a Connected AI call failed; the server names these words.
enum AiAccessFailure {
  signIn,
  notAvailable,
  notFound,
  undoExpired,
  offline;

  /// The failure a refusal of 0039's functions names.
  static AiAccessFailure fromMessage(String message) {
    final text = message.toLowerCase();
    for (final (word, failure) in const [
      ('sign_in', AiAccessFailure.signIn),
      ('not_available', AiAccessFailure.notAvailable),
      ('not_allowed', AiAccessFailure.notAvailable),
      ('undo_expired', AiAccessFailure.undoExpired),
      ('not_found', AiAccessFailure.notFound),
    ]) {
      if (text.contains(word)) return failure;
    }
    return AiAccessFailure.offline;
  }
}

class AiAccessException implements Exception {
  const AiAccessException(this.failure);

  final AiAccessFailure failure;

  @override
  String toString() => 'AiAccessException(${failure.name})';
}
