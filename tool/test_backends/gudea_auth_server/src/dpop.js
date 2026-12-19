// DPoP: Demonstrating Proof of Possession (RFC 9449).
//
// In plain words: the phone keeps a private key that never leaves it. On
// every call to an SSO endpoint it sends a small signed note (a "proof",
// which is a JWT) in the `DPoP` header saying "this request, with this
// method, to this URL, right now, comes from the holder of this key". The
// server remembers the key's fingerprint (its "thumbprint", `jkt`) on the
// login token. A thief who copies the token alone cannot make proofs, so
// the copied token is useless at the SSO endpoints.
//
// This file has both sides:
//   - verifyDpopProof: what the SERVER checks (copy this one).
//   - makeDpopProof:   what the PHONE sends (used by the tests).

import {
  EmbeddedJWK,
  SignJWT,
  calculateJwkThumbprint,
  decodeProtectedHeader,
  exportJWK,
  generateKeyPair,
  jwtVerify,
} from 'jose';
import { nowSeconds, randomToken, s256, safeEquals } from './common.js';

/** Thrown for every bad proof. Endpoints turn it into `401 invalid_dpop_proof`. */
export class DpopError extends Error {}

/** How far a proof's `iat` may be from our clock, in seconds. */
const MAX_PROOF_AGE = 60;

/** How long a used `jti` is remembered (longer than MAX_PROOF_AGE both ways). */
const JTI_MEMORY = 300;

/**
 * Checks the `DPoP` header of one request and returns the thumbprint (jkt)
 * of the key that signed it. Throws DpopError for ANY problem.
 *
 * @param {string|undefined} proof   the raw `DPoP` header value
 * @param {object} expected
 * @param {string} expected.method   the request's HTTP method, e.g. "POST"
 * @param {string} expected.url      this endpoint's public URL, no query
 * @param {Map<string, number>} expected.seenJtis  jti -> forget-after time
 * @param {string} [expected.accessToken]  the token in Authorization, if any
 *
 * Every failure is a DpopError, whatever the parser threw: a header that is
 * not a JWT, bad base64, bad JSON, a broken key or signature. So junk in
 * the `DPoP` header can never become a 500.
 */
export async function verifyDpopProof(proof, expected) {
  try {
    return await checkProof(proof, expected);
  } catch (error) {
    if (error instanceof DpopError) throw error;
    // jose errors, TypeError, SyntaxError ... from reading a broken proof.
    throw new DpopError('malformed proof');
  }
}

async function checkProof(proof, { method, url, seenJtis, accessToken }) {
  // Step 1. There must be exactly one proof (RFC 9449 section 4.3, check 1).
  if (typeof proof !== 'string' || proof === '' || proof.includes(',')) {
    throw new DpopError('no proof');
  }

  // Step 2. Read the header before trusting anything (section 4.3, checks 2-6).
  const header = decodeProtectedHeader(proof);
  //   2a. typ must be "dpop+jwt", so no other kind of JWT is accepted here.
  if (header.typ !== 'dpop+jwt') throw new DpopError('typ');
  //   2b. Only ES256 (section 4.3 check 5: an asymmetric algorithm, never
  //       "none", never HMAC).
  if (header.alg !== 'ES256') throw new DpopError('alg');
  //   2c. The public key is inside the header as `jwk`. It must be a PUBLIC
  //       key: a `d` member means a private key was sent (check 6).
  const jwk = header.jwk;
  if (!jwk || typeof jwk !== 'object' || 'd' in jwk) throw new DpopError('jwk');

  // Step 3. The signature must be valid for that embedded key (check 6).
  //   jose's EmbeddedJWK uses the header's `jwk` as the verification key.
  const { payload: claims } = await jwtVerify(proof, EmbeddedJWK, {
    algorithms: ['ES256'],
    typ: 'dpop+jwt',
  });

  // Step 4. `htm` must be this request's method (check 8).
  if (claims.htm !== method) throw new DpopError('htm');

  // Step 5. `htu` must be this endpoint's URL, ignoring query and fragment
  //   (check 9, section 4.2). It stops a proof made for one endpoint being
  //   used at another.
  let claimedUrl;
  try {
    const u = new URL(String(claims.htu));
    claimedUrl = `${u.protocol}//${u.host}${u.pathname}`;
  } catch {
    throw new DpopError('htu');
  }
  if (claimedUrl !== url) throw new DpopError('htu');

  // Step 6. `iat` must be close to now (check 11): a proof is short-lived.
  const now = nowSeconds();
  if (typeof claims.iat !== 'number' || Math.abs(now - claims.iat) > MAX_PROOF_AGE) {
    throw new DpopError('iat');
  }

  // Step 7. When a token is sent, `ath` must be BASE64URL(SHA-256(token))
  //   (check 12, section 4.3). This ties the proof to that one token.
  if (accessToken !== undefined) {
    if (typeof claims.ath !== 'string' || !safeEquals(claims.ath, s256(accessToken))) {
      throw new DpopError('ath');
    }
  }

  // Step 8. `jti` must be new (section 11.1): each proof works ONCE. We
  //   check it last so a proof that failed another check is not burned.
  //   With a database, use a unique index on jti, or Redis SET NX with a TTL.
  for (const [jti, forgetAt] of seenJtis) if (forgetAt < now) seenJtis.delete(jti);
  if (typeof claims.jti !== 'string' || claims.jti === '' || seenJtis.has(claims.jti)) {
    throw new DpopError('jti');
  }
  seenJtis.set(claims.jti, now + JTI_MEMORY);

  // Step 9. The key's RFC 7638 thumbprint: the value saved as `dpop_jkt`.
  return calculateJwkThumbprint(jwk, 'sha256');
}

// ─── Phone side (tests and tools) ────────────────────────────────────────

/**
 * Makes a fresh DPoP proof, as the phone does before each SSO call.
 * @param {{privateKey: CryptoKey, publicJwk: object}} key  from generateDpopKey
 */
export async function makeDpopProof(key, method, url, { accessToken } = {}) {
  const u = new URL(url);
  const claims = {
    htm: method,
    htu: `${u.protocol}//${u.host}${u.pathname}`,
    iat: nowSeconds(),
    jti: randomToken(16),
  };
  if (accessToken !== undefined) claims.ath = s256(accessToken);
  return new SignJWT(claims)
    .setProtectedHeader({ alg: 'ES256', typ: 'dpop+jwt', jwk: key.publicJwk })
    .sign(key.privateKey);
}

/** A new ES256 key pair for DPoP, like the one the phone keeps. */
export async function generateDpopKey() {
  const { privateKey, publicKey } = await generateKeyPair('ES256');
  const { kty, crv, x, y } = await exportJWK(publicKey);
  return { privateKey, publicJwk: { kty, crv, x, y } };
}
