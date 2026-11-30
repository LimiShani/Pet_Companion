// The mcp handler end to end (Request in, Response out) with a fake
// PostgREST: MCP handshake and tools, input validation, error mapping, the
// OAuth challenge and metadata, and the plain API.

import { test } from 'node:test';
import assert from 'node:assert/strict';

import { AGENT_TOOLS, findTool, validateInput } from '../_shared/agent_tools.ts';
import { createMcpHandler, METADATA_PATH, TOOL_ERROR_STATUS } from '../_shared/mcp_handler.ts';

const PUBLIC = 'https://abc.supabase.co/functions/v1/mcp';
const PET = '2f2d2f58-5f33-4a2e-9f52-7c1a1d6b2a10';

interface Captured {
  url: string;
  headers: Record<string, string>;
  body: Record<string, unknown>;
}

/** A fake PostgREST that answers every rpc with `answer` and records calls. */
function harness(answer: () => Response = () => new Response('[]', { status: 200 })) {
  const calls: Captured[] = [];
  const logs: string[] = [];
  const fetcher = ((input: string | URL | Request, init?: RequestInit) => {
    const headers = new Headers(init?.headers);
    calls.push({
      url: String(input),
      headers: Object.fromEntries([...headers.entries()]),
      body: JSON.parse(String(init?.body ?? '{}')),
    });
    return Promise.resolve(answer());
  }) as typeof fetch;
  const h = createMcpHandler({
    url: 'https://abc.supabase.co',
    anonKey: 'anon-key',
    publicUrl: PUBLIC,
    fetcher,
    log: (l) => logs.push(l),
    version: '1.2.3',
  });
  return { h, calls, logs };
}

const message = (body: unknown, headers: Record<string, string> = {}) =>
  new Request(PUBLIC, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream',
      Authorization: 'Bearer user-token',
      ...headers,
    },
    body: JSON.stringify(body),
  });

const rpc = (
  method: string,
  params: unknown = {},
  id: unknown = 7,
  headers: Record<string, string> = {},
) => message({ jsonrpc: '2.0', id, method, params }, headers);

const notify = (method: string, params: unknown = {}) =>
  message({ jsonrpc: '2.0', method, params });

