// Small helpers shared by both test servers: random values, hashing,
// JSON replies, request bodies, a signing key and a rate limiter.
//
// TEST ONLY. Everything lives in memory.

import crypto from 'node:crypto';
import { SignJWT, exportJWK, generateKeyPair, jwtVerify } from 'jose';

// ─── Random values and hashes ────────────────────────────────────────────

/** `bytes` secure random bytes, as base64url without padding. */
export function randomToken(bytes = 32) {
  return crypto.randomBytes(bytes).toString('base64url');
}

/**
 * BASE64URL(SHA-256(input)) without padding.
 * This is the PKCE "S256" transform (RFC 7636 section 4.2) and also the
 * DPoP `ath` value (RFC 9449 section 4.2).
 */
export function s256(input) {
  return crypto.createHash('sha256').update(input, 'utf8').digest('base64url');
}

/**
 * Compares two strings in constant time, so an attacker cannot learn how
 * many leading characters were right by timing the reply.
 */
export function safeEquals(a, b) {
  const x = Buffer.from(String(a), 'utf8');
  const y = Buffer.from(String(b), 'utf8');
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

/** Unix time in whole seconds. */
export function nowSeconds() {
  return Math.floor(Date.now() / 1000);
}

// ─── Replies ─────────────────────────────────────────────────────────────

/**
 * Replies that carry tokens or codes must not be cached anywhere
 * (RFC 6749 section 5.1): `Cache-Control: no-store`.
 */
const NO_STORE = {
  'cache-control': 'no-store',
  pragma: 'no-cache',
};

/** Sends `body` as JSON with no-store headers. */
export function sendJson(res, status, body, headers = {}) {
  res.writeHead(status, {
    ...NO_STORE,
    'content-type': 'application/json',
    ...headers,
  });
  res.end(JSON.stringify(body));
}

/** Sends an empty reply (204, 200 ...). */
export function sendEmpty(res, status, headers = {}) {
  res.writeHead(status, { ...NO_STORE, ...headers });
  res.end();
}

/**
 * An OAuth error reply in the RFC 6749 section 5.2 shape:
 * `{"error": "...", "error_description": "..."}`.
 * It never echoes what the caller sent.
 */
export function oauthError(res, status, error, description) {
  const body = { error };
  if (description) body.error_description = description;
  sendJson(res, status, body);
}

/** 429 with Retry-After: the caller should wait a minute. */
export function tooManyRequests(res) {
  sendEmpty(res, 429, { 'retry-after': '60' });
}

// ─── Requests ────────────────────────────────────────────────────────────

/** The raw request body as text (bodies over 64 KB are cut off). */
export async function readText(req) {
  let text = '';
  for await (const chunk of req) {
    text += chunk;
    if (text.length > 64 * 1024) break;
  }
  return text;
}

/** A JSON object body, or `{}` when it is empty or not an object. */
export async function readJson(req) {
  const text = await readText(req);
  try {
    const value = JSON.parse(text);
    return value && typeof value === 'object' && !Array.isArray(value)
      ? value
      : {};
  } catch {
    return {};
  }
}

/** An `application/x-www-form-urlencoded` body as a plain object. */
export async function readForm(req) {
  return Object.fromEntries(new URLSearchParams(await readText(req)));
}

/**
 * The token after `Bearer ` in the Authorization header (RFC 6750
 * section 2.1), or null.
 */
export function bearerToken(req) {
  return tokenAfterScheme(req, ['bearer']);
}

/**
 * The token after one of `schemes` (lower case) in the Authorization
 * header, or null. Scheme names are case-insensitive (RFC 9110 11.1).
 */
export function tokenAfterScheme(req, schemes) {
  const header = req.headers.authorization ?? '';
  const space = header.indexOf(' ');
  if (space < 0) return null;
  const scheme = header.slice(0, space).toLowerCase();
  const token = header.slice(space + 1).trim();
  return schemes.includes(scheme) && token ? token : null;
}

/** The caller's IP address, for per-IP rate limits. */
export function clientIp(req) {
  return req.socket.remoteAddress ?? 'unknown';
}

/** A request's path without the query string. */
export function pathOf(req) {
  return new URL(req.url, 'http://x').pathname;
}

// ─── Signing key ─────────────────────────────────────────────────────────

/**
 * An ES256 (ECDSA P-256 + SHA-256) signing key with a key id (`kid`).
 * `jwks` is the public half, published so others can check signatures.
 */
export class Signer {
  static async generate() {
    const { privateKey, publicKey } = await generateKeyPair('ES256', {
      extractable: true,
    });
    const kid = randomToken(8);
    const jwk = { ...(await exportJWK(publicKey)), kid, use: 'sig', alg: 'ES256' };
    return new Signer(privateKey, jwk);
  }

  constructor(privateKey, publicJwk) {
    this.privateKey = privateKey;
    this.publicJwk = publicJwk;
  }

  /** The JSON Web Key Set (RFC 7517 section 5) to publish. */
  get jwks() {
    return { keys: [this.publicJwk] };
  }

  /** Signs `claims` as a compact JWT with header typ = `typ`. */
  sign(claims, typ = 'JWT') {
    return new SignJWT(claims)
      .setProtectedHeader({ alg: 'ES256', typ, kid: this.publicJwk.kid })
      .sign(this.privateKey);
  }
}

/**
 * Checks a JWT signed with ES256 by one of `keys` and returns its claims,
 * or throws. Only ES256 is allowed: never `none`, never HMAC (an attacker
 * could otherwise pick a weaker algorithm, RFC 8725 section 3.1).
 *
 * jose also checks `exp` and `nbf` here, with `clockTolerance` seconds of
 * clock skew allowed.
 */
export async function verifyEs256(token, keys, { typ, clockTolerance = 60 } = {}) {
  const { payload } = await jwtVerify(token, keys, {
    algorithms: ['ES256'],
    typ,
    clockTolerance,
  });
  // `exp` must be there: a token with no expiry is never accepted.
  if (typeof payload.exp !== 'number') throw new Error('exp missing');
  // `iat` in the future means a broken or forged clock.
  if (typeof payload.iat === 'number' && payload.iat > nowSeconds() + clockTolerance) {
    throw new Error('issued in the future');
  }
  return payload;
}

/** `aud` as a list, whether the claim is a string or an array. */
export function audiences(claims) {
  if (typeof claims.aud === 'string') return [claims.aud];
  if (Array.isArray(claims.aud)) return claims.aud.map(String);
  return [];
}

// ─── Rate limits ─────────────────────────────────────────────────────────

/** A sliding one-minute counter per key: `allow` is true while under `limit`. */
export class RateLimiter {
  constructor(limit) {
    this.limit = limit;
    this.hits = new Map(); // key -> [unix seconds, ...]
  }

  allow(key) {
    const now = nowSeconds();
    const recent = (this.hits.get(key) ?? []).filter((t) => t > now - 60);
    if (recent.length >= this.limit) {
      this.hits.set(key, recent);
      return false;
    }
    recent.push(now);
    this.hits.set(key, recent);
    return true;
  }
}

// ─── Tiny router ─────────────────────────────────────────────────────────

/**
 * A very small router so each endpoint reads like a Laravel route:
 *   routes.post('/api/v1/auth/login', handler)
 *   routes.delete('/api/v1/oauth/mini-app/consent/:clientId', handler)
 * Handlers get (req, res, params). Unknown paths get 404.
 * Any error a handler throws becomes a plain 500 with no details.
 */
export class Router {
  constructor(name) {
    this.name = name;
    this.routes = [];
  }

  get(path, handler) { return this.add('GET', path, handler); }
  post(path, handler) { return this.add('POST', path, handler); }
  delete(path, handler) { return this.add('DELETE', path, handler); }

  add(method, path, handler) {
    const names = [];
    const pattern = path.replace(/:(\w+)/g, (_, name) => {
      names.push(name);
      return '([^/]+)';
    });
    this.routes.push({ method, regex: new RegExp(`^${pattern}$`), names, handler });
    return this;
  }

  /** The `(req, res)` function for `http.createServer`. */
  handle = async (req, res) => {
    const path = pathOf(req);
    try {
      for (const route of this.routes) {
        const match = route.method === req.method && route.regex.exec(path);
        if (!match) continue;
        const params = {};
        route.names.forEach((name, i) => {
          params[name] = decodeURIComponent(match[i + 1]);
        });
        await route.handler(req, res, params);
        return;
      }
      sendJson(res, 404, { error: 'not_found' });
    } catch (error) {
      console.error(`[${this.name}] ${req.method} ${path} crashed:`, error);
      if (!res.headersSent) sendJson(res, 500, { error: 'server_error' });
    } finally {
      // Logs method, path and status only: never bodies, codes or tokens.
      if (process.env.QUIET !== '1') {
        console.log(`[${this.name}] ${req.method} ${path} -> ${res.statusCode}`);
      }
    }
  };
}
