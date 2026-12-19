#!/usr/bin/env node
// Starts the test Events mini app backend on its own:
//   node bin/serve.js [--port 8082] [--gudea-issuer http://localhost:8081]
//       [--client-id dev-mini-app]
//
// It reads Gudea's discovery document on the first sign-in, so Gudea does
// not have to be up first.
//
// TEST ONLY. Keys and sessions live in memory and reset on restart.

import { EventsBackend, serveEvents } from '../src/events-backend.js';

function option(name, fallback) {
  const i = process.argv.indexOf(`--${name}`);
  return i >= 0 && i + 1 < process.argv.length ? process.argv[i + 1] : fallback;
}

const port = Number(option('port', '8082'));
const gudeaIssuer = option('gudea-issuer', 'http://localhost:8081');
const clientId = option('client-id', 'dev-mini-app');

const events = await EventsBackend.create({
  publicUrl: `http://localhost:${port}`,
  gudeaIssuer,
  clientId,
});
const server = await serveEvents(events, port);
const url = `http://localhost:${server.address().port}`;
console.log(`Events backend listening on ${url}`);
console.log(`
  client "${clientId}" at Gudea ${gudeaIssuer}, API under ${url}/api/v1
  TEST ONLY: not for production. Ctrl+C to stop.`);