const api = (tool: string, body: unknown, headers: Record<string, string> = {}) =>
  new Request(`${PUBLIC}/api/${tool}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer user-token', ...headers },
    body: typeof body === 'string' ? body : JSON.stringify(body),
  });

const postgrestError = (code: string, hint?: string) =>
  new Response(
    JSON.stringify({ code: 'P0001', message: code, hint: hint ?? null, details: null }),
    { status: 400 },
  );

test('tools/list has the eleven tools with schemas and the rules in the descriptions', async () => {
  const { h, calls } = harness();
  const response = await h(rpc('tools/list'));
  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.id, 7);
  const tools = body.result.tools as Array<Record<string, unknown>>;
  assert.equal(tools.length, 11);
  assert.deepEqual(tools.map((t) => t.name), [
    'list_pets',
    'get_today',
    'list_health_issues',
    'search_chats',
    'create_reminder',
    'schedule_health_event',
    'report_health_issue',
    'add_health_entry',
    'log_care_done',
    'send_chat_message',
    'undo_action',
  ]);
  for (const tool of tools) {
    const schema = tool.inputSchema as Record<string, unknown>;
    assert.equal(schema.type, 'object');
    assert.equal(schema.additionalProperties, false);
    assert.ok(typeof tool.description === 'string' && (tool.description as string).length > 40);
  }
  const reminder = tools.find((t) => t.name === 'create_reminder')!;
  assert.deepEqual((reminder.inputSchema as { required: string[] }).required, [
    'pet',
    'kind',
    'title',
    'time',
  ]);
  assert.match(reminder.description as string, /Medicine reminders are not supported/);
  assert.match(
    tools.find((t) => t.name === 'report_health_issue')!.description as string,
    /never a diagnosis/,
  );
  assert.match(tools.find((t) => t.name === 'send_chat_message')!.description as string, /with AI/);
  assert.equal(
    (tools.find((t) => t.name === 'list_pets')!.annotations as { readOnlyHint: boolean })
      .readOnlyHint,
    true,
  );
  assert.equal(calls.length, 0, 'listing tools never touches the database');
});

test('initialize answers with the protocol version, server info and instructions', async () => {
  const { h } = harness();
  const body = await (await h(
    rpc('initialize', {
      protocolVersion: '2025-06-18',
      capabilities: {},
      clientInfo: { name: 'x', version: '1' },
    }),
  )).json();
  assert.equal(body.result.protocolVersion, '2025-06-18');
  assert.deepEqual(body.result.serverInfo, { name: 'wegotpets', title: 'WeGotPets', version: '1.2.3' });
  assert.deepEqual(body.result.capabilities, { tools: { listChanged: false } });
  assert.match(body.result.instructions, /never a diagnosis/);
  // An older client keeps its version; an unknown one gets the latest.
  assert.equal(
    (await (await h(rpc('initialize', { protocolVersion: '2025-03-26' }))).json()).result
      .protocolVersion,
    '2025-03-26',
  );
  assert.equal(
    (await (await h(rpc('initialize', { protocolVersion: '2099-01-01' }))).json()).result
      .protocolVersion,
    '2025-06-18',
  );
});

test('notifications and client responses are accepted with 202; ping answers; unknown methods fail', async () => {
  const { h } = harness();
  assert.equal((await h(notify('notifications/initialized'))).status, 202);
  assert.equal((await h(notify('tools/list'))).status, 400, 'a request without an id');
  const ack = new Request(PUBLIC, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer user-token' },
    body: JSON.stringify({ jsonrpc: '2.0', id: 3, result: {} }),
  });
  assert.equal((await h(ack)).status, 202);
  assert.deepEqual((await (await h(rpc('ping'))).json()).result, {});
  const unknown = await (await h(rpc('resources/list'))).json();
  assert.equal(unknown.error.code, -32601);
  const batch = new Request(PUBLIC, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer user-token' },
    body: '[]',
  });
  assert.equal((await h(batch)).status, 400);
  const badVersion = await h(rpc('ping', {}, 1, { 'MCP-Protocol-Version': '1999-01-01' }));
  assert.equal(badVersion.status, 400);
  assert.equal((await h(new Request(PUBLIC, { method: 'GET' }))).status, 405);
  assert.equal((await h(new Request(PUBLIC, { method: 'DELETE' }))).status, 405);
});

test('tools/call maps the input to the function and its p_ parameters, with the request id in the key', async () => {
  const { h, calls } = harness(() =>
    new Response(
      JSON.stringify({
        action_id: 'a1',
        undo_until: '2026-10-28T10:00:00Z',
        reminder: { id: 'r1' },
      }),
      { status: 200 },
    )
  );
  const response = await h(rpc('tools/call', {
    name: 'create_reminder',
    arguments: { pet: PET, kind: 'walk', title: ' Evening walk ', time: '18:30', days: [5, 1, 1] },
  }, 'req-9'));
  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.result.isError, false);
  assert.equal(body.result.structuredContent.action_id, 'a1');
  assert.equal(JSON.parse(body.result.content[0].text).reminder.id, 'r1');
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://abc.supabase.co/rest/v1/rpc/agent_create_reminder');
  assert.equal(calls[0].headers.apikey, 'anon-key');
  assert.equal(calls[0].headers.authorization, 'Bearer user-token');
  const { p_key: key, ...params } = calls[0].body as Record<string, unknown>;
  assert.deepEqual(params, {
    p_pet: PET,
    p_kind: 'walk',
    p_title: 'Evening walk',
    p_time: '18:30',
    p_days: [1, 5],
  });
  assert.match(String(key), /^create_reminder:[0-9a-f]{64}:req-9$/);
});

test('the same request id on another tool or input is a different key', async () => {
  const { h, calls } = harness();
  const reminder = { pet: PET, kind: 'walk', title: 'Walk', time: '18:30' };
  await h(rpc('tools/call', { name: 'create_reminder', arguments: reminder }, 3));
  await h(rpc('tools/call', { name: 'create_reminder', arguments: reminder }, 3));
  await h(rpc('tools/call', { name: 'create_reminder', arguments: { ...reminder, title: 'Run' } }, 3));
  await h(rpc('tools/call', {
    name: 'send_chat_message',
    arguments: { channel: 'pc-1', body: 'Hi' },
  }, 3));
  const keys = calls.map((call) => (call.body as Record<string, unknown>).p_key);
  assert.equal(keys[0], keys[1], 'A retry of the same call replays');
  assert.notEqual(keys[0], keys[2], 'Different input');
  assert.notEqual(keys[0], keys[3], 'Different tool');
});

test('an explicit key wins over the request id, and undo maps to agent_undo without a key', async () => {
  const { h, calls } = harness();
  await h(
    rpc('tools/call', {
      name: 'send_chat_message',
      arguments: { channel: 'pc-1', body: 'On my way', key: 'k-1' },
    }, 4),
  );
  const { p_key: chatKey, ...chat } = calls[0].body as Record<string, unknown>;
  assert.deepEqual(chat, { p_channel: 'pc-1', p_body: 'On my way' });
  assert.match(String(chatKey), /^send_chat_message:[0-9a-f]{64}:k-1$/);
  await h(rpc('tools/call', { name: 'undo_action', arguments: { action: PET } }, 5));
  assert.equal(calls[1].url.endsWith('/rpc/agent_undo'), true);
  assert.deepEqual(calls[1].body, { p_action: PET });
  await h(
    rpc('tools/call', { name: 'list_health_issues', arguments: { include_resolved: true } }, 6),
  );
  assert.deepEqual(calls[2].body, { p_include_resolved: true });
  await h(rpc('tools/call', { name: 'list_pets' }, 8));
  assert.deepEqual(calls[3].body, {});
});

test('invalid input is refused before the database is called', async () => {
  const { h, calls } = harness();
  const cases: Array<[string, Record<string, unknown>, RegExp]> = [
    [
      'create_reminder',
      { pet: 'kelly', kind: 'walk', title: 'x', time: '18:30' },
      /pet must be a UUID/,
    ],
    [
      'create_reminder',
      { pet: PET, kind: 'medication', title: 'x', time: '18:30' },
      /kind must be one of/,
    ],
    ['create_reminder', { pet: PET, kind: 'walk', title: 'x', time: '6pm' }, /time must be HH:MM/],
    [
      'create_reminder',
      { pet: PET, kind: 'walk', title: 'x', time: '18:30', days: [0] },
      /days must hold integers/,
    ],
    [
      'create_reminder',
      { pet: PET, kind: 'walk', title: 'x', time: '18:30', extra: 1 },
      /unknown field: extra/,
    ],
    ['create_reminder', { pet: PET, kind: 'walk', time: '18:30' }, /title is required/],
    ['report_health_issue', { pet: PET, title: 'x'.repeat(81) }, /longer than 80/],
    [
      'report_health_issue',
      { pet: PET, title: 'Limping', started_on: '27/10/2026' },
      /started_on must be YYYY-MM-DD/,
    ],
    ['add_health_entry', { pet: PET, category: 'weight', value: '23' }, /value must be a number/],
    [
      'schedule_health_event',
      { pet: PET, kind: 'checkup', title: 'Vet', at: 'tomorrow' },
      /at must be an ISO 8601/,
    ],
    ['list_health_issues', { include_resolved: 'yes' }, /include_resolved must be true or false/],
  ];
  let id = 0;
  for (const [name, args, expected] of cases) {
    const body = await (await h(rpc('tools/call', { name, arguments: args }, ++id))).json();
    assert.equal(body.result.isError, true, name);
    const error = JSON.parse(body.result.content[0].text);
    assert.equal(error.error, 'invalid_request');
    assert.match(error.detail, expected);
  }
  assert.equal(calls.length, 0);
  // Plain API: the same refusal as a 400.
  const response = await h(api('create_reminder', { pet: PET }));
  assert.equal(response.status, 400);
  assert.equal((await response.json()).error, 'invalid_request');
  assert.equal(calls.length, 0);
});

test('an unknown tool is a JSON-RPC invalid params error, and 404 on the plain API', async () => {
  const { h, calls } = harness();
  const body = await (await h(rpc('tools/call', { name: 'delete_pet', arguments: {} }))).json();
  assert.equal(body.error.code, -32602);
  assert.match(body.error.message, /Unknown tool/);
  assert.equal((await (await h(rpc('tools/call', {}))).json()).error.code, -32602);
  assert.equal((await h(api('delete_pet', {}))).status, 404);
  assert.equal(calls.length, 0);
});

test('every function error code maps to its status on the plain API and to isError over MCP', async () => {
  for (const [code, status] of Object.entries(TOOL_ERROR_STATUS)) {
    const { h } = harness(() => postgrestError(code, 'why'));
    const response = await h(api('list_pets', {}));
    assert.equal(response.status, status, code);
    assert.deepEqual(await response.json(), { error: code, detail: 'why' });
    if (code === 'rate_limited') assert.equal(response.headers.get('Retry-After'), '600');
    const body = await (await h(rpc('tools/call', { name: 'list_pets', arguments: {} }))).json();
    assert.equal(body.result.isError, true);
    assert.deepEqual(body.result.structuredContent, { error: code, detail: 'why' });
  }
});

test('other database failures are hidden behind unavailable', async () => {
  const { h, logs } = harness(() =>
    new Response(
      JSON.stringify({
        code: '42883',
        message: 'function public.agent_list_pets() does not exist',
      }),
      { status: 404 },
    )
  );
  const response = await h(api('list_pets', {}));
  assert.equal(response.status, 502);
  assert.deepEqual(await response.json(), { error: 'unavailable' });
  assert.ok(logs.some((l) => l.includes('postgrest_error') && l.includes('42883')));
  assert.ok(!logs.some((l) => l.includes('does not exist')), 'the message is not logged');
  const { h: down } = harness(() => {
    throw new Error('offline');
  });
  assert.equal((await down(api('list_pets', {}))).status, 502);
});

test('no token, or a token PostgREST refuses, gets the 401 challenge', async () => {
  const { h, calls } = harness();
  const bare = new Request(PUBLIC, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'initialize', params: {} }),
  });
  const response = await h(bare);
  assert.equal(response.status, 401);
  assert.equal(
    response.headers.get('WWW-Authenticate'),
    `Bearer realm="WeGotPets", resource_metadata="${PUBLIC}${METADATA_PATH}"`,
  );
  assert.equal(calls.length, 0);
  assert.equal(
    (await h(new Request(`${PUBLIC}/api/list_pets`, { method: 'POST', body: '{}' }))).status,
    401,
  );

  const { h: expired } = harness(() => new Response('{"message":"JWT expired"}', { status: 401 }));
  const viaMcp = await expired(rpc('tools/call', { name: 'list_pets', arguments: {} }));
  assert.equal(viaMcp.status, 401);
  assert.ok(viaMcp.headers.get('WWW-Authenticate')?.includes('resource_metadata='));
  assert.equal((await expired(api('list_pets', {}))).status, 401);
});

test('the protected resource metadata names Supabase Auth and needs no token', async () => {
  const { h } = harness();
  const response = await h(new Request(`${PUBLIC}${METADATA_PATH}`));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    resource: PUBLIC,
    authorization_servers: ['https://abc.supabase.co/auth/v1'],
    bearer_methods_supported: ['header'],
    scopes_supported: [],
    resource_name: 'WeGotPets',
  });
  assert.equal((await h(new Request(`${PUBLIC}${METADATA_PATH}`, { method: 'POST' }))).status, 405);
  // Supabase may serve the function at a different prefix than the public URL.
  const local = await h(new Request(`http://localhost:54321/functions/v1/mcp${METADATA_PATH}`));
  assert.equal(local.status, 200);
});

