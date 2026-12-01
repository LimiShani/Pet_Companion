import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isInstallationId, parseServiceAccount, type ServiceAccount, signedAssertion, targetOf } from '../_shared/fcm.ts';
import { type ClaimedPush, createPushHandler, wordsFor } from '../_shared/push_handler.ts';

const NOW = new Date('2026-10-07T09:00:00Z');

async function testAccount(): Promise<{ account: ServiceAccount; publicKey: CryptoKey }> {
  const pair = await crypto.subtle.generateKey(
    { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
    true,
    ['sign', 'verify'],
  );
  const der = new Uint8Array(await crypto.subtle.exportKey('pkcs8', pair.privateKey));
  let text = '';
  for (const byte of der) text += String.fromCharCode(byte);
  const pem = `-----BEGIN PRIVATE KEY-----\n${btoa(text).replace(/(.{64})/g, '$1\n')}\n-----END PRIVATE KEY-----\n`;
  return {
    account: {
      project_id: 'petloop-test',
      client_email: 'push@petloop-test.iam.gserviceaccount.com',
      private_key: pem,
      token_uri: 'https://oauth.test/token',
    },
    publicKey: pair.publicKey,
  };
}

const comment: ClaimedPush = {
  id: 1,
  kind: 'comment',
  target: 'post:p1',
  preview: 'Lovely!',
  actor_name: 'Maya',
  devices: [{ token: 'token-he', platform: 'android', language: 'he' }],
};

const request = (secret = 'job-secret') =>
  new Request('https://push.test', { method: 'POST', headers: { 'x-job-secret': secret } });

function backend(claimed: ClaimedPush[], fcm: (body: Record<string, unknown>) => Response) {
  const calls: { url: string; body?: string; auth?: string }[] = [];
  const fetcher: typeof fetch = async (input, init) => {
    const url = String(input);
    calls.push({ url, body: init?.body ? String(init.body) : undefined, auth: (init?.headers as Record<string, string>)?.Authorization });
    if (url.endsWith('/rpc/push_claim')) return Response.json(claimed);
    if (url.endsWith('/rpc/push_finish')) return new Response('', { status: 204 });
    if (url === 'https://oauth.test/token') return Response.json({ access_token: 'fcm-access' });
    if (url.includes('fcm.googleapis.com')) return fcm(JSON.parse(String(init?.body)));
    return new Response('', { status: 500 });
  };
  return { calls, fetcher };
}

test('a wrong or missing secret sends nothing', async () => {
  const { account } = await testAccount();
  const { calls, fetcher } = backend([comment], () => Response.json({}));
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher });
  assert.equal((await handler(request('wrong'))).status, 401);
  assert.equal((await handler(new Request('https://push.test', { method: 'POST' }))).status, 401);
  assert.equal(calls.length, 0);
});

test('without a service account the function says so and claims nothing', async () => {
  const { calls, fetcher } = backend([comment], () => Response.json({}));
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account: null, fetcher });
  const response = await handler(request());
  assert.equal(response.status, 503);
  assert.equal(calls.length, 0);
});

test('a comment is sent in the phone\'s language, then marked sent', async () => {
  const { account } = await testAccount();
  const sent: Record<string, unknown>[] = [];
  const { calls, fetcher } = backend([comment], (body) => {
    sent.push(body);
    return Response.json({ name: 'projects/x/messages/1' });
  });
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher, now: () => NOW });
  assert.deepEqual(await (await handler(request())).json(), { sent: 1, dead: 0 });

  const message = sent[0].message as Record<string, any>;
  assert.equal(message.token, 'token-he');
  assert.equal(message.notification.title, 'תגובה חדשה מ־⁨Maya⁩ לפוסט שלך');
  assert.equal(message.notification.body, 'Lovely!');
  assert.deepEqual(message.data, { target: 'post:p1', kind: 'comment' });
  assert.equal(message.android.notification.channel_id, 'community');
  assert.equal(message.android.notification.tag, 'post:p1');
  const fcmCall = calls.find((c) => c.url.includes('fcm.googleapis.com'))!;
  assert.equal(fcmCall.auth, 'Bearer fcm-access');
  assert.match(fcmCall.url, /projects\/petloop-test\/messages:send$/);
  const finish = calls.find((c) => c.url.endsWith('/rpc/push_finish'))!;
  assert.deepEqual(JSON.parse(finish.body!), { p_sent: [1], p_dead_tokens: [] });
});

