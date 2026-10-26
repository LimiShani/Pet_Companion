import 'package:flutter_test/flutter_test.dart';
import 'package:pet_companion/features/ai_access/ai_access.dart';
import 'package:pet_companion/l10n/l10n.dart';

import 'ai_access_test_helpers.dart';

void main() {
  group('connections', () {
    test('read the server rows, unknown scopes left out', () {
      final connection = AiConnection.fromJson({
        'id': 'c1',
        'client_id': 'claude-ai',
        'client_name': 'Claude',
        'scopes': ['read', 'care.write', 'chat.public', 'chat.write'],
        'created_at': '2026-10-24T09:00:00Z',
        'last_used_at': null,
        'revoked_at': null,
      });
      expect(connection.clientName, 'Claude');
      expect(connection.scopes, {
        AiScope.read,
        AiScope.careWrite,
        AiScope.chatWrite,
      });
      expect(connection.isActive, isTrue);
      expect(connection.lastUsedAt, isNull);
      expect(connection.createdAt.toUtc(), DateTime.utc(2026, 10, 24, 9));
    });

    test('a revoked row is not active', () {
      final connection = AiConnection.fromJson({
        'id': 'c2',
        'client_id': 'chatgpt',
        'client_name': 'ChatGPT',
        'scopes': const <String>[],
        'created_at': '2026-09-01T09:00:00Z',
        'revoked_at': '2026-09-27T09:00:00Z',
      });
      expect(connection.isActive, isFalse);
      expect(connection.scopes, isEmpty);
    });
  });

  group('actions', () {
    test('undo is offered for a day and once', () {
      final action = AiAction.fromJson({
        'id': 'a1',
        'connection_id': 'c1',
        'client_name': 'Claude',
        'tool': 'create_reminder',
        'summary': 'Evening walk',
        'target_table': 'care_plan_items',
        'target_id': 'r1',
        'created_at': '2026-10-27T08:00:00Z',
        'undo_until': '2026-10-28T08:00:00Z',
        'undone_at': null,
      });
      expect(action.canUndo(DateTime.utc(2026, 10, 27, 20)), isTrue);
      expect(action.canUndo(DateTime.utc(2026, 10, 28, 9)), isFalse);
      expect(action.withUndone(DateTime.utc(2026, 10, 27, 9)).isUndone, isTrue);
    });

    test('a row without undo_until gets a day from its creation', () {
      final action = AiAction.fromJson({
        'id': 'a2',
        'tool': 'send_chat_message',
        'created_at': '2026-10-27T08:00:00Z',
      });
      expect(action.undoUntil.toUtc(), DateTime.utc(2026, 10, 28, 8));
      expect(action.summary, '');
      expect(action.clientName, '');
    });
  });

  group('words', () {
    final en = lookupAiAccessL10n(englishLocale);
    final he = lookupAiAccessL10n(hebrewLocale);

    test('tools have names in both languages', () {
      expect(toolName(en, 'create_reminder'), 'Reminder added');
      expect(toolName(en, 'something_new'), en.toolOther);
      expect(toolName(he, 'send_chat_message'), he.toolSendChatMessage);
    });

    test('failures say what the server named', () {
      expect(
        AiAccessFailure.fromMessage('P0001: undo_expired'),
        AiAccessFailure.undoExpired,
      );
      expect(
        AiAccessFailure.fromMessage('not_found'),
        AiAccessFailure.notFound,
      );
      expect(AiAccessFailure.fromMessage('boom'), AiAccessFailure.offline);
      expect(
        aiAccessErrorText(
          en,
          const AiAccessException(AiAccessFailure.undoExpired),
        ),
        en.undoExpired,
      );
    });
  });

  group('the fake', () {
    test('lists Claude first, undoes once', () async {
      final repo = demoAiAccess();
      final connections = await repo.myConnections();
      expect(connections.first.clientName, 'Claude');
      expect(connections.last.isActive, isFalse);
      final actions = await repo.myActions();
      expect(actions, hasLength(3));
      await repo.undo(actions.first.id);
      expect(repo.undone, [actions.first.id]);
      await expectLater(
        repo.undo(actions.first.id),
        throwsA(isA<AiAccessException>()),
      );
      await expectLater(
        repo.undo(actions.last.id),
        throwsA(isA<AiAccessException>()),
        reason: 'two days old',
      );
    });
  });
}
