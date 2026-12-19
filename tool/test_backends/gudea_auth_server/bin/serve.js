#!/usr/bin/env node
// Starts the test Gudea auth server on its own:
//   node bin/serve.js [--port 8081] [--client-id dev-mini-app]
//       [--mini-app-origin http://localhost:55414] [--events-url http://localhost:8082]
//
// The one mini app it knows is the Events backend at --events-url (its JWKS,
// API audience and back-channel logout URL). Start that one from
// ../events_backend when you need the full handoff.
//
// TEST ONLY. Keys, sessions and codes live in memory and reset on restart.

import { DEMO_USERS, GudeaAuthServer, miniAppClient, serveGudea } from '../src/gudea-auth-server.js';

function option(name, fallback) {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 && i + 1 < process.argv.length ? process.argv[i + 1] : fallback;
}

const port = Number(option('port', '8081'));
const clientId = option('client-id', 'dev-mini-app');
const miniAppOrigin = option('mini-app-origin', 'http://localhost:55414');
const eventsUrl = option('events-url', 'http://localhost:8082');

const gudea = await GudeaAuthServer.create({
  issuer: `http://localhost:${port}`,
  clients: [
    miniAppClient({
      clientId,
      allowedOrigins: [miniAppOrigin],
      jwksUri: `${eventsUrl}/.well-known/jwks.json`,
      apiAudience: eventsUrl,
      backchannelLogoutUri: `${eventsUrl}/api/v1/auth/super-app/backchannel-logout`,
    }),
  ],
});
const server = await serveGudea(gudea, port);
const url = `http://localhost:${server.address().port}`;
const user = DEMO_USERS[0];
// The first line is what scripts and tests wait for.
console.log(`Gudea auth server listening on ${url}`);
console.log(`
  issuer ${url}, API under ${url}/api/v1
  mini app "${clientId}" at ${miniAppOrigin}, backend ${eventsUrl}
  demo login: POST ${url}/api/v1/auth/login {"phone": "${user.phone}", "password": "${user.password}"}
  TEST ONLY: not for production. Ctrl+C to stop.`);