// What firebase_messaging 17 registers: a Firebase Installation ID.
const INSTALLATION_ID = 'cK3mP9xQ2rT7vW1yZ4aB6d';
// What older app versions registered: an FCM registration token.
const OLD_TOKEN = 'eX1aMple:APA91bH' + 'x'.repeat(126);

test('installation IDs and older tokens are told apart', () => {
  assert.equal(INSTALLATION_ID.length, 22);
  assert.equal(isInstallationId(INSTALLATION_ID), true);
  assert.equal(isInstallationId(OLD_TOKEN), false);
  assert.equal(isInstallationId('token-he'), false);
  assert.deepEqual(targetOf(INSTALLATION_ID), { fid: INSTALLATION_ID });
  assert.deepEqual(targetOf(OLD_TOKEN), { token: OLD_TOKEN });
});

test('a phone registered by installation ID is sent to through fid', async () => {
  const { account } = await testAccount();
  const sent: Record<string, unknown>[] = [];
  const claimed = { ...comment, devices: [{ token: INSTALLATION_ID, platform: 'android', language: 'he' }] };
  const { fetcher } = backend([claimed], (body) => {
    sent.push(body);
    return Response.json({ name: 'projects/x/messages/1' });
  });
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher, now: () => NOW });
  assert.deepEqual(await (await handler(request())).json(), { sent: 1, dead: 0 });
  const message = sent[0].message as Record<string, unknown>;
  assert.equal(message.fid, INSTALLATION_ID);
  assert.equal('token' in message, false);
});

test('a token FCM no longer knows is forgotten and the row closed', async () => {
  const { account } = await testAccount();
  const { calls, fetcher } = backend([comment], () =>
    Response.json({ error: { status: 'NOT_FOUND', details: [{ errorCode: 'UNREGISTERED' }] } }, { status: 404 })
  );
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher, now: () => NOW });
  assert.deepEqual(await (await handler(request())).json(), { sent: 1, dead: 1 });
  const finish = calls.find((c) => c.url.endsWith('/rpc/push_finish'))!;
  assert.deepEqual(JSON.parse(finish.body!), { p_sent: [1], p_dead_tokens: ['token-he'] });
});

test('a failed send leaves the row open for the next run', async () => {
  const { account } = await testAccount();
  const { calls, fetcher } = backend([comment], () => new Response('', { status: 503 }));
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher, now: () => NOW });
  assert.deepEqual(await (await handler(request())).json(), { sent: 0, dead: 0 });
  const finish = calls.find((c) => c.url.endsWith('/rpc/push_finish'))!;
  assert.deepEqual(JSON.parse(finish.body!), { p_sent: [], p_dead_tokens: [] });
});

test('nothing waiting: no call to Google', async () => {
  const { account } = await testAccount();
  const { calls, fetcher } = backend([], () => Response.json({}));
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher });
  assert.deepEqual(await (await handler(request())).json(), { sent: 0, dead: 0 });
  assert.equal(calls.length, 1);
});

test('words: English, the fallback name, a photo answer', () => {
  assert.deepEqual(wordsFor({ ...comment, kind: 'like', preview: 'My first post' }, 'en'), {
    title: 'Maya liked your post',
    body: 'My first post',
  });
  assert.deepEqual(wordsFor({ ...comment, kind: 'reply', actor_name: '', preview: '' }, 'en'), {
    title: 'Pet lover answered your message',
    body: 'Photo',
  });
  assert.equal(wordsFor({ ...comment, kind: 'reply', preview: '' }, 'he').body, 'תמונה');
});

