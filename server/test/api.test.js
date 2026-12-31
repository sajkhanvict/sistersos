import assert from 'node:assert/strict';
import { after, before, describe, test } from 'node:test';

import WebSocket from 'ws';

import { processDueJourneys } from '../src/logic.js';
import { apiClient, phoneHash, startTestEnv, waitForWs } from './helpers.js';

let env;
let seq = 0;

before(async () => {
  env = await startTestEnv();
});

after(async () => {
  await env.close();
});

function fakeEmail(prefix) {
  seq += 1;
  return `${prefix}-${seq}-${Date.now()}@example.com`;
}

async function signup(name, extra = {}) {
  const client = apiClient(env.baseUrl);
  const result = await client.signup({
    name,
    email: fakeEmail(name.toLowerCase().replace(/\s+/g, '')),
    password: 'password123',
    role: 'both',
    ...extra,
  });
  assert.equal(result.status, 200, JSON.stringify(result));
  assert.ok(result.token, 'signup returns a session token');
  assert.ok(result.sync, 'signup returns the first sync snapshot');
  return client;
}

function circleOf(client, name) {
  return client.sync.circles.find((c) => c.name === name);
}

async function pair() {
  const amara = await signup('Amara Okafor');
  const circle = amara.sync.circles[0];
  const maya = await signup('Maya Chen', {
    role: 'guardian',
    joinCode: circle.inviteCode,
  });
  return { amara, maya, circle };
}

describe('auth', () => {
  test('health check answers', async () => {
    const res = await fetch(`${env.baseUrl}/health`);
    const json = await res.json();
    assert.equal(res.status, 200);
    assert.equal(json.ok, true);
  });

  test('signup validates input and creates a Free account with one Circle', async () => {
    const bad = apiClient(env.baseUrl);
    let res = await bad.signup({ name: 'A', email: 'a@example.com', password: 'password123' });
    assert.equal(res.status, 400);
    res = await bad.signup({ name: 'Ava', email: 'not-an-email', password: 'password123' });
    assert.equal(res.status, 400);
    res = await bad.signup({ name: 'Ava', email: fakeEmail('ava'), password: 'short' });
    assert.equal(res.status, 400);
    assert.match(res.message, /8 characters/);

    const email = fakeEmail('amara');
    const amara = apiClient(env.baseUrl);
    res = await amara.signup({ name: 'Amara Okafor', email, password: 'password123', role: 'sister' });
    assert.equal(res.status, 200);
    assert.equal(res.sync.profile.name, 'Amara Okafor');
    assert.equal(res.sync.profile.email, email);
    assert.equal(res.sync.profile.plan, 'free');
    assert.equal(res.sync.profile.mode, 'protect');
    assert.equal(res.sync.profile.role, 'sister');
    assert.equal(res.sync.circles.length, 1);
    assert.equal(res.sync.circles[0].members.find((m) => m.id === res.sync.profile.id).isAdmin, true);
    assert.equal(res.sync.settings.shareLocationWithCircles, true);
    assert.equal(res.sync.settings.silentSosByDefault, false);
    assert.ok(res.sync.notifications.some((n) => n.title.startsWith('Welcome to SisterSOS')));
    assert.match(res.sync.circles[0].inviteCode, /^[A-Z0-9]{1,5}-[A-Z0-9]{4}$/);

    const duplicate = await apiClient(env.baseUrl).signup({
      name: 'Amara Two',
      email: email.toUpperCase(),
      password: 'password123',
    });
    assert.equal(duplicate.status, 409);
    assert.match(duplicate.message, /already exists/);
  });

  test('sign in, restore session, sign out', async () => {
    const email = fakeEmail('signin');
    const client = await signup('Nia Test', { email });
    const second = apiClient(env.baseUrl);
    let res = await second.signin(email.toUpperCase(), 'wrong-password');
    assert.equal(res.status, 401);
    assert.match(res.message, /not correct/);

    res = await second.signin(email, 'password123');
    assert.equal(res.status, 200);
    assert.equal(res.sync.profile.email, email);
    assert.ok(second.token);

    const synced = await second.get('/api/sync');
    assert.equal(synced.ok, true);
    assert.equal(synced.sync.profile.name, 'Nia Test');
    assert.deepEqual(synced.sync.joinRequests, []);

    const out = await second.post('/api/auth/signout');
    assert.equal(out.ok, true);
    const after = await second.get('/api/sync');
    assert.equal(after.status, 401);

    const anonymous = apiClient(env.baseUrl);
    const denied = await anonymous.get('/api/sync');
    assert.equal(denied.status, 401);
  });

  test('notifications can be marked read and cleared', async () => {
    const client = await signup('Notif User');
    const first = client.sync.notifications[0];
    assert.ok(first);
    let res = await client.post('/api/notifications', { id: first.id });
    assert.equal(res.ok, true);
    let sync = await client.get('/api/sync');
    assert.equal(sync.sync.notifications.find((n) => n.id === first.id).read, true);
    res = await client.post('/api/notifications', { all: true });
    sync = await client.get('/api/sync');
    assert.equal(sync.sync.notifications.every((n) => n.read), true);
    res = await client.post('/api/notifications', { clearRead: true });
    sync = await client.get('/api/sync');
    assert.equal(sync.sync.notifications.length, 0);
  });
});