test('the plain API returns the function result as is, and void results as null', async () => {
  const { h, calls } = harness(() =>
    new Response(JSON.stringify([{ id: PET, name: 'Kelly' }]), { status: 200 })
  );
  const response = await h(api('list_pets', {}));
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), [{ id: PET, name: 'Kelly' }]);
  assert.equal(calls[0].url.endsWith('/rpc/agent_list_pets'), true);
  // No body at all is an empty input.
  const noBody = await h(
    new Request(`${PUBLIC}/api/list_pets`, {
      method: 'POST',
      headers: { Authorization: 'Bearer t' },
    }),
  );
  assert.equal(noBody.status, 200);
  const { h: empty } = harness(() => new Response(null, { status: 204 }));
  assert.equal(await (await empty(api('undo_action', { action: PET }))).json(), null);
  const { h: h2 } = harness();
  assert.equal((await h2(api('list_pets', '[1,2]'))).status, 400);
  assert.equal(
    (await h2(
      new Request(`${PUBLIC}/api/list_pets`, {
        method: 'GET',
        headers: { Authorization: 'Bearer t' },
      }),
    )).status,
    405,
  );
});

test('other paths are 404 and OPTIONS is the preflight', async () => {
  const { h } = harness();
  assert.equal(
    (await h(
      new Request(`${PUBLIC}/sse`, { method: 'POST', headers: { Authorization: 'Bearer t' } }),
    )).status,
    404,
  );
  const options = await h(new Request(PUBLIC, { method: 'OPTIONS' }));
  assert.equal(options.status, 204);
  assert.ok(options.headers.get('Access-Control-Allow-Headers')?.includes('authorization'));
});

test('validateInput keeps optional fields out and fills the key from the request only when the tool takes one', () => {
  const entry = findTool('add_health_entry')!;
  const ok = validateInput(
    entry,
    { pet: PET, category: 'weight', value: 23.4, unit: 'kg' },
    'id-1',
  );
  assert.ok(ok.ok);
  assert.deepEqual(ok.params, {
    p_pet: PET,
    p_category: 'weight',
    p_value: 23.4,
    p_unit: 'kg',
    p_key: 'id-1',
  });
  const today = validateInput(findTool('get_today')!, undefined, 'id-2');
  assert.ok(today.ok && !('p_key' in today.params));
  const nulls = validateInput(findTool('get_today')!, { pet: null });
  assert.ok(nulls.ok && !('p_pet' in nulls.params));
  assert.equal(AGENT_TOOLS.filter((t) => t.hasKey).length, 6);
});