test('the JWT is signed with the account\'s key and asks for FCM', async () => {
  const { account, publicKey } = await testAccount();
  const jwt = await signedAssertion(account, NOW);
  const [header, claims, signature] = jwt.split('.');
  const decode = (part: string) => Uint8Array.from(atob(part.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
  const valid = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    publicKey,
    decode(signature),
    new TextEncoder().encode(`${header}.${claims}`),
  );
  assert.equal(valid, true);
  const body = JSON.parse(new TextDecoder().decode(decode(claims)));
  assert.equal(body.scope, 'https://www.googleapis.com/auth/firebase.messaging');
  assert.equal(body.aud, 'https://oauth.test/token');
  assert.equal(body.exp - body.iat, 3600);
});

test('a service account secret must look like one', () => {
  assert.equal(parseServiceAccount(''), null);
  assert.equal(parseServiceAccount('not json'), null);
  assert.equal(parseServiceAccount('{"project_id":"x"}'), null);
  assert.notEqual(
    parseServiceAccount(JSON.stringify({ project_id: 'x', client_email: 'a@b', private_key: '-----BEGIN PRIVATE KEY-----\nAA\n-----END PRIVATE KEY-----' })),
    null,
  );
});

const privateMessage: ClaimedPush = {
  id: 7,
  kind: 'message',
  target: 'room:2b6f0cc9-1c2d-4a51-9f63-6f1a4bd1f0c1',
  preview: 'Out at seven?',
  actor_name: 'Dana',
  devices: [{ token: 'token-en', platform: 'android', language: 'en' }],
  count: 1,
  chat_name: 'Morning walks',
  direct: false,
};

test('private messages: the chat as title, then who said what or how many', () => {
  assert.deepEqual(wordsFor(privateMessage, 'en'), { title: 'Morning walks', body: 'Dana: Out at seven?' });
  assert.deepEqual(wordsFor({ ...privateMessage, count: 3 }, 'en'), { title: 'Morning walks', body: '3 new messages' });
  assert.deepEqual(wordsFor({ ...privateMessage, chat_name: '', preview: '' }, 'en'), {
    title: 'Private chat',
    body: 'Dana: Photo',
  });
  assert.deepEqual(wordsFor(privateMessage, 'he'), { title: 'Morning walks', body: '⁨Dana⁩: ⁨Out at seven?⁩' });
  assert.equal(wordsFor({ ...privateMessage, count: 4 }, 'he').body, '4 הודעות חדשות');
});

test('a chat of two is titled with the other person', () => {
  const direct = { ...privateMessage, direct: true, chat_name: '' };
  assert.deepEqual(wordsFor(direct, 'en'), { title: 'Dana', body: 'Out at seven?' });
  assert.deepEqual(wordsFor({ ...direct, count: 2 }, 'en'), { title: 'Dana', body: '2 new messages' });
  assert.deepEqual(wordsFor({ ...direct, actor_name: ' ' }, 'he'), { title: 'אוהבי חיות', body: 'Out at seven?' });
});

test('invitations name the inviter and the chat', () => {
  const invite: ClaimedPush = { ...privateMessage, kind: 'invite', preview: 'Morning walks', count: 1 };
  assert.deepEqual(wordsFor(invite, 'en'), {
    title: 'Dana invited you to Morning walks',
    body: 'Open WeGotPets to join or say no thanks',
  });
  assert.equal(wordsFor(invite, 'he').title, 'הזמנה מ־⁨Dana⁩ לשיחה ״⁨Morning walks⁩״');
  assert.deepEqual(wordsFor({ ...invite, direct: true, chat_name: '' }, 'en').title, 'Dana wants to chat with you');
  assert.equal(wordsFor({ ...invite, direct: true, chat_name: '' }, 'he').title, '⁨Dana⁩ רוצה לדבר איתך');
});

test('a private message is sent with its room as the tap target and tag', async () => {
  const { account } = await testAccount();
  const sent: Record<string, unknown>[] = [];
  const { fetcher } = backend([{ ...privateMessage, count: 2 }], (body) => {
    sent.push(body);
    return Response.json({ name: 'projects/x/messages/2' });
  });
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher, now: () => NOW });
  assert.deepEqual(await (await handler(request())).json(), { sent: 1, dead: 0 });
  const message = sent[0].message as Record<string, any>;
  assert.equal(message.notification.title, 'Morning walks');
  assert.equal(message.notification.body, '2 new messages');
  assert.deepEqual(message.data, { target: privateMessage.target, kind: 'message' });
  assert.equal(message.android.notification.tag, privateMessage.target);
});

const meetup: ClaimedPush = {
  id: 9,
  kind: 'meetup',
  target: 'meetup:5d1c8f9e-0b7a-4c55-9a43-2f0e7c1d9b11',
  preview: 'An hour in the morning',
  actor_name: 'Ron',
  devices: [{ token: 'token-he', platform: 'android', language: 'he' }],
  meetup_kind: 'walk',
  park_name_he: 'גינת אחוזה',
  park_name_en: null,
  park_street_he: 'אחוזה',
  park_street_en: 'Ahuza',
};

