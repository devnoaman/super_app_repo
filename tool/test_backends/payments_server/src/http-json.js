// Not fetch: ZainCash lists refunds with a GET that has a body, which fetch
// refuses.

import http from 'node:http';
import https from 'node:https';

/** Resolves with any status; rejects only when there was no answer. */
export function requestJson(baseUrl, { method, path, headers, body, timeoutMs }) {
  const url = new URL(path, baseUrl);
  return new Promise((resolve, reject) => {
    const request = (url.protocol === 'https:' ? https : http).request(url, {
      method, signal: AbortSignal.timeout(timeoutMs),
      headers: { accept: 'application/json', ...headers, ...(body && { 'content-length': Buffer.byteLength(body) }) },
    }, (response) => {
      const chunks = [];
      response.on('data', (chunk) => chunks.push(chunk)).on('error', reject).on('end', () => {
        let parsed = null;
        try {
          parsed = JSON.parse(Buffer.concat(chunks).toString('utf8'));
        } catch { /* not JSON: judged by its status */ }
        resolve({ status: response.statusCode, body: parsed });
      });
    });
    request.on('error', reject);
    request.end(body);
  });
}