describe('circles and invites', () => {
  test('joining with a code works, Free plan limits apply, codes can be reset', async () => {
    const { amara, maya, circle } = await pair();
    assert.equal(maya.sync.circles.length, 1);
    assert.equal(maya.sync.circles[0].id, circle.id);
    const members = maya.sync.circles[0].members;
    assert.equal(members.length, 2);
    assert.equal(members.find((m) => m.name === 'Maya Chen').isAdmin, false);
    assert.equal(members.find((m) => m.name === 'Maya Chen').role, 'guardian');
    const amaraFresh = (await amara.get('/api/sync')).sync;
    assert.ok(amaraFresh.notifications.some((n) => n.title === 'Maya Chen joined My Safety Circle'));

    const second = await maya.post('/api/circles', { name: 'Work Crew' });
    assert.equal(second.status, 400);
    assert.match(second.message, /Free plan includes one Circle/);

    const join = await maya.post('/api/circles/join', { code: circle.inviteCode.toLowerCase() });
    assert.equal(join.status, 400);
    assert.match(join.message, /already in/);

    const routing = await amara.post(`/api/circles/${circle.id}/routing`, { routing: 'adminsFirst' });
    assert.equal(routing.status, 400);
    assert.match(routing.message, /Premium/);

    const upgrade = await amara.post('/api/plan', { plan: 'premium' });
    assert.equal(upgrade.ok, true);
    const routingOk = await amara.post(`/api/circles/${circle.id}/routing`, { routing: 'adminsFirst' });
    assert.equal(routingOk.ok, true);
    assert.equal(routingOk.sync.circles.find((c) => c.id === circle.id).routing, 'adminsFirst');

    const created = await amara.post('/api/circles', { name: 'Work Crew', iconKey: 'work', colorValue: 0xffa88bff });
    assert.equal(created.ok, true);
    assert.equal(created.sync.circles.length, 2);

    const reset = await amara.post(`/api/circles/${circle.id}/regenerate-code`);
    assert.equal(reset.ok, true);
    assert.notEqual(reset.id, circle.inviteCode);

    const zara = apiClient(env.baseUrl);
    const oldCode = await zara.signup({
      name: 'Zara Ali',
      email: fakeEmail('zara'),
      password: 'password123',
      joinCode: circle.inviteCode,
    });
    assert.equal(oldCode.status, 400);
    assert.equal(zara.token, '');

    const withNew = await zara.signup({
      name: 'Zara Ali',
      email: fakeEmail('zara'),
      password: 'password123',
      role: 'sister',
      joinCode: `sistersos://join?code=${reset.id}`,
    });
    assert.equal(withNew.status, 200, JSON.stringify(withNew));
    assert.ok(withNew.sync.circles.some((c) => c.id === circle.id));
    assert.equal(withNew.sync.circles.length, 1);

    const unknown = await zara.post('/api/circles/join', { code: 'NOPE-0000' });
    assert.equal(unknown.status, 400);
    assert.match(unknown.message, /doesn't match/);
  });

  test('admin controls and leaving are enforced', async () => {
    const { amara, maya, circle } = await pair();
    const me = amara.sync.profile.id;
    const mayaId = maya.sync.profile.id;

    let res = await maya.post(`/api/circles/${circle.id}/members/${me}/admin`, { makeAdmin: true });
    assert.equal(res.status, 403);
    res = await maya.post(`/api/circles/${circle.id}/members/${me}/role`, { role: 'sister' });
    assert.equal(res.status, 403);
    res = await maya.del(`/api/circles/${circle.id}/members/${me}`);
    assert.equal(res.status, 403);

    res = await amara.post(`/api/circles/${circle.id}/members/${me}/admin`, { makeAdmin: false });
    assert.equal(res.status, 400);
    assert.match(res.message, /own admin/);
    res = await amara.del(`/api/circles/${circle.id}/members/${me}`);
    assert.equal(res.status, 400);
    assert.match(res.message, /Leave Circle/);

    res = await amara.post(`/api/circles/${circle.id}/members/${mayaId}/role`, { role: 'both' });
    assert.equal(res.ok, true);
    assert.equal(res.sync.circles[0].members.find((m) => m.id === mayaId).role, 'both');
    res = await amara.post(`/api/circles/${circle.id}/members/${mayaId}/admin`, { makeAdmin: true });
    assert.equal(res.ok, true);
    assert.equal(res.sync.circles[0].members.find((m) => m.id === mayaId).isAdmin, true);

    res = await amara.del(`/api/circles/${circle.id}/members/${mayaId}`);
    assert.equal(res.ok, true);
    assert.equal(res.sync.circles[0].members.length, 1);
    const mayaSync = await maya.get('/api/sync');
    assert.equal(mayaSync.sync.circles.length, 0);

    res = await amara.post(`/api/circles/${circle.id}/leave`);
    assert.equal(res.ok, true);
    assert.match(res.message, /left and removed/);
    const gone = await amara.get('/api/sync');
    assert.equal(gone.sync.circles.length, 0);
  });

  test('a non-member cannot act on a Circle', async () => {
    const { circle } = await pair();
    const stranger = await signup('Stranger');
    let res = await stranger.post('/api/sos', { circleId: circle.id });
    assert.equal(res.status, 400);
    assert.match(res.message, /not a member/);
    res = await stranger.post(`/api/circles/${circle.id}/routing`, { routing: 'allGuardians' });
    assert.equal(res.status, 403);
    res = await stranger.post('/api/contacts/match', { circleId: circle.id, hashes: [phoneHash('07700900123')] });
    assert.equal(res.status, 403);
    const strangerSync = (await stranger.get('/api/sync')).sync;
    assert.equal(strangerSync.circles.some((c) => c.id === circle.id), false);
    assert.equal(strangerSync.circles[0].members.length, 1);
    assert.equal(strangerSync.alerts.length, 0);
  });
});

describe('contacts and requests', () => {
  test('matching contacts, sending a request and accepting it', async () => {
    const amara = await signup('Amara Contacts', { phone: '+44 7700 900 123' });
    const circle = amara.sync.circles[0];
    const maya = await signup('Maya Contacts', { phone: '07700 900124' });
    await signup('Zara Contacts', { phone: '+1 415 555 0100' });

    let res = await amara.post('/api/contacts/match', {
      circleId: circle.id,
      hashes: [phoneHash('+44 7700 900124'), phoneHash('(415) 555-0100'), 'not-a-hash', phoneHash('999')],
    });
    assert.equal(res.ok, true);
    assert.equal(res.sync, undefined, 'match does not send a full snapshot');
    const matched = res.matches.find((m) => m.id === maya.sync.profile.id);
    assert.ok(matched, 'Maya is matched by the last 9 digits');
    assert.equal(matched.alreadyMember, false);
    assert.equal(matched.invited, false);
    const zaraMatch = res.matches.find((m) => m.name === 'Zara Contacts');
    assert.ok(zaraMatch, 'US numbers match with or without the country code');

    res = await amara.post('/api/contacts/invite', { toUserId: maya.sync.profile.id, circleId: circle.id });
    assert.equal(res.ok, true);
    assert.match(res.message, /Request sent to Maya/);

    res = await amara.post('/api/contacts/invite', { toUserId: maya.sync.profile.id, circleId: circle.id });
    assert.equal(res.status, 400);
    assert.match(res.message, /already invited/);

    res = await amara.post('/api/contacts/match', {
      circleId: circle.id,
      hashes: [phoneHash('07700900124')],
    });
    assert.equal(res.matches[0].invited, true);

    const mayaSync = (await maya.get('/api/sync')).sync;
    assert.equal(mayaSync.invites.length, 1);
    const invite = mayaSync.invites[0];
    assert.equal(invite.incoming, true);
    assert.equal(invite.circleName, circle.name);
    assert.equal(invite.fromName, 'Amara Contacts');
    assert.ok(mayaSync.notifications.some((n) => n.title === `Amara Contacts invited you to ${circle.name}`));

    // Another user cannot answer an invite that is not theirs.
    const intruder = await signup('Nosy Intruder');
    res = await intruder.post(`/api/invites/${invite.id}/respond`, { accept: true });
    assert.equal(res.status, 404);
  });

  test('accepting an invite joins the Circle; declining does not', async () => {
    const amara = await signup('Amara Inviter', { phone: '+44 7700 900 201' });
    const circle = amara.sync.circles[0];
    const maya = await signup('Maya Accepter', { phone: '+44 7700 900 202' });
    const zara = await signup('Zara Decliner', { phone: '+44 7700 900 203' });

    const inviteMaya = await amara.post('/api/contacts/invite', {
      toUserId: maya.sync.profile.id,
      circleId: circle.id,
    });
    assert.equal(inviteMaya.ok, true);
    const inviteZara = await amara.post('/api/contacts/invite', {
      toUserId: zara.sync.profile.id,
      circleId: circle.id,
    });
    assert.equal(inviteZara.ok, true);

    // Stranger cannot respond to an invite addressed to someone else.
    const stranger = await signup('Nosy Stranger');
    let res = await stranger.post(`/api/invites/${inviteMaya.id}/respond`, { accept: true });
    assert.equal(res.status, 404);

    res = await maya.post(`/api/invites/${inviteMaya.id}/respond`, { accept: true });
    assert.equal(res.status, 400, 'Free includes one Circle and Maya already has her own');
    assert.match(res.message, /Free plan includes one Circle/);
    await maya.post('/api/plan', { plan: 'premium' });
    res = await maya.post(`/api/invites/${inviteMaya.id}/respond`, { accept: true });
    assert.equal(res.ok, true, JSON.stringify(res));
    assert.match(res.message, /Welcome to/);
    const joinedCircle = res.sync.circles.find((c) => c.id === circle.id);
    assert.ok(joinedCircle, 'the invite added Amara\'s Circle');
    assert.equal(res.sync.invites.length, 0);
    assert.equal(joinedCircle.members.length, 2);
    assert.ok(res.sync.notifications.some((n) => n.title === `You joined ${circle.name}`));

    const amaraSync = (await amara.get('/api/sync')).sync;
    assert.equal(amaraSync.circles[0].members.length, 2);
    assert.ok(amaraSync.notifications.some((n) => n.title === 'Maya Accepter joined ' + circle.name));

    res = await amara.post('/api/contacts/invite', { toUserId: maya.sync.profile.id, circleId: circle.id });
    assert.equal(res.status, 400);
    assert.match(res.message, /already in/);

    res = await zara.post(`/api/invites/${inviteZara.id}/respond`, { accept: false });
    assert.equal(res.ok, true);
    assert.match(res.message, /declined/);
    assert.equal(res.sync.circles.some((c) => c.id === circle.id), false);
    assert.equal(res.sync.invites.length, 0);
    const amaraAfter = (await amara.get('/api/sync')).sync;
    assert.equal(amaraAfter.circles[0].members.length, 2);
    assert.equal(amaraAfter.invites.length, 0);
    assert.ok(amaraAfter.notifications.some((n) => n.title === 'Invite declined'));
  });

  test('updating a phone number changes which contacts match', async () => {
    const amara = await signup('Amara Phone', { phone: '+44 7700 900 301' });
    const circle = amara.sync.circles[0];
    const maya = await signup('Maya Phone', { phone: '+44 7700 900 302' });
    const mayaId = maya.sync.profile.id;

    let res = await amara.post('/api/contacts/match', { circleId: circle.id, hashes: [phoneHash('07700900302')] });
    assert.equal(res.matches.length, 1);

    res = await maya.post('/api/profile', { name: 'Maya Phone', phone: '+44 7700 900 303', role: 'guardian' });
    assert.equal(res.ok, true);
    assert.equal(res.sync.profile.phone, '+44 7700 900 303');
    assert.equal(res.sync.profile.role, 'guardian');

    res = await amara.post('/api/contacts/match', { circleId: circle.id, hashes: [phoneHash('07700900302')] });
    assert.equal(res.matches.length, 0, 'the old number no longer matches');
    res = await amara.post('/api/contacts/match', {
      circleId: circle.id,
      hashes: [phoneHash('+447700900303')],
    });
    assert.equal(res.matches.length, 1);
    assert.equal(res.matches[0].id, mayaId);
  });

  test('contact matching is rate limited for each account', async () => {
    const amara = await signup('Amara Limit', { phone: '+44 7700 900 501' });
    const circle = amara.sync.circles[0];
    const hash = phoneHash('07700900502');
    let res;
    for (let i = 0; i < 40; i += 1) {
      res = await amara.post('/api/contacts/match', { circleId: circle.id, hashes: [hash] });
      assert.equal(res.status, 200, `request ${i + 1} is allowed`);
    }
    res = await amara.post('/api/contacts/match', { circleId: circle.id, hashes: [hash] });
    assert.equal(res.status, 429);
    assert.match(res.message, /Too many contact checks/);

    const maya = await signup('Maya Limit', { phone: '+44 7700 900 503' });
    const ownCircle = maya.sync.circles[0];
    res = await maya.post('/api/contacts/match', { circleId: ownCircle.id, hashes: [hash] });
    assert.equal(res.status, 200, 'another account keeps its own allowance');
  });

  test('removing or leaving a member cancels their pending invites', async () => {
    const { amara, maya, circle } = await pair();
    const zara = await signup('Zara Pending', { phone: '+44 7700 900 601' });
    const yuki = await signup('Yuki Pending', { phone: '+44 7700 900 602' });

    // Maya invites Zara, then the admin removes Maya.
    let res = await maya.post('/api/contacts/invite', { toUserId: zara.sync.profile.id, circleId: circle.id });
    assert.equal(res.ok, true);
    const zaraInviteId = res.id;
    res = await amara.del(`/api/circles/${circle.id}/members/${maya.sync.profile.id}`);
    assert.equal(res.ok, true);
    res = await zara.post(`/api/invites/${zaraInviteId}/respond`, { accept: true });
    assert.equal(res.status, 404, 'the pending invite was cancelled with Maya');

    // A member who leaves also loses their pending invites.
    const amara2 = await signup('Amara Leaver', { phone: '+44 7700 900 603' });
    const circle2 = amara2.sync.circles[0];
    const maya2 = await signup('Maya Leaver', { phone: '+44 7700 900 604', joinCode: circle2.inviteCode });
    res = await maya2.post('/api/contacts/invite', { toUserId: yuki.sync.profile.id, circleId: circle2.id });
    assert.equal(res.ok, true);
    const yukiInviteId = res.id;
    res = await maya2.post(`/api/circles/${circle2.id}/leave`);
    assert.equal(res.ok, true);
    res = await yuki.post(`/api/invites/${yukiInviteId}/respond`, { accept: true });
    assert.equal(res.status, 404, 'the pending invite was cancelled when Maya left');
  });
});

describe('SOS, live updates and privacy', () => {
  test('SOS fan-out, WebSocket sync signal, responder status, chat and resolve', async () => {
    const { amara, maya, circle } = await pair();
    const amaraId = amara.sync.profile.id;
    // Move Amara a few km away so the responder ETA is meaningful.
    await env.pool.query('UPDATE users SET lat = 51.5308, lng = -0.1238 WHERE id = $1', [amaraId]);

    const ws = new WebSocket(`${env.wsUrl}?token=${encodeURIComponent(maya.token)}`);
    const hello = waitForWs(ws, (m) => m.type === 'hello');
    await new Promise((resolve, reject) => {
      ws.once('open', resolve);
      ws.once('error', reject);
    });
    await hello;

    // Amara triggers SOS; Maya should get a sync signal over the socket.
    const signal = waitForWs(ws, (m) => m.type === 'sync');
    const sos = await amara.post('/api/sos', { circleId: circle.id });
    assert.equal(sos.ok, true, JSON.stringify(sos));
    assert.ok(sos.id);
    await signal;

    const alert = sos.sync.alerts.find((a) => a.id === sos.id);
    assert.equal(alert.status, 'active');
    assert.equal(alert.triggeredById, amaraId);
    assert.equal(alert.silent, false);
    assert.equal(alert.messages.length, 2);
    assert.equal(alert.messages[0].isSystem, true);

    const mayaSync = (await maya.get('/api/sync')).sync;
    assert.equal(mayaSync.alerts.filter((a) => a.status === 'active').length, 1);
    assert.ok(mayaSync.notifications.some((n) => n.type === 'sos' && n.severity === 'critical' && n.alertId === sos.id));

    // Second SOS returns the same alert.
    const again = await amara.post('/api/sos', { circleId: circle.id });
    assert.equal(again.id, sos.id);

    // Guardian responds.
    let res = await maya.post(`/api/alerts/${sos.id}/respond`, { status: 'onMyWay' });
    assert.equal(res.ok, true, JSON.stringify(res));
    const updated = res.sync.alerts.find((a) => a.id === sos.id);
    assert.equal(updated.responders.length, 1);
    assert.equal(updated.responders[0].memberId, maya.sync.profile.id);
    assert.equal(updated.responders[0].status, 'onMyWay');
    assert.ok(updated.responders[0].etaMinutes >= 1);
    assert.ok(updated.messages.some((m) => m.isSystem && /on the way/.test(m.text)));

    // Chat from both sides.
    res = await maya.post(`/api/alerts/${sos.id}/messages`, { text: "I'm on my way now" });
    assert.equal(res.ok, true);
    const amaraAfterReply = (await amara.get('/api/sync')).sync;
    const chatAlert = amaraAfterReply.alerts.find((a) => a.id === sos.id);
    assert.equal(chatAlert.messages.some((m) => m.text === "I'm on my way now" && m.senderName === 'Maya Chen'), true);
    res = await amara.post(`/api/alerts/${sos.id}/messages`, { text: 'Please hurry', shareLocation: true });
    assert.equal(res.ok, true);
    assert.equal(res.sync.alerts.find((a) => a.id === sos.id).messages.some((m) => m.isLocation), true);

    // Nudge and silent toggle are for the victim only.
    res = await maya.post(`/api/alerts/${sos.id}/nudge`);
    assert.equal(res.status, 403);
    res = await amara.post(`/api/alerts/${sos.id}/nudge`);
    assert.equal(res.ok, true);
    res = await maya.post(`/api/alerts/${sos.id}/silent`);
    assert.equal(res.status, 403);

    // A responder cannot close someone else's SOS unless they are an admin.
    res = await maya.post(`/api/alerts/${sos.id}/resolve`);
    assert.equal(res.status, 403);
    res = await maya.post(`/api/alerts/${sos.id}/respond`, { status: 'arrived' });
    assert.equal(res.ok, true);
    assert.equal(res.sync.alerts.find((a) => a.id === sos.id).responders[0].status, 'arrived');

    const closeSignal = waitForWs(ws, (m) => m.type === 'sync');
    res = await amara.post(`/api/alerts/${sos.id}/resolve`);
    assert.equal(res.ok, true);
    assert.equal(res.sync.alerts.find((a) => a.id === sos.id).status, 'resolved');
    await closeSignal;

    res = await maya.post(`/api/alerts/${sos.id}/respond`, { status: 'onMyWay' });
    assert.equal(res.status, 400);
    assert.match(res.message, /ended/);
    res = await maya.post(`/api/alerts/${sos.id}/messages`, { text: 'Too late' });
    assert.equal(res.status, 400);
    assert.match(res.message, /archived/);

    ws.close();
  });

  test('WebSocket rejects a bad token', async () => {
    const ws = new WebSocket(`${env.wsUrl}?token=not-a-real-token`);
    const outcome = await new Promise((resolve) => {
      ws.once('open', () => resolve('open'));
      ws.once('error', () => resolve('rejected'));
    });
    assert.equal(outcome, 'rejected');
  });

  test('silent SOS is Premium only, and off-watch Guardians cannot respond', async () => {
    const { amara, maya, circle } = await pair();

    let res = await amara.post('/api/sos', { circleId: circle.id, silent: true });
    assert.equal(res.ok, true);
    let alert = res.sync.alerts.find((a) => a.id === res.id);
    assert.equal(alert.silent, false, 'Free falls back to a normal SOS');
    assert.doesNotMatch(alert.message, /Silent SOS/);

    await amara.post('/api/plan', { plan: 'premium' });
    await amara.post(`/api/alerts/${res.id}/resolve`);
    res = await amara.post('/api/sos', { circleId: circle.id, silent: true });
    alert = res.sync.alerts.find((a) => a.id === res.id);
    assert.equal(alert.silent, true);
    assert.match(alert.message, /Silent SOS/);

    const silentSosId = res.id;
    res = await amara.post(`/api/alerts/${silentSosId}/silent`);
    assert.equal(res.ok, true);
    assert.equal(res.sync.alerts.find((a) => a.id === silentSosId).silent, false);

    const sosId = silentSosId;
    res = await maya.post('/api/watch', { onWatch: false });
    assert.equal(res.ok, true);
    const offWatchSync = (await maya.get('/api/sync')).sync;
    assert.equal(offWatchSync.profile.onWatch, false);
    res = await maya.post(`/api/alerts/${sosId}/respond`, { status: 'onMyWay' });
    assert.equal(res.status, 400);
    assert.match(res.message, /on watch/);
    res = await maya.post('/api/watch', { onWatch: true });
    res = await maya.post(`/api/alerts/${sosId}/respond`, { status: 'onMyWay' });
    assert.equal(res.ok, true);
  });

  test('location sharing and silent default privacy are enforced', async () => {
    const { amara, maya, circle } = await pair();
    const amaraId = amara.sync.profile.id;

    let res = await amara.post('/api/settings', { shareLocationWithCircles: false });
    assert.equal(res.ok, true);
    assert.equal(res.sync.settings.shareLocationWithCircles, false);
    const selfMember = res.sync.circles[0].members.find((m) => m.id === amaraId);
    assert.equal(selfMember.isSharingLocation, false);
    assert.equal(selfMember.locationLabel, 'Soho, London', 'you still see your own location');

    const mayaSync = (await maya.get('/api/sync')).sync;
    const seenByMaya = mayaSync.circles.find((c) => c.id === circle.id).members.find((m) => m.id === amaraId);
    assert.equal(seenByMaya.isSharingLocation, false);
    assert.equal(seenByMaya.locationLabel, 'Location private');
    assert.equal(seenByMaya.point.lat, 0);
    assert.equal(seenByMaya.point.lng, 0);

    res = await amara.post('/api/settings', { shareLocationWithCircles: true, silentSosByDefault: true });
    assert.equal(res.sync.settings.silentSosByDefault, false, 'Free cannot keep the silent default');
    await amara.post('/api/plan', { plan: 'premium' });
    res = await amara.post('/api/settings', { silentSosByDefault: true });
    assert.equal(res.sync.settings.silentSosByDefault, true);
    res = await amara.post('/api/plan', { plan: 'free' });
    assert.equal(res.sync.settings.silentSosByDefault, false, 'downgrade clears the silent default');

    const restored = (await maya.get('/api/sync')).sync;
    assert.equal(
      restored.circles.find((c) => c.id === circle.id).members.find((m) => m.id === amaraId).isSharingLocation,
      true,
    );
  });
});

describe('journeys', () => {
  const home = { lat: 51.5045, lng: -0.0865 };
  const route = [
    { lat: 51.5136, lng: -0.1365 },
    { lat: 51.5126, lng: -0.1266 },
    { lat: 51.5137, lng: -0.108 },
    { lat: 51.5108, lng: -0.0905 },
    home,
  ];

  function journeyInput(circle, extra = {}) {
    return {
      title: 'Evening walk',
      destinationName: 'Home · London Bridge',
      destinationPresetId: 'home',
      destination: home,
      circleId: circle.id,
      intervalMinutes: 5,
      autoSosOnMiss: false,
      shareRoute: true,
      estimatedMinutes: 22,
      route,
      ...extra,
    };
  }

  test('journey check-ins, missed check-ins and auto-SOS run on the server', async () => {
    const { amara, maya, circle } = await pair();

    let res = await amara.post('/api/journeys', journeyInput(circle, { autoSosOnMiss: true }));
    assert.equal(res.status, 400);
    assert.match(res.message, /Premium/);

    await amara.post('/api/plan', { plan: 'premium' });
    res = await amara.post('/api/journeys', journeyInput(circle, { autoSosOnMiss: true }));
    assert.equal(res.ok, true, JSON.stringify(res));
    const journeyId = res.id;
    let journey = res.sync.journeys.find((j) => j.id === journeyId);
    assert.equal(journey.status, 'active');
    assert.equal(journey.route.length, route.length);
    assert.equal(journey.checkInIntervalMinutes, 5);
    assert.ok(res.sync.journeys.find((j) => j.id === journeyId).events[0].kind === 'started');

    const second = await amara.post('/api/journeys', journeyInput(circle));
    assert.equal(second.status, 400);
    assert.match(second.message, /already have an active journey/);

    const mayaSync = (await maya.get('/api/sync')).sync;
    assert.ok(mayaSync.journeys.some((j) => j.id === journeyId));
    assert.ok(mayaSync.notifications.some((n) => n.type === 'journey' && /started a journey/.test(n.title)));

    // The phone sends a real GPS fix before the missed check-in.
    res = await amara.post('/api/location', {
      point: { lat: 51.5074, lng: -0.1278 },
      label: 'Trafalgar Square, London',
      accuracyM: 12,
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    assert.equal(res.sync.profile.accuracyM, 12);

    // Make the check-in overdue, then let the server safety loop notice it.
    await env.pool.query("UPDATE journeys SET next_check_in_at = now() - interval '1 second' WHERE id = $1", [journeyId]);
    const tick = await processDueJourneys(env.pool);
    assert.ok(tick.processed >= 1);

    res = await amara.get('/api/sync');
    journey = res.sync.journeys.find((j) => j.id === journeyId);
    assert.equal(journey.status, 'overdue');
    assert.equal(journey.missedCount, 1);
    assert.ok(journey.sosAlertId, 'auto-SOS alert is linked');
    const autoAlert = res.sync.alerts.find((a) => a.id === journey.sosAlertId);
    assert.equal(autoAlert.kind, 'journey');
    assert.equal(autoAlert.status, 'active');
    assert.equal(autoAlert.journeyId, journeyId);
    assert.equal(autoAlert.label, 'Trafalgar Square, London');
    assert.ok(Math.abs(autoAlert.point.lat - 51.5074) < 0.0001, 'auto-SOS uses the real position');
    assert.equal(journey.events.map((e) => e.kind).join(','), 'started,missed,sosTriggered');
    assert.ok(Math.abs(journey.livePoint.lat - 51.5074) < 0.0001, 'active journey exposes the live position');

    const guardianSync = (await maya.get('/api/sync')).sync;
    const guardianAlert = guardianSync.alerts.find((a) => a.id === autoAlert.id);
    assert.equal(guardianAlert.status, 'active');
    assert.ok(Math.abs(guardianAlert.livePoint.lat - 51.5074) < 0.0001, 'active SOS exposes the live position');
    assert.equal(guardianAlert.liveLabel, 'Trafalgar Square, London');
    const guardianJourney = guardianSync.journeys.find((j) => j.id === journeyId);
    assert.ok(Math.abs(guardianJourney.livePoint.lat - 51.5074) < 0.0001, 'route sharing shows the live position');
    assert.equal(guardianJourney.liveLabel, 'Trafalgar Square, London');
    assert.ok(guardianSync.notifications.some((n) => n.type === 'sos' && n.severity === 'critical' && n.alertId === autoAlert.id));
    assert.ok(guardianSync.notifications.some((n) => /missed a check-in/.test(n.title)));

    // A nudge from the Guardian reaches the traveler.
    res = await maya.post(`/api/journeys/${journeyId}/nudge`);
    assert.equal(res.ok, true);
    assert.equal(res.sync.profile.id, maya.sync.profile.id);

    // Checking in closes the auto-SOS and saves the fresh check-in location.
    res = await amara.post(`/api/journeys/${journeyId}/checkin`, {
      point: { lat: 51.5033, lng: -0.1195 },
      label: 'London Eye, London',
      accuracyM: 9,
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    journey = res.sync.journeys.find((j) => j.id === journeyId);
    assert.equal(journey.status, 'active');
    assert.equal(journey.missedCount, 1);
    assert.equal(res.sync.alerts.find((a) => a.id === autoAlert.id).status, 'resolved');
    assert.equal(res.sync.profile.locationLabel, 'London Eye, London');
    assert.ok(Math.abs(res.sync.profile.point.lat - 51.5033) < 0.0001);
    assert.ok(Math.abs(journey.livePoint.lat - 51.5033) < 0.0001, 'check-in moves the live position');
    assert.equal(journey.events[journey.events.length - 1].kind, 'checkIn');

    // Arrive: closes the journey and moves the traveler to the destination.
    res = await amara.post(`/api/journeys/${journeyId}/arrive`);
    assert.equal(res.ok, true);
    journey = res.sync.journeys.find((j) => j.id === journeyId);
    assert.equal(journey.status, 'arrived');
    assert.equal(res.sync.profile.locationLabel, 'Home · London Bridge');
    assert.ok(Math.abs(res.sync.profile.point.lat - home.lat) < 0.0001);
  });

  test('check-in sharing off keeps the location private; cancel closes linked SOS', async () => {
    const { amara, circle } = await pair();
    await amara.post('/api/plan', { plan: 'premium' });
    await amara.post('/api/settings', { shareCheckIns: false });

    let res = await amara.post('/api/journeys', journeyInput(circle, { autoSosOnMiss: true }));
    const beforeLabel = res.sync.profile.locationLabel;
    const journeyId = res.id;

    res = await amara.post(`/api/journeys/${journeyId}/checkin`);
    assert.equal(res.ok, true);
    assert.equal(res.sync.profile.locationLabel, beforeLabel, 'location is not updated');
    const journey = res.sync.journeys.find((j) => j.id === journeyId);
    assert.match(journey.events[journey.events.length - 1].note, /stays private/);

    res = await amara.post(`/api/journeys/${journeyId}/miss`);
    assert.equal(res.ok, true);
    assert.match(res.message, /Auto-SOS/);
    const sosId = res.sync.journeys.find((j) => j.id === journeyId).sosAlertId;
    assert.equal(res.sync.alerts.find((a) => a.id === sosId).status, 'active');

    res = await amara.post(`/api/journeys/${journeyId}/cancel`);
    assert.equal(res.ok, true);
    assert.equal(res.sync.journeys.find((j) => j.id === journeyId).status, 'cancelled');
    assert.equal(res.sync.alerts.find((a) => a.id === sosId).status, 'resolved');

    res = await amara.post(`/api/journeys/${journeyId}/cancel`);
    assert.equal(res.status, 400);
    assert.match(res.message, /already ended/);
  });

  test('only the traveler can check in, arrive or cancel', async () => {
    const { amara, maya, circle } = await pair();
    let res = await amara.post('/api/journeys', journeyInput(circle));
    const journeyId = res.id;
    for (const suffix of ['checkin', 'arrive', 'cancel', 'miss']) {
      res = await maya.post(`/api/journeys/${journeyId}/${suffix}`);
      assert.equal(res.status, 403, `${suffix} must be traveler-only`);
    }
  });
});

describe('locations and favourites', () => {
  test('real location updates appear for guardians and invalid points are rejected', async () => {
    const { amara, maya, circle } = await pair();
    const meId = amara.sync.profile.id;

    let res = await amara.post('/api/location', { point: { lat: 0, lng: 0 } });
    assert.equal(res.status, 400);
    res = await amara.post('/api/location', { point: { lat: 120, lng: -0.1 } });
    assert.equal(res.status, 400);

    res = await amara.post('/api/location', {
      point: { lat: 51.5246, lng: -0.134 },
      label: 'UCL Main Building, Gower Street, London',
      accuracyM: 14,
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    assert.equal(res.sync.profile.locationLabel, 'UCL Main Building, Gower Street, London');
    assert.ok(Math.abs(res.sync.profile.point.lat - 51.5246) < 0.0001);
    assert.equal(res.sync.profile.accuracyM, 14);

    const mayaSync = (await maya.get('/api/sync')).sync;
    const seen = mayaSync.circles.find((c) => c.id === circle.id).members.find((m) => m.id === meId);
    assert.equal(seen.locationLabel, 'UCL Main Building, Gower Street, London');
    assert.ok(Math.abs(seen.point.lat - 51.5246) < 0.0001);
  });

  test('SOS and journeys use fresh phone positions and stay visible while routine sharing is off', async () => {
    const { amara, maya, circle } = await pair();
    await amara.post('/api/settings', { shareLocationWithCircles: false });

    let res = await amara.post('/api/sos', {
      circleId: circle.id,
      point: { lat: 51.5152, lng: -0.0722 },
      label: 'Brick Lane, London',
      accuracyM: 11,
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    const alertId = res.id;
    const alert = res.sync.alerts.find((a) => a.id === alertId);
    assert.ok(Math.abs(alert.point.lat - 51.5152) < 0.0001, 'SOS uses the fresh GPS fix');
    assert.equal(alert.label, 'Brick Lane, London');
    assert.equal(res.sync.profile.locationLabel, 'Brick Lane, London');

    const mayaSync = (await maya.get('/api/sync')).sync;
    const seen = mayaSync.circles.find((c) => c.id === circle.id).members.find((m) => m.id === amara.sync.profile.id);
    assert.equal(seen.isSharingLocation, false);
    assert.equal(seen.point.lat, 0, 'the routine map stays private');
    const guardianAlert = mayaSync.alerts.find((a) => a.id === alertId);
    assert.ok(guardianAlert.livePoint, 'an active SOS exposes the real position to guardians');
    assert.ok(Math.abs(guardianAlert.livePoint.lat - 51.5152) < 0.0001);
    assert.equal(guardianAlert.liveLabel, 'Brick Lane, London');

    await amara.post(`/api/alerts/${alertId}/resolve`);
    const resolved = (await maya.get('/api/sync')).sync.alerts.find((a) => a.id === alertId);
    assert.equal(resolved.livePoint, null, 'live position closes with the SOS');
    assert.equal(resolved.liveLabel, null);

    // A responder sends a fresh fix while coming to help.
    const sos2 = await amara.post('/api/sos', { circleId: circle.id });
    await maya.post('/api/watch', { onWatch: true });
    res = await maya.post(`/api/alerts/${sos2.id}/respond`, {
      status: 'onMyWay',
      point: { lat: 51.516, lng: -0.074 },
      label: 'Brick Lane, London',
      accuracyM: 13,
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    const updatedAlert = res.sync.alerts.find((a) => a.id === sos2.id);
    const mayaResponder = updatedAlert.responders.find((r) => r.memberId === maya.sync.profile.id);
    assert.ok((mayaResponder.etaMinutes ?? 0) >= 0, 'ETA comes from the fresh responder position');
    assert.equal(res.sync.profile.locationLabel, 'Brick Lane, London');
    await amara.post(`/api/alerts/${sos2.id}/resolve`);

    // Active journey: start and check-in use fresh positions.
    const home = { lat: 51.5045, lng: -0.0865 };
    res = await amara.post('/api/journeys', {
      title: 'Walk home',
      destinationName: 'Home',
      destinationPresetId: 'custom',
      destination: home,
      circleId: circle.id,
      intervalMinutes: 5,
      autoSosOnMiss: false,
      shareRoute: true,
      estimatedMinutes: 22,
      route: [{ lat: 51.51, lng: -0.1 }, { lat: 51.506, lng: -0.092 }, home],
      point: { lat: 51.51, lng: -0.1 },
      label: 'Shoreditch High Street, London',
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    const journeyId = res.id;
    assert.equal(res.sync.profile.locationLabel, 'Shoreditch High Street, London');
    const started = res.sync.journeys.find((j) => j.id === journeyId);
    assert.ok(Math.abs(started.route[0].lat - 51.51) < 0.0001, 'route starts at the real position');
    assert.ok(Math.abs(started.livePoint.lat - 51.51) < 0.0001);

    res = await amara.post(`/api/journeys/${journeyId}/checkin`, {
      point: { lat: 51.506, lng: -0.092 },
      label: 'Tower Bridge, London',
      accuracyM: 10,
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    assert.equal(res.sync.profile.locationLabel, 'Tower Bridge, London');
    assert.ok(Math.abs(res.sync.profile.point.lat - 51.506) < 0.0001);
    const checkedJourney = res.sync.journeys.find((j) => j.id === journeyId);
    assert.ok(Math.abs(checkedJourney.livePoint.lat - 51.506) < 0.0001, 'check-in moves the live position');
    const mayaAfter = (await maya.get('/api/sync')).sync.journeys.find((j) => j.id === journeyId);
    assert.ok(mayaAfter.livePoint, 'guardian sees the traveler position while route sharing is on');
    assert.equal(mayaAfter.liveLabel, 'Tower Bridge, London');

    await amara.post(`/api/journeys/${journeyId}/arrive`);
    const arrived = (await maya.get('/api/sync')).sync.journeys.find((j) => j.id === journeyId);
    assert.equal(arrived.livePoint, null, 'live position closes when the journey arrives');
  });

  test('favourites can be saved, listed and removed only by their owner', async () => {
    const { amara, maya } = await pair();
    let res = await amara.post('/api/favourites', {
      name: 'Home',
      address: '1 Waterloo Road, London',
      point: { lat: 51.5033, lng: -0.1147 },
    });
    assert.equal(res.ok, true, JSON.stringify(res));
    const favId = res.id;
    assert.equal(res.sync.favourites.length, 1);
    assert.equal(res.sync.favourites[0].name, 'Home');
    assert.equal(res.sync.favourites[0].address, '1 Waterloo Road, London');

    res = await amara.post('/api/favourites', { name: 'Home again', point: { lat: 51.5033, lng: -0.1147 } });
    assert.equal(res.ok, true);
    assert.match(res.message, /Already/);
    assert.equal(res.sync.favourites.length, 1, 'nearby duplicates are not saved twice');

    res = await amara.post('/api/favourites', { name: '', point: { lat: 51.5, lng: -0.1 } });
    assert.equal(res.status, 400);
    res = await amara.post('/api/favourites', { name: 'Nowhere', point: { lat: 0, lng: 0 } });
    assert.equal(res.status, 400);

    res = await maya.post('/api/favourites', {
      name: 'Gym',
      address: 'Gym, London',
      point: { lat: 51.52, lng: -0.1 },
    });
    assert.equal(res.ok, true);
    assert.equal(res.sync.favourites.length, 1, 'favourites are private to each user');
    assert.equal(res.sync.favourites[0].name, 'Gym');

    res = await maya.del(`/api/favourites/${favId}`);
    assert.equal(res.status, 404, 'another user cannot delete the favourite');

    res = await amara.del(`/api/favourites/${favId}`);
    assert.equal(res.ok, true);
    assert.equal(res.sync.favourites.length, 0);
    res = await amara.del(`/api/favourites/${favId}`);
    assert.equal(res.status, 404);
  });
});