test("a new ad at a saved park names the park in the phone's language", () => {
  assert.deepEqual(wordsFor(meetup, 'he'), { title: 'טיול חדש ב־⁨גינת אחוזה⁩', body: '⁨Ron⁩: ⁨An hour in the morning⁩' });
  // No English name: the Hebrew one, then the street.
  assert.equal(wordsFor(meetup, 'en').title, 'A new walk at גינת אחוזה');
  assert.equal(wordsFor({ ...meetup, park_name_he: null }, 'en').title, 'A new walk at Dog park · Ahuza');
  assert.equal(wordsFor({ ...meetup, park_name_he: null, park_street_he: null, park_street_en: null }, 'en').title, 'A new walk at Dog park');
  assert.deepEqual(wordsFor({ ...meetup, meetup_kind: 'play', park_name_en: 'Meir Garden', preview: '' }, 'en'), {
    title: 'A new playdate at Meir Garden',
    body: 'Posted by Ron',
  });
  assert.equal(wordsFor({ ...meetup, park_name_he: null }, 'he').title, 'טיול חדש ב־⁨גינת כלבים · ⁨אחוזה⁩⁩');
});

test('a going-now ad says who is going where and in how long', () => {
  const at = new Date('2026-10-17T15:00:00Z');
  const going: ClaimedPush = {
    ...meetup,
    meetup_kind: 'walk_now',
    park_name_en: 'Yarkon park',
    preview: '',
    actor_name: 'Dana',
    leaves_at: '2026-10-17T15:24:10Z',
  };
  assert.deepEqual(wordsFor(going, 'en', at), {
    title: 'Dana is going to Yarkon park in 25 min',
    body: 'Open WeGotPets to join',
  });
  assert.equal(wordsFor({ ...going, preview: 'Slow one' }, 'en', at).body, 'Slow one');
  assert.equal(wordsFor({ ...going, leaves_at: '2026-10-17T14:58:00Z' }, 'en', at).title, 'Dana is going to Yarkon park now');
  assert.equal(wordsFor({ ...going, leaves_at: null }, 'en', at).title, 'Dana is going to Yarkon park now');
  assert.equal(wordsFor({ ...going, meetup_kind: 'play_now' }, 'he', at).title, '⁨Dana⁩: יציאה ל־⁨גינת אחוזה⁩ בעוד 25 דקות');
});

test('an ended ad asks its author to renew it', () => {
  const renew: ClaimedPush = { ...meetup, kind: 'meetup_renew' };
  assert.deepEqual(wordsFor(renew, 'en'), {
    title: 'Your partner ad has ended',
    body: 'Renew it in WeGotPets to show it for 30 more days',
  });
  assert.equal(wordsFor(renew, 'he').title, 'מודעת השותפים שלך הסתיימה');
});

test('a meetup push opens the ad', async () => {
  const { account } = await testAccount();
  const sent: Record<string, unknown>[] = [];
  const { fetcher } = backend([meetup], (body) => {
    sent.push(body);
    return Response.json({ name: 'projects/x/messages/3' });
  });
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher, now: () => NOW });
  assert.deepEqual(await (await handler(request())).json(), { sent: 1, dead: 0 });
  const message = sent[0].message as Record<string, any>;
  assert.deepEqual(message.data, { target: meetup.target, kind: 'meetup' });
  assert.equal(message.android.notification.tag, meetup.target);
});

test('a pet missing nearby: a calm title, the pet and the place, opening the post', async () => {
  const lost: ClaimedPush = { ...comment, kind: 'lost_nearby', target: 'post:p-lost', preview: 'Kelly · Ahuza park gate' };
  assert.deepEqual(wordsFor(lost, 'en'), {
    title: 'A pet is missing near you',
    body: 'Kelly · Ahuza park gate. Seen it? Open WeGotPets to help',
  });
  assert.deepEqual(wordsFor(lost, 'he'), {
    title: 'חיה אבודה באזור שלך',
    body: '⁨Kelly · Ahuza park gate⁩. כל מראה עוזר: הפרטים באפליקציה',
  });
  assert.equal(wordsFor({ ...lost, preview: ' ' }, 'en').body, 'Open WeGotPets to see the alert and help look');
  const { account } = await testAccount();
  const sent: Record<string, unknown>[] = [];
  const { fetcher } = backend([lost], (body) => {
    sent.push(body);
    return Response.json({ name: 'projects/x/messages/4' });
  });
  const handler = createPushHandler({ url: 'https://db.test', serviceKey: 'service', jobSecret: 'job-secret', account, fetcher, now: () => NOW });
  assert.deepEqual(await (await handler(request())).json(), { sent: 1, dead: 0 });
  const message = sent[0].message as Record<string, any>;
  assert.deepEqual(message.data, { target: 'post:p-lost', kind: 'lost_nearby' });
});
